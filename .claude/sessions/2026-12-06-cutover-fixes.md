---
session: Cutover Fixes
type: bugfix
status: active
opened: 2026-12-06
plan: ~/.claude/plans/greedy-wobbling-yao.md   # approved 2026-12-06; copied to .claude/plans/ at close
issue: "#46"
topics: [deploy]
depends_on: [2026-12-01-admin-split-cutover]
---

# Session: Cutover Fixes (ACTIVE)

## Problem

The first 8d prod attempt (2026-12-06, `2026-12-01-admin-split-cutover`, suspended) stopped at Publish. The causes were the admin image's runtime role (#46), the landing page (#45), the copied release history (8d Finding 8) and an offender twin (#37, 8d Finding 9), plus smaller findings. Jason's rule: dev and prod stay in sync, so everything is fixed and proved in dev first, shipped as 0.2.1, then 8d resumes.
Plan: `~/.claude/plans/greedy-wobbling-yao.md`, approved 2026-12-06. Issues: #45, #46, #37.

## Todo

- ⬜ Build: #46 role at runtime (Dockerfile, runtime check, test-container), #45 landing
- ⬜ Build: prod-copy `dump.sh` / `restore.sh` / README (Finding 8)
- ⬜ Build: `mix ehs.renormalise_offenders` with tests (#37, Finding 9)
- ⬜ Build: Findings 1, 5, 3, 2
- ⬜ Verify: the profile's Checks; `rehearse-cutover.sh` on a `--force-unreleased` build
- ⬜ Run: renormalise on dev (Jason's go); the dev release duplicates check clean
- ⬜ Run: `release.sh 0.2.1`, push, CI, build, test-container, rehearsal on the tag, `deploy-dev.sh`, Jason's manual dev check, `push.sh` — Jason's go
- ⬜ Close: 8d's doc findings ticked, #45 #46 #37 closed (Jason's go), CHANGELOG, then resume 8d

## Pass rule (fixed)

1. The profile's Checks all pass (both roles' suites, compile, format, credo, codegen, dialyzer, sobelow, deps audit; the frontend's).
2. `test-container.sh` passes **without** passing the role, and every gate case passes.
3. `rehearse-cutover.sh` on the 0.2.1 tag passes every step above: the restore's post-checks (`releases` 0), a full draft, every check `pass`, Publish, `public` = `workbench` live counts.
4. Dev: renormalise leaves 0 live `normalized_name` under the old rule and 0 same-name live groups; a second dry run changes nothing.
5. Jason's manual dev check: sign-in lands on the admin app; releases load.
6. 0.2.1 is on GHCR; dev runs it healthy; `git status` clean.

**The stop:** back to Jason if the renormalise dry run finds other than the 213 rows and about 3 collision groups; a merge fails; the rehearsal fails a step for a reason outside these fixes; any change needs stack, the hub or auth; 1 day passes.

## Scope

- **In:** `Dockerfile`, `config/{runtime,prod,dev}.exs`, `application.ex`, the router (admin `/`, `:api` pipeline), `PageController` (removed), `Offender` (read/merge through existing actions), the new mix task, `scripts/deployment/{test-container,rehearse-cutover}.sh`, `scripts/maintenance/prod-copy/`, the admin SPA's query modules and `fetch.ts`, tests.
- **Out:** prod (nothing touched until 8d resumes), stack's compose lines (left as they are; redundant after 0.2.1), the hub, auth.
- **Image roles:** both (Dockerfile, config); admin for the rest.
- **Cross-service:** none. Stack keeps the gate; it may drop its `ENFORCEMENT_ROLE` lines later.

## Dependencies

- ✅ `2026-12-01-admin-split-cutover` suspended with prod's state recorded; prod containers stopped

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
