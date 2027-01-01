# Plan: SEPA shared IDs and OPSS known records (#31)

**Type:** `bugfix`. **Slug:** `2027-01-01-sepa-opss-rescrape`. **Version:** `"0.4"`. It serves the Must row "#31 SEPA penalties flagged as updated are never saved" (the last v0.4 Must row). The plan adds a Should row: "OPSS re-scrapes log every known notice and case as a failure (GlitchTip G, H)".

**Aim:** close #31 on the 1 January runs' evidence; give SEPA penalties that share a person and a date their own IDs; and make OPSS count known notices and cases as existing, not as errors.

## Context

**#31 (SEPA).** The fix (`c1111743`, 2026-12-25) left one check open: the first monthly run after it ships. That ran today at 05:00 UTC (0.3.10 in dev and prod).
- **Dev's log:** "Phase 2 complete: 0 new, 10 updated, 181 existing", then "Phase 3 complete: Created 0, Updated 10". So the updates are now saved.
  - The 10 are 9 VMPs and 1 FMP, all stored since 2025-11 or 2026-11, and their stored amounts now equal the scraped ones.
  - The issue's guess, that the 10 were FMP/costs collisions, was wrong: no `sepa_cr_`/`sepa_und_` notice was created.
- **What's left is a bug in the same family.** The log also warns "2 scraped records share regulator_id … only one is kept" for 3 IDs: `sepa_20260109_92d6adf7`, `sepa_20250530_7e5dbdaf` and `sepa_20251215_57a64040`.
  - All three are stored as **SEPA FMP £600**, with different offences.
  - The penalty ID is `sepa_<date>_<name hash>` (`SepaPenaltyProcessor.legacy_regulator_id/2`). So two fixed penalties for one person on one date share it.
  - Both rows go through `upsert_penalty/2`, one after the other, into one notice. So one penalty is never stored. The stored row also ends the run with whichever was saved last, and the one that differs is flagged "updated" every month: that's `92d6adf7`, the FMP among today's 10.
- **Prod:** its 05:00 run hasn't been read yet (todo 1).

**OPSS (GlitchTip ENFORCEMENT-BACKEND-G ×69 and H ×3, both new today).** Today's 06:00 OPSS run in dev:
- logged **310** "OPSS: Failed to create notice" and **3** "…create case" errors;
- still created 63 new notices and completed.
- **The cause:** `insert_notice/3` (`scraping/opss/opss_notice_processor.ex:210`) and its twin in `opss_case_processor.ex` treat a duplicate as `{:ok, :duplicate}` only if `duplicate_error?/1` matches, and that looks for `%Ash.Error.Changes.InvalidChanges{message: "…already exists"}`. Ash returns an `InvalidAttribute` on `:regulator_id`, "has already been taken" (the `notices_unique_regulator_per_agency_index` identity). So every known record is logged, and sent to GlitchTip, as an error.
- **Also:** `create_notice_from_processed/2` calls `Offender.find_or_create_offender/2` before the insert fails. So a known notice whose offender name reads differently leaves an offender with nothing attached: 3 in dev today, and none has a case or notice.

## Approach

1. **Read the evidence first** (read-only):
   - prod's admin log for today's 05:00 SEPA and 06:00 OPSS runs: `deploy-prod.sh --logs admin`, or the same `docker logs --since` over ssh, filtered to `SEPA|OPSS|Phase|scheduled`;
   - record in the doc, and in #31's comment, Phase 2's and Phase 3's counts and the shared-ID warnings for dev and prod.
2. **SEPA shared IDs** (`scraping/sepa/sepa_penalty_processor.ex`, `scraping/api/sepa_coordinator.ex`):
   - `ScrapedPenalty` gains an optional `id_discriminator` (default nil).
   - In `filter_against_db/2`, for each group of processed records that share a `regulator_id`:
     - the member that matches the stored notice with that ID keeps the plain ID. "Matches" means the same `notice_body` (the offence details), else the first member by a stable sort on offence details;
     - every other member gets `id_discriminator`: the first 6 hex of an md5 over its penalty type, amount and offence details. Its ID becomes `sepa_<date>_<hash>_<disc>`, and it is then looked up, and created, under that ID.
   - `generate_regulator_id/2` appends the discriminator when present, so `upsert_penalty/2` and `existing_notice/2` need no other change.
   - The legacy fallback doesn't apply to a discriminated ID, so it can't claim the plain row.
   - The warning becomes an info line naming the split.
   - No stored ID changes, and no migration.
3. **OPSS known records** (`scraping/opss/opss_notice_processor.ex`, `opss_case_processor.ex`):
   - **Before** `find_or_create_offender`, look for an OPSS notice (or case) with that `regulator_id`, through an Ash read, as SEPA's `sepa_notice/2` does. If one exists, return `{:ok, :duplicate}`, which `agencies/opss.ex` already counts as existing. This stops the orphan offenders.
   - `duplicate_error?/1` also matches the real shape (`InvalidAttribute`, field `:regulator_id`, or the identity's constraint), for the case where two rows race.
   - Known records stay unchanged. OPSS has never updated them, and updating them is out of scope.
4. **Tests** (ExUnit, `test_actor()`, no live site):
   - `test/ehs_enforcement/scraping/api/sepa_coordinator_save_test.exs`, through `SepaCoordinator.save_records/3`:
     - two FMPs, one person, one date, different offences: both stored, one under the plain ID;
     - a second run of the same batch: 0 new, 0 updated;
     - a stored plain-ID row keeps its ID and matches the member with its offence.
   - New OPSS processor tests:
     - a known notice and a known case return `{:ok, :duplicate}`, and no offender is created;
     - a new one is still created.
5. **The orphans:** the 3 dev offenders, and prod's count from a read-only query, go into a Finding. Deleting them is a dev or prod write: parked, on your go, for a later session or deploy.

## Scope

- **In:**
  - `SepaPenaltyProcessor` (`ScrapedPenalty`, `generate_regulator_id/2`);
  - `SepaCoordinator.filter_against_db/2` and `warn_shared_ids/1`;
  - `OpssNoticeProcessor` and `OpssCaseProcessor` (their create paths and `duplicate_error?/1`);
  - their tests;
  - CHANGELOG, the v0.4 roadmap, #31's comment and close (your go).
- **Out:**
  - migrations, and renaming stored IDs;
  - OPSS updates to known records;
  - the other agencies;
  - deleting orphan offenders;
  - running any scraper (the fixtures and tests only; today's runs were the cron's);
  - GlitchTip resolving (after a quiet run).
- **Image role:** admin only (the scrapers and Oban). The tenant sees the new SEPA notices after the next release.
- **Cross-service:** none. The job names in the `[scheduled]` lines are unchanged.

## Pass rule

1. Prod's 05:00 SEPA log is read and recorded. Phase 3's Updated equals Phase 2's updated in dev and prod, or the gap is explained.
2. The new SEPA tests pass, and the two that show the bug failed first. A pair sharing an ID stores 2 notices, and a re-run of the same batch is 0 new and 0 updated.
3. The new OPSS tests pass, and they failed first. A known notice or case gives `{:ok, :duplicate}` with no offender created, and `duplicate_error?/1` matches the real Ash error.
4. The profile's Checks pass: both mix roles, compile, format, credo, codegen (no change), dialyzer, sobelow, deps audit. The frontend checks run only if the hooks ask for them (no frontend change).
5. #31 gets a comment with the evidence and is closed (your go).
6. The live proof, parked for the 1 February runs, after the fix is deployed:
   - SEPA: 0 updated, and 3 new discriminated notices on the first run;
   - OPSS: no "Failed to create" lines, with known records counted existing.

**The stop:**
- the pairs differ in nothing the scrape holds (same offence details), so no stable discriminator exists;
- OPSS errors that aren't duplicates;
- a fix that needs a migration or renamed stored IDs;
- the time box at halfway.

## Todos

- ⬜ Verify: read prod's 05:00 SEPA and 06:00 OPSS logs; record them with dev's
- ⬜ Build: SEPA discriminator for shared IDs, with tests (failing first)
- ⬜ Build: OPSS existing-record check before the offender, and `duplicate_error?/1`, with tests (failing first)
- ⬜ Verify: the profile's Checks (both mix roles, dialyzer, credo, sobelow, audit)
- ⬜ Verify: orphan offenders counted (dev and prod, read-only) into a Finding
- ⬜ Close: changelog (Fixed), the roadmap (#31 ✅ and the OPSS row ✅), #31 comment and close on your go, `/sertantai:session-close`

## Agents

`sertantai:summariser` for long test or log output, if needed. No Fable agents.

## Runs that write

- Commits by path.
- **Your go:**
  - the push;
  - #31's comment and close.
- **No dev or prod DB writes.** The counts are read-only queries (`BEGIN READ ONLY … ROLLBACK`). The prod log read is ssh, read-only. No scrapes, no migrations, no Docker.

## Time box

3 hours.

## Verification

- `mix test test/ehs_enforcement/scraping/api/sepa_coordinator_save_test.exs` and the OPSS tests: red before, green after;
- both full mix roles and the rest of the Checks;
- the 1 February runs' logs after the next deploy (parked).
