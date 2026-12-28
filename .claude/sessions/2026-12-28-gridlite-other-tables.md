---
session: Gridlite for the other tables
type: feature
status: closed
opened: 2026-12-28
closed: 2026-12-28
version: "0.4"
plan: .claude/plans/gridlite-other-tables.md   # approved 2026-12-28
outcome: success
summary: >
  Offenders, offences and legislation run on GridLite over GET /api/grid, with offenders' totals and
  offences' parent, reference, severity and legislation title as computed columns. RegulatorGrid is
  general (agency features only with agency_id; link; badges). Data is retired (redirect to /cases), the
  activity table is plain, and svelte-table-kit, svelte-table-views-tanstack and @tanstack/svelte-table
  are removed. All checks pass; Jason's look waits for a deploy.
decisions:
  - what: retire the Data page
    why: Jason, 2026-12-28; it showed only the latest 100 rows, and Cases and Notices now hold every record
    result: /data redirects to /cases (f27213f5); /api/unified-data is unused, its removal parked
  - what: a plain recent-activity table
    why: Jason, 2026-12-28; a short list needs no grid
    result: f27213f5
  - what: offender totals as correlated subqueries, not a view
    why: under 200 ms in dev for sort, group and filter (33k offenders); no migration
    result: eeb35f02
lessons:
  - "A computed grid column can correlate with its row by naming the outer table (`\"offenders\".\"id\"`), since the compiler's FROM is the bare table; it then works in sort, filter, count and group."
  - "`/api/tables` sends attributes and aggregates, never calculations: a list column fed by an Ash calculation is blank there (Finding 1)."
artifacts:
  - .claude/sessions/2026-12-28-gridlite-other-tables.md
  - .claude/plans/gridlite-other-tables.md
---

# Session: Gridlite for the other tables (CLOSED)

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

- ✅ Build: `Grid.Registry` entries for offenders, offences and legislation (computed totals, parent, severity); controller tests, both roles (`eeb35f02`)
- ✅ Build: `RegulatorGrid` general (agency features only with `agency_id`; `detailHref`); `GridName` (`829e765e`; `detailHref` became `link`, a column shown as a link, and `badges` was added)
- ✅ Build: offenders, offences and legislation pages on `RegulatorGrid`; tests (`829e765e`)
- ✅ Build: retire Data (redirect to `/cases`, nav and links, delete `unified.ts`); `RecentActivityTable` plain; tests (`f27213f5`; the dashboard's Data card became an Offences card, keeping six)
- ✅ Build: remove svelte-table-kit, svelte-table-views-tanstack and `@tanstack/svelte-table`; app.css; the TanStack doc (`1d2ad64f`)
- ✅ Verify: all checks; your look (or recorded): checks pass; the look is not checked (the dev containers run the old image)
- ✅ Close: changelog (end users: the three grids, Data retired); `/sertantai:session-close`

## Findings

| # | Finding | Triage | Fix |
|---|---|---|---|
| 1 | Offences' Parent type, Reference and Severity are always empty: `/api/tables` sends no calculations | In scope | Fixed: computed grid columns (`eeb35f02`) |
| 2 | Offenders' and offences' View links go to `/offenders/:id` and `/offences/:id`, which don't exist | In scope | Fixed: the row detail panel (`829e765e`) |
| 3 | `/api/unified-data` has no user once Data is retired | Parked | Its removal is an `/api` route change. It is not in `ROUTING_ARCHITECTURE.md`, so it's for a later enforcement session (owner: Jason) |

## Agent use

| Agent | Model | Task | Result |
|---|---|---|---|

## Timings (dev, read-only, 2026-12-28)

Offenders as the grid compiles them, all three totals selected:
- sorted by `total_fines`: 162 ms;
- grouped by industry with summed fines: 64 ms;
- grouped by `total_cases`: 54 ms;
- counted on `total_notices > 3`: 87 ms.

All are under the 1 s stop.

## Outcome

**Success.**

**Pass rule:**
1. **PASS:** the conformance cases, admin (133 grid tests) and tenant (125).
2. **PASS:** the new controller tests in both roles: archived rows left out, live-only offender totals that sort, filter, count and group, offence parent, reference, severity and title, the legislation filter, and introspect types.
3. **PASS:** the page tests. The offenders, offences and legislation grids render; offenders sends no agency request with `?agency=`; the legislation title links to `/legislation/<id>`; `/data` redirects to `/cases`; the plain activity table renders.
4. **PASS:** `grep` finds none of the three packages in `frontend/src`, `tests`, `package.json` or `vite.config.ts`.
5. **PASS:**
   - backend: format, credo, `ash.codegen --check`; tests admin 1,656 (238 skipped, 49 excluded) and tenant 224; Dialyzer; Sobelow; the deps audit;
   - frontend: format, lint (0 errors, 65 warnings, from 76), check, check:admin, check:colours; test:run 550 passed and 33 skipped (the old Data tests went); both builds.
6. **Not checked:** Jason's look waits for the next batched deploy.

**Docs:**
- `frontend/src/lib/TANSTACK_ARCHITECTURE.md`: the grids, and the old kits removed;
- `.claude/session-profile.md`: the Stack line;
- CLAUDE.md's grid exception is general already.

**Cross-repo:** no new route; the new grid names go on `/api/grid/:grid/:kind`. The stack follow-up from `2026-12-28-gridlite-cases-notices` stands: `ROUTING_ARCHITECTURE.md` should list `/api/grid`.

**Changelog:** Added, Changed, Removed and Fixed entries under Unreleased. The roadmap row is ✅.

## Dependencies

- `2026-12-28-gridlite-cases-notices` (closed)
