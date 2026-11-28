---
session: Session Plugin
type: ops
status: closed
opened: 2026-11-28
closed: 2026-11-28
plan: .claude/plans/2026-11-28-session-plugin.md
issue: "#21"
depends_on:
  - 2026-11-27-git-hooks.md
outcome: success
summary: >
  Enforcement's session commands now come from the hub's shared sertantai plugin (/sertantai:session-start, /sertantai:session-close), installed at project scope.
  .claude/session-profile.md keeps what is enforcement's own (checks from the repo root, both image roles, the dev DB, runs that write, Svelte 4).
  The local session-start.md and session-close.md are deleted; housekeeping checks core.hooksPath. drift.sh shows all eight columns PASS.
decisions:
  - what: Un-ignore .claude/settings.json and .claude/session-profile.md in .gitignore
    why: The .claude/* rule caught both, and git add -f is banned
    result: settings.local.json stays ignored
lessons:
  - A new file under .claude/ is ignored by default here; check git check-ignore before assuming it will commit
artifacts:
  - .claude/settings.json (new)
  - .claude/session-profile.md (new)
  - .gitignore
  - CLAUDE.md
  - .claude/sessions/README.md
  - .claude/commands/housekeeping.md
  - .claude/commands/github-create-issue.md
enables:
  - "Jason restarts Claude Code to load /sertantai:session-start and /sertantai:session-close (pass rule 5)"
---

# Session: Session Plugin (CLOSED)

## Problem

The hub raised **#21**: the repos' session commands have drifted apart. The hub serves one shared `session-start` and `session-close` as the plugin `sertantai` (marketplace `sertantai-devkit`, `~/Desktop/sertantai-hub/devkit`). Each repo keeps only its differences, in `.claude/session-profile.md`. `drift.sh --repo enforcement` before: `PLUGIN MISSING, START PASS, CLOSE DRIFT:1, HOUSEKEEPING DRIFT:1`.
Plan: `~/.claude/plans/sharded-noodling-fox.md`, approved 2026-11-28.

## Todo

- ✅ Prepare: read the plugin's two SKILL.md files and `required-steps.md`; record `drift.sh` before
- ✅ Build: install the marketplace and plugin at project scope; check `settings.json`
- ✅ Build: write `.claude/session-profile.md` (six sections, every repo-specific line carried over)
- ✅ Build: delete the two local commands; re-point the references; the `hooks-installed` step in `housekeeping.md`
- ✅ Verify: pass rules 1–4; `drift.sh` after
- ✅ Close: follow the plugin's `session-close/SKILL.md`; commit by path to `main` through the hooks; push on Jason's go; Jason restarts and checks rule 5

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
| 1 | Info | `.gitignore` | `.claude/*` ignored the new `settings.json` and `session-profile.md` | Fixed | Two `!` lines; `settings.local.json` still ignored |

## Outcome

**Success.**

| # | Pass rule | Result |
|---|---|---|
| 1 | `drift.sh --repo enforcement` | PASS: all eight columns PASS (before: PLUGIN MISSING, CLOSE DRIFT:1, HOUSEKEEPING DRIFT:1) |
| 2 | Plugin installed; `settings.json` clean | PASS: `sertantai@sertantai-devkit` enabled, project scope; `settings.json` holds only `extraKnownMarketplaces` and `enabledPlugins` (same as the hub's) |
| 3 | Local commands gone; references re-pointed | PASS: no bare `/session-start` or `/session-close` in the four files. The README's historical line about `session-start-desc` is left as history |
| 4 | Profile complete | PASS: six sections. Every repo-specific line of the old commands is carried over (the open-work grep, scope's resources/scrapers/cross-service, agents, runs that write, the dev DB, the checks from the repo root, the docs list). Added: both image roles, the #19 caveats, Svelte 4, commit to `main`. Nothing dropped; the generic steps now come from the plugin |
| 5 | Fresh session shows the profile | Pending: Jason, after restarting |

**Docs:** CLAUDE.md, `.claude/sessions/README.md`, `housekeeping.md` and `github-create-issue.md` name the plugin's commands. No knowledge note changed. No other repo's follow-up.

**Parking list:** empty.

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| 2026-11-28 | — | — | No agents used this session | — | — |
