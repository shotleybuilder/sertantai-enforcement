# Plan: Session Model Alignment (enforcement #14)

**Type:** feature · **Title:** Session Model Alignment · **Time box:** about 2 hours

## Context

Enforcement still uses the old session model:
- `.current-session` and the `session-start-desc` / `session-end-*` commands;
- the whole of `.claude/sessions` gitignored;
- CLAUDE.md saying never to commit session files.

auth (the origin, 2026-11-21), the hub, legal and SIF share a newer model:
- frontmatter docs with a status lifecycle;
- sessions that start in plan mode;
- `/session-start`, `/session-close` and `/housekeeping`;
- named agents with fixed models, review standards, and session docs committed to git.

Jason wants enforcement to match, including the agent commands and skills. The peers answered on 2026-11-27: the reference is the hub's copy of auth's model (more developed than auth's own); copy the shared agents and adapt their stack details; the deploy-orchestration skill is hub-only.

**Aim:** enforcement runs sessions, agents and reviews the same way as auth and the hub, with enforcement's own paths, ports and rules.

**Decisions already made (Jason, 2026-11-27):**
1. Track session docs in git, using auth's `.gitignore` pattern.
2. Adopt SIF's `sessions.db` index, without its feedback tables, and rebuild it in `/session-close`.

## Scope

- **In:** `.claude/` (sessions README, commands, agents, review-standards, reviews dir), `.gitignore`, CLAUDE.md (the session section, a new Agent Orchestration section, and the 5173→5174 port fix), and a new `scripts/maintenance/session_index.py`.
- **Out:**
  - App code (lib/, frontend/src);
  - other repos; SIF's own naming;
  - the other enforcement skills (runpod-ai, testing-*, etc. stay);
  - the template Ash skills (`creating-ash-resources`, `multi-tenant-resources`): left for the auth alignment work (#15), which needs them.
- **Cross-service:** none; this is repo-local process.

## Changes

1. **Session format:** copy `sertantai-hub/.claude/sessions/README.md` to `.claude/sessions/README.md`.
   - Adapt it: Verify `dev` is the browser on `localhost:5174` against Phoenix `:4002` and Postgres `:5434`; `test` is `mix test` from the repo root (no `backend/`) and `npm run test:run` from `frontend/`.
   - Add a "Legacy" note (the old model was retired on 2026-11-27).
   - Add a short "Index" note: `/usr/bin/python3 scripts/maintenance/session_index.py`; quote YAML values that contain ": ".
2. **Commands:**
   - Copy the hub's `session-start.md`, `session-close.md` and `housekeeping.md`, adapted:
     - repo-root mix paths;
     - Docker volume safety: never touch `sertantai-enforcement_postgres_data`;
     - the dev DB rules from CLAUDE.md;
     - `/session-close` gains a final step that rebuilds the index.
   - Delete `session-start-desc.md`, `session-end-desc-only.md`, `session-end-git-and-desc.md` and `session-end-git-only.md`.
   - Keep `github-create-issue.md`.
3. **Agents:** copy `.claude/agents/{summariser,clerk,code-reviewer,plan-reviewer,debugger}.md` from the hub, with the same models.
   - Rewrite the stack description, paths and run commands for enforcement: root `lib/` and `test/`, `frontend/`, Phoenix 4002, the dev DB `sertantai_enforcement_dev`.
   - The debugger's "never" list gains: never `ehs_enforcement_dev`; never drop or reset the dev volume; never run a scraper against live regulator sites.
4. **Review standards:**
   - Copy the hub's `README.md` and `plan.md`, adapted.
   - Rewrite `code.md` for enforcement:
     - `/api` routes sit in the correct pipeline;
     - Ash policies and `actor:` are used;
     - no Ecto bypass, following the CLAUDE.md Ash rules;
     - Electric shapes are filtered on the server;
     - the frontend token rules;
     - scrapers respect rate limits and robots;
     - migrations come from `mix ash.codegen`.
   - Note the known debt: the API needs no auth and the resources have no policies (#15). A diff may reduce that debt, never widen it.
   - Create the `.claude/reviews/` directory with a `.gitkeep`.
5. **Index:** copy `sertantai-sif/scripts/maintenance/session_index.py` to `scripts/maintenance/session_index.py`.
   - Remove the feedback tables, `FEEDBACK_REGISTERS` and `index_feedback`.
   - Default the root to the script's repo.
6. **Git:**
   - In `.gitignore`, replace `/sessions`, `/claude-sessions` and `.claude/sessions` with auth's pattern: ignore `.claude/*`; re-include `agents/`, `commands/`, `review-standards/`, `reviews/`, `sessions/` and `skills/` (skills are already tracked; check that nothing tracked becomes ignored); ignore `.claude/sessions/sessions.db` and `.claude/sessions/.current-session`.
   - `git rm --cached .claude/sessions/.current-session`, then delete the file.
7. **Today's docs:**
   - Convert `2026-11-27-session-model-alignment.md` to the README skeleton. Keep its Decisions and findings, and add the plan path.
   - Bring `2026-11-27-crawlable-public-site.md` into the new format as `status: suspended`, because the prod deploy step is waiting on Jason. Move its checkbox list into ⬜/✅ todos.
8. **CLAUDE.md:**
   - Replace "SESSION DOCUMENTATION" with a short section that points to the sessions README. Drop the "never commit session files" and build-summaries lines; keep "NEVER `git add -f`".
   - Add the "Agent Orchestration" section, adapted from the hub, with the rule that Fable agents run only when Jason directs.
   - Fix the frontend port: 5173 → 5174.

## Todo

- ⬜ Build: sessions README and the index script (1, 5)
- ⬜ Build: commands; retire the old ones (2)
- ⬜ Build: agents and review standards (3, 4)
- ⬜ Build: .gitignore, .current-session untracked, today's two docs converted (6, 7)
- ⬜ Build: CLAUDE.md (8)
- ⬜ Verify: run the pass rule
- ⬜ Close: commit by path (Jason's go), then `/session-close` in the new format

## Pass rule (fixed)

1. `git check-ignore` reports `.claude/sessions/2026-11-27-*.md` as not ignored. `sessions.db`, `.current-session` and `settings.local.json` are ignored. `git ls-files .claude/sessions/.current-session` is empty.
2. `/usr/bin/python3 scripts/maintenance/session_index.py` exits 0 with no WARN lines and indexes both of today's docs.
3. `grep -rn "backend/\|4006\|5173\|AuthProxyController\|sertantai-hub" .claude/agents .claude/commands .claude/review-standards .claude/sessions/README.md` returns only deliberate cross-references, e.g. "hub sign-in on :5173".
4. No leftover references to the retired commands: `grep -rn "current-session\|session-end-" .claude CLAUDE.md docs-dev scripts` is empty, apart from the legacy note.
5. `git diff --stat` touches only the files in Scope; no app code changes.

**The stop:** go back to Jason if the `.gitignore` change would un-ignore anything other than `.claude/{agents,commands,review-standards,reviews,sessions,skills}`, would ignore a file that's currently tracked, or if a peer's files disagree with this plan.

## Agents

None planned. The work is small, verbatim-plus-adapt paperwork, and the main session does it. No Fable reviewers.

## Runs that write

- `git rm --cached .claude/sessions/.current-session`: local index only.
- Commits: Jason's go.
- Push: Jason's go.
- No DB, Docker or prod.

## Verification

Run pass-rule lines 1–5. Then dry-run `/session-close`'s finder (`grep -l '^status:' .claude/sessions/*.md`) to show both docs with the right statuses.
