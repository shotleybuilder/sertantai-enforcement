---
session: HSE Raw Pull
type: feature
status: closed
opened: 2026-12-02
closed: 2026-12-02
plan: .claude/plans/hse-raw-pull.md   # approved 2026-12-02, after Fable review round 1
issue: "#18"
outcome: partial
summary: >
  tools/hse-pull (Rust) pulls HSE's register JSON from this PC into a gzipped,
  versioned store on the SSD with an append-only index.jsonl, backed up to the NAS;
  33 tests, systemd units installed but disabled. HSE serves it from home; the
  catch-up (cases in full, notice lists back to 2024-11-01) was still running at
  close and is carried into hse-from-prod. HSE's APIs are documented from their own apps.
decisions:
  - what: notices from 2024-11-01; the catch-up stop raised to 15,000
    why: dev's HSE notices thin out from late 2024 (Finding 1)
    result: the notice lists alone are ~1,090 pages; details deferred (Finding 8)
  - what: cases walk the whole current register, with no date cut-off
    why: HSE sorts cases by offence date, years before conviction (Finding 6)
    result: 220 cases, done
  - what: notice lists only for now (--notices-search-only)
    why: the full catch-up was ~23,000 requests, over the stop (Finding 8)
    result: ~10,900 notice detail calls left pending, a separate decision
  - what: the VPS gets the store by rsync push to a read-only mount (recommended)
    why: incremental, outbound-only, no new API surface; index.jsonl pushed last
    result: the next session's first build
lessons:
  - Read the source's real order before using a date cut-off (cases sort by offence, not conviction).
  - HSE ends a list with a null array, not []; stop at totalRows.
  - Page size is fixed at 10 (HSE's own apps send none); only reading the app's JS settled it.
  - A smoke run against the live source found two bugs the mock couldn't.
artifacts:
  - tools/hse-pull/ (crate, tests, fixtures, systemd/, install.sh, README.md)
  - docs-dev/dev/scraping/hse-api.md
  - lib/ehs_enforcement/scraping/CLAUDE.md
  - docs-dev/architecture/admin-production-split.md (v1.19)
  - .claude/reviews/2026-12-02-hse-vps-review.md, .claude/reviews/2026-12-02-hse-raw-pull-plan.md
enables:
  - 2026-12-02-hse-from-prod
  - 2026-12-01-admin-split-cutover
---

# Session: HSE Raw Pull (CLOSED)

## Problem

HSE's registers refuse the prod VPS (preflight Finding 4; `.claude/reviews/2026-12-02-hse-vps-review.md`) but answer this PC. Jason's direction (2026-12-02): pull HSE's raw JSON from this PC into a store on the SSD, the way sertantai-legal keeps legislation.gov.uk's XML; back it up to the NAS; give the app a way to read it; catch up first to prove it works, then regroup on a full backfill.

**Aim:** a small Rust tool on this PC pulls HSE's case and notice JSON for everything since dev's newest HSE records into a gzipped, versioned store on the SSD; it's backed up to the NAS; the store's format is the contract the app will read.

Plan: `~/.claude/plans/greedy-wobbling-yao.md`, approved 2026-12-02. Plan review: `.claude/reviews/2026-12-02-hse-raw-pull-plan.md` (Fable 5.2, round 1: 1 blocker, 9 majors, 2 nits, all triaged in the plan).

**Decisions (Jason, at planning):**
- Rust, as a standalone tool, not part of the app;
- the store on the SSD (`/var/mnt/ssd/sertantai-enforcement/hse-raw/`) with a NAS backup;
- a catch-up first, then regroup on the backfill;
- no linger;
- a named user agent with no contact.

## Todo

- ✅ Design: save the two reviews; record the decision in `admin-production-split.md`; the 8d and `hse-from-prod` stubs (the transfer and the read-only mount)
- ✅ Build: the crate (`hse.rs`, `client.rs`, `store.rs`, `run.rs`, `main.rs`), the NAS backup, the lock
- ✅ Test: the unit and `tiny_http` tests in §7; fmt and clippy
- ✅ Test: the first live call, then the 20-request smoke run, twice — Jason's go
- ⏸️ Run: the catch-up in capped runs — Jason's go (deferred — still running at close: notice lists on page 139 of ~1,090, then ~660 case-detail calls; carried into `2026-12-02-hse-from-prod`)
- ✅ Build: the systemd units and `install.sh` (installed, left disabled)
- ✅ Docs: the crate README (store contract, commands, install, backing out), the scraping CLAUDE.md pointer
- ✅ Close

## Pass rule (fixed)

1. `cargo fmt --check`, `cargo clippy --all-targets -- -D warnings` and `cargo test` pass, and every test named in the plan's §7 exists and passes.
2. **The first live call** (Jason's go): one `GetCaseSearchResults` page 1 with the tool's user agent from this PC, 200 with JSON.
3. **The smoke run** (Jason's go): `catch-up --max-requests 20` (cases from 2025-10-01, notices from 2024-11-01) on an empty store, then the same again.
   - The log shows every request at least 3 s apart, and no 403, 429 or non-JSON 200.
   - The files match the layout, and every `.json.gz` decompresses and parses.
   - `index.jsonl` has exactly one line per file written.
   - Run 2 adds 0 new index lines for any path run 1 wrote.
4. **The catch-up** (Jason's go, in capped runs): every register reaches `done`. `status` shows counts with dates since the cut-off. The NAS copy has the same file count as the store.
5. `systemd-analyze --user verify` passes on both units, and `systemctl --user list-timers --all` lists the timer as loaded. It's left disabled unless Jason says to enable it.
6. `git status` shows nothing under the store or `target/`. The hooks pass, and `session_index.py --check` is clean.

**The stop.** Back to Jason if:
- any live request gets 403, 429 or a non-JSON 200;
- the user agent is refused;
- the catch-up comes to more than 15,000 requests (raised from 10,000 by Jason, Finding 1);
- HSE's JSON has no id where `api.ex` expects one;
- it reaches 5 hours of session time.

## Scope

- **In:** `tools/hse-pull/`, `.gitignore`, `lib/ehs_enforcement/scraping/CLAUDE.md`, `admin-production-split.md`, `.claude/reviews/`, and the `hse-from-prod` and 8d stubs.
- **Out:**
  - the loader and `--push` (next session);
  - the note to HSE;
  - any Elixir change; the dev DB; prod;
  - a full backfill;
  - Rust in the hooks or CI;
  - the other regulators.
- **Image role:** none.
- **Cross-service:** none now. The prod transfer needs a read-only mount from the stack in 8d.

## Runs that write or reach outside (each Jason's go)

- Every live request to HSE (the first call, the smoke run, each catch-up run) and enabling the timer.
- The NAS writes, which go with each run.
- Deleting the store.
- The push.

## Parking list

Empty. The notice-details decision and the backfill (`timeframe=all`) are carried in `2026-12-02-hse-from-prod`.

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Major | the catch-up's cut-off | A data comparison (Sonnet agent, report `scratchpad/legacy-vs-dev-diff.md`) found that dev's HSE notices thin out from late 2024. Only 40 have an `offence_action_date` in 2025 or later, and the newest is 2026-10-23. So 2025-10-01 is too late a cut-off for notices. The legacy DB holds 3,548 real HSE notices that dev lacks (2019 to Sep 2025). Cases are complete in dev to 2025-10 | Jason: notices from 2024-11-01, cases from 2025-10-01; the catch-up's stop rises to 15,000 requests | The catch-up takes a cut-off per register; the legacy DB's HSE notices aren't needed |
| 2 | Minor | pass rule 5's measure | `systemctl --user list-timers --all` lists nothing for a timer that's linked but never started (it isn't loaded until something references it). `systemctl --user show` gives `LoadState=loaded`, `UnitFileState=linked`, `ActiveState=inactive` for both units, and `systemd-analyze --user verify` passes | Noted: the rule is checked with `show`, the same fact by a measure that works | |
| 3 | Note | the tests | Two first-run failures were in the tests: one counted failures that weren't consecutive, and in the other the mock's single thread held the retry behind the slow request. Fixed in the tests (all detail calls fail; a thread per request). Then 29 of 29 passed, three runs in a row | Fixed | `7cef794f` |
| 4 | Note | the git hooks and CI | They don't run cargo, so `tools/hse-pull` is checked only by hand (the README says so) | Out of scope (the plan) | |
| 5 | Note | pass rules 2–3 | First call (scratch store): 200 JSON, 211 ms, served from London; HSE accepts the tool's agent. Smoke ×2 (20 requests each): 40/40 200, no 403/429/non-JSON; 38 files, 38 index lines, every file parses; run 2 wrote no line for a run-1 path; NAS copy 38 files | PASS | |
| 6 | Major | `run.rs` catch-up | HSE sorts cases by offence date, which precedes conviction by up to years: the cut-off stopped cases after page 2 (page 2's offences 2024-09 → 2025-01). Dev's newest HSE hearing date is 2026-09-11, inside the current register's year | Fixed: cases walk the whole current register (220 rows); no history register; the store's cases cursor reopened (nothing deleted); a test added (30/30) | `3629857b` |
| 7 | Minor | the run log | It stamped each request's end, so a slow response made the gap read 2.9 s | Fixed: it stamps the start | `3629857b` |
| 8 | Major | the catch-up size (the stop) | Notices run about 15 a day (pages 1–36 cover 23 Oct back to 29 Sep 2026). Back to 2024-11-01 that's about 10,900 notices: about 1,090 search pages and 21,800 detail calls, about 23,000 requests in all, over the 15,000 stop. Notice searches take about 11 s each at HSE's end, so it's 40–70 h | Jason: cases in full, plus the notice search lists only (`--notices-search-only`, with a test, 31/31). The notice details (~21,800 calls) are a decision of their own. Notice numbers can't be walked: the 360 stored span 565,688 numbers, so the search list is the only index | `2b9cb6d8` |
| 9 | Major | `hse.rs` end of list | The catch-up stopped (exit 1, nothing stored) on cases page 23: a page past the end is `{"totalRows":220,"caseData":null}` (33 bytes), read as a changed format | Fixed: a null list is an empty page; the walk stops at `totalRows`; 2 tests (33/33); resumed | `eae73d42` |
| 10 | Note | page size (Jason asked) | With the catch-up paused at notices page 50: one request, cases page 1 plus `pageSize=50`, using the tool's agent. It returned 200 with 10 rows and 1,801 bytes, the same as without it, so HSE ignores it. Not guessed further | The walk stays at 10 rows a page; resumed | |
| 11 | Note | HSE's API (Jason asked) | The catch-up was paused. 4 requests: both front pages and both `main.*.js`. The apps send only `page` and `includeTotal`, so 10 rows a page is fixed. Found: cases take `timeframe=all` (one 10-year list, for the backfill); `GetBreachSearchResults` filters by hearing date; the apps call `WarmUp` before searching | Written up in `docs-dev/dev/scraping/hse-api.md`; resumed | |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| 2026-12-02 | general-purpose | Fable 5.2 | Why HSE refuses the VPS, and the fixes (before this session) | 98,541 | Cause: an address-based WAF rule (high confidence); options ranked. Spot-checked: 403 against 200 and the VPS's IPv4 confirmed. `.claude/reviews/2026-12-02-hse-vps-review.md` |
| 2026-12-02 | general-purpose | Sonnet 5.5 | Diff the legacy prod DB against dev `workbench` | 109,060 | Cases: dev is a superset. Notices: dev lacks 3,548 HSE and 3,633 EA. Spot-checked HSE notice dates in dev. It left its throwaway container running (plan mode blocked it); the main session stopped it |
| 2026-12-02 | reviewer | Fable 5.2 | Plan review, round 1 | 53,694 | 1 blocker, 9 majors, 2 nits, all triaged into the plan. `.claude/reviews/2026-12-02-hse-raw-pull-plan.md` |

## Outcome

**Partial:** the tool is built, tested, installed and proven live. The catch-up was still running at close.

**The pass rule:**
1. **PASS.** fmt, clippy and `cargo test` pass, 33 of 33 (12 unit tests and 21 integration tests). Every test the plan's §7 names exists, plus the cut-off stop, the end of the list, `--notices-search-only`, the NAS copy and the read-only `status`.
2. **PASS.** The first call was a 200 with JSON, in 211 ms (Finding 5).
3. **PASS.** The smoke run, twice (Finding 5). The log's 2.9 s gap came from stamping each request's end, and is fixed (Finding 7).
4. **Not yet: still running.**
   - The cases are done.
   - The notice lists are on page 139 of about 1,090.
   - No skips and no blocks so far.
   - It's checked in `2026-12-02-hse-from-prod`.
5. **PASS**, by the measure in Finding 2: `verify` is clean, and both units show `LoadState=loaded`. The timer is disabled.
6. **PASS.** `git status` is clean, the store and `target/` are untracked, the hooks pass and the index check is clean. Pushed `c56980ce..d9d65b80`, and CI passed (run 46971611607).

**Docs:**
- `docs-dev/dev/scraping/hse-api.md` (new);
- the scraping `CLAUDE.md`;
- `admin-production-split.md` v1.19;
- `tools/hse-pull/README.md`.

There's no cross-repo change yet. The VPS mount needs a stack brief, in the next session.

**Agent use:** the three rows above; none since the plan.
