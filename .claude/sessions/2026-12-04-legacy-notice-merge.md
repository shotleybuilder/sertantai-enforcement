---
session: Legacy Notice Merge
type: ops
status: active
plan: .claude/plans/legacy-notice-merge.md   # approved 2026-12-04
opened: 2026-12-04
issue: "#18"
topics: [deploy]
depends_on: [2026-12-01-admin-split-preflight]
---

# Session: Legacy Notice Merge (ACTIVE)

## Problem

Prod's data for the cutover (8d, `2026-12-01-admin-split-cutover`) comes from dev's `workbench` (Jason, 2026-12-04). Dev holds every legacy case, but not every legacy notice. Below are the groups in `.claude/reviews/2026-12-02-legacy-vs-dev-diff.md` §5, and what happens to each:

| Group | What | Fate |
|---|---|---|
| 1 | 3,548 real HSE notices (2019 to Sep 2025; dev has only 24 HSE notices with a 2025 action date) | merged in |
| 2 | 3,633 EA notices (mostly 1998–2015) | merged in |
| 3 | 657 EA notices that conflict | dev's version kept |
| 4 | 3,333 EA notices mis-filed under HSE (junk) | never carried |

This session merges groups 1 and 2 into dev's `workbench`, so that the cutover loses nothing. 8d waits for it.

Plan: `.claude/plans/legacy-notice-merge.md`, approved 2026-12-04. A read-only check of the dump against dev reproduced the report's counts exactly (the plan's Context).

## Todo

- ⬜ Build: `LegacyNotices` (parse, classify, create and offenders) with tests
- ⬜ Build: `mix ehs.legacy_notices` (dry run, `--write`, `--report`)
- ⬜ Verify: the dry run against rule 1; the checks
- ⬜ Run: `--write` on dev (Jason's go); rule 2; the second dry run
- ⬜ Close: counts into 8d's doc; the offender-totals finding

## Pass rule (fixed)

1. The dry run prints exactly: new HSE 3,548; new EA 3,633; junk 3,333; HSE in dev 28,530; EA in dev 1,146 (of them, the conflict count written to the report); 21 offenders to resolve.
2. **`--write` on dev** (Jason's go) leaves:
   - `workbench.notices` live rows going from 48,061 to **55,242**;
   - HSE notices with a 2025 action date going from 24 to at least 1,800;
   - 0 errors.
3. **A second dry run** shows 0 new.
4. The new tests pass, and the profile's Checks pass (both roles' suites, compile, format, credo, codegen check, dialyzer, sobelow).
5. The close: the index check is clean, `git status` is clean, and 8d's doc records the counts.

**The stop:** back to Jason if:
- a count in rule 1 differs;
- any create fails on a policy or a constraint;
- the merge needs a resource or migration change;
- 4 hours pass.

## Scope

- **In:** the mix task and its tests, plus the scratch restore.
- **Out:** prod, the legacy DB itself, and cases (dev already has every legacy case). Legacy-only tables (users, tokens, events) are also out.
- **Cross-service:** none.

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
