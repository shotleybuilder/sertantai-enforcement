# Plan: SEPA updates and IDs (#31)

**Type:** `bugfix` · **Slug:** `2026-12-25-sepa-updates` · **Issue:** #31
**Aim:** a SEPA record that SEPA changes updates our notice and is counted; an FMP and a costs recovery or undertaking for the same person on the same date are both stored.
**Version:** `"0.4"`, Must row 5 (#31, "The updates are saved").

## Context

#31 (2026-11-29): a dev SEPA run reported "0 new, 10 updated, 181 existing", then "Created 0, Updated 0". Checked on 2026-12-25:

- **The update is dropped.** `SepaCoordinator.process_and_save_penalties/3` (`scraping/api/sepa_coordinator.ex`) sends new and "updated" records through `SepaPenaltyProcessor.process_and_create_penalty/2`, a create. For a known record, the create fails on the identity `unique_regulator_per_agency`. The `InvalidAttribute` branch ("likely a duplicate") counts nothing and logs nothing.
- **Some records collide on their ID.** `generate_regulator_id/2` (`scraping/sepa/sepa_penalty_processor.ex:225`) is `sepa_<date>_<name hash>`, with no section or type in it. An FMP and a costs recovery for "Example Farm Ltd" on 12/03/2025 both get `sepa_20250312_41decaad` (checked with `process_penalty/1`). The second record is never stored, and every run flags it "updated" because its amount differs. That's likely the issue's 10, though only a live SEPA run can prove it.
- Dev holds 206 SEPA notices, all with distinct IDs: 143 FMPs, 16 VMPs, 24 costs recoveries and 23 undertakings.
- `filter_against_db/2` reads notices by `regulator_id` without scoping them to SEPA. No other agency's ID starts with `sepa_` (checked), but it's scoped below anyway.
- `needs_update?/2` compares `penalty_amount` with `!=` on Decimals, which is scale-sensitive.
- HSE already has the pattern to mirror: `NoticeProcessor.upsert_notice_from_processed/2` (`scraping/hse/notice_processor.ex:207`) returns `{:ok, :created | :updated, notice}`, using an agency-scoped lookup and `Ash.update(…, action: :update)`.

**Jason's choices (2026-12-25):**
- new IDs plus a legacy match (no rename, no migration);
- code only, with no release or deploy in this session.

## Approach

1. **Type-qualified IDs for new records:** `generate_regulator_id/2` gives `sepa_cr_<date>_<hash>` for `section_type: :costs_recovery` and `sepa_und_<date>_<hash>` for `:undertakings`. Penalties (FMP and VMP) keep `sepa_<date>_<hash>`. `ProcessedPenalty` gains `legacy_regulator_id` (the old form; the same value for penalties).
2. **One lookup, with the legacy match:** `SepaPenaltyProcessor.existing_notice/2`:
   - a SEPA notice (`agency.code == :sepa`) with the new ID;
   - or else one with `legacy_regulator_id` **and the same `offence_action_type`**.

   So a stored costs recovery keeps its old ID and is still found, and an FMP's old ID never matches a costs recovery.
3. **An upsert:** `SepaPenaltyProcessor.upsert_penalty/2` returns `{:ok, :created | :updated, notice}`, as HSE's notice upsert does.
   - A create, as today, when nothing matches.
   - Otherwise `Ash.update(notice, attrs, action: :update)` with `notice_date`, `notice_body`, `offence_action_type`, `offence_breaches`, `penalty_amount` and `url`. The notice keeps its offender and its `regulator_id`.
   - `process_and_create_penalty/2` stays for its other callers (tests).
4. **The coordinator:**
   - `filter_against_db/2` uses the same match.
   - `needs_update?/2` compares amounts nil-safely with `Decimal.equal?/2`.
   - Phases 2 and 3 move into a public `@doc false save_records/3` (session id, records, actor), which returns `{created, updated, existing}`, so a test can drive them without the live page.
   - Phase 3 calls `upsert_penalty/2` and counts `:created` and `:updated`.
   - Any error is logged and broadcast; the silent `InvalidAttribute` branch goes.
   - Two scraped records in one run that resolve to the same ID log a warning (same person, type and date; none known).
5. **Tests first**, in `test/ehs_enforcement/scraping/sepa/` (ExUnit, `ScrapedPenalty` structs, no SEPA calls):
   - **Collision:** an FMP and a costs recovery with the same name and date get different IDs, and `save_records/3` stores both (created 2).
   - **Legacy:** a stored costs recovery with an old-form ID and a changed amount is updated in place: no second notice, the same ID, `updated: 1`.
   - **Update:** a stored FMP with a changed amount gives `updated: 1`, and the new amount is saved.
   - **Unchanged:** a known, unchanged FMP is existing, not updated (`Decimal.equal?`, e.g. `600` and `600.00`).

## Scope

- **In:**
  - `scraping/sepa/sepa_penalty_processor.ex` and `scraping/api/sepa_coordinator.ex`, with their tests;
  - CHANGELOG, the session doc, v0.4 row 5, and a #31 comment.
- **Out:**
  - renaming the stored IDs;
  - any migration or identity change;
  - the release and deploy (Jason: code only);
  - a live SEPA run, which is Jason's (the profile forbids me scraping a live site);
  - the other agencies;
  - any `/api` change.
- **Image role:** admin (the coordinator runs from the admin UI). **Cross-service:** none.

## Pass rule (fixed)

1. The collision, legacy and update tests fail before the fix and pass after; the unchanged test passes.
2. The profile's Checks all pass.
3. Pushed, with CI green (Jason's go).
4. v0.4 Must row 5 ✅ when Jason closes #31 (comment on his go). #31's second "done when", a dev SEPA run where Phase 3's Updated equals Phase 2's, is named as Jason's next live run, or recorded if he runs it in-session.

**The stop:**
- a migration or identity change is needed;
- an `/api` shape would change;
- the legacy match finds two stored notices for one record;
- 3 hours pass.

## Todos

- Reproduce: the collision, legacy, update and unchanged tests
- Fix: type-qualified IDs; `existing_notice/2` with the legacy match; `upsert_penalty/2`
- Fix: the coordinator's `save_records/3`, nil-safe compare, counts and logging
- Verify: the profile's Checks; push (your go); CI green
- Close: #31 comment (your go), the live run named, session close

## Agents

`sertantai:summariser` for long output. No review or debug agents.

## Runs that write (each Jason's go)

- The push.
- #31's comment and close.
- A live dev SEPA run, if Jason wants one in-session: it writes the dev DB and calls SEPA.

## Time box

3 hours.

## Verification

- ExUnit in both roles, plus the full Checks.
- CI on the pushed commit.
- #31's live check is Jason's: a dev SEPA scrape from `/admin/scrape` should show Phase 3's Updated equal to Phase 2's, and the costs recoveries that collided appear as new notices with `sepa_cr_` IDs.
