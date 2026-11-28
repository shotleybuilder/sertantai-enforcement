# Plan: Admin Split, Step 1 (Compile-Time Role)

## Context

This is step 1 of #18. The signed-off decision is `docs-dev/architecture/admin-production-split.md` v1.2 (§4.1, §4.2, §6 row 1).

One repo builds two images. The role is fixed at compile time:
- the **tenant** image's router has no admin routes, and it starts no Oban;
- the **admin** image keeps everything it has today.

Nothing writes to a database, and nothing is deployed. Resuming the pending session `.claude/sessions/2026-11-28-admin-split-role-switch.md` (type `feature`). Its draft todos are replaced by this plan.

## Facts found while planning (they change two details of the doc)

1. **Prod nginx sends only `/api/`, `/live/`, `/health` and `/electric/` to Phoenix** (`sertantai-stack/nginx/conf.d/enforcement.sertantai.com.conf`). The static frontend serves `/`. So none of Phoenix's browser routes is reachable in prod today: `/`, the LiveViews, `/consent`, `/sign-in`, `/auth/*`. The public pages are the prerendered Svelte ones.
   - **Proposed: the tenant router has no browser scope at all.** That replaces doc §4.3's "tenant `:browser` and live-session variant": there is nothing to vary. Consent stays client-side for tenants. The doc is updated to v1.3 at close.
   - **Side finding:** the admin GitHub callback (`/auth/*`) isn't routed by prod nginx either, so admin sign-in can't work in prod as deployed. The login is retired in step 4 anyway; I'll log it.
2. **`GET /api/user` (`CurrentUserController`) needs a local `User`** (`conn.assigns[:current_user]`), so in a tenant image it could only ever return 401. **Proposed:** admin only in step 1. Step 7 (#15) adds a tenant version from the hub JWT.

Tenant reads stay on the open `:api` pipeline in this step. Requiring sign-in is step 7. Nothing is deployed until step 8.

## Design

- **The role:**
  - `config/config.exs` sets `config :ehs_enforcement, :role` from `ENFORCEMENT_ROLE`. It accepts only `"tenant"` or `"admin"`.
  - **dev and test** default to `admin`, the superset.
  - **A prod build with no role raises** at config time, which fails closed. The Dockerfile gets `ARG ENFORCEMENT_ROLE` with no default.
  - A small module, `EhsEnforcement.Role` (`role/0`, `admin?/0`, `tenant?/0`), reads it with `Application.compile_env/2`. Boot then refuses a runtime/compile mismatch.
- **The router** (`lib/ehs_enforcement_web/router.ex`), using `if EhsEnforcement.Role.admin?() do … end` around scopes:
  - **both roles:** `/health`, `GET /api/public/dashboard/stats`, `GET /api/unified-data`, `GET /api/cases/:id`, `/api/notices/:id`, `/api/offenders/:id`, `GET /api/offences` and `/api/offences/:id`, `GET /api/agencies`, and `POST /api/gatekeeper/authorize_shape`;
  - **admin only:** the whole browser scope (auth routes, `/`, the LiveViews, `/consent`, `live_session :admin`), `/api/user`, `/api/nl-query*`, `/api/admin/stats`, the agency writes, `/api/scraping/*`, the SSE subscribe route, `/api/duplicates`, `/api/match-reviews/*`, the case, notice, offender and offence writes, and `/dev/*` (still dev-only).

  The pipelines a role doesn't use go inside the same conditionals, so there are no unused-pipeline warnings.
- **The supervision tree** (`lib/ehs_enforcement/application.ex`): the Oban child is added only when `admin?()`. Telemetry, Repo, DNSCluster, PubSub, Finch, JwksClient and Endpoint stay in both.
- **The mixed controllers are split.** Write actions move to new `EhsEnforcementWeb.Api.Admin.{Cases,Notices,Offenders,Offences,Agency}Controller` modules, and the read actions stay where they are. **Paths and response shapes are unchanged**, so the frontend is untouched. Shared private helpers move with their callers, or into a small shared module if both sides use them.
- **The build:**
  - the Dockerfile passes `ENFORCEMENT_ROLE` into the builder stage before `mix compile` and `mix release`;
  - `scripts/deployment/build.sh` gets a required `--role tenant|admin`, and tags `…:<tag>-<role>`;
  - `deploy-prod.sh` is **not** changed; that's step 8. Nothing is built or pushed in this session.
- **Tests:**
  - **Inverse tagging (differs from doc §4.1).** Rather than tagging about 90 files `role: :admin`, the tenant-safe tests are tagged `@moduletag :tenant`. Under `ENFORCEMENT_ROLE=tenant`, `test_helper.exs` runs `exclude: [:test], include: [:tenant]`.
  - **New** `test/ehs_enforcement_web/role/tenant_router_test.exs` (tag `:tenant`, and it skips itself under admin). It checks that:
    - every admin path in the list above returns 404;
    - every tenant path is routed;
    - `Oban` isn't running.
  - **New** `test/ehs_enforcement_web/role/admin_router_test.exs`, run under admin. It checks that the admin paths are routed to the new admin controllers.
  - **New** `test/ehs_enforcement/role_test.exs` covers the role validation (`"tenant"`, `"admin"`, and a bad value raising).
- **CI** (`.github/workflows/ci.yml`): the existing job stays as is, running the admin role. A new `test-tenant` job runs `ENFORCEMENT_ROLE=tenant MIX_BUILD_PATH=_build/test_tenant`, then `mix compile --warnings-as-errors`, then `mix test`.

## Session

- **Type:** `feature`. **Title:** Admin Split, Step 1 (Compile-Time Role). **Issue:** #18.
- **Aim:** build tenant and admin images from one repo, with the role fixed at compile time and the tenant image serving no admin route or job.

## Scope

- **In:**
  - `config/config.exs`;
  - `lib/ehs_enforcement/role.ex` (new);
  - `lib/ehs_enforcement_web/router.ex`;
  - `lib/ehs_enforcement/application.ex`;
  - `lib/ehs_enforcement_web/controllers/api/{cases,notices,offenders,offences,agency}_controller.ex` and the new `api/admin/*`;
  - `Dockerfile`;
  - `scripts/deployment/build.sh`;
  - `.github/workflows/ci.yml`;
  - `test/test_helper.exs`;
  - the new tests, and `:tenant` tags on the existing tenant-safe tests (the gatekeeper and JWT tests);
  - the doc, updated to v1.3 for facts 1 and 2 and the inverse tagging.
- **Out:** auth and sign-in (step 7), the schemas and DB roles (step 3), policies and the actor (step 4), the frontend (step 5), `deploy-prod.sh` and the stack (step 8), and removing NL Query (step 7).
- **Cross-service:** none. Prod nginx's `/live/` location becomes unused by the tenant image; that's a note for step 8.

## Pass rule (fixed)

1. A **baseline** of `mix test` at HEAD is recorded before any change.
2. `mix compile --warnings-as-errors` passes for the admin role (default) **and** with `ENFORCEMENT_ROLE=tenant MIX_BUILD_PATH=_build/test_tenant`.
3. `mix test` under admin has no failures beyond the baseline, and the new admin tests pass.
4. `ENFORCEMENT_ROLE=tenant mix test` (with the tenant build path) passes, including every 404 assertion and the Oban check.
5. `mix phx.routes` under each role matches the lists in Design exactly. The output is saved to the scratchpad.
6. With no role set, a prod-env config read raises: `elixir -e 'Config.Reader.read!("config/config.exs", env: :prod)'`.
7. `mix format --check-formatted` passes, and `mix credo --strict` shows no new issues against the baseline.
8. `git diff --stat` touches only the files in Scope. No `/api` path or response shape has changed, and there's no frontend change.

**The stop.** Go back to Jason if any of these happens:
- splitting a controller would change an `/api` path or a response shape;
- tenant-path code turns out to need Oban, a local `User`, or the browser scope;
- the baseline has so many failures that pass rules 3 and 4 can't be judged;
- the change grows past about 25 files.

## Todo

- ⬜ Build: record the baseline; `ENFORCEMENT_ROLE` in `config.exs` with validation and the prod guard; `EhsEnforcement.Role`
- ⬜ Build: router scopes by role; Oban child by role in `application.ex`
- ⬜ Build: split the write actions of the 5 mixed controllers into `Api.Admin.*`, with paths and shapes unchanged
- ⬜ Build: Dockerfile `ARG ENFORCEMENT_ROLE` (no default); `build.sh --role`
- ⬜ Test: tenant and admin router tests and the role test; `:tenant` tags; `test_helper` tenant mode; the CI `test-tenant` job
- ⬜ Verify in dev: pass rules 2–8 for both roles; the doc updated to v1.3
- ⬜ Close: `/session-close`; commit by path; push on Jason's go

## Agents

`summariser` for the long `mix test` and Credo output. No Fable agents.

## Runs that write

`mix test` writes only to the test sandbox DB. There are no migrations, no dev DB writes, and no Docker builds or pushes. **Pushing to GitHub needs Jason's go.** Admin-role dev keeps working against `sertantai_enforcement_dev` on :5434 as today; this session doesn't touch it.

## Time box

One session, about half a day.

## Verification

Pass rules 1–8. Each one's output (the test counts, the route lists, the config error) is recorded in the session doc.
