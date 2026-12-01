# Plan: Devkit Index and Agents

**Type:** `ops` · **Session:** resume the pending stub `.claude/sessions/2026-12-01-devkit-index-agents.md` (this plan goes in its `plan:`) · **Issue:** none (from `drift.sh --brief enforcement`; #42 stays with the SvelteKit 3 session)

## Context

The hub's `devkit/drift.sh --repo enforcement` shows **INDEX DRIFT** and **AGENTS DRIFT:local+pr**.

- **INDEX:**
  - `scripts/maintenance/session_index.py` is the 205-line copy from 2026-11-27. The master is `devkit/sessions/session_index.py`, which merges the hub's, SIF's and legal's copies. It adds the optional `--root`, `--db`, `--conf` and `--archive` flags, the `type` and `topics` checks, and `depends_on`/`enables` list checks.
  - A read-only run of the master against this repo (scratch database) fails **15 docs**:
    - 11 have `depends_on: <slug>` written as one value where the master wants a list;
    - 2 have an unquoted `: ` inside a list item: `dependency-upgrades` in its `lessons` and `devkit-deploy-errors` in its `enables`;
    - 1 has the topics `versions` and `deps`, which aren't in the hub's `topics.conf` (`small-dep-floors`).
  - The legacy docs pass as they are, because they got frontmatter on 2026-11-28. So enforcement needs no `session-index.conf`: there are no differences.
- **AGENTS:** the plugin's `sertantai:{clerk,code-reviewer,debugger,plan-reviewer,summariser}` read the repo's facts from the profile's `## Stack`, `## Secrets` and `## Agent limits`, which enforcement doesn't have yet. The five local `.claude/agents/*.md` shadow them.
  - The local `reviewer` (from legal) has no plugin twin. It stays, listed under `## Local agents`, the way legal lists its own.

**Aim:** `drift.sh --repo enforcement` shows INDEX PASS and AGENTS PASS. The plugin agents carry this repo's facts and limits.

## Approach

1. **The index:**
   - copy the master byte-identical over `scripts/maintenance/session_index.py` (keep `+x`);
   - fix the 15 docs' frontmatter only: `depends_on: x` → `depends_on: [x]`, quote the two items, and set `small-dep-floors`'s `topics` to `[devkit]`;
   - no `session-index.conf`;
   - `--check` exit 0, and a rebuild with 0 warnings.
2. **The profile** (`.claude/session-profile.md`), with sections modelled on the hub's:
   - **`## Stack`:**
     - the Phoenix/Ash backend at the repo root (`lib/ehs_enforcement/`, `lib/ehs_enforcement_web/`, `test/`, `config/`, `priv/repo/migrations/`, `priv/resource_snapshots/`), which verifies auth's EdDSA JWTs through JWKS (`JwtAuth`, `LoadFromCookie`);
     - the HSE, EA, SEPA and NRW scrapers;
     - the SvelteKit frontend (`frontend/`), using TanStack and Electric;
     - the two role images;
     - commands: `mix` from the repo root, `npm` from `frontend/`;
     - the search dirs;
     - the routing contract `ROUTING_ARCHITECTURE.md`.
   - **`## Secrets`:**
     - `.env*` and `SECRET_KEY_BASE`;
     - `RUNPOD_API_KEY` and `OPENAI_API_KEY`;
     - `ELECTRIC_SECRET`, `SENTRY_DSN` and `VITE_SENTRY_DSN`;
     - database URLs with credentials;
     - real JWTs and `sertantai_token`/`sertantai_refresh` cookie values.
   - **`## Agent limits`,** taken from the local debugger and reviewers' Never lists:
     - no dev DB writes. That rules out `ash.migrate`, `ash.reset`, `ecto.rollback`, `ecto.reset`, seeds and imports, never `ehs_enforcement_dev`, and never a Docker volume, above all `sertantai-enforcement_postgres_data`;
     - never prod or `*.sertantai.com`;
     - never a scraper against a live regulator site; use saved fixtures;
     - never edit an existing migration or resource snapshot;
     - never edit `../sertantai-auth`, `../sertantai-hub` or `~/Desktop/sertantai-stack`;
     - never change a route that the frontend or `ROUTING_ARCHITECTURE.md` depends on;
     - never weaken the JWT signature, `alg`, `exp`, `iss` or `aud` checks, the admin actor check or an Ash policy;
     - Ash patterns only (CLAUDE.md);
     - no Playwright unless the caller says the dev servers are running.
   - **`## Local agents`:** `reviewer`, which is legal's document reviewer against the named `.claude/review-standards/` (plan, design) and has no plugin twin.
3. **The agents:**
   - `git rm` the five shadowed `.claude/agents/*.md`, and keep `reviewer.md`;
   - check that the subagent list shows `sertantai:*` in a new session. This one keeps its loaded list, which is noted as a finding if needed.
4. **Docs:**
   - **CLAUDE.md:**
     - the Agent Orchestration table names `sertantai:summariser` and the others, and says the plugin's agents read the profile;
     - the `.claude/agents/` line now covers only `reviewer`;
     - the index line names the fleet master.
   - **`.claude/sessions/README.md`:** the index notes (master copy, types, topics from `topics.conf`, the list fields).

## Scope

- **In:**
  - `scripts/maintenance/session_index.py`;
  - the frontmatter of the 15 session docs;
  - `.claude/session-profile.md`;
  - `.claude/agents/{clerk,code-reviewer,debugger,plan-reviewer,summariser}.md`, to be removed;
  - `CLAUDE.md` and `.claude/sessions/README.md`.
- **Out:**
  - any code, test or config;
  - the hub's masters and `topics.conf`. If a master needs changing, stop;
  - the session docs' bodies;
  - `--archive`, which isn't run;
  - the VERSIONS items (`sveltekit-3-vite-8`).
- **Image role:** none (tooling and docs).
- **Cross-service:** none. The hub's stale knowledge notes (`errors.md:27`, `deploy.md:51`) stay for a hub session.

## Pass rule (fixed)

1. `drift.sh --repo enforcement` shows **INDEX PASS** and **AGENTS PASS**. VERSIONS stays BEHIND:3, and every other column stays PASS.
2. `scripts/maintenance/session_index.py --check` exits 0. A rebuild reports 0 warnings, and the session count is unchanged.
3. `.claude/agents/` holds only `reviewer.md`. The profile has `## Stack`, `## Secrets`, `## Agent limits` and `## Local agents`.
4. Every Never item from the five removed agents appears in `## Agent limits` or the plugin agent's own rules (a side-by-side check, listed in the session doc).
5. The hooks pass on every commit (docs-only, so the light check).

**The stop.** Back to Jason if:
- passing needs a change to a hub master or `topics.conf`;
- a frontmatter fix would change meaning, not just form;
- it reaches 1.5 hours.

## Todos (ops phases)

- ⬜ Prepare: side-by-side of the five local agents against the plugin's, listing the repo facts and Never items to move
- ⬜ Run: INDEX: copy the master; fix the 15 docs' frontmatter; `--check` and rebuild
- ⬜ Run: AGENTS: the profile's `## Stack`, `## Secrets`, `## Agent limits` and `## Local agents`; remove the five local agents
- ⬜ Run: docs: CLAUDE.md's Agent Orchestration and index lines; the sessions README
- ⬜ Smoke-test: `drift.sh --repo enforcement`; `--check`; the hooks
- ⬜ Close

## Agents

None needed. No Fable agents.

## Runs that write (each Jason's go)

- The push to GitHub.

No migrations, no dev DB writes, no Docker, no prod, no issues.

## Time box

1.5 hours.
