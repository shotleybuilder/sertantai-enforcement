---
session: Admin Split Cutover
type: ops
status: closed
closed: 2026-12-06
outcome: success
plan: .claude/plans/admin-split-cutover-2.md   # second attempt, approved 2026-12-06; the first: .claude/plans/admin-split-cutover.md
opened: 2026-12-01
issue: "#18"
topics: [deploy, errors]
depends_on: [2026-12-01-admin-split-gate, 2026-12-01-admin-split-deploy-tooling, 2026-12-01-admin-split-preflight, 2026-12-02-release-streaming, 2026-12-02-hse-from-prod, 2026-12-03-hse-raw-load, 2026-12-04-drop-electric, 2026-12-04-legacy-notice-merge]
---

# Session: Admin Split Cutover (CLOSED)

## Resumed (2026-12-06): second attempt on 0.2.1

`2026-12-06-cutover-fixes` fixed every finding and shipped 0.2.1 (`2026-12-06-8d19c85`), rehearsed end to end. Re-plan approved 2026-12-06: `.claude/plans/admin-split-cutover-2.md`. Its todos:

- ✅ Run: data — dev dump (prod-copy), scp, prod dump, `restore.sh`, stack verify, `--pull`, `--backup-db`, `--pin`, `--migrate` — Jason's go (2026-12-06: dump 13 MB, 56,294 live notices, sha256 OK on prod; prod's prior state in `~/backups/sertantai_enforcement_prod-2026-12-06-pre8d2.dump`; `restore.sh` every post-check pass; stack verify pass; pinned `2026-12-06-8d19c85`; both migrate passes 0)
- ✅ Run: up — `--up`, `--up admin`, gate and JWKS checks, frontend 0.2.1 — Jason's go (2026-12-06 11:45: both healthy on 0.2.1; gate config loaded (token, 1 login, admin origin); admin log 0 JWKS and 0 Logger warnings; `/` signed out 302 to `/oauth2/start`, API 401, forged headers 302; tenant frontend 0.2.1 deployed, `/api/tables/cases` 401, crawlable OK)
- ✅ Run: publish — Jason's full release; parity; HSE batch; Companies House; the hub tile and `SERVICE_ORIGINS` — Jason's go (2026-12-06: the first release published 11:55, approved `auto` (all seven checks pass, so no person approves); public = workbench live in all six tables (agencies 16, offenders 33,657, legislation 2,454, cases 7,405, notices 56,294, offences 1,223); HSE `RawLoader.run` `{:ok, …}`, 0 lines (the copied cursor is at the store's end, 6,071/6,071); Companies House reachable (keyless 401), **no key on prod or dev**: Jason sets it with `--set-env` (pending); the hub tile and `SERVICE_ORIGINS` done by stack (stack 3672965; Jason routed them; the origin needed no change; rollback is stack's))
- ✅ Smoke-test: the pass rule (the re-plan's, 9 lines) (2026-12-06: lines 1–8 PASS. 1 data: restore's post-checks, stack verify, migrate 0/0. 2 versions: both healthy on 0.2.1, `--smoke` pass. 3 gate: signed out 302, forged headers 302, the API 401; Jason lands on `/admin/releases`. 4 release: as above. 5 tenant: signed out 401; Jason through the hub tile: cases, notices, offenders and legislation 200; an F5 on cases 304. 6 crawlable pass. 7 GlitchTip: ENFORCEMENT-BACKEND-1 (tenant), -2 (admin), ENFORCEMENT-FRONTEND-1. 8 HSE `{:ok, …}`. Line 9 is the close)
- ✅ Close: docs, memory, #18 (Jason's go), stack's rollback-window notice (2026-12-06; the rollback-window notice is Jason's call: Finding 13)

The first attempt's todos below stay as its record.

## Suspended (2026-12-06): first prod attempt stopped as failed

Jason, 2026-12-06: dev and prod stay in sync, so the data isn't fixed on the prod side. This attempt stops at Publish. A new session fixes Findings 1–3 and 5–9 and tests in dev, then this session resumes for a second prod run (re-plan on resume: the data stage is redone from a fresh dev dump).

**Where it stopped:** the first full release (101,629 items) drafted on prod; checks blocked on `duplicates` (Finding 9). Nothing is published: prod `public` is empty.

**Prod state at suspend:**
- `sertantai_enforcement_prod` restored from the 12-06 dev dump (56,294 live notices), the copied release history cleared (Finding 8), one open draft release;
- both containers up on `2026-12-04-7c8524e` (0.2.0), with `ENFORCEMENT_ROLE` set by stack's compose (stack 3cdd59b; Finding 7 stop-gap); the admin's `SECRET_KEY_BASE` rotated by stack;
- stack's gate live (oauth2-proxy, the admin vhost; stack 66e18e1 scope fix); the tenant frontend deployed (rollback tar `~/backups/enforcement-frontend-2026-12-06-pre8d.tgz`);
- rollback material on prod: `~/backups/{sertantai,ehs}_enforcement_prod-2026-12-06-pre8d.dump`, `sertantai_enforcement_prod-2026-12-06{,-1}.dump`, `.env.bak-2026-12-0{4,6}*`;
- the hub tile and `SERVICE_ORIGINS` untouched; stack keeps the old `.env` names until told the rollback window is past.

## Re-plan (2026-12-04)

Re-planned after `2026-12-04-drop-electric` (plan: `~/.claude/plans/greedy-wobbling-yao.md`). It overrides the sections below where they differ.

- **Gate status (2026-12-04):** PITR is clear: stack#10 closed, v0.1.9, with WAL archiving to the Storage Box, a passed prod restore drill and stack's `docs/infrastructure/pitr.md`. The legacy merge is done. **Still open: stack#13.**
- **New gate (2026-12-04, stack 8d Finding 6):** prod Docker runs with `"iptables": false`, and ufw forwards only `172.18.0.0/16`, so the staged `enforcement_egress` bridge would get no internet. oauth2-proxy would fail to reach GitHub, and the admin couldn't reach the regulators, Companies House or AI. Stack is giving the network a fixed subnet with ufw masquerade and route rules (Jason's sudo) and will prove egress on prod before the cutover. Stack's 8d is suspended until then and will be re-planned. Nothing changes on our side; the day waits for it.
  - **Cleared (2026-12-05, stack v0.1.11):** egress is live on prod (`enforcement_egress` fixed at 172.30.1.0/24, `br-enf-egress`; TCP 80/443 out only). Stack's probe confirmed DNS, github.com, api.github.com and errors.sertantai.com, and confirmed the host, the metadata IP, port 22, other bridges and new inbound connections are blocked. Stack's branch `enforcement-8d` is rebased to `9684949`. Every gate is clear; the day is Jason's.
- **The LUKS store** (stack#14, 2026-12-04): Docker's data and `~/backups` are now in an encrypted store. The rollback dumps keep their paths (a bind mount, checksum-verified). After any reboot the fleet stays down until Jason unlocks the store, so the cutover can't count on an unattended restart.
- **Gates:** nothing writes to prod until stack#10 (PITR) and stack#13 (the HSE raw store's read-only mount) are closed, and `2026-12-04-legacy-notice-merge` is done. Jason, 2026-12-04: wait for PITR. Stack's real-IP work is done (2026-12-04), so it no longer blocks.
- **Prod's data comes from dev's `workbench`**, after the legacy-notice merge (Jason, 2026-12-04). This replaces (e)'s schema move:
  1. In dev: `pg_dump -Fc` of the `workbench` and `app` schemas, with no `public` and no `oban_jobs` rows.
  2. On prod `sertantai_enforcement_prod`, in order:
     - a fresh dump;
     - `01-roles.sql` with the prod passwords;
     - clear its leftovers (only Oban and migrations, per 8c) and `DROP PUBLICATION IF EXISTS electric_publication_default` (stack deferred the drop to us, 2026-12-04; `02-move.sql`, which drops it otherwise, isn't run);
     - `pg_restore`;
     - `--migrate` (both passes; `public` is built fresh);
     - `03-publish.sql`;
     - (f) the first full release.
  3. `02-move.sql` and `04-copy-dev.sql` are not run.
- **The legacy merge is done** (2026-12-04, `2026-12-04-legacy-notice-merge`): dev's `workbench` has 55,242 live notices, up 7,181 (3,548 HSE and 3,633 EA). After the cutover, check that prod has the same count. The 657 EA conflicts keep dev's version (`.claude/reviews/2026-12-04-legacy-ea-conflicts.tsv`).
- **Electric is gone.** Every Electric item below is void: `/electric/`, `ELECTRIC_SECRET`, `ELECTRIC_URL` and `--electric-restart`. Stack drops prod's empty `electric_publication_default`, and has been told about gzip for `application/json` and `ROUTING_ARCHITECTURE` (`/api/tables/:table`, `/api/notices`).
- **Stack's isolation (2026-12-04):** the admin is on three networks of its own: `enforcement_admin_net` (internal: nginx, oauth2-proxy, admin), `enforcement_egress`, and `enforcement_db_net` (internal: postgres, admin; auth is left off). It has its own `SERTANTAI_ENFORCEMENT_ADMIN_SECRET_KEY_BASE`, which I set with `--set-env` along with the tenant's. Jason sets the DB passwords and the three OAuth2 values. Stack's step 2 recreates postgres, auth and nginx once (about a minute's blip) before the restore. `/live/` leaves the tenant vhost.
- **Stack staged (2026-12-04):** branch `enforcement-8d` pushed at `0844b68`, not merged. The DNS record, the GitHub OAuth app and the cert (to 2027-03-04) are done; Jason's five `.env` values are set; a baseline is in `~/enforcement-8d-baseline/` on the server.
  - **Mine, by `--set-env`:** `SERTANTAI_ENFORCEMENT_ADMIN_SECRET_KEY_BASE` (hex), `SERTANTAI_ENFORCEMENT_ADMIN_PROXY_TOKEN` (`openssl rand -hex 32`, exactly 64 hex characters, which stack's gate script checks) and `SERTANTAI_ENFORCEMENT_ADMIN_GITHUB_LOGINS`. The existing `SERTANTAI_ENFORCEMENT_SECRET_KEY_BASE` stays as it is; `_SENTRY_DSN` is replaced with the hub's new DSN.
  - **Stack's step 2, before my step 3:**
    1. `enforcement-roles.sh create`;
    2. merge the branch and pull;
    3. `enforcement-admin-gate.sh write` and `check`;
    4. a dry run (only postgres and nginx pending);
    5. recreate postgres, then nginx (a fleet blip of about a minute);
    6. a re-check against the baseline.

    After my recreate, stack runs `enforcement-roles.sh verify`.
  - **Stack's step 4, after my `--up` and `--up admin`:** oauth2-proxy up, the vhost enabled, `nginx -t` and a reload, then the smoke, including Jason's GitHub sign-in.
- **The compose passes `SERTANTAI_AUTH_URL`**, which the image reads, not `SERTANTAI_AUTH_JWKS_URL`. The public JWKS URL 404s by design (stack#2).
- **Rollback:** restore the fresh prod dump. The legacy `ehs_enforcement_prod` stays untouched until the merged notices are verified in prod, plus a grace period. Then stack drops it, along with `baserow_readonly`.

## Problem

Split step 8d (#18, `admin-production-split.md` §6 row 8, items (d)–(i) and the rest of (j)): the prod cutover, across this repo, the stack, the hub and prod. Led from the hub with `/sertantai:multi-repo-deploy`; this repo's part is the build, smoke, push and the prod DB steps. Every write is Jason's go. Rollback: redeploy the previous single image and restore dump (a) from 8c.

**The nginx contract from 8a** (§4.6 "As built", v1.16): on `admin.enforcement.sertantai.com`, `auth_request` to oauth2-proxy on every location (`/oauth2/*` included; `proxy_buffering off` for the SSE stream); clear the client's `X-Auth-Request-User`, `X-Auth-Request-Email` and `X-Admin-Proxy-Token`; set `X-Auth-Request-User` from `$upstream_http_x_auth_request_user` and `X-Admin-Proxy-Token` to the shared secret (`ADMIN_PROXY_TOKEN` in the admin container, with `ADMIN_GITHUB_LOGINS`). The admin container publishes no host port and sits on an `internal: true` network with nginx and oauth2-proxy. The stack's `ROUTING_ARCHITECTURE.md` records it.

**From 8b** (session `2026-12-01-admin-split-deploy-tooling`, design doc §6 row 8 v1.17):
- **The run order** is the deployment README's "A release to prod": `--pull`, `--backup-db`, `--pin`, `--migrate`, `--up`, `--up admin`, `deploy-frontend.sh`, `--smoke` (the master's second backend since 8c). A prod `--pin` needs both dev containers on the tag first (`deploy-dev.sh <tag>`; stack#9's services).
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

**From 8c** (session `2026-12-01-admin-split-preflight`, design doc §6 row 8 v1.18):
- **Prod's data is in the legacy `ehs_enforcement_prod`** (8.7 GB; served by the still-running `ehs_enforcement_app`). `sertantai_enforcement_prod`, which the new app and `deploy-prod.conf` name, has no data. Before (e), decide prod's data source and the legacy app's fate. The schema move assumes the data is in the DB it moves.
- **The dumps** (taken 2026-12-02, restore-tested, every count matched) are in `~/backups/` on the server and `~/backups/sertantai-enforcement/` here:
  - `ehs_enforcement_prod-2026-12-02.dump` (sha256 `19c1a343…b194`);
  - `sertantai_enforcement_prod-2026-12-02.dump` (`2b419e36…5c4d`).

  Take a fresh `--backup-db` (and a legacy dump) at the cutover itself.
- **Legacy vs dev** (`.claude/reviews/2026-12-02-legacy-vs-dev-diff.md`): dev holds every legacy case, but lacks 3,548 real HSE notices (2019 to Sep 2025; hse-pull's catch-up covers only from 2024-11) and 3,633 EA notices (mostly 1998-2015), and 657 EA notices conflict. Don't carry the 3,333 EA notices filed under HSE, or `oban_jobs`. So 8d's data source is likely dev plus those legacy notices; keep `ehs_enforcement_prod` until they're moved (stack asked to retire it, 2026-12-03).
- **The legacy app is stopped; its DB is kept** (stack, 2026-12-03): `ehs_enforcement_app` exited and stays down; a full dump is in the stack's restic org repo (snapshot `096f31f3`, tag `final:ehs_enforcement_prod`), and a copy of the 2026-12-02 dump is on the NAS (`sertantai-enforcement-backups/`, sha256 checked). Stack drops the DB only after 8d has moved and verified the notices, plus a grace period.
- **The legacy DB has a reader:** Jason's Baserow has three PostgreSQL data syncs (cases, offenders, notices) reading it as `baserow_readonly` (last run 2025-10-24). Jason (2026-12-03): not needed; they can break. Tell stack it may drop `baserow_readonly` with the DB.
- **PITR is stack#10.** The admin image doesn't write in prod until it's closed.
- **HSE refuses the VPS** (403 from Azure Front Door, over IPv4 and IPv6; 200 from a home connection). Prod can't scrape HSE. The route (design doc v1.19): `tools/hse-pull` on the PC stores HSE's raw JSON (session `2026-12-02-hse-raw-pull`); 8d rsyncs the store to the VPS and mounts it read-only into the admin container (a stack change), and the admin's loader parses it into `workbench` (session `2026-12-02-hse-from-prod`). The other eight regulators answer the VPS.
  - **The transfer is built** (2026-12-02, `hse-from-prod`, design doc v1.20). `hse-pull push` rsyncs to `/home/jason/sertantai-data/enforcement/hse-raw/` on the VPS, through a key restricted with `rrsync -wo -no-del`, and the first push is verified. For 8d: the stack's read-only mount into `sertantai-enforcement-admin` and `HSE_RAW_STORE` (stack#13), and the loader (`2026-12-03-hse-raw-load`).

## Todo

Plan: `.claude/plans/admin-split-cutover.md`, approved 2026-12-04. Its run sheet, rollback table and data path replace the Re-plan's path above: drop and recreate `sertantai_enforcement_prod`, then restore a whole-DB dev dump; `02-move.sql` and `03-publish.sql` are not run.

- ✅ Prepare: GlitchTip (hub), DSN committed, upload token, stack#13 and the staged block confirmed, the env keys, `--check-only` (2026-12-04: frontend DSN `03b80342`; prod `.env` got the admin key base, the proxy token, the logins and the backend DSN, each backed up `.env.bak-2026-12-04-env{,-1,-2,-3}`; `--check-only` green)
- ✅ Run: `release.sh 0.2.0`, push, CI; `build.sh`, `test-container.sh`, `deploy-dev.sh`, `push.sh` — Jason's go (2026-12-04: `v0.2.0` at `7c8524ec`, CI green; tag **`2026-12-04-7c8524e`**, the first build died on a transient DNS failure, the retry passed; smoke and every gate case passed; dev healthy on the tag, 0 migrations; pushed to GHCR, tag sent to stack)
- ✅ Run: prod data: roles (stack), the dev dump, the prod dumps, recreate and restore, post-checks, `--pull`, `--backup-db`, `--pin`, `--migrate` — Jason's go (2026-12-06: dev dump sha256 `b6100d00…`, pubmig `98c1a5af…`; prod pre-8d dumps of both DBs in `~/backups/*-2026-12-06-pre8d.dump`; recreated and restored; workbench row counts equal dev's except `oban_jobs` (excluded); 56,294 live notices; public 22 tables, only `schema_migrations` (77); extensions in `extensions`; tenant privileges true; stack's roles verify passed; pinned `2026-12-04-7c8524e`; both migrate passes already up)
- ✅ Run: `--up`, `--up admin`, nginx and oauth2-proxy (stack), `deploy-frontend.sh` (live site tarred first) — Jason's go (2026-12-06: both healthy on 0.2.0 at 09:39; stack's gate live at 09:40:46, every unauthenticated or forged request gets 302, admin reaches api.github.com; live site tarred to `~/backups/enforcement-frontend-2026-12-06-pre8d.tgz`, then deployed; `/api/tables/cases` 401 signed out; check-crawlable OK)
- ⏸️ Run: the first full release; one HSE batch; the Companies House check and Jason's key decision; the hub tile and `SERVICE_ORIGINS` — Jason's go
- ⏸️ Smoke-test: the pass rule
- ⏸️ Close: docs (§6 row 8; CHANGELOG 0.2.0, dated by `release.sh`; CLAUDE.md's "wired in 8d" lines; the memory `prod-intentionally-down.md` updated or removed), closes #18

## Pass rule (fixed)

The plan's 8 rules: data parity (the notices count equals the dump's, expected 55,242); versions 0.2.0; the tenant (401 without a session; 200 and 304 with one); the admin gate (a redirect without a session, and a forged header still redirects); `check-crawlable.sh`; GlitchTip events; one HSE batch; the close.

**The stop:** a count or post-check differs; `pg_restore`, `--migrate` or Publish fails; a container is unhealthy for more than 5 minutes; the gate leaks; a code change is needed; or the window passes 3 hours.

## Parking list

Cleared at close (2026-12-06): the HSE note is Finding 14, the hub#51 recopy a pending session (`2026-12-06-hub51-recopy`).

- The note to HSE asking to allow the VPS (drafted in `.claude/reviews/2026-12-02-hse-vps-review.md`; carried from `2026-12-03-hse-raw-load`): Jason sends it.
- After 8d, recopy `lib.sh` and `deploy-prod.sh` from the hub masters (hub#51, `3e898e5`: a generic extra-images list; our confs work unchanged). Until then the drift check flags them.

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Minor | `application.ex:38` | `JwksClient` starts in the admin role too, and fetches JWKS that only the tenant uses. Stack keeps auth off the admin's networks, so the admin will log "JWKS fetch failed" every retry | Parked: start it only in the tenant role (after 8d) | ✅ 0.2.1 (`2026-12-06-cutover-fixes`) |
| 2 | Minor | admin pipeline | `RequireOrigin` is tenant-only. Stack's admin vhost refuses unsafe methods from other origins (403), which covers it in prod | Parked: add it to the admin pipeline (after 8d) | ✅ 0.2.1 (`2026-12-06-cutover-fixes`) |
| 3 | Minor | admin SPA | oauth2-proxy answers `/api/*` with a plain 401 when the 12h cookie expires; the SPA doesn't redirect to `/oauth2/start` | Parked: handle 401 by navigating to `/oauth2/start?rd=…` (after 8d); meanwhile a reload signs in again | ✅ 0.2.1 (`2026-12-06-cutover-fixes`) |
| 4 | Info | dev dump | 56,294 live notices, not the plan's 55,242: the dev admin's scheduled scrapes added 1,052 between 12-04 20:00 and 12-06 04:00. Pass rule 1 ties to the dump's count | Accepted: prod checked against the dump | — |
| 5 | Minor | `--migrate` and `deploy-dev.sh` output | A Logger warning, "add `{:logger_backends, …}`… `LoggerBackends.add(CustomBackend)`", prints on every release command, so some code uses the removed Logger backends API | Parked: find the caller (after 8d) | ✅ 0.2.1 (`2026-12-06-cutover-fixes`) |
| 6 | Minor | admin `/`, `/home` | After GitHub sign-in the admin lands on the stock Phoenix home page with the consent modal; the app is under `/admin/…` | #45; workaround: open `/admin/releases` | ✅ 0.2.1 (`2026-12-06-cutover-fixes`) |
| 7 | Major | `Dockerfile` runner stage, `runtime.exs:166` | The admin image has no `ENFORCEMENT_ROLE` at runtime, so the gate's token and logins never load in prod: every admin API call is 403 `no_token_configured`. Dev's compose and `test-container.sh` set it, which hid it | Stop-gap: stack adds `ENFORCEMENT_ROLE` to the prod compose (Jason, 2026-12-06). Permanent fix: #46 (0.2.1) | ✅ 0.2.1 (`2026-12-06-cutover-fixes`) |
| 8 | Major | the plan's dev dump | The dump carried dev's release history (`workbench.releases` 4 incl. one published 30/11, `release_items` 368,895). A draft takes only rows changed since the newest published watermark, so prod's first release would have published only post-30/11 changes into an empty `public`. Plan miss: the dump excluded Oban's data but not the release tables | Fixed (Jason's go, 2026-12-06): `--backup-db` (`sertantai_enforcement_prod-2026-12-06-1.dump`), then `TRUNCATE workbench.release_items, release_holds, releases` on prod; all 0. Lesson for any future copy: exclude `workbench.release*` data | ✅ |
| 9 | Major | offenders, the release `duplicates` check | Dev's 12-05 04:20 HSE scrape created a same-name twin of an existing FRA offender (normalised "limited" vs "ltd", #37); the first release's `duplicates` check blocks. No admin merge UI; `sync_and_merge_duplicates` exists | Jason: fix in dev, not prod; this session suspended; a new session fixes the findings | ✅ 0.2.1 (`2026-12-06-cutover-fixes`) |
| 11 | Minor | the re-plan's Companies House step | The run sheet named no `.env` key; I gave Jason `--set-env COMPANIES_HOUSE_API_KEY`, but stack's compose (line 280) reads `SERTANTAI_ENFORCEMENT_COMPANIES_HOUSE_API_KEY`, so the admin still saw an empty key (length 0) | Stack renames the line in place and recreates the admin (asked 2026-12-06, Jason's go); then the key check (200) | ✅ 2026-12-06 12:29: stack renamed it (backup `.env.bak-20261206T122847Z`) and recreated the admin; key length 36, Companies House 200 |
| 12 | Info | HSE batch | `RawLoader.run` `{:ok, …}` with 0 lines: the copied cursor is at prod's store's end (6,071/6,071), so the first real load is the next HSE pull | Accepted | — |
| 13 | Info | stack's rollback window | Stack keeps the old `.env` names and its `ENFORCEMENT_ROLE` compose lines until told the window is past | Jason's call; suggested after a release built on a real HSE load publishes cleanly | ✅ Jason called it past at close; stack told |
| 14 | Info | HSE blocks the VPS | The note asking HSE to allow the VPS (`.claude/reviews/2026-12-02-hse-vps-review.md`) | Not needed for now (Jason, 2026-12-06): HSE data reaches prod through the local pull (`tools/hse-pull`) and the raw store's rsync; the drafted note stays parked | ⏸️ parked |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| 2026-12-04 | reviewer (local) | Fable | the 8d plan, standard `plan` | 78k | 4 blockers, 5 majors, 1 nit, all fixed in the plan (its triage table) |

## Outcome

**Success** on the second attempt (2026-12-06). Prod enforcement is live: 0.2.1 (tag `2026-12-06-8d19c85`), tenant and admin behind stack's gate, its data a fresh copy of dev, and the first full release published. The first attempt (0.2.0) stopped at Publish; `2026-12-06-cutover-fixes` fixed its findings and rehearsed the run.

| Pass rule (re-plan) | Result |
|---|---|
| 1. Data | PASS: `restore.sh` post-checks (counts = the dump; no release history; public 22 tables); stack verify; migrate 0/0 |
| 2. Versions | PASS: both healthy, `/health` 0.2.1, `--smoke` |
| 3. Admin gate | PASS: signed out 302 to sign-in, forged headers 302, API 401; Jason lands on `/admin/releases` |
| 4. Release | PASS: published (approved `auto`, all seven checks pass); public = workbench live in all six tables |
| 5. Tenant | PASS: signed out 401; through the hub tile cases, notices, offenders, legislation 200; F5 on cases 304 |
| 6. Public site | PASS: `check-crawlable.sh` |
| 7. Errors | PASS: ENFORCEMENT-BACKEND-1, -2 and ENFORCEMENT-FRONTEND-1 in GlitchTip |
| 8. HSE | PASS: `{:ok, …}` (0 lines, Finding 12) |
| 9. Close | PASS: docs below, index clean, tree clean; #18 on Jason's go |

- Open after close: none. Finding 14 (the HSE note) is parked, since HSE data reaches prod through the local pull. 11 fixed (Companies House 200); 13: Jason called the window past, stack told.
- Docs: `admin-production-split.md` v1.24 (§6 row 8: 8d done); CLAUDE.md (the gate is live); `.claude/session-profile.md` (prod is live); the memory `prod-intentionally-down` rewritten as `prod-live`.
- Changelog: none: no code changed this session; 0.2.1's entries cover the release.
- Checks: not re-run, as no code changed (0.2.1 passed every check and the rehearsal in `2026-12-06-cutover-fixes`).
- Cross-repo: stack (gate, compose, the hub tile via `VITE_COMING_SOON_SERVICES`, stack 3672965; the key rename), the hub (none needed: `SERVICE_ORIGINS` already had enforcement), SIF (told at each stage).
