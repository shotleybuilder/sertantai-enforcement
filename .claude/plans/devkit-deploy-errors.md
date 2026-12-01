# Plan: Devkit Deploy Scripts and Error Tracking (#25)

**Type:** `ops` · **Session:** resume the pending stub `.claude/sessions/2026-12-01-devkit-deploy-errors.md` (this plan goes in its `plan:`) · **Issue:** #25 (hub brief; closed by this work, Jason's go) · Prepares split step 8 (#18). Bears on #16 (versioning).

## Context

The hub's `devkit/drift.sh --repo enforcement` (2026-12-01) shows **DEPLOY MISSING** and **ERRORS MISSING**. Both should land before step 8, so the prod cutover runs on the fleet's tag and version rules and ships with error tracking.

What I found:
- **The deploy scripts are from before the split.**
  - `build.sh` tags `ghcr.io/shotleybuilder/sertantai-enforcement:<tag>-<role>`, with `latest` as the default.
  - `push.sh` pushes any tag, `latest` included.
  - `build-cacheless.sh` builds `latest` with no role.
  - `deploy-prod.sh` (541 lines) deploys one container plus the static frontend by rsync.
  - There's no `deploy-dev.sh`, because dev runs from source.
- **The shared `lib.sh`** (219 lines, byte-identical copies) gives:
  - tags `<YYYY-MM-DD>-<sha>` (and `-unreleased`), refusing `latest`;
  - `require_releasable` (clean tree, pushed, CI green);
  - revision and version labels;
  - `release_version`, which needs `mix.exs` and `frontend/package.json` to agree. They do, at 0.1.0.
  - Its image helpers take the image as an argument, so two role images fit without changing the master.
- **Split §4.1 already decided the image names:** `…-tenant` and `…-admin`, one version. So:
  - `deploy.conf` sets `BACKEND_IMAGE=ghcr.io/shotleybuilder/sertantai-enforcement-tenant`, plus a repo key `ADMIN_IMAGE=…-admin`;
  - `FRONTEND_IMAGE=""`, because the frontend is static: two builds, `build/` and `build-admin/`;
  - `DEV_*_CTR=""`, since there are no dev containers yet. Then the shared `--pin` refuses, which is right until step 8.
- **Error tracking** has no Sentry dependency, no `hooks.client.ts` and no `CHANGELOG` entries yet. The hub's `backend/` is the worked example:
  - `config.exs`, `runtime.exs` and `test.exs`;
  - `endpoint.ex` (`clear_error_context`, then `Sentry.PlugContext`);
  - `application.ex` (`Sentry.LoggerHandler`);
  - `auth_plug.ex` (user ID and org tag);
  - `error_reporting_test.exs`.
- GlitchTip has no enforcement project yet (`glitchtip.sh issues enforcement`: "no project").

**Aim:** enforcement's build, push and test scripts follow the fleet's shared `lib.sh` and `release.sh`, and both images and both frontends report scrubbed errors to GlitchTip once a DSN is set. `drift.sh` shows DEPLOY and ERRORS PASS.

## Approach

### DEPLOY
1. **Copy the masters** `devkit/deploy/lib.sh` and `release.sh` into `scripts/deployment/`, byte-identical.
2. **Add `scripts/deployment/deploy.conf`** with:
   - `REPO=sertantai-enforcement`;
   - the two images, as above;
   - `RELEASE_BRANCH=main`, `CI_WORKFLOW=ci.yml`, `BUILD_CONTEXTS="."` (the example's value for a root `mix.exs`);
   - `VERSION_MIX=mix.exs`, `VERSION_PACKAGES=frontend/package.json`.
3. **`build.sh` sources `lib.sh`**, using the hub's `build.sh` as the pattern:
   - The default is releasable: `require_releasable`, then the tag `build_tag`.
   - `--unreleased` gives `build_tag unreleased`.
   - `latest` and free-form tags are gone.
   - `--role tenant|admin|both` (default `both`) builds `${TENANT_IMAGE|ADMIN_IMAGE}:<tag>` with `--build-arg ENFORCEMENT_ROLE`, the revision label and the version label.
   - The frontend half (`build-frontend.sh`) builds both static apps.
   - `build-cacheless.sh` becomes `build.sh --no-cache`, and the file is removed.
4. **`push.sh` sources `lib.sh`.** For each role image, it runs `require_pushable_tag`, `require_label_matches_tag` and `require_version_label`, then pushes.
5. **`test-container.sh` and `deploy-prod.sh` source `lib.sh`** for its helpers and colours, and take the role image names from `deploy.conf`. Their behaviour is otherwise unchanged. The move to the shared `deploy-prod.sh` (with `deploy-prod.conf`, two containers and oauth2-proxy) is step 8's.
6. **CI** gets a step running `release_version` (the hub's `ci.yml:176`).
7. **`.claude/session-profile.md` gets `## Deploy`:**
   - the scripts, the release branch and the role images;
   - dev: none yet (step 8);
   - the prod stages: today's `deploy-prod.sh`, replaced in step 8;
   - the version variable and the smoke check: to be set in step 8;
   - never touch: auth, the hub, and the Electric volume.

   `scripts/deployment/README.md` gets the new tag rule.

### ERRORS (#25)
8. **Backend:**
   - the dependencies `{:sentry, "~> 13.5"}` and `{:bypass, "~> 2.1", only: :test}`;
   - copy `error_tracking.ex` and its test from `devkit/errors/` into `lib/sertantai/` and `test/sertantai/`;
   - `config.exs`: `config :sentry` with `release`, `before_send`, and the Oban integration in the admin role only (the tenant image has no Oban);
   - `runtime.exs` (prod): `dsn` from `SENTRY_DSN`, treating `""` as nil, and `environment_name`;
   - `test.exs`: `dsn: nil, test_mode: true`;
   - `application.ex`: the `Sentry.LoggerHandler`;
   - `endpoint.ex`: `clear_error_context`, then `Sentry.PlugContext` with `Sertantai.ErrorTracking.plug_context_opts()`, after `Plug.Parsers`;
   - `plugs/jwt_auth.ex`: `set_user_context(%{id: actor user id})` and the `organization_id` tag, never the email.

   The admin stand-in and gate send no user context, since a GitHub login is a person's handle. The `Dockerfile` CMD unsets an empty `SENTRY_DSN`, and `test-container.sh` passes `SENTRY_DSN=`.
9. **The backend request test** (`test/ehs_enforcement_web/error_reporting_test.exs`), on the hub's model:
   - a tenant-authenticated request's report carries the user and org IDs, and no token, cookie, email or IP;
   - a message and an exception holding an email and a JWT arrive redacted;
   - a later request carries no earlier user.

   It runs in both roles, and the tenant JWT part is tagged for the tenant role if it needs to be.
10. **Frontend:**
    - `npm install @sentry/svelte@^11`;
    - copy `index.ts` and `index.test.ts` into `src/lib/errorTracking/`;
    - a new `src/hooks.client.ts` with `initErrorTracking()`, and `captureError` in `handleError`. Both builds share `src/`;
    - `vite.config.ts` defines `__APP_VERSION__` from `package.json`, declared in `app.d.ts`;
    - `frontend/.env.example` documents `VITE_SENTRY_DSN`, which stays empty, so nothing is sent.

## Scope

- **In:**
  - `scripts/deployment/{lib.sh,release.sh,deploy.conf,build.sh,build-frontend.sh,push.sh,test-container.sh,deploy-prod.sh,README.md}`, with `build-cacheless.sh` removed;
  - `.github/workflows/ci.yml` (the `release_version` step); `.claude/session-profile.md` (`## Deploy`);
  - `mix.exs` and `mix.lock` (sentry, bypass); `config/{config,runtime,test}.exs`; `lib/sertantai/error_tracking.ex`; `lib/ehs_enforcement/application.ex`;
  - `lib/ehs_enforcement_web/endpoint.ex`; `lib/ehs_enforcement_web/plugs/jwt_auth.ex`; `Dockerfile`;
  - `test/sertantai/error_tracking_test.exs` and the request test;
  - `frontend/{package.json,package-lock.json,vite.config.ts,.env.example}`; `frontend/src/{hooks.client.ts,app.d.ts,lib/errorTracking/*}`.
- **Out:**
  - **Parked to step 8:**
    - the shared `deploy-prod.sh` and `deploy-prod.conf`, and `deploy-dev.sh` with dev containers;
    - frontend source maps (the README's pattern assumes a frontend image, and ours is static);
    - `frontend/.env.production` with the DSN.
  - Cutting a release (`release.sh` is copied, not run; #16).
  - Any change to a devkit master. If one is needed, stop.
  - The resources, migrations and schema.
- **Image role:** both. The Sentry wiring goes into both images; Oban capture and the admin scripts are admin only.
- **Cross-service:**
  - **The hub:** `glitchtip.sh setup enforcement` makes the GlitchTip projects and prints the DSNs (Jason's go).
  - **sertantai-stack:** the backend services get `SENTRY_DSN=${SERTANTAI_ENFORCEMENT_SENTRY_DSN:-}` and `SENTRY_ENVIRONMENT=production`. If the enforcement vhost sets a CSP, it needs `connect-src https://errors.sertantai.com`. Both are noted for step 8's item (i).

## Pass rule (fixed)

1. `devkit/drift.sh --repo enforcement` (in the hub) shows **DEPLOY PASS** and **ERRORS PASS**.
2. **The tag rule holds in the scripts:**
   - `build.sh` refuses a dirty or unpushed tree unless `--unreleased` is passed;
   - `push.sh` refuses `latest`, an `-unreleased` tag, and an image whose labels don't match;
   - `bash -n` and `shellcheck` are clean on every changed script.
3. **A local `build.sh --unreleased`** (Jason's go: Docker builds) produces both role images, each with the revision and version labels. `test-container.sh` passes on them.
4. **The backend tests pass:**
   - `error_tracking_test.exs` passes;
   - the request test passes in both roles, proving scrubbing, the user and org context, and the per-request clear.

   With no DSN (dev and test), nothing is sent.
5. **The frontend:** `index.test.ts` passes, and so do both builds and `check` and `check:admin`.
6. The profile's Checks are all green, and the hooks pass on every commit. No test changes in meaning without being listed with its reason.

**The stop.** Back to Jason if:
- `lib.sh` can't serve two role images without changing the master;
- `sentry` 13.5 doesn't resolve on Elixir 1.20.5 / OTP 29, or `deps.audit` flags it;
- `@sentry/svelte` 11 clashes with SvelteKit 2.48 / Vite 5;
- it's hour 3 and DEPLOY isn't PASS.

## Todos (ops phases)

- ⬜ Prepare: read the hub's `build.sh`, `push.sh`, `test-container.sh`, `ci.yml` and its profile's `## Deploy`; confirm the `deploy.conf` mapping
- ⬜ Run: DEPLOY: copy `lib.sh` and `release.sh`; add `deploy.conf`; rework `build.sh`, `build-frontend.sh` and `push.sh`; source the lib in `test-container.sh` and `deploy-prod.sh`; the CI step; the profile's `## Deploy` and the README
- ⬜ Run: ERRORS backend: the dependency, the copies, the config, the logger handler, the endpoint and `JwtAuth`, the Dockerfile; the request test
- ⬜ Run: ERRORS frontend: `@sentry/svelte`, the copies, `hooks.client.ts`, `__APP_VERSION__`, `.env.example`
- ⬜ Smoke-test: `drift.sh` shows DEPLOY and ERRORS PASS; a local `build.sh --unreleased` of both roles and `test-container.sh` (Jason's go); the profile's Checks
- ⬜ Docs: step 8's item list in `admin-production-split.md` (the GlitchTip setup, the stack DSN and CSP, source maps, the shared `deploy-prod.sh`); #25 comment and close (Jason's go)
- ⬜ Close

## Agents

- `summariser` (Haiku): long test, Dialyzer or build output.
- No Fable agents unless you ask.

## Runs that write (each Jason's go)

1. The local Docker builds of both role images (`build.sh --unreleased`) and `test-container.sh`.
2. The push to GitHub.
3. The #25 comment and close.
4. **Not in this session:** `glitchtip.sh setup enforcement` (a hub run, your go) and the stack's DSN.

No migrations, no dev DB writes, no prod, no image push.

## Time box

4 hours, with the hour-3 check in the stop.
