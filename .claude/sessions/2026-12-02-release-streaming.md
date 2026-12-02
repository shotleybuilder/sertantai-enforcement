---
session: Release Streaming
type: bugfix
status: pending
opened: 2026-12-02
issue: "#38"
enables: [2026-12-01-admin-split-cutover]
---

# Session: Release Streaming (PENDING)

## Problem

#38, moved out of 8b (`2026-12-01-admin-split-deploy-tooling`) by Jason's choice on 2026-12-02. The release draft, the checks and Publish hold whole tables in memory. `Checks.context/2` loads every item and the published copies. On the first full release in dev (92,287 items), the peak `:erlang.memory(:total)` was:
- draft: 1.8 GB (31.6 s);
- checks: 2.6 GB (36.4 s);
- with the `PublishRelease` job in the same VM: 4.3 GB (Publish 121 s).

The prod compose limits enforcement to 1g today. Step 8d gives the admin container a memory limit, so these reads need streaming or chunking first (per table, or by row-id ranges), with the memory measured again.

Admin image only: `lib/ehs_enforcement/enforcement/releases/` (`draft.ex`, `checks.ex` and `checks/`, `apply.ex`, which already uses `strategy: [:stream]` in places, and `publish.ex`) and their tests.

## Todo (draft)

- ⬜ Diagnose: measure each phase's peak again in dev; find which reads load whole tables
- ⬜ Fix: stream or chunk the draft, the checks' context and Publish's reads (Ash `stream`, keyset pagination)
- ⬜ Verify: both role test runs; the full dev release again, peaks recorded against a limit for 8d
- ⬜ Close (closes #38)

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
