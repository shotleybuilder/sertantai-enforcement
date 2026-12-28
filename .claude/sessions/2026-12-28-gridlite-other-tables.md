---
session: Gridlite for the other tables
type: feature
status: pending
opened: 2026-12-28
version: "0.4"
plan: none yet
---

# Session: Gridlite for the other tables (PENDING)

## Problem

Cases and notices run on GridLite over the HTTP adapter (`2026-12-28-gridlite-cases-notices`: `Grid.Registry`, `$lib/grid/RegulatorGrid.svelte`). The data, offenders, offences and legislation pages, and the dashboard's `RecentActivityTable`, still use `@shotleybuilder/svelte-table-kit` 0.6 and `svelte-table-views-tanstack` 0.1, which gridlite supersedes.

## Todo (draft)

- ⬜ Explore: what each page needs. Offenders' totals are aggregates (a computed column or a view?); legislation's links; data's unified cases and notices (one grid or two?); the activity table (keep it a small static table?)
- ⬜ Build: a `Grid.Registry` entry and a page on `RegulatorGrid` for each, with tests (the fake server)
- ⬜ Build: remove svelte-table-kit and svelte-table-views-tanstack, and the dead loaders (`/api/tables/cases` if unused, `searchNotices`)
- ⬜ Verify: the checks; Jason's look
- ⬜ Close: changelog; `/sertantai:session-close`

## Dependencies

- `2026-12-28-gridlite-cases-notices`
