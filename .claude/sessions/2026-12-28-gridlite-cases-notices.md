---
session: Gridlite for cases and notices
type: feature
status: active
opened: 2026-12-28
version: "0.4"
plan: ~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md   # approved 2026-12-28
---

# Session: Gridlite for cases and notices (ACTIVE)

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

- ⬜ Build: port the grid server (Spec, Registry, Descriptor, Compiler, Query, Schema, Encode, Error, GridController, route); cases and notices specs
- ⬜ Build: the conformance cases and the controller tests (both roles)
- ⬜ Build: frontend pins, `$lib/grid/adapter.ts` and `storage.ts`
- ⬜ Build: cases on GridLite (agency labels, `?agency=` default filter, chip, views); tests
- ⬜ Build: notices on GridLite; tests
- ⬜ Build: CLAUDE.md, the grid exception to Ash-only
- ⬜ Verify: all checks; your look (or recorded)
- ⬜ Close: changelog (end users: the new grids; notices beyond 5,000); a stub for the other four tables and the old libraries' removal; `/sertantai:session-close`

## Findings

| # | Finding | Triage | Fix |
|---|---|---|---|

## Agent use

| Agent | Task | Result |
|---|---|---|

## Dependencies

- `2026-12-28-tenant-dashboard-agencies` (the `?agency=` filter, which the gridlite pages keep)
