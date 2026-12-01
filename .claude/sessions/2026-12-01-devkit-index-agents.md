---
session: Devkit Session Index and Plugin Agents
type: ops
status: pending
opened: 2026-12-01
---

# Session: Devkit Session Index and Plugin Agents (PENDING)

## Problem

The hub's `devkit/drift.sh --repo enforcement` (2026-12-01) shows **INDEX DRIFT** and **AGENTS DRIFT**:
- **INDEX:** replace `scripts/maintenance/session_index.py` with the hub's master `devkit/sessions/session_index.py`; put this repo's differences (`format_start`, `feedback_registers`, `max_lines`) in `scripts/maintenance/session-index.conf`; fix what `--check` then lists.
- **AGENTS:** the plugin's `sertantai:clerk`, `code-reviewer`, `debugger`, `plan-reviewer` and `summariser` replace the local `.claude/agents/*.md`. First move what is specific to this repo (stack, command dirs, secret names, the Never items) into new `## Stack`, `## Secrets` and `## Agent limits` sections of `.claude/session-profile.md` (the hub's profile is the example); then remove each local agent, or list it under `## Local agents` with the reason. The local `reviewer` (from sertantai-legal) needs a decision too. Update CLAUDE.md's Agent Orchestration table.

## Todo (draft, to plan)

- ⬜ Prepare: diff the local agents against the plugin's; read the hub's profile
- ⬜ Run: the index master and `session-index.conf`; `--check` clean
- ⬜ Run: the profile sections, then the agents removed or listed; CLAUDE.md
- ⬜ Smoke-test: `drift.sh --repo enforcement` shows INDEX and AGENTS PASS
- ⬜ Close

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
