---
session: Offender Totals
type: bugfix
status: pending
opened: 2026-11-28
version: "0.4"
---

# Session: Offender Totals (PENDING)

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

## Draft todo

- ⬜ Find when the totals stopped being maintained (`git log -S update_offender_statistics`; check the scraper processors) and everything that reads them
- ⬜ Decide with Jason: keep stored totals (restore the update in the case and notice create paths, plus a backfill) or replace them with Ash aggregates from cases and notices (no stored copy to go stale; check the Electric sync and the `/offenders` frontend can carry them)
- ⬜ If the totals are stored: a backfill. **This writes to the dev DB (`sertantai_enforcement_dev`, :5434): Jason's go**
- ⬜ Verify: `/reports/offenders` and `/offenders` show real fines and counts; tests for the totals path
