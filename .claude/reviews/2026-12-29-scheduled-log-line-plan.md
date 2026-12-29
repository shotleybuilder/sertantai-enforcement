# Review: scheduled-log-line plan (plan standard)

- **Target:** the plan for `2026-12-29-scheduled-log-line` (#56), before approval. Copied to `.claude/plans/scheduled-log-line.md` at close.
- **Reviewer:** `sertantai:plan-reviewer` (Fable), as Jason directed on 2026-12-29 ("let the review agent pass judgment").

### Job names: take A, with `caa` corrected — Major
- Where: "Decision for review: the job names"
- Finding: Choose A. The standard's rule is "The name never changes once the digest knows it" (`SCHEDULED_JOBS.md:14`). The digest already builds `enforcement.<x>` from the legacy lines (`digest.py:552,585-588`) and registers the short names (`jobs.conf:14-19`).
  - A needs no deploy ordering and no stack rename.
  - The rename is contained: outside the three resources, only `config/config.exs:163-164` (the off workers, kept) and two tests name a worker.
  - `load_hse_raw` has `max_attempts(1)`.
  - Two corrections: the Case CAA legacy line is `caa_prosecutions` (`scheduled_scrapes.ex:101`), so the digest has never seen `enforcement.caa`; Metrics has no legacy line. The standard's own example (`enforcement.weekly_scrape_nrw`) is B's name.
- Fix: Record A. Note that `caa` won't match the legacy `caa_prosecutions`, and ask stack to correct the example.

### Step 1 relies on sync.sh, which won't copy a MISSING master — Major
- Where: Approach step 1
- Finding: `sync.sh:13-15,90` writes only adopted masters, so JOBS is MISSING here (`drift.sh:459-466`).
- Fix: Name the two `cp` commands, and drop the sync stop.

### Step 2 misses a test that pins worker names — Major
- Where: Approach step 2
- Finding: `hse_raw_schedule_test.exs:25,29` asserts `LoadHseRaw` and `ScheduledScrapeEa`. `scheduled_jobs_test.exs` names a worker only at line 119.
- Fix: List both, and give the full table of renames.

### Step 3 leaves the test design to the builder — Major
- Where: Approach step 3
- Finding: No stub mechanism is named, and no fixture for an unreadable store. Test config logs at `:warning` (`config/test.exs:64`), so the module's level must be put at `:info`. `name/1` is private, but `line/5` is public. The tenant run excludes untagged tests (`test_helper.exs:9`).
- Fix: Pin metrics and hse_raw as the run tests, derive the names through `line/5`, and state the Logger level and that the test is admin-only.

### Attach placement isn't pinned — Major
- Where: Approach step 1
- Finding: The Oban child is conditional (`application.ex:33`), and drift greps `lib` for `Sertantai.ScheduledLog.attach(`.
- Fix: State the line, inside an admin check before `Supervisor.start_link`.

### Prod deploy cost has no check — Major
- Where: "Runs that write"
- Finding: The workers have `max_attempts(3)` or more, so an orphaned job fails on each remaining attempt and logs `failed` under the old name.
- Fix: Before the deploy, read prod `oban_jobs` for jobs in flight under the old names.

### Docs and stale references — Nit
- Where: Approach step 5; the Verify todo
- Finding: The CLAUDE.md wording isn't given. "13 scheduled jobs" is still true. Verify comes before the docs build.
- Fix: Give the text, and move Verify after the docs.

## Answers (main session, 2026-12-29)

All Take, each claim checked against the code (`scheduled_scrapes.ex:101`, `sync.sh:13-15`, `hse_raw_schedule_test.exs:25,29`, the `max_attempts` lines, `config/test.exs:64`). They're folded into the approved plan: option A with an 11-row rename table, the `cp` commands, the attach line, pinned tests through `line/5`, the pre-deploy `oban_jobs` read, the docs wording, and Verify moved after the docs.
