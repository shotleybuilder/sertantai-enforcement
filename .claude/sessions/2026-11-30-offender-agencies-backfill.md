---
session: Offender agencies backfill
type: bugfix
status: closed
opened: 2026-11-30
closed: 2026-11-30
plan: .claude/plans/2026-11-30-offender-agencies-backfill.md   # approved 2026-11-30
issue: "#30"
depends_on: [2026-11-29-offender-agencies-pool]
outcome: success
summary: >
  OffenderAgencies.backfill/1 reads Agency, Case, Notice and Offender once each and adds
  every missing (offender, agency) pair with the atomic :add_agency; the mix task wraps it.
  In dev it fixed 3,044 offenders (3,066 agencies) in 22 s with 0 errors, leaving 0 empty
  and 0 partial; agencies with no records were left alone (#34).
decisions:
  - what: add only, never remove an agency
    why: 1,836 offenders list agencies they have no live records for, possibly lost in the 2025 data loss
    result: kept; raised as #34
  - what: one in-memory read per resource rather than per-offender reads or SQL
    why: the old task scanned every case and notice per offender; 55k small rows fit in memory
    result: dry run 1.9 s, real run 21.8 s
lessons:
  - Count the pass-rule threshold from the measured baseline (1,216 + new), not from memory; the plan said 1,221.
  - An untouched row keeps its stored order; only :add_agency sorts.
artifacts:
  - lib/ehs_enforcement/enforcement/offender_agencies.ex
  - lib/mix/tasks/populate_offender_agencies.ex
  - test/ehs_enforcement/enforcement/offender_agencies_backfill_test.exs
  - .claude/plans/2026-11-30-offender-agencies-backfill.md
enables:
  - prod's backfill after admin split step 8
  - "#34 (extra agencies), in the scraper session"
topics: []
---

# Session: Offender agencies backfill (CLOSED)

## Problem

In dev (`workbench`, live rows), 2,991 offenders with cases or notices have empty `agencies`, and 53 more are missing an agency they have records for. `mix populate_offender_agencies` would fix only the empty ones, and it does the per-offender table scan #26 removed (every case and notice read per offender, plus N+1 agency loads).

Plan: `.claude/plans/2026-11-30-offender-agencies-backfill.md` (from `~/.claude/plans/greedy-wobbling-yao.md`), approved 2026-11-30.

## Todo

- ✅ Reproduce: backfill test (4 offender shapes, dry run, archived), fails on HEAD
- ✅ Fix: `OffenderAgencies.backfill/1` (4 selects, `:add_agency` per missing pair); mix task wraps it
- ✅ Verify: both roles green; format, credo, warnings, codegen check
- ✅ Verify: push (Jason's go), both CI test jobs green (run 46378165837 on d8bb5cc7: Test admin and Test tenant pass; Code Quality fails at Dialyzer and Frontend Quality at formatting, as on 1e329643 and 1db39a31)
- ✅ Verify in dev: backup, dry run, real run, SQL check + 5 spot checks (Jason's go)
- ✅ Close (#30 comment; extra-agencies issue — Jason's go)

## Pass rule (fixed)

1. The new test fails on HEAD (recorded) and passes after.
2. Both roles have 0 failures (admin ≥ 1,221 + new; tenant ≥ 37).
3. The mix task holds no `Ash.load` and no per-offender `Ash.read` (grep).
4. Format is clean, credo is clean on the changed files, there are no new compile warnings in a changed file, and `mix ash.codegen --check` shows no pending migration.
5. **Dev (Jason's go):**
   - the dry run reports a count and writes nothing (checked with the SQL check before and after);
   - after the real run, the SQL check shows 0 empty-with-records and 0 missing-some;
   - the extra-agency count is unchanged;
   - 5 spot-checked offenders match their records' agencies;
   - the run takes under 5 minutes.
6. CI's `Test admin` and `Test tenant` are green on the pushed code commit (Jason's go to push).

**The stop:** go back to Jason if:
- the in-memory read of cases and notices is too slow or too large (more than 2 minutes, or memory trouble);
- the real run's errors are more than 0;
- the counts move in a way the add-only logic can't explain.

## Scope

- **In:** `OffenderAgencies.backfill/1`, the `populate_offender_agencies` mix task, and the new test.
- **Out:**
  - removing agencies an offender has no records for (1,836 offenders: a Finding);
  - prod's run (after step 8);
  - the scrapers;
  - any new Offender action or migration.
- **Image role:** admin. The tenant run must stay green.
- **Cross-service:** none.

## Dependencies

- ✅ `2026-11-29-offender-agencies-pool` (#26): Offender `:add_agency`, `OffenderAgencies`

## Parking list

- Finding 1 → #34, Finding 2 → #35 (raised 2026-11-30).

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Data | dev `offenders` | 1,836 offenders list an agency they have no live records for (HSE 3,055, EA 3,231, ORR 47 pairs). 3,375 offenders have no records at all, inserted Aug–Nov 2025. They may be offenders whose records were lost in the 2025 data loss, or offenders matched before a failed create. | Out of scope (add-only). Parked → #34 | — |
| 2 | Nit | `legislation_matcher_test.exs` (async) | The first full admin run hit 2 `40P01` deadlocks in `Legislation.create`; the file passed 3 times alone and the full rerun was clean. The same flake is Finding 3 in `2026-11-28-metrics-refresh-trigger`, with no issue. The archival session's fix for the same thing was `async: false`. | Fact: not this change. Parked → #35 | — |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| — | none | — | No agents were used | — | — |

## Reproduce and fix (2026-11-30)

- **On HEAD:** 0/4 passed. `backfill/1` was undefined, and the source check found `Ash.load` in the task. The test's shapes all built.
- **Fix (54ca00b1):**
  - `OffenderAgencies.backfill/1` reads Agency, Case, Notice and Offender once each with `Ash.Query.select`, then calls `:add_agency` once per missing pair;
  - the mix task wraps it and exits 1 on any error.
- **Checks:**

  | Check | Result |
  |---|---|
  | admin suite | first run: 1,218/1,220 (2 deadlocks, Finding 2); rerun: 1,220 passed, 246 skipped, 0 failures |
  | tenant suite | 37 passed |
  | the new test | 4 passed (and 5 in `agency_auto_population_test`) |
  | format | clean |
  | credo `--strict`, the 3 changed files | no issues |
  | compile warnings in the changed files | none |
  | `mix ash.codegen --check` | exit 0 |

## Dev run (2026-11-30, Jason's go)

- **Backup:** `~/Backups/sertantai-enforcement/sertantai_enforcement_dev_20261130_080105_pre30_backfill.dump` (24 MB, 377 TOC entries).
- **The SQL check** (live rows in `workbench`):

  | | live | empty with records | missing some | has extra | agencies, no records | last `updated_at` |
  |---|---|---|---|---|---|---|
  | before | 33,610 | 2,991 | 53 | 1,836 | 3,375 | 07:29:50 |
  | after the dry run | 33,610 | 2,991 | 53 | 1,836 | 3,375 | 07:29:50 (unchanged) |
  | after the real run | 33,610 | **0** | **0** | 1,836 | 3,375 | 08:01:54 |

- **Dry run:** 3,044 offenders missing 3,066 agencies, 0 written, 1.9 s.
- **Real run:** 3,044 updated, 0 errors, 21.8 s (24 s wall). Exactly 3,044 offenders have `updated_at` after 08:01. No Oban job ran while the task had the app up.
- **A second dry run:** 0 offenders, 0 agencies.
- **5 random spot checks** (4 HSE-only notice offenders, and 1 with 3 cases from EA and HSE): each offender's `agencies` equals its records' agencies.

## Outcome (2026-11-30): success

| # | Pass-rule line | Result |
|---|---|---|
| 1 | New test fails on HEAD, passes after | PASS (0/4, then 4/4) |
| 2 | Both roles 0 failures | PASS (admin 1,220 passed on rerun; tenant 37). The plan's "≥ 1,221 + new" was miscounted: the baseline was 1,216, so 1,216 + 4 = 1,220 |
| 3 | No `Ash.load` and no `Ash.read` in the task | PASS (grep, and the source test) |
| 4 | Format, credo, warnings, codegen | PASS |
| 5 | Dev: dry run writes nothing; 0 empty and 0 partial after; extras unchanged; 5 spot checks; under 5 minutes | PASS (24 s wall) |
| 6 | CI `Test admin` and `Test tenant` green on the pushed code | PASS (run 46378165837 on d8bb5cc7). Code Quality (Dialyzer) and Frontend Quality (formatting) fail, as on the earlier commits |

- **Findings:** 1 → #34, 2 → #35; none fixed here.
- **Docs:** none changed. The behaviour is internal to the mix task, whose moduledoc was rewritten. No other repo depends on it.
- **Knowledge:** none; no topic covers this.
- **Next:** admin split step 5 (the frontend split), with #13 and the Svelte lint and format plugins.

