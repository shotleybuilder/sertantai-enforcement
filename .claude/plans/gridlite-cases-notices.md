# Plan: gridlite for cases and notices (resumes `2026-12-28-gridlite-cases-notices`)

**Type:** `feature` · **Version:** `"0.4"`, the Should row "Gridlite for cases and notices" (added 2026-12-28)
**Aim:** cases and notices run on `svelte-gridlite-kit` with the HTTP adapter, served by an enforcement grid server, so the server filters, sorts, groups and pages.

## Context

You asked me to check the libraries, since gridlite may supersede the ones this repo uses. **It does.**
- `@shotleybuilder/svelte-gridlite-kit` is the rewrite of `@shotleybuilder/svelte-table-kit` (its README: "Forked from svelte-table-kit v0.15.1 … a purpose-built rewrite").
- `@shotleybuilder/svelte-gridlite-views` replaces `svelte-table-views-tanstack`.

**This repo today:**
- `svelte-table-kit ^0.6.0` (latest 0.15.1) and `svelte-table-views-tanstack ^0.1.2` (latest 0.1.7) drive 4 pages: data, offenders, offences, legislation. They also drive the dashboard's `RecentActivityTable`.
- Cases and notices are hand-built TanStack tables:
  - cases loads all 7.4k rows;
  - notices (60k) is a capped server search, at most 5,000 rows.

**The fleet:**
- **Compliance** runs core `1.0.0-rc.1`, `gridlite-adapter-http 0.1.0` and views `0.4.1` (localStorage `ViewStorage`), all exact pins. It has its own Elixir server for the kit's HTTP protocol (svelte-gridlite-kit#70):
  - `lib/sertantai_compliance/grid/` (Spec, Registry, Descriptor, Compiler, Query, Schema, Encode, Error): about 1,200 lines;
  - `GridController`, `GET /api/grid/:grid/:kind?d=…`;
  - vendored conformance cases.
- **Legal and SIF** use the PGLite adapter.

**Your choices (2026-12-28):** the HTTP adapter, as compliance; cases and notices first. Data, offenders, offences, legislation and the activity table follow in a later session, which then removes the old libraries.

## Approach

### 1. The grid server, ported from compliance

Into `lib/ehs_enforcement/grid/` and `lib/ehs_enforcement_web/controllers/api/grid_controller.ex`. It's a copy, adapted; compliance's repo isn't touched.

- **Registry:**
  - `cases`: the `cases` table, `base_where: "archived_at IS NULL"`. Columns: `id case_reference regulator_id offence_action_date offence_hearing_date offence_result offence_action_type offence_fine offence_costs offence_breaches agency_id offender_id url`.
  - `notices`: `notices`, `archived_at IS NULL`. Columns: `id regulator_id notice_date operative_date compliance_date offence_action_date offence_action_type offence_breaches environmental_impact notice_status agency_id offender_id url`.
  - Both have `max_page_size: 500`.
- **No view, no migration, no new grants.** The SQL names the table unqualified, so each image's role `search_path` picks the schema: the tenant reads `public` (already granted `SELECT` on cases and notices), the admin `workbench`. Agency and offender show by id, labelled in the frontend.
- **Route:** `get "/grid/:grid/:kind"` in the shared `/api` read scope (`@read_pipeline`). In the tenant image a request without a hub session is 401 (`JwtAuth`), as for `/api/tables`.
- **Caching:**
  - tenant: the ETag is `ReleaseTag.current(actor)` plus a hash of the request, with `private, no-cache` (a match is 304);
  - admin: `no-store`, as `ReleaseTag` does.
- **The Ash-only rule:** the grid compiles descriptors to raw SQL, as compliance does and as metrics already does here. That needs an exception, written into CLAUDE.md's Ash section, the same as metrics:
  - identifiers only from the allowlist, quoted;
  - every value bound;
  - LIMIT and OFFSET checked;
  - a statement timeout;
  - `base_where` always applied.
- **The notices cap:** `/api/notices` and its 5,000 cap are unchanged. The grid never answers more than 500 rows (`max_page_size`). It pages through every notice, so the cap no longer limits what you can browse. That is the point of the HTTP adapter, and it doesn't weaken the cap: no response exceeds it. I'm noting it because the cap is on the never-weaken list; your approval covers it.

### 2. Tests

- **The kit's HTTP conformance cases,** vendored as compliance does (`test/fixtures/gridlite_conformance/` with its `SOURCE`, plus a `test/support` runner): every case matches the reference results.
- **Controller tests:**
  - tenant: 401 without a session; reads `public` only; the ETag and 304;
  - admin: `no-store`;
  - an archived case or notice never appears;
  - a column outside the allowlist is rejected (400);
  - an unknown grid is 404.

### 3. Frontend

- **Pins, exact, as compliance:** `@shotleybuilder/svelte-gridlite-kit 1.0.0-rc.1`, `@shotleybuilder/gridlite-adapter-http 0.1.0`, `@shotleybuilder/svelte-gridlite-views 0.4.1` (no PGLite).
- **`$lib/grid/adapter.ts`** and **`$lib/grid/storage.ts`**, after compliance's: `createHttpAdapter({ baseUrl: PUBLIC_API_URL + '/api/grid/<name>', fetch: authFetch, storage })`, with `localStorageViewStorage` keyed by the session's org.
- **cases and notices pages:** `GridLite` replaces the hand-built tables.
  - Kept: `PageShell`/`PageHeader`; the agency chip and `?agency=` (as a default filter `agency_id = <id>` through `agencyIdFromUrl`); currency and date formatting; agency id → code labels (`loadAgencies`); the row's View link.
  - Features: filtering, sorting, grouping, pagination, global search, column visibility; saved views (`ViewSidebar`, `SaveViewModal`).
  - The notices cap banner and `searchNotices` leave the notices page; `/api/notices` stays for the agency report.
- The `cases` whole-table load stays for the reports (`fetchAllCases`) and isn't needed by the page.
- **Tests:** page tests with a mocked adapter: the grid gets the right config, `?agency=` becomes the default filter, the chip's Show all clears it. The existing cases and notices tests are rewritten for gridlite.

## Scope

- **In:**
  - `lib/ehs_enforcement/grid/*`, `GridController`, the router and their tests;
  - the conformance fixtures;
  - `frontend/package.json`;
  - `$lib/grid/*`;
  - the cases and notices pages and their tests;
  - CLAUDE.md (the grid exception to Ash-only).
- **Out:**
  - data, offenders, offences, legislation and `RecentActivityTable` (the follow-up, which removes table-kit and table-views);
  - the hub's devkit (a shared grid server would be a hub decision: parked);
  - compliance's repo;
  - offender names in the grid (needs a join or a view: parked).
- **Image role:** both. The route is shared, the tenant reads `public` and the admin `workbench`. The tenant frontend is static.
- **Cross-service:** none. A new `/api/grid/*` route is added; no existing route changes. No env change.

## Pass rule

1. The vendored conformance cases all pass against enforcement's grid.
2. The controller tests above pass in both roles (tenant 401 and the ETag; admin no-store; archived excluded; allowlist 400; unknown 404).
3. Cases and notices render `GridLite` over the HTTP adapter. `?agency=` is the default filter, and Show all clears it (page tests).
4. `/api/notices` and its cap are unchanged, and its tests pass.
5. All the backend and frontend checks pass, both roles, Dialyzer, Sobelow, the hooks.
6. Your look at cases and notices: filter, sort, group, page, a saved view, desktop and phone. Or recorded as not checked (it waits for a deploy if you're on mobile).

**The stop:**
- a conformance case that can't pass without changing the kit;
- the tenant role can't read through the grid without new grants or a migration;
- Sobelow flags the SQL (fixed only by binding or allowlisting, never by a skip);
- after the backend and cases, if the time box is spent, notices goes to a follow-up session.

## Todos

- Build: port the grid server (Spec, Registry, Descriptor, Compiler, Query, Schema, Encode, Error, GridController, route); cases and notices specs
- Build: the conformance cases and the controller tests (both roles)
- Build: frontend pins, `$lib/grid/adapter.ts` and `storage.ts`
- Build: cases on GridLite (agency labels, `?agency=` default filter, chip, views); tests
- Build: notices on GridLite; tests
- Build: CLAUDE.md, the grid exception to Ash-only
- Verify: all checks; your look (or recorded)
- Close: changelog (end users: the new grids; notices beyond 5,000); a stub for the other four tables and the old libraries' removal; `/sertantai:session-close`

## Agents

`sertantai:summariser` for long output. No review agents unless you ask. A `sertantai:code-reviewer` pass on the SQL compiler would suit, given the raw SQL; say if you want one.

## Runs that write

- Commits by path; `npm install` (`package-lock.json`).
- **Your go:** the push.
- No dev or prod DB writes, no migrations, no Docker.

## Time box

5 hours, with the stop above at the halfway point.

## Verification

- `mix test` for the grid and controller, in both roles.
- `npm run test:run` for the pages.
- Through the tunnel, the tenant vite server on 5174 against the dev tenant container: **but that container runs the old image, which has no `/api/grid`.** So a live check needs a deploy, or Phoenix from source (see the earlier admin caveat). Otherwise it rests on the tests, and your look waits for the next deploy.
