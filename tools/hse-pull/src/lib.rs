//! hse-pull: HSE's public register JSON into a local raw store. See README.md.

pub mod client;
pub mod hse;
pub mod push;
pub mod run;
pub mod store;

use std::fs::{self, OpenOptions};
use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::Duration;

use clap::{Parser, Subcommand};
use time::Date;

use crate::client::{Client, Options};
use crate::hse::Apis;
use crate::run::{Runner, Stop};
use crate::store::{Store, now_rfc3339};

pub const DEFAULT_STORE: &str = "/var/mnt/ssd/sertantai-enforcement/hse-raw";
pub const DEFAULT_NAS: &str =
    "/var/mnt/nas/sertantai-data/data/sertantai-enforcement-backups/hse-raw";

/// Exit codes: 0 done or capped, 1 usage or I/O, 2 blocked by HSE, 3 locked, 4 failures,
/// 5 the push to the VPS failed.
pub const EXIT_LOCKED: i32 = 3;

#[derive(Parser, Debug)]
#[command(
    name = "hse-pull",
    version,
    about = "Pull HSE's register JSON into a local raw store"
)]
pub struct Cli {
    /// The store's root.
    #[arg(long, env = "HSE_RAW_STORE", default_value = DEFAULT_STORE, global = true)]
    store: PathBuf,
    /// The most requests this run makes (search pages first, then details).
    #[arg(long, default_value_t = 1500, global = true)]
    max_requests: u32,
    /// List notices (search pages) but leave their detail calls pending for a later run.
    #[arg(long, global = true)]
    notices_search_only: bool,
    /// Skip the NAS backup after the run.
    #[arg(long, global = true)]
    no_backup: bool,
    /// After a successful run, push the store to the VPS (see `push`).
    #[arg(long, global = true)]
    push: bool,
    /// The rsync destination for the push (an SSH alias with the restricted key).
    #[arg(long, env = "HSE_PUSH_TARGET", default_value = push::DEFAULT_TARGET, global = true)]
    push_target: String,
    /// The NAS directory the store is copied to.
    #[arg(long, default_value = DEFAULT_NAS, global = true)]
    nas_dir: PathBuf,
    #[arg(long, hide = true, global = true)]
    cases_api: Option<String>,
    #[arg(long, hide = true, global = true)]
    notices_api: Option<String>,
    #[arg(long, hide = true, default_value_t = 3000, global = true)]
    pace_ms: u64,
    #[arg(long, hide = true, default_value_t = 30_000, global = true)]
    timeout_ms: u64,
    /// Comma-separated retry delays in ms.
    #[arg(long, hide = true, default_value = "10000,30000", global = true)]
    retry_delays_ms: String,
    #[command(subcommand)]
    command: Cmd,
}

#[derive(Subcommand, Debug)]
enum Cmd {
    /// Walk the cases' current register and the notices back to the cut-off, then fetch the new records' details.
    CatchUp {
        /// Notices from this date.
        #[arg(long, default_value = "2024-11-01")]
        notices_since: String,
    },
    /// The nightly run: new records, and re-fetches of the last 30 days'.
    Update,
    /// Counts, cursors and the last run (read-only).
    Status,
    /// Push the store to the VPS (no HSE request): files first, index.jsonl last.
    Push,
}

pub fn main_with_args<I, T>(args: I) -> i32
where
    I: IntoIterator<Item = T>,
    T: Into<std::ffi::OsString> + Clone,
{
    let cli = match Cli::try_parse_from(args) {
        Ok(c) => c,
        Err(e) => {
            let _ = e.print();
            return if e.use_stderr() { 1 } else { 0 };
        }
    };
    match run(cli) {
        Ok(code) => code,
        Err(msg) => {
            eprintln!("hse-pull: {msg}");
            1
        }
    }
}

fn run(cli: Cli) -> Result<i32, String> {
    if let Cmd::Status = cli.command {
        return status(&cli.store).map(|()| 0);
    }
    if let Cmd::Push = cli.command {
        // Under the lock: a run appends index lines for files pass 1 may have missed.
        let lock_file = open_lock(&cli.store)?;
        let mut lock = fd_lock::RwLock::new(lock_file);
        let Ok(_guard) = lock.try_write() else {
            eprintln!(
                "hse-pull: a run holds {}; push later",
                cli.store.join(".lock").display()
            );
            return Ok(EXIT_LOCKED);
        };
        return Ok(run_push(&cli.store, &cli.push_target, None));
    }
    let store =
        Store::open(&cli.store).map_err(|e| format!("opening {}: {e}", cli.store.display()))?;

    let lock_file = open_lock(&cli.store)?;
    let mut lock = fd_lock::RwLock::new(lock_file);
    let Ok(_guard) = lock.try_write() else {
        eprintln!(
            "hse-pull: another run holds {}",
            cli.store.join(".lock").display()
        );
        return Ok(EXIT_LOCKED);
    };

    let started = now_rfc3339();
    let log_path = cli
        .store
        .join("runs")
        .join(format!("{}.log", started.replace(':', "")));
    let retry_delays = cli
        .retry_delays_ms
        .split(',')
        .filter(|s| !s.is_empty())
        .map(|s| s.trim().parse::<u64>().map(Duration::from_millis))
        .collect::<Result<Vec<_>, _>>()
        .map_err(|e| format!("--retry-delays-ms: {e}"))?;
    let opts = Options {
        pace: Duration::from_millis(cli.pace_ms),
        timeout: Duration::from_millis(cli.timeout_ms),
        retry_delays,
        max_requests: cli.max_requests,
    };
    let mut client = Client::new(opts, &log_path).map_err(|e| e.to_string())?;
    let mut apis = Apis::default();
    if let Some(u) = &cli.cases_api {
        apis.cases = u.trim_end_matches('/').into();
    }
    if let Some(u) = &cli.notices_api {
        apis.notices = u.trim_end_matches('/').into();
    }

    let (name, result) = {
        let mut runner = Runner::new(&store, &mut client, apis).map_err(|e| e.describe())?;
        runner.notice_details = !cli.notices_search_only;
        let (name, result) = match &cli.command {
            Cmd::CatchUp { notices_since } => {
                let since = parse_cutoff(notices_since)?;
                ("catch-up", runner.catch_up(since))
            }
            Cmd::Update => ("update", runner.update()),
            Cmd::Status | Cmd::Push => unreachable!(),
        };
        let stop = result.err();
        runner
            .finish(name, &started, stop.as_ref())
            .map_err(|e| e.describe())?;
        let summary = format!(
            "{name}: {} requests, {} files new, {} changed, {} ids pending",
            runner.client.requests,
            runner.counts.new,
            runner.counts.changed,
            runner.state.pending.len()
        );
        runner.client.note(&summary);
        println!("{summary}");
        (name, stop)
    };

    let code = match &result {
        None => {
            println!("{name}: done");
            0
        }
        Some(stop) => {
            let msg = stop.describe();
            client.note(&msg);
            if matches!(stop, Stop::Capped) {
                println!("{name}: {msg}")
            } else {
                eprintln!("hse-pull: {msg}")
            }
            stop.exit_code()
        }
    };
    if code == 0 && !cli.no_backup {
        backup(&cli.store, &cli.nas_dir);
    }
    let code = if code == 0 && cli.push {
        run_push(&cli.store, &cli.push_target, Some(&mut client))
    } else {
        code
    };
    println!("log: {}", log_path.display());
    Ok(code)
}

fn open_lock(store: &Path) -> Result<fs::File, String> {
    OpenOptions::new()
        .create(true)
        .truncate(false)
        .write(true)
        .open(store.join(".lock"))
        .map_err(|e| format!("{}: {e}", store.join(".lock").display()))
}

/// Pushes, reports, and returns the exit code (0 or 5).
fn run_push(store: &Path, target: &str, client: Option<&mut Client>) -> i32 {
    let (code, msg) = match push::push(store, target) {
        Ok(()) => (0, format!("push: {target}")),
        Err(e) => (push::EXIT_PUSH_FAILED, format!("PUSH FAILED: {e}")),
    };
    if let Some(c) = client {
        c.note(&msg);
    }
    if code == 0 {
        println!("{msg}");
    } else {
        eprintln!("hse-pull: {msg}");
    }
    code
}

fn parse_cutoff(s: &str) -> Result<Date, String> {
    hse::parse_date(s)
        .or_else(|| Date::parse(s, time::macros::format_description!("[year]-[month]-[day]")).ok())
        .ok_or_else(|| format!("not a date: {s} (dd/mm/yyyy or yyyy-mm-dd)"))
}

/// rsync the store to the NAS (never --delete). A missing NAS is a warning only.
fn backup(store: &Path, nas: &Path) {
    let parent_ok = nas.parent().is_some_and(Path::is_dir);
    if !parent_ok {
        eprintln!(
            "hse-pull: warning: NAS not reachable ({}); backup skipped",
            nas.display()
        );
        return;
    }
    if let Err(e) = fs::create_dir_all(nas) {
        eprintln!("hse-pull: warning: NAS backup skipped: {e}");
        return;
    }
    let src = format!("{}/", store.display());
    let status = Command::new("rsync")
        .args([
            "-rt",
            "--inplace",
            "--modify-window=1",
            "--exclude=.lock",
            "--exclude=.*.tmp-*",
            &src,
        ])
        .arg(nas)
        .status();
    match status {
        Ok(s) if s.success() => println!("backup: {}", nas.display()),
        Ok(s) => eprintln!("hse-pull: warning: NAS backup failed ({s})"),
        Err(e) => eprintln!("hse-pull: warning: NAS backup failed: {e}"),
    }
}

fn count_dirs(p: &Path) -> usize {
    fs::read_dir(p)
        .map(|r| {
            r.filter_map(Result::ok)
                .filter(|e| e.path().is_dir())
                .count()
        })
        .unwrap_or(0)
}

fn status(root: &Path) -> Result<(), String> {
    if !root.is_dir() {
        println!("no store at {}", root.display());
        return Ok(());
    }
    let store = Store {
        root: root.to_path_buf(),
    };
    let state = store.load_state().map_err(|e| e.to_string())?;
    println!("store: {}", root.display());
    println!(
        "cases: {}  notices: {}",
        count_dirs(&root.join("cases")),
        count_dirs(&root.join("notices"))
    );
    println!(
        "index lines: {}",
        store.index_lines().map_err(|e| e.to_string())?
    );
    println!(
        "pending: {}  skipped: {}",
        state.pending.len(),
        state.skipped.len()
    );
    for (reg, c) in &state.catch_up {
        println!(
            "catch-up {reg}: page {} done={} oldest={}",
            c.page,
            c.done,
            c.oldest.as_deref().unwrap_or("-")
        );
    }
    if let Some(last) = &state.last_run {
        println!(
            "last run: {}",
            serde_json::to_string_pretty(last).unwrap_or_default()
        );
    }
    Ok(())
}
