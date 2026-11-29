---
session: Oban scheduled jobs (the 12 AshOban triggers)
type: bugfix
status: active
opened: 2026-11-28
plan: ~/.claude/plans/greedy-wobbling-yao.md   # approved 2026-11-29 (re-plan); copied to .claude/plans/ at close
issue: "#22"
depends_on: 2026-11-29-admin-split-actor-sweep
---

# Session: Oban scheduled jobs, the 12 AshOban triggers (ACTIVE)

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

- ⬜ Reproduce: `scheduled_jobs_test.exs` (triggers, the crontab, the Metrics job, the EA/OPSS session agency) fails on HEAD
- ⬜ Fix: the 12 actions become generic actions under `scheduled_actions`; `handle_scrape_error*` deleted; the HSE keyword opts
- ⬜ Fix: EA session `agency: :ea`, ScrapeSession accepts `:opss`; the Pruner in `config.exs`
- ⬜ Verify: both roles green; format, credo and the warnings check; docs
- ⬜ Verify: push (Jason's go), both CI test jobs green
- ⬜ Verify in dev: each of the 12 workers once, and the Pruner (Jason's go)
- ⬜ Close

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

## Detail

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
