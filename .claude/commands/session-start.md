Open a new session (plan mode first) or resume a pending/suspended one. The format is `.claude/sessions/README.md`.

## New session

1. **Check what exists.** Run `grep -l '^status: \(active\|pending\|suspended\)' .claude/sessions/*.md`. If a pending or suspended session covers this, resume it instead. Note any closed sessions this one depends on. If the work tracks a GitHub issue, read it (`gh issue view <N>`).
2. **Enter plan mode before any work.** Read only what the plan needs. The plan states:
   - **Type and title:** `review`, `bugfix`, `feature` or `ops`; a short name, not a task description.
   - **Aim:** one sentence.
   - **Scope:** the Ash resources and actions, routes, plugs, controllers, scrapers, Svelte routes, stores and files that are in; what is out; the cross-service impact (auth's claims and JWKS, the hub's tile and sign-in, infrastructure: stack nginx, env vars, `ROUTING_ARCHITECTURE.md`).
   - **Pass rule:** checkable conditions, fixed now. Plus **the stop**: when to go back to Jason.
   - **Todos:** at most 8, each under one of the type's phases.
   - **Agents:** each part delegated and its agent. `summariser` can be planned freely, and so can `clerk` for large paperwork (never for commits). A Fable agent (`code-reviewer`, `plan-reviewer`, `debugger`) is planned only if Jason has asked for it. Approving the plan is the go for those calls.
   - **Runs that write:** migrations (`mix ash.codegen` / `mix ash.migrate`), dev DB restores or resets, scrapes that write to the dev DB, Docker builds and pushes, anything touching prod, pushes to GitHub. Each is marked "Jason's go", which the plan's approval does not give. The dev DB is always `sertantai_enforcement_dev` on :5434, in the volume `sertantai-enforcement_postgres_data` (CLAUDE.md).
   - **Time box.**
3. **Jason approves at ExitPlanMode.** If he asked for a plan review, run `plan-reviewer` on the plan file before ExitPlanMode and triage its findings in the plan.
4. **Write the session doc** (the main session): `.claude/sessions/YYYY-MM-DD-<slug>.md` with the creation skeleton from the README, filled from the approved plan. Copy the todos word for word and link the plan path and approval date.
5. **Commit the doc** by path (the main session), then start the first todo.

## Resume

1. Find it: `grep -l '^status: \(pending\|suspended\)' .claude/sessions/*.md`.
2. Read the doc and its plan file in full.
3. Set `status: active` and `(ACTIVE)`. Check the dependencies and the parking list.
4. If the todos, scope or pass rule no longer fit, re-plan in plan mode (a new plan, added to `plan:`).
5. Brief Jason: what's done, what's next, any blockers.

## Rules

- One active session at a time unless Jason says otherwise.
- Tick todos as they're done, not at close. Log Findings as found.
- Stage by path only; never `git add -A`, `git add .` or a whole directory; never `--no-verify`.
