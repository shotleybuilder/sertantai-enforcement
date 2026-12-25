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

- ⬜ Reproduce: aggregate and `/api/tables/offenders` totals tests (fail first)
- ⬜ Fix: `Offender` aggregates, attributes and `update_statistics` out, merge recalc out; `Case`/`Notice` `offender_id` indexes
- ⬜ Fix: `TablesController.rows` and `OffendersController` load the aggregates; `Enforcement` define out; tests updated
- ⬜ Fix: `mix ash.codegen` migration, prefix stripped, SQL read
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
| 1 | Major | `offender.ex` | Nothing maintains the stored totals (`update_statistics` adds 1 to both counts and is called only by tests); 44 of 35,690 offenders have any. | Take (aggregates) | |
| 2 | Major | `cases`, `notices` | No index on `offender_id`. A per-offender subquery over all offenders ran over 2 minutes (I cancelled it); grouped, it takes 77 ms. | Take (the migration adds both) | |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|

## The 2026-11-28 draft todo (superseded)

- ⬜ Find when the totals stopped being maintained (`git log -S update_offender_statistics`; check the scraper processors) and everything that reads them
- ⬜ Decide with Jason: keep stored totals (restore the update in the case and notice create paths, plus a backfill) or replace them with Ash aggregates from cases and notices (no stored copy to go stale; check the Electric sync and the `/offenders` frontend can carry them)
- ⬜ If the totals are stored: a backfill. **This writes to the dev DB (`sertantai_enforcement_dev`, :5434): Jason's go**
- ⬜ Verify: `/reports/offenders` and `/offenders` show real fines and counts; tests for the totals path
