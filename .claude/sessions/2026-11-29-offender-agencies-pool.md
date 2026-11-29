---
session: Offender agencies pool flood
type: bugfix
status: active
opened: 2026-11-29
plan: ~/.claude/plans/greedy-wobbling-yao.md   # approved 2026-11-29; copied to .claude/plans/ at close
issue: "#26"
depends_on: 2026-11-28-metrics-refresh-trigger
---

# Session: Offender agencies pool flood (ACTIVE)

## Problem

`Case`'s and `Notice`'s `create :create` after_action calls `update_offender_agencies/2`, which `spawn`s a bare process per record. That process reads **every** case (7,205 in dev) and **every** notice (41,998), filters them in Elixir by offender, loads each match's agency one at a time (N+1), then updates the offender. A scrape fires one of these per record, in parallel and unbounded. That runs the DB pool dry:
- SEPA loses penalties;
- FRA's session is stuck at `running`;
- the OPSS and FRA scheduled jobs fail (#22's dev run);
- the test log fills with ownership warnings.

Plan: `~/.claude/plans/greedy-wobbling-yao.md`, approved 2026-11-29.

## Todo

- ⬜ Reproduce: revive `agency_auto_population_test.exs` (4) + no-spawn check; fail on HEAD
- ⬜ Fix: Offender `:add_agency` (atomic); Case/Notice after_action calls it inline; delete the spawn helpers
- ⬜ Verify: both roles green, ownership warnings counted; codegen check, format, credo, warnings
- ⬜ Verify: push (Jason's go), both CI test jobs green
- ⬜ Verify in dev: SEPA, FRA and OPSS jobs once each (Jason's go)
- ⬜ Close (#26 comment, Jason's go)

## Pass rule (fixed)

1. The 4 revived tests and the source check fail on HEAD (recorded) and pass after.
2. `grep -n "spawn\|get_unique_agencies_for_offender" lib/ehs_enforcement/enforcement/resources/{case,notice}.ex` finds nothing.
3. Both roles have 0 failures (admin ≥ 1,200 + the 5 new tests; tenant ≥ 37).
   - The admin test log has no "owner exited" or ownership warning from `update_offender_agencies` (counted before and after).
   - CI's `Test admin` and `Test tenant` are green on the final pushed commit.
4. `mix ash.codegen --check` reports no pending migration.
5. **Dev (Jason's go), after a fresh backup.** One worker each for SEPA (`MonthlyScrapeSepa`) and FRA (`WeeklyScrapeFra`), then OPSS (`MonthlyScrapeOpss`):
   - 0 `connection not available` and 0 `Error updating offender agencies` in the log;
   - SEPA saves every penalty it parsed (no `Failed to save SEPA penalty: {:agency_error`);
   - the FRA and OPSS sessions end `completed` and their jobs `completed`;
   - a sampled new record's offender has its agency in `agencies`.
6. Format clean; credo on the changed lib files; no new compile warning in a changed file.

**The stop:** back to Jason if:
- the atomic `:add_agency` can't be expressed in Ash 3 without raw SQL outside a `fragment`;
- rolling back a create on an offender-update error breaks an existing scraper test that relies on the silent path;
- a dev job still runs the pool dry after this fix. That would point to a second cause, such as pool size or another spawn.

## Scope

- **In:**
  - `Offender` (a new atomic `update :add_agency`);
  - `Case` and `Notice` `create :create` (the after_action; `update_offender_agencies/2` and `get_unique_agencies_for_offender/2` deleted);
  - `test/ehs_enforcement/enforcement/agency_auto_population_test.exs`.
- **Out:**
  - backfilling the 3,683 dev offenders with empty `agencies` (`mix populate_offender_agencies`);
  - the scrapers' own offender-agency appends (HSE/ORR/MCA matchers);
  - #27, #28, #23;
  - pool size config;
  - the frontend.
- **Image roles:** the admin image does the writes; the tenant run must stay green.
- **Cross-service:** none.

## Dependencies

- ✅ `2026-11-28-metrics-refresh-trigger` (#22): the scheduled jobs that run the dev check

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
