# Plan: offender totals as aggregates (resume `2026-11-28-offender-totals`)

**Type:** `bugfix` · **Slug:** `2026-11-28-offender-totals` (pending since 2026-11-28; resumed)
**Aim:** every offender's `total_cases`, `total_notices` and `total_fines` come from its live cases and notices, always right and never stored.
**Version:** `"0.4"`, Must row "Offender totals" ("Real fines and counts on `/offenders` and `/reports/offenders`").

## Context

The doc's Problem still holds, and is now larger:
- In dev, **44 of 35,690** live offenders have any total; prod's published copy has 41 of 33,057.
- Nothing maintains the columns. `Offender.update_statistics` only adds 1 to both counts and is called by nothing but tests. `merge_duplicates` recalculates, but only for the master record.
- The real figures, from dev's workbench (read-only): 34,806 offenders with cases or notices; 7,412 cases; 60,664 notices; £524,118,900.49 in fines.

**Jason, 2026-12-25:**
- Ash aggregates, not stored totals;
- code only (no release or deploy).

**Read so far:**
- `Agency` already uses `count(:total_cases, :cases)` and `sum(:total_fines, :cases, :offence_fine)`. Archived rows are hidden from aggregates (`ash_archival`).
- `TablesController.rows/2` takes only attributes (`Ash.Resource.Info.attributes`). Cases, offences and legislation have no aggregates, so adding aggregates to `rows` changes only offenders' output.
- `Releases` copy and diff by `Ash.Resource.Info.attributes`, so dropping the attributes drops them from the publish path too.
- Readers: `/offenders` and `/reports/offenders` (through `/api/tables/offenders`), `OffendersController.show` (admin edit), `Enforcement` (sort by `total_fines` at :484; filter `total_cases + total_notices > 2` at :709), and `Offender`'s `total_actions` calculation. None is raw SQL.
- **cases.offender_id and notices.offender_id have no index.** A per-offender subquery over all offenders ran over 2 minutes before I cancelled it. Grouped, the same totals take 77 ms. The migration adds both indexes.

## Approach

1. **`Offender`** (`lib/ehs_enforcement/enforcement/resources/offender.ex`):
   - remove the three attributes and the `update_statistics` action (its `publish` and `define` lines too);
   - remove them from `:create`'s accept list, and from the merge's recalc (steps 6 and 7 keep the agencies and sectors merge);
   - add `aggregates do count(:total_cases, :cases); count(:total_notices, :notices); sum(:total_fines, :cases, :offence_fine, default: 0) end`;
   - `total_actions` stays, as an expression over them;
   - add `custom_indexes` on `cases.offender_id` and `notices.offender_id`, in `Case` and `Notice`.
2. **`Enforcement`:** drop `define(:update_offender_statistics)` and its doc line. Sort and filter work on aggregates unchanged.
3. **Readers:**
   - `TablesController` loads the resource's aggregates, and `rows/2` takes attributes plus aggregates. The JSON names and values stay the same; offenders' totals become real.
   - `OffendersController.show` loads the three aggregates.
   - Check `Enforcement`'s offender list paths that sort or filter.
4. **Migration:** `mix ash.codegen offender_totals_aggregates` (generates files only; no DB write). Strip `prefix: "public"` per CLAUDE.md. Drop the 3 columns and add the 2 indexes. Read the SQL before committing. It runs in dev and prod at the next deploy.
5. **Tests, first:**
   - an offender with 2 live cases, 1 archived case and 3 notices loads `total_cases` 2, `total_notices` 3 and `total_fines` as the 2 live fines; one with none loads 0, 0, 0;
   - `GET /api/tables/offenders` returns those totals (admin role, and tenant in the published-copy path the existing tests use);
   - the merge still merges without the recalc.
   - Then fix `offender_test.exs` (the `update_statistics` tests go) and `renormalise_offenders_test.exs` (the hook becomes `:update`).

## Scope

- **In:**
  - `Offender`, `Case` and `Notice` (indexes only);
  - `Enforcement`;
  - `TablesController.rows`, `OffendersController`;
  - the migration and its snapshots;
  - the tests;
  - CHANGELOG, the v0.4 row, the session doc.
- **Out:**
  - the frontend: same names; `/offenders` and `/reports/offenders` need no change;
  - `Legislation`'s stored totals (a mix task fills them);
  - the release and deploy (Jason: code only);
  - any dev or prod DB write.
- **Image role:** both (tenant reads `/api/tables/offenders`; admin edit, merge).
- **Cross-service:** none. `/api` shapes are unchanged.

## Pass rule (fixed)

1. The aggregate and tables-endpoint tests fail before the change and pass after; the merge test passes.
2. The profile's Checks all pass, including `ash.codegen --check` and `EhsEnforcement.ReleaseTest`.
3. The migration's SQL is read: it drops `total_cases`, `total_notices` and `total_fines` from `offenders`, adds the two `offender_id` indexes, and has no `prefix: "public"`.
4. Pushed, with CI green (Jason's go).

**The stop:**
- a reader needs a response-shape change;
- the generated migration touches anything else;
- the releases code needs more than the attributes change;
- 3 hours pass.

## Todos

- Reproduce: aggregate and `/api/tables/offenders` totals tests (fail first)
- Fix: `Offender` aggregates, attributes and `update_statistics` out, merge recalc out; `Case`/`Notice` `offender_id` indexes
- Fix: `TablesController.rows` and `OffendersController` load the aggregates; `Enforcement` define out; tests updated
- Fix: `mix ash.codegen` migration, prefix stripped, SQL read
- Verify: the profile's Checks; push (your go); CI green
- Close: v0.4 row, the deploy note (the migration runs at 0.3.5's deploy), session close

## Agents

`sertantai:summariser` for long output. No review or debug agents.

## Runs that write (each Jason's go)

- The push.
- `mix ash.codegen` writes files only; `mix ash.migrate` against dev is **not** run (agent limit). The migration runs at the next deploy, by `deploy-dev.sh` and then `--migrate`.

## Time box

3 hours.

## Verification

- ExUnit in both roles (tests migrate the test DB), and the full Checks.
- After the next deploy, `/offenders` and `/reports/offenders` show real fines: about 34,800 offenders with totals, against 44 today.
