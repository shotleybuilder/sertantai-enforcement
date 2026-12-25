---
session: Offender Totals
type: bugfix
status: active
opened: 2026-11-28
version: "0.4"
plan: ~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md   # approved 2026-12-25 (resumed); copied to .claude/plans/ at close
---

# Session: Offender Totals (ACTIVE)

## Problem

On every one of the 30,787 offenders in `sertantai_enforcement_dev`, `total_fines`, `total_cases` and `total_notices` are **0**. The real data is in cases and notices:
- `cases`: 7,194 rows, £492,560,928.16 in `offence_fine`, across 5,320 offenders;
- `notices`: 41,678 rows, across 22,170 offenders.

The totals are meant to be maintained by `Offender.update_statistics` (`lib/ehs_enforcement/enforcement/resources/offender.ex:184`, exposed as `Enforcement.update_offender_statistics`), but **nothing calls it**. Only the duplicate-merge action (`offender.ex:~345`) recalculates totals.

Three things read these columns:
- `/reports/offenders`, ported in `2026-11-28-retire-legacy-liveviews`. It shows £0 and 0 everywhere, though its logic is right;
- `/offenders`;
- possibly `DashboardController`, `AdminController` and `Metrics`, which mention `total_fines`.

Found by Jason's browser check, 2026-11-28.

Resumed 2026-12-25. In dev now, only 44 of 35,690 live offenders have any total, though 34,806 have cases or notices (7,412 cases, 60,664 notices, £524,118,900.49 in fines). Prod's published copy has 41 of 33,057.

Jason, 2026-12-25:
- Ash aggregates, not stored totals;
- code only.

Plan: `~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md`, approved 2026-12-25. It replaces the 2026-11-28 draft todo.

## Todo

- ✅ Reproduce: aggregate and `/api/tables/offenders` totals tests (fail first)
- ✅ Fix: `Offender` aggregates, attributes and `update_statistics` out, merge recalc out; `Case`/`Notice` `offender_id` indexes
- ✅ Fix: `TablesController.rows` and `OffendersController` load the aggregates; `Enforcement` define out; tests updated
- ✅ Fix: `mix ash.codegen` migration, prefix stripped, SQL read
- ⬜ Verify: the profile's Checks; push (your go); CI green
- ⬜ Close: v0.4 row, the deploy note (the migration runs at 0.3.5's deploy), session close

## Pass rule (fixed)

1. The aggregate and tables-endpoint tests fail before the change and pass after; the merge test passes.
2. The profile's Checks all pass, including `ash.codegen --check` and `EhsEnforcement.ReleaseTest`.
3. The migration's SQL is read: it drops `total_cases`, `total_notices` and `total_fines` from `offenders`, adds the two `offender_id` indexes, and has no `prefix: "public"`.
4. Pushed, with CI green (Jason's go).

**The stop:**
- a reader needs a response-shape change;
- the generated migration touches anything else;
- the releases code needs more than the attributes change;
- 3 hours pass.

## Scope

- **In:**
  - `Offender`, `Case` and `Notice` (indexes only);
  - `Enforcement`;
  - `TablesController.rows`, `OffendersController`;
  - the migration and its snapshots;
  - the tests;
  - CHANGELOG, the v0.4 row.
- **Out:**
  - the frontend (same names);
  - `Legislation`'s stored totals;
  - the release and deploy;
  - any dev or prod DB write.
- **Image role:** both.
- **Cross-service:** none (`/api` shapes unchanged).

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Major | `offender.ex` | Nothing maintains the stored totals (`update_statistics` adds 1 to both counts and is called only by tests); 44 of 35,690 offenders have any. | Take (aggregates) | `b0a4f667`; `OffenderTotalsTest`, `TablesControllerTest` "offenders carry their real totals" |
| 2 | Major | `cases`, `notices` | No index on `offender_id`. A per-offender subquery over all offenders ran over 2 minutes (I cancelled it); grouped, it takes 77 ms. | Take (the migration adds both) | `b0a4f667`; `cases_offender_id_index`, `notices_offender_id_index` |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|

## The 2026-11-28 draft todo (superseded)

- ⏸️ (superseded by the 2026-12-25 plan) Find when the totals stopped being maintained (`git log -S update_offender_statistics`; check the scraper processors) and everything that reads them
- ⏸️ (superseded by the 2026-12-25 plan) Decide with Jason: keep stored totals (restore the update in the case and notice create paths, plus a backfill) or replace them with Ash aggregates from cases and notices (no stored copy to go stale; check the Electric sync and the `/offenders` frontend can carry them)
- ⏸️ (superseded by the 2026-12-25 plan) If the totals are stored: a backfill. **This writes to the dev DB (`sertantai_enforcement_dev`, :5434): Jason's go**
- ⏸️ (superseded by the 2026-12-25 plan) Verify: `/reports/offenders` and `/offenders` show real fines and counts; tests for the totals path

## Reproduce and fix

- **Tests first** (`b0a4f667`):
  - `test/ehs_enforcement/enforcement/offender_totals_test.exs`: live versus archived counts and fines, zeros not nils, a later case, the merge, and sort by fines;
  - two cases in `tables_controller_test.exs`: admin, and tenant (`:tenant_only`).
- **Before the change:** 4 of the totals tests and the admin tables case failed (stored zeros, and the old action). The tenant case and the merge test were added afterwards, and pass.
- **The change:**
  - `Offender`: the three attributes and `update_statistics` (with its `publish` and `define`) go, as does the merge's recalc; `aggregates` count `:cases` and `:notices` and sum `:cases.offence_fine` (default 0).
  - `Case` and `Notice`: an `offender_id` index each.
  - `TablesController.rows/2` adds aggregates, loaded per chunk (only offenders has any).
  - The offender show and the admin update load the totals.
  - `offender_test.exs`: the `update_statistics` tests go (that module is `@moduletag :skip`). `renormalise_offenders_test.exs`: the hook is now `:update`.
- **The migration** `20261225141723_offender_totals_aggregates.exs`, read:
  - it creates `cases_offender_id_index` and `notices_offender_id_index` and removes the three columns;
  - `down` restores them;
  - there is no `prefix: "public"`;
  - it has not run in dev (an agent limit); it runs at the next deploy.
- **Checks, 2026-12-25:**
  - backend: format, compile, credo, codegen `--check`, sobelow, deps-audit and dialyzer pass; admin 1,474 passed (241 skipped), with `ReleaseTest` passing; tenant 97;
  - frontend: format, lint, check, check:admin, test:run and both builds pass.

