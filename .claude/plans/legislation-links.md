# Plan: The legislation links filter the grids

**Type:** `bugfix`. **Slug:** `2026-12-30-legislation-links`. **Version:** `"0.4"`. The plan adds a Should row: "The legislation page's **View Related Cases** / **View Related Notices** filter the grids (`2026-12-30-help-pages` F1)".

**Aim:** a legislation page's two buttons open Cases and Notices filtered to the records that cite that law, with a chip and **Show all**, as `?agency=` does today.

## Context

- **Found in `2026-12-30-help-pages`, F1:** `legislation/[id]/+page.svelte:178,184` links to `/cases?legislation=<id>` and `/notices?legislation=<id>`.
  - `RegulatorGrid` (`frontend/src/lib/grid/RegulatorGrid.svelte`) reads only `?agency=` (`agencyFilters` in `lib/grid/storage.ts`).
  - So both buttons open the whole table.
- **Why it can't be done in the frontend alone:**
  - Cases and notices have no legislation column. The link goes through `offences.case_id` / `offences.notice_id` → `legislation_id`, and both are indexed (`offences_case_id_index`, `offences_notice_id_index`).
  - The grid specs (`lib/ehs_enforcement/grid/registry.ex`) serve only listed columns, and the compiler's filter operators work on one column.
- **The fit:**
  - a computed column `legislation_ids` on the `cases` and `notices` specs: `(SELECT jsonb_agg(DISTINCT o."legislation_id"::text) FROM "offences" o WHERE o."case_id" = "cases"."id" AND o."archived_at" IS NULL)`;
  - it's filtered with the existing `jsonb_has_key` operator (`?`, an exact match on an array element), which the GridLite kit's `FilterOperator` already offers. The SQL is fixed in the spec, never input, as CLAUDE.md's grid rules require;
  - **global search:** the client sends no `searchColumns`, so search covers every allowed column (`compiler.ex` `search/3`). A subquery column would then run for every row of every search. So `Spec` gains `unsearched` (default `[]`), and search leaves those columns out.
- **Other checks at start:**
  - open sessions: two unrelated pending stubs;
  - no drift briefs (#60 closed);
  - CI for `641db744` is queued;
  - GlitchTip: unchanged, 8 backend and F seen today, parked with you.
  - **The advisory:** `ws` 8.0.0–8.23.1, high (GHSA-rx28-c24h-x234, GHSA-w7p6-25gg-jppr), via `jsdom` (test-only). The fix is `npm audit fix`, a lock update. Left open, it stops the next `release.sh` and `build.sh`. **This plan takes it as todo 1, in its own commit.** Say at approval if you'd rather leave it.

## Approach

1. **The advisory:**
   - `npm audit fix` in `frontend/`; the lock only, no `--force`;
   - check `npm ls ws` reaches ≥ 8.23.2 (or the fixed version), and that `audit.sh` reads 0 high;
   - `test:run` and both builds;
   - commit `fix(deps): ws past GHSA-… (dev, via jsdom)`.
2. **The backend:**
   - `Grid.Spec` gains `unsearched: []`, and `Compiler.search/3` drops those columns from the default set (an explicit `searchColumns` still wins);
   - `Grid.Registry` adds the computed `legislation_ids` (type `jsonb`) to `cases` (by `case_id`) and `notices` (by `notice_id`), listed in `columns` and `unsearched`;
   - the moduledoc names it.
3. **The backend tests,** in `grid_controller_test.exs` or `query_test.exs`, with Ash fixtures and `test_actor()`:
   - a filter `legislation_ids jsonb_has_key <id>` returns only the cases (and notices) with a live offence citing that law;
   - an archived offence doesn't count;
   - `totals` follows the filter;
   - a global search for a legislation id's text doesn't match through the column;
   - both roles' suites pass.
4. **The frontend:**
   - `storage.ts` gains `legislationFilters(id)`, beside `agencyFilters`;
   - `RegulatorGrid` reads `?legislation=<uuid>` when the grid has a `legislation_ids` column, and starts with that filter;
   - a chip shows **Legislation:** and the title, from the existing `legislation` loader (`$lib/data/loaders`), falling back to "selected law", with **Show all** clearing it as the agency chip does;
   - `cases` and `notices` `+page.svelte` add `{ name: 'legislation_ids', label: 'Legislation IDs', visible: false }`, so the column is known but not shown;
   - Vitest: `legislationFilters`, plus the chip and the starting filter in `cases/page.test.ts` (the existing `?agency=` test is the pattern).
5. **The help** (the profile's `covers` rule):
   - `help/reference` (covers `/legislation/[id]`) gains a step for **View Related Cases** / **View Related Notices**;
   - `help/cases` and `help/notices` gain a line on the legislation chip;
   - `verified` moves to the session date.

## Scope

- **In:**
  - `lib/ehs_enforcement/grid/{spec,compiler,registry}.ex` and their tests;
  - `frontend/src/lib/grid/{storage.ts,storage.test.ts,RegulatorGrid.svelte}`;
  - `frontend/src/routes/{cases,notices}/+page.svelte` and their tests;
  - `frontend/src/routes/help/{reference,cases,notices}/+page.md`;
  - `frontend/package-lock.json` (the advisory);
  - `CHANGELOG.md` and `.claude/versions/v0.4.md`.
- **Out:**
  - the legislation detail page itself (its links are already right);
  - offenders and other `?` filters;
  - Ash resources, migrations, indexes (no schema change);
  - the admin pages.
- **Image role:** both, since `Grid.Registry` compiles into both images. The tenant serves the published `public` copy, where offence and legislation ids are the release's.
- **`/api` shape:** `GET /api/grid/cases|notices/*` rows gain one field, `legislation_ids`, and the introspection lists it. This is additive; no path or existing field changes.
- **Cross-service:** none. Nothing in auth, the hub or nginx changes.

## Pass rule

1. The new backend tests pass. `mix test --warnings-as-errors` passes in both roles, and so do the grid conformance cases (unchanged).
2. Global search leaves out `unsearched` columns: proved by a test.
3. Frontend: Vitest for `legislationFilters` and the cases chip passes, and so do all the frontend checks (`format:check`, `lint` 0 errors, `check`, `check:admin`, `check:colours`, `test:run`, `build`, `build:admin`).
4. Backend: `mix compile --warnings-as-errors`, `format --check-formatted`, `credo --strict`, `ash.codegen --check` (no change), dialyzer, sobelow and deps audit all pass. The hooks run them.
5. `audit.sh --repo enforcement`: npm 0 high/critical.
6. `EXPLAIN` the filtered cases query on the dev DB, read-only, through psql as `postgres`: it uses `offences_case_id_index`, with no seq scan of offences per row. The time is noted.
7. The help pages' contract test passes, with `verified` updated.
8. Your click-through in dev after deploy, or recorded as not done.

**The stop:**
- the `jsonb_has_key` filter can't be expressed through GridLite's starting filters;
- the EXPLAIN shows a per-row seq scan, or more than ~1 s on dev data;
- `npm audit fix` wants `--force` or a major bump;
- the time box at halfway.

## Todos

- ⬜ Build: `npm audit fix` for `ws` (lock only), checks, its own commit
- ⬜ Build: `Spec.unsearched`, the computed `legislation_ids` on cases and notices, the backend tests
- ⬜ Build: `?legislation=` in RegulatorGrid with its chip and Show all; the hidden column on cases and notices; Vitest
- ⬜ Build: the help pages (reference, cases, notices) and their `verified` dates
- ⬜ Verify: both mix roles, EXPLAIN on dev (read-only), all frontend checks, `audit.sh`
- ⬜ Close: changelog (End users: Fixed; Security for ws), roadmap row ✅, `/sertantai:session-close`; push on your go

## Agents

`sertantai:summariser` for long test output, if needed. No Fable agents.

## Runs that write

- Commits by path.
- `npm audit fix`: the lock only.
- **No dev DB writes.** The check is `EXPLAIN ANALYZE` of one SELECT, inside `BEGIN … ROLLBACK`, which writes nothing. No migrations, no Docker.
- **Your go:** the push.

## Time box

2.5 hours.

## Verification

- `mix test` in both roles;
- the new grid tests;
- the EXPLAIN plan;
- Vitest and the frontend checks;
- `audit.sh`;
- after the next deploy, a legislation page's buttons in dev.
