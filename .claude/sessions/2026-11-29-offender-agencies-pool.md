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

- ✅ Reproduce: revive `agency_auto_population_test.exs` (4) + no-spawn check; fail on HEAD
- ✅ Fix: Offender `:add_agency` (atomic); Case/Notice after_action calls it inline; delete the spawn helpers
- ✅ Verify: both roles green, ownership warnings counted; codegen check, format, credo, warnings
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

- Finding 2: the nil `context.actor` sweep. Raise an issue (Jason's go).
- Finding 4: the `agencies` backfill in dev. Raise an issue, or run `mix populate_offender_agencies` (Jason's go).

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Major | `case.ex`, `notice.ex` `:create` | The cause: each created record spawned a process that read every case (7,205) and notice (41,998) and loaded each match's agency one by one, to rebuild one offender's `agencies`. | Take | 2a6c25c4; `agency_auto_population_test.exs` (4 revived + no-spawn check) |
| 2 | Major | `context.actor` in changes | A changeset built with `for_create/3` and no actor, then run with `Ash.create(actor: ...)`, gives changes a **nil** `context.actor`, even in a 3-arity `after_action`. The first fix hit it: 6 `notice_prefiltering_test` tests were Forbidden on `Agency.read`. The old spawn had the same bug, but failed silently. | Take here: `OffenderAgencies.add/3` reads the changeset's actor first. 31 other `context.actor` uses in lib may share it: Parked, raise an issue (Jason's go) | 2a6c25c4 (this path only) |
| 3 | Nit | `ScrapingController.start_background_scraping` (test) | 1 ownership warning is left in the admin log, from that controller's Task, not this path. | Fact: pre-existing, not this path | — |
| 4 | Data | dev `offenders` | 3,683 offenders have empty `agencies`. Some are from updates the old spawn dropped. `mix populate_offender_agencies` exists. | Parked: backfill, needs an owner (issue or dev run, Jason's go) | — |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|

## Reproduce and fix (2026-11-29)

- **On HEAD:** 0/5 passed. The 4 revived tests got `[]` agencies; the source check found `spawn(`. The log showed ownership errors from the spawned process.
- **Fix (2a6c25c4):**
  - `Offender :add_agency` is an `atomic_update` with a `fragment` (a sorted, distinct `array_append`) and `cast_atomic?: false`, because Ash can't cast a fragment to an array atomically.
  - `EhsEnforcement.Enforcement.OffenderAgencies.add/3` runs in both `:create` after_actions.
- **Checks:**

  | Check | Before (HEAD) | After |
  |---|---|---|
  | admin suite | 1,211 passed, 250 skipped | 1,216 passed, 246 skipped, 0 failures |
  | tenant suite | — | 37 passed |
  | ownership warnings in the admin log | 80 | 1 (Finding 3) |
  | `update_offender_agencies` errors | 13 | 0 |

  - `mix ash.codegen --check`: no pending migration.
  - Format clean.
  - Credo on the 5 changed files: 2 refactoring notes in `offender.ex`, both old (the same 2 on HEAD).
  - No compile warning in a changed file.
