---
session: SEPA shared IDs and OPSS known records
type: bugfix
status: closed
opened: 2027-01-01
closed: 2027-01-01
version: "0.4"
issue: 31
topics: [errors]
plan: .claude/plans/sepa-opss-rescrape.md   # approved 2027-01-01
outcome: success
summary: >
  #31 closed on the 1 January run's evidence (Phase 3 saved all 10 updates, dev and prod). SEPA penalties
  sharing a person and date now get their own IDs (3 pairs were losing one penalty each), and OPSS counts
  the notices and cases it holds as existing, with no error and no orphan offender (GlitchTip G, H).
decisions:
  - what: Take the SEPA pairs and OPSS together
    why: Both showed in the same 1 January runs (Jason, 2027-01-01)
    result: 83a0b061 (SEPA), 0c3eebff (OPSS)
  - what: The stored record keeps the plain ID; the others get a discriminator
    why: No stored ID changes and no migration
    result: The 1 February run should create 3 discriminated notices and report 0 updated
  - what: OPSS checks known records with :read_archived
    why: An archived record must stay archived, and no offender should be made for it
    result: Known and archived records are {:ok, :duplicate}
lessons:
  - "An issue's guess at the cause of a count (\"likely the 10\") needs the live run's IDs before it's relied on"
  - "OPSS's duplicate_error?/1 looked for an error shape Ash never returns, so every re-scrape sent each known record to GlitchTip"
artifacts:
  - .claude/sessions/2027-01-01-sepa-opss-rescrape.md
  - .claude/plans/sepa-opss-rescrape.md
---

# Session: SEPA shared IDs and OPSS known records (CLOSED)

## Problem

Three problems:

- **#31's live check.** The fix (`c1111743`, 2026-12-25) waited for the first monthly run after it shipped. That was today, 05:00 UTC, on 0.3.10. Dev's run flagged 10 updated in Phase 2 and saved all 10 in Phase 3.
- **SEPA penalties that share an ID.** The same run warned that 3 pairs of £600 fixed penalties share an ID. Each pair is one person, one date and two offences. Only one of each pair is stored, and one pair member is flagged "updated" every month.
- **OPSS known records.** Today's 06:00 OPSS run logged 310 "Failed to create notice" and 3 "…create case" errors (GlitchTip G and H):
  - `duplicate_error?/1` doesn't match Ash's `InvalidAttribute` "has already been taken", so each known record is reported as an error;
  - the offender is created before the insert fails, which left 3 orphan offenders in dev.

Plan: approved 2027-01-01.

## Todo

- ✅ Verify: read prod's 05:00 SEPA and 06:00 OPSS logs; record them with dev's
- ✅ Build: SEPA discriminator for shared IDs, with tests (failing first)
- ✅ Build: OPSS existing-record check before the offender, and `duplicate_error?/1`, with tests (failing first)
- ✅ Verify: the profile's Checks (both mix roles, dialyzer, credo, sobelow, audit)
- ✅ Verify: orphan offenders counted (dev and prod, read-only) into a Finding
- ✅ Close: changelog (Fixed), the roadmap (#31 ✅ and the OPSS row ✅), #31 comment and close on your go, `/sertantai:session-close`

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

- **Prod, 05:00 SEPA** (read-only, `docker logs` over ssh): identical to dev. "0 new, 10 updated, 181 existing", then "Created 0, Updated 10", and the same 3 shared-ID warnings.
- **Prod, 06:00 OPSS:** 310 notice and 3 case "Failed to create" errors, every one "has already been taken" (0 other errors); 3 offenders created; `job=enforcement.opss status=ok`.
- **Orphan offenders** (no case and no notice; read-only queries): dev 3 and prod `workbench` 3, all created today. None older, so #34's prune (2026-12-26) left none.

## Build

- **SEPA (`83a0b061`):**
  - `ScrapedPenalty` gains `id_discriminator`, and `SepaPenaltyProcessor.id_discriminator/1` is 6 hex of an md5 over type, amount (scale-blind) and offence details;
  - `SepaCoordinator.split_shared_ids/2`: in each group sharing an ID, the record the stored notice holds (same `notice_body`), else the first by offence details, keeps the plain ID. The others are re-processed with the discriminator, and a discriminated ID has no legacy fallback;
  - tests: 3 new in `sepa_coordinator_save_test.exs`, all failing first (`{1, 1, 0}` for the pair), now passing. All 50 SEPA tests pass.
- **OPSS (`0c3eebff`):**
  - `create_notice_from_processed/2` and `create_case_from_processed/2` check for a known OPSS record (`:read_archived`, so archived ones stay archived) before any offender work, and return `{:ok, :duplicate}`;
  - `duplicate_error?/1` also matches `InvalidAttribute` with `constraint_type: :unique`, for a run racing another. It's public (`@doc false`) for its test;
  - tests: `opss_known_records_test.exs`, 8 tests. 6 fail on the old code (the 2 "new record" ones pass), and all 8 pass now. All 85 OPSS tests pass.

## Findings

| # | Finding | Triage | Fix |
|---|---|---|---|
| 1 | #31's 10 updates were 9 VMPs and 1 shared-ID FMP with stale stored amounts, not FMP/costs collisions as the issue guessed: no `sepa_cr_`/`sepa_und_` notice was needed | Recorded; Phase 3 = Phase 2 in dev and prod | In #31's closing comment |
| 2 | 3 orphan offenders in dev and 3 in prod `workbench`, all from today's OPSS run | Parked: deleting them is a DB write (Jason's go). Fold into the next batched deploy, or leave for the next offender prune | — |

## Agent use

| Agent | Model | Task | Result |
|---|---|---|---|
| — | — | No agents used | — |

## Outcome

**Success.** #31 is closed, and both fixes are on main. They aren't deployed yet: they ship with the next release.

Pass rule:
1. **PASS.** Prod's 05:00 SEPA log is read and matches dev: Phase 2 had 10 updated, and Phase 3 saved 10.
2. **PASS.** The 3 new SEPA tests failed first (`{1, 1, 0}`) and pass now. A pair sharing an ID stores 2 notices, and a re-run in either order gives `{0, 0, 2}`.
3. **PASS.** 8 OPSS tests: 6 failed on the old code, and all 8 pass. A known or archived record gives `{:ok, :duplicate}` with no offender, and `duplicate_error?/1` matches a real duplicate insert's error.
4. **PASS.**
   - admin: 1,692 passed;
   - tenant: 225 passed;
   - both runs free of warnings, after `7adddf26` dropped my test's unused `require`;
   - credo, format, codegen (no change), dialyzer, sobelow and the deps audit all pass.
5. **PASS.** #31 has its comment (issuecomment-8277548218) and is closed, on Jason's go.
6. **Parked,** by design: the 1 February runs after the next deploy.
   - SEPA: 0 updated, and 3 new discriminated notices;
   - OPSS: no "Failed to create" lines.

- **Findings:**
  - 1 is recorded (the 10 updates explained);
  - 2 is parked: 3 orphan offenders in dev and 3 in prod `workbench`. Deleting them needs Jason's go, with the next deploy or offender prune.
- **Docs:** none. The scraping CLAUDE.md has no SEPA or OPSS section that's now wrong.
- **Changelog:** two Fixed entries under Unreleased (SEPA pairs, #31; OPSS, for operators).
- **Roadmap:** #31 ✅ (the last v0.4 Must row) and the new OPSS row ✅. **Every v0.4 Must row is done, so the next deploy can be 0.4.0.**
- **GlitchTip:** resolve G and H after a quiet OPSS run (1 February), along with the older parked issues.
- **Knowledge:** none.
