---
session: Devkit Index and Agents
type: ops
status: closed
opened: 2026-12-01
closed: 2026-12-01
plan: .claude/plans/devkit-index-agents.md   # approved 2026-12-01
outcome: success
topics: [devkit]
summary: >
  The session index script is now the fleet master (14 docs' frontmatter fixed
  in form only), and the devkit plugin's shared agents replace the five local
  ones, with this repo's facts and limits moved into the profile's Stack,
  Secrets and Agent limits. drift shows every column PASS except VERSIONS
  (BEHIND:3, the SvelteKit 3 session).
decisions:
  - what: No session-index.conf
    why: the master passes the legacy docs as they are (they got frontmatter on 2026-11-28)
    result: none needed; the README says so
  - what: Keep the local reviewer, listed under ## Local agents
    why: sertantai-legal's document reviewer has no plugin twin
    result: drift AGENTS PASS with it listed
---

# Session: Devkit Index and Agents (CLOSED)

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

- ✅ Prepare: side-by-side of the five local agents against the plugin's, listing the repo facts and Never items to move
- ✅ Run: INDEX: copy the master; fix the 15 docs' frontmatter; `--check` and rebuild
- ✅ Run: AGENTS: the profile's `## Stack`, `## Secrets`, `## Agent limits` and `## Local agents`; remove the five local agents
- ✅ Run: docs: CLAUDE.md's Agent Orchestration and index lines; the sessions README
- ✅ Smoke-test: `drift.sh --repo enforcement`; `--check`; the hooks
- ✅ Close

**Runs that write (Jason's go):** the push to GitHub.

**Time box:** 1.5 hours.

## Prepare: the side-by-side (pass rule 4)

The plugin agents already cover the general Never items: no writes to the dev DB or another service's DB, no reset, migrate or rollback, no Docker volume, no prod or `*.sertantai.com` host, no edits to existing migrations or snapshots, no other repo, no secrets, no route-shape change, no weakened security check, and no git. The five removed agents named these repo-specific items, which moved to the profile:

| From the local agent | Now in |
|---|---|
| `sertantai_enforcement_dev` named, never `ehs_enforcement_dev`; the volume `sertantai-enforcement_postgres_data` | `## Agent limits` |
| No scraper against a live regulator site; saved fixtures (debugger, code-reviewer) | `## Agent limits` |
| Ash patterns only: `Ash.*` with `actor:`, `AshPhoenix.Form`, no `Repo` (debugger) | `## Agent limits` (plus no `authorize?: false` in tests) |
| No weakened JWT `aud`, the admin check, an Ash policy (debugger) | `## Agent limits` (plus `nbf`, `Tenant.Actor` and the Electric allow-list) |
| Never edit `../sertantai-auth`, `../sertantai-hub`, `~/Desktop/sertantai-stack` | `## Agent limits` |
| The `/api` route shapes the frontend depends on | `## Agent limits` |
| AI provider keys, `SECRET_KEY_BASE`, real JWTs and cookies (all five) | `## Secrets` (plus `ELECTRIC_SECRET`, the Sentry DSNs, `GHCR_TOKEN`) |
| The layout, commands from the repo root, the backend/frontend split, the auth model | `## Stack` |
| No Playwright, no server start (code-reviewer, debugger) | the plugin's rules, plus `## Agent limits` |

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Low | this session | The subagent list loaded at this session's start still shows the five local agents; the plugin's `sertantai:*` take over from the next session. Check it there before relying on one. | Noted | — |
| 2 | Low | the drift brief | The brief's "Then" asks for a refused test commit naming a fake tenant. Ran it with a throwaway `SERTANTAI_TENANT_NAMES` file: the pre-commit refused it ("tenant name in the staged changes"); the probe file was unstaged and removed. | Done | — |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|

## Outcome

**Success.** Commits: `dd0175d8` (the doc), `22280432` (the master index and the frontmatter), `99d6f5d2` (the profile, the five agents removed, CLAUDE.md and the sessions README), `a6a2ec53` (the doc).

**Pass rule:**
1. **PASS:** `drift.sh --repo enforcement`: INDEX PASS, AGENTS PASS. Every other column PASS, VERSIONS BEHIND:3.
2. **PASS:** `--check` exit 0; the rebuild indexed 76 sessions (the old script's count too) with 0 that don't parse.
3. **PASS:** `.claude/agents/` holds only `reviewer.md`; the profile has `## Stack`, `## Secrets`, `## Agent limits` and `## Local agents`.
4. **PASS:** the side-by-side above.
5. **PASS:** the hooks passed on every commit (light check). The brief's fake-tenant commit was refused (Finding 2).

**Findings:** 1 noted (the plugin agents take over from the next session; this one already shows the local five gone), 2 done.

**Docs:** CLAUDE.md (Agent Orchestration, the index line), `.claude/sessions/README.md` (the index), `.claude/session-profile.md`.

Knowledge: devkit — enforcement's row in the drift table is stale: INDEX, AGENTS and DEPLOY now PASS (2026-12-01); only VERSIONS is BEHIND:3 (#42); #24 is closed.

**Next:** split step 8 (#18); `2026-12-01-sveltekit-3-vite-8` closes #42.

