# Admin/Production Split for Enforcement

**Status:** proposed (2026-11-28). This doc is the decision, not yet the work.
**Session:** `.claude/sessions/2026-11-28-admin-production-architecture.md`.
**Related:** #13 (`/admin` crash), #15 (auth alignment), #16 (versioning), #17 (MCP).

## 1. Problem

Enforcement serves two audiences from one app, one image and one database:

- **Admin (the operator):** gets the data in. That means:
  - scrapers for 9 regulators, run by Oban crons;
  - AI enrichment through RunPod, OpenAI or Ollama;
  - matching against Companies House;
  - duplicate and match review;
  - editing records and managing agencies.

  This is about 60% of `lib/` and about 60% of the frontend route code.
- **Tenants (signed-in customers):** read the curated cases, notices, offenders, offences, legislation and metrics.

Today every admin route sits in the plain `:api` pipeline, which requires no sign-in. The scrape SSE stream has no pipeline at all, and only `User` has Ash policies. Prod is down on purpose (2026-11-27). Admin must leave the internet-facing app before prod comes back.

Legal solved the same problem in 2026-07/08: legal became a local-only workbench, and compliance became the production app. That split left two problems:

- **Sharing:** a local workbench can't serve a second admin.
- **Remote use:** it can't be used away from the PC it runs on.

Compliance's session (2026-11-28) reported more friction, all of it from the two apps sharing one database across two repos:

- No app can see which tables the other owns. Legal's docs list compliance's live `law_change_snapshots` as an orphan to drop.
- A restore is all-or-nothing and rolls back both apps.
- A legal schema change can break compliance's raw SQL, and no check covers both repos.
- The Ash resources are duplicated in both repos.
- Prod lags until the operator applies the next delta by hand over SSH. The last delta was applied on 2026-08-14.

Enforcement also differs from legal in one important way. **Its prod already scrapes itself.** The same image runs the Oban crons in prod (daily HSE, weekly EA and NRW, monthly SEPA, CAA, OPSS, ORR, MCA and FRA). There's no dev-to-prod push. Legal's model would therefore add a step enforcement doesn't need today: a manual push to prod.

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

## 3. Options

Score: ✅ good, ⚠️ workable with a caveat, ❌ poor.

| | 1 Multi-admin | 2 Away from PC | 3 Data safety | 4 Attack surface | 5 Cost/ops | 6 Scrapers | 7 Identity | 8 Stack fit | 9 Migration |
|---|---|---|---|---|---|---|---|---|---|
| **A1** Local workbench + Tailscale Serve | ✅ by invite | ⚠️ only while the PC is on | ⚠️ the PC is the source; a push step to prod | ✅ none added | ✅ free tier (licence unclear) | ✅ residential IP | ✅ `Tailscale-User-Login` | ✅ legal's model | ❌ new push pipeline, prod stops scraping |
| **A2** Local workbench + Cloudflare Tunnel/Access | ✅ ≤50 free | ⚠️ only while the PC is on, browser only | ⚠️ as A1 | ✅ none on the VPS | ✅ free | ✅ residential IP | ✅ Access JWT (GitHub) | ✅ | ❌ as A1 |
| **A3** Local + Headscale/NetBird | ✅ | ⚠️ PC on | ⚠️ | ⚠️ a control server to run | ❌ more ops | ✅ | ⚠️ own OIDC | ✅ | ❌ |
| **B1** Admin container on the VPS, reachable only over the tailnet | ✅ | ✅ always on | ✅ one DB, one source | ✅ not on the public internet | ✅ same box, free tier | ⚠️ datacenter IP (prod scrapes from it today, untested since) | ✅ tailnet identity + in-app allowlist | ⚠️ differs from legal | ✅ smallest |
| **B2** Admin on a second VPS | ✅ | ✅ | ✅ | ✅ best isolation | ⚠️ ~EUR 6/mo, twice the patching | ⚠️ datacenter IP | ✅ as B1 | ⚠️ | ⚠️ |
| **B3** Admin routes kept in the tenant app behind a role | ✅ | ✅ | ⚠️ | ❌ scrapers and AI keys internet-facing | ✅ | ⚠️ | ⚠️ needs an admin role in auth | ❌ | ✅ (today's shape, plus #15) |
| **C** Hosted admin UI + Oban, workers anywhere (PC as an optional worker) | ✅ | ✅ | ⚠️ a home PC holds DB credentials | ⚠️ the tailnet must reach Postgres | ⚠️ more moving parts | ✅ residential IP when needed | ✅ | ⚠️ | ⚠️ |
| **D1** Staging DB → logical replication → prod | — | — | ❌ no release boundary; rollback is PITR | ⚠️ | ⚠️ DDL on both sides | — | — | ⚠️ | ⚠️ |
| **D3** Staging → versioned publish (TRUNCATE+COPY in one txn, release row) | — | — | ✅ explicit releases, rollback | ✅ | ⚠️ moderate | — | — | ✅ fits legal's deltas | ⚠️ |

C and D are data-flow patterns. They combine with A or B rather than replacing them, so a "—" means the criterion is set by the access choice.

**Sources:**

- **A1:**
  - Tailscale Serve and its identity headers: https://tailscale.com/kb/1312/serve
  - Free plan and pricing: https://tailscale.com/kb/1154/free-plans, https://tailscale.com/blog/pricing-v4
- **A2:**
  - GitHub as the identity provider: https://developers.cloudflare.com/cloudflare-one/integrations/identity-providers/github/
  - Validating the Access JWT: https://developers.cloudflare.com/cloudflare-one/access-controls/applications/http-apps/authorization-cookie/validating-json/
- **A3:** https://www.bitdoze.com/netbird-vs-headscale-vs-tailscale/
- **B1, B2, B3:**
  - NCSC on admin interfaces: https://ncsc.gov.uk/collection/secure-system-administration/protect-your-administration-interfaces
  - OWASP on separating admin and user apps: https://sqwrl.gitbooks.io/owasp-developer-guide/content/04-OperationalSecurity/Administrative-Interfaces.html
  - oauth2-proxy: https://github.com/oauth2-proxy/oauth2-proxy
- **B2:** Hetzner's 2026 price change: https://docs.hetzner.com/general/infrastructure-and-availability/price-adjustment/
- **C:**
  - Splitting Oban queues across nodes: https://hexdocs.pm/oban/splitting-queues.html
  - Oban peers: https://hexdocs.pm/oban/Oban.Peer.html
  - Postgres over Tailscale: https://tailscale.com/docs/privileged-access-management/how-to/access-database/postgresql
- **D1:**
  - Logical replication restrictions: https://postgresql.org/docs/16/logical-replication-restrictions.html
  - Electric's Postgres permissions: https://electric-sql.com/docs/guides/postgres-permissions
- **D3:**
  - Swapping tables: https://docs.gitlab.com/development/database/swapping_tables
  - Postgres table renames: https://brandur.org/fragments/postgres-table-rename
- **Datacenter IPs and bot scoring:** https://scrapfly.io/blog/how-to-bypass-akamai-anti-scraping/
- **Backups:** https://pgbackrest.org

## 4. Recommendation

**B1 for access, with one repo, two roles and one database split by schema.** The PC becomes optional extra worker capacity (C) only if a regulator blocks the VPS.

### 4.1 One repo, two deployable roles

Don't split enforcement into two repos the way legal and compliance are. Most of compliance's friction comes from having two repos (duplicated Ash resources, schema changes that neither repo can check against the other). One codebase removes it.

- A runtime `role` setting, `:tenant` or `:admin`, decides what each container starts.
- **The tenant role** starts:
  - the read-only API, the gatekeeper and the public pages;
  - no admin router scopes and no SSE;
  - no Oban queues or crons, and no AI keys or scraper config.

  Admin routes are left out of the router at compile time or boot, not just hidden behind a check.
- **The admin role** starts:
  - the admin API, SSE and the Oban queues and crons;
  - the admin frontend build.
- In dev, both roles run against the one local DB, `sertantai_enforcement_dev`, as today.
- The frontend builds twice from one tree: the tenant build excludes `/admin/*`, and the admin build includes it.

### 4.2 One database, split by schema and role

- **Shared schema** (`public`): the reference tables tenants read: cases, notices, offenders, offences, legislation, agencies, metrics and consent settings.
- **`admin` schema:** everything admin-only: scrape_sessions, scraped_cases, processing_logs, scraping_configs, enrichments, enrichment_validations, offender_match_reviews, events, users, tokens, user_identities and oban_jobs.
- **Database roles:**
  - the tenant container connects as a role with `SELECT` on the reference tables only, plus its own few tables;
  - the admin container's role writes to both schemas.

  This puts the ownership in the database, the thing compliance asked for, without a second database or a publish pipeline.
- **No staging-to-prod publish step for now.** Enforcement's scrapes already land in staging (`scraped_cases`) and go through processing and review before they reach the reference tables. A D3-style versioned release can be added later if bad curation reaching tenants becomes a real problem.
- **Point-in-time-recovery backups before the admin role writes in prod:**
  - pgBackRest or WAL-G to a Hetzner Storage Box;
  - a restore test.

  The stack's backups don't cover this today (compliance reports the same gap).

### 4.3 Access and admin identity

- **The network gate:**
  - the admin container listens only on the VPS's tailnet interface, published with Tailscale Serve;
  - there's no public DNS name and no nginx route;
  - admins join the tailnet with GitHub sign-in, and a phone works through the Tailscale app.
- **The in-app gate:** a plug accepts a request only if the Serve-injected `Tailscale-User-Login` is on an allowlist (`ADMIN_LOGINS`, GitHub logins). This keeps "admin is GitHub-based" (Jason, 2026-11-27) with **no change to auth's model**. It replaces the local GitHub OAuth and the collaborators-API check in the admin role.
- **Fallback if Tailscale's free plan doesn't fit a not-for-profit:**
  - Tailscale Standard at 50% off;
  - or Cloudflare Tunnel with Access (free for up to 50 users, GitHub as the identity provider), with the app verifying the Access JWT.

### 4.4 Scrapers

- They stay on the VPS in the admin container, which is how prod already works.
- Before cutover, run one slow, polite scrape per regulator from the VPS IP.
- Any regulator that blocks it gets a PC worker. It joins Oban over the tailnet, runs only that regulator's queue, uses a role limited to `admin` plus the reference tables it writes, and relies on Lifeline to recover jobs from a sleeping laptop.

### 4.5 Why not legal's model

- A1 and A2 answer "more than one admin" but not "away from the PC". They also add a manual push to prod that enforcement doesn't need, and they make prod data only as fresh as the last push.
- B1 answers both questions, keeps one source of truth, and adds nothing to the public internet.

## 5. Effects

### On the issues

- **#15 (auth alignment):** shrinks to **tenant read access only**:
  - the cookie JWT, with key choice by kid, the iss and aud checks and the `act` rejection;
  - sign-in required on every API read;
  - an actor built from the claims, and read-only Ash policies;
  - a server-side `where` in the gatekeeper;
  - the frontend credentials mode and refresh.

  The question of how the tenant app recognises its admin goes away, because the tenant app has no admin. The admin identity becomes the tailnet allowlist (§4.3).
- **#13 (`/admin` crash):** it's a frontend bug, so fix it as before; the fix ships in the admin build.
- **#16 (versioning):** both roles get the same version from the one repo, which keeps versioning simpler.
- **#17 (MCP):** a tenant-side read feature, so it depends on the smaller #15. `NLQueryController` calls the AI endpoint directly, so it needs a decision: keep it in the tenant role (with its key) or retire it for MCP.

### On the other apps

- **Legal and compliance:** nothing changes for them. This doc doesn't propose changing them. The same pattern would work for them too (a hosted legal admin over the tailnet, plus schema ownership in the shared DB). That's Jason's call, and a separate session.
- **The hub:** gate the Enforcement tile with `apps.enforcement` once #15 lands. Admins don't sign in through the hub.
- **Auth:** register enforcement in `app_services`. There's no admin role and no new claim. The stale enforcement entries in auth's port doc still need fixing.
- **The stack:**
  - a Tailscale node on the VPS, two enforcement containers (tenant and admin) and two Postgres roles;
  - nginx keeps only the tenant routes;
  - check that the `/electric/` route isn't open;
  - enforcement's JWKS URL should be `http://sertantai-auth:4001`.

## 6. Migration outline

1. **Role switch:** a `role` config that decides which router scopes, Oban queues and crons, and supervision children start. Tests check that tenant-role routes return 404 for every admin path.
2. **Schema split:** move the admin-only tables to the `admin` schema with Ash migrations, and set up the two DB roles. This needs Jason's go and a dev DB backup first.
3. **The smaller #15:** tenant read access with the hub's JWT (backend, then frontend).
4. **Frontend split:** tenant and admin builds from one tree, with `/admin/*` excluded from the tenant build and `npm run check:prerender` still passing.
5. **The admin gate:** a plug that checks `Tailscale-User-Login` against an allowlist, with negative tests (no header; header present but the request didn't come from localhost; a login not on the list).
6. **Backups:** point-in-time recovery for the enforcement prod DB and a restore test. Stack session; Jason's go.
7. **Scraper check:** one polite scrape per regulator from the VPS IP. Any regulator that blocks it moves to a PC worker.
8. **Cutover:** deploy the tenant and admin containers, set up Tailscale Serve, gate the hub tile and bring prod back up. Stack and hub sessions; Jason's go.

## 7. Open questions

- Is a not-for-profit's operational use "non-commercial" under Tailscale's Personal plan? Ask Tailscale. The fallback is in §4.3.
- Has anything changed since prod last scraped from Hetzner? Step 7 answers this.
- How does Electric behave if a D3-style publish is added later (a TRUNCATE and reload in one transaction)? Test it before adopting.
- Should the pattern go stack-wide (legal and compliance)? Jason decides; it's out of scope here.
