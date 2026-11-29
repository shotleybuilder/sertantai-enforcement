---
session: Metrics Oban trigger
type: bugfix
status: pending
opened: 2026-11-29
---

# Session: Metrics Oban trigger (PENDING)

## Problem

Found in `2026-11-29-admin-split-policies` (Finding 10). `Metrics :weekly_metrics_refresh` is a record trigger whose action, `:scheduled_refresh`, is a **create**. AshOban's worker reads the record, then fails with "The first argument of `Ash.Changeset.for_create/2-4` must be a resource module". `:scheduled_refresh` also adds an error to its changeset even on success (`lib/ehs_enforcement/enforcement/resources/metrics.ex`). So the weekly metrics refresh has never run from Oban. Admin image only.

## Draft todo

- ⬜ Fix: make it a generic action run by a `scheduled_actions` entry (or a plain Oban cron worker), returning `:ok` or an error
- ⬜ Test: `Oban.Testing.perform_job` on the worker refreshes the metrics as `system("oban")`
- ⬜ Close
