# Plan: Cutover Fixes (0.2.1)

**Type:** `bugfix` · **Session:** `2026-12-06-cutover-fixes` (new) · **Issues:** #45, #46, #37 · **Parent:** `2026-12-01-admin-split-cutover` (suspended)
**Aim:** fix every finding from the first prod attempt, prove the whole cutover path in dev against a prod-like run, and ship 0.2.1, so that 8d can resume with a clean second attempt.
**Version:** none (no `.claude/versions/`). Released as **0.2.1**.

## Context

The first 8d attempt (2026-12-06) stopped at Publish. Jason's rule: **dev and prod stay in sync, so no data is fixed on the prod side.** Prod is back to intentionally down; stack's gate, roles and egress stay in place. The findings (8d doc):

| # | Finding | Fix here |
|---|---|---|
| 7 (#46) | The image doesn't carry `ENFORCEMENT_ROLE` at runtime, so `runtime.exs:166` never loads the gate's token and logins in prod (403 on every admin call). `test-container.sh` passes the role, which hid it | yes |
| 6 (#45) | After sign-in the admin lands on the stock Phoenix page (`PageController :home`, root layout with the consent modal) | yes |
| 8 | The dev dump carried dev's release history, so prod's first draft would have been incremental | yes, in a script |
| 9 (#37) | A dev scrape minted an offender twin ("ltd" vs "limited"); the `duplicates` check blocks the release | yes, data in dev + cause |
| 1 | `JwksClient` starts in the admin role (logs `nxdomain` retries in prod) | yes |
| 5 | Every release command prints the deprecated `:backends` Logger warning (`config/prod.exs:27`, `dev.exs:125`) | yes |
| 3 | The admin SPA doesn't send a 401 (expired oauth2-proxy cookie) to `/oauth2/start` | yes |
| 2 | `RequireOrigin` is tenant-only; stack's vhost covers it in prod | yes (small) |
| 4 | Dump count differs from the plan's estimate | none (accepted) |

## Changes

1. **#46, the role at runtime:**
   - `Dockerfile` runner stage: `ARG ENFORCEMENT_ROLE` + `ENV ENFORCEMENT_ROLE=${ENFORCEMENT_ROLE}`.
   - `config/runtime.exs`: in prod, raise at boot if the env role disagrees with the compiled `:role` (from `config.exs`), so a mismatch can never boot silently.
   - `scripts/deployment/test-container.sh`: stop passing `-e ENFORCEMENT_ROLE` (boot the image as prod does).
2. **#45, the admin landing:** in the admin image `/` and `/home` redirect to `/admin/releases`. Remove the stock `PageController`, its template and `page_controller_test.exs`; update `test/support/role_routes.ex` and the redirect tests. The consent modal stays only where a Phoenix page still renders (none in the admin after this).
3. **Finding 8, the prod copy as scripts** (`scripts/maintenance/prod-copy/`):
   - `dump.sh`: stops nothing itself; runs the two `pg_dump`s from the 8d plan and also `--exclude-table-data='workbench.release*'`; writes `rowcounts`, the live-notices count and `SHA256SUMS`.
   - `restore.sh`: the file I ran on prod (drop, create from template0, REVOKE/GRANT CONNECT, the two `pg_restore`s; `psql < /dev/null`, the stdin lesson) plus the post-checks, including `workbench.releases` = 0.
   - A README with the order. The 8d resume uses these instead of hand commands.
4. **#37 and Finding 9, offender names:**
   - Cause: 213 live dev offenders still have `normalized_name` under the old rule (`… ltd`), so the current normaliser (`Offender.normalize_company_name/1`, `offender.ex:581`) misses them and mints twins.
   - A mix task `mix ehs.renormalise_offenders` (dry run by default; `--write`; `Actor.system("mix:renormalise_offenders")`): re-normalises every stored name through Ash; where the new value collides with a live offender (expect 3 groups, the 12-05 twin among them), merges through the existing `Offender :sync_and_merge_duplicates` (master: the older row). Tests with fixtures.
   - Run on **dev** (Jason's go). Then the dev release checks: 0 duplicate groups.
5. **Finding 1:** start `JwksClient` only when `EhsEnforcement.Role.tenant?()` (`application.ex:38`); the admin never verifies JWTs. Test: the admin child list has no JwksClient.
6. **Finding 5:** drop `backends: [:console]` from `config/prod.exs` and `config/dev.exs` (Elixir 1.15+ default handler); check `bin/ehs_enforcement eval` prints no warning.
7. **Finding 3:** `frontend/src/lib/admin/fetch.ts` `adminFetch`: on 401, `location.assign('/oauth2/start?rd=' + current path)`; the admin query modules (`frontend/src/lib/admin/query/*.ts`) use it instead of `fetch`. Vitest for the redirect.
8. **Finding 2:** add `RequireOrigin` to the admin `:api` pipeline with the admin's origin in `:allowed_origins` (from `PHX_HOST` in the admin role; `http://localhost:5179` and `:4012` in dev). Tests: a foreign `Origin` on a POST is 403; the admin's own passes.

## Prove it in dev (the rehearsal)

A `scripts/deployment/rehearse-cutover.sh <tag>`, no prod access:
1. `prod-copy/dump.sh` against dev (stops and restarts the dev writers);
2. a throwaway Postgres (tmpfs, as `test-container.sh`) with `01-roles.sql`, then `prod-copy/restore.sh` and its post-checks;
3. the 0.2.1 admin and tenant images booted against it **with prod's compose env shape** (no `ENFORCEMENT_ROLE`, the gate env set);
4. through the gate headers: `GET /` → 302 `/admin/releases`; `/api/admin/releases` 200; a full draft (items = the six tables' rows), the checks all `pass`, approve, Publish (rpc as `Actor.admin`);
5. `public` counts equal `workbench`'s live counts; the tenant `GET /api/tables/cases` with a test token 200.

Plus Jason's manual check in dev (his ask): the dev admin on 0.2.1, sign-in landing and `/admin/releases` loading and drafting (dev's own release is incremental and is not approved).

## Todos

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

## Agents

`sertantai:summariser` for long check output. No Fable agents unless Jason asks.

## Runs that write (each Jason's go)

Renormalise on dev; `deploy-dev.sh`; the release push and `push.sh`; closing issues. The rehearsal writes only its throwaway Postgres (and briefly stops the dev writers for its dump).

## Time box

One day. Then 8d resumes: re-plan its data and publish stages around `prod-copy/` and the rehearsal.
