---
session: SEPA updates and IDs
type: bugfix
status: closed
opened: 2026-12-25
closed: 2026-12-25
version: "0.4"
plan: .claude/plans/sepa-updates.md   # approved 2026-12-25
issue: "#31"
depends_on: [2026-12-25-hse-case-updates]
outcome: partial
summary: >
  #31's fix is pushed (c1111743, CI green): SEPA phase 3 now upserts and counts updates, and costs
  recoveries and undertakings get type-qualified IDs, so they no longer collide with a penalty for the
  same person and date. The live check waits for 0.3.4's first monthly SEPA run; #31 stays open.
decisions:
  - what: new type-qualified IDs (sepa_cr_, sepa_und_) plus a legacy match by old ID and action type
    why: Jason, 2026-12-25; no rename of the 47 stored IDs and no migration
    result: existing_notice/2 and the coordinator's batch match find both forms
  - what: code only, no release or deploy
    why: Jason, 2026-12-25 (working remotely)
    result: the fix ships in 0.3.4; the live check is parked for that deploy
  - what: the live check is the admin's own :monthly_scrape_sepa
    why: Jason can't run a scrape remotely; the scheduled job goes through the same scrape_batch
    result: Finding 4, parked for the next deploy session
lessons:
  - The issue named one cause (the create path); reading generate_regulator_id/2 found a second, the ID collision, which explains why the same records were flagged "updated" every run.
  - Five of the six new tests failed first on a missing function rather than on the bug; only the ID test failed on the bug itself. Worth noting when the pass rule says "fail before".
  - Ask about Jason's location before planning a step that needs his desktop.
artifacts:
  - lib/ehs_enforcement/scraping/sepa/sepa_penalty_processor.ex
  - lib/ehs_enforcement/scraping/api/sepa_coordinator.ex
  - test/ehs_enforcement/scraping/api/sepa_coordinator_save_test.exs
  - CHANGELOG.md (Unreleased)
enables:
  - "the 0.3.4 release and deploy, which carries #31's live check"
  - "v0.4 Must row 6"
---

# Session: SEPA updates and IDs (CLOSED)

## Problem

#31: SEPA penalties that `filter_against_db/2` flags as updated are never saved. Phase 3 sends them through a create, which fails on the identity; that branch is silent and counts nothing.

There is also a second cause. SEPA IDs (`sepa_<date>_<name hash>`) carry no type, so an FMP and a costs recovery or undertaking for the same person on the same date collide. The second one is never stored, and every run flags it "updated".

Jason, 2026-12-25:
- new type-qualified IDs plus a legacy match (no rename, no migration);
- code only (no release or deploy).

This is v0.4 Must row 5. Plan: `~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md`, approved 2026-12-25.

## Todo

- ✅ Reproduce: the collision, legacy, update and unchanged tests
- ✅ Fix: type-qualified IDs; `existing_notice/2` with the legacy match; `upsert_penalty/2`
- ✅ Fix: the coordinator's `save_records/3`, nil-safe compare, counts and logging
- ✅ Verify: the profile's Checks; push (your go); CI green
- ✅ Close: #31 comment (your go), the live run named, session close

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

## Scope

- **In:**
  - `scraping/sepa/sepa_penalty_processor.ex` (IDs, `existing_notice/2`, `upsert_penalty/2`);
  - `scraping/api/sepa_coordinator.ex` (`filter_against_db/2`, `needs_update?/2`, `save_records/3`);
  - their tests in `test/ehs_enforcement/scraping/sepa/`;
  - CHANGELOG, v0.4 row 5, and a #31 comment.
- **Out:**
  - renaming the stored IDs;
  - migrations and identity changes;
  - the release and deploy;
  - a live SEPA run (Jason's);
  - the other agencies;
  - `/api`.
- **Image role:** admin.
- **Cross-service:** none.

## Dependencies

- ✅ `2026-12-25-hse-case-updates` (HSE's notice upsert pattern; 0.3.3 in prod)

## Parking list

None. The live check became Finding 4.

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Major | `sepa_coordinator.ex` `process_and_save_penalties/3` | Updated records go through a create; the identity error is swallowed and counted nowhere (#31). | Take | `c1111743`; `SepaCoordinatorSaveTest` "an FMP with a new amount is updated and counted" |
| 2 | Major | `sepa_penalty_processor.ex` `generate_regulator_id/2` | The ID has no type: an FMP and a costs recovery for the same name and date both get `sepa_20250312_41decaad` (checked with `process_penalty/1`). The second is never stored and is flagged "updated" on every run. | Take (Jason: new IDs plus a legacy match) | `c1111743`; "both are stored", "a costs recovery stored under its old-form ID is updated in place", "an FMP's old ID never matches a costs recovery" |
| 3 | Minor | `sepa_coordinator.ex` `filter_against_db/2`, `needs_update?/2` | The existing-notice read isn't scoped to SEPA; the amount compare is `!=` on Decimals (scale-sensitive). | Take | `c1111743`; "is existing, not updated, whatever the amount's scale" |
| 4 | Info | #31, "done when" 2 | The live check: the first `:monthly_scrape_sepa` (05:00 UTC on the 1st, admin image, `SepaCoordinator.scrape_batch`) after 0.3.4 reaches dev or prod. Its log should show Phase 3's Updated equal to Phase 2's updated, and new `sepa_cr_`/`sepa_und_` notices for the records that had collided. | Parked: next deploy session; #31 stays open | Jason remote, session code only |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|

## Reproduce and fix

- **The new tests:** `test/ehs_enforcement/scraping/api/sepa_coordinator_save_test.exs`, 6 tests.
- **Before the fix,** all 6 failed:
  - the ID test on its assertion (the two IDs were equal);
  - 4 on the missing entry point `save_records/3`;
  - 1 on the missing `legacy_regulator_id`.
- **After `c1111743`,** all pass, as do the 41 existing SEPA tests (none tagged, so none were excluded).
- **Checks, 2026-12-25:**
  - format, compile, credo, codegen, sobelow, deps-audit and dialyzer pass;
  - admin 1,467 passed (243 skipped); tenant 96 passed;
  - frontend: format, lint, check, check:admin, test:run and both builds pass.
- **Push, 2026-12-25:** `6fbe0074..471dc085`, with the pre-push hook passing. CI on `471dc085` passed all 5 jobs.

## Outcome

#31's fix is on main (`c1111743`; CI green on `471dc085`) and ships in 0.3.4. #31 has a comment and stays open for the live check.

**The pass rule:**
1. PASS: all 6 new tests failed first and pass after the fix. Only the ID test failed on the bug itself; the other 5 failed on the missing `save_records/3` or `legacy_regulator_id`.
2. PASS: the profile's Checks (admin 1,467, tenant 96, frontend; compile, format, credo, codegen, dialyzer, sobelow, deps-audit, both builds).
3. PASS: pushed `6fbe0074..471dc085`, with CI's 5 jobs passing.
4. PASS as written: the #31 comment is posted, and the live run is named (Finding 4). Row 5's ✅ waits for #31 to close, so v0.4 row 5 stays open.

**Findings:** 1-3 fixed; 4 parked for the next deploy session.

**Docs:** none. No `/api`, contract or architecture change, and the scraping CLAUDE.md has no SEPA section to correct.

**Changelog:** two Fixed entries under Unreleased (#31).

