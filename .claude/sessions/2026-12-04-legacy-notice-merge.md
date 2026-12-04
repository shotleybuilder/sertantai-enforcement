---
session: Legacy Notice Merge
type: ops
status: pending
opened: 2026-12-04
issue: "#18"
topics: [deploy]
depends_on: [2026-12-01-admin-split-preflight]
---

# Session: Legacy Notice Merge (PENDING)

## Problem

Prod's data for the cutover (8d, `2026-12-01-admin-split-cutover`) comes from dev's `workbench` (Jason, 2026-12-04). Dev holds every legacy case, but not every legacy notice. Below are the groups in `.claude/reviews/2026-12-02-legacy-vs-dev-diff.md` §5, and what happens to each:

| Group | What | Fate |
|---|---|---|
| 1 | 3,548 real HSE notices (2019 to Sep 2025; dev has only 24 HSE notices with a 2025 action date) | merged in |
| 2 | 3,633 EA notices (mostly 1998–2015) | merged in |
| 3 | 657 EA notices that conflict | dev's version kept |
| 4 | 3,333 EA notices mis-filed under HSE (junk) | never carried |

This session merges groups 1 and 2 into dev's `workbench`, so that the cutover loses nothing. 8d waits for it.

## Draft todo

- ⬜ Restore `ehs_enforcement_prod-2026-12-02.dump` (`~/backups/sertantai-enforcement/`, sha256 `19c1a343…b194`) into a throwaway local Postgres. Never into `sertantai_enforcement_dev` or its volume.
- ⬜ Build a mix task, `ehs.legacy_notices`, with ExUnit tests. It creates the notices with Ash actions as `Actor.system("mix:legacy_notices")`, following §5's merge rules:
  - group 1 is keyed on `regulator_id`;
  - group 2 is keyed on the event reference, the date and the registration id, because the registration id alone collides;
  - agencies are mapped by code;
  - the missing offenders (about 26) are re-linked or created;
  - group 4 (3,333 rows) is skipped;
  - group 3's 657 conflicts keep dev's version, and each one is written to a report.
- ⬜ Dry run: print the counts per group and check them against the diff report.
- ⬜ Run it on dev (a dev DB write: Jason's go). Then check the dev row counts, and that a second run adds 0.
- ⬜ Close: record the counts in 8d's doc.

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
