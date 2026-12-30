---
session: The legislation links filter the grids
type: bugfix
status: closed
opened: 2026-12-30
closed: 2026-12-30
version: "0.4"
plan: .claude/plans/legislation-links.md   # approved 2026-12-30
outcome: success
topics: [audit]
summary: >
  The legislation page's View Related Cases / Notices now filter: the cases and notices grids serve a computed
  legislation_ids (the laws their live offences cite), filtered with jsonb_has_key from ?legislation=, with a
  chip and Show all. Spec.unsearched keeps the subquery out of global search. Also ws past two high advisories
  (dev only).
decisions:
  - what: A computed legislation_ids column, not a new filter operator or a link to Offences
    why: The existing jsonb_has_key operator and the computed-column pattern need no compiler change beyond search; the buttons keep their meaning
    result: legislation_ids (jsonb) on the cases and notices specs; additive to /api/grid rows
  - what: Spec.unsearched
    why: The SPA sends no searchColumns, so every allowed column is searched; a correlated subquery would run per row per search
    result: Global search skips unsearched columns unless searchColumns names them
  - what: The ws advisory in this session, as its own commit
    why: Left open, it stops release.sh and build.sh at the next deploy
    result: "4142c4d2, lock only; audit.sh: npm clean"
lessons:
  - "vitest needs .svelte-kit synced: after a clean, run npx svelte-kit sync before test:run"
artifacts:
  - lib/ehs_enforcement/grid/
  - frontend/src/lib/grid/
---

# Session: The legislation links filter the grids (CLOSED)

## Problem

`2026-12-30-help-pages` F1: on a legislation page, **View Related Cases** and **View Related Notices** link to `/cases?legislation=<id>` and `/notices?legislation=<id>`. The grid only reads `?agency=`, so both open the whole table, unfiltered.

Cases and notices have no legislation column. The link goes through offences. A computed `legislation_ids` (jsonb) on the cases and notices grid specs, filtered with `jsonb_has_key`, adds one. A new `Spec.unsearched` keeps that subquery out of global search.

Also taken here: the npm advisory `ws` (high, via jsdom, test-only), as its own commit.

**Aim:** a legislation page's two buttons open Cases and Notices filtered to the records that cite that law, with a chip and **Show all**, as `?agency=` does today.

## Todo

- ✅ Build: `npm audit fix` for `ws` (lock only), checks, its own commit
- ✅ Build: `Spec.unsearched`, the computed `legislation_ids` on cases and notices, the backend tests
- ✅ Build: `?legislation=` in RegulatorGrid with its chip and Show all; the hidden column on cases and notices; Vitest
- ✅ Build: the help pages (reference, cases, notices) and their `verified` dates
- ✅ Verify: both mix roles, EXPLAIN on dev (read-only), all frontend checks, `audit.sh`
- ✅ Close: changelog (End users: Fixed; Security for ws), roadmap row ✅, `/sertantai:session-close`; push on your go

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
| F1 | Note | The EXPLAIN on dev used `offences_case_sequence_index` (`case_id` first), not `offences_case_id_index`. It's the same per-row index scan: 13 ms over 7,417 live cases (dev has only 1,232 offences; prod has more, but the cost is per case, through the index). | Accepted | — |
| F2 | Note | `vitest` fails every suite with `Failed to load tsconfig '$app/tsconfig'` when `.svelte-kit/` hasn't been synced since a clean. `npx svelte-kit sync` fixes it; the npm `check` script syncs, `test:run` doesn't. | Accepted, environment only; a `pretest:run` sync is a possible later change | — |

## Agent use

| Agent | Model | Task | Result |
|---|---|---|---|
| — | — | none | — |

## Outcome

**Success.** Commits: `4142c4d2` (ws), `2533a111` (the grid column), `6bb7de09` (the filter, the chip, the help).

Pass rule:
1. PASS: two new grid controller tests (filter by law, archived offence ignored, totals, the row's field). `mix test --warnings-as-errors`: admin 1,681 passed, tenant 225 passed. The conformance cases are unchanged and pass.
2. PASS: a test shows that global search skips `legislation_ids` unless `searchColumns` names it.
3. PASS: Vitest for `legislationFilters` and three cases-page tests (chip with title, fallback, non-uuid). All frontend checks pass (575 tests; lint 0 errors).
4. PASS: compile, format, credo strict, `ash.codegen --check`, dialyzer, sobelow and deps audit.
5. PASS: `audit.sh`, npm clean and mix clean.
6. PASS: EXPLAIN ANALYZE on dev (read-only transaction) took 13 ms over 7,417 cases, an index scan per row and no offences seq scan (F1).
7. PASS: the help contract test (10). `reference`, `cases` and `notices` say what the buttons do; `verified` is 2026-12-30.
8. NOT DONE: Jason's click-through in dev waits for the next deploy.

Docs: the help pages (the `covers` rule) and the grid moduledocs (`Registry`, `Spec`). For other apps, the grid rows gain `legislation_ids`. It's additive, and no other repo reads `/api/grid`.

Changelog: Fixed (end users, with the API note) and Security (dev-only ws). Roadmap row ✅.
