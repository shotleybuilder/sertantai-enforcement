---
session: SEPA shared IDs and OPSS known records
type: bugfix
status: active
opened: 2027-01-01
version: "0.4"
issue: 31
plan: /var/home/jason/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md   # approved 2027-01-01
---

# Session: SEPA shared IDs and OPSS known records (ACTIVE)

## Problem

Three problems:

- **#31's live check.** The fix (`c1111743`, 2026-12-25) waited for the first monthly run after it shipped. That was today, 05:00 UTC, on 0.3.10. Dev's run flagged 10 updated in Phase 2 and saved all 10 in Phase 3.
- **SEPA penalties that share an ID.** The same run warned that 3 pairs of £600 fixed penalties share an ID. Each pair is one person, one date and two offences. Only one of each pair is stored, and one pair member is flagged "updated" every month.
- **OPSS known records.** Today's 06:00 OPSS run logged 310 "Failed to create notice" and 3 "…create case" errors (GlitchTip G and H):
  - `duplicate_error?/1` doesn't match Ash's `InvalidAttribute` "has already been taken", so each known record is reported as an error;
  - the offender is created before the insert fails, which left 3 orphan offenders in dev.

Plan: approved 2027-01-01.

## Todo

- ⬜ Verify: read prod's 05:00 SEPA and 06:00 OPSS logs; record them with dev's
- ⬜ Build: SEPA discriminator for shared IDs, with tests (failing first)
- ⬜ Build: OPSS existing-record check before the offender, and `duplicate_error?/1`, with tests (failing first)
- ⬜ Verify: the profile's Checks (both mix roles, dialyzer, credo, sobelow, audit)
- ⬜ Verify: orphan offenders counted (dev and prod, read-only) into a Finding
- ⬜ Close: changelog (Fixed), the roadmap (#31 ✅ and the OPSS row ✅), #31 comment and close on your go, `/sertantai:session-close`

## Pass rule (fixed)

1. Prod's 05:00 SEPA log is read and recorded. Phase 3's Updated equals Phase 2's updated in dev and prod, or the gap is explained.
2. The new SEPA tests pass, and the two that show the bug failed first. A pair sharing an ID stores 2 notices, and a re-run of the same batch is 0 new and 0 updated.
3. The new OPSS tests pass, and they failed first. A known notice or case gives `{:ok, :duplicate}` with no offender created, and `duplicate_error?/1` matches the real Ash error.
4. The profile's Checks pass: both mix roles, compile, format, credo, codegen (no change), dialyzer, sobelow, deps audit.
5. #31 gets a comment with the evidence and is closed (Jason's go).
6. The live proof, parked for the 1 February runs, after the fix is deployed:
   - SEPA: 0 updated, and 3 new discriminated notices on the first run;
   - OPSS: no "Failed to create" lines, with known records counted existing.

**The stop:**
- the pairs differ in nothing the scrape holds (same offence details), so no stable discriminator exists;
- OPSS errors that aren't duplicates;
- a fix that needs a migration or renamed stored IDs;
- the time box at halfway (3 hours).

## Scope

- **In:**
  - `SepaPenaltyProcessor`, `SepaCoordinator.filter_against_db/2` and `warn_shared_ids/1`;
  - `OpssNoticeProcessor` and `OpssCaseProcessor`;
  - their tests;
  - CHANGELOG, the v0.4 roadmap, #31.
- **Out:**
  - migrations and renamed stored IDs;
  - OPSS updates to known records;
  - other agencies;
  - deleting orphan offenders;
  - running scrapers;
  - resolving GlitchTip issues.
- **Image role:** admin only.
- **Cross-service:** none.

## Evidence

- **Dev, 05:00 SEPA:**
  - "Phase 2 complete: 0 new, 10 updated, 181 existing", then "Phase 3 complete: Created 0, Updated 10";
  - shared-ID warnings for `sepa_20260109_92d6adf7`, `sepa_20250530_7e5dbdaf` and `sepa_20251215_57a64040`, all stored as FMP £600;
  - the 10 updated are 9 VMPs and `92d6adf7`;
  - 0 `sepa_cr_` and 0 `sepa_und_` notices exist.
- **Dev, 06:00 OPSS:** 310 notice and 3 case "Failed to create" errors; 63 new notices; 3 offenders created today with no case or notice.

## Findings

| # | Finding | Triage | Fix |
|---|---|---|---|

## Agent use

| Agent | Model | Task | Result |
|---|---|---|---|
