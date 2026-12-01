---
session: Devkit Deploy Scripts and Error Tracking
type: ops
status: active
opened: 2026-12-01
plan: ~/.claude/plans/greedy-wobbling-yao.md   # approved 2026-12-01; copied to .claude/plans/ at close
issue: "#25"
---

# Session: Devkit Deploy Scripts and Error Tracking (ACTIVE)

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
- ⬜ Docs: step 8's item list in `admin-production-split.md` (the GlitchTip setup, the stack DSN and CSP, source maps, the shared `deploy-prod.sh`); #25 comment and close (Jason's go)
- ⬜ Close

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
