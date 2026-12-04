# Plan: 8d — Admin Split Cutover (resume)

**Type:** `ops` · **Session:** `2026-12-01-admin-split-cutover` (pending, resumed as active) · **Issue:** #18 (this closes it)
**Aim:** run the cutover to prod:
- release 0.2.0;
- deploy the tenant and admin images behind the gate, with prod's data restored from dev;
- publish the first release.

**Version:** none (no `.claude/versions/`; briefs #42 and #43 not taken). The cutover is released as **0.2.0** (Jason, 2026-12-04).
**GlitchTip:** no enforcement project yet. It's set up in Prepare.

## Context

Steps 8a to 8c and every prerequisite are done:
- the gate, the deploy tooling and the preflight;
- #38;
- the HSE raw route;
- Electric is gone;
- the legacy-notice merge: dev's `workbench` has 55,242 live notices.

PITR is live (stack#10, v0.1.9) and the encrypted store is in (stack#14). The one open gate is **stack#13**, the read-only mount of the HSE raw store on the prod admin service. Stack is building it, with the staged 8d compose block, from my brief of 2026-12-04.

**The data path changed after the review** (2026-12-04, below). Prod's `sertantai_enforcement_prod` holds nothing of value: 30 empty tables, 614 Oban rows, 66 migrations and an empty publication, all in the 8c dump. So it's **dropped and recreated**, then restored from **a dump of the whole dev database**:
- every schema's structure, including `extensions` with its four extensions, the schema owners and the grants;
- `public` empty, except `schema_migrations`;
- `app` empty;
- no `oban_jobs` rows.

So `02-move.sql` and `03-publish.sql` aren't needed, and neither is "clearing leftovers". Checked on dev: the schemas `workbench`, `public` and `app` are owned by `enforcement_admin`, `extensions` by `postgres`, and the four extensions are in `extensions`. The grants name only `enforcement_admin`, `enforcement_tenant` and `postgres`; there are no default ACLs.

## Run sheet (every step that writes is Jason's go; led from the hub with `/sertantai:multi-repo-deploy`)

### 1. Prepare (no prod writes)
1. The hub runs `glitchtip.sh setup enforcement`. I put its frontend DSN in `frontend/.env.production` (`VITE_SENTRY_DSN`) and **commit it by path**. Check that the source-map upload token exists (`build-frontend.sh` dies without it).
2. Stack confirms stack#13 and the staged block (compose, nginx vhost, oauth2-proxy, DNS, OAuth app), with nothing started.
3. **The prod env keys.** Each is set before step 4, and never printed:

   | Key | Set by |
   |---|---|
   | `SERTANTAI_ENFORCEMENT_SECRET_KEY_BASE` (`mix phx.gen.secret`) | me, `deploy-prod.sh --set-env` |
   | `SERTANTAI_ENFORCEMENT_ADMIN_PROXY_TOKEN` (32 bytes or more; nginx sends the same value) | me, `--set-env` |
   | `SERTANTAI_ENFORCEMENT_ADMIN_GITHUB_LOGINS` | me, `--set-env` |
   | `SERTANTAI_ENFORCEMENT_SENTRY_DSN` (the backend DSN) | me, `--set-env` |
   | The two `DATABASE_URL`s, with the role passwords | stack (it holds the passwords) |
   | The compose literals: `PHX_HOST`, `PORT`, `PHX_SERVER`, `SERTANTAI_AUTH_URL`, `FRONTEND_URL`, `HSE_RAW_STORE`, `SENTRY_ENVIRONMENT` | stack |
   | Removing `GITHUB_*`, `TOKEN_SIGNING_SECRET`, `SERTANTAI_AUTH_JWKS_URL` and `ELECTRIC_*` | stack |
   | `COMPANIES_HOUSE_API_KEY` | **open: Jason decides at step 5**, from the reachability check |

4. `deploy-prod.sh --check-only`, read-only.

### 2. Release and images
1. `release.sh 0.2.0` (needs a clean tree, so step 1.1 is committed first). Push (**Jason's go**), then CI green.
2. `build.sh`, then `test-container.sh <tag>`.
3. `deploy-dev.sh <tag>` (**Jason's go**; it dumps dev and migrates, and is a no-op on migrations). A prod `--pin` needs both dev containers on the tag, healthy.
4. `push.sh <tag>` (**Jason's go**), then send the tag to stack.

### 3. Prod data (**Jason's go**)
1. **Stack:** roles from `01-roles.sql` (`enforcement_admin`, `enforcement_tenant`; it sets their `search_path`s), with passwords it generates into the `.env` `DATABASE_URL`s. **Stack does not grant CONNECT**: the database is recreated in step 3, so I grant it there.
2. **Dev dump.** Stop the dev writers (`docker stop` of the dev enforcement admin and tenant containers; no local Phoenix running). Then, as `postgres`:
   ```
   pg_dump -Fc -d sertantai_enforcement_dev -f enf-8d.dump \
     --exclude-table-data='public.*' --exclude-table-data='app.*' \
     --exclude-table-data='workbench.oban_jobs' --exclude-table-data='workbench.oban_peers'
   ```
   `public.schema_migrations` must keep its rows, or `--migrate` would re-run every public migration. Its rows are added back by a second, data-only dump: `pg_dump -Fc -a -t public.schema_migrations -f enf-8d-pubmig.dump`.

   Record `rowcounts.sql` for `workbench`, and the sha256 of both files. Restart the dev containers.
3. **Prod, as `postgres`** (`docker exec` into `shared_postgres`), after copying both dumps to the server by scp, with the sha256 checked there:
   - fresh dumps of `sertantai_enforcement_prod` and `ehs_enforcement_prod`, with sha256, into `~/backups/`;
   - `DROP DATABASE sertantai_enforcement_prod;` then `CREATE DATABASE sertantai_enforcement_prod TEMPLATE template0;`, `REVOKE CONNECT … FROM PUBLIC;`, `GRANT CONNECT … TO enforcement_admin, enforcement_tenant;`. This takes the empty publication and every leftover with it;
   - `pg_restore --exit-on-error --single-transaction -d sertantai_enforcement_prod enf-8d.dump`, then `pg_restore --exit-on-error -a -d sertantai_enforcement_prod enf-8d-pubmig.dump`.
4. **Post-checks:**
   - `rowcounts.sql` for `workbench` equals dev's;
   - `public` has 22 tables, all empty except `schema_migrations`;
   - the extensions are in `extensions`;
   - `has_schema_privilege('enforcement_tenant','extensions','USAGE')` is true;
   - `has_table_privilege('enforcement_tenant','public.cases','SELECT')` is true.
5. `deploy-prod.sh --pull <tag>`, `--backup-db`, `--pin <tag>`, then `--migrate`. Both passes must report "already up".

### 4. Up (**Jason's go**)
`deploy-prod.sh --up`, then `--up admin`. Stack reloads nginx with the admin vhost and starts oauth2-proxy. Then `deploy-frontend.sh`.

### 5. Publish and check (**Jason's go**)
- **The first full release**, at `https://admin.enforcement.sertantai.com/admin/releases`: draft, checks, approve, then Publish.
- **One HSE batch**, read from `/data/hse-raw`:
  `docker exec sertantai_enforcement_admin bin/ehs_enforcement rpc 'IO.inspect(EhsEnforcement.Scraping.Hse.RawLoader.run(EhsEnforcement.Scraping.Hse.RawLoader.store(), EhsEnforcement.Admin.Actor.system("8d"), max_lines: 200))'`
  Expected `{:ok, %{lines: n, …}}`. These rows reach the tenant at the next release.
- **Companies House:** from inside the admin container, a keyless `curl` to `api.company-information.service.gov.uk`. A 401 means it's reachable. Then **Jason decides** whether to set the key (`--set-env`).
- **The hub:** gate the tile; prod `SERVICE_ORIGINS` gets `https://enforcement.sertantai.com`.

### 6. Smoke, then close

## Rollback, per stage

| After | Do | Owner |
|---|---|---|
| 3 (data) | Nothing is live yet. Leave the DB as it is, or recreate it from step 3's fresh dump: drop, create, then `pg_restore` the 8c-era dump | me |
| 4 (up) | `docker compose stop` both enforcement services. Stack removes the admin vhost and stops oauth2-proxy. `deploy-frontend.sh` of the previous build: `deploy-frontend.sh --dry-run` before step 4 lists what it replaces, and a tarball of the live `DEPLOY_PATH` is taken first | me and stack |
| 5 (published) | As for 4, plus the hub ungates the tile and reverts `SERVICE_ORIGINS` | me, stack and the hub |

The legacy DB and the legacy app are never touched.

## Todos

- ⬜ Prepare: GlitchTip (hub), DSN committed, upload token, stack#13 and the staged block confirmed, the env keys, `--check-only`
- ⬜ Run: `release.sh 0.2.0`, push, CI; `build.sh`, `test-container.sh`, `deploy-dev.sh`, `push.sh` — Jason's go
- ⬜ Run: prod data: roles (stack), the dev dump, the prod dumps, recreate and restore, post-checks, `--pull`, `--backup-db`, `--pin`, `--migrate` — Jason's go
- ⬜ Run: `--up`, `--up admin`, nginx and oauth2-proxy (stack), `deploy-frontend.sh` (live site tarred first) — Jason's go
- ⬜ Run: the first full release; one HSE batch; the Companies House check and Jason's key decision; the hub tile and `SERVICE_ORIGINS` — Jason's go
- ⬜ Smoke-test: the pass rule
- ⬜ Close: docs (§6 row 8; CHANGELOG 0.2.0, dated by `release.sh`; CLAUDE.md's "wired in 8d" lines; the memory `prod-intentionally-down.md` updated or removed), closes #18

## Pass rule (fixed)

1. **Data parity:** prod `workbench`'s row counts equal the dev dump's. The notices count equals the dump's live count (expected 55,242). After Publish, `public`'s cases, notices, offenders, offences and legislation equal `workbench`'s live counts.
2. **Versions:** `deploy-prod.sh --smoke` passes. In addition, `docker exec sertantai_enforcement_admin curl -s localhost:4002/health` reports 0.2.0.
3. **Tenant:**
   - `curl -s -o /dev/null -w '%{http_code}' https://enforcement.sertantai.com/api/tables/cases` gives 401;
   - Jason, signed in through the hub, sees the cases and notices pages load, with `/api/tables/cases` 200 and a reload 304 in devtools.
4. **Admin gate:**
   - `curl -sI https://admin.enforcement.sertantai.com/admin/releases` redirects to GitHub (302);
   - the same with `-H 'X-Auth-Request-User: <allowed login>' -H 'X-Admin-Proxy-Token: x'` still redirects;
   - Jason, signed in with an allowed login, sees `/admin/releases`.
5. **Public site:** `frontend/scripts/check-crawlable.sh` passes.
6. **Errors:** a backend event (`… rpc 'Sentry.capture_message("8d test")'` in each container) shows in GlitchTip. So does a frontend event: Jason runs a `throw` in the site's console, or GlitchTip's own test action.
7. **HSE:** step 5's batch returns `{:ok, …}`.
8. **The close:** the hooks and the index check pass; `git status` is clean; #18 is closed with a comment (Jason's go).

**The stop:** back to Jason, with the stage's rollback ready, if:
- any count or post-check differs;
- `pg_restore`, `--migrate` or Publish fails;
- a container is unhealthy for more than 5 minutes;
- the gate lets a request through without a session;
- anything needs a code change (its own commit and a re-tag, with Jason's go);
- the window passes 3 hours.

## Scope

- **In:**
  - `scripts/deployment/` as it stands;
  - `scripts/maintenance/schema-move/01-roles.sql` (run by stack) and `rowcounts.sql`;
  - `release.sh`, `frontend/.env.production`;
  - the session doc, and the docs at close.
- **Out:**
  - `02-move.sql` and `03-publish.sql` (not needed on this path);
  - code changes, unless the stop says otherwise;
  - stack, the hub and auth (peer messages only);
  - dropping the legacy DB.
- **Image roles:** both.
- **Cross-service:**
  - stack: roles, compose, env, nginx, oauth2-proxy, DNS, #13;
  - the hub: GlitchTip, the tile, `SERVICE_ORIGINS`;
  - auth: none.

## Review triage (reviewer, `plan`, 2026-12-04): 4 blockers, 5 majors, 1 nit, all fixed above

| # | Finding | Sev | Triage |
|---|---|---|---|
| 1 | `03-publish.sql` aborts after restoring `app` | Blocker | **Fixed:** a whole-DB dump carries the grants; 03 isn't run |
| 2 | 02's extension, owner and grant steps are lost | Blocker | **Fixed:** the whole-DB dump carries `extensions`, the owners and the grants; post-checks added |
| 3 | "Clear leftovers" undefined | Blocker | **Fixed:** drop and recreate the DB |
| 4 | Two sources for the roles | Blocker | **Fixed:** stack runs `01-roles.sql`; I grant CONNECT after the recreate |
| 5 | Data commands not given; dev writers | Major | **Fixed:** commands, scp and sha256, writers stopped, rule 1 tied to the dump |
| 6 | Rollback is one line | Major | **Fixed:** per stage, with owners; the live site tarred first |
| 7 | DSN edit vs `release.sh`; upload token | Major | **Fixed:** commit by path first; token check in Prepare |
| 8 | Env keys have no step | Major | **Fixed:** the keys table |
| 9 | Checks without a method | Major | **Fixed:** commands in step 5 and the pass rule; Companies House key is Jason's decision |
| 10 | The CLAUDE.md "prod down" note doesn't exist | Nit | **Fixed:** the memory file and the "wired in 8d" lines |

## Agents

- the local `reviewer` (done; Jason's go);
- `sertantai:summariser` for long output.

## Runs that write (each Jason's go; approving the plan isn't the go)

The DSN commit and release push, `deploy-dev.sh`, `push.sh`, every `--set-env`, every prod step in 3 to 5, and the comment and close on #18.

## Time box

Prepare and the release first. The prod window is one sitting of at most 3 hours, on the day Jason picks once stack#13 is done.
