---
session: Admin Split Gate
type: feature
status: closed
opened: 2026-12-01
closed: 2026-12-01
plan: .claude/plans/admin-split-gate.md   # approved 2026-12-01
issue: "#18"
outcome: success
topics: [deploy, app-access]
summary: >
  Split step 8a: the prod admin image builds its Admin.Actor from nginx's
  verified headers (Plugs.AdminGate, chosen at compile time, so prod can't
  carry the stand-in) and serves the admin SPA from its own image. The image
  smoke passed all 15 checks; step 8 is split into 8a-8d, with stubs for 8b,
  8c and 8d.
decisions:
  - what: Split step 8 into 8a (gate), 8b (deploy tooling, #38), 8c (prod pre-flight), 8d (hub-led cutover)
    why: ten prod writes across four repos were too much for one session, and most aren't this repo's to edit
    result: design doc v1.16 §6; three pending stubs
  - what: The gate sets the actor or nothing; RequireAdminActor stays the one 403
    why: one refusal path, already tested, and logs without header values
    result: six named negative and positive tests
  - what: The admin plug is chosen at compile time (:admin_actor_plug)
    why: a prod build must not be able to carry the dev stand-in
    result: the built admin router references AdminGate, never AdminStandIn
  - what: The admin SPA is built into the admin image (a Node stage), not rsynced
    why: §4.7 serves it from the admin Phoenix behind the gate
    result: /admin/* serves 200.html; /_app/* at the root (base path /)
lessons:
  - "Sobelow flags send_file and send_resp of a read file even for a fixed path; serving through Plug.Static avoids a global ignore"
  - "A Docker frontend build needs svelte-kit sync first; locally npm run check had hidden that"
artifacts:
  - lib/ehs_enforcement_web/plugs/admin_gate.ex
  - lib/ehs_enforcement_web/plugs/admin_spa.ex
  - lib/ehs_enforcement_web/router.ex
  - lib/ehs_enforcement_web/endpoint.ex
  - config/{dev,test,prod,runtime}.exs
  - Dockerfile, .dockerignore, .gitignore
  - scripts/deployment/test-container.sh, scripts/deployment/README.md
  - test/ehs_enforcement_web/plugs/{admin_gate,admin_spa}_test.exs
  - docs-dev/architecture/admin-production-split.md (v1.16), CLAUDE.md
enables:
  - 2026-12-01-admin-split-deploy-tooling
  - 2026-12-01-admin-split-preflight
  - 2026-12-01-admin-split-cutover
---

# Session: Admin Split Gate (CLOSED)

## Problem

Step 8 of the admin split (#18) is the prod cutover: ten prod writes, (a) to (j), across this repo, the stack, the hub and prod. It is split into four sessions: **8a** (this one: the admin gate and the admin image serving `build-admin`), 8b (deploy tooling and #38), 8c (prod pre-flight: dump, restore test, PITR, test scrape) and 8d (the cutover, hub-led). Today a prod admin image refuses every request: the stand-in is unset in prod and `admin_gate.ex` doesn't exist. Nothing serves `build-admin`.

**Aim:** the admin image builds an `Admin.Actor` from nginx's verified headers in prod (and only there), and serves the admin SPA, so 8d only has to wire the proxy.

Plan: `.claude/plans/admin-split-gate.md`, approved 2026-12-01.

## Todo

- ✅ Design: confirm the header contract and the 8a–8d split in the design doc (§4.6, §6)
- ✅ Build: `AdminGate` + compile-time plug choice + runtime env
- ✅ Build: the admin image serves `build-admin` (Dockerfile stage, endpoint)
- ✅ Test: the gate's negative tests, the router 403, the static fallback; both role runs
- ✅ Test: local image smoke (`build.sh --force-unreleased`, `test-container.sh`) — Jason's go
- ✅ Docs: design doc, CLAUDE.md, deployment README; stubs 8b, 8c, 8d
- ✅ Close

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

## Outcome

**Success.** Commits `7a543a5b` (the gate, the SPA, tests, docs) and `72369570` (the Docker sync fix); session docs `e7cf0b07`, `4e17eea0` and this close.

**Pass rule:**
1. **PASS:** the six named gate tests and the router 403 test; the log carries the reason only (no header value).
2. **PASS:** a test reads `config/prod.exs` (`AdminGate`); the built admin image's router references `Plugs.AdminGate` twice and `Plugs.AdminStandIn` zero times.
3. **PASS:** admin 1397 passed (11 new), tenant 96 passed (unchanged); format, credo, Sobelow, Dialyzer clean; the hooks passed on every commit.
4. **PASS:** with Jason's go, `build.sh --force-unreleased` (both roles) and `test-container.sh`: 15 of 15 checks, including the gate's 403 ×3 and 200 and the SPA at `/admin/releases`. The two images were removed afterwards (Jason's go).
5. **PASS:** the 8b, 8c and 8d stubs pass `session_index.py --check`.

**Findings:** 1, 4 and 5 fixed (5: a pre-existing deadlock flake that blocked the push); 2 noted (§4.7); 3 deferred to 8b.

**Docs:** `admin-production-split.md` v1.16 (§4.6 and §4.7 "As built", §6 row 8 split), CLAUDE.md (the actor in prod), `scripts/deployment/README.md` (the admin container's env). **Cross-service:** the nginx header contract (§4.6, v1.16) is for 8d's stack session and `ROUTING_ARCHITECTURE.md`.

**Knowledge:** deploy — enforcement's admin image needs `ADMIN_PROXY_TOKEN` (32+ bytes) and `ADMIN_GITHUB_LOGINS` at boot, and carries the admin SPA itself (no rsync of `build-admin`). app-access — enforcement's prod admin identity is oauth2-proxy's GitHub login, passed by nginx as `X-Auth-Request-User` with the shared `X-Admin-Proxy-Token`, checked by `Plugs.AdminGate`.

## Parking list

None.

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Minor | `plugs/admin_spa.ex` | Sobelow flagged the first two versions: `send_file` (Traversal.SendFile, low) and then `send_resp` of the read file (XSS.SendResp, medium). Both were false positives (a fixed path), but adding an ignore would hide real ones elsewhere | Fixed | The plug rewrites the path to `200.html` and lets `Plug.Static` serve it; Sobelow exits 0 with no new ignore |
| 2 | Note | `endpoint.ex`, the SvelteKit base path | The admin build's assets are at `/_app/*`, not under `/admin`, because its base path is `/`. So the admin endpoint serves `/_app` at the root, before the shared static files. `/` on the admin host stays `PageController :home` | Noted | §4.7 "As built" (v1.16). A redirect from `/` to `/admin` would be a route change: left for 8d if wanted |
| 3 | Note | `build-frontend.sh`, `deploy-frontend.sh` | They still build and could rsync `build-admin`, which is now in the admin image | Deferred | the 8b stub (`2026-12-01-admin-split-deploy-tooling`) |
| 4 | Minor | `Dockerfile` (`admin_spa`) | The first image build failed: `vite build` couldn't resolve `.svelte-kit/tsconfig.json`, which only `svelte-kit sync` creates (locally `npm run check` had made it) | Fixed | `svelte-kit sync` for both roles before `build:admin`; then `test-container.sh` passed all 15 checks, and the admin image's router references `AdminGate` and not `AdminStandIn` |
| 5 | Major | `test/` (four legislation-writing files) | At push, the pre-push admin run failed on a Postgres deadlock (40P01) in `LegislationMatcherTest`, which had also failed CI on `f1202a77` (docs only). Four async files create the same legislation rows under several unique indexes, in different orders, in open sandbox transactions. Not from 8a | Fixed (Jason's choice: fix, then push) | `legislation_matcher`, `tiered_matcher`, `tiered_matcher_integration` and `mca_prosecution_processor` tests are `async: false`, with the reason in a comment; 5 admin runs in a row pass (1397) |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
