---
session: Offender agencies backfill
type: bugfix
status: active
opened: 2026-11-30
plan: ~/.claude/plans/greedy-wobbling-yao.md   # approved 2026-11-30
issue: "#30"
depends_on: 2026-11-29-offender-agencies-pool
topics: []
---

# Session: Offender agencies backfill (ACTIVE)

## Problem

In dev (`workbench`, live rows), 2,991 offenders with cases or notices have empty `agencies`, and 53 more are missing an agency they have records for. `mix populate_offender_agencies` would fix only the empty ones, and it does the per-offender table scan #26 removed (every case and notice read per offender, plus N+1 agency loads).

Plan: `~/.claude/plans/greedy-wobbling-yao.md`, approved 2026-11-30.

## Todo

- ⬜ Reproduce: backfill test (4 offender shapes, dry run, archived), fails on HEAD
- ⬜ Fix: `OffenderAgencies.backfill/1` (4 selects, `:add_agency` per missing pair); mix task wraps it
- ⬜ Verify: both roles green; format, credo, warnings, codegen check
- ⬜ Verify: push (Jason's go), both CI test jobs green
- ⬜ Verify in dev: backup, dry run, real run, SQL check + 5 spot checks (Jason's go)
- ⬜ Close (#30 comment; extra-agencies issue — Jason's go)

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

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Data | dev `offenders` | 1,836 offenders list an agency they have no live records for (HSE 3,055, EA 3,231, ORR 47 pairs). 3,375 offenders have no records at all, inserted Aug–Nov 2025. They may be offenders whose records were lost in the 2025 data loss, or offenders matched before a failed create. | Out of scope (add-only). An issue, if Jason gives the go | — |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
