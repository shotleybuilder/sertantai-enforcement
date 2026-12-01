---
session: Devkit Index and Agents
type: ops
status: active
opened: 2026-12-01
plan: ~/.claude/plans/greedy-wobbling-yao.md   # approved 2026-12-01; copied to .claude/plans/ at close
topics: [devkit]
---

# Session: Devkit Index and Agents (ACTIVE)

## Problem

The hub's `devkit/drift.sh --repo enforcement` (2026-12-01) shows **INDEX DRIFT** and **AGENTS DRIFT:local+pr**:
- **INDEX:** `scripts/maintenance/session_index.py` is the 2026-11-27 copy, not the fleet master `devkit/sessions/session_index.py`. The master, run read-only against this repo, fails 15 docs:
  - 11 with a scalar `depends_on`;
  - 2 with an unquoted `: ` in a list item;
  - 1 with topics not in `topics.conf`.

  The legacy docs pass, so no `session-index.conf` is needed.
- **AGENTS:** the five local `.claude/agents/{clerk,code-reviewer,debugger,plan-reviewer,summariser}.md` shadow the plugin's `sertantai:*`. Those read the profile's `## Stack`, `## Secrets` and `## Agent limits`, which this repo lacks. The local `reviewer` (from legal) has no plugin twin and stays under `## Local agents`.

**Aim:** INDEX PASS and AGENTS PASS, with the plugin agents carrying this repo's facts and limits.

## Scope

- **In:**
  - `scripts/maintenance/session_index.py`;
  - the 15 docs' frontmatter;
  - `.claude/session-profile.md`;
  - removing the five local agents;
  - `CLAUDE.md` and `.claude/sessions/README.md`.
- **Out:**
  - code, tests and config;
  - the hub's masters and `topics.conf` (stop if needed);
  - doc bodies;
  - `--archive`;
  - VERSIONS.
- **Image role:** none. **Cross-service:** none.

## Pass rule (fixed)

1. `drift.sh --repo enforcement`: INDEX PASS and AGENTS PASS. VERSIONS stays BEHIND:3; every other column PASS.
2. `session_index.py --check` exits 0. The rebuild has 0 warnings and the same session count.
3. `.claude/agents/` holds only `reviewer.md`. The profile has `## Stack`, `## Secrets`, `## Agent limits` and `## Local agents`.
4. Every Never item from the five removed agents is in `## Agent limits` or the plugin agent's own rules (side-by-side below).
5. The hooks pass on every commit.

**The stop:**
- a hub master or `topics.conf` change is needed;
- a frontmatter fix would change meaning;
- it reaches 1.5 hours.

## Todo

- ⬜ Prepare: side-by-side of the five local agents against the plugin's, listing the repo facts and Never items to move
- ⬜ Run: INDEX: copy the master; fix the 15 docs' frontmatter; `--check` and rebuild
- ⬜ Run: AGENTS: the profile's `## Stack`, `## Secrets`, `## Agent limits` and `## Local agents`; remove the five local agents
- ⬜ Run: docs: CLAUDE.md's Agent Orchestration and index lines; the sessions README
- ⬜ Smoke-test: `drift.sh --repo enforcement`; `--check`; the hooks
- ⬜ Close

**Runs that write (Jason's go):** the push to GitHub.

**Time box:** 1.5 hours.

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
