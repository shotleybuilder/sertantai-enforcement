---
session: Cutover Fixes
type: bugfix
status: closed
closed: 2026-12-06
outcome: success
opened: 2026-12-06
plan: .claude/plans/cutover-fixes.md   # approved 2026-12-06
issue: "#46"   # also #45, #37 (all closed 2026-12-06)
topics: [deploy]
depends_on: [2026-12-01-admin-split-cutover]
---

# Session: Cutover Fixes (CLOSED)

## Problem

The first 8d prod attempt (2026-12-06, `2026-12-01-admin-split-cutover`, suspended) stopped at Publish. The causes were the admin image's runtime role (#46), the landing page (#45), the copied release history (8d Finding 8) and an offender twin (#37, 8d Finding 9), plus smaller findings. Jason's rule: dev and prod stay in sync, so everything is fixed and proved in dev first, shipped as 0.2.1, then 8d resumes.
Plan: `~/.claude/plans/greedy-wobbling-yao.md`, approved 2026-12-06. Issues: #45, #46, #37.

## Todo

- ✅ Build: #46 role at runtime (Dockerfile, runtime check, test-container), #45 landing (`639bd2c6`)
- ✅ Build: prod-copy `dump.sh` / `restore.sh` / README (Finding 8) (`3b76cbf9`, with `rehearse-cutover.sh`)
- ✅ Build: `mix ehs.renormalise_offenders` with tests (#37, Finding 9) (`3b76cbf9`)
- ✅ Build: Findings 1, 5, 3, 2 (`ea44be7c`, plus Finding 10 below)
- ✅ Verify: the profile's Checks; `rehearse-cutover.sh` on a `--force-unreleased` build (2026-12-06, `2026-12-06-6de2a94-unreleased`: test-container all pass without the role; rehearsal all pass: dump 13 MB without release history, restore post-checks, migrate already up, `/` → `/admin/releases`, a full draft of 101,629 items, every check pass, published, public = workbench live in all six tables (notices 56,294), no JWKS client, no Logger warning)
- ✅ Run: renormalise on dev (Jason's go); the dev release duplicates check clean (4 groups merged, 278 re-normalised; rerun 0/0; 0 same-name live groups)
- ✅ Run: `release.sh 0.2.1`, push, CI, build, test-container, rehearsal on the tag, `deploy-dev.sh`, Jason's manual dev check, `push.sh` — Jason's go (2026-12-06: `v0.2.1` at `8d19c854`, CI green; tag **`2026-12-06-8d19c85`**; test-container and the rehearsal pass on it; dev healthy on it, 0 migrations; Jason's check through a local header proxy (`:4013` → dev admin `:4012`): `/` lands on `/admin/releases`, releases, agencies (16), duplicates, `/admin`, config, offender reviews and scrape sessions load; pushed to GHCR)
- ✅ Close: 8d's doc findings ticked, #45 #46 #37 closed (Jason's go), CHANGELOG, then resume 8d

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

- The admin SPA has no navigation menu: pages are reached by typing their address (Jason, 2026-12-06).
- The admin has no list pages for cases, notices or offenders (only `/admin/<x>/<id>/edit`).

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Minor | the plan's stop rule | The renormalise dry run found 280 stale names (260 "ltd", 20 from an older rule that dropped "&") and 4 groups, not 213 and about 3: the plan's count looked only for a trailing "ltd" | Jason: go, run on dev | ✅ 4 merged, 278 updated |
| 10 | Major | admin SPA query modules | 11 admin modules and the SSE store hard-coded `http://localhost:4002`, so in prod only the releases page could reach the API | Fixed with Finding 3: `$lib/admin/fetch.ts` `API` | ✅ `ea44be7c` |
| 2 | Info | `JwksClient` in tests | Tenant-only broke the `:tenant` JWT tests in the admin run | `start_jwks_client: true` in `config/test.exs` | ✅ |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|

## Outcome

**Success.** Every finding of the first 8d attempt is fixed, rehearsed against a prod-like run, and shipped as **0.2.1** (tag `2026-12-06-8d19c85`, on GHCR and on dev).

| Pass rule | Result |
|---|---|
| 1. Checks | PASS: admin 1,448, tenant 96; compile, format, credo, codegen, dialyzer, sobelow, deps audit; the frontend's seven |
| 2. test-container without the role | PASS: both images carry their role; every gate case; `/` → `/admin/releases` |
| 3. Rehearsal on 0.2.1 | PASS: restore post-checks (no release history), migrate already up, a full draft of 101,629 items, every check pass, published, public = workbench live in all six tables, no JWKS client, no Logger warning |
| 4. Dev renormalise | PASS: 0 stale, 0 groups on rerun; 0 same-name live offenders |
| 5. Jason's dev check | PASS: landing, releases, agencies (16), duplicates, `/admin`, config, offender reviews, scrape sessions |
| 6. 0.2.1 on GHCR, dev healthy, tree clean | PASS |

- Issues closed: #45, #46, #37 (Jason's go).
- Docs: `scripts/maintenance/prod-copy/README.md` (new) and the scripts' headers; CHANGELOG 0.2.1. The split doc's §6 row 8 is updated when 8d closes.
- Changelog: 0.2.1 (operators and admin users).
- Next: resume `2026-12-01-admin-split-cutover` (8d) and re-plan its data and publish stages around `prod-copy/` and 0.2.1. Stack's `ENFORCEMENT_ROLE` compose lines are now redundant (stack may keep them).
