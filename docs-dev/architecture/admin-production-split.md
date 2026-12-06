# Admin/Production Split for Enforcement

**Version:** 1.24, 2026-12-06. **8d is done** (session `2026-12-01-admin-split-cutover`): prod runs 0.2.1 and published its first full release. **Version 1.23**, 2026-12-04: **Electric is removed** (session `2026-12-04-drop-electric`): users only read, and `public` changes only on Publish, so live sync bought nothing. The SPA reads the API over HTTP, cached by release: `GET /api/tables/:table` (cases, offenders, offences, legislation, whole) and `GET /api/notices` (progressive: counted first, capped at 5,000, the last 12 months by default), with an `ETag` from the newest published `metrics.updated_at` (`Api.ReleaseTag`). The `enforcement_electric` role, the publication, the proxy and `ELECTRIC_SECRET` go; §4.2, §4.3 and §4.11 D1–D2 are marked. 1.22, 2026-12-03. **A release never holds a whole table** (#38): the draft, the checks, Publish and Rollback read a chunk at a time, and each phase peaks under 350 MB above its start at 87,000 rows (§4.4, v1.22). 1.21, 2026-12-03. **The admin app loads HSE's raw store** hourly, from a cursor in `workbench`, through the existing processors; the live HSE schedules are switched off (§4, "The fallback", v1.21). 1.20, 2026-12-02. **HSE's store reaches the VPS by an rsync push** over a key that can only write one folder; the admin container mounts it read-only (§4, "The fallback", v1.20). 1.19, 2026-12-02. **HSE's fallback is a raw pull** (Jason; session `2026-12-02-hse-raw-pull`): a Rust tool on the PC stores HSE's API JSON, unchanged, in a store on the SSD, backed up to the NAS. The app loads it from that store (dev reads it directly; prod gets it by rsync and a read-only mount, in 8d). No admin node on the PC and no SSH tunnel to the prod DB for HSE (§4, "The fallback", v1.19). 1.18, 2026-12-02. **Step 8c is done, with one block** (session `2026-12-01-admin-split-preflight`), recorded in §6 row 8 (v1.18). **HSE refuses the VPS**: both APIs answer 403 to any request from it, while the same request from elsewhere succeeds. That blocks prod scraping of HSE, and 8d, until it's solved. Prod's data is in the legacy `ehs_enforcement_prod`, not `sertantai_enforcement_prod`. Both are dumped and restore-tested. PITR goes to the stack (stack#10). 1.17, 2026-12-02. **Step 8b is done** (session `2026-12-01-admin-split-deploy-tooling`): enforcement's side of the post-split deploy (the shared `deploy-prod.sh`, `deploy-dev.sh`, the tenant frontend's `.env.production` and source maps), recorded in §6 row 8 (v1.17); #38 moved to its own session. 1.16 (2026-12-01): **step 8a is done in dev** (session `2026-12-01-admin-split-gate`): the admin image builds its actor from nginx's verified headers in prod, and serves the admin SPA. Jason split step 8 into 8a–8d (§6). 1.16 records what building 8a decided, marked v1.16 in §4.6 and §4.7:
- `Plugs.AdminGate` replaces the stand-in in prod, chosen at compile time (`:admin_actor_plug`), so a prod build can't carry the stand-in;
- the gate sets the actor or nothing; `RequireAdminActor` stays the one refusal path (403);
- `ADMIN_PROXY_TOKEN` (32 bytes or more) and `ADMIN_GITHUB_LOGINS` are required at boot in the admin image;
- the Dockerfile builds `build-admin` in a Node stage for the admin role only; the endpoint serves it at `/` (`/_app/*`) with an SPA fallback for `/admin/*`.

1.15, 2026-11-30. **Step 7 is done in dev** (session `2026-11-30-admin-split-tenant-auth`, #15): every tenant read, the API and the Electric shapes, needs a verified hub session, and the tenant SPA signs in through the hub. 1.15 records what building it decided, in the new §4.11 (D1–D6) and the §4.2 and §6 rows:
- Electric is reached only through Phoenix's authenticated proxy, `GET /api/electric/v1/shape`, which holds `ELECTRIC_SECRET`; the gatekeeper is deleted;
- the token checks are written down, including the gaps SIF has (kid selection, a bounded refetch);
- consent leaves step 7 (no tenant server path to key);
- the tenant actor is `Tenant.Actor`, and a nil actor no longer reads;
- NL Query is retired in both images and the frontend; `set_current_org_id` and its functions are dropped.

1.14, 2026-11-30. **Step 6c is done in dev** (session `2026-11-30-admin-split-releases-ui`): the first full release is published into dev `public`, and a person can run releases from `/admin/releases`. 1.14 records what building it decided, marked v1.14 in §4.4:
- the 327 undated rows were dated from their sources (`mix ehs.backfill_dates`, through `:correct_dates`), or archived after review; the scrapers no longer leave them undated;
- 553 same-name offender twins (normalisation drift) were archived or merged; the duplicates check reads every offender (check set v2);
- integrity no longer strands a child the batch re-points (v3);
- Publish stores before-images in bulk;
- the first full release: draft 32 s, checks 36 s, Publish 121 s; peak memory 4.3 GB in one VM.

1.13, 2026-11-30. **Step 6b is done in dev** (session `2026-11-30-admin-split-releases-publish`): an approved release publishes into `public` in one transaction, and the newest published release can be rolled back. 1.13 records what building it decided, marked v1.13 in §4.4:
- `:publish` is an upsert on `id` that writes the frozen row exactly;
- Publish re-verifies the hashes;
- the lifecycle has guarded actions, and the database allows one open release;
- once the newest release is rolled back, the one before it can be;
- no dev data has been published yet (6c).

1.12, 2026-11-30. **Step 6a is done in dev** (session `2026-11-30-admin-split-releases-draft`): a release can be drafted, checked and approved; nothing writes to `public` yet. Jason split step 6 into 6a, 6b and 6c (§6). 1.12 records what building 6a decided, marked v1.12 in §4.4:
- the resources are `Release`, `ReleaseItem` and `ReleaseHold`, in the `Enforcement` domain, admin-only;
- a frozen row is hashed over sorted-key JSON, and the checks read `public` through `Published.with_published/1`;
- the dev dry run drafted all 92k rows in about 33 s, and validity blocked on 327 rows with no date (for 6c).

1.11, 2026-11-30. **Step 5 is done in dev** (session `2026-11-30-frontend-split`): the frontend builds as two apps. 1.11 records what building it decided, marked v1.11 in §4.7:
- `APP_ROLE=admin` builds `src/routes-admin` into `build-admin`; the tenant build is unchanged;
- the admin pages keep their `/admin/...` URLs;
- `/admin/scrape-sessions` reads the admin API, not Electric;
- `PUBLIC_APP_ROLE` wasn't needed;
- the admin dev server is on :5179.

1.10, 2026-11-29. **Step 4c is done in dev** (session `2026-11-29-admin-split-actor-sweep`): every admin-image Ash call carries a real actor, and both images authorise `:by_default`. 1.10 records what building it decided, marked v1.10 in §4.6 and §6:
- deep functions take the actor as a required argument or an `:actor` opt, Ash changes and validations use `context.actor`, and `Admin.Actor.opts/1` is gone;
- entry points with no person behind them default to a system actor: scrape-session bookkeeping runs as the agency's (`system("scrape:hse")` etc.), each mix task and backfill as its own (`system("mix:<task>")`), and the coordinators use `or_system/2`;
- tests pass `test_actor()` (`Actor.system("test")`, `test/support/test_actor.ex`);
- the two archival validations still skip authorisation, as integrity checks that must see every row; `no_live_children` returns 0 for a record with no id.

1.9, 2026-11-29. **Step 4b is done in dev** (session `2026-11-29-admin-split-retire-login`): the local GitHub login is gone, and the user foreign keys are GitHub logins. 1.9 records what building it decided, marked v1.9 in §4.6 and §6:
- two migrations, so the back-fill runs while `users` still exists: `RetireUserFks` fills `enrichment_validations.validated_by_login` and `offender_match_reviews.reviewed_by_login` from `github_login`, else `email`, else `'unknown'`, and drops the consent foreign key on every schema copy; `DropAccountsTables` drops `users`, `tokens` and `user_identities`. Both are irreversible;
- `consent_settings.user_id` keeps its column with no foreign key, and consent reads a `:consent_user` assign that nothing sets until step 7. ConsentSettings policies are step 7's, with the hub-JWT actor;
- the match-review API carries `reviewed_by_login` only; the frontend's local login UI (auth store, `/auth/callback`, the dashboard's sign-in link) is gone;
- **step 8 follow-up:** prod's env no longer needs `GITHUB_CLIENT_ID`, `GITHUB_CLIENT_SECRET`, `GITHUB_REDIRECT_URI`, `GITHUB_REPO_*`, `GITHUB_ACCESS_TOKEN`, `GITHUB_ALLOWED_USERS` or `TOKEN_SIGNING_SECRET`; remove them from the stack env when the admin gate goes in.

1.8, 2026-11-29. **Step 4a is done in dev** (session `2026-11-29-admin-split-policies`): every admin-image request carries an `Admin.Actor`, the 16 in-scope resources have policies, and background work runs as a named system actor. Step 4 is now three sessions (4a, 4b, 4c). 1.8 records what building 4a decided, marked v1.8 in §4.6 and §6:
- **D1:** step 4 splits into 4a (the actor, the policies, the stand-in, the plumbing and the match-review login), 4b (retiring the local login) and 4c (threading the actor everywhere and making the admin image strict);
- **D2:** background work runs as `Admin.Actor.system(source)`, and AshOban jobs that stored no actor run as `system("oban")`, through `Admin.ActorPersister`;
- **D3:** in the tenant image a nil actor may read the 7 published resources and nothing else; step 7 adds the hub-JWT actor (done, v1.15: the nil read is gone, §4.11 D6);
- **D4 (4b):** login strings replace the foreign keys onto `users`;
- **D5:** authorisation is staged. The tenant image's domains are `:by_default`; the admin image's are `:when_requested`, with every request and entry point passing an actor, and deep code passing `Admin.Actor.opts(actor)`, which gives no actor for nil. 4c flips the admin image to `:by_default` (done, v1.10).

1.7, 2026-11-29. **Step 3b is done in dev** (session `2026-11-29-admin-split-archival`): destroy on the six shared resources archives the row, and the legacy tables and stale snapshots are gone. 1.7 records what building it decided, marked v1.7 in §4.3, §4.4 and §6:
- the shared resources are six, not eight: `breaches` and `violations` have no table;
- a parent with live children can't be archived (as the `NO ACTION` foreign keys refused before), and an archived parent must be unarchived before its child;
- archived offenders and legislation leave their unique indexes, so find-or-create makes a fresh row; an archived case, notice or offence stays archived when re-scraped;
- raw SQL that bypasses Ash (metrics, the breaches summaries, the legislation aggregates) filters archived rows itself.

1.6, 2026-11-29. **Step 3a is done in dev** (session `2026-11-28-admin-split-schema-move`): the dev DB has the four schemas, each image connects with its own role, and every migration path runs the two passes. 1.6 adds what a fresh database and a real relationship load showed, marked v1.6 in §4.3, §4.7 and §6:
- AshPostgres names `public` explicitly in two places that `search_path` doesn't reach: the `references(…, prefix: "public")` that codegen writes (stripped; a test refuses new ones), and the subqueries it builds itself, such as lateral joins (the repo's `default_prefix/0`, now the image's schema);
- the extensions are created `WITH SCHEMA extensions`, so a fresh DB matches a moved one;
- the admin scrape-sessions page's Electric shape has no home after the move (§4.7);
- `legislation`'s 5 columns were a lost migration, restored in `962a5c57`.

1.5, 2026-11-28: **the step 2 spike passed all 9 criteria** (session `2026-11-28-admin-split-schema-spike`), on a scratch copy of the dev DB. 1.5 folds in what it learned, in §4.3, §4.10 and §6 rows 2–3:
- `pg_stat_statements` is a fourth extension to move, and Oban's `oban_job_state` type moves with its tables;
- each migration pass must also set the connection's `search_path`, because `prefix:` reaches only Ecto's DDL;
- Oban qualifies its own tables, so the admin image sets `prefix: "workbench"`, and `add_oban.exs` passes the Ecto prefix through;
- the dev DB's `legislation` has 5 columns no migration creates (drift), so step 3a decides their fate before the move;
- Electric needs a distinct stream id per database on a shared cluster;
- the MCP build needs `public?` attributes, a paginated read, and an Ash upgrade for current `ash_ai`.

1.4 retired the legacy LiveViews (§4.2, §4.3; session `2026-11-28-retire-legacy-liveviews`).

1.3 corrected §4.1–§4.3 and §6 row 1 to match what step 1 built (session `2026-11-28-admin-split-role-switch`):
- the tenant router has **no browser scope**, because prod nginx never sends browser paths to Phoenix and the Svelte frontend serves every public page;
- `/api/user` is admin-only until step 7;
- tests use inverse tagging (`:tenant`);
- CI runs a role matrix;
- the `--warnings-as-errors` check moves to #19.

1.2 named the admin hostname, `admin.enforcement.sertantai.com`. 1.1 (f4810455) recorded two decisions Jason made after sign-off: enforcement's own GitHub login is retired, and MCP waits for auth#23, with no interim path.

1.0 (065f7a65) was **signed off by Jason, with no further review cycles**. It folded in the third Fable review and Jason's choice of a per-role search_path (§4.3) over Ash context multitenancy.

**History:**
- 0.4 (557e2bfd): the oauth2-proxy gate, auto-release, the MCP proof.
- 0.3: the second review's fixes, folded into 0.4.
- 0.2 (aa1d30e0): the release gate and the DB design.
- 0.1 (4aad2069): the first draft.

**Status:** accepted (2026-11-28). This doc is the decision, not yet the work. Each step in §6 gets its own plan, and Fable reviews happen at that level.
**Session:** `.claude/sessions/2026-11-28-admin-production-architecture.md`.
**Reviews:** `.claude/reviews/2026-11-28-plan-review-admin-production-split.md` (round 1), `…-v0.2.md` (round 2), `…-v0.4.md` (round 3).
**Related:** #13 (`/admin` crash), #15 (auth alignment), #16 (versioning), #17 (MCP).

## 0. In brief

- **One repo, two images.** The tenant image serves read-only data to signed-in customers. The admin image scrapes, transforms, curates and **releases** data. Jason decided this on 2026-11-28.
- **Where the work runs.** All scraping and transformation runs in the admin container on the VPS. A PC worker is the fallback only for a regulator that blocks the VPS.
- **The database.** It's one Postgres database with four schemas:
  - `workbench`, where admin works;
  - `public`, the **published** copy tenants see. Keeping it in `public` means the tenant code, the raw SQL and the Electric shapes don't change;
  - `app`, for tenant-owned writes (consent);
  - `extensions`, for citext, pg_trgm and uuid-ossp.

  Each image's DB role has its own `search_path`, so the code never names a schema.
- **How data reaches tenants.** Data moves from `workbench` to `published` only as a **release**. A release must pass automated QA checks, and it can be rolled back.
- **The dev database.** It has the same schemas. Its schema changes reach prod through migrations, and its data is refreshed *from* prod backups. Data never flows from dev to prod.
- **How admin is reached:** through nginx and **oauth2-proxy with GitHub sign-in**, on a separate admin hostname (§4.6). Jason decided this on 2026-11-28.
- **Releases publish automatically** when every check passes. A warning holds a release for a human (§4.4).
- **AI access:** NL Query is retired. The tenant image serves an MCP server and an AI-friendly JSON API over `published`, for signed-in users only. §4.10 proves the design against that use before anything is built.

## 1. Problem

Enforcement serves two audiences from one app, one image and one database.

**Admin, the operator, gets the data in:**
- scrapers for 9 regulators, run by Oban crons:
  - daily: HSE;
  - weekly: HSE deep, EA, NRW, FRA;
  - monthly: SEPA, CAA, OPSS, ORR, MCA;
- AI enrichment through RunPod, OpenAI or Ollama;
- matching against Companies House;
- duplicate and match review;
- record edits and agency management.

This is about 60% of `lib/` and about 60% of the frontend route code.

**Tenants, the signed-in customers,** read the curated cases, notices, offenders, offences, legislation and metrics.

**Today's exposure:**
- every admin route sits in the plain `:api` pipeline, which requires no sign-in;
- the scrape SSE stream has no pipeline at all;
- only `User` has Ash policies;
- scraped data reaches tenants with **no release step**: it's visible as soon as it's written.

Prod is down on purpose (2026-11-27). Admin must leave the internet-facing app before prod comes back.

**Legal's split** (2026-07/08) made legal a local-only workbench and compliance the production app. It left these problems:
- a second admin can't use it;
- it can't be used away from the PC, and heavy runs strain the PC;
- releases are manual SSH deltas, and the last one was 2026-08-14.

**The friction compliance reported** comes from two repos sharing one database:
- neither repo knows which tables the other owns;
- a restore is all-or-nothing;
- the schema has no check across the repos;
- the Ash resources are duplicated.

**Enforcement differs from legal:** its prod already scrapes itself, and there is no dev-to-prod push.

## 2. Criteria

1. More than one admin user.
2. Use away from the PC.
3. Data safety and one clear source of truth (after the 2025-12-17 data loss).
4. Prod attack surface.
5. Cost and ops load for one person.
6. Scraper fit: rate limits, IP blocks, long runs.
7. Admin identity, and how it ties to #15.
8. Fit with legal and compliance.
9. Migration effort from today.
10. **A controlled release of data to tenants, with a QA gate and rollback.** (Jason, 2026-11-28.)
11. **A dev database that can evolve** without risk to prod data. (Jason, 2026-11-28.)
12. **Fit for AI access** through MCP and an AI-friendly API, for signed-in users only. (Jason, 2026-11-28.)

## 3. Options

Score: ✅ good, ⚠️ workable with a caveat, ❌ poor.

| | 1 Multi-admin | 2 Away from PC | 3 Data safety | 4 Attack surface | 5 Cost/ops | 6 Scrapers | 7 Identity | 8 Stack fit | 9 Migration |
|---|---|---|---|---|---|---|---|---|---|
| **A1** Local workbench + Tailscale Serve | ✅ by invite | ⚠️ only while the PC is on | ⚠️ the PC is the source; a push step to prod | ✅ none added | ✅ free tier (licence unclear) | ✅ residential IP | ✅ `Tailscale-User-Login` | ✅ legal's model | ❌ new push pipeline; prod stops scraping |
| **A2** Local workbench + Cloudflare Tunnel/Access | ✅ ≤50 free | ⚠️ only while the PC is on | ⚠️ as A1 | ✅ none on the VPS | ✅ free | ✅ residential IP | ✅ Access JWT (GitHub) | ✅ | ❌ as A1 |
| **A3** Local + Headscale/NetBird | ✅ | ⚠️ PC on | ⚠️ | ⚠️ a control server to run | ❌ more ops | ✅ | ⚠️ own OIDC | ✅ | ❌ |
| **B1** Admin container on the VPS, not public | ✅ | ✅ always on | ✅ one DB, one source | ✅ not on the public internet | ✅ same box | ⚠️ datacenter IP (prod scraped from it before; untested since) | ✅ per the §4.6 gate | ⚠️ differs from legal | ✅ smallest |
| **B2** Admin on a second VPS | ✅ | ✅ | ✅ | ✅ best isolation | ⚠️ ~EUR 6/mo, twice the patching | ⚠️ datacenter IP | ✅ as B1 | ⚠️ | ⚠️ |
| **B3** Admin routes kept in the tenant app behind a role | ✅ | ✅ | ⚠️ | ❌ scrapers and AI keys internet-facing | ✅ | ⚠️ | ⚠️ needs an admin role in auth | ❌ | ✅ (today's shape, plus #15) |
| **C** Hosted admin + Oban, workers anywhere | ✅ | ✅ | ⚠️ a home PC holds DB credentials | ⚠️ a tunnel must reach Postgres | ⚠️ more moving parts | ✅ residential IP when needed | ✅ | ⚠️ | ⚠️ |

**Release patterns** (criteria 10–11; each combines with A or B):

| | 10 Release + QA + rollback | 11 Dev can evolve | 3 Safety | 5 Ops |
|---|---|---|---|---|
| **None** (today: writes are live) | ❌ | ⚠️ | ❌ bad scrapes reach tenants | ✅ |
| **D1** Staging DB → logical replication → prod | ❌ no release boundary; rollback is PITR | ⚠️ DDL on both sides | ⚠️ | ⚠️ |
| **D3** Versioned publish, one transaction per release, with a release row | ✅ | ✅ | ✅ | ⚠️ moderate |
| **D4** Debezium/CDC | ⚠️ | ⚠️ | ⚠️ | ❌ Kafka-class ops |

**Chosen: B1 for hosting, with a D3-style release from the `workbench` schema to the `published` schema in the same database.** C is kept only as the per-regulator fallback.

**Sources:**

- **A1:**
  - Tailscale Serve and its identity headers: https://tailscale.com/kb/1312/serve
  - free plan and pricing: https://tailscale.com/kb/1154/free-plans, https://tailscale.com/blog/pricing-v4
- **A2:**
  - GitHub as the identity provider: https://developers.cloudflare.com/cloudflare-one/integrations/identity-providers/github/
  - validating the Access JWT: https://developers.cloudflare.com/cloudflare-one/access-controls/applications/http-apps/authorization-cookie/validating-json/
- **A3:** https://www.bitdoze.com/netbird-vs-headscale-vs-tailscale/
- **B1, B2 and B3:**
  - NCSC on admin interfaces: https://ncsc.gov.uk/collection/secure-system-administration/protect-your-administration-interfaces
  - OWASP on separating admin and user apps: https://sqwrl.gitbooks.io/owasp-developer-guide/content/04-OperationalSecurity/Administrative-Interfaces.html
  - oauth2-proxy: https://github.com/oauth2-proxy/oauth2-proxy
- **B2:** Hetzner's 2026 price change: https://docs.hetzner.com/general/infrastructure-and-availability/price-adjustment/
- **C:**
  - splitting Oban queues across nodes: https://hexdocs.pm/oban/splitting-queues.html
  - Oban peers: https://hexdocs.pm/oban/Oban.Peer.html
  - Postgres over Tailscale: https://tailscale.com/docs/privileged-access-management/how-to/access-database/postgresql
- **D1:**
  - logical replication restrictions: https://postgresql.org/docs/16/logical-replication-restrictions.html
  - Electric's Postgres permissions: https://electric-sql.com/docs/guides/postgres-permissions
- **D3:**
  - swapping tables: https://docs.gitlab.com/development/database/swapping_tables
  - Postgres table renames: https://brandur.org/fragments/postgres-table-rename
- **D4:** Debezium runs on Kafka Connect or Debezium Server: https://debezium.io/documentation/reference/stable/architecture.html
- **Datacenter IPs and bot scoring:** https://scrapfly.io/blog/how-to-bypass-akamai-anti-scraping/
- **Backups:** https://pgbackrest.org

## 4. Recommendation

### 4.1 One repo, two images (decided 2026-11-28)

The role is fixed **at compile time**: a Docker build arg `ENFORCEMENT_ROLE` (`tenant` or `admin`) sets `config :ehs_enforcement, :role` in `config/config.exs`. The code reads it with `Application.compile_env/2`. A wrong runtime env var can't turn a tenant image into an admin one.

**The router** (`lib/ehs_enforcement_web/router.ex`) wraps the admin scopes in `if @role == :admin do … end`, so the tenant image's router has no admin routes compiled in. Each route's role is in §4.2.

**Oban and AshOban:**
- The tenant image doesn't start Oban at all. `application.ex` adds the Oban child only for `:admin`.
- The 12 scheduled jobs (AshOban `scheduled_actions` in `case.ex`, `notice.ex` and `metrics.ex`; cron-only generic actions since #22, session `2026-11-28-metrics-refresh-trigger`) stay in the resources, but nothing schedules or runs them without Oban.
- The tenant DB role can't write anyway (§4.3), so a stray trigger fails closed.

**Dropped from the tenant image's config:** AI keys, scraper config, `GITHUB_*`, the Companies House key.

**One version** comes from the repo for both images (#16). They're tagged `…-tenant:<v>` and `…-admin:<v>`.

**Dev and test** default to the admin role when `ENFORCEMENT_ROLE` is unset, because admin is the superset.

**The tenant role in CI** (`.github/workflows/ci.yml`, which today runs a single `mix test` at line 79):
- **A role matrix** (v1.3; built in step 1). The `test` job runs once per role, `ENFORCEMENT_ROLE=admin` and `ENFORCEMENT_ROLE=tenant`, each on its own runner and with its own cache key, so a compile-time role can't leak between them. Locally, the tenant run uses `MIX_BUILD_PATH=_build/test_tenant`.
- **Tagging, inverted** (v1.3). Tagging the ~90 admin-only test files would be fragile. Instead, the few tenant-safe tests carry `@moduletag :tenant`, and the tenant-router test carries `:tenant_only`. Under the tenant role, `test_helper.exs` runs `exclude: [:test], include: [:tenant, :tenant_only]`. Under admin it excludes `:tenant_only`.
- **The tenant-only test** (`test/ehs_enforcement_web/role/tenant_router_test.exs`) asserts two things:
  - every admin path in §4.2 is unrouted, with a sample checked as an HTTP 404;
  - Oban isn't started.

  A shared list in `test/support/role_routes.ex` keeps it and the admin-router test in step. The check that the tenant DB role can't write comes with step 3.
- **Compile check:** `mix compile --warnings-as-errors` already fails at `main` on about 110 warnings that predate the split. Clearing them is #19. Until then, step pass rules require **no new warning in a changed file**.

### 4.2 Routes by role

Router line references are from HEAD at 4aad2069.

| Route(s) | Today | Tenant image | Admin image |
|---|---|---|---|
| `/`, `/home` (`:84`), `/about`, `/docs`, `/privacy`, `/terms`, `/support`, `/contact` (`:113-118`), `/consent` | browser | ❌ not in the tenant router (v1.3). The prerendered Svelte pages serve them, and prod nginx sends only `/api/`, `/live/`, `/health` and `/electric/` to Phoenix. Consent is client-side | ❌ the LiveViews and static pages are retired. Admin keeps `/`, `/home`, `/consent` and the GitHub auth routes (until step 4) |
| LiveViews `/offenders`, `/legislation`, `/agencies`, `/reports` (`:98-110`) | browser, public | ❌ **retired 2026-11-28** (session `2026-11-28-retire-legacy-liveviews`). The Svelte pages replace them, and `/reports/offenders` was ported to Svelte | ❌ retired |
| `/sign-in`, `/sign-out`, `/auth/*` GitHub OAuth (`:72-75`) | browser | ❌ (tenants sign in through the hub) | ❌ retired in step 4 (Jason, 2026-11-28) |
| `/health` | health | ✅ | ✅ |
| `GET /api/public/dashboard/stats` | api | ✅ (reads `published`) | — |
| `GET /api/user` (`:179-184`) | flexible | ❌ replaced by `GET /api/session` (v1.15) | ✅ (from the admin gate) |
| `GET /api/session` (v1.15) | — | ✅ the verified session's claims (`sub`, `org_id`, `role`, `name`, `email`, `org_name`) | — |
| ~~`GET /api/electric/v1/shape`~~ (v1.15, §4.11 D1; **removed v1.23**) | — | ❌ removed with Electric | ❌ removed |
| `GET /api/tables/:table`, `GET /api/notices` (v1.23) | — | ✅ hub session; `public`; `ETag` by release, `private, no-cache` | ✅ the admin actor; `workbench`; `no-store` |
| `GET /api/unified-data` | api | ✅ hub session required (`:tenant_api`, v1.15) | — |
| `POST /api/nl-query`, `/api/nl-query/test` (`router.ex:194-195`) | api | ❌ **retired** (Jason, 2026-11-28), with `NLQueryController` and its Ollama call | ❌ retired too (v1.15), with the frontend component |
| `/mcp` (new, §4.10) | — | ✅ OAuth bearer token from sertantai-auth, audience-bound | — |
| `/api/v1/*` JSON:API with OpenAPI (new, §4.10) | — | ✅ the same token, or the hub cookie | — |
| `/api/agent/*` (reserved, MCP phase 5) | — | — | later: a service token, verified in the app (§4.10) |
| `POST /api/gatekeeper/authorize_shape` | jwt | ❌ **deleted** (v1.15): nothing verified its token. The shape proxy replaces it | ❌ |
| `GET /api/cases/:id`, `/notices/:id`, `/offenders/:id`, `GET /api/offences`, `/api/offences/:id` (`:238`), `GET /api/agencies` | api | ✅ hub session required (`:tenant_api`, v1.15), reads `published` | ✅ reads `workbench` |
| `PATCH` cases, notices, offenders, offences; `POST`/`PATCH`/`DELETE` agencies; `POST /api/offences` | api | ❌ | ✅ |
| `/api/admin/stats`, `/api/scraping/*`, `/api/duplicates`, `/api/match-reviews/*` | api | ❌ | ✅ |
| `/api/scraping/subscribe/:id` (SSE) | none | ❌ | ✅ behind the gate |
| `/api/admin/releases/*`, `/api/admin/release-holds/*` (§4.4, v1.14) | api | ❌ | ✅ |
| `/dev/*` | dev only | — | dev only |

**Mixed controllers** (cases, notices, offenders, offences, agencies) get split. The read actions stay in `EhsEnforcementWeb.Api.*`. The write actions move to `EhsEnforcementWeb.Api.Admin.*`, which only the admin router mounts. Paths and response shapes are unchanged (built in step 1).

**In steps 1–4 the admin image is the superset:** it keeps every route it has today, the tenant reads included. The "—" cells above are the end state.

### 4.3 Database design (per-role search_path, Jason's choice on 2026-11-28)

```
one Postgres database per environment (prod: on shared_postgres; dev: sertantai_enforcement_dev :5434)
├── workbench    admin reads and writes (search_path of enforcement_admin)
│   ├── cases, notices, offenders, offences, legislation, agencies, metrics   ← working copies (shared tables)
│   ├── scraped_cases, scrape_sessions, processing_logs, scraping_configs
│   ├── enrichments, enrichment_validations, offender_match_reviews, events
│   ├── users, tokens, user_identities        ← local accounts; dropped in step 4 (retired)
│   ├── releases, release_items, release_holds                                 ← new (§4.4)
│   ├── oban_jobs, oban_peers, schema_migrations
│   └── legacy, dropped in step 3 with Jason's go: case_processing_logs, ehs_sync_batches,
│       ehs_sync_logs, ehs_sync_sessions, simple_sync_sessions, sync_logs, sync_progress, sync_sessions
├── public       the PUBLISHED copy (search_path of enforcement_tenant); only the Publish job writes
│   ├── cases, notices, offenders, offences, legislation, agencies, metrics
│   └── (empty copies of the admin-only tables: no grants to any tenant or Electric role)
├── app          tenant-owned writes
│   └── consent_settings
└── extensions   citext, pg_trgm, uuid-ossp, pg_stat_statements (moved out of public; all are relocatable)
```

This doc uses **"published"** for the concept and `public` for the schema.

**Tables placed against the dev DB** (2026-11-28, `information_schema.tables`):
- every table that exists is placed above;
- `breaches`, `violations`, `ea_case_processing_logs` and `hse_page_processing_logs` have stale resource snapshots but **no table and no resource module**. Step 3 removes their snapshots, with Jason's go, because it's an edit to existing snapshots. *(v1.7: removed in 3b, with the 8 legacy tables' snapshots: 12 dirs. The legacy tables were dropped by `20261129094400_drop_legacy_tables`, which refuses to run while any of them holds a row.)*

**Database roles and search paths:**

| Role | `search_path` | `workbench` | `public` (published) | `app` | Used by |
|---|---|---|---|---|---|
| `enforcement_admin` | `workbench, extensions` | owner | owner (written only by the Publish job, by convention and by test) | owner | the admin image, migrations |
| `enforcement_tenant` | `public, app, extensions` | none | `SELECT` on the shared tables only | `SELECT, INSERT, UPDATE` | the tenant image |
| ~~`enforcement_electric`~~ | — | — | — | — | **removed v1.23** with Electric: no role, publication, slot or `REPLICA IDENTITY FULL` |

**Why this works without touching call sites.** Today no Ash call passes `tenant:` or a schema, out of about 222. Nothing changes in the code, because Postgres resolves every unqualified name through the connecting role's `search_path`:
- **The admin image:** Ash calls, Oban jobs (including the AshOban scheduled actions) and the existing raw SQL (`metrics.ex:480-786`, `offender.ex:324,331`) all resolve to `workbench`.
- **The tenant image:** everything resolves to `public`.
- **Electric and the frontend:** Electric reads `public`, so the frontend's unqualified shapes (`sync-*.ts`, `sync.ts:77,170,263`) and the gatekeeper's table names stay valid.
- **Admin-only resources** have no explicit `schema`. That keeps the migrations unqualified, so one migration set builds either schema.
- **AshPostgres's own subqueries** (v1.6). The lateral joins it builds for relationship loads (a has_many loaded with a limit for several parents, `from_many?`, some aggregates) name their schema from the repo's `default_prefix/0`, not through `search_path`. `EhsEnforcement.Repo.default_prefix/0` returns the image's schema (`:repo_default_prefix` in `config/config.exs`: admin `"workbench"`, tenant `"public"`); `SchemaPrefixTest` fails on the old `"public"`. Codegen compares against snapshots that name `"public"`, so `mix ash.codegen` pins it back (`mix.exs`), or it would drop and re-add every foreign key.

**Migrations.** The repo keeps **one migration set**, run once per schema:
- `EhsEnforcement.Release.migrate/0` (`lib/ehs_enforcement/release.ex`, called by `deploy-prod.sh:374`) runs `Ecto.Migrator.run(repo, :up, all: true, prefix: "workbench")`, then the same with `prefix: "public"`.
- **Each pass also sets the connection's `search_path`** (`workbench, extensions`, then `public, extensions`), through the repo's `after_connect` (v1.5). `prefix:` reaches only Ecto's DDL. The migrations' `execute/1` SQL (the trgm indexes, the functions) and the unqualified `citext` type resolve through `search_path`.
- **No migration names a schema** (v1.6). Codegen writes `prefix: "public"` into every reference; on a fresh DB the workbench pass then fails, because `public.cases` doesn't exist yet. The 26 were stripped (Ecto's references then follow the pass's prefix), and `ReleaseTest` fails on any new one: strip it from each generated migration. The extension migrations say `WITH SCHEMA extensions`, and `Release.migrate/1` creates the `workbench`, `extensions` and `app` schemas on an empty DB. It refuses a DB with the old layout (`public.schema_migrations` and no `workbench`), so it can't half-migrate prod before step 8.
- **`mix ehs.migrate`** runs the passes; `mix ecto.migrate`, `mix ash.migrate`, `ecto.setup` and the `test` alias all point at it, and so does CI.
- **Oban ignores both.** `Oban.Migration.up()` defaults to `"public"`, so `add_oban.exs` must pass `prefix: prefix() || "public", create_schema: false` (v1.5), and the admin image's Oban config sets `prefix: "workbench"`.
- Each schema keeps its own `schema_migrations`.
- The tenant image never migrates.
- CI (`.github/workflows/ci.yml:76`, today `mix ecto.migrate`) and `mix ash.migrate` in dev run the same two passes.
- `mix ash.codegen` is unchanged.

**Moving the existing data** (dev in step 3; prod in step 8). The move never copies table definitions with `LIKE`. Foreign keys, indexes and sequences come from running the real migrations into the new `public`:
1. `CREATE SCHEMA workbench; CREATE SCHEMA extensions; CREATE SCHEMA app;`
2. `ALTER EXTENSION citext SET SCHEMA extensions;`, and the same for pg_trgm, uuid-ossp and pg_stat_statements (v1.5: the spike found the fourth).
3. `ALTER TABLE public.<t> SET SCHEMA workbench` for every table, including `schema_migrations` and the Oban tables. Owned sequences, indexes and constraints move with the table. Workbench's migration record comes with it. **Also `ALTER TYPE public.oban_job_state SET SCHEMA workbench`** (v1.5), or the public pass collides with it. The org-context functions (`set_current_org_id` and the rest) stay in `public`; only the tenant's `jwt_auth.ex` uses them, until step 7.
4. Run the migrations with `prefix: "public"`. This builds the published tables fresh, with their FKs, and writes public's own `schema_migrations`.
5. Move the **fresh** `public.consent_settings` (built in step 4) to `app`. Workbench keeps its own copy for admin `/consent` (v1.5). `app.consent_settings.user_id` still references `public.users`, which is empty, so tenant consent stays cookie-only until step 7 rekeys it.
6. Run the first full release (§4.4). It publishes every workbench row.
7. Drop and recreate Electric's publication on the published tables, then clear Electric's cache (`deploy-prod.sh --electric-clear-cache`). The table OIDs have changed, so every client refetches once. The publication's name must be `electric_publication_<stream id>`. Slot names are cluster-wide, so each Electric on a shared cluster needs its own `ELECTRIC_REPLICATION_STREAM_ID` (v1.5).

**The Publish job writes to `public` through Ash.** It reads the frozen `release_items` from `workbench` into memory. Then, inside one `Repo.transaction`:
- it runs `SET LOCAL search_path = public, extensions` (a session setting, not data access, so it doesn't count as raw SQL against data);
- it makes Ash bulk upsert and destroy calls on the same resources;
- `SET LOCAL` ends with the transaction.
- It must not load relationships or aggregates inside that transaction, or must set their prefix: AshPostgres's own subqueries still use the admin `default_prefix`, `workbench` (v1.6).

**Electric's grants:**
- Electric's own guidance is to own the tables it syncs (https://electric-sql.com/docs/guides/postgres-permissions). Here, `enforcement_admin` owns them, so the migrations create `electric_publication_default` and set `REPLICA IDENTITY FULL` on the published tables.
- Electric then runs in manual-publishing mode, with `REPLICATION` and `SELECT` only.
- **The fallback** if our Electric version needs ownership: Electric's role owns the published tables, and `enforcement_admin` writes them through grants.

**The spike is its own step (step 2), with a stop.** It runs on a **copy of the dev DB with data**, never the dev DB itself. It passes only if all of these hold:
1. After the move (steps 1–5 above), `pg_dump --schema-only` of `workbench` and of `public` lists the same constraints, indexes and FKs on the shared tables.
2. `Release.migrate/0` with both prefixes reports nothing pending in either schema. `mix ash.codegen --check` is clean.
3. With the admin role, an unchanged scrape job, an AshOban scheduled job and the raw SQL in `metrics.ex` read and write `workbench` only. Row counts in `public` stay put.
4. With the tenant role, the unchanged read actions return `public` rows, and any write is refused.
5. The Publish pattern (`SET LOCAL`, then an Ash bulk upsert) copies 1,000 rows into `public` in one transaction, and a deliberate error rolls all of them back.
6. Electric streams a change to `public.cases` under the grants above. The frontend's unqualified shape for `cases` still works.

(Criteria 7–9 are the MCP proof, §4.10.)

**Result (2026-11-28): all 9 passed**, with no call-site change (session `2026-11-28-admin-split-schema-spike`, which has the evidence). The fallback isn't needed. Electric ran as a non-owner with `REPLICATION` and `SELECT`, so the ownership fallback isn't needed either. What the spike changed in this design is marked v1.5 above. Two findings go to step 3a: the dev DB's `legislation` has 5 columns that no migration creates, and the published copy, built from migrations, won't have them.

**If any criterion fails, the session stops and goes back to Jason** before a fallback is chosen. The fallback is Ash context multitenancy, the 0.4 design.

**The tenant image has no `:browser` scope at all** (v1.3, replacing the tenant `:browser` and live-session variant planned in 1.0–1.2). Step 1 found that prod nginx sends only `/api/`, `/live/`, `/health` and `/electric/` to Phoenix. Every public page is a prerendered Svelte page, so the tenant router has nothing to vary.

This means a tenant request never reaches `load_current_user`, a live session or `Consent.Plug`. Consent stays in the frontend until step 7 decides whether it is rekeyed to the hub JWT's `sub`. (v1.15: it isn't. The tenant has no consent server path, so step 7 dropped it; §4.11 D5.)

The legacy LiveViews (`lib/ehs_enforcement_web/live/`) were retired on 2026-11-28, so neither image compiles them. The admin browser scope keeps the GitHub sign-in (retired in step 4), `/`, `/home` and `/consent`.

**`plugs/jwt_auth.ex:150`** (`set_current_org_id`) is removed in step 7. Enforcement's data isn't per-org. (Done, v1.15: the call is gone, and `drop_rls_tenant_context` drops the three functions in both schemas.)

### 4.4 The release and QA gate

This answers "how do we control release of data into production?"

**The lifecycle of a release:** `draft → checking → checks_failed | awaiting_approval → approved → publishing → published | failed`, plus `rolled_back`.

**Deletions are tombstones, not hard deletes.** *(v1.7: built in step 3b, session `2026-11-29-admin-split-archival`.)*
- The six shared resources (`Case`, `Notice`, `Offender`, `Offence`, `Legislation`, `Agency`) have the `ash_archival` extension, pinned `== 2.0.4`: the newest release that allows Ash 3.7 (2.0.5 needs Ash `~> 3.34`, #12). `breaches` and `violations` have no table, so they aren't in the list.
- `destroy` sets `archived_at` (and `updated_at`, which step 6's draft rule reads) instead of deleting the row. Reads, `get`, relationship loads and aggregates hide archived rows. That covers the existing hard deletes:
  - the `defaults([... :destroy])` on each resource;
  - `Ash.destroy` in `duplicates_controller.ex`;
  - `DELETE /api/agencies/:id`.
- Each resource has:
  - `:read_archived`, which sees archived rows;
  - `:unarchive`, which restores a row;
  - `:purge`, a real delete for test fixtures. It's unguarded until step 4's admin policies, like `destroy` today.
- **A parent with live children can't be archived**, as the `NO ACTION` foreign keys refused before. The `NoLiveChildren` validation names the children it found, and both delete endpoints report the refusal as they did before. A parent whose children are all archived can be archived. `:unarchive` refuses while a parent is archived (`NoArchivedParents`).
- **Re-scraping an archived record:**
  - an archived case, notice or offence keeps its unique index, so the scraper's create fails and the session counts it as an error. A deliberate delete isn't undone by a re-scrape. A quieter "skip archived" path across the scrapers' 21 duplicate handlers is parked;
  - archived offenders and legislation leave their unique indexes (`… AND archived_at IS NULL`), because both are find-or-create: an archived row would otherwise block every later case or notice that names them. `:unarchive` then fails if a live row has taken the identity.
- **Raw SQL bypasses the archive filter**, so it filters archived rows itself: `metrics.ex`, the `computed_breaches_summary` fragments in `case.ex` and `notice.ex`, and `mix populate_legislation_aggregates`. The offender merge's `update_all` deliberately doesn't, so it moves archived children too.
- `public` has the same `archived_at` column, because the same migrations build it. The Publish job never copies an archived row there: it really deletes the row from `public`, so tenants never see it.
- Step 3 owns this; step 6 owns the Publish side.

**What a release does:**

1. **Draft, which freezes the batch.**
   - **Change tracking per table:** cases, notices, offenders, offences, legislation and agencies all have `updated_at` (checked against the snapshots on 2026-11-28). An archive sets `updated_at` as well as `archived_at`.
   - **The draft selects** every shared-table row in `workbench` whose `updated_at` is later than the last published release's watermark, **plus** every row whose hold is `cleared` but not yet released, whatever its `updated_at`.
   - It leaves out every row whose hold is still `active`.
   - **Metrics** aren't drafted (see "Metrics" below).
   - For each row it writes a `release_items` record: `release_id`, `table`, `row_id`, `op` (upsert or delete), a **frozen copy of the row** (JSONB), and its sha256.
   - The release records its watermark, which is the latest `updated_at` among its items.
   - Scraping and curation carry on in `workbench`. Anything that changes after the draft goes into the next release.
2. **Automated checks** run against the frozen `release_items`, not the live tables. Any **blocker** check failing stops the release:
   - **Counts:** new, changed and deleted rows per table. Deletions above a set share of the table, 5% to start, are a blocker.
   - **Validity:** every frozen row passes its Ash validations. Required fields are present: agency, offender and dates.
   - **Integrity:** no orphan offenders, offences or legislation links, checked across the batch plus `published`.
   - **Duplicates:** `DuplicateDetector` finds none in the batch.
   - **Review queues:** no pending `OffenderMatchReview` touches the batch.
   - **AI:** enrichment output in the batch has a passing `EnrichmentValidation`.
   - **Regressions:** for each changed row, the diff against `public` is checked against a field list. The list is versioned with the check set:
     - **Warn** when any of these change on an existing row: the regulator's reference or id, the agency, the offender (name or link), the offence or decision dates, the fine or costs amounts, the notice type or outcome, or the legislation link being removed.
     - **Pass** for any other field change, for example enrichment and AI summaries, added legislation links, URLs, `updated_at`, and the matching metadata.
     - **The sample shown to a human:** 50 changed rows per table, or all of them when fewer have changed, chosen at random with the seed stored on the release.
3. **Approval: automatic by default** (Jason, 2026-11-28).
   - Each check returns **pass**, **warn** or **block**.
   - **All pass:** the release is approved automatically, recorded as `approved_by: "auto"` together with the version of the check set.
   - **Any warn**, for example deletions above 1% but below 5%, or a field change that isn't on the allowed list: the release waits on `/admin/releases` for a human to approve or reject it.
   - **Any block:** the release stops at `checks_failed`.
   - The page shows the counts, the check results and a sample diff for every release, including the automatic ones.
   - A human approval records the approver's actor (§4.6).
   - Approval, automatic or human, re-hashes the release's items, so it applies only to the exact batch that was checked.
4. **Publish.**
   - A `PublishRelease` Oban job applies the **frozen copies** in `release_items` to `published`: upserts, and real deletes for tombstones.
   - It does this in **one transaction** with Ash bulk actions.
   - Before each write, it stores the `published` row's before-image on its item.
   - It then marks the release published.
   - Tenants and Electric see one ordinary transaction.
5. **Rollback.**
   - A `RollbackRelease` job restores the before-images of release N in one transaction. It's only allowed on the newest published release; anything older is refused.
   - It writes an **`active` hold** in `release_holds` for every `row_id` in the release.
   - **Holds clear only by an explicit admin action** (`clear_hold`, recorded with the actor). A scraper or job writing to the row does *not* clear it. A re-scrape of bad data stays held.
   - A cleared hold makes the row eligible for the next draft whatever its `updated_at` (step 1), so no held row is lost behind the watermark.
   - Older problems are fixed forward, or with point-in-time recovery.

**As built (v1.12, step 6a; session `2026-11-30-admin-split-releases-draft`):**
- **Resources** (`lib/ehs_enforcement/enforcement/releases/`), in the `Enforcement` domain, with the admin-only policies:
  - `Release`: `status` (the lifecycle above, plus `rejected`), `watermark`, `items_hash`, `counts`, `check_results`, `check_set_version`, `sample_seed`, and who drafted, approved or rejected it and when;
  - `ReleaseItem`: `source_table`, `row_id`, `op`, the frozen `row`, its `sha256`, and `before_image` (for 6b). It has no update action;
  - `ReleaseHold`: `source_table`, `row_id`, `status` (`active` or `cleared`), the `release_id` that made it, `released_in_id` (set by 6b), and who cleared it and when.
- **Only a person** (an admin actor) approves, rejects or clears a hold. Status preconditions check the stored status (`Validations.StatusWas`).
- **The draft** (`Releases.draft/1`):
  - it refuses while a release is open (draft, checking, awaiting_approval, approved or publishing) and refuses an empty batch;
  - it reads the six tables through `:read_archived`, parents first;
  - the frozen row is every attribute, as JSON. The hash is sha256 over a sorted-key encoding, so it survives the JSONB round trip;
  - `items_hash` is sha256 over `table:row_id:sha256` lines in order;
  - the watermark never drops below the last published one;
  - it runs in one transaction with a 2-minute timeout.
- **The checks** (`Releases.Checks`, set v1) read `public` through `Published.with_published/1`. That function sets `search_path` to `public, extensions` for the call, then sets the old one back (needed inside the test sandbox's transaction).
  - **Validity** casts each field to its Ash type and requires:
    - for a case: an agency, an offender and `offence_action_date`;
    - for a notice: an agency, an offender, and `notice_date` or `offence_action_date`;
    - for an offence: legislation, and a case or a notice.
  - **AI** counts a validation rated 3 or more as passing.
  - **Duplicates** reports any `DuplicateDetector` group with a member in the batch.
  - **Regressions** watches the fields in `Checks.Regressions.watched/0`.
- **Approval.** `Releases.run_checks/2`, then `approve/2` or `reject/2`. An automatic approval re-hashes too: a mismatch makes it `checks_failed`, with a `hash` block.
- **The dev dry run** (2026-11-30, all of workbench, 92,287 items, 227 MB):
  - the draft took about 33 s, the checks about 34 s, and the run peaked at about 1.1 GB of VM memory;
  - six checks passed. **Validity blocked**: 267 cases (NRW 136, ORR 72, MCA 39, CAA 20) have no `offence_action_date`, and 60 notices have no date at all;
  - `public` was unchanged. The release stays as evidence, at `checks_failed`.
  - The first real release (6c) needs those rows fixed, or a check-set v2 that relaxes the rule.

**As built (v1.13, step 6b; session `2026-11-30-admin-split-releases-publish`):**
- **`:publish`** (the Spark fragment `Releases.PublishAction`, on the six shared resources) is a create with a `row` argument, `upsert?` on the primary key, and `upsert_fields(:replace_all)`. `ApplyFrozenRow` force-sets every attribute, so the published row equals its frozen copy, `id` and timestamps included. It writes no AshEvents event (it's not in any `only_actions`), and the resources' `NoLiveChildren` validations are destroy-only.
- **The lifecycle:**
  - `approve` (or auto-approval) enqueues `Workers.PublishRelease`;
  - `:start_publishing`, then `:mark_published` or `:mark_failed` (with `error`);
  - `:mark_rolled_back`, which only an admin can run;
  - `:record_checks` takes only the checks' outcomes.

  A partial unique index (`releases_one_open`) allows one open release; the draft reports a clash as `{:release_open, …}`.
- **Publish** (`Releases.Publish`) runs one transaction with a 10-minute timeout:
  1. it re-verifies the hashes, in case an item changed after approval;
  2. it stores each item's `before_image`: the published row as frozen JSON, nil when the row is new;
  3. in `public` (`with_published`), through `Releases.Apply`: upserts parents first, `:purge` of tombstones children first, then `Metrics.refresh_all_metrics/1`;
  4. back in `workbench`: `released_in_id` on the carried cleared holds, then `:mark_published` (`published_at`).

  An error rolls everything back, and the release is marked `failed` afterwards. A failed release is closed, so the next draft carries the same rows again.
- **Rollback** (`Releases.Rollback`) takes an admin actor and the newest published release (by `published_at`).
  1. In one transaction, it upserts every non-nil before-image, parents first (reverting changed rows and restoring deleted ones). Then it purges each upsert with no before-image, children first, and rebuilds the metrics.
  2. It writes an active hold for every item, then `:mark_rolled_back`.
  3. The release before it then becomes the newest published, and can be rolled back in turn.
  4. `request_rollback/2` enqueues `Workers.RollbackRelease`, which runs as the admin who asked.
- **The jobs** use the `releases: 1` Oban queue, with one attempt each and unique on `release_id`.
- **`with_published/1`** restores `search_path` only on success. On a raise, the rollback undoes `SET LOCAL`, and restoring on an aborted transaction would hide the real error.
- **For 6c:**
  - the first full Publish writes before-images one item at a time, so time it;
  - the metrics refresh logs Ash "missed notifications" warnings inside the transaction.

**As built (v1.14, step 6c; session `2026-11-30-admin-split-releases-ui`):**
- **The admin API** (`Api.Admin.ReleasesController`, admin image only, refused without an admin actor):
  - `GET /api/admin/releases` (the newest 50), `POST /api/admin/releases` (draft);
  - `GET /api/admin/releases/:id`, with `Releases.sample/3`: up to 50 items per table, the same ones every time (ordered by md5 of the row id and `sample_seed`), each beside the published row it replaces (the `before_image` once published, else the live published copy);
  - `POST …/:id/checks`, `/approve`, `/reject`, `/rollback` (a job);
  - `GET /api/admin/release-holds` and `POST /api/admin/release-holds/:id/clear`.

  Draft and checks run inside the request, about 30 s each on the full data.
- **The page** `/admin/releases` (the admin app): the history, the active holds, and a release's checks, item counts, sample diff and the actions its status allows, with an inline confirm. It polls while checks or Publish run.
- **Dates:** a case's action date falls back to its hearing date (NRW, ORR, MCA, as CAA and OPSS already did). The OPSS, NRW, CAA and MCA parsers read the dates they missed. Existing rows were fixed in place by `mix ehs.backfill_dates` (dry run by default; `--apply`, `--archive FILE`), never by a re-scrape, because NRW and OPSS ids embed the date.
- **The check set:**
  - **v2:** duplicates finds every same-name offender of the batch, not the first 500;
  - **v3:** integrity judges a published child the batch upserts by its own row, so an offender merge passes.
- **Before-images** go in as one bulk upsert per 500 items (`ReleaseItem :store_before_image`, which can change only `before_image`).
- **The first full release in dev** (`d0f800b1`):
  - 92,287 items;
  - counts and regressions warned, so a person approved it;
  - Publish took 121 s;
  - `public`'s live counts equal `workbench`'s for all six tables, and Electric serves the published rows.
- **Open:**
  - ~~peak memory: draft 1.8 GB, checks 2.6 GB, and 4.3 GB with Publish in the same VM~~ *(v1.22: fixed by #38, session `2026-12-02-release-streaming`. Draft, checks, Publish and Rollback read a chunk at a time (`Releases.Chunks`, 1,000 rows by keyset); the duplicates check reads only the groups that can touch the batch. At 87,000 rows the peaks over each phase's start are draft +150 MB, checks +341 MB, Publish +118 MB (were +1,419, +1,689 and +2,042), by `releases/memory_test.exs`, `mix test --only memory`. A 1g limit for the admin container is enough for a full release; the admin duplicates page still reads whole tables)*;
  - the offender normaliser's drift (`ltd` / `limited`) can still mint a twin. The duplicates check now blocks it;
  - Publish's metrics refresh logs 51 "missed notifications" warnings. Nothing subscribes to them, so they're accepted.

**Metrics** are derived, not curated. The refresh deletes and rebuilds every row (`metrics.ex:322-325`). So metrics never go through `release_items`:
- the Publish job **recomputes them inside its own transaction**, after the upserts, with `search_path = public`, so the published metrics always match the published data;
- the weekly cron keeps refreshing the workbench metrics for the admin dashboard.

**Why auto-release is safe enough here:** enforcement's records are simple and append-mostly (cases, notices, offenders). The checks cover the ways a scrape goes wrong: mass deletion, missing fields, orphans, duplicates and unreviewed matches. Only the newest release can be rolled back.

**Tightening the gate:** the check set is versioned. Until it has run clean on real releases, it starts strict (any warn holds the release), and it's relaxed only by a code change, which goes through review.

**Backups:** point-in-time recovery (pgBackRest or WAL-G to a Hetzner Storage Box), with a restore test, in place before the admin image writes in prod.

### 4.5 The dev database and schema changes

- **Schema flows dev → prod.** Schema changes are made in dev as Ash migrations, reviewed, and released in the images. Each migration runs twice, once per schema (§4.3). In prod they're applied by the admin image's migrate step (`scripts/deployment/deploy-prod.sh --migrate`). The tenant image never migrates.
- **Data flows prod → dev only.** The dev DB is refreshed from the latest prod backup by a restore script with Jason's go. That replaces `scripts/development/copy-prod-data.sh`, whose host is a placeholder.
- **Dev data is disposable.** Nothing in dev is the only copy of anything, which removes the 2025-12-17 failure mode.
- **Dev can still scrape** into its own `workbench`, preferably from fixtures, and test releases into its own `published`.
- **Changes to shared tables** reach both schemas from the same migration file, through the two passes. Electric invalidates the shapes of a changed table, and clients refetch. Each release note says which shapes refetch.
- **Destructive schema changes** (drops, type changes) are done in two steps: add the new column, release, then drop the old one in a later version.

### 4.6 Access and admin identity (decided: oauth2-proxy with GitHub)

Jason decided this on 2026-11-28. Tailscale was dropped: Jason doesn't want access to go through the Tailscale app. Cloudflare Access was the runner-up, set aside because it needs the DNS on Cloudflare and a third party in the path. Both comparisons are in the session doc.

**Requirements (unchanged):**
1. Nothing reaches the admin image from the internet without an identity check that the image doesn't make itself.
2. Every request carries a verified admin identity.
3. A plug turns that identity into an Ash actor, `%EhsEnforcement.Admin.Actor{login, role: :admin}`. Policies authorise only that actor, and every admin Ash call passes `actor:`.
4. Dev and test use a stand-in identity. Negative tests cover a missing identity, a forged identity and a login that isn't on the allowlist.

**The design:**
- **Hostname:** **`admin.enforcement.sertantai.com`** (Jason, 2026-11-28), served by the stack nginx with TLS. The GitHub OAuth app's callback is `https://admin.enforcement.sertantai.com/oauth2/callback`.
- **The proxy check:** nginx `auth_request` asks an `oauth2-proxy` container on every request, `/oauth2/*` included.
  - oauth2-proxy uses its GitHub provider, a GitHub OAuth app whose callback is on the admin hostname, and `--github-user=<allowlist>`.
  - Its session cookie is scoped to the admin hostname only, `Secure`, `HttpOnly`, `SameSite=Lax`, and expires after 12 hours.
- **Headers:**
  - nginx **removes any client-supplied** `X-Auth-Request-*` and `X-Admin-Proxy-Token` headers;
  - it then sets `X-Auth-Request-User` and `X-Auth-Request-Email` from the `auth_request` response;
  - and it sets `X-Admin-Proxy-Token`, a shared secret that only nginx and the admin app know.
- **Network isolation:** the admin container publishes **no host port**. It sits only on an `internal: true` Docker network that it shares with nginx and oauth2-proxy, plus the DB network, so nothing but nginx can reach it.
- **In-app check** (`plugs/admin_gate.ex`):
  - require `X-Admin-Proxy-Token` to match, using a constant-time compare;
  - require `X-Auth-Request-User` to be in `ADMIN_GITHUB_LOGINS`. This second allowlist sits behind oauth2-proxy's own;
  - then build the actor. Any failure is a 403, logged without the header values.
- **SSE:** the scrape-progress stream passes through the same `auth_request`. nginx needs `proxy_buffering off` for that location.
- **The agent route** (`/api/agent/*`, MCP phase 5, not built now): it's the one location with `auth_request off`. The admin app checks a service token from sertantai-auth (auth#23) there, audience-bound to enforcement-admin, and builds an `:agent` actor with narrower policies than `:admin`. Agent writes land in `workbench` and still go through releases.

**The actor comes before the gate.** Step 4 builds the `Admin.Actor` module, the policies on every admin resource and action, and `actor:` on every admin call:
- the resources: Case, Notice, Offender, Offence, Breach, Violation, Legislation, Agency, Metrics, ScrapeSession, ScrapedCase, ProcessingLog, ScrapingConfig, Enrichment, EnrichmentValidation, OffenderMatchReview, Event and the release resources;
- the controllers: the admin halves of cases, notices, offenders, offences and agencies, plus the admin, scraping, duplicates, match-reviews and SSE controllers.

A **stand-in plug** builds the actor from a configured login. It's allowed only in the dev and test environments. Step 8 swaps in `admin_gate.ex`, and the policies don't change.

*(v1.8: built in step 4a, session `2026-11-29-admin-split-policies`.)*
- **The resources are 16:** Breach and Violation don't exist, and the release resources are step 6's. Case, Notice, Offender, Offence, Legislation, Agency and Metrics take `Admin.PublishedPolicies`; OffenderMatchReview, Enrichment, EnrichmentValidation, ScrapeSession, ProcessingLog, ScrapedCase, ScrapeRequest, ScrapingConfig and Event take `Admin.Policies`. Both are Spark fragments, each with one `policy always()`: an admin or system actor, plus, on the published resources, `TenantPublicRead` (tenant image, nil actor, reads only). The checks match the struct's role exactly, so a hand-built `%Actor{role: :tenant}` is refused.
- **The stand-in:** `Plugs.AdminStandIn` reads `:admin_stand_in_login` (`"dev-admin"` in dev, `"test-admin"` in test, unset in prod). It's compiled into the `:api` and `:admin_sse` pipelines only in the admin image. `Plugs.RequireAdminActor` follows it: any request without an admin actor gets 403 `{"success": false, "error": "forbidden"}`, logged without header values. So until step 8, the prod admin image refuses every API request.
- **`:when_requested` in Ash 3.7 authorises whenever the `:actor` key is present, even as nil**, and a soft destroy always sets it. So deep code that may run with no actor threaded down passes `Admin.Actor.opts(actor)`, never `actor: actor`. 4c replaces those with real actors.
- *(v1.10, step 4c, session `2026-11-29-admin-split-actor-sweep`.)* Both images are `:by_default` (`config/config.exs`), so a call with no actor is refused. Every call carries a real actor, threaded from the request or defaulted at the entry point to a system actor, and `Admin.Actor.opts/1` is deleted.
- **Bypasses that remain:** AshEvents writes its event row with `authorize?: false`, and the archival validations count children with `authorize?: false`.

*(v1.16, step 8a, session `2026-12-01-admin-split-gate`.)* **As built:**
- **`Plugs.AdminGate`** (`plugs/admin_gate.ex`) checks exactly one `x-admin-proxy-token` against `:admin_proxy_token` with `Plug.Crypto.secure_compare/2`, then exactly one `x-auth-request-user` against `:admin_github_logins`, case-insensitively. An unset or empty token, or an empty allowlist, refuses everything. It sets `Actor.admin(login)` and the Sentry user id (the login), or nothing, logging the reason only; `RequireAdminActor` then gives the 403.
- **The choice is compile-time:** the router plugs `:admin_actor_plug` in `:api` and `:admin_sse`. `config/prod.exs` sets `AdminGate`; `config/dev.exs` and `config/test.exs` set `AdminStandIn`.
- **Runtime:** `config/runtime.exs` (prod, `ENFORCEMENT_ROLE=admin`) raises without `ADMIN_PROXY_TOKEN` (at least 32 bytes) or a non-empty `ADMIN_GITHUB_LOGINS` (comma-separated).
- **The contract for step 8d's nginx:** on the admin vhost, clear the client's `X-Auth-Request-User`, `X-Auth-Request-Email` and `X-Admin-Proxy-Token`; set `X-Auth-Request-User` from `auth_request`'s `$upstream_http_x_auth_request_user`, and `X-Admin-Proxy-Token` to the shared secret (the same value as the container's `ADMIN_PROXY_TOKEN`). The gate reads only the user header; the email isn't used.

**Enforcement's own GitHub OAuth** (AshAuthentication, `GITHUB_ALLOWED_USERS`, the collaborators-API check) is **retired in step 4** (Jason, 2026-11-28), because oauth2-proxy replaces it.

*(v1.9: retired in step 4b, session `2026-11-29-admin-split-retire-login`.)* The `Accounts` domain, the auth routes, `/api/user`, `AuthHelpers`, `FlexibleAuth`, `:load_from_bearer`, the `GITHUB_*` and `token_signing_secret` config and the `ash_authentication` deps are removed, and the three tables are dropped. `JwtAuth` and `LoadFromCookie` stay: they verify the hub's JWT for the Electric gatekeeper.

### 4.7 The frontend split

- **One SvelteKit tree, two builds.** `vite.config.ts` reads `APP_ROLE` at build time and sets `files.routes` (in `svelte.config.js` until SvelteKit 3, 2026-12-06, #48):
  - **tenant:** `src/routes`, holding the public and tenant pages;
  - **admin:** `src/routes-admin`, which `/admin/*` moves into.
- Shared code stays in `src/lib`. Admin-only lib code (`lib/query/{admin,cases-edit,…}.ts`, `stores/{scrapeSessions,sse}.ts`) moves to `src/lib/admin/`, and a lint rule stops tenant routes importing it.
- `PUBLIC_APP_ROLE` lets the shared layout hide the admin chrome.
- **Admin shapes** (v1.6). `/admin/scrape-sessions` syncs `scrape_sessions` through Electric (`sync.ts:353`). After the move that table lives in `workbench`, which Electric can't read, so the shape returns 503. Step 5 moves that page to the admin API and SSE (it already has `ScrapingSSEController`), or gives the admin image an Electric of its own on `workbench`.
- **The tenant build** stays adapter-static, with prerendering, served by the stack nginx as today. `npm run check:prerender` keeps passing.
- **The admin build** is adapter-static too, served by the admin Phoenix (`Plug.Static` from `priv/static/admin`) on the admin hostname, behind the same nginx and oauth2-proxy gate.
- **As built (v1.11, step 5):**
  - **The config.** `vite.config.ts` (the `sveltekit()` options; SvelteKit 3 reads no `svelte.config.js`) reads `APP_ROLE`, which defaults to `tenant`. `admin` sets `files.routes: 'src/routes-admin'`, its own Vite `cacheDir` (Vite 8 locks a second dev server out of a shared one), `outDir: '.svelte-kit-admin'`, `files.assets: 'static-admin'` (its `robots.txt` disallows everything) and adapter-static output `build-admin`, as an SPA: `ssr = false`, no prerender, fallback `200.html`.
  - **The scripts:** `build:admin`, `dev:admin` (:5179) and `check:admin` (`tsconfig.admin.json`).
  - **The pages** moved to `src/routes-admin/admin/`, so their URLs and links are unchanged. The admin root `/` redirects to `/admin`, and the edit pages return to `/admin`, because `/cases` and the other lists are tenant pages.
  - **Admin-only lib code** is in `src/lib/admin/{query,stores,components}`. An ESLint `no-restricted-imports` rule bans `$lib/admin` in `src/routes/**` and the rest of `src/lib/**`.
  - **Scrape sessions.** `syncScrapeSessions` is gone from `sync.ts`, the import that put admin code in every tenant page. `/admin/scrape-sessions` polls `GET /api/scraping/sessions` every 5 s, and its progress still comes over SSE.
  - **`PUBLIC_APP_ROLE` isn't used:** the shared root layout has no admin chrome to hide; each app has its own root layout.
  - **Dev:** the backend's CORS allows http://localhost:5179, and `sert-enf-start` and `sert-enf-stop` handle both dev servers.
  - **Serving `build-admin`** from the admin Phoenix: done in step 8a (v1.16), below.
  - **Left for step 6:** admin pages that read Electric, such as `/admin/agencies` and the edit pages' stores, still see the `public` copy.

- **Serving `build-admin` (v1.16, step 8a):**
  - the Dockerfile's `admin_spa` stage (Node from `.tool-versions`) runs `npm ci` and `npm run build:admin` only for `ENFORCEMENT_ROLE=admin`, with the `PUBLIC_*` values as build args (`PUBLIC_API_URL` empty: same origin), and copies `build-admin` into `priv/static/admin`. The tenant image gets an empty directory. `.dockerignore` keeps `frontend/.env*` and local builds out;
  - the admin endpoint serves `/_app/*` and `robots.txt` (disallow all) from it with `Plug.Static`, before the shared static files, and `Plugs.AdminSpa` answers `GET`/`HEAD` of `/admin` and `/admin/*` with `200.html` (through `Plug.Static`, a fixed path). The SPA's assets are at `/_app`, not under `/admin`, because the build's base path is `/`;
  - `/` on the admin host is still `PageController :home`; the SPA lives at `/admin`.

### 4.8 Scrapers

- They stay in the admin container on the VPS.
- **Lifeline:** add `Oban.Plugins.Lifeline` (it isn't configured today; `config/config.exs:108`) so that jobs orphaned by a restart are rescued.
- **The fallback:** a regulator that blocks the VPS gets a PC worker. It's an admin-image node that runs only that regulator's queue. It reaches the prod Postgres through an **SSH tunnel** (the way legal applies its deltas), with a DB role limited to `workbench`. Its results still go through releases.
  - **As decided for HSE (v1.19, 2026-12-02):** a raw pull, not an admin node. HSE's registers refuse the VPS (an Azure Front Door rule; `.claude/reviews/2026-12-02-hse-vps-review.md`).
    - `tools/hse-pull` (Rust, on the PC) stores HSE's JSON, unchanged and gzipped, at `/var/mnt/ssd/sertantai-enforcement/hse-raw/`, with an `index.jsonl` of new and changed files. It's backed up to the NAS.
    - The admin app parses the store with the existing HSE processors into `workbench`: dev reads it directly; prod gets an rsync of the store, mounted read-only into the admin container (8d).
    - The fetch and the parse are separate, the way legal keeps legislation.gov.uk's XML, so a re-parse never fetches again. No prod DB credentials leave the VPS.
    - **The transfer (v1.20, 2026-12-02; session `2026-12-02-hse-from-prod`):**
      - `hse-pull push` (or `--push` after a run) rsyncs the store over SSH to `/home/jason/sertantai-data/enforcement/hse-raw/` on the VPS;
      - it goes in two passes, the files first and `index.jsonl` last, and never deletes;
      - the key is held to that folder by `rrsync -wo -no-del` (write-only, no deletes, no shell);
      - the stack mounts the folder read-only into the admin container only, as `HSE_RAW_STORE`, by a stack brief;
      - the loader is its own session (`2026-12-03-hse-raw-load`).
    - **The loader (v1.21, 2026-12-03; session `2026-12-03-hse-raw-load`):**
      - `Scraping.Hse.RawLoader` reads `index.jsonl` from a byte offset kept in `Scraping.RawStoreCursor` (a `workbench` table; the store is read-only). It loads each case and notice it names through the existing HSE processors, with no HTTP call. A case or notice that already exists is updated;
      - the admin image runs it hourly: `Case`'s scheduled action `:load_hse_raw` (`20 * * * *`), one batch of up to 2,000 index lines. With no `HSE_RAW_STORE`, it skips;
      - the live HSE scrapes (`:scheduled_scrape_hse`, `:weekly_scrape_deep`) are switched off, not deleted. `config :ehs_enforcement, :schedules_off` drops their workers from the crontab, because AshOban's `:paused` needs Oban Pro. The manual live scrape in `/admin` still works in dev;
      - `mix hse.raw_load [--from-start]` loads or reloads by hand.
    - Asking HSE to allow the VPS goes ahead separately.

### 4.9 Why not legal's model

- A1 and A2 don't solve use away from the PC.
- They'd add a manual push that enforcement doesn't need.
- Heavy runs already strain the PC, according to legal's build lane.
- B1 with a release gate meets all 12 criteria. Its only weak point is the scraper IP, which step 8 tests.

### 4.10 Proof against MCP and an AI-friendly API

NL Query is retired (Jason, 2026-11-28). AI use moves to the user's own client, through an MCP server and a documented JSON API, following `docs-dev/ai/research-mcp-client-pattern.md`. **Access is for signed-in account holders only.** The data is free to anyone with an account, but it is never an open API: open APIs attract too much traffic (Jason, 2026-11-28). This replaces the research doc's anonymous phase 1.

**What the use needs, and how this design provides it:**

| Need (MCP spec 2026-07-28; research §3, §7) | How the design provides it |
|---|---|
| A read-only tool surface over curated data | The tenant image serves `/mcp` (`ash_ai`, a new dependency) over `published`. The tools are the same Ash read actions the UI and the JSON API use, so there's one set of policies |
| An AI-friendly API for scripts and agents that aren't MCP | `ash_json_api` (already a dependency) exposes the same read actions at `/api/v1`, with a generated OpenAPI spec |
| Auth: an OAuth 2.1 resource server, RFC 9728 metadata, audience-bound tokens, no passthrough | The tenant image publishes `/.well-known/oauth-protected-resource`. An `:mcp` pipeline verifies sertantai-auth's token through JWKS (EdDSA, kid, iss and exp, **`aud` = the enforcement MCP resource**) and builds the same tenant actor as the cookie path. The cookie routes reject MCP-audience tokens, and `/mcp` rejects cookie-session tokens |
| Signed-in only; bounded load | No anonymous route. Hammer (already a dependency) rate-limits per `sub` and per org. Page sizes are capped. A `stats` tool answers aggregate questions without paging |
| Stable, citable answers | Each response carries `release_id` and `published_at` (§4.4). An answer can say "as of release N", and a re-asked question gets the same data until the next release |
| Prompt-injection hygiene | Only tools over `published` are read-only. Scraped text is returned as data fields, never as instructions. No write tools in the tenant image |
| Agent curation later (phase 5) | Write tools live only in the admin image, behind `/api/agent/*`, with service tokens (§4.6). Agent output lands in `workbench` and goes through the release checks like any scrape |

**What the proof found** (step 2, v1.5):
- `ash_ai` ≥ 1.0.3 needs Ash ≥ 3.33, and the app is on 3.7.6. The proof used 1.0.2. The real build needs the Ash upgrade first, which overlaps #12.
- No attribute is `public? true`, so `ash_json_api` and `ash_ai` expose only `id`. Choosing each resource's public fields is the published contract.
- The default `:read` isn't paginated, so the cap needs a paginated read action for the API and the tools.
- The generated tool description is generic ("Call the read tool"). Small models do better with described tools and typed arguments.

**What this depends on:** sertantai-auth acting as the OAuth 2.1 authorisation server (auth#23: metadata, PKCE, client registration, a `resource` audience per service). **The MCP server and `/api/v1` are built only once auth#23 is ready, with no interim auth path** (Jason, 2026-11-28). The step 2 proof uses a test token signed by a test key. That only proves the design fits; it's never deployed.

**The proof, before building.** It's part of the step 2 spike, so it runs before any step that writes:
7. In a tenant-role build on the spike branch, an `ash_ai` `/mcp` endpoint serves one read tool (`search_cases`) over `published` to MCP Inspector and Claude Code, using a test token signed by a test key.
8. The same action is served through `ash_json_api` at `/api/v1/cases`, with an OpenAPI document.
9. A request with no token, an expired token or a wrong-audience token gets a 401 with a `WWW-Authenticate` header that points to the resource metadata. No anonymous read succeeds.

If 7–9 can't pass without changing the schema design, the session stops and goes back to Jason, the same as a failure of criteria 1–6.

### 4.11 Tenant auth (v1.15, step 7)

Decided with the step 7 plan (Jason, 2026-11-30), after sertantai-auth answered the token questions. SIF, in prod, was the reference implementation.

- *(v1.23: D1 and D2 are superseded. Electric is removed; the SPA reads `GET /api/tables/:table` and `GET /api/notices` through `authFetch`.)*
- **D1. Electric goes only through Phoenix.** `GET /api/electric/v1/shape` (`Api.ElectricProxyController`) sits behind each image's read pipeline. Electric requires `ELECTRIC_SECRET`, which only Phoenix holds and sends upstream as a query param. The gatekeeper (a `Phoenix.Token` nothing verified) is deleted. In step 8, stack nginx drops `/electric/`.
- **D2. The proxy owns the table, the params and the secret; Electric's parser owns the `where`.**
  - `table`: exactly one of `cases, notices, offenders, offences, legislation, agencies`.
  - `where`: at most 2,000 bytes and no `;`. There's no keyword denylist, which would refuse real search terms. Electric accepts single-table expressions only, with subqueries off.
  - Forwarded params: exactly what Electric client 1.1.5 sends (`table, where, params[n], columns, offset, handle, live, cursor, replica, expired_handle, log, live_sse`). Anything else, `secret` included, is dropped.
  - Responses: `electric-*`, `content-type` and `etag` are forwarded; `cache-control` is made `private`; `vary: cookie, authorization` is added. An upstream failure is a fixed 502.
  - Published data is the same for every signed-in user, so a `where` can only narrow what the user may already read in full.
- **D3. Who may read:** any valid hub session with a UUID `org_id`. There is no `apps.enforcement` gate; auth plans none.
- **D4. The token checks** (`Plugs.JwtAuth`, `Auth.JwksClient`):
  - EdDSA only (`verify_strict`); the header must carry a `kid`. Held keys are read from ETS without waiting; an unknown kid refetches the JWKS once, at most once a minute, then fails.
  - `exp` is required and past means 401, with no leeway; `nbf` has 60 s; `iss` must start with `AshAuthentication` (only the prefix is stable).
  - `act` or `purpose` present gives 401 (socket tickets, magic links).
  - `sub` (with `user?id=` stripped) and `org_id` must be UUIDs; `role` must be one of `owner, admin, member, viewer`.
  - `aud` is checked only when `:jwt_audience` is set; it's nil until auth#23 gives services audiences.
  - With no keys (auth unreachable since boot), every token is refused: it fails closed.
  - Any `Authorization` header decides alone; otherwise the `sertantai_token` cookie is used. `RequireOrigin` gives 403 to an unsafe-method cookie request whose `Origin` isn't the frontend's.
- **D5. Consent leaves step 7.** The tenant is read-only and has no consent server path; the banner stays client-side.
- **D6. The tenant actor** is `EhsEnforcement.Tenant.Actor{sub, org_id, role}`. `Admin.Checks.TenantRead` passes only a `Tenant.Actor` on a read, so a nil actor no longer reads.

**The SPA** (`frontend/src/lib/auth/`, ported from SIF): `authFetch` sends the cookie and holds no token. On a 401 it refreshes once through the hub's `/api/auth/refresh` (single-flight; a 409 means another tab refreshed) and retries. If that fails, it clears the session store and the `ehs-enforcement-*` localStorage collections, then goes to the hub's `/login`. The Electric shapes use it as their `fetchClient`. `/auth/callback` takes no token and keeps only a same-origin `dest`. The env is `PUBLIC_HUB_URL` and `PUBLIC_HUB_API_URL` (`frontend/.env.example`); `PUBLIC_ELECTRIC_URL` is gone.

## 5. Effects

### On the issues

- **#15, smaller.** It covers tenant read access only:
  - the cookie JWT: key chosen by kid, the iss and aud checks, the `act` rejection;
  - sign-in required on every API read;
  - an actor from the claims, and read-only policies on `published`;
  - a server-side `where` in the gatekeeper;
  - removing `set_current_org_id`;
  - frontend credentials and refresh.

  The question of how the tenant app recognises its admin goes away.
- **#13.** It's a frontend bug. Fix it as before, and it ships in the admin build.
- **#16.** One version, two images.
- **#17.** MCP and the JSON API in the tenant image over `published` (§4.10). They're proven in step 2, and **built only after #15 and auth#23**, with no interim path. The research doc's anonymous phase 1 is dropped. NL Query is retired.

### On the other apps

- **Legal and compliance:** nothing changes here. The pattern (a hosted admin, schemas by owner, gated releases) would also cover their friction. That's for Jason to decide in a separate session.
- **The hub:** gate the Enforcement tile with `apps.enforcement` after #15.
- **Auth:**
  - register enforcement in `app_services`;
  - fix the stale enforcement entries in auth's port doc;
  - no new role;
  - auth#23 (the OAuth 2.1 authorisation server, and service tokens) is needed before real MCP clients and the agent route.
- **The stack:**
  - the two enforcement containers and the three DB roles;
  - point-in-time recovery for the enforcement DB;
  - the admin hostname, oauth2-proxy, the GitHub OAuth app and the internal Docker network (§4.6);
  - nginx keeps only the tenant routes, and `/electric/` is checked;
  - the JWKS URL becomes `http://sertantai-auth:4001`.

## 6. Migration outline

Each step gets its own plan and session first, with the files, tests and runs listed there. **"Jason's go"** marks every run that writes to a database or touches prod. Approving a step's plan doesn't count as that go.

| # | Step | Main files | Done when | Needs Jason's go |
|---|---|---|---|---|
| 1 | Compile-time role: the router, Oban and the supervision children by role; **no tenant browser scope** (v1.3, §4.3); split the mixed controllers into `Api.Admin.*`; CI for both roles (a role matrix) | `config/config.exs`, `role.ex`, `router.ex`, `application.ex`, `controllers/api/*` and `api/admin/*`, `Dockerfile`, `build.sh --role`, `.github/workflows/ci.yml`, `test/test_helper.exs` | Both CI legs pass their tests. The tenant leg shows every admin path from §4.2 unrouted. No new compile warning in a changed file (the full `--warnings-as-errors` is #19) | none (test sandbox only) |
| 2 | ✅ **Done 2026-11-28, all 9 passed** (session `2026-11-28-admin-split-schema-spike`). **Spike:** the schema move and the per-role search_path, the two migration passes, the Publish pattern, Electric grants; **the MCP and JSON API proof** | throwaway branch: `release.ex`, a move script, two DB roles, an `/mcp` route, `ash_json_api` | The 6 criteria in §4.3 and criteria 7–9 in §4.10 pass. **If any fails, stop and go back to Jason** | **making the copy of the dev DB** (a read of the dev DB into a new scratch DB) |
| 3 | **3a ✅ done 2026-11-29** (session `2026-11-28-admin-split-schema-move`; **3b ✅ done 2026-11-29**, session `2026-11-29-admin-split-archival`, v1.7; scripts in `scripts/maintenance/schema-move/`, which step 8 reuses). The schema move in dev, delivered as two sessions. **3a:** the schemas, the extensions move, the DB roles, two-pass migrations in `release.ex` and CI, and the Electric publication. 3a also takes the spike's fixes (v1.5): `search_path` per pass, the `add_oban.exs` prefix, Oban's `prefix: "workbench"`, and a decision on the 5 drifted `legislation` columns before the move (v1.6: a lost migration, restored in `962a5c57`). **3b:** `ash_archival`, then dropping the legacy tables and the stale snapshots | `release.ex`, `config/*` (DB roles per image), `.github/workflows/ci.yml`, shared resources (`ash_archival`), `priv/repo/migrations`, `priv/resource_snapshots` (stale ones only) | **3a:** spike criteria 1–4 and 6 hold on the dev DB; `ash.codegen --check` is clean; row counts match before and after. **3b:** destroy archives the row; the legacy tables are gone | **3a:** dev DB backup, the move, role creation. **3b:** the archival migration, the drops, the snapshot removal |
| 4 | **4a ✅ done 2026-11-29** (session `2026-11-29-admin-split-policies`, v1.8): the actor, the policies on the 16 resources, the stand-in and `RequireAdminActor`, the system actors, `reviewed_by_login`. **4b ✅ done 2026-11-29** (session `2026-11-29-admin-split-retire-login`, v1.9): the local login retired, the user foreign keys now logins, the three tables dropped; `/sign-in`, `/sign-out`, `/auth/*` and `/api/user` are 404 in both images. **4c ✅ done 2026-11-29** (session `2026-11-29-admin-split-actor-sweep`, v1.10): the actor threaded through every lib file and test; both images `:by_default`. Admin actor and policies on every admin resource and action; `actor:` on every call; the stand-in plug; **retire the local GitHub login** | `admin/actor.ex`, `plugs/admin_stand_in.ex`, the resources and controllers in §4.6, `accounts/*` (removed), `router.ex` auth routes, `auth_helpers.ex`, `config/*` (`:github_admin`) | Policy tests pass: allowed with the admin actor, forbidden with no actor and with a tenant actor. No `GITHUB_*` config remains. The `/sign-in` and `/auth/*` routes return 404 | **the migration that drops `users`, `tokens` and `user_identities`** |
| 5 | Frontend split into two builds | `svelte.config.js`, `src/routes-admin/`, `src/lib/admin/`, an ESLint rule | Both builds pass. `check:prerender` passes. The tenant bundle contains no `/admin` code (grep the build) | none |
| 6 | Releases, in three sessions (Jason, 2026-11-30): **6a ✅ done 2026-11-30** (session `2026-11-30-admin-split-releases-draft`, v1.12): the resources, the draft that freezes items, the checks, approval; **6b ✅ done 2026-11-30** (session `2026-11-30-admin-split-releases-publish`, v1.13): Publish with the metrics recompute, Rollback and holds; **6c ✅ done 2026-11-30** (session `2026-11-30-admin-split-releases-ui`, v1.14): the dates, the admin API, `/admin/releases`, the first full release in dev | `enforcement/releases/*`, `metrics.ex`, `src/routes-admin/releases/` | Named tests: `block_check_stops_release`; `warn_check_holds_for_human`; `all_pass_auto_approves`; `edit_after_draft_not_published`; `rehash_mismatch_refuses_approval`; `cleared_hold_redrafted_below_watermark` (these six pass, 6a); `publish_is_one_transaction`; `publish_recomputes_metrics`; `rollback_newest_restores_before_images`; `rollback_older_refused`; `rollback_creates_active_holds`; `rescrape_does_not_clear_hold` (these six pass, 6b) | **the migration run** (`releases`, `release_items`, `release_holds`) |
| 7 | ✅ **Done in dev, v1.15** (§4.11). #15 (tenant auth): the hub session on every tenant read; the authenticated Electric proxy replacing the gatekeeper; `Tenant.Actor`; NL Query retired; `set_current_org_id` dropped; the SPA on the hub session. Consent was dropped (D5) | `plugs/{jwt_auth,load_from_cookie,require_origin}.ex`, `auth/jwks_client.ex`, `tenant/actor.ex`, `admin/checks/tenant_read.ex`, `controllers/api/{electric_proxy,session}_controller.ex`, the migration, `frontend/src/lib/auth/*` | #15's pass rule, including the negative token tests, and a dev end to end through the hub sign-in (passed 2026-11-30) | the migration run, the dev Electric recreate (both done, Jason's go) |
| 8 | **Split into four sessions (v1.16, 2026-12-01):** **8a ✅ done 2026-12-01** (session `2026-12-01-admin-split-gate`): `plugs/admin_gate.ex` in prod, and the admin image serves `build-admin`. **8b ✅ done 2026-12-02 (v1.17)** (session `2026-12-01-admin-split-deploy-tooling`): the deploy tooling in (j). `deploy-prod.sh` is the hub's master, with `deploy-prod.conf` and enforcement's stages in `deploy-prod.local.sh` (`--migrate`, `--electric-restart`; since 8c the admin image is the master's second backend, hub#43: `--up admin`, `--logs admin`); `deploy-dev.sh`; a tracked `frontend/.env.production`; the tenant build's source maps (stamped, moved out of `build/`, uploaded by `build-frontend.sh`). **The names (the contract for 8d's compose):** one `SERTANTAI_ENFORCEMENT_VERSION`; tenant service `sertantai-enforcement`, container `sertantai_enforcement_app`, port 4003; admin service `sertantai-enforcement-admin`, container `sertantai_enforcement_admin`, port 4002; dev services `enforcement-tenant` (:4002) and `enforcement-admin` (:4012), profile `enforcement`. **The images don't migrate on start:** `--migrate` runs `/app/bin/migrate` after `--pin`. **Waiting on:** GlitchTip's `enforcement-frontend` project (the DSN and the upload, in 8d). #38 moved to its own session (`2026-12-02-release-streaming`), before 8d sets a memory limit. **8c ✅ done 2026-12-02 (v1.18), with HSE blocked** (session `2026-12-01-admin-split-preflight`). **(a) Prod's data is not where the conf points.** `sertantai_enforcement_prod`, the DB the new app and `deploy-prod.conf` name, has no data rows (12 MB: only Oban jobs and migrations). The data is in `ehs_enforcement_prod` (8.7 GB: 6,288 cases and 40,190 notices; newest case 2025-10-22). It's served by the legacy `ehs_enforcement_app` (image `ehs-enforcement`), which is still up. Both DBs are dumped (`pg_dump -Fc`; on the server in `~/backups` and off it, sha256 matched), and both restore into a throwaway Postgres 16 with every table's row count matching: 30 tables and 680 rows, and 27 tables and 3,881,798 rows. **8d has to decide prod's data source** (the legacy DB moved into the new schemas, or something else), and **what to do with the legacy app**. **(b)** PITR is the stack's: WAL archiving covers the whole `shared_postgres` cluster and needs a restart (stack#10). The admin image doesn't write in prod until that's done. **(c)** One probe per regulator, from the VPS, with each scraper's own user agent, 3 s apart. EA, SEPA, NRW, ORR, MCA, OPSS, CAA and FRA answer 200 with their content. **HSE's `convictions` and `notices` APIs answer 403** (Azure Front Door: "The request is blocked"), over both IPv4 and IPv6. The same request from a home connection gets 200, so HSE blocks the VPS's address range, not the user agent. CAA's page has moved (a 301, which Req follows). **8d ✅ done 2026-12-06 (v1.24)** (session `2026-12-01-admin-split-cutover`, the second attempt, after `2026-12-06-cutover-fixes` fixed the first's findings in 0.2.1): prod's data is a fresh copy of dev (`scripts/maintenance/prod-copy/`, rehearsed by `scripts/deployment/rehearse-cutover.sh`); the legacy DB is untouched; both images run 0.2.1 behind stack's gate; the first full release (101,629 items) published, public = workbench. The plan was: the cutover, (d)–(i) and the rest of (j), led from the hub (`/sertantai:multi-repo-deploy`). Prod: the oauth2-proxy gate (§4.6), backups, a test scrape, cutover | stack compose (oauth2-proxy, the internal network) and nginx (`auth_request`, header stripping), `scripts/deployment/deploy-prod.sh` (two containers), `plugs/admin_gate.ex` | A restore test passes. Each regulator returns at least one page at the normal rate (no 403s or 429s, no captcha), from a scratch DB. HSE is now `convictions.hse.gov.uk` and `notices.hse.gov.uk` (JSON APIs behind Azure Front Door, since #23; `resources.hse.gov.uk` is gone), and its front door blocks spoofed browser user agents. `frontend/scripts/check-crawlable.sh` passes. A tenant reads published data. Admin is unreachable without the gate | **each prod write, itemised:** (a) a full pre-cutover `pg_dump` of the prod DB; (b) point-in-time-recovery setup; (c) the test scrape into a scratch DB; (d) creating the prod roles; (e) the prod schema move (§4.3, steps 1–5) and both migration passes; (f) the first full release; (g) deploying both images, oauth2-proxy, the GitHub OAuth app and the admin DNS record; (h) gating the hub tile; (i) step 7's follow-ups (v1.15): stack nginx drops `/electric/`; Electric gets `ELECTRIC_SECRET`, and the tenant container `ELECTRIC_URL` and `ELECTRIC_SECRET`; `FRONTEND_URL` for `RequireOrigin`; the hub's prod `SERVICE_ORIGINS` gets `https://enforcement.sertantai.com`; `frontend/.env.production` with `PUBLIC_HUB_URL` and `PUBLIC_HUB_API_URL` (`https://sertantai.com`); (j) the fleet's deploy and error tracking (#25, session `2026-12-01-devkit-deploy-errors`): build with `build.sh` (tags `<date>-<sha>`, images `sertantai-enforcement-{tenant,admin}`, so the stack compose's image names change), smoke with `test-container.sh`, push with `push.sh`; adopt the shared `deploy-prod.sh` with `deploy-prod.conf`, and add dev containers with `deploy-dev.sh` (`DEV_*_CTR` in `deploy.conf`); the hub runs `glitchtip.sh setup enforcement`; the stack passes `SENTRY_DSN=${SERTANTAI_ENFORCEMENT_SENTRY_DSN:-}` and `SENTRY_ENVIRONMENT=production` to both backend services, and a CSP on the vhost, if any, allows `connect-src https://errors.sertantai.com`; `.env.production` gets `VITE_SENTRY_DSN`; frontend source maps (the hub's pattern assumes a frontend image, so the static build needs its own upload step). **Rollback:** redeploy the previous single image and restore dump (a). Since 8c, the data is in the legacy `ehs_enforcement_prod`; its dump is `ehs_enforcement_prod-2026-12-02.dump` |

## 7. Decisions (open questions: none)

None. Everything below was decided on 2026-11-28.

**Decided on 2026-11-28:**
- two images;
- the oauth2-proxy gate (Tailscale dropped);
- NL Query retired;
- auto-release when the checks pass;
- MCP and API access for signed-in users only;
- a per-role search_path, with published in `public`, over context multitenancy;
- sign-off at 1.0, with no further doc reviews;
- **retire enforcement's own GitHub login** (AshAuthentication's GitHub strategy, `GITHUB_ALLOWED_USERS`, `GITHUB_ACCESS_TOKEN`, the collaborators-API check, the `/sign-in`, `/sign-out` and `/auth/*` routes, `Accounts.User`, `Token` and `UserIdentity`, and the `users`, `tokens` and `user_identities` tables). This happens in step 4, once the stand-in plug replaces it in dev and test. The table drop needs Jason's go;
- **MCP waits for auth#23**, with no interim path (§4.10);
- **the admin hostname is `admin.enforcement.sertantai.com`**.

**The "admin is GitHub-based" constraint**, recorded here so the repo holds it. Jason's answer in the stopped #15 planning on 2026-11-27:

> All the admin routes get data into the app. These aren't for tenants. Keep GH since Auth doesn't have app owner in its model today.

It's also in the session plan's appendix, which is copied to `.claude/plans/` when the session closes.

## 8. Response to the Fable reviews

### Round 1 (0.1 → 0.2)

| # | Sev | Finding | Answered in |
|---|---|---|---|
| 1 | Blocker | Role switch undecided | §4.1: compile time, two images, `ENFORCEMENT_ROLE`, no Oban in the tenant image |
| 2 | Blocker | No route-by-role table | §4.2. NL Query is §7 question 3 |
| 3 | Blocker | The admin gate contradicts itself | §4.6: the requirements for any gate, plus the Tailscale sidecar, loopback bind and trust rule; actor; dev and test (the gate is replaced by oauth2-proxy in 0.4) |
| 4 | Blocker | Schema choices open | §4.3: the schemas, the roles, the Oban prefix, Electric, `set_current_org_id`, a hand-written migration. Users and tokens are §7 question 1 in 1.0 |
| 5 | Major | Frontend split unspecified | §4.7 |
| 6 | Major | Prod runs lack a go, a target and a rollback | §6 steps 7 and 8 |
| 7 | Major | Steps lack files and done checks | §6 table; each step gets its own plan |
| 8 | Major | Unrecorded decision | §7, with its source |
| 9 | Nit | FRA schedule; Lifeline | §1; §4.8 |

### Round 2 (0.2 → 0.3)

| # | Sev | Finding | Answered in |
|---|---|---|---|
| 1 | Blocker | Soft deletes assumed, not designed | §4.4, "Deletions are tombstones": `ash_archival` on the shared tables, real deletes in `published`; step 3 |
| 2 | Blocker | Table inventory incomplete; consent contradicts the code | §4.3: every snapshot table placed; `consent_settings` in `app`; the tenant `:browser` pipeline without `load_current_user`; step 7 rekeys consent |
| 3 | Blocker | Release batch not frozen; rollback republishes | §4.4 steps 1–5: frozen `release_items` with hashes, re-hashed on approval, publish from the frozen copies, `release_holds` after rollback |
| 4 | Major | Admin policies and actors belong to no step | §4.6, "The actor comes before the gate"; step 4 |
| 5 | Major | Step order and unlisted write runs | §6: releases after the frontend split (step 6); every migration run marked; step 8 itemises (a)–(h) |
| 6 | Major | The multitenancy spike has no decision point | §4.3: step 2 is its own step, with 6 criteria and a stop; `repo.ex` and `release.ex` named; Electric's grants |
| 7 | Major | Tenant-role test run undefined | §4.1: two CI jobs, the `role: :admin` tag, a separate build path, the default when unset |
| 8 | Nit | Route table gaps | §4.2 rows corrected. The `ROUTING_ARCHITECTURE.md` hostname mismatch is the stack's, and is passed to the stack session |

### Decisions (0.3 → 0.4)

These are Jason's decisions, not review findings:
- §4.6 is rewritten for oauth2-proxy;
- §4.4 approval is automatic, with warn holds;
- §4.10 is new;
- NL Query is retired in §4.2 and step 7;
- the PC fallback uses an SSH tunnel instead of the tailnet;
- §7 is cut to the 3 questions still open.

### Round 3 (0.4 → 1.0)

| # | Sev | Finding | Answered in |
|---|---|---|---|
| 1 | Blocker | The draft rule doesn't fit the tables or its own holds | §4.4: per-table tracking (all shared tables have `updated_at`; breaches doesn't exist); metrics recomputed inside Publish; cleared holds re-drafted below the watermark; only an explicit admin action clears a hold |
| 2 | Blocker | Breach and Violation don't exist | §4.3: there's no table and no module, only stale snapshots, which step 3b removes |
| 3 | Major | How `tenant:` reaches every call | §4.3: dissolved by the per-role search_path. There are no call-site changes, and spike criterion 3 proves it |
| 4 | Major | Raw SQL, Electric shapes, the gatekeeper, CI | §4.3: raw SQL and the shapes resolve through search_path; `offences` added to the gatekeeper in step 7; two migration passes in `release.ex` and CI (step 3a) |
| 5 | Major | The table move is unproven | §4.3: the move uses `SET SCHEMA`, then real migrations for `public` (no `LIKE`); each schema has its own `schema_migrations`; spike criteria 1–2 run on a copy with data |
| 6 | Major | The tenant pipeline reads local users | §4.3: the tenant `:browser` and live-session variant, built in step 1; consent is cookie-only until step 7 |
| 7 | Major | Release check parameters and tests | §4.4: the field list and the sample of 50 per table with a stored seed; step 6 names 12 tests |
| 8 | Major | The decision source is outside the repo | §7: quoted in the doc |
| 9 | Nit | Stale references; step 3 too big | Corrected; step 3 split into sessions 3a and 3b (still 8 steps) |
