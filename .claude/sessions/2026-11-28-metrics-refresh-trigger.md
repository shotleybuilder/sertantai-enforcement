---
session: Metrics Refresh Trigger
type: bugfix
status: pending
opened: 2026-11-28
issue: "#22"
---

# Session: Metrics Refresh Trigger (PENDING)

## Problem

The AshOban trigger `weekly_metrics_refresh` (`lib/ehs_enforcement/enforcement/resources/metrics.ex:277`) points at a **create** action, `:scheduled_refresh`. A trigger runs its action on each matching record, so the scheduler reads every metrics row and the worker fails on each one ("The first argument of `Ash.Changeset.for_create/2-4` must be a resource module", given an update changeset). In the step 2 spike it failed 51 times out of 51. The weekly refresh has never worked as a trigger.

Found in `2026-11-28-admin-split-schema-spike` (Finding 9). Admin image only (Oban).

## Draft todo

- ⬜ Reproduce: an ExUnit test that schedules the trigger and drains `:metrics` (Oban testing `:manual`)
- ⬜ Fix: make it an AshOban `scheduled_actions` entry (cron `0 4 * * 0`, queue `:metrics`), or a generic action; check `:scheduled_refresh`'s `add_error` on success, which looks wrong too
- ⬜ Verify: the test passes; the weekly cron schedules exactly one job
