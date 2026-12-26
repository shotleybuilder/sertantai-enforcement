---
session: Offender stale agencies
type: bugfix
status: active
opened: 2026-12-26
version: "0.4"
plan: ~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md   # approved 2026-12-26; copied to .claude/plans/ at close
issue: "#34"
---

# Session: Offender stale agencies (ACTIVE)

## Problem

Offenders list agencies they have no live cases or notices from (#34). In dev (`workbench`, 2026-12-26) there are 2,992 stale pairs on 2,976 offenders (EA 1,738, HSE 1,185, ORR 50, NRW 16, CAA 2, MCA 1), all inserted 2025-08-10 to 2025-12-21, and 884 live offenders have no records at all. Four matchers still set `agencies` before the record exists (EA, HSE, MCA, ORR), so a failed record leaves the agency behind.
Jason, 2026-12-26: prune the stale pairs, and archive the offenders with no records.
Plan: `~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md`, approved 2026-12-26.

## Todo

- ✅ Fix: matchers stop setting `agencies` (EA, HSE, MCA, ORR), tests first
- ✅ Fix: Offender `:remove_agency` (atomic, re-checks live records), tests first
- ✅ Fix: `OffenderAgencies.prune/1` + `mix prune_offender_agencies` (prune pairs, archive record-less offenders), tests first
- ✅ Verify: the profile's backend Checks
- ✅ Verify: dev dry run, then the real run (your go), then the check SQL at 0
- ✅ Verify: push (your go), CI green (`06592836..a4f6ac37`, run 51956222983: backend ✓, frontend skipped)
- ⬜ Close: CHANGELOG (Fixed), the v0.4 row, the prod follow-up noted, session close

## Pass rule (fixed)

1. The new tests (matchers, `:remove_agency`, `prune/1`) fail before the code and pass after.
2. The profile's backend Checks pass: both roles' `mix test --warnings-as-errors`, compile, format, `credo --strict`, `ash.codegen --check`, dialyzer, sobelow, deps-audit.
3. `grep -rn "agencies: \[" lib/` finds nothing in a matcher or processor.
4. Dev, after the run (Jason's go): the check SQL finds 0 stale pairs and 0 live offenders with no live records; a second dry run finds 0.
5. Pushed, with CI green (Jason's go).

**The stop:** the dry run's counts are more than 10% off the read-only counts; an archive fails for a reason other than live children; the atomic fragment won't work under Ash; 3 hours pass.

## Scope

- **In:** `Offender` (`:remove_agency`, no attribute change, no migration); `Enforcement.OffenderAgencies` (`prune/1`); `mix prune_offender_agencies`; `agencies/ea/offender_matcher.ex`, `agencies/hse/offender_matcher.ex`, `scraping/mca/mca_ai_case_processor.ex`, `scraping/orr/orr_ai_case_processor.ex`; tests; CHANGELOG, roadmap.
- **Out:** recovering lost records; the MCA case-create errors (GlitchTip C); the frontend and `/api`; the prod run and the release to `public` (a later deploy session, via `bin/… eval`).
- **Image role:** admin. The tenant sees the result after a release.
- **Cross-service:** none.

## Dependencies

- ✅ `2026-11-29-offender-agencies-pool` (#26: `OffenderAgencies.add/3`, `:add_agency`)
- ✅ `2026-11-30-offender-agencies-backfill` (#30: `backfill/1`; Finding 1 is #34)

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Nit | `agencies/hse/offender_matcher.ex` | No caller in `lib/`, and its create always failed (it passed `normalized_name`, which `Offender :create` doesn't accept); it also wrote `agencies: [:hse]`, an atom | Take | Deleted in `b7eed019` (its new test showed the create error) |

## Build (2026-12-26)

- **`b7eed019`:** the EA, MCA and ORR matchers no longer write `agencies`; the HSE matcher was deleted (Finding 1); Offender `:remove_agency`; `OffenderAgencies.prune/1`; `mix prune_offender_agencies`.
  - Tests first: 7 matcher tests failed before the fix (EA 1, MCA 2, ORR 2, HSE 2), and all 8 prune tests failed. All pass now.
- **Checks:** format, compile, `credo --strict` (no issues), `ash.codegen --check` (no migration), admin 1,491 passed, tenant 99 passed, dialyzer 0 (16 skipped, as before), sobelow, deps-audit: all PASS. `grep -rn "agencies: \[" lib/` finds nothing.
- **Dev dry run** (read-only): 2,658 stale agencies on 2,658 offenders that have records, and 884 offenders with no records.
  - This matches the SQL exactly: the SQL's 2,992 pairs and 2,976 offenders include the 334 pairs on the 318 no-record offenders that list an agency.
  - No no-record offender is held by a match review, so no archive should be skipped.
- **Dev run** (Jason's go, 2026-12-26):
  - the dump first: `~/backups/sertantai_enforcement_dev-2026-12-26-134204-pre-prune.dump` (112,546,643 bytes, 410 entries);
  - `mix prune_offender_agencies`: 2,658 offenders updated, 884 archived, 0 skipped, 0 errors, in 33 s;
  - the check SQL after: 0 stale pairs, 0 live offenders with no records, and 0 missing pairs (nothing over-pruned);
  - live offenders went from 35,690 to 34,806, and archived from 557 to 1,441;
  - a second dry run finds 0 of each.

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
