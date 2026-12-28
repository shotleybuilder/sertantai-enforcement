---
session: Gridlite for the other tables
type: feature
status: active
opened: 2026-12-28
version: "0.4"
plan: /var/home/jason/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md   # approved 2026-12-28
---

# Session: Gridlite for the other tables (ACTIVE)

## Problem

Cases and notices run on GridLite over the HTTP adapter (`2026-12-28-gridlite-cases-notices`: `Grid.Registry`, `$lib/grid/RegulatorGrid.svelte`). These still use `@shotleybuilder/svelte-table-kit` 0.6 and `svelte-table-views-tanstack` 0.1, which gridlite supersedes:
- the data, offenders, offences and legislation pages;
- the dashboard's `RecentActivityTable`.

**Aim:** offenders, offences and legislation run on GridLite over the HTTP adapter, Data is retired, the activity table is plain, and the two old libraries are removed.

## Explore (2026-12-28, dev, read-only)

- **Offenders' totals** are Ash aggregates, not columns. As computed correlated subqueries (the `offender_id` indexes exist), a page sorted by total fines takes about 80 ms.
- **The offences columns Parent type, Reference and Severity are always empty today.** They are Ash calculations, and `/api/tables` sends only attributes and aggregates.
- **The View links for offenders and offences go to pages that don't exist.** Legislation's `/legislation/[id]` exists.
- **The Data page shows only the latest 100 rows** (`/api/unified-data`).
- **Jason's choices:** retire Data; the activity table becomes a plain table.

## Pass rule

1. The conformance cases still pass, in both roles.
2. The new controller tests pass in both roles:
   - introspect;
   - archived rows left out;
   - offender totals count only live rows and can be sorted;
   - offence parent and severity;
   - the legislation filter.
3. Page tests show offenders, offences and legislation rendering `RegulatorGrid`. Legislation's View link goes to `/legislation/<id>`, `/data` redirects to `/cases`, and the activity table renders without a grid library.
4. `grep` finds no `svelte-table-kit`, `svelte-table-views-tanstack` or `@tanstack/svelte-table` in `frontend/src` or `package.json`.
5. All the backend and frontend checks pass: both roles, Dialyzer, Sobelow and the hooks.
6. Jason looks at the three grids and the dashboard, on desktop and phone. If he can't, it is recorded as not checked.

**The stop:**
- a computed subquery that needs a compiler change the conformance cases reject;
- an offenders sort or group that takes more than about 1 s in dev;
- Sobelow flags the SQL;
- the time box (4 h) is half spent.

## Scope

- **In:**
  - `Grid.Registry` (three entries), any compiler fix the computed columns need, and the controller tests;
  - `$lib/grid/*`;
  - the offenders, offences, legislation, data and dashboard pages, `RecentActivityTable` and their tests;
  - the nav and home links;
  - `package.json`, the lockfile, `app.css` and the TanStack doc.
- **Out:**
  - offender names on cases and notices;
  - grid totals;
  - the reports pages and `legislation/[id]`;
  - removing `/api/unified-data` or `/api/tables`;
  - offender and offence detail pages.
- **Image role:** both, through the shared `/api/grid`. No new grants.
- **Cross-service:** none. New grid names go on the existing route.

## Todo

- ⬜ Build: `Grid.Registry` entries for offenders, offences and legislation (computed totals, parent, severity); controller tests, both roles
- ⬜ Build: `RegulatorGrid` general (agency features only with `agency_id`; `detailHref`); `GridName`
- ⬜ Build: offenders, offences and legislation pages on `RegulatorGrid`; tests
- ⬜ Build: retire Data (redirect to `/cases`, nav and links, delete `unified.ts`); `RecentActivityTable` plain; tests
- ⬜ Build: remove svelte-table-kit, svelte-table-views-tanstack and `@tanstack/svelte-table`; app.css; the TanStack doc
- ⬜ Verify: all checks; your look (or recorded)
- ⬜ Close: changelog (end users: the three grids, Data retired); `/sertantai:session-close`

## Findings

| # | Finding | Triage | Fix |
|---|---|---|---|
| 1 | Offences' Parent type, Reference and Severity are always empty: `/api/tables` sends no calculations | In scope | Computed grid columns |
| 2 | Offenders' and offences' View links go to `/offenders/:id` and `/offences/:id`, which don't exist | In scope | The row detail panel |
| 3 | `/api/unified-data` has no user once Data is retired | Parked | Its removal is an `/api` route change, for a later session |

## Agent use

| Agent | Model | Task | Result |
|---|---|---|---|

## Dependencies

- `2026-12-28-gridlite-cases-notices` (closed)
