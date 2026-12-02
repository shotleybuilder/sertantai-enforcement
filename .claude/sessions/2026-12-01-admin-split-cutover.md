---
session: Admin Split Cutover
type: ops
status: pending
opened: 2026-12-01
issue: "#18"
topics: [deploy, errors]
depends_on: [2026-12-01-admin-split-gate, 2026-12-01-admin-split-deploy-tooling, 2026-12-01-admin-split-preflight, 2026-12-02-release-streaming]
---

# Session: Admin Split Cutover (PENDING)

## Problem

Split step 8d (#18, `admin-production-split.md` §6 row 8, items (d)–(i) and the rest of (j)): the prod cutover, across this repo, the stack, the hub and prod. Led from the hub with `/sertantai:multi-repo-deploy`; this repo's part is the build, smoke, push and the prod DB steps. Every write is Jason's go. Rollback: redeploy the previous single image and restore dump (a) from 8c.

**The nginx contract from 8a** (§4.6 "As built", v1.16): on `admin.enforcement.sertantai.com`, `auth_request` to oauth2-proxy on every location (`/oauth2/*` included; `proxy_buffering off` for the SSE stream); clear the client's `X-Auth-Request-User`, `X-Auth-Request-Email` and `X-Admin-Proxy-Token`; set `X-Auth-Request-User` from `$upstream_http_x_auth_request_user` and `X-Admin-Proxy-Token` to the shared secret (`ADMIN_PROXY_TOKEN` in the admin container, with `ADMIN_GITHUB_LOGINS`). The admin container publishes no host port and sits on an `internal: true` network with nginx and oauth2-proxy. The stack's `ROUTING_ARCHITECTURE.md` records it.

**From 8b** (session `2026-12-01-admin-split-deploy-tooling`, design doc §6 row 8 v1.17):
- **The run order** is the deployment README's "A release to prod": `--pull`, `--pull-admin`, `--backup-db`, `--pin`, `--migrate`, `--up`, `--up-admin`, `deploy-frontend.sh`, `--smoke`. A prod `--pin` needs dev on the tag first: stack#9's dev services, then `deploy-dev.sh <tag>`.
- **The names** the prod compose must use:
  - tenant: service `sertantai-enforcement`, container `sertantai_enforcement_app`, PORT 4003;
  - admin: service `sertantai-enforcement-admin`, container `sertantai_enforcement_admin`, PORT 4002;
  - one `SERTANTAI_ENFORCEMENT_VERSION` for both images.
- **The `.env` keys** `--check-only` checks: `SERTANTAI_ENFORCEMENT_{SECRET_KEY_BASE,ELECTRIC_SECRET,ADMIN_PROXY_TOKEN,ADMIN_GITHUB_LOGINS}`.
- **Today's compose doesn't match `config/runtime.exs`:**
  - it passes `SERTANTAI_AUTH_JWKS_URL`, but the image reads `SERTANTAI_AUTH_URL`;
  - it passes the retired `GITHUB_*` and `TOKEN_SIGNING_SECRET`;
  - its 1g memory limit is too low until #38 lands (`2026-12-02-release-streaming`).
- **GlitchTip:** after `glitchtip.sh setup enforcement`, put the frontend DSN in `frontend/.env.production`. Then build with source maps (`build-frontend.sh` without `--no-sourcemaps`; the upload token file).
- **hub#43:** if the master has a second backend by then, drop the local admin stages and run the master's.

## Todo (draft)

- ⬜ Prepare: the run sheet with the hub (stack compose, nginx, oauth2-proxy, DNS, the GitHub OAuth app, the hub tile, `SERVICE_ORIGINS`, `glitchtip.sh setup enforcement`)
- ⬜ Run: (d) the prod roles; (e) the schema move (§4.3 steps 1–5, `scripts/maintenance/schema-move/`) and both migration passes — Jason's go
- ⬜ Run: (g) `build.sh`, `test-container.sh`, `push.sh`; deploy both images, oauth2-proxy, the admin DNS — Jason's go
- ⬜ Run: (f) the first full release in prod — Jason's go
- ⬜ Run: (h) gate the hub tile; (i) nginx drops `/electric/`, Electric and the tenant get `ELECTRIC_SECRET`, `FRONTEND_URL`, the hub's `SERVICE_ORIGINS`; remove the retired `GITHUB_*` and `TOKEN_SIGNING_SECRET` env — Jason's go
- ⬜ Smoke-test: a tenant reads published data; admin unreachable without the gate; `frontend/scripts/check-crawlable.sh`; GlitchTip receives a test event
- ⬜ Close (closes #18)

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
