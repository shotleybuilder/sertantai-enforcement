---
session: Session Plugin
type: ops
status: active
opened: 2026-11-28
plan: ~/.claude/plans/sharded-noodling-fox.md   # approved 2026-11-28; copied to .claude/plans/ at close
issue: "#21"
depends_on:
  - 2026-11-27-git-hooks.md
---

# Session: Session Plugin (ACTIVE)

## Problem

The hub raised **#21**: the repos' session commands have drifted apart. The hub serves one shared `session-start` and `session-close` as the plugin `sertantai` (marketplace `sertantai-devkit`, `~/Desktop/sertantai-hub/devkit`). Each repo keeps only its differences, in `.claude/session-profile.md`. `drift.sh --repo enforcement` before: `PLUGIN MISSING, START PASS, CLOSE DRIFT:1, HOUSEKEEPING DRIFT:1`.
Plan: `~/.claude/plans/sharded-noodling-fox.md`, approved 2026-11-28.

## Todo

- ⬜ Prepare: read the plugin's two SKILL.md files and `required-steps.md`; record `drift.sh` before
- ⬜ Build: install the marketplace and plugin at project scope; check `settings.json`
- ⬜ Build: write `.claude/session-profile.md` (six sections, every repo-specific line carried over)
- ⬜ Build: delete the two local commands; re-point the references; the `hooks-installed` step in `housekeeping.md`
- ⬜ Verify: pass rules 1–4; `drift.sh` after
- ⬜ Close: follow the plugin's `session-close/SKILL.md`; commit by path to `main` through the hooks; push on Jason's go; Jason restarts and checks rule 5

## Pass rule (fixed)

1. `drift.sh --repo enforcement`: PASS for PLUGIN, START, CLOSE and HOUSEKEEPING; still PASS for LIGHT, CALLS, HOOKS and INDEX.
2. `claude plugin list` shows `sertantai@sertantai-devkit` enabled at project scope; `.claude/settings.json` holds only the marketplace and plugin entries.
3. The two local commands are gone; no bare `/session-start` or `/session-close` in CLAUDE.md, the sessions README, `housekeeping.md` or `github-create-issue.md`.
4. The profile has all six sections and carries every repo-specific line of the old commands (any line dropped is named here).
5. Jason, after restarting: `/sertantai:session-start` shows the profile injected.

**The stop:** the install fails or needs the hub changed; drift fails START or CLOSE on the plugin's own text; the install writes more than the plugin into `settings.json`.

## Scope

- **In:** `.claude/settings.json` (new), `.claude/session-profile.md` (new), deleting `session-start.md` and `session-close.md`, `CLAUDE.md`, `.claude/sessions/README.md`, `housekeeping.md`, `github-create-issue.md`.
- **Out:** the plugin and the hub; `settings.local.json`; the index script; git hooks.
- **Cross-service:** none.

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
