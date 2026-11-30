# Plan: Offender agencies update floods the DB pool (#26)

**Type:** `bugfix` · **Issue:** #26 · **Session:** new, `.claude/sessions/2026-11-29-offender-agencies-pool.md`
**Depends on:** `2026-11-28-metrics-refresh-trigger` (#22, closed). OPSS and FRA's scheduled jobs fail on this bug.

## Context

`Case`'s and `Notice`'s `create :create` end with an `after_action` that calls `update_offender_agencies/2`:
- `case.ex:381`, `:807`
- `notice.ex:321`, `:437`

Each one `spawn`s a bare process. The process calls `get_unique_agencies_for_offender/2`, which:
- reads **every** case with `list_cases` (7,205 in dev) and **every** notice with `list_notices` (41,998);
- filters both in Elixir by `offender_id`;
- runs `Ash.load(:agency)` on each match, one at a time;
- then updates the offender.

So each record a scrape creates fires two full-table reads plus N+1 loads, in parallel and unbounded. That's what runs the pool dry:
- SEPA lost penalties;
- FRA's session got stuck at `running`;
- OPSS and FRA's scheduled jobs failed.

It's also why the test log shows "owner exited" warnings. `Case` spawns in tests; `Notice` skips the update in `:test`, so its path is never tested.

Two more facts:
- `create :create` is the only action with the hook.
- The 4 tests in `test/ehs_enforcement/enforcement/agency_auto_population_test.exs` have been `@moduletag :skip` ("Issue #37") because the async update raced the tests.

**Aim:** creating a case or notice adds its agency's name to the offender's `agencies` in the same transaction: one atomic update, no spawned process, no table scan.

## Approach

1. **Reproduce (tests first).** Revive `agency_auto_population_test.exs`:
   - drop `@moduletag :skip` and the `Process.sleep`s;
   - pass `actor: test_actor()`;
   - fix the fixtures to the current API.

   Its 4 cases must fail on HEAD (recorded):
   - a case adds its agency;
   - a notice adds its agency;
   - the same agency twice isn't duplicated;
   - two agencies are both kept.

   Add 1 source check: no `spawn` in `case.ex` or `notice.ex`.
2. **Fix.**
   - **Offender:** a new `update :add_agency`, with argument `agency_name` (string, required). It's atomic: the `agencies` array gains the name only if it's missing, done in SQL with an `atomic_update` expression (e.g. `fragment("array(SELECT DISTINCT unnest(array_append(?, ?)) ORDER BY 1)", agencies, ^arg(:agency_name))`). So two creates for one offender, running in parallel, can't lose each other's agency. It goes under the existing Offender update policies. If `:by_default` refuses the scrape actors, use the same policy as `:update`.
   - **Case and Notice `:create` `after_action`:**
     - read the record's agency name: `Ash.get(Agency, record.agency_id, actor: context.actor)`, a single-row get;
     - call `:add_agency` on the offender (`Ash.Changeset.for_update` on a stub with `offender_id`, or `Ash.get` then update: whichever runs atomically);
     - return `{:ok, record}`, or `{:error, error}`, which rolls back the create. The silently dropped update was the bug, so it shouldn't stay silent.
   - **Delete** `update_offender_agencies/2` and `get_unique_agencies_for_offender/2` from both resources, and Notice's `:test` skip.
   - Leave alone the per-scraper offender-agency appends (HSE/ORR/MCA matchers). They're one-row updates and not the cause.
3. **Verify.** Both roles green, then the dev run.

## Scope

- **In:**
  - `Offender` (the new `:add_agency` action);
  - `Case` and `Notice` `:create` (the after_action and the deleted helpers);
  - `agency_auto_population_test.exs`.
- **Out:**
  - backfilling the 3,683 dev offenders with empty `agencies` (`mix populate_offender_agencies` exists; a Finding, not this session);
  - the scrapers' own offender-agency appends;
  - #27 `bulk_create`, #28 MCA, #23 HSE DNS;
  - pool size config;
  - the frontend.
- **Image roles:** the admin image does the writes. The tenant run must stay green: it compiles the resources, and Offender's new action needs no tenant policy.
- **Cross-service:** none.
- **Migration:** none expected (a new action, no new attribute). Confirm with `mix ash.codegen --check`.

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

## Todos (phases of `bugfix`)

- ⬜ Reproduce: revive `agency_auto_population_test.exs` (4) + no-spawn check; fail on HEAD
- ⬜ Fix: Offender `:add_agency` (atomic); Case/Notice after_action calls it inline; delete the spawn helpers
- ⬜ Verify: both roles green, ownership warnings counted; codegen check, format, credo, warnings
- ⬜ Verify: push (Jason's go), both CI test jobs green
- ⬜ Verify in dev: SEPA, FRA and OPSS jobs once each (Jason's go)
- ⬜ Close (#26 comment, Jason's go)

## Agents

`summariser` (Haiku) for long test or dev logs if needed. No Fable agents.

## Runs that write (each needs Jason's go)

1. Pushes to GitHub.
2. The dev run: a backup, then 3 real scrape jobs (SEPA, FRA, OPSS) writing to `sertantai_enforcement_dev`.
3. #26: a closing comment.

## Time box

2–3 hours.
