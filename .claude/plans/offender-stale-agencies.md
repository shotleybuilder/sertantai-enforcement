# Plan: Offender agencies match their records (#34)

**Type:** `bugfix` · **Slug:** `2026-12-26-offender-stale-agencies`
**Aim:** an offender lists only the agencies it has live cases or notices from, and offenders with no records are archived; no code path adds an agency before its record is saved.
**Version:** `"0.4"`, the Should row "#34 offenders list agencies they have no cases or notices from".

## Context

- **#34:** offenders list agencies they have no records from. It was found in `2026-11-30-offender-agencies-backfill` (#30), whose backfill only adds agencies.
- **Dev, read-only counts (2026-12-26, `workbench`, live rows):**
  - 2,992 stale pairs: EA 1,738, HSE 1,185, ORR 50, NRW 16, CAA 2, MCA 1;
  - the pairs sit on 2,976 offenders, all inserted 2025-08-10 to 2025-12-21, so they're historical;
  - 884 live offenders have no records at all; 318 of them list an agency, and 258 were created since Nov 2026 with no agencies;
  - `public` has 5,886 stale pairs; only a release changes it;
  - there are no non-canonical names, and no 2025 dump to recover from.
- **The cause in code:** since #26, Case's and Notice's `:create` add the agency in the create's transaction (`OffenderAgencies.add/3`, the atomic `:add_agency`). But four matchers still set `agencies` themselves, before the record exists:
  - `agencies/ea/offender_matcher.ex:123` (on create);
  - `agencies/hse/offender_matcher.ex:101`, `:121` (create and `update_offender_agencies`; `agencies: [:hse]`, an atom);
  - `scraping/mca/mca_ai_case_processor.ex:122`, `:136`;
  - `scraping/orr/orr_ai_case_processor.ex:155`, `:169`.

  When the record then fails (e.g. GlitchTip ENFORCEMENT-BACKEND-C, "MCA: Failed to create case"), the offender keeps the agency, or stays with no records.
- **Jason, 2026-12-26:** prune the stale pairs, and archive the offenders that have no records.

## Approach (tests first)

1. **Stop the early writes.** Remove `agencies:` from the four matchers' creates, and delete their `update_offender_agencies` helpers. The record's create adds the agency. Tests: for each of EA, MCA and ORR, a create whose record fails leaves an offender with `agencies == []`, and a successful record gives `[agency.name]`. HSE's matcher has no caller in `lib/`; it gets the same edit and a create test.
2. **Offender `:remove_agency`**, an atomic update beside `:add_agency` (`resources/offender.ex:236`). It removes the name only if no live case or notice for that offender and agency exists. The SQL fragment's subquery carries `archived_at IS NULL` and goes through `search_path`, with no schema named. So a scrape adding a record at the same time can't lose its agency.
3. **`OffenderAgencies.prune/1`** (`enforcement/offender_agencies.ex`), reusing `wanted_agencies/1` and `read/3`:
   - finds the extra pairs and calls `:remove_agency` for each;
   - finds the live offenders with no live records and archives them (`Ash.destroy`, with the actor). The destroy re-checks for live children (`offender.ex:144`), so one that gains a record in the meantime is refused, counted as skipped and not treated as an error;
   - takes `:dry_run` and `:limit`, and returns counts, the errors and a sample, as `backfill/1` does.
   - Tests in `offender_agencies_prune_test.exs`: a stale pair is removed, a backed pair is kept, an offender with no records is archived, an archived case doesn't back a pair, a dry run writes nothing, and a second run finds 0.
4. **`mix prune_offender_agencies`** (`lib/mix/tasks/`, beside `populate_offender_agencies.ex`), with `--dry-run` and `--limit`, using `Actor.system("mix:prune_offender_agencies")`.
5. **Dev run** (Jason's go): `--dry-run` first, which should roughly match the counts above. Then the real run, then the read-only SQL again. The pass is 0 stale pairs and 0 live offenders without records.

## Scope

- **In:**
  - `Offender` (`:remove_agency`; no attribute change, so no migration; `ash.codegen --check` stays clean);
  - `OffenderAgencies`, the new mix task, and the four matchers above;
  - tests, CHANGELOG, the roadmap and the session doc.
- **Out:**
  - recovering lost records;
  - the MCA case-create errors themselves (GlitchTip C);
  - the frontend and `/api` (`offenders_controller` already serves `agencies`);
  - **the prod run and publishing to `public`.** Release images have no mix tasks, so prod needs `bin/… eval "OffenderAgencies.prune(...)"` in a later deploy session, and then a release. That is noted as the follow-up.
- **Image role:** admin (the write path, scrapers, the mix task). The tenant image sees the result only after a release.
- **Cross-service:** none.

## Pass rule (fixed)

1. The new tests (matchers, `:remove_agency`, `prune/1`) fail before the code and pass after.
2. The profile's backend Checks pass: both roles' `mix test --warnings-as-errors`, compile, format, `credo --strict`, `ash.codegen --check`, dialyzer, sobelow and deps-audit.
3. `grep -rn "agencies: \[" lib/` finds nothing in a matcher or processor.
4. Dev, after the run (on your go): the check SQL finds 0 stale pairs and 0 live offenders with no live records, and a second dry run finds 0.
5. Pushed, with CI green (your go).

**The stop:**
- the dry run's counts are far from the read-only counts (over 10% off);
- an archive fails for a reason other than "has live children";
- the atomic fragment can't be made to work under Ash;
- 3 hours pass.

## Todos

- Fix: matchers stop setting `agencies` (EA, HSE, MCA, ORR), tests first
- Fix: Offender `:remove_agency` (atomic, re-checks live records), tests first
- Fix: `OffenderAgencies.prune/1` + `mix prune_offender_agencies` (prune pairs, archive record-less offenders), tests first
- Verify: the profile's backend Checks
- Verify: dev dry run, then the real run (your go), then the check SQL at 0
- Verify: push (your go), CI green
- Close: CHANGELOG (Fixed), the v0.4 row, the prod follow-up noted, session close

## Agents

`sertantai:summariser` for long test or dialyzer output.

## Runs that write (each Jason's go)

- the dev DB run of `mix prune_offender_agencies` (it archives about 884 offenders and removes about 2,992 agencies in `workbench`; dev was dumped at the 0.3.6 deploy, and a fresh `pg_dump` is taken first, on the same go);
- the push.

## Time box

3 hours.

## Verification

- `mix test test/ehs_enforcement/enforcement/offender_agencies_prune_test.exs` plus the matcher tests; then both full roles (the hooks repeat them on push).
- The read-only check SQL against dev, before and after the run.
