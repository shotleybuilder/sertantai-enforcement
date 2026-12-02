# Plan: Split step 8b, the admin split deploy tooling

**Type:** `ops` · **Session:** resume the pending stub `.claude/sessions/2026-12-01-admin-split-deploy-tooling.md` · **Issue:** #18 (step 8b)
**Version:** none. The repo has no `.claude/versions/`, and hub brief #43 (roadmap and versioning) asks for one. That's a separate session; this one doesn't take it.

## Context

Step 8a (closed 2026-12-01) put the admin gate and the admin SPA in the admin image. Before the cutover (8d), enforcement's deploy tooling has to handle the post-split shape: two backend containers (tenant and admin) from one tag, and the static tenant frontend synced by rsync. The old `scripts/deployment/deploy-prod.sh` (540 lines, pre-split, one container) doesn't do that.

What I found:
- The fleet master (`sertantai-hub/devkit/deploy/deploy-prod.sh` and `lib.sh`'s `require_dev_runs`) knows one backend image and one optional frontend image. Enforcement has two backends.
- The other apps' dev containers live in the stack's `docker/docker-compose.dev.yml` (project `sertantai-dev`). It has no enforcement services yet, and the stack isn't this repo's to edit.
- The prod compose still has the old single `sertantai-enforcement` service. 8d's stack session changes it.
- `frontend/.env.production` is tracked in the hub, compliance and SIF. Enforcement has none, and no `@sentry/cli`.
- GlitchTip has no enforcement project yet (`glitchtip.sh`: "no project"). The hub runs `glitchtip.sh setup enforcement` in 8d.

**Your answers:**
- The two backends go to the hub as a brief, so the master grows a second backend.
- The dev containers belong in the stack's dev compose, which needs a stack session.
- #38 gets its own session.

**Aim:** enforcement's side of the post-split deploy is written and checked locally. The hub and stack changes it waits on are briefed with exact names, so 8d only has to run it.

## Approach

1. **The names (fixed here, used in the briefs and the conf):**
   - **Prod services:** `sertantai-enforcement` (tenant; it keeps the hub's `ENFORCEMENT_SERVICE_URL`) as container `sertantai_enforcement_app`, and `sertantai-enforcement-admin` as `sertantai_enforcement_admin`.
   - **One version key**, `SERTANTAI_ENFORCEMENT_VERSION`, already in the stack.
   - **Dev services:** `enforcement-tenant` and `enforcement-admin`, as containers `sertantai-enforcement-tenant` and `-admin`, under profile `enforcement`. They share ports with the from-source dev server, like compliance's.
2. **The hub brief** (a GitHub issue on sertantai-hub, label `devkit-drift`, your go):
   - the master `deploy-prod.sh` and `lib.sh` get an optional second backend: `ADMIN_IMAGE` in `deploy.conf`; `PROD_ADMIN_SVC`/`PROD_ADMIN_CTR` and `--up admin` in the prod script; `DEV_ADMIN_CTR` in `require_dev_runs`;
   - `pull` and `pin` cover both images.
3. **The stack brief** (an issue on the stack repo, your go):
   - the two dev services, reaching enforcement's dev Postgres on :5434 (`sertantai_enforcement_postgres`, the `workbench`/`public` roles);
   - their env (`ADMIN_PROXY_TOKEN`, `ADMIN_GITHUB_LOGINS`, `ELECTRIC_*`, JWKS from dev auth) and `SERTANTAI_ENFORCEMENT_VERSION` in `.env.dev`.

   The prod compose changes stay in 8d.
4. **`deploy-prod.sh`:**
   - replace the old script with a byte-identical copy of the master (`cmp` checked);
   - `deploy-prod.conf`: the tenant as the backend today, with the `PROD_ADMIN_*` keys written and commented "used once the master has the second backend (hub brief)"; `PROD_DB=sertantai_enforcement_prod`; the dependency containers are auth and `sertantai_enforcement_electric`;
   - `deploy-prod.local.sh`:
     - `smoke()`: tenant `/health`, a public page, a published read with a token, and the admin hostname refusing without the gate;
     - `local_stage_restart_electric` (`docker restart` only, never compose; this keeps the old script's one safe behaviour);
     - `check_extra`: Electric's health and both containers.
5. **`deploy-dev.sh`:**
   - adapted from compliance's (pin `SERTANTAI_ENFORCEMENT_VERSION` in `.env.dev`, recreate only the two enforcement services with `--no-deps`, roll back if unhealthy);
   - before it recreates them, it dumps the dev DB (the containers migrate on start), into the state dir, mode 600;
   - `--check` is read-only;
   - `deploy.conf` gets `DEV_BACKEND_CTR=sertantai-enforcement-tenant`. `DEV_ADMIN_CTR` waits on the master.
6. **The frontend:**
   - `frontend/.env.production` is tracked, with the prod `PUBLIC_*` values. `VITE_SENTRY_DSN` stays empty until the hub creates the project in 8d, with a comment saying so;
   - `build-frontend.sh` builds the tenant only (the admin SPA is in the image since 8a). It stamps debug IDs and moves the maps out of `build/` (`sentry-cli sourcemaps inject`), uploads them to `enforcement-frontend` with the hub's token-file pattern, and takes `--no-sourcemaps`;
   - `@sentry/cli` becomes a devDependency;
   - `deploy-frontend.sh` rsyncs the tenant build only.
7. **#38:** a pending stub, `2026-12-02-release-streaming` (bugfix; must land before 8d sets the admin memory limit). The 8b stub's todo moves there.
8. **Docs:**
   - `scripts/deployment/README.md` (the new stages, the dev flow, what waits on the briefs);
   - `admin-production-split.md` §6 row 8 (8b "as built", version bump);
   - the session profile's Deploy section (`deploy-prod.sh` is the master now);
   - the 8d stub (the names and the briefs).

## Scope

- **In:**
  - `scripts/deployment/`: `deploy-prod.sh` (master copy), `deploy-prod.conf`, `deploy-prod.local.sh`, `deploy-dev.sh`, `deploy.conf`, `build-frontend.sh`, `deploy-frontend.sh` and `README.md`;
  - `frontend/.env.production`, `frontend/package.json` and its lock (`@sentry/cli`);
  - the docs above, and the #38 stub.
- **Out:**
  - any edit to the hub, the stack or auth (briefs only);
  - prod writes;
  - running `deploy-dev.sh <tag>` (its services don't exist yet);
  - the Dockerfile and the admin SPA's source maps (parked: they're in the image, which needs the hub's image-maps pattern, so it's a finding for 8d);
  - #38 code; #42 and #43.
- **Image role:** neither image changes. The scripts handle both.
- **Cross-service:** the hub (master scripts) and the stack (dev compose) through the two briefs. The prod compose names in step 1 are the contract for 8d's stack session.

## Pass rule (fixed)

1. `cmp scripts/deployment/deploy-prod.sh ~/Desktop/sertantai-hub/devkit/deploy/deploy-prod.sh` is identical, and so is `lib.sh`. `deploy-prod.sh --help` runs, and the conf passes its key validation (with `--help`, no ssh).
2. Every changed script passes `bash -n`. (Amended 2026-12-02: shellcheck was dropped. No hook, CI job or profile in the fleet runs it.)
3. `deploy-dev.sh --check` runs read-only and reports the services as absent, without failing on that. `deploy-dev.sh <tag>` refuses clearly while the services are missing.
4. `build-frontend.sh --no-sourcemaps` builds `frontend/build` with the prod values and no `build-admin`. With maps, `sentry-cli sourcemaps inject` stamps the files and moves the maps out (checked locally, no upload, because there's no project yet).
5. `deploy-frontend.sh --dry-run` shows only the tenant build. That needs ssh, so it's your go; otherwise the rsync line is checked by reading it.
6. Both briefs are written. They're filed as issues with your go, or left as text in the session doc.
7. The frontend hooks pass on the `package.json` change, and the session index check is clean.

**The stop.** I come back to you if:
- the master's conf validation rejects a two-backend conf outright, so a stub conf can't be committed;
- the source-map step needs a Vite config change beyond `build.sourcemap`;
- any step needs a prod or dev DB write;
- it reaches 3 hours.

## Todos (ops phases)

- ⬜ Prepare: the names; the hub and stack briefs (filed with your go)
- ⬜ Run: the master `deploy-prod.sh`, `deploy-prod.conf` and `deploy-prod.local.sh`; retire the old script
- ⬜ Run: `deploy-dev.sh` and `DEV_BACKEND_CTR`
- ⬜ Run: `frontend/.env.production`, source maps in `build-frontend.sh`, tenant-only `deploy-frontend.sh`
- ⬜ Verify: the pass-rule checks
- ⬜ Docs: the deployment README, design doc §6, profile Deploy, the 8d stub; the #38 stub
- ⬜ Close

## Agents

`sertantai:summariser` for long build or check output. No Fable agents.

## Runs that write (each Jason's go)

- Filing the hub and stack issues.
- `deploy-frontend.sh --dry-run` over ssh, and any `deploy-prod.sh --check-only` (both read-only, but they touch prod).
- The push to GitHub.

No Docker builds, no migrations, no dev DB writes, no prod writes.

## Time box

3 hours.
