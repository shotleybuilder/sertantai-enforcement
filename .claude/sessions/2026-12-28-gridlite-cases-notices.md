---
session: Gridlite for cases and notices
type: feature
status: pending
opened: 2026-12-28
version: "0.4"
plan: none yet
---

# Session: Gridlite for cases and notices (PENDING)

## Problem

Cases and notices use their own hand-built tables. Jason wants them on his svelte gridlite libraries (Jason, 2026-12-28). Gridlite isn't a dependency of this repo yet: offenders, offences and legislation use `@shotleybuilder/svelte-table-kit` with `svelte-table-views-tanstack`. The library is developed at `~/svelte-gridlite-views`. This session adopts it, with a pattern that offenders, offences and legislation can follow later.

## Todo (draft)

- ⬜ Explore: the gridlite packages (names, versions, published or local), their API against what cases and notices need (filters, the `?agency=` filter, sorting, grouping, saved views, the notices count cap and progressive search)
- ⬜ Plan: the dependency (an exact pin) and the migration pattern; whether offenders, offences and legislation follow here or later
- ⬜ Build: cases on gridlite; its tests
- ⬜ Build: notices on gridlite (keeping `searchNotices` and the 5,000 cap); its tests
- ⬜ Verify: the frontend checks; Jason's browser check (desktop and 390 px)
- ⬜ Close: changelog (end users); `/sertantai:session-close`

## Dependencies

- `2026-12-28-tenant-dashboard-agencies` (the `?agency=` filter, which the gridlite pages keep)
