# Plan: Oban scheduled jobs: make the 12 triggers run (#22)

**Type:** `bugfix` · **Issue:** #22 · **Session:** resume the pending stub `.claude/sessions/2026-11-28-metrics-refresh-trigger.md`, re-planned. Its scope grew from 1 trigger to 12 (the 4c comment on #22), so the title becomes "Oban scheduled jobs".
**Depends on:** `2026-11-29-admin-split-actor-sweep` (4c, closed). Background jobs run as `system("oban")` via `Admin.ActorPersister`.

## Context

No scheduled scrape or metrics refresh has ever run from Oban:
- **All 12 jobs are AshOban triggers on create actions.** That's 8 on Case, 3 on Notice and 1 on Metrics.
  - A trigger is per record: its scheduler reads every row and enqueues one worker per row.
  - Each worker then crashes ("first argument of `Ash.Changeset.for_create/2-4` must be a resource module").
  - Dev `workbench.oban_jobs` holds about 63,700 discarded workers from this, including 46,110 for the HSE scrape.
- **The actions report success as an error.** Each one ends with `Ash.Changeset.add_error(... "completed: N created")`, so even a good run returns `{:error, ...}`.
- **Two bugs sit behind the triggers (4c Findings 7 and 8):**
  - the HSE actions pass a map where `ScrapeCoordinator.start_scraping_session/1` expects a keyword list, so they raise `FunctionClauseError`;
  - EA's session create (`agencies/ea.ex:97`) writes `agency: :environment_agency`, and OPSS writes `:opss`. Neither is in ScrapeSession's `one_of`, so both fail before scraping.
- **Nothing prunes `oban_jobs`,** in dev or prod.

**Aim:** each of the 12 jobs runs once on its cron, as `system("oban")`, and returns `{:ok, summary}` on success; the backlog is pruned.

## Approach

1. **Reproduce (tests first).** Write `test/ehs_enforcement/oban/scheduled_jobs_test.exs`, which must fail on HEAD. It checks:
   - the triggers: `AshOban.Info.oban_triggers/1` is `[]` for Case, Notice and Metrics, and `oban_scheduled_actions/1` lists the 12, each with its current cron and queue;
   - the cron table: `AshOban.config(domains, [plugins: [{Oban.Plugins.Cron, []}], ...])` yields exactly 12 crontab entries, each a worker module and none a `Scheduler`;
   - Metrics end to end: `perform_job` on the Metrics worker returns `:ok` (DB only, no network);
   - the session creates: ScrapeSession accepts `agency: :opss`, and EA's session params use `:ea`.
2. **Fix.**
   - In `case.ex`, `notice.ex` and `metrics.ex`, each `create :scrape_*` / `create :scheduled_refresh` becomes a generic action:
     - `action :name, :map`, with the same arguments, and `run fn input, context -> ... end`;
     - it returns `{:ok, %{created: n, updated: n, ...}}`, or `{:error, reason}` so Oban retries up to `max_attempts`;
     - the actor (`actor: context.actor`) is passed to the coordinator or agency calls that take one.
   - `oban do triggers ... end` becomes `scheduled_actions`, with `schedule :name, "<same cron>"`, `action`, `queue` (`:scraping` / `:metrics`), `max_attempts` and `worker_module_name`. The existing worker module names are kept; the `Scheduler` modules go.
   - The 11 `handle_scrape_error*` create actions are deleted. They exist only as `on_error` targets and have no other callers.
   - HSE (`:scrape_hse_cases`, `:scrape_hse_cases_deep`): build a keyword list, `[agency: :hse, max_pages:, start_page:, database:, actor: context.actor]`.
   - EA: `agencies/ea.ex` writes `agency: :ea` (session and logger metadata). ScrapeSession's `one_of` gains `:opss`. The column is `text` with no DB check constraint, so no migration is needed; confirm with `mix ash.codegen --check`.
   - Update `test/ehs_enforcement/scraping/ea/integration_test.exs:82` (tagged `:integration`) to `Ash.run_action`.
   - `config/config.exs`: plugins become `[{Oban.Plugins.Cron, []}, {Oban.Plugins.Pruner, max_age: 604_800}]`, so completed, cancelled and discarded jobs are kept 7 days (Jason's pick). Tests keep `plugins: []`.
3. **Verify.** Both roles green, then the dev run (below).

## Scope

- **In:**
  - Case's 8, Notice's 3 and Metrics' 1 scheduled job: the actions and the `oban` blocks;
  - their `handle_scrape_error*` actions (deleted);
  - `agencies/ea.ex` (the session agency) and ScrapeSession's `agency` constraint;
  - `config/config.exs` (the Pruner);
  - the new test and the EA integration test.
- **Out:**
  - #26 (the DB pool during scrapes);
  - #23 (the HSE host has no DNS, so HSE fails in dev at fetch, which is fine);
  - what each scraper scrapes and the scrape sizes (defaults stay);
  - the API/LiveView scrape paths;
  - MCA's year list;
  - the frontend;
  - `BackfillBreachData`, a plain worker that works.
- **Image roles:** admin only (Oban is compiled only there). The tenant run must stay green.
- **Cross-service:** none.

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

## Todos (phases of `bugfix`)

- ⬜ Reproduce: `scheduled_jobs_test.exs` (triggers, the crontab, the Metrics job, the EA/OPSS session agency) fails on HEAD
- ⬜ Fix: the 12 actions become generic actions under `scheduled_actions`; `handle_scrape_error*` deleted; the HSE keyword opts
- ⬜ Fix: EA session `agency: :ea`, ScrapeSession accepts `:opss`; the Pruner in `config.exs`
- ⬜ Verify: both roles green; format, credo and the warnings check; docs
- ⬜ Verify: push (Jason's go), both CI test jobs green
- ⬜ Verify in dev: each of the 12 workers once, and the Pruner (Jason's go)
- ⬜ Close

## Agents

`summariser` (Haiku) for long test or CI logs if needed. No Fable agents.

## Runs that write (each needs Jason's go)

1. Pushes to GitHub.
2. The dev run: 12 real jobs (scrapes with default sizes; FRA took ~8 minutes in 4c) writing to `sertantai_enforcement_dev`, after a fresh backup; and the Pruner deleting the old discarded jobs.
3. #22: a closing comment.

No migrations are expected (pass rule 4).

## Time box

Half a day.
