# Admin/Production Split for Enforcement

**Version:** 0.2, 2026-11-28. Revised after the Fable plan review, and adds the release gate and the database design. (0.1, 2026-11-28: first draft, commit 4aad2069.)
**Status:** proposed. This doc is the decision, not yet the work.
**Session:** `.claude/sessions/2026-11-28-admin-production-architecture.md`. **Review:** `.claude/reviews/2026-11-28-plan-review-admin-production-split.md`.
**Related:** #13 (`/admin` crash), #15 (auth alignment), #16 (versioning), #17 (MCP).

## 0. In brief

- **One repo, two images.** The tenant image serves read-only data to signed-in customers. The admin image scrapes, transforms, curates and **releases** data. Jason decided this on 2026-11-28.
- **Where the work runs.** All scraping and transformation runs in the admin container on the VPS. A PC worker is the fallback only for a regulator that blocks the VPS.
- **The database.** It's one Postgres database with three schemas:
  - `workbench`, where admin works;
  - `published`, what tenants see;
  - `app`, reserved for tenant-owned writes and empty today.
- **How data reaches tenants.** Data moves from `workbench` to `published` only as a **release**. A release must pass automated QA checks and get a human approval, and it can be rolled back.
- **The dev database.** It has the same schemas. Its schema changes reach prod through migrations, and its data is refreshed *from* prod backups. Data never flows from dev to prod.
- **How admin is reached is still open** (§4.6). Any gate must meet the requirements in §4.6. Tailscale, Cloudflare Access, oauth2-proxy and a hub admin role are the candidates.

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
| **C** Hosted admin + Oban, workers anywhere | ✅ | ✅ | ⚠️ a home PC holds DB credentials | ⚠️ the tailnet must reach Postgres | ⚠️ more moving parts | ✅ residential IP when needed | ✅ | ⚠️ | ⚠️ |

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
- **Datacenter IPs and bot scoring:** https://scrapfly.io/blog/how-to-bypass-akamai-anti-scraping/
- **Backups:** https://pgbackrest.org

## 4. Recommendation

### 4.1 One repo, two images (decided 2026-11-28)

The role is fixed **at compile time**: a Docker build arg `ENFORCEMENT_ROLE` (`tenant` or `admin`) sets `config :ehs_enforcement, :role` in `config/config.exs`. The code reads it with `Application.compile_env/2`. A wrong runtime env var can't turn a tenant image into an admin one.

**The router** (`lib/ehs_enforcement_web/router.ex`) wraps the admin scopes in `if @role == :admin do … end`, so the tenant image's router has no admin routes compiled in. Each route's role is in §4.2.

**Oban and AshOban:**
- The tenant image doesn't start Oban at all. `application.ex` adds the Oban child only for `:admin`.
- The AshOban triggers (`case.ex:1083-1179`, `notice.ex:541-577`, `metrics.ex:277`) stay in the resources, but nothing schedules or runs them without Oban.
- The tenant DB role can't write anyway (§4.3), so a stray trigger fails closed.

**Dropped from the tenant image's config:** AI keys, scraper config, `GITHUB_*`, the Companies House key.

**One version** comes from the repo for both images (#16). They're tagged `…-tenant:<v>` and `…-admin:<v>`.

**Dev** runs the admin role by default, because it's a superset for development. The tenant role is built and tested in CI, with a test that every admin path returns 404 in a tenant build (§6, step 1).

### 4.2 Routes by role

Router line references are from HEAD at 4aad2069.

| Route(s) | Today | Tenant image | Admin image |
|---|---|---|---|
| `/`, `/about`, `/docs`, `/privacy`, `/terms`, `/support`, `/contact`, `/consent` (cookie only) | browser | ✅ | — |
| LiveViews `/offenders`, `/legislation`, `/agencies`, `/reports` (`:98-118`) | browser, public | ❌ retired. The Svelte pages replace them (a Decision for the #15 session) | — |
| `/sign-in`, `/sign-out`, `/auth/*` GitHub OAuth (`:72-75`) | browser | ❌ (tenants sign in through the hub) | open: §7, question 2 |
| `/health` | health | ✅ | ✅ |
| `GET /api/public/dashboard/stats` | api | ✅ (reads `published`) | — |
| `GET /api/user` (`:179-184`) | flexible | ✅ (from the hub JWT) | ✅ (from the admin gate) |
| `GET /api/unified-data` | api | ✅ JWT required | — |
| `POST /api/nl-query`, `/api/nl-query/test` | api | open: §7, question 3 | — |
| `POST /api/gatekeeper/authorize_shape` | jwt | ✅, with the `where` set on the server (#15) | — |
| `GET /api/cases/:id`, `/notices/:id`, `/offenders/:id`, `GET /api/offences`, `GET /api/agencies` | api | ✅ JWT required, reads `published` | ✅ reads `workbench` |
| `PATCH` cases, notices, offenders, offences; `POST`/`PATCH`/`DELETE` agencies; `POST /api/offences` | api | ❌ | ✅ |
| `/api/admin/stats`, `/api/scraping/*`, `/api/duplicates`, `/api/match-reviews/*` | api | ❌ | ✅ |
| `/api/scraping/subscribe/:id` (SSE) | none | ❌ | ✅ behind the gate |
| `/api/releases/*` (new, §4.4) | — | ❌ | ✅ |
| `/dev/*` | dev only | — | dev only |

**Mixed controllers** (cases, notices, offenders, offences, agencies) get split: the read actions go to a tenant controller, and the write actions go to an admin controller that only the admin router mounts.

### 4.3 Database design

```
one Postgres database per environment (prod: on shared_postgres; dev: sertantai_enforcement_dev :5434)
├── workbench   admin reads and writes
│   ├── cases, notices, offenders, offences, legislation, agencies, metrics  ← working copies
│   ├── scraped_cases, scrape_sessions, processing_logs, scraping_configs
│   ├── enrichments, enrichment_validations, offender_match_reviews, events
│   ├── releases, release_changes                                            ← new (§4.4)
│   └── oban_jobs, oban_peers                                                ← Oban prefix "workbench"
├── published   tenants read; only the Publish job writes
│   └── cases, notices, offenders, offences, legislation, agencies, metrics
└── app         tenant-owned writes (empty today: consent is cookie-only)
```

The local accounts (`users`, `tokens`, `user_identities`) stay in `workbench` until §7 question 2 is decided.

**Database roles:**

| Role | `workbench` | `published` | `app` | Used by |
|---|---|---|---|---|
| `enforcement_admin` | all | all (the Publish job only, by convention and by test) | all | the admin image, migrations |
| `enforcement_tenant` | none | `SELECT` | `SELECT, INSERT, UPDATE` | the tenant image |
| `enforcement_electric` | none | `SELECT` + publication owner | none | Electric (it needs `REPLICATION`) |

**Same resources, two schemas.** Ash's schema-based multitenancy (`multitenancy strategy: :context`) maps one resource to the same table in several Postgres schemas:
- the "tenant" is the schema name, `"workbench"` or `"published"`;
- ash_postgres generates *tenant migrations* (`priv/repo/tenant_migrations`) and applies them to every schema that `Repo.all_tenants/0` lists, so the schema of both copies changes in one migration.

How each image uses it:
- the admin image passes `tenant: "workbench"`;
- the tenant image always passes `tenant: "published"`;
- the Publish job reads from one schema and writes to the other with Ash bulk actions, staying inside the Ash rules in CLAUDE.md.

**Admin-only resources** (scrape sessions, reviews, releases) are ordinary resources with `postgres do schema "workbench" end`.

Two things need checking, both in step 2's spike:
- that context multitenancy works with AshOban triggers and Electric;
- that `all_tenants/0` can return a fixed list.

**The fallback:** two resource modules per table, generated from one shared attribute macro.

**Moving the existing tables** needs a hand-written migration (`ALTER TABLE … SET SCHEMA workbench`), then `CREATE TABLE published.… (LIKE workbench.… INCLUDING ALL)`, then a first full release. Codegen would emit drop and create instead, which loses the data. The resource snapshots are then regenerated, and `mix ash.codegen --check` must come back clean.

**Electric** publishes `published.*` only:
- the gatekeeper allows `published` tables only, with a `where` set on the server (#15);
- admin doesn't use Electric. Scrape progress uses the existing SSE stream, and the frontend's `scrape_sessions` shape (`frontend/src/lib/electric/sync.ts:341-353`) is removed.

**`plugs/jwt_auth.ex:150`** runs raw SQL (`set_current_org_id`) in the tenant path. #15 removes it: enforcement's data isn't per-org, so it has no RLS role.

### 4.4 The release and QA gate

This answers "how do we control release of data into production?"

**The lifecycle of a release:** `draft → checking → checks_failed | awaiting_approval → approved → publishing → published | failed`, plus `rolled_back`.

1. **Draft.** A release collects every `workbench` row in the reference tables changed since the last published release's watermark (`updated_at`), plus tombstones for deletions (rows with a `deleted_at` column, never hard deletes). Scraping, enrichment and review keep running while it does.
2. **Automated checks.** Each check is an Oban job, and its results are stored on the release. Any **blocker** check failing stops the release:
   - **Counts:** new, changed and deleted rows per table. Deletions over a set share of the table (5% to start) are a blocker.
   - **Validity:** every row passes its Ash validations. Required fields are present: agency, offender and dates.
   - **Integrity:** no orphan offenders, offences or legislation links.
   - **Duplicates:** `DuplicateDetector` finds none in the batch.
   - **Review queues:** no pending `OffenderMatchReview` touches the batch.
   - **AI:** enrichment output in the batch has a passing `EnrichmentValidation`.
   - **Regressions:** a sample of rows is diffed against `published`, and the field changes that are allowed are listed.
3. **Human approval.** A new admin page, `/admin/releases`, shows:
   - the counts;
   - the check results;
   - a sample diff;
   - **Approve** and **Reject** buttons.

   Approval records who approved it, from the admin gate's actor.
4. **Publish.** A `PublishRelease` Oban job upserts the batch into `published`, and applies the tombstones, in **one transaction** with Ash bulk actions. It stores each overwritten `published` row's before-image in `release_changes`, then marks the release published with a checksum. Tenants and Electric see one ordinary transaction.
5. **Rollback.** A `RollbackRelease` job restores the before-images of release N in one transaction. It's only allowed on the newest published release, which keeps it simple. Older problems are fixed forward, or with point-in-time recovery.

**Auto-publish** (open, §7 question 4): if the checks pass, the daily HSE delta could skip the human approval. Monthly and manual releases always need it.

**Backups:** point-in-time recovery (pgBackRest or WAL-G to a Hetzner Storage Box), with a restore test, in place before the admin image writes in prod.

### 4.5 The dev database and schema changes

- **Schema flows dev → prod.** Schema changes are made in dev as Ash migrations and tenant migrations, reviewed, and released in the images. In prod they're applied by the admin image's migrate step (`scripts/deployment/deploy-prod.sh --migrate`). The tenant image never migrates.
- **Data flows prod → dev only.** The dev DB is refreshed from the latest prod backup by a restore script with Jason's go. That replaces `scripts/development/copy-prod-data.sh`, whose host is a placeholder.
- **Dev data is disposable.** Nothing in dev is the only copy of anything, which removes the 2025-12-17 failure mode.
- **Dev can still scrape** into its own `workbench`, preferably from fixtures, and test releases into its own `published`.
- **Changes to published tables** go to both schemas in one tenant migration. Electric invalidates the shapes of a changed table, and clients refetch. Each release note says which shapes refetch.
- **Destructive schema changes** (drops, type changes) are done in two steps: add the new column, release, then drop the old one in a later version.

### 4.6 Access and admin identity (open)

**Any gate must meet these requirements:**
1. The admin image is not reachable from the public internet without an identity check that it doesn't do itself.
2. The admin image gets a verified admin identity on every request: a login, an email or a subject.
3. A plug turns that identity into an Ash actor, `%EhsEnforcement.Admin.Actor{login, role: :admin}`. Admin resources and actions get policies that authorise only that actor. Every admin Ash call passes `actor:`.
4. In dev, a configured dev login stands in for the gate. In tests, it's built per test. Negative tests cover a missing identity, a forged identity from an untrusted source, and an unlisted login.

**The candidates:**

| Gate | Admins need | Traffic seen by | Identity | Notes |
|---|---|---|---|---|
| Tailscale Serve | The Tailscale app | No third party (encrypted device to device) | GitHub/Google login header | No public hostname. The free plan's "non-commercial" terms are unclear for a not-for-profit |
| Cloudflare Tunnel + Access | A browser | Cloudflare's proxy | Access JWT, GitHub as the identity provider | Free for ≤50 users. Needs a public hostname on Cloudflare. The app verifies the JWT |
| oauth2-proxy + our nginx | A browser | Only us | GitHub org or team (`X-Auth-Request-Email`) | Self-hosted. The hostname is public, but every request goes through GitHub sign-in first |
| Hub JWT + an operator role | A browser and a hub sign-in | Only us | auth's EdDSA JWT | Needs a new role in auth's model |

**If Tailscale is chosen:**
- **Topology:** a `tailscale` sidecar container, with the admin container on `network_mode: service:<sidecar>`.
- **Binding:** Phoenix binds `127.0.0.1` in that shared network namespace (replacing `ip: {0,…}` at `config/runtime.exs:147` for the admin role), and `tailscale serve` proxies to `http://127.0.0.1:<port>`.
- **Trust:** the plug trusts `Tailscale-User-Login` only when `conn.remote_ip` is `127.0.0.1`. Serve strips spoofed copies of the header, and nothing else can reach the loopback.
- **Allowlist:** an env var `ADMIN_LOGINS`.

### 4.7 The frontend split

- **One SvelteKit tree, two builds.** `svelte.config.js` reads `APP_ROLE` at build time and sets `kit.files.routes`:
  - **tenant:** `src/routes`, holding the public and tenant pages;
  - **admin:** `src/routes-admin`, which `/admin/*` moves into.
- Shared code stays in `src/lib`. Admin-only lib code (`lib/query/{admin,cases-edit,…}.ts`, `stores/{scrapeSessions,sse}.ts`) moves to `src/lib/admin/`, and a lint rule stops tenant routes importing it.
- `PUBLIC_APP_ROLE` lets the shared layout hide the admin chrome.
- **The tenant build** stays adapter-static, with prerendering, served by the stack nginx as today. `npm run check:prerender` keeps passing.
- **The admin build** is adapter-static too, served by the admin Phoenix (`Plug.Static` from `priv/static/admin`). That way it needs no nginx route and sits behind the same gate.

### 4.8 Scrapers

- They stay in the admin container on the VPS.
- **Lifeline:** add `Oban.Plugins.Lifeline` (it isn't configured today; `config/config.exs:108`) so that jobs orphaned by a restart are rescued.
- **The fallback:** a regulator that blocks the VPS gets a PC worker. It's an admin-image node over the tailnet that runs only that regulator's queue, with a DB role limited to `workbench`.

### 4.9 Why not legal's model

- A1 and A2 don't solve use away from the PC.
- They'd add a manual push that enforcement doesn't need.
- Heavy runs already strain the PC, according to legal's build lane.
- B1 with a release gate meets all 11 criteria. Its only weak point is the scraper IP, which step 7 tests.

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
- **#17.** A tenant read feature that reads `published`, after #15.

### On the other apps

- **Legal and compliance:** nothing changes here. The pattern (a hosted admin, schemas by owner, gated releases) would also cover their friction. That's for Jason to decide in a separate session.
- **The hub:** gate the Enforcement tile with `apps.enforcement` after #15.
- **Auth:**
  - register enforcement in `app_services`;
  - fix the stale enforcement entries in auth's port doc;
  - no new role, unless the hub-role gate is chosen.
- **The stack:**
  - the two enforcement containers and the three DB roles;
  - point-in-time recovery for the enforcement DB;
  - whichever gate is chosen;
  - nginx keeps only the tenant routes, and `/electric/` is checked;
  - the JWKS URL becomes `http://sertantai-auth:4001`.

## 6. Migration outline

Each step gets its own plan and session first, with the files, tests and runs listed there. The table gives each step's main files, its done check, and the runs that need **Jason's go**.

| # | Step | Main files | Done when | Needs Jason's go |
|---|---|---|---|---|
| 1 | Compile-time role; router, Oban and children by role; split the mixed controllers | `config/config.exs`, `router.ex`, `application.ex`, `controllers/api/*`, `Dockerfile` | A tenant build's test suite shows 404 on every admin path from §4.2; `mix compile --warnings-as-errors` passes for both roles | none |
| 2 | Spike, then build the three schemas, the DB roles and the context multitenancy; Oban prefix | resources in `enforcement/`, `scraping/`, `priv/repo/migrations`, `tenant_migrations`, `config/*` | `ash.codegen --check` is clean; row counts match before and after in dev; tests run as the tenant role and prove it can't write | dev DB backup, the migration run, role creation |
| 3 | Releases: resources, checks, Publish and Rollback jobs, `/admin/releases` | `enforcement/releases/*`, `routes-admin/releases` | Tests cover a blocker check stopping a release, approve then publish, and rolling back release N | none |
| 4 | The smaller #15 (tenant auth), backend then frontend | `plugs/*`, `gatekeeper_controller.ex`, `frontend/src/lib/stores/auth.ts` | #15's pass rule, including the negative token tests | none |
| 5 | Frontend split into two builds | `svelte.config.js`, `src/routes-admin/`, `src/lib/admin/` | Both builds pass; `check:prerender` passes; the tenant bundle contains no `/admin` code (grep the build) | none |
| 6 | The admin gate (after the §4.6 decision) | `plugs/admin_gate.ex`, `config/runtime.exs`, stack compose | The negative tests in §4.6 point 4 pass | the stack change |
| 7 | Point-in-time-recovery backups, and a test scrape per regulator from the VPS | stack scripts; one scrape at a time per regulator | A restore test passes. Each regulator returns at least one page at the normal rate limit (no 403s or 429s, no captcha) | both. The test scrape writes only to a throwaway `workbench` in a **scratch DB**, never to prod data |
| 8 | Cutover: deploy both images, the gate, the hub tile; the first full release; prod back up | `scripts/deployment/deploy-prod.sh` (extended for two containers), stack compose and nginx | `check-crawlable.sh` passes; a tenant reads published data; admin is unreachable without the gate. **Rollback:** redeploy the previous single image and restore the pre-cutover dump | the whole step |

## 7. Open questions (Jason)

1. **The gate** (§4.6): Tailscale, Cloudflare Access, oauth2-proxy, or a hub operator role. Jason hasn't decided (2026-11-28).
2. **Retire enforcement's GitHub OAuth** and its `users`, `tokens` and `user_identities` tables? This depends on question 1. Jason left it open on 2026-11-28.
3. **NL Query** (`/api/nl-query`): it calls the AI endpoint directly. Keep it in the tenant image with its own key, move it behind the admin gate, or retire it in favour of MCP (#17)?
4. **Auto-publish** for daily deltas that pass the checks, or a human approval for every release?
5. **Tailscale's free plan:** does a not-for-profit's use count as "non-commercial"? This only matters if question 1 picks Tailscale.

**Where the "admin is GitHub-based" constraint comes from:** Jason's answer in the stopped #15 planning on 2026-11-27, recorded in the session plan's appendix (`~/.claude/plans/sharded-noodling-fox.md`, which is copied to `.claude/plans/` at close).

## 8. Response to the Fable review (0.1 → 0.2)

| # | Sev | Finding | Answered in |
|---|---|---|---|
| 1 | Blocker | Role switch undecided | §4.1: compile time, two images, `ENFORCEMENT_ROLE`, no Oban in the tenant image |
| 2 | Blocker | No route-by-role table | §4.2. NL Query is §7 question 3 |
| 3 | Blocker | The admin gate contradicts itself | §4.6: the requirements for any gate, plus the Tailscale sidecar, loopback bind and trust rule; actor; dev and test |
| 4 | Blocker | Schema choices open | §4.3: the schemas, the roles, the Oban prefix, Electric, `set_current_org_id`, a hand-written migration. Users and tokens are §7 question 2 |
| 5 | Major | Frontend split unspecified | §4.7 |
| 6 | Major | Prod runs lack a go, a target and a rollback | §6 steps 7 and 8 |
| 7 | Major | Steps lack files and done checks | §6 table; each step gets its own plan |
| 8 | Major | Unrecorded decision | §7, with its source |
| 9 | Nit | FRA schedule; Lifeline | §1; §4.8 |
