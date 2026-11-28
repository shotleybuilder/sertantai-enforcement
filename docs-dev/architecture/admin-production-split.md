# Admin/Production Split for Enforcement

**Version:** 0.4, 2026-11-28. Records Jason's decisions:
- the oauth2-proxy gate (Tailscale dropped);
- auto-release when the checks pass;
- NL Query retired;
- MCP and API access for signed-in users only, with this design proven against that use (§4.10).

Earlier versions:
- 0.3 answered the second Fable review. It wasn't committed separately, and is folded into this version.
- 0.2 (aa1d30e0) answered the first review and added the release gate and the database design.
- 0.1 (4aad2069) was the first draft.

**Status:** proposed. This doc is the decision, not yet the work.
**Session:** `.claude/sessions/2026-11-28-admin-production-architecture.md`.
**Reviews:** `.claude/reviews/2026-11-28-plan-review-admin-production-split.md` (round 1) and `…-v0.2.md` (round 2).
**Related:** #13 (`/admin` crash), #15 (auth alignment), #16 (versioning), #17 (MCP).

## 0. In brief

- **One repo, two images.** The tenant image serves read-only data to signed-in customers. The admin image scrapes, transforms, curates and **releases** data. Jason decided this on 2026-11-28.
- **Where the work runs.** All scraping and transformation runs in the admin container on the VPS. A PC worker is the fallback only for a regulator that blocks the VPS.
- **The database.** It's one Postgres database with three schemas:
  - `workbench`, where admin works;
  - `published`, what tenants see;
  - `app`, for tenant-owned writes (consent today).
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

**Dev and test** default to the admin role when `ENFORCEMENT_ROLE` is unset, because admin is the superset.

**The tenant role in CI** (`.github/workflows/ci.yml`, which today runs a single `mix test` at line 79):
- **Two jobs.** One runs `mix test` with the admin role. The other runs `ENFORCEMENT_ROLE=tenant MIX_BUILD_PATH=_build/test_tenant mix test`. The separate build path stops a compile-time role from leaking between jobs.
- **Tagging.** Tests that need admin code carry `@moduletag role: :admin`. Under the tenant role, `test_helper.exs` excludes `role: :admin`.
- **A tenant-only test file** asserts that every admin path in §4.2 returns 404, and that the tenant DB role can't write.
- **Compile check:** `mix compile --warnings-as-errors` runs for both roles.

### 4.2 Routes by role

Router line references are from HEAD at 4aad2069.

| Route(s) | Today | Tenant image | Admin image |
|---|---|---|---|
| `/`, `/home` (`:84`), `/about`, `/docs`, `/privacy`, `/terms`, `/support`, `/contact` (`:113-118`), `/consent` | browser (tenant variant, §4.3) | ✅ | — |
| LiveViews `/offenders`, `/legislation`, `/agencies`, `/reports` (`:98-110`) | browser, public | ❌ retired. The Svelte pages replace them (a Decision for the #15 session) | — |
| `/sign-in`, `/sign-out`, `/auth/*` GitHub OAuth (`:72-75`) | browser | ❌ (tenants sign in through the hub) | open: §7, question 2 |
| `/health` | health | ✅ | ✅ |
| `GET /api/public/dashboard/stats` | api | ✅ (reads `published`) | — |
| `GET /api/user` (`:179-184`) | flexible | ✅ (from the hub JWT) | ✅ (from the admin gate) |
| `GET /api/unified-data` | api | ✅ JWT required | — |
| `POST /api/nl-query`, `/api/nl-query/test` (`router.ex:194-195`) | api | ❌ **retired** (Jason, 2026-11-28), with `NLQueryController` and its Ollama call | — |
| `/mcp` (new, §4.10) | — | ✅ OAuth bearer token from sertantai-auth, audience-bound | — |
| `/api/v1/*` JSON:API with OpenAPI (new, §4.10) | — | ✅ the same token, or the hub cookie | — |
| `/api/agent/*` (reserved, MCP phase 5) | — | — | later: a service token, verified in the app (§4.10) |
| `POST /api/gatekeeper/authorize_shape` | jwt | ✅, with the `where` set on the server (#15) | — |
| `GET /api/cases/:id`, `/notices/:id`, `/offenders/:id`, `GET /api/offences`, `/api/offences/:id` (`:238`), `GET /api/agencies` | api | ✅ JWT required, reads `published` | ✅ reads `workbench` |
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
│   ├── cases, notices, offenders, offences, breaches, violations,
│   │   legislation, agencies, metrics                                       ← working copies (shared tables)
│   ├── scraped_cases, scrape_sessions, processing_logs, scraping_configs
│   ├── enrichments, enrichment_validations, offender_match_reviews, events
│   ├── users, tokens, user_identities                                       ← local admin accounts (§7 q2)
│   ├── releases, release_items, release_holds                               ← new (§4.4)
│   ├── oban_jobs, oban_peers                                                ← Oban prefix "workbench"
│   └── legacy, review for drop in step 3: case_processing_logs, ea_case_processing_logs,
│       hse_page_processing_logs, ehs_sync_batches, ehs_sync_logs, ehs_sync_sessions,
│       simple_sync_sessions, sync_logs, sync_progress, sync_sessions
├── published   tenants read; only the Publish job writes
│   └── cases, notices, offenders, offences, breaches, violations, legislation, agencies, metrics
└── app         tenant-owned writes
    └── consent_settings   (consent/storage.ex saves to the DB for signed-in users)
```

Every table in `priv/resource_snapshots/repo/` is placed above. The legacy tables are left over from the Airtable sync and the old processing logs. Step 3 checks whether any code still uses them, and drops the unused ones with Jason's go.

**The tenant `:browser` pipeline** (`router.ex:26-31`):
- the tenant image compiles a variant **without `load_current_user`**, which reads `workbench.users`;
- a tenant's identity comes only from the hub JWT;
- `consent_settings` is keyed by the JWT's `sub` instead of a local user id, a change made in step 7.

**Database roles:**

| Role | `workbench` | `published` | `app` | Used by |
|---|---|---|---|---|
| `enforcement_admin` | all | all (the Publish job only, by convention and by test) | all | the admin image, migrations |
| `enforcement_tenant` | none | `SELECT` | `SELECT, INSERT, UPDATE` | the tenant image |
| `enforcement_electric` | none | `SELECT` | none | Electric: `REPLICATION`, using a publication created in advance (below) |

**Electric's grants.** By default, Electric wants to own the tables it syncs, so that it can create the publication and set `REPLICA IDENTITY FULL` itself (https://electric-sql.com/docs/guides/postgres-permissions). Here, `enforcement_admin` owns the tables, so the migrations do both: they create `electric_publication_default` on the `published` tables and set `REPLICA IDENTITY FULL`. Electric then runs in its manual-publishing mode, with `REPLICATION` and `SELECT` only. Step 2's spike confirms that this works with the Electric version we use. If it doesn't, Electric gets ownership of the `published` tables, and the Publish job writes them through grants given to `enforcement_admin`.

**Same resources, two schemas.** Ash's schema-based multitenancy (`multitenancy strategy: :context`) maps one resource to the same table in several Postgres schemas:
- the "tenant" is the schema name, `"workbench"` or `"published"`;
- ash_postgres generates *tenant migrations* (`priv/repo/tenant_migrations`) and applies them to every schema that `Repo.all_tenants/0` lists, so the schema of both copies changes in one migration.

How each image uses it:
- the admin image passes `tenant: "workbench"`;
- the tenant image always passes `tenant: "published"`;
- the Publish job reads from one schema and writes to the other with Ash bulk actions, staying inside the Ash rules in CLAUDE.md.

**Admin-only resources** (scrape sessions, reviews, releases) are ordinary resources with `postgres do schema "workbench" end`.

Today `Repo.all_tenants/0` raises (`lib/ehs_enforcement/repo.ex:11`). It would return `["workbench", "published"]`. And `EhsEnforcement.Release.migrate/0` (`lib/ehs_enforcement/release.ex`, called by `deploy-prod.sh:374`) runs only standard migrations, so it gains a tenant-migration pass.

**The spike is its own step, step 2, with a stop.** It runs on a throwaway test DB and **passes** only if all of these hold:
1. One resource reads and writes the same table in both schemas, with `tenant:`.
2. Tenant migrations apply to both schemas through `Release.migrate/0`.
3. AshOban triggers on a context-multitenant resource still schedule and run in `workbench`.
4. An Ash bulk upsert copies rows from `workbench` to `published` in one transaction.
5. Electric streams a change to `published` under the grants above.
6. `mix ash.codegen --check` is clean.

**If any of these fails, the session stops and goes back to Jason** before the fallback is chosen. The fallback is two resource modules per table, generated from one shared attribute macro, with `schema` set on each.

**Moving the existing tables** needs a hand-written migration (`ALTER TABLE … SET SCHEMA workbench`), then `CREATE TABLE published.… (LIKE workbench.… INCLUDING ALL)`, then a first full release. Codegen would emit drop and create instead, which loses the data. The resource snapshots are then regenerated, and `mix ash.codegen --check` must come back clean.

**Electric** publishes `published.*` only:
- the gatekeeper allows `published` tables only, with a `where` set on the server (#15);
- admin doesn't use Electric. Scrape progress uses the existing SSE stream, and the frontend's `scrape_sessions` shape (`frontend/src/lib/electric/sync.ts:341-353`) is removed.

**`plugs/jwt_auth.ex:150`** runs raw SQL (`set_current_org_id`) in the tenant path. #15 removes it: enforcement's data isn't per-org, so it has no RLS role.

### 4.4 The release and QA gate

This answers "how do we control release of data into production?"

**The lifecycle of a release:** `draft → checking → checks_failed | awaiting_approval → approved → publishing → published | failed`, plus `rolled_back`.

**Deletions are tombstones, not hard deletes.**
- The shared tables (cases, notices, offenders, offences, breaches, violations, legislation, agencies) get the `ash_archival` extension. It's a new dependency; it isn't in `deps/` today.
- `destroy` then sets `archived_at` instead of deleting the row, and reads filter archived rows out by default. That covers the existing hard deletes:
  - the `defaults([:read, :update, :destroy])` in `case.ex:204` and the other resources;
  - `Ash.destroy` in `duplicates_controller.ex:49`;
  - `DELETE /api/agencies/:id`.
- An `:unarchive` action restores a row, and a `:purge` action really deletes, admin only and for test fixtures.
- `published` carries no archive column: the Publish job really deletes archived rows there, so tenants never see them.
- Step 3 owns this.

**What a release does:**

1. **Draft, which freezes the batch.**
   - The draft job selects every shared-table row in `workbench` whose `updated_at` (or `archived_at`) is later than the last published release's watermark. It leaves out any row in `release_holds`.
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
   - **Regressions:** a sample diff against `published`, listing which field changes are allowed.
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
   - A `RollbackRelease` job restores the before-images of release N in one transaction. It's only allowed on the newest published release.
   - It puts every `row_id` in the release into `release_holds`, so the next draft skips those rows.
   - A hold is lifted when the row is edited after the rollback, with the fix showing as a newer `updated_at`, or when an admin clears it by hand.
   - The watermark stays at release N's, so the held rows aren't lost: once their holds clear, they go into a later release.
   - Older problems are fixed forward, or with point-in-time recovery.

**Why auto-release is safe enough here:** enforcement's records are simple and append-mostly (cases, notices, offenders). The checks cover the ways a scrape goes wrong: mass deletion, missing fields, orphans, duplicates and unreviewed matches. Only the newest release can be rolled back.

**Tightening the gate:** the check set is versioned. Until it has run clean on real releases, it starts strict (any warn holds the release), and it's relaxed only by a code change, which goes through review.

**Backups:** point-in-time recovery (pgBackRest or WAL-G to a Hetzner Storage Box), with a restore test, in place before the admin image writes in prod.

### 4.5 The dev database and schema changes

- **Schema flows dev → prod.** Schema changes are made in dev as Ash migrations and tenant migrations, reviewed, and released in the images. In prod they're applied by the admin image's migrate step (`scripts/deployment/deploy-prod.sh --migrate`). The tenant image never migrates.
- **Data flows prod → dev only.** The dev DB is refreshed from the latest prod backup by a restore script with Jason's go. That replaces `scripts/development/copy-prod-data.sh`, whose host is a placeholder.
- **Dev data is disposable.** Nothing in dev is the only copy of anything, which removes the 2025-12-17 failure mode.
- **Dev can still scrape** into its own `workbench`, preferably from fixtures, and test releases into its own `published`.
- **Changes to published tables** go to both schemas in one tenant migration. Electric invalidates the shapes of a changed table, and clients refetch. Each release note says which shapes refetch.
- **Destructive schema changes** (drops, type changes) are done in two steps: add the new column, release, then drop the old one in a later version.

### 4.6 Access and admin identity (decided: oauth2-proxy with GitHub)

Jason decided this on 2026-11-28. Tailscale was dropped: Jason doesn't want access to go through the Tailscale app. Cloudflare Access was the runner-up, set aside because it needs the DNS on Cloudflare and a third party in the path. Both comparisons are in the session doc.

**Requirements (unchanged):**
1. Nothing reaches the admin image from the internet without an identity check that the image doesn't make itself.
2. Every request carries a verified admin identity.
3. A plug turns that identity into an Ash actor, `%EhsEnforcement.Admin.Actor{login, role: :admin}`. Policies authorise only that actor, and every admin Ash call passes `actor:`.
4. Dev and test use a stand-in identity. Negative tests cover a missing identity, a forged identity and a login that isn't on the allowlist.

**The design:**
- **Hostname:** a separate admin hostname (for example `enforcement-admin.sertantai.com`; Jason names it), served by the stack nginx with TLS.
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

**Enforcement's own GitHub OAuth** (AshAuthentication, `GITHUB_ALLOWED_USERS`, the collaborators-API check) is redundant behind oauth2-proxy. Its retirement is recommended in §7, question 1.

### 4.7 The frontend split

- **One SvelteKit tree, two builds.** `svelte.config.js` reads `APP_ROLE` at build time and sets `kit.files.routes`:
  - **tenant:** `src/routes`, holding the public and tenant pages;
  - **admin:** `src/routes-admin`, which `/admin/*` moves into.
- Shared code stays in `src/lib`. Admin-only lib code (`lib/query/{admin,cases-edit,…}.ts`, `stores/{scrapeSessions,sse}.ts`) moves to `src/lib/admin/`, and a lint rule stops tenant routes importing it.
- `PUBLIC_APP_ROLE` lets the shared layout hide the admin chrome.
- **The tenant build** stays adapter-static, with prerendering, served by the stack nginx as today. `npm run check:prerender` keeps passing.
- **The admin build** is adapter-static too, served by the admin Phoenix (`Plug.Static` from `priv/static/admin`) on the admin hostname, behind the same nginx and oauth2-proxy gate.

### 4.8 Scrapers

- They stay in the admin container on the VPS.
- **Lifeline:** add `Oban.Plugins.Lifeline` (it isn't configured today; `config/config.exs:108`) so that jobs orphaned by a restart are rescued.
- **The fallback:** a regulator that blocks the VPS gets a PC worker. It's an admin-image node that runs only that regulator's queue. It reaches the prod Postgres through an **SSH tunnel** (the way legal applies its deltas), with a DB role limited to `workbench`. Its results still go through releases.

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

**What this depends on:** real MCP clients need sertantai-auth to act as the OAuth 2.1 authorisation server (auth#23: metadata, PKCE, client registration, a `resource` audience per service). This design doesn't block on it: until then, the tenant actor comes from the hub cookie, and the MCP proof uses a test token.

**The proof, before building.** It's part of the step 2 spike, so it runs before any step that writes:
7. In a tenant-role build on the spike branch, an `ash_ai` `/mcp` endpoint serves one read tool (`search_cases`) over `published` to MCP Inspector and Claude Code, using a test token signed by a test key.
8. The same action is served through `ash_json_api` at `/api/v1/cases`, with an OpenAPI document.
9. A request with no token, an expired token or a wrong-audience token gets a 401 with a `WWW-Authenticate` header that points to the resource metadata. No anonymous read succeeds.

If 7–9 can't pass without changing the schema design, the session stops and goes back to Jason, the same as a failure of criteria 1–6.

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
- **#17.** MCP and the JSON API in the tenant image over `published` (§4.10). They're proven in step 2 and built after #15. The research doc's anonymous phase 1 is dropped. NL Query is retired.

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
| 1 | Compile-time role: the router, Oban and the supervision children by role; split the mixed controllers; CI for both roles | `config/config.exs`, `router.ex`, `application.ex`, `controllers/api/*`, `Dockerfile`, `.github/workflows/ci.yml`, `test/test_helper.exs` | Both CI jobs pass. The tenant job shows 404 on every admin path from §4.2. `mix compile --warnings-as-errors` passes for both roles | none (test sandbox only) |
| 2 | **Spike:** context multitenancy, tenant migrations, AshOban, bulk copy, Electric grants; **the MCP and JSON API proof** | throwaway branch: `repo.ex`, `release.ex`, one resource, an `/mcp` route, `ash_json_api` | The 6 criteria in §4.3 and criteria 7–9 in §4.10 pass. **If any fails, stop and go back to Jason** | none (a throwaway test DB) |
| 3 | Schemas, DB roles, table placement, `ash_archival`, legacy table review, Oban prefix, Electric publication | resources in `enforcement/`, `scraping/`, `consent/`; `repo.ex`; `release.ex`; `priv/repo/migrations`; `tenant_migrations`; `config/*` | `ash.codegen --check` is clean. Dev row counts match before and after. Tests run as the tenant role and prove it can't write. Destroy archives the row | **dev DB backup; the migration run; role creation; dropping the legacy tables** |
| 4 | Admin actor and policies on every admin resource and action; `actor:` on every call; the stand-in plug | `admin/actor.ex`, `plugs/admin_stand_in.ex`, the resources and controllers in §4.6 | Policy tests pass: allowed with the admin actor, forbidden with no actor and with a tenant actor | none |
| 5 | Frontend split into two builds | `svelte.config.js`, `src/routes-admin/`, `src/lib/admin/`, an ESLint rule | Both builds pass. `check:prerender` passes. The tenant bundle contains no `/admin` code (grep the build) | none |
| 6 | Releases: resources, the draft that freezes items, the checks, Publish, Rollback and holds, `/admin/releases` | `enforcement/releases/*`, `src/routes-admin/releases/` | Tests show: a blocker check stops a release; an edit after the draft isn't published; approve then publish; rolling back N puts its rows on hold and the next draft skips them | **the migration run** (`releases`, `release_items`, `release_holds`) |
| 7 | The smaller #15 (tenant auth), backend then frontend; consent keyed by the JWT `sub`; drop `set_current_org_id`; retire NL Query | `plugs/*`, `gatekeeper_controller.ex`, `consent/*`, `nl_query_controller.ex` (removed), a migration, `frontend/src/lib/stores/auth.ts` | #15's pass rule, including the negative token tests | **the migration run** (dropping the function, the consent key) |
| 8 | Prod: the oauth2-proxy gate (§4.6), backups, a test scrape, cutover | stack compose (oauth2-proxy, the internal network) and nginx (`auth_request`, header stripping), `scripts/deployment/deploy-prod.sh` (two containers), `plugs/admin_gate.ex` | A restore test passes. Each regulator returns at least one page at the normal rate (no 403s or 429s, no captcha), from a scratch DB. `check-crawlable.sh` passes. A tenant reads published data. Admin is unreachable without the gate | **each prod write, itemised:** (a) a full pre-cutover `pg_dump` of the prod DB; (b) point-in-time-recovery setup; (c) the test scrape into a scratch DB; (d) creating the prod roles; (e) the prod `SET SCHEMA` and tenant migrations; (f) the first full release; (g) deploying both images, oauth2-proxy, the GitHub OAuth app and the admin DNS record; (h) gating the hub tile. **Rollback:** redeploy the previous single image and restore dump (a) |

## 7. Open questions (Jason)

1. **Retire enforcement's GitHub OAuth** (AshAuthentication, `GITHUB_ALLOWED_USERS`, the collaborators check) and the `users`, `tokens` and `user_identities` tables? oauth2-proxy makes it redundant, so **I recommend retiring it**, in step 4.
2. **The admin hostname.** For example `enforcement-admin.sertantai.com`.
3. **auth#23 timing:** MCP needs it for real clients, and the agent route needs it for service tokens. Build MCP against the hub cookie and a test token first, or wait for auth#23?

**Decided on 2026-11-28:**
- two images;
- the oauth2-proxy gate (Tailscale dropped);
- NL Query retired;
- auto-release when the checks pass;
- MCP and API access for signed-in users only.

**Where the "admin is GitHub-based" constraint comes from:** Jason's answer in the stopped #15 planning on 2026-11-27, recorded in the session plan's appendix (`~/.claude/plans/sharded-noodling-fox.md`, which is copied to `.claude/plans/` at close).

## 8. Response to the Fable reviews

### Round 1 (0.1 → 0.2)

| # | Sev | Finding | Answered in |
|---|---|---|---|
| 1 | Blocker | Role switch undecided | §4.1: compile time, two images, `ENFORCEMENT_ROLE`, no Oban in the tenant image |
| 2 | Blocker | No route-by-role table | §4.2. NL Query is §7 question 3 |
| 3 | Blocker | The admin gate contradicts itself | §4.6: the requirements for any gate, plus the Tailscale sidecar, loopback bind and trust rule; actor; dev and test (the gate is replaced by oauth2-proxy in 0.4) |
| 4 | Blocker | Schema choices open | §4.3: the schemas, the roles, the Oban prefix, Electric, `set_current_org_id`, a hand-written migration. Users and tokens are §7 question 2 |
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
