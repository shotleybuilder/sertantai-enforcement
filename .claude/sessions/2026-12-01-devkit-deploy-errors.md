---
session: Devkit Deploy Scripts and Error Tracking
type: ops
status: pending
opened: 2026-12-01
issue: "#25"
---

# Session: Devkit Deploy Scripts and Error Tracking (PENDING)

## Problem

The hub's `devkit/drift.sh --repo enforcement` (2026-12-01) shows **DEPLOY MISSING** and **ERRORS MISSING**. Both should land before split step 8 (#18), so the prod cutover runs on the shared deploy scripts and ships with error tracking.

- **DEPLOY:** copy `devkit/deploy/lib.sh` and `release.sh` into `scripts/deployment/`; make `build.sh`, `push.sh`, `test-container.sh`, `deploy-dev.sh` and `deploy-prod.sh` source `lib.sh`; label the version in `build.sh` and check it in `push.sh` (`require_version_label`); add a CI step running `release_version`; add `scripts/deployment/deploy.conf` (`devkit/deploy/deploy.conf.example`); and a `## Deploy` section in `.claude/session-profile.md`. Bears on #16 (versioning).
- **ERRORS (#25):** `Sertantai.ErrorTracking` and its test from `devkit/errors/`; `Sentry.PlugContext` in the endpoint, after a per-request `Sentry.Context.clear_all()`; `Sentry.LoggerHandler` in `start/2`; `before_send` in `config :sentry`; unset an empty `SENTRY_DSN` in the Dockerfile CMD; the frontend `errorTracking` module and test, `@sentry/svelte@^11`, `hooks.client.ts` and `__APP_VERSION__`. Then the hub runs `glitchtip.sh setup enforcement` (Jason's go), and a stack session passes in `SERTANTAI_ENFORCEMENT_SENTRY_DSN`.

The hub's own `backend/`, `frontend/` and `scripts/deployment/` are the examples.

## Todo (draft, to plan)

- ⬜ Prepare: read the hub masters and examples; map enforcement's two images (admin and tenant roles) onto `deploy.conf`
- ⬜ Run: DEPLOY: `lib.sh`, `release.sh`, `deploy.conf`, the scripts and CI, the profile's `## Deploy`
- ⬜ Run: ERRORS: the backend and frontend wiring, with tests
- ⬜ Smoke-test: `drift.sh --repo enforcement` shows DEPLOY and ERRORS PASS; a dev build of both roles
- ⬜ Close

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
