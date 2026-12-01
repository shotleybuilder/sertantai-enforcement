---
session: Admin Split Cutover
type: ops
status: pending
opened: 2026-12-01
issue: "#18"
topics: [deploy, errors]
depends_on: [2026-12-01-admin-split-gate, 2026-12-01-admin-split-deploy-tooling, 2026-12-01-admin-split-preflight]
---

# Session: Admin Split Cutover (PENDING)

## Problem

Split step 8d (#18, `admin-production-split.md` §6 row 8, items (d)–(i) and the rest of (j)): the prod cutover, across this repo, the stack, the hub and prod. Led from the hub with `/sertantai:multi-repo-deploy`; this repo's part is the build, smoke, push and the prod DB steps. Every write is Jason's go. Rollback: redeploy the previous single image and restore dump (a) from 8c.

**The nginx contract from 8a** (§4.6 "As built", v1.16): on `admin.enforcement.sertantai.com`, `auth_request` to oauth2-proxy on every location (`/oauth2/*` included; `proxy_buffering off` for the SSE stream); clear the client's `X-Auth-Request-User`, `X-Auth-Request-Email` and `X-Admin-Proxy-Token`; set `X-Auth-Request-User` from `$upstream_http_x_auth_request_user` and `X-Admin-Proxy-Token` to the shared secret (`ADMIN_PROXY_TOKEN` in the admin container, with `ADMIN_GITHUB_LOGINS`). The admin container publishes no host port and sits on an `internal: true` network with nginx and oauth2-proxy. The stack's `ROUTING_ARCHITECTURE.md` records it.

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
