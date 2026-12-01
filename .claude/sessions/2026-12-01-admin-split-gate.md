---
session: Admin Split Gate
type: feature
status: active
opened: 2026-12-01
plan: ~/.claude/plans/greedy-wobbling-yao.md   # approved 2026-12-01; copied to .claude/plans/ at close
issue: "#18"
topics: [deploy]
---

# Session: Admin Split Gate (ACTIVE)

## Problem

Step 8 of the admin split (#18) is the prod cutover: ten prod writes, (a) to (j), across this repo, the stack, the hub and prod. It is split into four sessions: **8a** (this one: the admin gate and the admin image serving `build-admin`), 8b (deploy tooling and #38), 8c (prod pre-flight: dump, restore test, PITR, test scrape) and 8d (the cutover, hub-led). Today a prod admin image refuses every request: the stand-in is unset in prod and `admin_gate.ex` doesn't exist. Nothing serves `build-admin`.

**Aim:** the admin image builds an `Admin.Actor` from nginx's verified headers in prod (and only there), and serves the admin SPA, so 8d only has to wire the proxy.

Plan: `~/.claude/plans/greedy-wobbling-yao.md`, approved 2026-12-01.

## Todo

- ✅ Design: confirm the header contract and the 8a–8d split in the design doc (§4.6, §6)
- ✅ Build: `AdminGate` + compile-time plug choice + runtime env
- ✅ Build: the admin image serves `build-admin` (Dockerfile stage, endpoint)
- ✅ Test: the gate's negative tests, the router 403, the static fallback; both role runs
- ⬜ Test: local image smoke (`build.sh --force-unreleased`, `test-container.sh`) — Jason's go
- ✅ Docs: design doc, CLAUDE.md, deployment README; stubs 8b, 8c, 8d
- ⬜ Close

## Pass rule (fixed)

1. The six named gate tests and the router 403 test pass; the logs carry no header values.
2. A prod-compiled admin router has no `AdminStandIn` (a test asserting `:admin_actor_plug` in prod config is `AdminGate`, and `grep` of the compiled pipeline in the `--force-unreleased` image).
3. Both role test runs, and every profile check, pass at 0 (the hooks enforce them).
4. With Jason's go for the local Docker build: `build.sh --force-unreleased` and `test-container.sh` pass; the admin container answers `/admin/` with the SPA and `/api/admin/releases` with 403 without headers, 200 with the right token and login (from inside the internal network).
5. The 8b, 8c and 8d stubs pass `session_index.py --check`.

**The stop:** back to Jason if serving `build-admin` from Phoenix needs more than a Dockerfile stage and the endpoint (e.g. a router or SvelteKit base-path change); if the gate needs a policy or resource change; or at 3 hours.

## Scope

- **In:** `lib/ehs_enforcement_web/plugs/admin_gate.ex` (new), `router.ex` (`:api`, `:admin_sse`), `endpoint.ex` (admin static), `config/{dev,test,runtime}.exs`, `Dockerfile`, `scripts/deployment/test-container.sh`, the new tests, the docs, the three stubs.
- **Out:** the stack (compose, nginx, oauth2-proxy), DNS, the GitHub OAuth app, the hub, auth; prod; the deploy scripts (8b); #38 (8b); `JwtAuth` and the tenant pipeline; any Ash resource or policy.
- **Image role:** admin only; the tenant image's behaviour is unchanged (its test run is the check).
- **Cross-service:** none now. 8d's nginx must strip client `X-Auth-Request-*` and `X-Admin-Proxy-Token`, set them from `auth_request`, and pass the shared token: recorded in the 8d stub, for a stack session (`ROUTING_ARCHITECTURE.md`).

## Dependencies

- ✅ Steps 1–7 done in dev (`2026-11-30-admin-split-tenant-auth` the last).
- ✅ The fleet's build, smoke and push scripts (`2026-12-01-devkit-deploy-errors`).

## Runs that write (each Jason's go)

- The local Docker build of both role images (`build.sh --force-unreleased`; no push).
- The push to GitHub.

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Minor | `plugs/admin_spa.ex` | Sobelow flagged the first two versions: `send_file` (Traversal.SendFile, low) and then `send_resp` of the read file (XSS.SendResp, medium). Both were false positives (a fixed path), but adding an ignore would hide real ones elsewhere | Fixed | The plug rewrites the path to `200.html` and lets `Plug.Static` serve it; Sobelow exits 0 with no new ignore |
| 2 | Note | `endpoint.ex`, the SvelteKit base path | The admin build's assets are at `/_app/*`, not under `/admin`, because its base path is `/`. So the admin endpoint serves `/_app` at the root, before the shared static files. `/` on the admin host stays `PageController :home` | Noted | §4.7 "As built" (v1.16). A redirect from `/` to `/admin` would be a route change: left for 8d if wanted |
| 3 | Note | `build-frontend.sh`, `deploy-frontend.sh` | They still build and could rsync `build-admin`, which is now in the admin image | Deferred | the 8b stub (`2026-12-01-admin-split-deploy-tooling`) |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
