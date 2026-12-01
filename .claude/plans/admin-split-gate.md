# Plan: Split step 8a: the admin gate

**Type:** `feature` · **Session:** new, `.claude/sessions/2026-12-01-admin-split-gate.md` · **Issue:** #18 (step 8)

## Context

Step 8 of the admin split (#18, `docs-dev/architecture/admin-production-split.md` §6 row 8) is the prod cutover. It lists ten prod writes, (a) to (j), across this repo, the stack (compose, nginx, oauth2-proxy, DNS), the hub (tile, `SERVICE_ORIGINS`, GlitchTip) and prod itself. That is too much for one session, and most of it isn't this repo's to edit (the profile's limits: never edit the stack or the hub from here).

**The split proposed:**

| Session | What | Where it runs |
|---|---|---|
| **8a (this one)** | `plugs/admin_gate.ex` in the admin image's pipelines in place of the stand-in in prod; the admin image serves `build-admin` (§4.6, §4.7). Code and tests only, dev-verifiable | enforcement |
| 8b | Deploy tooling: adopt the shared `deploy-prod.sh` + `deploy-prod.conf` (two containers), dev containers + `deploy-dev.sh` (`DEV_*_CTR`), `frontend/.env.production` (hub URLs, `VITE_SENTRY_DSN`), source-map upload; drop the pre-split `deploy-prod.sh`. Also #38 (stream release reads before a memory limit) | enforcement |
| 8c | Prod pre-flight, each write Jason's go: (a) full `pg_dump`, a restore test, (b) PITR, (c) a test scrape per regulator into a scratch DB | enforcement + prod |
| 8d | The cutover, (d) to (j): roles, schema move, migrations, first release, both images, oauth2-proxy, GitHub OAuth app, admin DNS, nginx (`auth_request`, header stripping, drop `/electric/`), hub tile, `SERVICE_ORIGINS`, GlitchTip setup, old `GITHUB_*` env removed | hub-led `/sertantai:multi-repo-deploy` |

This session opens 8a and writes the 8b, 8c and 8d stubs (`status: pending`).

**Today:** the admin pipelines `:api` and `:admin_sse` (`lib/ehs_enforcement_web/router.ex:36-52`) plug `AdminStandIn` then `RequireAdminActor`. The stand-in reads `:admin_stand_in_login`, set only in `config/dev.exs` and `config/test.exs`, so a prod admin image refuses every request (403). The Dockerfile builds no frontend, and `build-admin` is served by nothing.

**Aim:** the admin image builds an `Admin.Actor` from nginx's verified headers in prod (and only there), and serves the admin SPA, so step 8d only has to wire the proxy.

## Approach

1. **`EhsEnforcementWeb.Plugs.AdminGate`** (`lib/ehs_enforcement_web/plugs/admin_gate.ex`), as §4.6 specifies:
   - require `x-admin-proxy-token` equal to `:admin_proxy_token` with `Plug.Crypto.secure_compare/2`; a missing, empty or unset token refuses (fails closed, even if the config is empty);
   - require `x-auth-request-user` (exactly one header value) in `:admin_github_logins`, compared case-insensitively (GitHub logins are);
   - on success `Ash.PlugHelpers.set_actor(conn, Actor.admin(login))` and the Sentry user context (login is a GitHub handle, the same pseudonymity question as JwtAuth: set `id: login`);
   - on failure set nothing, log the reason only (never header values), and let `RequireAdminActor` give the 403. One refusal path, already tested.
2. **The choice of plug, at compile time:** `config :ehs_enforcement, :admin_actor_plug` is `AdminStandIn` in `config/dev.exs` and `config/test.exs`, and `AdminGate` by default (prod). The router reads it with `Application.compile_env/3` and plugs it in `:api` and `:admin_sse`. The stand-in can't be in a prod build.
3. **Runtime config** (`config/runtime.exs`, prod and the admin role only): `ADMIN_PROXY_TOKEN` (at least 32 bytes) and `ADMIN_GITHUB_LOGINS` (comma-separated), raising when missing, like `ELECTRIC_SECRET`. The tenant image needs neither. `test-container.sh` gets dummy values for the admin role (it isn't a devkit master; check: `lib.sh`, `release.sh` are).
4. **Serving `build-admin`:**
   - the Dockerfile gets a Node stage (Node from `.tool-versions`) that runs `npm ci` and `npm run build:admin`, only when `ENFORCEMENT_ROLE=admin`, and copies `frontend/build-admin` into `priv/static/admin`;
   - the admin endpoint serves it: `Plug.Static at: "/admin"` and an SPA fallback (`/admin/*` not found → `200.html`), compiled only into the admin image. `/api/*` and `/health` are unchanged; the tenant image gets nothing.
   - The build reads `frontend/.env` values at build time (`PUBLIC_*`); the admin build needs only `PUBLIC_API_URL` same-origin. Check what `build:admin` needs and pass build args, never secrets.
5. **Tests** (ExUnit, admin role; `test/ehs_enforcement_web/plugs/admin_gate_test.exs`), the §4.6 negatives by name:
   - `missing_identity_refused` (no headers), `forged_token_refused` (wrong token, right login), `login_not_on_allowlist_refused`, `empty_config_refuses` (unset token or empty allowlist), `two_user_headers_refused`, `valid_headers_set_admin_actor`, and a router-level test that the gate then `RequireAdminActor` gives 403 with no header value in the log (`capture_log`);
   - the static serving: a test that `/admin/anything` returns the SPA fallback in the admin image when `priv/static/admin/200.html` exists (a fixture file in test), and the tenant run has no `/admin` route.
6. **Docs:** `admin-production-split.md` (§4.6 and §4.7 "As built", step 8 split into 8a–8d in §6, version bump), `CLAUDE.md` (stand-in vs gate), `scripts/deployment/README.md` (the two new env vars), and the stubs.

## Scope

- **In:** `plugs/admin_gate.ex` (new), `router.ex` (`:api`, `:admin_sse`), `endpoint.ex` (admin static), `config/{dev,test,runtime}.exs`, `Dockerfile`, `scripts/deployment/test-container.sh`, the new tests, the docs above, the three stubs.
- **Out:** the stack (compose, nginx, oauth2-proxy), DNS, the GitHub OAuth app, the hub, auth; prod; the deploy scripts (8b); #38 (8b); `JwtAuth` and the tenant pipeline (untouched); any Ash resource or policy (unchanged: the gate only sets the actor the policies already accept).
- **Image role:** admin only. The tenant image must be byte-for-byte unaffected in behaviour (its test run is the check).
- **Cross-service:** none now. 8d's nginx must strip client `X-Auth-Request-*` and `X-Admin-Proxy-Token`, set them from `auth_request`, and pass the shared token; that contract goes in the 8d stub and `ROUTING_ARCHITECTURE.md` follow-up (stack session).

## Pass rule (fixed)

1. The six named gate tests and the router 403 test pass; the logs carry no header values.
2. A prod-compiled admin router has no `AdminStandIn` (a test asserting `:admin_actor_plug` in prod config is `AdminGate`, and `grep` of the compiled pipeline in the `--force-unreleased` image).
3. Both role test runs, and every profile check, pass at 0 (the hooks enforce them).
4. With Jason's go for the local Docker build: `build.sh --force-unreleased` and `test-container.sh` pass; the admin container answers `/admin/` with the SPA and `/api/admin/releases` with 403 without headers, 200 with the right token and login (from inside the internal network).
5. The 8b, 8c and 8d stubs pass `session_index.py --check`.

**The stop.** Back to Jason if:
- serving `build-admin` from Phoenix needs more than a Dockerfile stage and the endpoint (e.g. a router or SvelteKit base-path change);
- the gate needs a policy or resource change;
- it reaches 3 hours.

## Todos (feature phases)

- ⬜ Design: confirm the header contract and the 8a–8d split in the design doc (§4.6, §6)
- ⬜ Build: `AdminGate` + compile-time plug choice + runtime env
- ⬜ Build: the admin image serves `build-admin` (Dockerfile stage, endpoint)
- ⬜ Test: the gate's negative tests, the router 403, the static fallback; both role runs
- ⬜ Test: local image smoke (`build.sh --force-unreleased`, `test-container.sh`) — Jason's go
- ⬜ Docs: design doc, CLAUDE.md, deployment README; stubs 8b, 8c, 8d
- ⬜ Close

## Agents

`sertantai:summariser` for long test and check output. No Fable agents unless Jason asks.

## Runs that write (each Jason's go)

- The local Docker build of both role images (`build.sh --force-unreleased`; no push).
- The push to GitHub.

No migrations, no dev DB writes, no prod, no GitHub issues.

## Time box

3 hours.
