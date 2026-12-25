//! Runs against a local `tiny_http` stand-in for HSE's two APIs. No live HSE.

use std::fs;
use std::path::Path;
use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::{Arc, Mutex};
use std::thread;
use std::time::Duration;

use hse_pull::store::{State, gunzip};

type Handler = dyn Fn(&str, usize) -> Resp + Send + Sync;

struct Resp {
    status: u16,
    body: String,
    delay_ms: u64,
}

fn ok(body: impl Into<String>) -> Resp {
    Resp {
        status: 200,
        body: body.into(),
        delay_ms: 0,
    }
}
fn status(code: u16, body: &str) -> Resp {
    Resp {
        status: code,
        body: body.into(),
        delay_ms: 0,
    }
}

struct Mock {
    url: String,
    hits: Arc<Mutex<Vec<String>>>,
}

fn mock(handler: Arc<Handler>) -> Mock {
    let server = tiny_http::Server::http("127.0.0.1:0").unwrap();
    let url = format!(
        "http://127.0.0.1:{}",
        server.server_addr().to_ip().unwrap().port()
    );
    let hits = Arc::new(Mutex::new(Vec::new()));
    let h = hits.clone();
    thread::spawn(move || {
        for req in server.incoming_requests() {
            let path = req.url().to_string();
            let n = {
                let mut v = h.lock().unwrap();
                v.push(path.clone());
                v.len()
            };
            let r = handler(&path, n);
            // Each request answered on its own thread, so a slow one doesn't hold the next.
            thread::spawn(move || {
                if r.delay_ms > 0 {
                    thread::sleep(Duration::from_millis(r.delay_ms));
                }
                let resp = tiny_http::Response::from_string(r.body).with_status_code(r.status);
                let _ = req.respond(resp);
            });
        }
    });
    Mock { url, hits }
}

/// A register's rows, newest first, 10 a page; the `page` query parameter picks the page.
fn page_of(path: &str, list_key: &str, id_key: &str, rows: &[(String, String)]) -> String {
    let page: usize = path
        .split(['?', '&'])
        .find_map(|kv| kv.strip_prefix("page="))
        .and_then(|p| p.parse().ok())
        .unwrap_or(1);
    let slice: Vec<String> = rows
        .iter()
        .skip((page - 1) * 10)
        .take(10)
        .map(|(id, date)| format!(r#"{{"{id_key}":"{id}","offenceDate":"{date}"}}"#))
        .collect();
    format!(
        r#"{{"totalRows":{},"{list_key}":[{}]}}"#,
        rows.len(),
        slice.join(",")
    )
}

fn rows(prefix: &str, n: usize, date: &str) -> Vec<(String, String)> {
    (0..n)
        .map(|i| (format!("{prefix}{i}"), date.to_string()))
        .collect()
}

/// A plain HSE: current cases, an empty history, and notices; details echo the id.
fn hse(cases: Vec<(String, String)>, notices: Vec<(String, String)>) -> Arc<Handler> {
    Arc::new(move |path: &str, _n: usize| route(path, &cases, &notices))
}

fn route(path: &str, cases: &[(String, String)], notices: &[(String, String)]) -> Resp {
    if path.starts_with("/c/GetCaseSearchResults") {
        if path.contains("timeframe=history") {
            return ok(page_of(path, "caseData", "caseNo", &[]));
        }
        return ok(page_of(path, "caseData", "caseNo", cases));
    }
    if path.starts_with("/n/GetNotices") {
        return ok(page_of(path, "noticeData", "noticeNo", notices));
    }
    let id = path.rsplit('/').next().unwrap_or("");
    if path.contains("GetCaseById") || path.contains("GetNoticeById") {
        return ok(format!(r#"{{"id":"{id}"}}"#));
    }
    ok("[]")
}

fn args(m: &Mock, store: &Path, extra: &[&str]) -> Vec<String> {
    let mut a: Vec<String> = vec![
        "hse-pull".into(),
        "--store".into(),
        store.display().to_string(),
        "--cases-api".into(),
        format!("{}/c", m.url),
        "--notices-api".into(),
        format!("{}/n", m.url),
        "--pace-ms".into(),
        "0".into(),
        "--timeout-ms".into(),
        "400".into(),
        "--retry-delays-ms".into(),
        "0,0".into(),
        "--no-backup".into(),
    ];
    a.extend(extra.iter().map(|s| s.to_string()));
    a
}

fn run(m: &Mock, store: &Path, extra: &[&str]) -> i32 {
    hse_pull::main_with_args(args(m, store, extra))
}

const CATCH_UP: &[&str] = &["catch-up", "--notices-since", "01/11/2024"];

fn state(store: &Path) -> State {
    serde_json::from_slice(&fs::read(store.join("state.json")).unwrap()).unwrap()
}

fn index(store: &Path) -> Vec<serde_json::Value> {
    fs::read_to_string(store.join("index.jsonl"))
        .unwrap_or_default()
        .lines()
        .map(|l| serde_json::from_str(l).unwrap())
        .collect()
}

fn files(dir: &Path) -> Vec<String> {
    let mut out = Vec::new();
    fn walk(d: &Path, root: &Path, out: &mut Vec<String>) {
        for e in fs::read_dir(d).unwrap() {
            let p = e.unwrap().path();
            if p.is_dir() {
                walk(&p, root, out);
            } else if p.to_string_lossy().ends_with(".json.gz") {
                out.push(p.strip_prefix(root).unwrap().display().to_string());
            }
        }
    }
    if dir.exists() {
        walk(dir, dir, &mut out);
    }
    out.sort();
    out
}

fn hits(m: &Mock) -> Vec<String> {
    m.hits.lock().unwrap().clone()
}

#[test]
fn happy_path_stores_every_register_and_detail() {
    let m = mock(hse(rows("c", 12, "15/11/2025"), rows("n", 3, "10/12/2024")));
    let dir = tempfile::tempdir().unwrap();
    assert_eq!(run(&m, dir.path(), CATCH_UP), 0);

    let s = dir.path();
    for i in 0..12 {
        for f in ["case", "breaches", "linked"] {
            assert!(
                s.join(format!("cases/c{i}/{f}.json.gz")).is_file(),
                "c{i} {f}"
            );
        }
    }
    for i in 0..3 {
        for f in ["notice", "breaches"] {
            assert!(
                s.join(format!("notices/n{i}/{f}.json.gz")).is_file(),
                "n{i} {f}"
            );
        }
    }
    // Every stored file decompresses to JSON, and the index has one line per file.
    let all = files(s);
    for f in &all {
        let raw = gunzip(&fs::read(s.join(f)).unwrap()).unwrap();
        serde_json::from_slice::<serde_json::Value>(&raw).unwrap();
    }
    assert_eq!(index(s).len(), all.len());
    let st = state(s);
    assert!(st.pending.is_empty());
    assert!(st.catch_up["cases-current"].done && st.catch_up["notices"].done);
    // The catch-up reads only the cases' current register.
    assert!(!st.catch_up.contains_key("cases-history"));
    assert_eq!(st.first_seen.len(), 15);
}

#[test]
fn cases_are_walked_to_the_end_whatever_their_offence_dates() {
    // Offence dates long before any cut-off: the whole current register is still read.
    let m = mock(hse(rows("c", 25, "01/01/2019"), vec![]));
    let dir = tempfile::tempdir().unwrap();
    assert_eq!(run(&m, dir.path(), CATCH_UP), 0);
    assert!(dir.path().join("cases/c24/case.json.gz").is_file());
    assert!(!hits(&m).iter().any(|h| h.contains("timeframe=history")));
}

#[test]
fn notices_search_only_lists_notices_and_leaves_their_details_pending() {
    let m = mock(hse(rows("c", 2, "15/11/2025"), rows("n", 3, "10/12/2024")));
    let dir = tempfile::tempdir().unwrap();
    let mut a: Vec<&str> = vec!["--notices-search-only"];
    a.extend_from_slice(CATCH_UP);
    assert_eq!(run(&m, dir.path(), &a), 0);
    assert!(dir.path().join("cases/c1/linked.json.gz").is_file());
    assert!(!dir.path().join("notices").exists());
    assert!(
        !hits(&m)
            .iter()
            .any(|h| h.contains("GetNoticeById") || h.contains("GetBreachesByNoticeNo"))
    );
    let st = state(dir.path());
    assert_eq!(st.pending.len(), 3);
    assert!(st.pending.iter().all(|k| k.starts_with("notice:")));
    // A later run without the switch fetches them.
    assert_eq!(run(&m, dir.path(), CATCH_UP), 0);
    assert!(dir.path().join("notices/n2/breaches.json.gz").is_file());
    assert!(state(dir.path()).pending.is_empty());
}

#[test]
fn the_walk_stops_at_total_rows_without_asking_past_the_end() {
    let m = mock(hse(rows("c", 20, "15/11/2025"), vec![]));
    let dir = tempfile::tempdir().unwrap();
    assert_eq!(run(&m, dir.path(), CATCH_UP), 0);
    let case_pages: Vec<String> = hits(&m)
        .into_iter()
        .filter(|h| h.starts_with("/c/GetCaseSearchResults"))
        .collect();
    assert!(
        !case_pages.iter().any(|h| h.contains("page=3&")),
        "{case_pages:?}"
    );
}

#[test]
fn the_cut_off_stops_the_walk() {
    // 30 notices: the first 10 recent, the rest older than the cut-off.
    let mut ns = rows("new", 10, "01/06/2025");
    ns.extend(rows("old", 20, "01/06/2023"));
    let m = mock(hse(vec![], ns));
    let dir = tempfile::tempdir().unwrap();
    assert_eq!(run(&m, dir.path(), CATCH_UP), 0);
    let notice_pages: Vec<String> = hits(&m)
        .into_iter()
        .filter(|h| h.starts_with("/n/GetNotices") && !h.contains("page=1&"))
        .collect();
    // Page 2 is all older than the cut-off: read once; page 3 never.
    assert!(
        notice_pages.iter().all(|h| h.contains("page=2&")),
        "{notice_pages:?}"
    );
    assert!(!dir.path().join("notices/old15").exists());
}

fn blocked_case(resp: fn() -> Resp) {
    let m = mock(Arc::new(move |_p: &str, _n: usize| resp()));
    let dir = tempfile::tempdir().unwrap();
    assert_eq!(run(&m, dir.path(), CATCH_UP), 2);
    assert_eq!(hits(&m).len(), 1, "nothing is requested after a block");
    assert!(files(dir.path()).is_empty());
}

#[test]
fn a_403_stops_the_run_with_exit_2() {
    blocked_case(|| status(403, "<html>The request is blocked.</html>"));
}

#[test]
fn a_429_stops_the_run_with_exit_2() {
    blocked_case(|| status(429, "slow down"));
}

#[test]
fn a_200_with_html_stops_the_run_with_exit_2() {
    blocked_case(|| ok("<html><title>Just a moment</title></html>"));
}

#[test]
fn a_200_with_malformed_json_stops_the_run_with_exit_2() {
    blocked_case(|| ok(r#"{"totalRows": 3, "caseData": ["#));
}

#[test]
fn a_5xx_then_200_is_retried_and_stored() {
    let first = Arc::new(AtomicUsize::new(0));
    let f = first.clone();
    let cases = rows("c", 1, "15/11/2025");
    let m = mock(Arc::new(move |p: &str, _n: usize| {
        if p.contains("GetCaseById") && f.fetch_add(1, Ordering::SeqCst) == 0 {
            return status(503, "busy");
        }
        route(p, &cases, &[])
    }));
    let dir = tempfile::tempdir().unwrap();
    assert_eq!(run(&m, dir.path(), CATCH_UP), 0);
    assert!(dir.path().join("cases/c0/case.json.gz").is_file());
    assert!(state(dir.path()).skipped.is_empty());
}

#[test]
fn a_5xx_three_times_is_skipped_and_the_run_goes_on() {
    let cases = rows("c", 2, "15/11/2025");
    let m = mock(Arc::new(move |p: &str, _n: usize| {
        if p.ends_with("GetCaseById/c0") {
            return status(500, "err");
        }
        route(p, &cases, &[])
    }));
    let dir = tempfile::tempdir().unwrap();
    assert_eq!(run(&m, dir.path(), CATCH_UP), 0);
    let st = state(dir.path());
    assert_eq!(st.skipped["case:c0"].status, "HTTP 500");
    assert!(dir.path().join("cases/c1/case.json.gz").is_file());
    assert_eq!(
        hits(&m)
            .iter()
            .filter(|h| h.ends_with("GetCaseById/c0"))
            .count(),
        3
    );
}

#[test]
fn another_4xx_is_skipped_without_retry() {
    let cases = rows("c", 1, "15/11/2025");
    let m = mock(Arc::new(move |p: &str, _n: usize| {
        if p.contains("GetBreachesByCaseId") {
            return status(404, "none");
        }
        route(p, &cases, &[])
    }));
    let dir = tempfile::tempdir().unwrap();
    assert_eq!(run(&m, dir.path(), CATCH_UP), 0);
    assert_eq!(state(dir.path()).skipped["case_breaches:c0"].status, "404");
    assert_eq!(
        hits(&m)
            .iter()
            .filter(|h| h.contains("GetBreachesByCaseId"))
            .count(),
        1
    );
}

#[test]
fn five_failures_in_a_row_stop_the_run_with_exit_4() {
    let cases = rows("c", 10, "15/11/2025");
    let m = mock(Arc::new(move |p: &str, _n: usize| {
        if p.contains("GetCaseById")
            || p.contains("GetBreachesByCaseId")
            || p.contains("GetLinkedCasesByCaseId")
        {
            return status(502, "down");
        }
        route(p, &cases, &[])
    }));
    let dir = tempfile::tempdir().unwrap();
    assert_eq!(run(&m, dir.path(), CATCH_UP), 4);
    assert_eq!(state(dir.path()).skipped.len(), 5);
}

#[test]
fn a_timeout_is_retried() {
    let first = Arc::new(AtomicUsize::new(0));
    let f = first.clone();
    let cases = rows("c", 1, "15/11/2025");
    let m = mock(Arc::new(move |p: &str, _n: usize| {
        if p.contains("GetCaseById") && f.fetch_add(1, Ordering::SeqCst) == 0 {
            let mut r = route(p, &cases, &[]);
            r.delay_ms = 1500;
            return r;
        }
        route(p, &cases, &[])
    }));
    let dir = tempfile::tempdir().unwrap();
    assert_eq!(run(&m, dir.path(), CATCH_UP), 0);
    assert!(dir.path().join("cases/c0/case.json.gz").is_file());
    assert_eq!(
        hits(&m)
            .iter()
            .filter(|h| h.contains("GetCaseById"))
            .count(),
        2
    );
}

#[test]
fn a_held_lock_exits_3() {
    let m = mock(hse(vec![], vec![]));
    let dir = tempfile::tempdir().unwrap();
    fs::create_dir_all(dir.path()).unwrap();
    let f = fs::OpenOptions::new()
        .create(true)
        .truncate(false)
        .write(true)
        .open(dir.path().join(".lock"))
        .unwrap();
    let mut lock = fd_lock::RwLock::new(f);
    let _held = lock.write().unwrap();
    assert_eq!(run(&m, dir.path(), CATCH_UP), 3);
    assert!(hits(&m).is_empty());
}

#[test]
fn the_cap_stops_cleanly_and_the_next_run_finishes() {
    let m = mock(hse(rows("c", 5, "15/11/2025"), vec![]));
    let dir = tempfile::tempdir().unwrap();
    let mut capped: Vec<&str> = vec!["--max-requests", "7"];
    capped.extend_from_slice(CATCH_UP);
    assert_eq!(run(&m, dir.path(), &capped), 0);
    let st = state(dir.path());
    assert!(!st.pending.is_empty(), "the cap left work for the next run");
    assert_eq!(st.last_run.as_ref().unwrap()["requests"], 7);
    // No partial file: every stored file decompresses.
    for f in files(dir.path()) {
        gunzip(&fs::read(dir.path().join(&f)).unwrap()).unwrap();
    }
    assert_eq!(run(&m, dir.path(), CATCH_UP), 0);
    let st = state(dir.path());
    assert!(st.pending.is_empty());
    for i in 0..5 {
        assert!(
            dir.path()
                .join(format!("cases/c{i}/linked.json.gz"))
                .is_file()
        );
    }
}

#[test]
fn a_record_added_mid_walk_is_picked_up() {
    // 15 cases; after the 2nd search request HSE adds a new one at the top.
    let base = rows("c", 15, "15/11/2025");
    let added = Arc::new(AtomicUsize::new(0));
    let a = added.clone();
    let m = mock(Arc::new(move |p: &str, _n: usize| {
        let mut cases = base.clone();
        if p.starts_with("/c/GetCaseSearchResults") && !p.contains("history") {
            if a.fetch_add(1, Ordering::SeqCst) >= 2 {
                cases.insert(0, ("fresh".into(), "20/11/2025".into()));
            }
        } else if a.load(Ordering::SeqCst) >= 2 {
            cases.insert(0, ("fresh".into(), "20/11/2025".into()));
        }
        route(p, &cases, &[])
    }));
    let dir = tempfile::tempdir().unwrap();
    assert_eq!(run(&m, dir.path(), CATCH_UP), 0);
    assert!(dir.path().join("cases/fresh/case.json.gz").is_file());
    for i in 0..15 {
        assert!(
            dir.path()
                .join(format!("cases/c{i}/case.json.gz"))
                .is_file(),
            "c{i}"
        );
    }
}

#[test]
fn a_second_run_writes_nothing_new_for_unchanged_files() {
    let m = mock(hse(rows("c", 3, "15/11/2025"), rows("n", 2, "10/12/2024")));
    let dir = tempfile::tempdir().unwrap();
    assert_eq!(run(&m, dir.path(), CATCH_UP), 0);
    let first: Vec<String> = index(dir.path())
        .iter()
        .map(|l| l["path"].as_str().unwrap().to_string())
        .collect();
    assert_eq!(run(&m, dir.path(), &["update"]), 0);
    let all = index(dir.path());
    let again = all[first.len()..]
        .iter()
        .filter(|l| first.contains(&l["path"].as_str().unwrap().to_string()));
    assert_eq!(again.count(), 0, "no new index line for a path run 1 wrote");
}

#[test]
fn a_missing_nas_is_a_warning_not_a_failure() {
    let m = mock(hse(rows("c", 1, "15/11/2025"), vec![]));
    let dir = tempfile::tempdir().unwrap();
    let mut a = args(&m, dir.path(), &[]);
    a.retain(|s| s != "--no-backup");
    a.extend(["--nas-dir".into(), "/nonexistent-nas/mount/hse-raw".into()]);
    a.extend(CATCH_UP.iter().map(|s| s.to_string()));
    assert_eq!(hse_pull::main_with_args(a), 0);
}

#[test]
fn the_nas_backup_copies_the_store() {
    let m = mock(hse(rows("c", 1, "15/11/2025"), vec![]));
    let dir = tempfile::tempdir().unwrap();
    let nas = tempfile::tempdir().unwrap();
    let target = nas.path().join("hse-raw");
    let mut a = args(&m, dir.path(), &[]);
    a.retain(|s| s != "--no-backup");
    a.extend(["--nas-dir".into(), target.display().to_string()]);
    a.extend(CATCH_UP.iter().map(|s| s.to_string()));
    assert_eq!(hse_pull::main_with_args(a), 0);
    assert_eq!(files(&target), files(dir.path()));
    assert!(!target.join(".lock").exists());
}

#[test]
fn status_reads_without_writing() {
    let m = mock(hse(rows("c", 1, "15/11/2025"), vec![]));
    let dir = tempfile::tempdir().unwrap();
    assert_eq!(run(&m, dir.path(), CATCH_UP), 0);
    let before = fs::read(dir.path().join("state.json")).unwrap();
    let n = hits(&m).len();
    assert_eq!(run(&m, dir.path(), &["status"]), 0);
    assert_eq!(fs::read(dir.path().join("state.json")).unwrap(), before);
    assert_eq!(hits(&m).len(), n);
}

// ── The push (to a local directory standing in for the VPS) ─────────────

fn push_args(m: &Mock, store: &Path, target: &str, extra: &[&str]) -> Vec<String> {
    let mut a = args(m, store, &[]);
    a.extend(["--push-target".into(), format!("{target}/")]);
    a.extend(extra.iter().map(|s| s.to_string()));
    a
}

fn mtimes(dir: &Path) -> Vec<(String, std::time::SystemTime)> {
    files(dir)
        .into_iter()
        .map(|f| {
            let t = fs::metadata(dir.join(&f)).unwrap().modified().unwrap();
            (f, t)
        })
        .collect()
}

#[test]
fn push_sends_the_records_and_the_index_but_not_the_state_or_logs() {
    let m = mock(hse(rows("c", 2, "15/11/2025"), rows("n", 2, "10/12/2024")));
    let dir = tempfile::tempdir().unwrap();
    let vps = tempfile::tempdir().unwrap();
    assert_eq!(run(&m, dir.path(), CATCH_UP), 0);
    let n = hits(&m).len();
    assert_eq!(
        hse_pull::main_with_args(push_args(
            &m,
            dir.path(),
            &vps.path().display().to_string(),
            &["push"]
        )),
        0
    );
    assert_eq!(hits(&m).len(), n, "push makes no HSE request");
    assert_eq!(files(vps.path()), files(dir.path()));
    assert_eq!(
        fs::read(vps.path().join("index.jsonl")).unwrap(),
        fs::read(dir.path().join("index.jsonl")).unwrap()
    );
    for absent in ["state.json", "runs", ".lock"] {
        assert!(!vps.path().join(absent).exists(), "{absent}");
    }
    // Again: nothing new is written.
    let before = mtimes(vps.path());
    assert_eq!(
        hse_pull::main_with_args(push_args(
            &m,
            dir.path(),
            &vps.path().display().to_string(),
            &["push"]
        )),
        0
    );
    assert_eq!(mtimes(vps.path()), before);
}

#[test]
fn a_failed_push_exits_5_and_leaves_the_store_alone() {
    let m = mock(hse(rows("c", 1, "15/11/2025"), vec![]));
    let dir = tempfile::tempdir().unwrap();
    assert_eq!(run(&m, dir.path(), CATCH_UP), 0);
    let before = files(dir.path());
    let code = hse_pull::main_with_args(push_args(
        &m,
        dir.path(),
        "/nonexistent-vps/deeper/still",
        &["push"],
    ));
    assert_eq!(code, 5);
    assert_eq!(files(dir.path()), before);
}

#[test]
fn catch_up_with_push_pushes_after_the_run() {
    let m = mock(hse(rows("c", 1, "15/11/2025"), vec![]));
    let dir = tempfile::tempdir().unwrap();
    let vps = tempfile::tempdir().unwrap();
    let mut extra: Vec<&str> = vec!["--push"];
    extra.extend_from_slice(CATCH_UP);
    let a = push_args(&m, dir.path(), &vps.path().display().to_string(), &extra);
    assert_eq!(hse_pull::main_with_args(a), 0);
    assert!(vps.path().join("cases/c0/case.json.gz").is_file());
    assert!(vps.path().join("index.jsonl").is_file());
}

#[test]
fn a_blocked_run_does_not_push() {
    let m = mock(Arc::new(|_p: &str, _n: usize| status(403, "blocked")));
    let dir = tempfile::tempdir().unwrap();
    let vps = tempfile::tempdir().unwrap();
    let mut extra: Vec<&str> = vec!["--push"];
    extra.extend_from_slice(CATCH_UP);
    let a = push_args(&m, dir.path(), &vps.path().display().to_string(), &extra);
    assert_eq!(hse_pull::main_with_args(a), 2);
    assert!(fs::read_dir(vps.path()).unwrap().next().is_none());
}

#[test]
fn push_waits_for_a_running_pull() {
    let m = mock(hse(vec![], vec![]));
    let dir = tempfile::tempdir().unwrap();
    let vps = tempfile::tempdir().unwrap();
    let f = fs::OpenOptions::new()
        .create(true)
        .truncate(false)
        .write(true)
        .open(dir.path().join(".lock"))
        .unwrap();
    let mut lock = fd_lock::RwLock::new(f);
    let _held = lock.write().unwrap();
    let a = push_args(&m, dir.path(), &vps.path().display().to_string(), &["push"]);
    assert_eq!(hse_pull::main_with_args(a), 3);
}

#[test]
fn update_refetches_cases_for_90_days_and_notices_for_30() {
    // #41: HSE corrects cases after first sight; hse-pull re-checks a case for
    // 90 days, a notice still for 30.
    let m = mock(hse(rows("c", 2, "15/11/2025"), rows("n", 2, "10/12/2024")));
    let dir = tempfile::tempdir().unwrap();
    assert_eq!(run(&m, dir.path(), CATCH_UP), 0);

    let sixty_days_ago = (time::OffsetDateTime::now_utc() - time::Duration::days(60))
        .format(&time::format_description::well_known::Rfc3339)
        .unwrap();
    let mut st = state(dir.path());
    for ts in st.first_seen.values_mut() {
        *ts = sixty_days_ago.clone();
    }
    fs::write(
        dir.path().join("state.json"),
        serde_json::to_vec_pretty(&st).unwrap(),
    )
    .unwrap();

    let before = hits(&m).len();
    assert_eq!(run(&m, dir.path(), &["update"]), 0);
    let after: Vec<String> = hits(&m)[before..].to_vec();

    for id in ["c0", "c1"] {
        assert!(
            after
                .iter()
                .any(|h| h.contains(&format!("GetCaseById/{id}"))),
            "case {id} first seen 60 days ago is re-fetched"
        );
    }
    assert!(
        !after.iter().any(|h| h.contains("GetNoticeById")),
        "a notice first seen 60 days ago is not re-fetched"
    );
}
