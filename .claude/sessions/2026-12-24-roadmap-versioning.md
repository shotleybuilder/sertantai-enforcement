---
session: Roadmap and versioning
type: ops
status: active
opened: 2026-12-24
version: "0.4"
plan: ~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md   # approved 2026-12-24; copied to .claude/plans/ at close
issue: "#43"
---

# Session: Roadmap and versioning (ACTIVE)

## Problem

Enforcement has no roadmap (#43, the hub's devkit brief of 2026-12-01). The only one, `docs-dev/ROADMAP.md`, dates from January 2025. Meanwhile 37 issues and 12 session docs are open, prod 0.3.0 is 11 packages below the fleet's security floors, and GlitchTip has 7 open errors. `.gitignore`'s `.claude/*` also hides `.claude/versions/`, so drift shows ROADMAP MISSING.

Aim: a roadmap per version line, with v0.4 active ("safe and correct", Jason 2026-12-24), so the backlog is ordered. Pruning is hard (Jason, 2026-12-24).

Plan: `~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md`, approved 2026-12-24.

## Todo

- ⬜ Design: read the 8 pending/suspended docs and #10's state; draft the rows
- ⬜ Build: un-ignore `.claude/versions/`; write v0.2, v0.3 (from CHANGELOG) and v0.4
- ⬜ Build: close the superseded session docs; tag the rest with `version:` where they fit a row
- ⬜ Verify: Jason reorders v0.4 (the stop); pass rules 1–5
- ⬜ Close: the GitHub closes (#43, #1, #7, #10 if done) on Jason's go; session close

## Pass rule (fixed)

1. `git check-ignore .claude/versions/v0.4.md` prints nothing, and the 3 roadmap files are committed.
2. `session_index.py --check` passes, and `--versions` lists v0.4 as active with this session.
3. `drift.sh --repo enforcement` (in the hub) shows ROADMAP PASS and INDEX PASS.
4. Every open issue number from `gh issue list --state open` appears in `v0.4.md` (scripted grep: 0 missing).
5. Every pending or suspended session doc is on a row or closed.
6. Jason has approved v0.4's Must order.

**The stop:** after drafting `v0.4.md`, before any commit, show Jason the Must and Should order to reorder. Also stop if a session doc's state is unclear from reading it.

## Scope

- **In:** `.gitignore` (`!.claude/versions/`); `.claude/versions/v0.2.md`, `v0.3.md`, `v0.4.md`; the frontmatter and status of the stale session docs; this doc.
- **Out:** any code, dependency, CI or devkit copy (each is a v0.4 row for its own session); CHANGELOG (`Changelog: none — planning only`); the other repos.
- **Cross-service:** none. `drift.sh` in the hub is only read. Image roles: none.

## Dependencies

- ✅ `2026-12-07-deploy-0-3-0` (0.3.0 in prod: the last release)

## Runs that write (each Jason's go)

- The push to GitHub.
- Closing #43, #1 and #7 (and #10 if it's done), with a closing comment each.

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| 2026-12-24 | — | — | None planned | — | — |
