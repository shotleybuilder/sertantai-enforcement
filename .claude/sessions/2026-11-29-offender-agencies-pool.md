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
- ✅ Verify: push (Jason's go), both CI test jobs green
- ✅ Verify in dev: SEPA, FRA and OPSS jobs once each (Jason's go)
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

- Finding 2 → #29 (raised 2026-11-30).
- Finding 4 → #30 (raised 2026-11-30).
- Finding 5 → #31, Finding 6 → #32, Finding 7 → #33 (the log noise) (raised 2026-11-30).

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Major | `case.ex`, `notice.ex` `:create` | The cause: each created record spawned a process that read every case (7,205) and notice (41,998) and loaded each match's agency one by one, to rebuild one offender's `agencies`. | Take | 2a6c25c4; `agency_auto_population_test.exs` (4 revived + no-spawn check) |
| 2 | Major | `context.actor` in changes | A changeset built with `for_create/3` and no actor, then run with `Ash.create(actor: ...)`, gives changes a **nil** `context.actor`, even in a 3-arity `after_action`. The first fix hit it: 6 `notice_prefiltering_test` tests were Forbidden on `Agency.read`. The old spawn had the same bug, but failed silently. | Take here: `OffenderAgencies.add/3` reads the changeset's actor first. The 31 other `context.actor` uses in lib → #29 | 2a6c25c4 (this path only) |
| 3 | Nit | `ScrapingController.start_background_scraping` (test) | 1 ownership warning is left in the admin log, from that controller's Task, not this path. | Fact: pre-existing, not this path | — |
| 4 | Data | dev `offenders` | 3,683 offenders have empty `agencies`. Some are from updates the old spawn dropped. `mix populate_offender_agencies` exists. | Parked → #30 | — |
| 5 | Major | `SepaCoordinator.process_and_save_penalties` | Penalties that `filter_against_db` flags as updated are never saved: "10 updated → Updated 0" in this run and in #22's. New ones now all save (#22's run saved 60 of 68). | Fact: predates this fix, not #26. Parked → #31 | — |
| 6 | Major | FRA scraper | (a) 17 notices fail the `dates_logical_order` check constraint as a raw `Ecto.ConstraintError`, not a validation error; one saved FRA notice is dated `0026-08-25`. (b) With `since_date` 30 days ago, the job found 9,208 and created 5,831; the notice dates run up to 2026-10-08, so the date filter seems not to apply. | Fact: predates this fix, not #26. Parked → #32 | — |
| 7 | Nit | offender matching | Hundreds of `Offender creation failed: … normalized_name has already been taken` warnings for generic names (e.g. "Responsible Person (UPRN: 0)"). Records still save: FRA's 5,848 to process = 5,831 created + 17 (Finding 6). | Fact: predates this fix. Parked → #33 (turn the noise down) | — |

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

## Push and dev run (2026-11-30)

- **Push:** `efefd600..1db39a31`. CI run 46372134866: `Test admin` and `Test tenant` passed; Frontend and Code Quality failed as before (#19).
- **Issues:** #29 (Finding 2) and #30 (Finding 4).
- **Dev run (Jason's go):**
  - Backup: `~/Backups/sertantai-enforcement/sertantai_enforcement_dev_20261130_071503_pre26_dev_run.dump` (23 MB, 38 table-data entries, sha256 beside it).
  - Phoenix ran as `--sname enfdev` and was stopped by its port's PID.
  - Jobs:

    | Job | Id | State | Time | Session |
    |---|---|---|---|---|
    | SEPA | 64126 | completed | 3 s | 0 new, 10 "updated" (Finding 5), 181 existing |
    | FRA | 64127 | completed | 810 s | completed: 9,208 found, 5,831 created, 3,360 existing, 17 errors (Finding 6) |
    | OPSS | 64128 | completed | 36 s | completed: 409 found, 219 created, 157 existing |

  - **Log since the jobs started:** 0 `connection not available`, 0 `Error updating offender agencies`, 0 `Failed to save SEPA penalty`, 0 Forbidden, 0 ownership.
  - Sessions stuck at `running`: 0.
  - Notices went from 41,998 to 48,045. Offenders with empty `agencies` went from 3,683 to 3,598.
  - **Agencies:** for all 6,047 notices created in the run (FRA 5,831, OPSS 216), the offender's `agencies` contains the notice's agency.
