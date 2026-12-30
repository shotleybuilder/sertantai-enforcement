---
session: The legislation links filter the grids
type: bugfix
status: active
opened: 2026-12-30
version: "0.4"
plan: /var/home/jason/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md   # approved 2026-12-30
---

# Session: The legislation links filter the grids (ACTIVE)

## Problem

`2026-12-30-help-pages` F1: on a legislation page, **View Related Cases** and **View Related Notices** link to `/cases?legislation=<id>` and `/notices?legislation=<id>`. The grid only reads `?agency=`, so both open the whole table, unfiltered.

Cases and notices have no legislation column. The link goes through offences. A computed `legislation_ids` (jsonb) on the cases and notices grid specs, filtered with `jsonb_has_key`, adds one. A new `Spec.unsearched` keeps that subquery out of global search.

Also taken here: the npm advisory `ws` (high, via jsdom, test-only), as its own commit.

**Aim:** a legislation page's two buttons open Cases and Notices filtered to the records that cite that law, with a chip and **Show all**, as `?agency=` does today.

## Todo

- ⬜ Build: `npm audit fix` for `ws` (lock only), checks, its own commit
- ⬜ Build: `Spec.unsearched`, the computed `legislation_ids` on cases and notices, the backend tests
- ⬜ Build: `?legislation=` in RegulatorGrid with its chip and Show all; the hidden column on cases and notices; Vitest
- ⬜ Build: the help pages (reference, cases, notices) and their `verified` dates
- ⬜ Verify: both mix roles, EXPLAIN on dev (read-only), all frontend checks, `audit.sh`
- ⬜ Close: changelog (End users: Fixed; Security for ws), roadmap row ✅, `/sertantai:session-close`; push on your go

## Pass rule (fixed)

1. The new backend tests pass. `mix test --warnings-as-errors` passes in both roles, and so do the grid conformance cases (unchanged).
2. A test proves that global search leaves out `unsearched` columns.
3. Frontend: Vitest for `legislationFilters` and the cases chip passes, and so do all the frontend checks.
4. Backend: compile, format, credo, `ash.codegen --check` (no change), dialyzer, sobelow and deps audit all pass.
5. `audit.sh --repo enforcement`: npm 0 high/critical.
6. `EXPLAIN ANALYZE` of the filtered cases query on dev, inside BEGIN/ROLLBACK, as `postgres`: it uses `offences_case_id_index`, with no seq scan of offences per row. The time is noted.
7. The help pages' contract test passes, with `verified` updated.
8. Jason's click-through in dev after deploy, or recorded as not done.

**The stop:**
- `jsonb_has_key` can't be expressed through GridLite's starting filters;
- the EXPLAIN shows a per-row seq scan, or takes more than ~1 s;
- `npm audit fix` wants `--force` or a major bump;
- the time box, at halfway.

## Scope

- **In:**
  - `lib/ehs_enforcement/grid/{spec,compiler,registry}.ex` and the grid tests;
  - `frontend/src/lib/grid/{storage.ts,storage.test.ts,RegulatorGrid.svelte}`;
  - `frontend/src/routes/{cases,notices}/` and their tests;
  - `frontend/src/routes/help/{reference,cases,notices}/+page.md`;
  - `frontend/package-lock.json`;
  - `CHANGELOG.md` and `.claude/versions/v0.4.md`.
- **Out:**
  - the legislation detail page;
  - other `?` filters;
  - Ash resources, migrations, indexes;
  - the admin pages.
- **Image role:** both (`Grid.Registry`).
- **`/api`:** additive only. The cases and notices grid rows gain `legislation_ids`.
- **Cross-service:** none.

## Runs that write

- Commits by path.
- `npm audit fix`: the lock only.
- No dev DB writes; the EXPLAIN runs inside a rolled-back transaction.
- **Jason's go:** the push.

## Dependencies

- `2026-12-30-help-pages` (closed): F1.
- `2026-12-28-tenant-dashboard-agencies` (closed): the `?agency=` chip pattern.

## Parking list

## Findings

| # | Severity | Finding | Triage | Fix |
|---|---|---|---|---|

## Agent use

| Agent | Model | Task | Result |
|---|---|---|---|
