# Plan: Session Plugin (#21, the hub devkit `sertantai` plugin)

## Context

The hub raised **#21**. The repos' session commands have drifted apart. The hub now serves one shared `session-start` and `session-close` as the private Claude Code plugin `sertantai`, from the local marketplace `sertantai-devkit` (`~/Desktop/sertantai-hub/devkit`).
- Each repo keeps only its differences, in `.claude/session-profile.md`.
- The plugin's skills inject that file when they run (`!cat "${CLAUDE_PROJECT_DIR}/.claude/session-profile.md"`).
- The hub's `devkit/drift.sh --repo enforcement` checks this: PLUGIN, plus START and CLOSE, which it checks against the plugin's text.

Enforcement's row today is `PLUGIN MISSING, START PASS, CLOSE DRIFT:1, HOUSEKEEPING DRIFT:1`.
- **CLOSE:** the local `session-close.md` is missing a required step. That goes away once the plugin replaces the file.
- **HOUSEKEEPING:** `housekeeping.md` lacks the required step `hooks-installed`, a check of `core.hooksPath`. That's one line, and it fits now that the hooks are on (#20).

Jason will exit after this session to pick up the plugin. The local `/session-close` is deleted mid-session and `/sertantai:session-close` only loads after a restart, so **this session closes by following the plugin's `session-close/SKILL.md` directly**.

## Design

1. **Install** (writes `.claude/settings.json`, a new file; `settings.local.json` is untouched):
   ```bash
   claude plugin marketplace add ~/Desktop/sertantai-hub/devkit --scope project
   claude plugin install sertantai@sertantai-devkit --scope project
   ```
2. **`.claude/session-profile.md`**, using the hub's sections, filled from enforcement's current `session-start.md`, `session-close.md`, CLAUDE.md and the last few sessions:
   - **Sessions:**
     - the dir and naming;
     - the format, `.claude/sessions/README.md`;
     - the index, `scripts/maintenance/session_index.py --check`, then a rebuild;
     - `/housekeeping` optional.
   - **Scope:**
     - the Ash resources and actions, routes, plugs, controllers, scrapers, Svelte routes, stores and files;
     - **which image role or roles** a change touches (tenant or admin; `docs-dev/architecture/admin-production-split.md`);
     - cross-service: auth's claims and JWKS, the hub's tile and sign-in, and infrastructure (stack nginx, env vars, `ROUTING_ARCHITECTURE.md`).
   - **Agents:**
     - `summariser` and `clerk` (large paperwork, never commits) can be planned freely;
     - `code-reviewer`, `plan-reviewer` and `debugger` (Fable) only when Jason asks;
     - the "Agent use" table; CLAUDE.md's table is the reference.
   - **Checks**, from the **repo root**, not `backend/`:
     - `mix test`, plus the tenant role, `ENFORCEMENT_ROLE=tenant MIX_BUILD_PATH=_build/test_tenant mix test`;
     - `mix compile --warnings-as-errors`: until #19, "no new warning in a changed file";
     - `mix format --check-formatted`;
     - `mix credo --strict`: until #19, on the changed files, since the full run crashes under Elixir 1.20.

     From `frontend/`: `npm run test:run` and `npm run check` (judged against a baseline, since both are red today), `npm run lint` and `npm run format:check` (which can't run until the Svelte session installs their plugins).
   - **Docs:**
     - CLAUDE.md, `docs-dev/` (including `docs-dev/architecture/`), a review standard, `.githooks/README.md`, and `~/Desktop/sertantai-stack/docs/ROUTING_ARCHITECTURE.md`;
     - a change to `/api` routes, the auth contract or the public pages names the hub, auth or infrastructure follow-up.
   - **Extras:**
     - the dev DB is `sertantai_enforcement_dev` on :5434 (postgres/postgres), in volume `sertantai-enforcement_postgres_data`. Never `ehs_enforcement_dev`; CLAUDE.md has the history;
     - runs that write, each Jason's go: `mix ash.codegen` and `mix ash.migrate` (never `ecto.migrate` for Ash), dev DB restores or resets, scrapes that write to the dev DB, Docker builds and pushes, anything touching prod, and pushes;
     - prod enforcement is intentionally down until the split's step 8, so its 502s are not an incident;
     - commits go straight to `main` (solo; no feature branches unless Jason asks);
     - stage by path; never `--no-verify` or `git add -f`. The hooks run the shared light check, so never name tenants or customers.
3. **Delete** `.claude/commands/session-start.md` and `session-close.md`. Keep `housekeeping.md` and `github-create-issue.md`.
4. **Re-point the references** to `/sertantai:session-start` and `/sertantai:session-close`:
   - CLAUDE.md (lines 132 and 135);
   - `.claude/sessions/README.md` (lines 5 and 97);
   - `.claude/commands/housekeeping.md` (lines 1 and 10);
   - `.claude/commands/github-create-issue.md` (lines 82 and 108).

   Historical session docs and plans are left as they were written.
5. **`housekeeping.md`:** add the `hooks-installed` step: "`git config core.hooksPath` is `.githooks`; if not, run `.githooks/setup.sh`".

## Session

- **Type:** `ops`. **Title:** Session Plugin. **Issue:** #21.
- **Aim:** switch enforcement's session commands to the hub's shared `sertantai` plugin, with a profile that keeps everything specific to enforcement.

## Scope

- **In:**
  - `.claude/settings.json` (new, from the install);
  - `.claude/session-profile.md` (new);
  - deleting the two local commands;
  - `CLAUDE.md`, `.claude/sessions/README.md`, `.claude/commands/housekeeping.md` and `github-create-issue.md`.
- **Out:**
  - editing the plugin or anything in the hub (the master's job);
  - `settings.local.json`;
  - the session index script (a later hub session);
  - git hooks (done in #20).
- **Cross-service:** none. The hub's `drift.sh` reads this repo.

## Pass rule (fixed)

1. `drift.sh --repo enforcement` shows **PASS** for PLUGIN, START, CLOSE and HOUSEKEEPING, and still PASS for LIGHT, CALLS, HOOKS and INDEX.
2. `claude plugin list` shows `sertantai@sertantai-devkit` enabled at project scope. `.claude/settings.json` holds only the marketplace and plugin entries: no permissions, no secrets, nothing from `settings.local.json`.
3. The two local commands are gone. `grep -n` finds no bare `/session-start` or `/session-close` in CLAUDE.md, the sessions README, `housekeeping.md` or `github-create-issue.md`.
4. The profile has all six sections, and each repo-specific line of the old `session-start.md` and `session-close.md` is in it. Checked line by line, with any line deliberately dropped named in the session doc.
5. **A fresh session shows the profile:** Jason checks this after he restarts, by running `/sertantai:session-start` and seeing the profile injected. Until then, the injection command run by hand (`cat "$PWD/.claude/session-profile.md"`) prints the profile.

**The stop.** Go back to Jason if:
- the install fails, or would need the plugin or the hub changed;
- drift fails START or CLOSE on the plugin's own text (the hub's to fix);
- the install writes anything beyond the plugin into `settings.json`.

## Todo

- ⬜ Prepare: read the plugin's two SKILL.md files and `required-steps.md`; record `drift.sh` before
- ⬜ Build: install the marketplace and plugin at project scope; check `settings.json`
- ⬜ Build: write `.claude/session-profile.md` (six sections, every repo-specific line carried over)
- ⬜ Build: delete the two local commands; re-point the references; the `hooks-installed` step in `housekeeping.md`
- ⬜ Verify: pass rules 1–4; `drift.sh` after
- ⬜ Close: follow the plugin's `session-close/SKILL.md`; commit by path to `main` through the hooks; push on Jason's go; Jason restarts and checks rule 5

## Agents

None needed. No Fable agents.

## Runs that write

- `claude plugin marketplace add` / `install --scope project` write `.claude/settings.json`. That's #21's own step, approved with this plan.
- **Pushing needs Jason's go.** It's 4 commits from #20 and the earlier sessions, plus this session's.

## Time box

About an hour.

## Verification

Pass rules 1–4 in-session, with the `drift.sh` output before and after recorded. Rule 5 is checked by Jason after his restart.
