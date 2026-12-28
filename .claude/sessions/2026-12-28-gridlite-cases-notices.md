---
session: Gridlite for cases and notices
type: feature
status: closed
opened: 2026-12-28
closed: 2026-12-28
version: "0.4"
plan: .claude/plans/gridlite-cases-notices.md   # approved 2026-12-28
outcome: success
summary: >
  Gridlite supersedes svelte-table-kit and table-views. Cases and notices now run on GridLite over the HTTP
  adapter, served by GET /api/grid/:grid/:kind, ported from compliance's grid server (107 conformance cases
  pass in both roles), with a computed date for notices. A shared RegulatorGrid gives saved views, the
  ?agency= filter, agency codes, source links and row detail. All checks pass; Jason's look waits for a deploy.
decisions:
  - what: the HTTP adapter, as compliance; cases and notices first
    why: Jason, 2026-12-28; notices (60k) are too big to load in the browser
    result: GET /api/grid/:grid/:kind; the other four tables in a follow-up
  - what: a computed date column for notices
    why: each notice's date is in one of two columns, by regulator (Finding 2)
    result: c28caafd; the only addition beyond compliance's compiler
  - what: park the totals cards
    why: Jason, 2026-12-28; server paging means the browser can't sum the filtered rows
    result: pending 2026-12-28-grid-totals
lessons:
  - "Raw SQL that runs outside Ash runs outside its policies: the controller checks the image's actor itself, and CLAUDE.md names the exception."
  - "Page tests can run the real GridLite and HTTP adapter against a fake protocol server, and assert on the descriptors it sends (`$lib/grid/fake-server.ts`)."
artifacts:
  - .claude/sessions/2026-12-28-gridlite-cases-notices.md
  - .claude/plans/gridlite-cases-notices.md
  - .claude/sessions/2026-12-28-gridlite-other-tables.md
  - .claude/sessions/2026-12-28-grid-totals.md
---

# Session: Gridlite for cases and notices (CLOSED)

## Problem

Cases and notices use their own hand-built tables. Jason wants them on his svelte gridlite libraries (Jason, 2026-12-28). Gridlite isn't a dependency of this repo yet: offenders, offences and legislation use `@shotleybuilder/svelte-table-kit` with `svelte-table-views-tanstack`. The library is developed at `~/svelte-gridlite-views`. This session adopts it, with a pattern that offenders, offences and legislation can follow later.

## Libraries (Explore, 2026-12-28)

- **Gridlite supersedes both libraries here.** `@shotleybuilder/svelte-gridlite-kit` is the rewrite of `@shotleybuilder/svelte-table-kit` (its README), and `@shotleybuilder/svelte-gridlite-views` replaces `svelte-table-views-tanstack`.
- **This repo:** table-kit `^0.6.0` (latest 0.15.1) and table-views `^0.1.2` (latest 0.1.7) drive data, offenders, offences, legislation and `RecentActivityTable`. Cases and notices are hand-built TanStack tables.
- **Published:** core latest 0.14.0, next 1.0.0-rc.1; `gridlite-adapter-http` 0.1.0; views 0.4.1.
- **Fleet:**
  - compliance runs core 1.0.0-rc.1, adapter-http 0.1.0 and views 0.4.1 (exact pins), with its own Elixir server for the kit's HTTP protocol (kit#70): `lib/sertantai_compliance/grid/` plus `GridController`, about 1,200 lines, with the vendored conformance cases;
  - legal and SIF use the PGLite adapter.
- **Jason's choices:** the HTTP adapter, as compliance; cases and notices first.

## Pass rule

1. The vendored conformance cases all pass against enforcement's grid.
2. The controller tests pass in both roles: tenant 401 and the ETag; admin no-store; archived excluded; allowlist 400; unknown 404.
3. Cases and notices render `GridLite` over the HTTP adapter. `?agency=` is the default filter, and Show all clears it (page tests).
4. `/api/notices` and its cap are unchanged, and its tests pass.
5. All the backend and frontend checks pass, both roles, Dialyzer, Sobelow, the hooks.
6. Jason's look at cases and notices: filter, sort, group, page, a saved view, desktop and phone. Or recorded as not checked.

**The stop:**
- a conformance case that can't pass without changing the kit;
- the tenant role can't read through the grid without new grants or a migration;
- Sobelow flags the SQL (fixed only by binding or allowlisting, never a skip);
- after the backend and cases, if the time box (5 h) is spent, notices goes to a follow-up.

## Scope

- **In:**
  - `lib/ehs_enforcement/grid/*`, `GridController`, the router and their tests;
  - the conformance fixtures;
  - `frontend/package.json`;
  - `$lib/grid/*`;
  - the cases and notices pages and their tests;
  - CLAUDE.md (the grid exception to Ash-only).
- **Out:**
  - data, offenders, offences, legislation and `RecentActivityTable` (a follow-up, which removes table-kit and table-views);
  - the hub devkit;
  - compliance's repo;
  - offender names in the grid.
- **Image role:** both (shared route; tenant reads `public`, admin `workbench`).
- **Cross-service:** none (a new `/api/grid/*` route; no existing route changes).

## Todo

- ✅ Build: port the grid server (Spec, Registry, Descriptor, Compiler, Query, Schema, Encode, Error, GridController, route); cases and notices specs
- ✅ Build: the conformance cases and the controller tests (both roles)
- ✅ Build: frontend pins, `$lib/grid/adapter.ts` and `storage.ts`
- ✅ Build: cases on GridLite (agency labels, `?agency=` default filter, chip, views); tests
- ✅ Build: notices on GridLite; tests
- ✅ Build: CLAUDE.md, the grid exception to Ash-only
- ✅ Verify: all checks; your look (or recorded) — the checks pass; Jason's look not done (the dev containers run the old image, with no `/api/grid`)
- ✅ Close: changelog (end users: the new grids; notices beyond 5,000); a stub for the other four tables and the old libraries' removal; `/sertantai:session-close`

## Findings

| # | Finding | Triage | Fix |
|---|---|---|---|
| 1 | The old pages' View links went to `/cases/:id` and `/notices/:id`, which don't exist (no such routes): every one was a 404. | Fix here | Gone: GridLite's row detail panel shows every served field, and the `url` column links to the regulator's own page (`d22239c5`). |
| 2 | Notices have one date in one of two columns: FRA and SEPA fill only `notice_date` (16,160 in dev), HSE only `offence_action_date` (33,469). Where both are set they agree. Sorting either column descending put the other's rows first, undated (NULLs first). | Fix here | The grid spec can serve a computed column. Notices' `date` = `COALESCE(notice_date, offence_action_date)`, and the page sorts by it (`c28caafd`, controller test). |
| 3 | The cases page's three totals cards (count, fines and costs over the filtered rows) are gone: rows now page on the server, so the browser can't sum them. The grid shows the count, and grouping with sum aggregations gives fines and costs per group. | Parked (Jason, 2026-12-28) | → pending `2026-12-28-grid-totals`. A totals strip needs an ungrouped aggregate, which the kit's protocol doesn't have (a groupSummary on a constant would do it). |
| 4 | Sobelow's `.sobelow-conf` ignores `SQL.Query`, but it's read only with `--config`; the hooks and CI run without it. Sobelow flags nothing in the grid either way. | Info | None. The grid's SQL safety rests on the compiler (allowlist, bound values) and its injection tests (`Grid.QueryTest`). |

## Build (2026-12-28)

- **Backend** (`701a07e8`, `c28caafd`): `lib/ehs_enforcement/grid/` ported from compliance (Spec, Registry, Descriptor, Compiler, Query, Schema, Encode, Error), with `GridController` and `get "/grid/:grid/:kind"` in the shared read scope.
  - The registry holds `cases` and `notices`, both `archived_at IS NULL` and capped at 500 rows a page.
  - The controller checks the actor: `Tenant.Actor` in the tenant image, `Admin.Actor` in the admin.
  - Caching: the tenant ETag is the release plus a hash of the request; the admin sends `no-store`.
  - Added beyond compliance: computed columns (Finding 2).
- **Tests:** the 107 vendored conformance cases, 14 query tests (injection, cap, timeout) and the controller tests, in both roles: admin 129, tenant 124.
- **Frontend** (`d22239c5`, `66803b43`):
  - pins gridlite-kit 1.0.0-rc.1, adapter-http 0.1.0 and views 0.4.1;
  - `$lib/grid/` holds `adapter.ts`, `storage.ts` (views under `ehs-enforcement-views:<org>`, so `endSession` clears them), `format.ts`, `fake-server.ts` (a protocol fake for page tests) and `RegulatorGrid.svelte` (runes: saved views, the `?agency=` filter and chip, agency codes, source link, row detail);
  - the cases and notices pages are now thin;
  - page tests run the real GridLite and adapter against the fake and assert the descriptors sent; a mutation check confirmed Show all's test fails when it's broken.
- **Docs:** CLAUDE.md, the grid exception to Ash-only (`5ee7bdb6`).

## Verify (2026-12-28)

- **Backend:** `mix format`, `credo --strict` (no issues), `ash.codegen --check`, Sobelow, deps-audit: all 0.
  - Admin tests: 1,652 passed (238 skipped, 48 excluded). Tenant tests: 223 passed.
  - Dialyzer flagged one unmatched return in the ported `Grid.Query` (the `SET LOCAL statement_timeout`). Fixed; it now passes.
- **Frontend:** format:check, lint (0 errors, 76 warnings, down from 79), check, check:admin, check:colours, test:run (571 passed, 33 skipped), build, build:admin: all 0.
- **Jason's look:** not done. The dev tenant container runs the old image, which has no `/api/grid`, so the grids can be seen only after a deploy, or with Phoenix run from source.

## Agent use

| Agent | Task | Result |
|---|---|---|

## Dependencies

- `2026-12-28-tenant-dashboard-agencies` (the `?agency=` filter, which the gridlite pages keep)

## Outcome

**Success.** Cases and notices run on GridLite over the HTTP adapter. It all ships with the next batched deploy, which serves `/api/grid` from both images.

Pass rule:
1. PASS: all 107 vendored conformance cases, in both roles.
2. PASS: the controller tests. Tenant: 401, archived rows left out, the ETag and 304. Admin: `no-store`, the agency filter, introspect, unknown column 400, page cap 400, unknown grid 404, the computed date.
3. PASS: the cases and notices page tests (real GridLite against the fake server): `?agency=` is the starting filter, Show all clears it.
4. PASS: `/api/notices` and its cap are unchanged, and the tables controller tests pass in both roles.
5. PASS: every check. Admin 1,652 and tenant 223 tests, Dialyzer (after one fix), Sobelow, credo, audit; and all the frontend checks (571 tests, both builds).
6. Not checked: the dev containers run the old image, so Jason's look waits for the next deploy.

- **Findings:** 1 and 2 fixed; 3 parked (`2026-12-28-grid-totals`); 4 for information.
- **Parked:** the other four tables, and removing the old libraries → `2026-12-28-gridlite-other-tables`. Offender names in the grid → that session's Explore.
- **Docs:** CLAUDE.md (the grid exception). The new `/api/grid/*` route is additive; no existing route or contract changed. nginx needs no change: its `/api/` proxy covers the route. **Stack follow-up:** `ROUTING_ARCHITECTURE.md`'s list of the enforcement SPA's reads should gain `GET /api/grid/:grid/:kind`. That edit is for a stack session. Nothing for the hub or auth.
- **Changelog:** Added (the grid features, the API for other apps), Changed (paging, no notices cap, the totals cards gone) and Fixed (the dead View links).
- **Roadmap:** the row is ✅, and rows are added for the two stubs.
