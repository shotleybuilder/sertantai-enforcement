---
session: Oban scheduled jobs (the 12 AshOban triggers)
type: bugfix
status: closed
opened: 2026-11-28
closed: 2026-11-29
plan: .claude/plans/2026-11-28-metrics-refresh-trigger.md   # approved 2026-11-29 (re-plan)
issue: "#22"
depends_on: [2026-11-29-admin-split-actor-sweep]
outcome: success
summary: >
  The 12 scheduled jobs (11 scrapes and the metrics refresh) were AshOban per-record triggers on
  create actions and had never run; they are now cron-only scheduled actions on generic actions,
  each running once per tick as system("oban") and returning {:ok, summary}, with the Oban Pruner
  keeping finished jobs 7 days. The dev run ran all 12 once; the scrape failures left are #26
  (the DB pool), #23 (HSE DNS) and #28 (MCA's year list).
decisions:
  - what: scheduled_actions on generic actions, not fixed triggers
    why: a trigger is per record by design; the jobs are per tick and create rather than update
    result: 12 crontab workers, no Scheduler modules; crons, queues and worker names unchanged
  - what: the Oban Pruner with max_age 7 days (Jason's pick)
    why: nothing pruned oban_jobs; 63,700 discarded trigger jobs had built up in dev
    result: oban_jobs 63,704 to 7,201 in the dev run
  - what: a session that ends :failed fails the job
    why: the dev run showed failed scrapes as completed jobs (Finding 6)
    result: Oban retries them; MCA now retries monthly until #28
lessons:
  - Fixing the first error behind a never-run path uncovers the next one; plan a dev run with room for a fix or two (Findings 5 and 6 only showed there).
  - A "Fact, out of scope" Findings row with no owner gets lost at close; raise it (Jason caught Finding 4, now #27).
  - Retries make #26 worse; each OPSS retry re-scraped everything and left another session running.
artifacts:
  - lib/ehs_enforcement/enforcement/scheduled_scrapes.ex
  - lib/ehs_enforcement/enforcement/resources/case.ex
  - lib/ehs_enforcement/enforcement/resources/notice.ex
  - lib/ehs_enforcement/enforcement/resources/metrics.ex
  - lib/ehs_enforcement/scraping/agencies/ea.ex
  - lib/ehs_enforcement/scraping/resources/scrape_session.ex
  - config/config.exs
  - test/ehs_enforcement/oban/scheduled_jobs_test.exs
  - test/ehs_enforcement/scraping/ea/integration_test.exs
  - docs-dev/architecture/admin-production-split.md
enables:
  - "#26: the DB pool during scrapes (now the blocker for OPSS and FRA)"
  - "#28: MCA's year list"
  - "#27: Case.bulk_create success-as-error"
---

# Session: Oban scheduled jobs, the 12 AshOban triggers (CLOSED)

## Problem

No scheduled scrape or metrics refresh has ever run from Oban:
- **All 12 jobs are AshOban triggers on create actions:** 8 on Case, 3 on Notice and 1 on Metrics.
  - A trigger is per record: its scheduler reads every row and enqueues one worker per row.
  - Each worker crashes ("The first argument of `Ash.Changeset.for_create/2-4` must be a resource module").
  - Dev `workbench.oban_jobs` holds about 63,700 discarded workers from this, including 46,110 for `ScheduledScrapeHse`.
- **The actions report success as an error:** each ends with `Ash.Changeset.add_error(... "completed: N created")`.
- **Two bugs sit behind the triggers (4c Findings 7 and 8):**
  - the HSE actions pass a map to `ScrapeCoordinator.start_scraping_session/1`, which expects a keyword list;
  - EA's session create writes `agency: :environment_agency`, and OPSS writes `:opss`. Neither is in ScrapeSession's `one_of`.
- **Nothing prunes `oban_jobs`.**

First found for Metrics in `2026-11-28-admin-split-schema-spike` (Finding 9), stubbed here on 2026-11-28. Widened to all 12 in `2026-11-29-admin-split-actor-sweep` (Findings 6–8, commented on #22).

Re-planned on resume: `~/.claude/plans/greedy-wobbling-yao.md`, approved 2026-11-29. Jason's pick: add the Oban Pruner, keeping finished jobs 7 days.

## Todo

- ✅ Reproduce: `scheduled_jobs_test.exs` (triggers, the crontab, the Metrics job, the EA/OPSS session agency) fails on HEAD
- ✅ Fix: the 12 actions become generic actions under `scheduled_actions`; `handle_scrape_error*` deleted; the HSE keyword opts
- ✅ Fix: EA session `agency: :ea`, ScrapeSession accepts `:opss`; the Pruner in `config.exs`
- ✅ Verify: both roles green; format, credo and the warnings check; docs
- ✅ Verify: push (Jason's go), both CI test jobs green (run 46310189229 on 7341830c; 6b56e5cb not yet pushed)
- ✅ Verify in dev: each of the 12 workers once, and the Pruner (Jason's go); OPSS and FRA hit #26
- ✅ Close

## Pass rule (fixed)

1. `scheduled_jobs_test.exs` fails on HEAD (recorded) and passes after: 0 triggers, 12 scheduled actions, a 12-entry crontab of workers, and the Metrics job `:ok`.
2. No `add_error` reports success in the 12 actions; each returns `{:ok, map}`. `grep -n "handle_scrape_error" lib` finds nothing.
3. Both roles have 0 failures (admin ≥ 1,200, tenant ≥ 37), and CI's `Test admin` and `Test tenant` are green on the final pushed commit.
4. `mix ash.codegen --check` reports no pending migration.
5. **Dev (Jason's go):** each of the 12 workers is inserted once (`Oban.insert(Worker.new(%{}))` on the dev node).
   - Each job ends `completed`, or `retryable`/`discarded` only for an outside cause (HSE NXDOMAIN, #23), with no `for_create` error and no Forbidden.
   - The EA and OPSS sessions are created.
   - No new per-record jobs appear: the `oban_jobs` count rises by at most 12 (before pruning).
6. The Pruner runs in dev: the old discarded trigger jobs drop toward 0.
7. Format clean; credo on changed lib files; no new compile warning in a changed file; `admin-production-split.md` or `docs-dev/` gets a scheduled-jobs note if it lists the triggers.

**The stop:** back to Jason if:
- AshOban 0.5.1's `scheduled_actions` can't take generic actions with these arguments, or needs a migration;
- a dev job fails for a reason inside this scope after two fixes;
- the cron or queue of a job would have to change.

## Scope

- **In:**
  - Case's 8, Notice's 3 and Metrics' 1 scheduled job: the actions and the `oban` blocks;
  - their `handle_scrape_error*` actions (deleted);
  - `agencies/ea.ex` (the session agency) and ScrapeSession's `agency` constraint;
  - `config/config.exs` (the Pruner);
  - the new test and `scraping/ea/integration_test.exs`.
- **Out:**
  - #26 (the DB pool during scrapes);
  - #23 (the HSE host has no DNS);
  - the scrape contents and sizes;
  - the API/LiveView scrape paths;
  - MCA's year list;
  - the frontend;
  - `BackfillBreachData`.
- **Image roles:** admin only (Oban); tenant to stay green.
- **Cross-service:** none.

## Dependencies

- ✅ `2026-11-29-admin-split-actor-sweep` (4c): jobs run as `system("oban")` through `Admin.ActorPersister`

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Info | `oban` blocks | AshOban 0.5.1's scheduled actions need `domain` in the resource's `oban` block (the compile fails in `DefineActionWorkers` without it); triggers didn't | Fixed | `domain(EhsEnforcement.Enforcement)` in all three (446f825a) |
| 2 | Info | the plan | The plan said 11 `handle_*_error` actions; there were 10 (7 on Case, 3 on Notice; Metrics had none) | Fact | all 10 deleted (446f825a) |
| 3 | Low | `legislation_matcher_test.exs:364` | One full run hit a Postgres deadlock in `Legislation.create` (async tests creating the same title); the next run passed. A flake, not this change | Fact | none |
| 5 | Medium | `case.ex` HSE jobs | The dev run: both HSE jobs reached the scraper and were refused, "Invalid HSE database: cases. Supported: convictions, notices, appeals". The default `database: "cases"` was never valid; the map bug hid it | Fixed | default `"convictions"` and a test (6b56e5cb) |
| 6 | Medium | `ScheduledScrapes.summarise/2` | Mine, from 446f825a. It treated `{:ok, session}` as success even when the session ended `:failed`: the rerun HSE jobs and MCA showed `completed` with failed sessions | Fixed | a failed session gives `{:error, {:scrape_failed, job, counts}}` and Oban retries; 3 tests; checked on dev (6b56e5cb) |
| 7 | Medium | OPSS and FRA jobs (#26) | In the dev run the DB pool ran dry: OPSS failed all 3 attempts ("connection not available"), each re-scraping and leaving a session `running`; FRA failed after 428 s (cancelled after attempt 1). The pool also crashed my status-polling script once. A retry makes it worse: it re-scrapes everything | Parked: #26 (now more urgent) | none here |
| 8 | Low | MCA | Its session ended `failed`: the 2020 page returns 404 ("Failed to scrape 2020: not_found") and one case was a duplicate. With Finding 6 the MCA job now fails and retries each month until the year list is fixed | Parked: #28 | none here |
| 4 | Medium | `case.ex` `:bulk_create`, `:scrape_ea_cases_historical` | They keep the success-as-`add_error` pattern. `bulk_create` is live: `hse/case_processor.ex:527` logs "Bulk create failed" and returns an error after a successful insert. `scrape_ea_cases_historical` has no callers. Not scheduled jobs, so out of scope | Parked: #27 | none here |

## Detail

- **Reproduce (HEAD 8a195327):** `test/ehs_enforcement/oban/scheduled_jobs_test.exs` fails 7/7:
  - Case, Notice and Metrics still have triggers, and there are no scheduled actions;
  - the crontab holds `Scheduler` modules, not workers;
  - the Metrics trigger worker fails `perform_job(%{})` with `FunctionClauseError` (it wants a record's `primary_key`);
  - `scheduled_refresh` returns an error even on success;
  - ScrapeSession refuses `agency: :opss` ("atom must be one of", while `:ea` passes);
  - `agencies/ea.ex` still writes `agency: :environment_agency`.

- **Fix (446f825a):**
  - `EhsEnforcement.Enforcement.ScheduledScrapes` holds the 12 job bodies. Each returns `{:ok, %{job:, cases_created:, ...}}` or `{:error, reason}` and passes the job's actor on.
  - The resources' actions are `action :name, :map` with the same arguments and `run` calling it.
  - `oban do domain(...); scheduled_actions do schedule :name, "<cron>" ...` keeps the crons, queues, `max_attempts` and worker module names.
  - Plus the Pruner (`max_age: 604_800`), EA's `agency: :ea`, and `:opss` in ScrapeSession's `one_of`. No migration: `mix ash.codegen --check` is clean.
- **Checks:**
  - `scheduled_jobs_test` 7/7; admin 1,207 passed (Finding 3 aside); tenant 37 passed;
  - format clean; credo on the 6 changed lib files: 0 issues;
  - warnings in changed files: only the `input/1` ones in `metrics.ex` and `scrape_session.ex`, already in 4c's HEAD list;
  - `admin-production-split.md` (3 trigger mentions) updated.

- **Dev run (Jason's go, 2026-11-29 21:04–21:50):**
  - Backup first: `~/Backups/sertantai-enforcement/sertantai_enforcement_dev_20261129_210424_pre22_dev_run.dump` (35 MB, 38 table-data entries, sha256 `a06f8f4de75fff2c…`).
  - Phoenix was started for the run (`--sname enfdev`) and stopped by its port's PID afterwards.
  - Each worker was inserted once and the next waited for it: jobs 64111–64124, plus 64125 to check Finding 6.
  - Results:

    | Job | State | Note |
    |---|---|---|
    | EA | completed | |
    | NRW | completed | |
    | CAA prosecutions | completed | 7 exist |
    | ORR | completed | |
    | MCA | completed | session failed, Finding 8 |
    | SEPA | completed | |
    | CAA undertakings | completed | |
    | Metrics | completed | 6 s |
    | HSE and HSE deep | discarded on their first run (Finding 5), completed on the rerun (Finding 6) | |
    | OPSS | discarded | #26, 129 notices written |
    | FRA | cancelled after attempt 1 | #26, 57 notices written |

  - **0 Forbidden and 0 `for_create` in the log.** There were no per-record jobs: 15 rows for 15 inserts.
  - **Pruner:** `oban_jobs` 63,704 → 7,201 within minutes. The 7,197 discarded jobs left are under 7 days old (last 2026-11-28) and age out on their own.
  - Notices +186 (OPSS 129, FRA 57); cases unchanged (7,205).
  - The 5 sessions left `running` (3 OPSS, 1 FRA, and the cancelled HSE check) were set to `failed` with psql.
- **After 6b56e5cb:** `scheduled_jobs_test` 11/11, admin 1,211 passed, tenant 37 passed, format clean, credo 0 issues on the changed files.

## Outcome

Success. All 12 jobs run as scheduled actions, once per tick, as `system("oban")`.

Pass rule:
1. **PASS.** `scheduled_jobs_test.exs` failed 7/7 on HEAD 8a195327; it passes 11/11 now.
2. **PASS.** No `add_error` reports success in the 12 actions; `grep -n "handle_scrape_error" lib` finds nothing.
3. **PASS.** Admin 1,211 and tenant 37 passed, 0 failures. CI: `Test admin` and `Test tenant` green on 26cb4af6 (run 46321484495).
4. **PASS.** `mix ash.codegen --check`: no pending migration.
5. **PASS, with the outside causes recorded.** Each of the 12 ran once, with 0 `for_create` errors, 0 Forbidden, and 15 job rows for 15 inserts. The EA and OPSS sessions were created. The failures left are outside scope: OPSS and FRA on #26, HSE on #23, MCA on #28.
6. **PASS.** The Pruner took `oban_jobs` from 63,704 to 7,201.
7. **PASS.** Format is clean, credo finds 0 issues on the changed files, there are no new warnings in a changed file, and `admin-production-split.md` is updated.

- **Findings:** fixed 1, 5 and 6; facts 2 and 3; parked 4 (#27), 7 (#26) and 8 (#28).
- **Docs:** `docs-dev/architecture/admin-production-split.md`, where it named the triggers. CLAUDE.md doesn't list them, so it needed no change. No cross-service impact.
- **Knowledge:** none. No fleet topic covers Oban jobs.
- **Next:** #26, the DB pool during scrapes. It now blocks the OPSS and FRA scheduled jobs.

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| 2026-11-29 | none | — | no agents called | — | — |
