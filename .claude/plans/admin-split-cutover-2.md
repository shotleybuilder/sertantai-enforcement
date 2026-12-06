# Plan: 8d — Admin Split Cutover, second attempt (0.2.1)

**Type:** `ops` · **Session:** `2026-12-01-admin-split-cutover` (suspended → active) · **Issue:** #18 (closes it)
**Aim:** cut prod over to 0.2.1 from a fresh dev copy, publish the first full release, and close 8d.
**Version:** none (no `.claude/versions/`). Release **0.2.1**, tag `2026-12-06-8d19c85`.

## Context

The first attempt (2026-12-06 morning) stopped at Publish. `2026-12-06-cutover-fixes` fixed every finding in dev and shipped 0.2.1:
- the images carry their role (#46); `/` lands on `/admin/releases` (#45); the admin SPA reaches its API in prod (finding 10); `adminFetch`, admin `RequireOrigin`, tenant-only JWKS, no Logger warning;
- `scripts/maintenance/prod-copy/{dump,restore}.sh`: the dump leaves out `workbench.release*` (finding 8); restore runs every post-check;
- dev's offenders re-normalised (#37): 0 same-name groups;
- `rehearse-cutover.sh` passed on the tag: restore, boot as prod, a full release (101,629 items), every check pass, published, parity.

**Prod now (unchanged since the suspend):** both enforcement containers stopped; `sertantai_enforcement_prod` holds the first attempt's restore and an open draft; stack's roles, egress, gate (oauth2-proxy, admin vhost, scope fix 66e18e1), `ENFORCEMENT_ROLE` compose lines (now redundant, harmless) and rotated admin key base stay; the tenant frontend is 0.2.0's build; the hub tile and `SERVICE_ORIGINS` untouched. Rollback material from the first attempt is in prod `~/backups`.

## Run sheet (each write is Jason's go; message SIF before B and C, stack before data and Up)

### 1. Data (B)
1. Tell stack and SIF. Stop the dev enforcement containers, `prod-copy/dump.sh ~/backups/sertantai-enforcement/8d-2`, restart them.
2. `scp` the dir to prod `~/backups/enforcement-8d-2/`.
3. On prod: a fresh `pg_dump` of `sertantai_enforcement_prod` (the first attempt's state) into `~/backups/`; the legacy DB already has `…-2026-12-06-pre8d.dump` (untouched since).
4. On prod: `restore.sh ~/backups/enforcement-8d-2` (drop, create, CONNECT grants, restore, every post-check including no release history).
5. Stack: `enforcement-roles.sh verify`.
6. `deploy-prod.sh --pull 2026-12-06-8d19c85`, `--backup-db`, `--pin 2026-12-06-8d19c85`, `--migrate` (both passes already up).

### 2. Up (C)
1. `deploy-prod.sh --up`, `--up admin`; both healthy on 0.2.1.
2. Checks: the gate config loaded (rpc: token present, 1 login); the admin has no JWKS client; `https://admin.enforcement.sertantai.com/` without a session 302 to sign-in.
3. Tell SIF; `build-frontend.sh` + `deploy-frontend.sh` (0.2.1's tenant build; the live 0.2.0 build is the rollback, tar `~/backups/enforcement-frontend-2026-12-06-pre8d.tgz` already holds the pre-8d one).
4. Jason signs in: lands on `/admin/releases`, history empty.

### 3. Publish
1. Jason: Draft (expect items = the six tables' rows, about 101.6k), Run checks (all pass), Approve, Publish.
2. Parity: `public` live counts = `workbench` live counts in all six tables.
3. One HSE batch from the raw store (rpc `RawLoader.run`, `max_lines: 200`), `{:ok, …}`.
4. Companies House: keyless `curl` from the admin container gives 401 (reachable); Jason decides the key.
5. Tell SIF (D); the hub gates the tile and adds `https://enforcement.sertantai.com` to prod `SERVICE_ORIGINS`.

### 4. Smoke, then close

## Pass rule (fixed)

1. **Data:** `restore.sh`'s post-checks pass (row counts = the dump's; no release history; public 22 tables); stack's verify passes; both migrate passes already up.
2. **Versions:** both containers healthy, `/health` 0.2.1; `deploy-prod.sh --smoke` passes.
3. **Admin gate:** no session → 302 to sign-in; forged `X-Auth-Request-User`/`X-Admin-Proxy-Token` → still 302; Jason lands on `/admin/releases` and the admin pages load (agencies 16).
4. **Release:** a full draft, every check pass, published; public = workbench live counts in all six tables.
5. **Tenant:** `/api/tables/cases` signed out 401; Jason, signed in through the hub, sees cases and notices load (200, a reload 304).
6. **Public site:** `frontend/scripts/check-crawlable.sh` passes.
7. **Errors:** a backend event from each container and a frontend event show in GlitchTip.
8. **HSE:** the batch returns `{:ok, …}`.
9. **Close:** docs (§6 row 8, CLAUDE.md "wired in 8d", the memory `prod-intentionally-down.md`), the hooks and index pass, `git status` clean, #18 closed (Jason's go); stack told when the rollback window is past.

**The stop:** back to Jason with the stage's rollback if any post-check or count differs; restore, migrate or Publish fails; a check other than pass; a container unhealthy over 5 minutes; the gate lets a request through; anything needs a code change; 3 hours pass.

## Rollback, per stage

| After | Do |
|---|---|
| 1 (data) | Nothing is live. Leave it, or restore the step-3 dump |
| 2 (up) | stop both containers (back to intentionally down); redeploy the 0.2.0 frontend or untar the pre-8d one |
| 3 (published) | as 2, plus the hub ungates the tile and reverts `SERVICE_ORIGINS` |

## Todos

- ⬜ Run: data — dev dump (prod-copy), scp, prod dump, `restore.sh`, stack verify, `--pull`, `--backup-db`, `--pin`, `--migrate` — Jason's go
- ⬜ Run: up — `--up`, `--up admin`, gate and JWKS checks, frontend 0.2.1 — Jason's go
- ⬜ Run: publish — Jason's full release; parity; HSE batch; Companies House; the hub tile and `SERVICE_ORIGINS` — Jason's go
- ⬜ Smoke-test: the pass rule
- ⬜ Close: docs, memory, #18 (Jason's go), stack's rollback-window notice

## Scope

- **In:** `scripts/maintenance/prod-copy/`, `scripts/deployment/`, the session doc and the close docs.
- **Out:** code changes (the stop); stack, the hub and auth (peer messages only); the legacy DB.
- **Image roles:** both. **Cross-service:** stack (verify, its gate stays), the hub (tile, `SERVICE_ORIGINS`), SIF (notices only).

## Agents

`sertantai:summariser` for long output only.

## Time box

One sitting, at most 3 hours, from Jason's go on step 1.
