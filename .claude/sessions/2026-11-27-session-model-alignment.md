---
session: Session Model Alignment
type: feature
status: active
opened: 2026-11-27
plan: .claude/plans/2026-11-27-session-model-alignment.md   # approved 2026-11-27 (copy of ~/.claude/plans/sharded-noodling-fox.md)
issue: "#14"
---

# Session: Session Model Alignment (ACTIVE)

## Problem

Enforcement ran sessions the old way: an issue-tied doc, a `.current-session` marker, the `session-start-desc` / `session-end-*` commands, and session docs gitignored. Auth, the hub, legal and SIF now share a newer model: frontmatter docs with a status lifecycle, plan mode first, `/session-start`, `/session-close` and `/housekeeping`, named agents, review standards, and docs committed to git. Enforcement should run the same way (#14).
Plan: `~/.claude/plans/sharded-noodling-fox.md`, approved 2026-11-27.

## Todo

- ✅ Build: sessions README and the index script (1, 5)
- ✅ Build: commands; retire the old ones (2)
- ✅ Build: agents and review standards (3, 4)
- ✅ Build: .gitignore, .current-session untracked, today's two docs converted (6, 7)
- ✅ Build: CLAUDE.md (8)
- ✅ Verify: run the pass rule
- ⬜ Close: commit by path (Jason's go), then `/session-close` in the new format

## Pass rule (fixed)

1. `git check-ignore` reports `.claude/sessions/2026-11-27-*.md` as not ignored. `sessions.db`, `.current-session` and `settings.local.json` are ignored. `git ls-files .claude/sessions/.current-session` is empty.
2. `/usr/bin/python3 scripts/maintenance/session_index.py` exits 0 with no WARN lines and indexes both of today's docs.
3. `grep -rn "backend/\|4006\|5173\|AuthProxyController\|sertantai-hub" .claude/agents .claude/commands .claude/review-standards .claude/sessions/README.md` returns only deliberate cross-references, e.g. "hub sign-in on :5173".
4. No leftover references to the retired commands: `grep -rn "current-session\|session-end-" .claude CLAUDE.md docs-dev scripts` is empty, apart from the legacy note.
5. `git diff --stat` touches only the files in Scope; no app code changes.

**The stop:** go back to Jason if the `.gitignore` change would un-ignore anything other than `.claude/{agents,commands,review-standards,reviews,sessions,skills}`, would ignore a file that's currently tracked, or if a peer's files disagree with this plan.

## Scope

- **In:** `.claude/` (sessions README, commands, agents, review-standards, reviews, plans), `.gitignore`, CLAUDE.md (the session section, Agent Orchestration, the 5173→5174 port fix), and `scripts/maintenance/session_index.py`.
- **Out:**
  - app code;
  - other repos;
  - the other enforcement skills;
  - the template Ash skills (with #15);
  - git hooks (parked).
- **Cross-service:** none.

## Dependencies

- ✅ Peer answers from the hub and SIF (2026-11-27)
- ⬜ The crawlable-public-site session is suspended (its prod deploy is waiting on Jason). Its work is still uncommitted and will be committed separately.

## Parking list

- **Git hooks:** the hub's `.githooks/` (path-aware checks, a docs-only mode, a tenant-name scan from `~/.config/sertantai/tenant-names`) → a later session. It would also give the session-doc `--check` a pre-commit gate.
- **Template Ash skills** (`creating-ash-resources`, `multi-tenant-resources`) → with #15, the auth alignment.

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Decision 1: Git tracking of session docs

Jason, 2026-11-27: track them, using auth's `.gitignore` pattern.
- `.claude/*` is ignored, with agents, commands, dev-notes, plans, review-standards, reviews, sessions and skills re-included.
- `sessions.db` and `.current-session` are ignored.
- `dev-notes` is re-included because it is already tracked.

## Decision 2: sessions.db

Jason, 2026-11-27: adopt the index.
- It uses the hub's `session_index.py` rather than SIF's, as the hub advised later that day. The hub's version has the same tables without SIF's feedback tables, and adds a `--check` validator.
- `/session-close` runs it.

## Decision 3: Track `.claude/plans/`

Jason, 2026-11-27: yes, to match the hub's latest `/session-close` (e89ff3c), which copies the plan into the repo because `~/.claude/plans/` isn't backed up.
- This adds `plans/` to the re-include list, beyond the approved plan.

## Read: peer answers (2026-11-27)

- **Hub:**
  - **Reference:** the hub's copy of auth's model (auth is the origin).
  - **Added since:** `/housekeeping`, the Agent-use table, plan mode first.
  - **Copy and adapt:** the five agents, the three commands, the sessions README, the review standards, and the CLAUDE.md Agent Orchestration section.
  - **Hub-only:** the `multi-repo-deploy-orchestration` skill.
  - **Why commit:** session docs are committed because GitHub is their only off-machine copy.
- **SIF:**
  - `sessions.db` is built from the docs' frontmatter. It's rebuilt by hand and at close, and nothing reads it automatically.
  - The `sif/` subfolder and the MM-DD-YY naming are fractalaw leftovers; use `YYYY-MM-DD-<slug>.md`.
  - Quote YAML values that contain ": ".
- **Legal** wasn't messaged (busy). Its model is the same, plus bug-session commands and a `session-archive` skill.

## Verify: pass rule (2026-11-27)

1. PASS: both 2026-11-27 docs not ignored; sessions.db, .current-session and settings.local.json ignored; the marker is untracked. No tracked `.claude` file became ignored.
2. PASS: `session_index.py` indexed 2 sessions with 0 warnings (exit 0); `--check` exit 0.
3. PASS: the remaining matches are deliberate cross-references only (the hub's :5173 sign-in, the "copied from sertantai-hub" provenance lines, the debugger's never-edit-other-repos rule).
4. PASS: only this doc and the README's legacy note mention the retired commands.
5. PASS: this session's files are `.claude/{agents,commands,plans,review-standards,reviews,sessions}`, `.gitignore`, `CLAUDE.md` and `scripts/maintenance/`. The app-code changes in the tree are the suspended crawlable session's (uncommitted) and go in their own commit.

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| 2026-11-27 | none | | | | |
