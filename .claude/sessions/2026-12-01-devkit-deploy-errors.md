---
session: Devkit Deploy Scripts and Error Tracking
type: ops
status: closed
opened: 2026-12-01
closed: 2026-12-01
plan: .claude/plans/devkit-deploy-errors.md   # approved 2026-12-01
issue: "#25"
outcome: success
topics: [deploy, errors, devkit]
summary: >
  Enforcement adopted the fleet's shared deploy lib and release script, and wired
  GlitchTip error reporting into both role images and both frontends, so the hub's
  drift check shows DEPLOY and ERRORS PASS. The unsafe old test-container.sh was
  replaced by an isolated image smoke that passed on both locally built images.
decisions:
  - what: Two role images as sertantai-enforcement-tenant (BACKEND_IMAGE) and -admin (ADMIN_IMAGE, a repo key), no frontend image
    why: split §4.1 had already named them; lib.sh's helpers take the image as an argument, so no master change
    result: build.sh and push.sh loop over the roles with one tag
  - what: Rewrite test-container.sh as an isolated smoke in this session
    why: it ran down -v under the dev stack's compose project and never ran the image (Finding 1); Jason chose the rewrite
    result: own --internal network, tmpfs Postgres, no compose or volume; passes on both images
  - what: Drop shellcheck from pass rule 2
    why: the fleet doesn't run it (hub CI checks bash -n; sif and compliance run this workflow without it), Jason 2026-12-01
    result: bash -n on every changed script, now also a CI step
  - what: Sentry user context from the tenant JwtAuth only; Oban capture in the admin role only
    why: the admin login is a person's handle; the tenant image has no Oban
    result: reports carry the pseudonymous user and org IDs
lessons:
  - Read a deploy script's compose and volume use before running it; the old test-container.sh would have taken down the dev Postgres.
  - Dialyzer here checks unmatched returns, which the hub's doesn't, so fleet wiring copied from the hub can need a `_ =`.
  - Check the fleet's own practice before writing a check into a pass rule (shellcheck).
artifacts:
  - scripts/deployment/{lib.sh,release.sh,deploy.conf,build.sh,build-frontend.sh,push.sh,test-container.sh,deploy-prod.sh,README.md}; build-cacheless.sh removed
  - .github/workflows/ci.yml; .claude/session-profile.md (## Deploy)
  - lib/sertantai/error_tracking.ex; config/{config,runtime,test}.exs; application.ex; endpoint.ex; plugs/jwt_auth.ex; Dockerfile; mix.exs, mix.lock
  - test/sertantai/error_tracking_test.exs; test/ehs_enforcement_web/error_reporting_test.exs
  - frontend/src/{hooks.client.ts,app.d.ts,lib/errorTracking/*}; frontend/{vite.config.ts,.env.example,package.json,package-lock.json}
  - docs-dev/architecture/admin-production-split.md (step 8 item j)
enables:
  - 'split step 8 (#18): build, smoke and push with the fleet scripts; GlitchTip setup and the stack DSN (item j)'
  - 2026-12-01-devkit-index-agents, 2026-12-01-small-dep-floors, 2026-12-01-sveltekit-3-vite-8 (the rest of the drift)
---

# Session: Devkit Deploy Scripts and Error Tracking (CLOSED)

## Problem

The hub's `devkit/drift.sh --repo enforcement` (2026-12-01) shows **DEPLOY MISSING** and **ERRORS MISSING**. Both should land before split step 8 (#18), so the prod cutover runs on the shared deploy scripts and ships with error tracking.

- **DEPLOY:** copy `devkit/deploy/lib.sh` and `release.sh` into `scripts/deployment/`; make `build.sh`, `push.sh`, `test-container.sh`, `deploy-dev.sh` and `deploy-prod.sh` source `lib.sh`; label the version in `build.sh` and check it in `push.sh` (`require_version_label`); add a CI step running `release_version`; add `scripts/deployment/deploy.conf` (`devkit/deploy/deploy.conf.example`); and a `## Deploy` section in `.claude/session-profile.md`. Bears on #16 (versioning).
- **ERRORS (#25):** `Sertantai.ErrorTracking` and its test from `devkit/errors/`; `Sentry.PlugContext` in the endpoint, after a per-request `Sentry.Context.clear_all()`; `Sentry.LoggerHandler` in `start/2`; `before_send` in `config :sentry`; unset an empty `SENTRY_DSN` in the Dockerfile CMD; the frontend `errorTracking` module and test, `@sentry/svelte@^11`, `hooks.client.ts` and `__APP_VERSION__`. Then the hub runs `glitchtip.sh setup enforcement` (Jason's go), and a stack session passes in `SERTANTAI_ENFORCEMENT_SENTRY_DSN`.

The hub's own `backend/`, `frontend/` and `scripts/deployment/` are the examples.

## Aim

Enforcement's build, push and test scripts follow the fleet's shared `lib.sh` and `release.sh`, and both images and both frontends report scrubbed errors to GlitchTip once a DSN is set. `drift.sh` shows DEPLOY and ERRORS PASS. Plan: `~/.claude/plans/greedy-wobbling-yao.md` (approved 2026-12-01).

## Scope

- **In:** `scripts/deployment/` (`lib.sh`, `release.sh`, `deploy.conf`, `build.sh`, `build-frontend.sh`, `push.sh`, `test-container.sh`, `deploy-prod.sh`, `README.md`; `build-cacheless.sh` removed); `ci.yml` (`release_version`); the profile's `## Deploy`; Sentry in `mix.exs`, `config/{config,runtime,test}.exs`, `lib/sertantai/error_tracking.ex`, `application.ex`, `endpoint.ex`, `plugs/jwt_auth.ex`, `Dockerfile`, with tests; the frontend's `@sentry/svelte`, `src/lib/errorTracking/`, `hooks.client.ts`, `vite.config.ts`, `app.d.ts`, `.env.example`.
- **Out:** parked to step 8: the shared `deploy-prod.sh` and `deploy-prod.conf`, `deploy-dev.sh`, frontend source maps, `.env.production` with the DSN. Not in scope: cutting a release (#16); any devkit master change (stop); resources, migrations and schema.
- **Image role:** both (Oban capture in the admin role only).
- **Cross-service:** the hub runs `glitchtip.sh setup enforcement` (Jason's go); the stack passes `SENTRY_DSN` and `SENTRY_ENVIRONMENT`, and a CSP `connect-src` if the vhost sets one (step 8, item i).

## Pass rule

1. `devkit/drift.sh --repo enforcement` (in the hub) shows **DEPLOY PASS** and **ERRORS PASS**.
2. The tag rule holds: `build.sh` refuses a dirty or unpushed tree unless `--force-unreleased`; `push.sh` refuses `latest`, `-unreleased` and mismatched labels; `bash -n` is clean on every changed script. (Changed 2026-12-01: shellcheck dropped, Finding 2; the flag is the hub's `--force-unreleased`.)
3. A local `build.sh --unreleased` (Jason's go) makes both role images with the revision and version labels; `test-container.sh` passes on them.
4. The backend tests pass: `error_tracking_test.exs`, and the request test in both roles (scrubbing, the user and org context, the per-request clear). With no DSN, nothing is sent.
5. The frontend: `index.test.ts`, both builds, `check` and `check:admin` pass.
6. The profile's Checks are all green, and the hooks pass on every commit. No test changes in meaning without being listed with its reason.

**The stop.** Back to Jason if `lib.sh` can't serve two role images without a master change; `sentry` 13.5 doesn't resolve on Elixir 1.20.5 / OTP 29 or `deps.audit` flags it; `@sentry/svelte` 11 clashes with SvelteKit 2.48 / Vite 5; or it's hour 3 and DEPLOY isn't PASS. Time box: 4 hours.

## Todo

- ✅ Prepare: read the hub's `build.sh`, `push.sh`, `test-container.sh`, `ci.yml` and its profile's `## Deploy`; confirm the `deploy.conf` mapping
- ✅ Run: DEPLOY: copy `lib.sh` and `release.sh`; add `deploy.conf`; rework `build.sh`, `build-frontend.sh` and `push.sh`; source the lib in `test-container.sh` and `deploy-prod.sh`; the CI step; the profile's `## Deploy` and the README
- ✅ Run: ERRORS backend: the dependency, the copies, the config, the logger handler, the endpoint and `JwtAuth`, the Dockerfile; the request test
- ✅ Run: ERRORS frontend: `@sentry/svelte`, the copies, `hooks.client.ts`, `__APP_VERSION__`, `.env.example`
- ✅ Smoke-test: `drift.sh` shows DEPLOY and ERRORS PASS; a local `build.sh --unreleased` of both roles and `test-container.sh` (Jason's go); the profile's Checks
- ✅ Docs: step 8's item list in `admin-production-split.md` (the GlitchTip setup, the stack DSN and CSP, source maps, the shared `deploy-prod.sh`); #25 comment and close (Jason's go)
- ✅ Close

## Runs that write (each Jason's go)

1. The local Docker builds of both role images and `test-container.sh`.
2. The push to GitHub.
3. The #25 comment and close.
4. Not in this session: `glitchtip.sh setup enforcement` (hub) and the stack's DSN.

## Progress

- 2026-12-01: `60484f7e` (DEPLOY), `0f38a328` (ERRORS), `9c7e43ac` (the smoke), `cdef7376` (step 8 item j). `drift.sh --repo enforcement`: DEPLOY PASS, ERRORS PASS. The profile's Checks: all green (Dialyzer after Finding 6). Local images `sertantai-enforcement-{admin,tenant}:2026-12-01-485c591-unreleased` (295 MB each): `test-container.sh` passes every check; `push.sh` refuses `latest`, `-unreleased` and a retagged image with a mismatched revision; the dev Postgres stayed up on its volume.

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | High | `scripts/deployment/test-container.sh` | It drives `docker-compose.yml` under the same compose project (`sertantai-enforcement`) and container names as the dev stack (`docker-compose.dev.yml`, Postgres in `sertantai-enforcement_postgres_data`), and runs `down -v` at its start and on `--clean`: it would remove the dev Postgres container and start one on another volume (the 2025-12-17 confusion). It also never runs the built image (its own comment, line 248). Not run | Rewrite as an isolated smoke (Jason, 2026-12-01) | `9c7e43ac`: its own `--internal` network, a tmpfs Postgres, no compose or volume; passes on both images |
| 2 | Low | pass rule 2 | `shellcheck` isn't installed, and the fleet doesn't run it: the hub's CI checks `bash -n` only, and sif and compliance run this deploy workflow without it (Jason, 2026-12-01). Pass rule 2's shellcheck clause is dropped; `bash -n` stays, now also in CI | Dropped (Jason) | the CI parse step |
| 3 | Nit | `test/sertantai/error_tracking_test.exs` | The fleet copy can't carry a role tag (it must stay byte-identical), so its 11 tests run in the admin role only; the request test's `:tenant` tests cover both | Accepted | none |
| 5 | Low | `mix deps.unlock --check-unused` | Locally it lists `libgraph` and `number` as unused, on HEAD too (before this session); CI's check passes. Not this session's | Parked: noted for `/housekeeping` | |
| 6 | Low | `lib/ehs_enforcement/application.ex` | Dialyzer: the `:logger.add_handler` return was unmatched (the hub doesn't run `unmatched_returns`) | Fixed | `0f38a328` |
| 4 | Low | `scripts/deployment/build-frontend.sh` | Built only the tenant app; now builds both (`build`, `build:admin`) and checks both output dirs | Fixed | this session |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| 2026-12-01 | none | — | No agents called: the check output was short enough to read directly | — | — |

## Outcome

**Success.** Pushed `4bcaebca..904afeaa` (every pre-push check passed); #25 commented and closed; the two local `-unreleased` images deleted (Jason's go).

Pass rule:
1. **PASS:** `drift.sh --repo enforcement`: DEPLOY PASS, ERRORS PASS.
2. **PASS:** `build.sh` refuses a dirty tree, a typed tag and a bad role; `push.sh` refuses `latest`, `-unreleased` and a retagged image with a mismatched revision; `bash -n` clean on every script (shellcheck dropped, Finding 2).
3. **PASS:** `build.sh --backend --force-unreleased` built both role images (295 MB each) with the revision and version labels; `test-container.sh` passed every check (labels, the admin migration on a fresh DB, `/health` with the DB connected, the empty `SENTRY_DSN` unset, no admin routes in the tenant image); the dev Postgres stayed up on its volume.
4. **PASS:** `error_tracking_test.exs` and the request test: 14 in the admin role, 3 in the tenant role.
5. **PASS:** the frontend's `index.test.ts` (10), both builds, `check` and `check:admin`.
6. **PASS:** the profile's Checks all green (Dialyzer after Finding 6); the hooks passed on every commit. New tests only; no existing test changed.

Findings: fixed 1, 4, 6; dropped 2 (Jason); accepted 3; parked 5 (`/housekeeping`).

Docs: `docs-dev/architecture/admin-production-split.md` (step 8 item j: the shared `deploy-prod.sh` and `deploy-dev.sh`, the new image names in the stack compose, `glitchtip.sh setup enforcement`, the stack's `SENTRY_DSN`, `SENTRY_ENVIRONMENT` and CSP, `VITE_SENTRY_DSN`, frontend source maps); `scripts/deployment/README.md`; the session profile's `## Deploy`. CLAUDE.md needed no change. Cross-repo: the hub (GlitchTip setup) and the stack (the DSN, already passed as an empty default per the hub's errors note; the image names) are step 8's.

Knowledge: errors — enforcement now has the code (backend and both frontends); it still needs `glitchtip.sh setup enforcement` and the DSN.
Knowledge: deploy — enforcement uses the shared `lib.sh`, `release.sh` and `deploy.conf`, with two role images and a static frontend; the shared `deploy-prod.sh` waits for step 8.
