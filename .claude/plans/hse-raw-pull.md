# Plan: HSE raw pull, HSE's register JSON pulled from this PC into a local store

**Type:** `feature` · **New session:** `2026-12-02-hse-raw-pull` · **Issue:** #18 (feeds 8d through `2026-12-02-hse-from-prod`)
**Version:** none. The repo has no `.claude/versions/`; that's brief #43.
**Review:** Fable 5.2 (local `reviewer`, standards `plan` and `design`), round 1 on 2026-12-02: 1 blocker, 9 majors, 2 nits. Each is triaged in "Review triage" at the end. Saved to `.claude/reviews/2026-12-02-hse-raw-pull-plan.md` at session start (the reviewer is read-only).

## Context

**Why.** HSE's two registers (`convictions.hse.gov.uk` and `notices.hse.gov.uk`) answer the prod VPS with 403. The evidence is preflight Finding 4 (`.claude/sessions/2026-12-01-admin-split-preflight.md`) and a Fable review, which is committed at session start as `.claude/reviews/2026-12-02-hse-vps-review.md`.
- The likely cause is an address-based Azure Front Door WAF rule (high confidence). The review couldn't tell a single-address block from a hosting-range or geographic one.
- The registers do answer this PC, on a UK home connection.

The design doc already names the fallback: "A PC worker is the fallback only for a regulator that blocks the VPS" (`admin-production-split.md` §0).

**Jason's direction (2026-12-02):**
- read HSE's raw data from this PC and store it as it comes, the way sertantai-legal keeps legislation.gov.uk's XML in `backend/data/cache/clml/…/data.xml.gz`;
- a simple, light tool;
- the store on the SSD, backed up to the NAS, with a way for the app to get the JSON files;
- **catch up first to prove it works, then regroup on a full backfill.**

**What we have.** Dev already holds HSE's history, parsed: 6,309 cases (newest offence date 2025-10-20) and 31,901 notices, in `workbench`. What's missing is HSE's records since then. A search row is thin (5 fields for a case, 17 for a notice), and the detail records have 28 and 23, so new records need the detail calls.

**Aim:** a small Rust tool on this PC pulls HSE's case and notice JSON for everything since dev's newest HSE records into a gzipped, versioned store on the SSD; it's backed up to the NAS; the store's format is the contract the app will read.

## Alternatives considered (the blocker)

| Route | Decision | Why |
|---|---|---|
| Ask HSE to allow the VPS | **Separately, not instead.** The note is drafted in the HSE review; Jason sends it | It may be slow or refused; HSE publishes no technical contact |
| Egress proxy or other providers' addresses | **Rejected** | Without HSE's agreement it gets round their block |
| Move the HSE scraper to a UK host | **Rejected for now** | Works only if the rule is geographic; trying hosts until one passes is evasion |
| Run today's Elixir scraper on this PC into dev `workbench`, transfer rows | **Rejected as the main route** | It parses as it fetches, so a parser bug means fetching again, and nothing keeps what HSE actually published. A raw store separates the fetch from the parse (legal's pattern) and makes re-parsing free. The existing processors still do the parsing, from the store (next session) |
| An Elixir `mix hse.pull` task with Req | **Rejected (Jason: Rust is lighter)** | It would sit in the app's code and compile into both images. Rust is one small binary outside the images, with no Phoenix config or DB |
| **A Rust raw puller on this PC (this plan)** | **Chosen** | Light, standalone, polite; the store is plain files any reader can use |

Recorded in `admin-production-split.md` (§0 and §6 row 8 8d note): HSE uses the PC-worker fallback as a raw pull.

## Approach

### 1. The tool: `tools/hse-pull/` (a Rust crate, edition 2024)

- **Toolchain:** `rust-toolchain.toml` pins `1.93.0` (installed); `Cargo.lock` is committed, as it's a binary.
- **Dependencies:**
  - `ureq` 3 (blocking, rustls; lighter than reqwest);
  - `serde`, `serde_json`, `flate2`, `sha2`, `clap` (derive), `fd-lock`, `time`.
- **Dev dependencies:** `tiny_http` (mock server) and `tempfile`.
- **Files:**
  - `src/main.rs`: the CLI (`catch-up`, `update`, `status`);
  - `src/hse.rs`: endpoints and parameters (copied from `lib/ehs_enforcement/scraping/hse/api.ex`), and reading ids, dates and `totalRows`;
  - `src/client.rs`: HTTP with the pacing, the error policy and the user agent;
  - `src/store.rs`: the layout, atomic writes, sha dedupe, versioning, the index and state;
  - `src/run.rs`: the catch-up and update logic, the cap and its order;
  - `tests/*.rs`: the integration tests against `tiny_http`.
- **Endpoints**, the same ones and parameters `api.ex` uses:
  - cases: `GetCaseSearchResults` (`timeframe=current`, then `history` if the catch-up needs it), `GetCaseById`, `GetBreachesByCaseId`, `GetLinkedCasesByCaseId`;
  - notices: `GetNotices`, `GetNoticeById`, `GetBreachesByNoticeNo`.

  Only `/api/` paths. HSE's `robots.txt` disallows `/case-results/`, `/breach-results/`, `/details/` and `/defendant-details/`, and the tool never requests them.
- **User agent:** `sertantai-enforcement-hse-pull/<version>`, honest and named, with no contact (open question 1). The first live request is a single call to check that HSE serves this agent from home. If it's refused, stop: risk 2.

### 2. The store

- **Root:** `/var/mnt/ssd/sertantai-enforcement/hse-raw/`; `--store` or `HSE_RAW_STORE` overrides it.
- **Layout:**

```
hse-raw/
  cases/<id>/case.json.gz, breaches.json.gz, linked.json.gz
  notices/<id>/notice.json.gz, breaches.json.gz
  search/<register>/<YYYY-MM-DD>/page-<n>.json.gz   # register: cases-current | cases-history | notices
  index.jsonl
  state.json
  runs/<UTC timestamp>.log
```

- **Ids → directory names:** percent-encode every byte outside `[A-Za-z0-9_-]` (so `.`, `/` and `%` are always encoded), and reject an empty id or one over 64 bytes. `.` and `..` can't survive encoding, so no id can leave the store. Today's ids are digits (`"caseNo": "4900001"`).
- **The bytes:** HSE's response body, unchanged, gzipped with a fixed header (mtime 0, no name), so the same content gives the same file. **sha256 is of the raw response bytes**, before gzip.
- **Writes:** a temp file in the same dir, fsync, then rename. If the sha equals the current file's, nothing is written. If it differs, the current file is renamed `<name>.<its fetched_at, UTC YYYYMMDDTHHMMSSZ>.json.gz` before the new one goes in, so two changes in a day still get distinct names.
- **`index.jsonl`:** one line per **write** (new or changed), never for an unchanged fetch.
  - Fields: `{ts, kind, register, id, path, sha256, bytes, change: "new"|"changed"}`.
  - `kind` is one of `search`, `case`, `case_breaches`, `case_linked`, `notice`, `notice_breaches`.
  - **It's the app's contract:** a reader takes the lines after its last-read offset to see what's new or changed.
- **`state.json`:**
  - `{version: 1, catch_up: {<register>: {page, done}}, first_seen: {<kind:id>: ts}, skipped: {<kind:id>: {status, at, tries}}, last_run: {...}}`;
  - "first seen" is written when an id's main record is first stored;
  - a skipped 4xx id is retried by `update` at most once every 7 days, and 3 tries in all.
- **`runs/*.log`:** every request (time, URL, status, bytes, elapsed, `x-azure-ref`). It holds no secrets.

### 3. Commands and policy

- **`catch-up --since <date> [--max-requests N]`**: walk each register's search pages, newest first, from `state.json`'s cursor, and store each page. Stop a register when a whole page is older than `--since` (`offenceDate` for cases, `noticeIssuedDate` for notices). Then fetch the details of every id seen that has no main record.
  - **A moving list** (HSE adds records while the walk is under way): a page-number cursor can shift. So when a register's walk ends, the tool re-reads from page 1 until it reaches a page whose ids are all stored. New arrivals are picked up and repeats are just unchanged fetches.
  - `--since` for the first run: 2025-10-01, before dev's newest HSE case (2025-10-20), so the two overlap.
- **`update [--max-requests N]`**, the nightly run:
  - read each register from page 1 until a page holds only stored ids, with at least 2 pages;
  - then the details of new ids;
  - then re-fetch the details of ids first seen in the last 30 days, oldest first.
- **`status`:** counts per kind, the newest dates, the last run and the cursors. Read-only.
- **The cap:** search pages first, then new details, then re-fetches. A cap reached mid-id finishes nothing partial: each detail file is its own unit, and the next run fetches what's missing.
- **Pacing:** one request at a time, at least 3 s apart (the scraper's `pause_between_pages_ms`). The timeout is 30 s. The default cap is 1,500 requests a run (about 75 min).
- **Errors:**
  - **403, 429, or a 200 that isn't valid JSON** (HSE's front door serves challenges and block pages as HTML, and `api.ex` already treats a non-JSON 200 as an error): stop the run at once, log it with its `x-azure-ref`, exit **2**. No retry.
  - **5xx, timeouts and connection errors:** retry twice, after 10 s and 30 s. If they still fail, skip the id (recorded in `skipped`) and go on. Five failures in a row stop the run, exit **4**.
  - **Other 4xx:** record in `skipped` and go on.
- **Exit codes:**
  - **0**: done, or the cap was reached; `status` says which;
  - **1**: a usage or I/O error;
  - **2**: blocked by HSE;
  - **3**: the lock is held by another run;
  - **4**: too many network failures.
- **Lock:** `fd-lock` on `<store>/.lock`.

### 4. The NAS backup

After each successful run, the tool runs `rsync -rt --inplace --modify-window=1` of the store to `/var/mnt/nas/sertantai-data/data/sertantai-enforcement-backups/hse-raw/` (legal's flags for the CIFS share; the folder already exists).
- It never runs with `--delete`, so a store lost on the SSD can't wipe the backup.
- If the NAS isn't mounted (autofs, so it's tried once), the backup is skipped with a warning and doesn't fail the run.
- `--no-backup` skips it.

### 5. The nightly run

- `tools/hse-pull/systemd/hse-pull.service` and `hse-pull.timer` run `hse-pull update` at 02:30, with `Persistent=true` and `RandomizedDelaySec=15m`.
- `install.sh` puts the binary in `~/.local/bin` and links the units. `install.sh --uninstall` disables them and removes the units and the binary; it leaves the store alone.
- **Linger stays off (Jason).** The timer runs only while Jason is logged in, and a missed run fires at the next login.
- **Enabling the timer is Jason's go,** after the catch-up has proved the tool.

### 6. The app's way in (the interface now; the loader next session)

- **Dev:** the Elixir app on this PC reads the store directly. Config `HSE_RAW_STORE` (default `/var/mnt/ssd/sertantai-enforcement/hse-raw`).
- **The contract:** `index.jsonl` (what's new or changed), and the gzipped JSON at each `path`.
- **The loader** (next session, `hse-raw-load`): a small `Scraping.Hse.RawStore` reader hands the files to the existing `HSE.CaseProcessor` and `NoticeProcessor`, then into `workbench`.
- **Prod** (8d, through `hse-from-prod`): the tool's `--push` (next session) rsyncs the store to the VPS. There it's mounted read-only into the admin container, which runs the same loader. That's a stack change, recorded in the 8d stub.

### 7. Tests (no live HSE)

Fixtures are **copied** from `test/fixtures/hse/api/*.json` (the seven API fixtures) into `tools/hse-pull/tests/fixtures/`, so the crate stands alone. The source is named in its README.

**Unit tests:**
- ids, dates and `totalRows` read from each fixture;
- id encoding: `.`, `..`, `a/../b`, `%2e`, empty, 65 bytes, non-ASCII. Each is either refused or encoded so it stays inside the store;
- the gzip is deterministic (the same bytes give the same file);
- sha dedupe, and versioning on a change, including twice in one second;
- the `--since` stop.

**Integration tests (`tiny_http`):**
- the happy path for each register;
- 403 → exit 2, with nothing after it requested;
- 429 → exit 2;
- a 200 with HTML → exit 2;
- a 200 with malformed JSON → exit 2;
- a 5xx, then 200 → retried and stored;
- 5xx ×3 → skipped;
- five failures in a row → exit 4;
- a timeout → retried;
- the lock already held → exit 3;
- the cap reached mid-way → exit 0, with nothing partial and the rest fetched on the next run;
- a crash between the temp file and the rename → the old file is intact, and the temp is cleaned on the next run;
- the moving list (a new record put on page 1 mid-walk → it's picked up);
- `index.jsonl` gets no line for an unchanged fetch;
- the NAS path missing → a warning and exit 0.

**Checks:** `cargo fmt --check`, `cargo clippy --all-targets -- -D warnings`, `cargo test`.

## Scope

- **In:**
  - `tools/hse-pull/` (the crate, `Cargo.lock`, `rust-toolchain.toml`, tests and fixtures, `systemd/`, `install.sh`, README);
  - `.gitignore` (`tools/hse-pull/target/`);
  - `lib/ehs_enforcement/scraping/CLAUDE.md` (a pointer);
  - `admin-production-split.md` (the decision);
  - `.claude/reviews/` (the two reviews);
  - the `hse-from-prod` and 8d stubs.
- **Out:**
  - the loader and `--push` (next session);
  - the note to HSE;
  - any Elixir change; the dev DB; prod;
  - a full backfill (regroup after the catch-up);
  - Rust in the git hooks or CI (a finding: the hooks don't run cargo);
  - the other regulators.
- **Image role:** none; the tool isn't in either image.
- **Cross-service:** none now. The prod transfer (8d) needs the stack to mount the store read-only. That's recorded, not done.

## Risks

1. **HSE blocks the home address too.** Dev scraping uses the same address, so this would cost dev's HSE access as well. Mitigations:
   - 3 s pacing, one request at a time, a cap per run, and a stop at the first block;
   - the catch-up is small (below), and is watched on its first run.
2. **The named user agent is treated differently.** `api.ex` notes that the front door blocks some spoofed browser agents; ours isn't a browser, but it's untested. The first live call is a single request. If it's refused, stop and bring the choice back to Jason; don't switch agents silently.
3. **The store is the only raw copy.** It's backed up to the NAS after each run, and it can be pulled again.
4. **The PC is off or logged out:** the data goes stale. Accepted until 8d; `status` shows the age.
5. **HSE changes the JSON:** the tool stores the bytes whatever they hold, and only ids and dates are read. A missing id field is logged, and the run stops with exit 1 (the stop rule below).

## Backing out

- `install.sh --uninstall` removes the units and the binary.
- The store and the NAS copy are removed only with Jason's go (`rm -r`).
- The crate is a revert of its commits. Nothing in the app depends on it until the loader lands.

## Size of the catch-up (an estimate, checked live on the first run)

- **Cases since 2025-10-01:** the current register (the last year) had 221 rows in the fixture. That's about 23 search pages and 221 × 3 detail calls, **about 700 requests**.
- **Notices since 2025-10-01:** unknown; the fixture's total is 30,006 in all, and dev holds 31,901. Assume 2,000–4,000. That's 200–400 pages and up to 8,000 detail calls, **about 4,000–8,400 requests**.
- **In all, about 5,000–9,000 requests, or 4–8 hours at 3 s.** That's 3–6 capped runs, which can be started back to back. The first run reports the real totals, and the plan comes back to Jason if the total is above 10,000.
- **Disk:** the API fixtures are about 1–4 KB each, so the catch-up is under 100 MB on the SSD.

## Pass rule (fixed)

1. `cargo fmt --check`, `cargo clippy --all-targets -- -D warnings` and `cargo test` pass, and every test named in §7 exists and passes.
2. **The first live call** (Jason's go): one `GetCaseSearchResults` page 1 with the tool's user agent from this PC, 200 with JSON.
3. **The smoke run** (Jason's go): `catch-up --since 2025-10-01 --max-requests 20` on an empty store, then the same again.
   - The log shows every request at least 3 s apart, and no 403, 429 or non-JSON 200.
   - The files match §2's layout, and every `.json.gz` decompresses and parses.
   - `index.jsonl` has exactly one line per file written.
   - Run 2 re-reads run 1's search pages: **0 new index lines for any path run 1 wrote** (unchanged sha). Its new lines are only for paths run 1 never fetched.
4. **The catch-up** (Jason's go, in capped runs): every register reaches `done` in `state.json`. `status` shows case and notice counts with offence and issue dates since 2025-10-01. The NAS copy has the same file count as the store.
5. `systemd-analyze --user verify` passes on both units, and `systemctl --user list-timers --all` lists `hse-pull.timer` as loaded. It's left disabled unless Jason says to enable it.
6. `git status` shows nothing under the store or `target/`. The repo hooks pass on every commit, and `session_index.py --check` is clean.

**The stop.** Back to Jason if:
- any live request gets 403, 429 or a non-JSON 200;
- the user agent is refused (risk 2);
- the catch-up comes to more than 10,000 requests;
- HSE's JSON has no id where `api.ex` expects one;
- it reaches 5 hours of session time (the catch-up runs themselves don't count).

## Open questions

1. A contact in the user agent: none for now (Jason, 2026-12-02: no linger; the agent question was clarified). **Jason decides** if HSE's answer to the note asks for one.
2. The full backfill: **Jason decides** after the catch-up.

## Todos (feature phases)

- ⬜ Design: save the two reviews; record the decision in `admin-production-split.md`; the 8d and `hse-from-prod` stubs (the transfer and the read-only mount)
- ⬜ Build: the crate (`hse.rs`, `client.rs`, `store.rs`, `run.rs`, `main.rs`), the NAS backup, the lock
- ⬜ Test: the unit and `tiny_http` tests in §7; fmt and clippy
- ⬜ Test: the first live call, then the 20-request smoke run, twice — Jason's go
- ⬜ Run: the catch-up in capped runs — Jason's go
- ⬜ Build: the systemd units and `install.sh` (installed, left disabled)
- ⬜ Docs: the crate README (store contract, commands, install, backing out), the scraping CLAUDE.md pointer
- ⬜ Close

## Agents

- The plan review: done (Fable 5.2).
- `sertantai:summariser` for long output.

## Runs that write or reach outside (each Jason's go)

- Every live request to HSE: the first call, the smoke run, each catch-up run, and enabling the timer.
- The NAS writes, which go with each run.
- Deleting the store.
- The push to GitHub.

## Time box

5 hours of session time. The catch-up runs (4–8 h) go in the background.

## Review triage (round 1)

| Finding | Sev | Triage |
|---|---|---|
| Route alternatives missing | Blocker | Fixed: "Alternatives considered", with Jason's dated direction; recorded in the design doc |
| Id check doesn't stop escape | Major | Fixed: percent-encoding (§2), with negative tests (§7) |
| Store behaviours left to the builder | Major | Fixed: sha of the raw bytes, version naming, `state.json` and `index.jsonl` schemas, first-seen, challenge = non-JSON 200, skipped retry, exit codes, cap order (§2, §3) |
| Backfill cursor on a moving list | Major | Fixed: re-read from page 1 until a page is all stored (§3), with a test |
| Backfill arithmetic and cap | Major | Changed by Jason: no full backfill now. The catch-up is sized from evidence, with a threshold of 10,000 |
| Timer claims on this host | Major | Fixed: linger off (Jason); "the next login"; rule 5 uses `verify` and `list-timers --all` |
| Smoke measure can't fail | Major | Fixed: rule 3 defines run 2 exactly. "Every request 200" is now "no 403, 429 or non-JSON" |
| Steps name no files | Major | Fixed: files per module, `ureq`, `fd-lock`, `tiny_http`, edition, toolchain pin, `Cargo.lock` (§1) |
| Negative tests thin | Major | Fixed: §7 names each case; the fixtures are copied, and their source named |
| Risks, backing out, decision record | Major | Fixed: Risks, Backing out, and the design doc in Scope |
| Unverifiable evidence | Nit | Fixed: the review is committed under `.claude/reviews/`; "confirmed" softened; legal's path corrected |
| Open question buried | Nit | Fixed: "Open questions" |
