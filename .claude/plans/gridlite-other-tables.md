# Plan: gridlite for the other tables (resumes the pending stub `2026-12-28-gridlite-other-tables`)

**Type:** `feature` · **Version:** `"0.4"`, the Should row "Gridlite for the other tables" (already on the roadmap)
**Aim:** offenders, offences and legislation run on GridLite over the HTTP adapter, Data is retired, the dashboard's activity table is plain, and svelte-table-kit and svelte-table-views-tanstack are removed.

## Context

Cases and notices moved to GridLite in `2026-12-28-gridlite-cases-notices` (`Grid.Registry`, `GridController`, `$lib/grid/RegulatorGrid.svelte`). These still use `svelte-table-kit` 0.6 and `svelte-table-views-tanstack` 0.1, which gridlite supersedes, and each loads its whole table through `/api/tables/:table`:
- offenders, 33k rows;
- offences, 956;
- legislation, 2,452;
- Data, the latest 100 cases and notices from `/api/unified-data`;
- the dashboard's `RecentActivityTable`.

**Your choices (2026-12-28):** retire the Data page (Cases and Notices now hold everything), and make the activity table a plain table.

**What exploring turned up (dev, read-only):**
- **Offenders' totals** (`total_cases`, `total_notices`, `total_fines`) are Ash aggregates, not columns. As grid computed columns (correlated subqueries; `cases_offender_id_index` and `notices_offender_id_index` exist), a page sorted by total fines takes about 80 ms.
- **Offences' Parent type, Reference and Severity columns are always empty today.** They are Ash calculations, and `/api/tables` sends only attributes and aggregates (a finding). As computed columns, they come back.
- **The View links for offenders and offences go to `/offenders/:id` and `/offences/:id`, which don't exist** (as on cases before). Legislation's `/legislation/[id]` exists.

## Approach

### 1. Backend: three `Grid.Registry` entries

They go in `lib/ehs_enforcement/grid/registry.ex`. Each has `base_where: "archived_at IS NULL"` and `max_page_size: 500`. Computed SQL is fixed in the spec, as `notices.date` is.
- **`offenders`:**
  - columns: `id name company_registration_number business_type local_authority industry town county postcode first_seen_date last_seen_date`, plus three computed columns;
  - `total_cases` and `total_notices` are `(SELECT count(*) FROM "cases" c WHERE c."offender_id" = "offenders"."id" AND c."archived_at" IS NULL)`, and the same over notices;
  - `total_fines` is `COALESCE(SUM("offence_fine"), 0)` over the live cases.
- **`offences`:**
  - columns: `id offence_description offence_reference legislation_part fine sequence_number created_at legislation_id case_id notice_id`, plus computed columns;
  - `parent_type` is a `CASE`: Case, Notice or NULL;
  - `parent_reference` is the case's `case_reference` or the notice's `regulator_ref_number`, by subquery;
  - `severity_category` is a `CASE` on fine with the Ash calculation's bands (None, Low < £1,000, Medium < £10,000, High);
  - `legislation_title` comes by subquery.
- **`legislation`:**
  - stored columns only: `id legislation_title legislation_year legislation_number legislation_type total_offences total_cases total_notices first_used_date last_used_date legislation_url`.
- **Any `Compiler` or `Schema` change stays inside the conformance cases.** A computed column whose SQL names the outer table (`"offenders"."id"`) must still work in `count`, `groupCount` and `distinct`. If it doesn't, that's the stop.
- **Tests,** in `grid_controller_test.exs` for both roles:
  - per grid: introspect (the allowlist, the computed types), an archived row left out;
  - offenders: the totals count only live children; sorted by `total_fines`; filtered on `total_cases > 0`;
  - offences: parent type, reference and severity;
  - legislation: a filter on year.

### 2. Frontend

- **`RegulatorGrid` becomes general.**
  - The agency features (labels, `?agency=`, the chip) turn on only when the columns include `agency_id`.
  - A new optional `detailHref(row)` prop adds a View link column. Legislation uses it; the others get the row detail panel.
  - Its moduledoc is updated. The component stays in runes mode.
- **`offenders`, `offences` and `legislation` pages** are rewritten thin on `RegulatorGrid`, as cases is:
  - money and dates through `$lib/grid/format.ts`;
  - severity as a coloured badge, through the cell snippet or a format;
  - `GridName` in `adapter.ts` gains the three grids;
  - page tests on the fake server (`fake-server.ts`): the grid's columns and sort, and for legislation a View link to `/legislation/<id>`; offenders: no agency request is sent with `?agency=`.
- **Data is retired:**
  - `/data` becomes a redirect to `/cases`, so bookmarks still land;
  - the nav ("All data"), the home card and the dashboard link are removed or pointed at Cases;
  - `$lib/query/unified.ts` is deleted and `data/page.test.ts` replaced by a redirect test.
- **`RecentActivityTable`** becomes a plain Svelte table (same columns and formatting), with a test.
- **Removed:**
  - `@shotleybuilder/svelte-table-kit`, `svelte-table-views-tanstack` and `@tanstack/svelte-table` (only these pages use it), with its `overrides` entry;
  - the table-kit styles import in `app.css`;
  - `src/lib/TANSTACK_ARCHITECTURE.md`, deleted or rewritten as a short GridLite note;
  - each removal is checked by grep, with `npm install` updating the lockfile.
- **Kept:**
  - `/api/tables/:table` and `$lib/data/loaders`: the reports and `legislation/[id]` use them, and `ROUTING_ARCHITECTURE.md` lists the route;
  - `/api/notices`;
  - `fetchAllCases`;
  - `/api/unified-data`, now unused: its removal is parked as a finding (an `/api` route change), not done here.

## Scope

- **In:**
  - `Grid.Registry` (three entries), any compiler fix the computed subqueries need, and the controller tests;
  - `$lib/grid/*`;
  - the offenders, offences, legislation, data and dashboard pages, `RecentActivityTable` and their tests;
  - the layout nav and home links;
  - `package.json`/lock, `app.css`, the TanStack doc.
- **Out:**
  - offender names on cases and notices (parked before);
  - grid totals (`2026-12-28-grid-totals`);
  - the reports pages;
  - `legislation/[id]`;
  - removing `/api/unified-data` or `/api/tables`;
  - offender and offence detail pages.
- **Image role:** both (the shared `/api/grid` route; the tenant reads `public`, the admin `workbench`). No new grants: the tenant already reads offenders, offences and legislation.
- **Cross-service:** none. No new route (new grid names on the existing `/api/grid/:grid/:kind`), and no env change.

## Pass rule

1. The conformance cases still pass, in both roles.
2. The new controller tests pass in both roles: introspect, archived left out, offender totals live-only and sortable, offence parent and severity, legislation filter.
3. Offenders, offences and legislation render `RegulatorGrid` (page tests). Legislation's View link goes to `/legislation/<id>`; `/data` redirects to `/cases`; the activity table renders without a grid library.
4. `grep` finds no `svelte-table-kit`, `svelte-table-views-tanstack` or `@tanstack/svelte-table` in `frontend/src` or `package.json`.
5. All the backend and frontend checks pass, both roles, Dialyzer, Sobelow, the hooks.
6. Your look at the three grids and the dashboard, on desktop and phone. Or recorded as not checked (it waits for the next deploy, as before).

**The stop:**
- a computed subquery that needs a compiler change the conformance cases reject;
- an offenders sort or group above about 1 s in dev (then a view and a migration: back to you);
- Sobelow flags the SQL;
- the time box at half.

## Todos

- Build: `Grid.Registry` entries for offenders, offences and legislation (computed totals, parent, severity); controller tests, both roles
- Build: `RegulatorGrid` general (agency features only with `agency_id`; `detailHref`); `GridName`
- Build: offenders, offences and legislation pages on `RegulatorGrid`; tests
- Build: retire Data (redirect to `/cases`, nav and links, delete `unified.ts`); `RecentActivityTable` plain; tests
- Build: remove svelte-table-kit, svelte-table-views-tanstack and `@tanstack/svelte-table`; app.css; the TanStack doc
- Verify: all checks; your look (or recorded)
- Close: changelog (end users: the three grids, Data retired); `/sertantai:session-close`

## Agents

`sertantai:summariser` for long output. No review agents unless you ask.

## Runs that write

- Commits by path; `npm install`/`npm uninstall` (the lockfile).
- **Your go:** the push.
- No dev or prod DB writes, no migrations, no Docker. The dev DB is read only, for timings.

## Time box

4 hours.

## Verification

- `mix test test/ehs_enforcement/grid test/ehs_enforcement_web/controllers/api/grid_controller_test.exs`, in both roles.
- `npm run test:run`, then the full checks.
- A read-only `EXPLAIN ANALYZE` in dev of the offenders sort by `total_fines` and of a group by `industry`, both under 1 s.
- A live look waits for the next deploy (the dev containers run the old image).
