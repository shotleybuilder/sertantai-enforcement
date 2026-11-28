---
session: Admin/Production Architecture
type: review
status: active
opened: 2026-11-28
plan: ~/.claude/plans/sharded-noodling-fox.md   # approved 2026-11-28; copied to .claude/plans/ at close
---

# Session: Admin/Production Architecture (ACTIVE)

## Problem

Legal was split into a local admin workbench (legal) and a production SaaS (compliance), sharing one Postgres in dev, with the prod DB updated from the workbench. Enforcement likely needs the same split, which takes all admin paths out of prod. Two problems remain with legal's split: a local app can't easily be shared with more than one user, and it can't be used away from the PC it runs on. #15 (auth alignment) is on hold until this is decided.
Plan: `~/.claude/plans/sharded-noodling-fox.md`, approved 2026-11-28.

## Todo

- ✅ Read: legal's split plan and its 6 session docs. Ask the legal and compliance sessions what friction remains (the shared dev DB, prod DB updates, deploys, remote use).
- ✅ Read: inventory enforcement's admin versus tenant split (routes, scrapers, jobs, tables, frontend pages).
- ✅ Review: web research on patterns A–D against the criteria, with sources.
- ✅ Review: draft `docs-dev/architecture/admin-production-split.md` (problem, options scored against the criteria, recommendation, migration outline, effects on #13, #15, #16 and #17 and on the other apps).
- ✅ Triage: a Fable `plan-reviewer` reviews the decision doc. Triage each finding in the session doc.
- ✅ Fix: revise the doc, then put the recommendation to Jason as `## Decision 1`.
- ⬜ Close: `/session-close`. Commit the doc, the session doc, the plan and the review report by path (Jason's go). Write the new #15 scope. Draft notes to the peers, which are sent on Jason's go.

## Pass rule (fixed)

1. The doc exists and covers every pattern A–D, plus any the research adds, scored against all 9 criteria, with at least one source per pattern.
2. It makes one recommendation and gives the reason, a migration outline in at most 8 steps, and its effect on #13, #15, #16 and #17 and on legal, compliance, the hub, auth and the stack.
3. The friction answers from legal and compliance are recorded in this doc. If a peer can't answer, the doc says so.
4. The plan-reviewer report is saved in `.claude/reviews/`, and every finding has a triage of Take, Contest (with evidence) or Parked.
5. `git diff --stat` shows only docs: the decision doc, this session doc, the plan copy and the review report.

**The stop:** go back to Jason before carrying on if the research points to changing legal or compliance as well; if the recommendation needs a change to auth's model (an app-owner or admin role); if the peers' friction contradicts the legal split's recorded outcome; or if the plan-reviewer finds a Blocker.

## Scope

- **In (read-only):** legal's split plan, sessions, deploy and sync setup; compliance's data access; enforcement's routes, controllers, scrapers, Mix tasks, jobs, tables and frontend admin routes; the stack compose and nginx for enforcement, legal and compliance; web sources.
- **Written:** `docs-dev/architecture/admin-production-split.md`, this doc, the review report in `.claude/reviews/`.
- **Out:** app code, config, migrations, the dev DB, other repos (questions to peers only), prod.
- **Cross-service:** may affect legal, compliance, the hub (tile, admin sign-in), auth (an admin or app-owner role) and the stack (nginx, a private network or tunnel). Recorded here only; changes are later sessions.

**Criteria:** (1) more than one admin user; (2) use away from the PC; (3) data safety and a clear source of truth; (4) prod attack surface; (5) cost and ops load; (6) scraper fit; (7) admin identity and #15; (8) fit with legal and compliance; (9) migration effort.

**Patterns:** A local workbench reached remotely (private network or gated tunnel); B admin as a separate hosted service; C control and data planes split; D staging DB then publish.

## Dependencies

- ✅ Session model alignment (closed 2026-11-27)
- ✅ Answers from the legal and compliance sessions (2026-11-28)

## Read: legal's answers (2026-11-28)

This came from legal's amending-law build lane, so most answers are "don't know".
- **Delta-sync incidents:** none the lane knows of. Legal's session index has no bugfix session for a bad delta apply; the sync sessions there are all build phases.
- **Remote use or a second admin:** no plan the lane knows of.
- **What hurts:** heavy local runs. A fresh read of every amending law takes about 25 minutes. Corpus scripts run one at a time unless a memory check approves running in parallel, and a 5-wide run with a VM open once crashed the PC. So the PC's capacity, not just its being local, is a limit. That argues for a server-side or worker option for heavy jobs.

## Decision 1: Architecture fixes after the review (2026-11-28)

- **Role split (finding 1):** Jason chose **two images** from one repo, with the role set at build time.
- **Retiring the local GitHub login:** **left open.** Jason hasn't decided on Tailscale yet and wants to read the doc and the review first.
- **Fixing the gate and schema Blockers (3 and 4):** Jason said **"discuss first"**. The doc stays as drafted until then.

## Decision 2: Release control and the dev DB (2026-11-28)

- **Jason's summary of the direction:** two images (tenant and admin), one app, all scraping and transformation on the VPS.
- **Jason's new requirements:**
  - a QA gate on the release of data into production;
  - a dev DB that can evolve.

  These became criteria 10 and 11.
- **The answer is in doc v0.2:**
  - three schemas, `workbench`, `published` and `app`, with DB roles per image;
  - Ash context multitenancy for the shared tables, which needs a spike first;
  - releases with automated blocker checks, then a human approval, then a Publish in one transaction with before-images, and rollback of the newest release;
  - schema changes go dev → prod by migration, and data goes prod → dev by restore only.
- **Still open:** the gate, retiring the local login, NL Query and auto-publish (doc §7).

## Review: Tailscale costs (2026-11-28)

These come from the official page, https://tailscale.com/pricing, read on 2026-11-28.

- **Personal:** $0 for up to 6 users and unlimited user devices. It is "only suitable for non-commercial use". A tailnet on Gmail or a personal GitHub account is treated as personal use; one on a custom domain counts as business use.
- **Standard:** $8 per user per month, billed per seat. **Premium** is $18.
- **Not-for-profit:** "special pricing for eligible not-for-profit organizations". You need documents for the registered entity, then contact Support. The explicit "50%" wording has been removed.
- **The VPS node** is a tagged resource, not a seat. Personal includes 50 of them, and extras are $1 a month each.
- **The page doesn't say** which plans include Serve and the identity headers.
- **Estimate for Standard:**
  - 1 admin: $8 a month ($96 a year);
  - 2 admins: $16 a month ($192 a year);
  - 3 admins: $24 a month ($288 a year).

  It's less with the not-for-profit pricing, at an unknown rate.

## Decision 3: Gate, NL Query, auto-release, MCP access (2026-11-28)

- **Tailscale is dropped.** Jason doesn't want access to go through the Tailscale app. He now sees Tailscale as a fix for a local workbench, which this design no longer has.
- **GitHub for admin is needed on the VPS only.** The PC runs dev, with the stand-in login.
- **The gate is between oauth2-proxy with GitHub and Cloudflare Access with GitHub.** Jason judges the hub-login option and the keep-our-own-OAuth option to be less secure or more wiring. He wants the pros and cons of the two, then a Fable second opinion once he has decided.
- **NL Query is retired** in favour of MCP or an AI-friendly API. The architecture must be **proven against that use before anything is built**.
- **Releases publish automatically** when all checks pass. Enforcement's data is simple next to legal's.
- **MCP access needs an account.** The data is free to account holders but never open: open APIs get too much traffic. This rules out the MCP research's anonymous phase 1.

## Decision 4: The gate is oauth2-proxy (2026-11-28)

The comparison put to Jason:
- **oauth2-proxy:** self-hosted, no third party, needs no DNS move. The admin hostname is public behind GitHub sign-in. The app trusts headers from nginx, which is only safe with network isolation and a shared secret. There's no machine identity, so the agent route needs separate wiring. We patch it ourselves.
- **Cloudflare Access:** the origin is hidden, the identity comes as a signed JWT, and it has service tokens. But it needs sertantai.com's DNS on Cloudflare (the stack uses no Cloudflare today), puts Cloudflare in the traffic path, has a request timeout of about 100 s, and has a disputed 50-versus-3 user limit on the free plan.

**Jason chose oauth2-proxy.** He agreed the plan: commit 0.4, then a Fable second opinion. The doc's §4.6 is rewritten to match.

## Decision 5: Per-role search_path; sign off at 1.0 (2026-11-28)

- **The schema design is a per-role `search_path`**, with the published copy in `public`. Jason chose it "as the option that doesn't break Electric", over Ash context multitenancy, which would have touched about 222 call sites, the jobs and the triggers. Context multitenancy stays as the fallback if the spike fails.
- **The doc is signed off at 1.0**, with no further review cycles. Fable reviews move to each step's own plan.
- **Checked against the dev DB (read-only):**
  - there are no `breaches`, `violations`, `ea_case_processing_logs` or `hse_page_processing_logs` tables, only stale snapshots;
  - all the shared tables have `updated_at`;
  - citext, pg_trgm and uuid-ossp live in `public`, so they move to an `extensions` schema.

## Decision 6: Retire the local login; MCP waits (2026-11-28)

- **Enforcement's own GitHub login is retired** in step 4, and its three tables are dropped there (with Jason's go).
- **MCP waits for auth#23.** Jason: "we don't need workarounds/interim solutions". The step 2 proof uses a test token only.
- **The admin hostname:** I explained what it's for (nginx routing, the GitHub OAuth callback, the cookie scope) and asked Jason to choose between `enforcement-admin.sertantai.com` and `admin.enforcement.sertantai.com`.

## Read: enforcement inventory (2026-11-28)

- **Code split:** about 60% of `lib/` is admin-only (scraping alone is 26.6k of 61.6k lines). About 60% of the frontend route code is admin.
- **Prod scrapes itself:** Oban crons in `case.ex`, `notice.ex` and `metrics.ex` are configured in every environment. There's no dev-to-prod push. The only cross-environment script copies prod to dev (`scripts/development/copy-prod-data.sh`).
- **Mixed modules:**
  - `case.ex` and `notice.ex` hold both the tenant reads and every scrape action and cron;
  - the controllers for cases, notices, offenders, offences and agencies mix tenant reads with admin writes;
  - `NLQueryController` calls Ollama directly.
- **Admin-only tables:** scrape_sessions, scraped_cases, processing_logs, scraping_configs, enrichments, enrichment_validations, offender_match_reviews, events, users, tokens, user_identities, oban_jobs.
- **Electric:** the frontend syncs `scrape_sessions` through Electric, but the gatekeeper doesn't allow that table.

## Parking list

- **Stack:** `ROUTING_ARCHITECTURE.md:140` says `enforcement.sertantai.com`, but `config/runtime.exs` uses `ehs-enforcement.sertantai.com`. Pass to the stack session (Jason's go for the message).

- **Compliance's `SyncController` has no role check**, despite its doc saying "admin role". It belongs to compliance, so I'll tell Jason and not fix it here.
- **Legal's docs list compliance's `law_change_snapshots` as an orphan to drop.** It's a live table. Belongs to legal and compliance; tell Jason.

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Blocker | §4.1, §6.1 | Role switch: runtime vs compile-time, one image or two, the key unnamed; AshOban crons sit inside the tenant-read resources | Take | doc v0.2 §8 |
| 2 | Blocker | §4.1, §6.1 | No route-by-role table; mixed read/write controllers; NL Query missing from §7 | Take | doc v0.2 §8 |
| 3 | Blocker | §4.3, §6.5 | Tailnet bind vs localhost bind contradict; Docker bridge source; no Ash actor; dev/test behaviour | Take | doc v0.2 §8 |
| 4 | Blocker | §4.2, §6.2 | Schema split: tenant-written tables, users/tokens fate, Oban prefix, Electric for admin, migration method, role names | Take (decide the principles; defer the DDL to the step's own plan) | doc v0.2 §8 |
| 5 | Major | §4.1, §6.4 | Frontend split mechanism and what serves the admin build | Take | doc v0.2 §8 |
| 6 | Major | §6.7–8 | Prod scrape test and cutover lack Jason's go, rate, target, rollback | Take | doc v0.2 §8 |
| 7 | Major | §6 | Steps lack files and tests | Take (state that each step gets its own plan; add the done check per step) | doc v0.2 §8 |
| 8 | Major | §4.3 | "Admin is GitHub-based" decision not recorded in the repo | Take (it's in this session's plan appendix; cite it) | doc v0.2 §8 |
| 9 | Nit | §1, §4.4 | FRA is weekly; Lifeline isn't configured | Take | doc v0.2 §8 |
| 10 | Blocker | doc v0.2 §4.4 | Tombstones assumed: there's no `deleted_at` anywhere, and deletes are hard (`case.ex:204`, the duplicates controller, DELETE agencies) | Take || doc v0.3 §8, round 2 |
| 11 | Blocker | doc v0.2 §4.3 | Table inventory incomplete. Consent *is* saved to the DB for signed-in users (verified; the doc was wrong). `load_current_user` in the tenant pipeline reads `workbench`. 10 tables unplaced | Take || doc v0.3 §8, round 2 |
| 12 | Blocker | doc v0.2 §4.4 | The release batch isn't frozen between checks, approval and publish; after a rollback, the next draft collects the bad rows again | Take || doc v0.3 §8, round 2 |
| 13 | Major | doc v0.2 §6 | Admin policies and actors belong to no step; step 3 needs an actor before step 6 | Take || doc v0.3 §8, round 2 |
| 14 | Major | doc v0.2 §6 | Step 3 needs `routes-admin`, which step 5 creates; migration runs aren't marked for Jason's go; step 8's prod writes aren't itemised | Take || doc v0.3 §8, round 2 |
| 15 | Major | doc v0.2 §6.2 | The multitenancy spike has no decision point; `repo.ex`/`release.ex` are missing; Electric needs table ownership | Take || doc v0.3 §8, round 2 |
| 16 | Major | doc v0.2 §4.1 | Tenant-role test run undefined; `ci.yml` is missing | Take || doc v0.3 §8, round 2 |
| 17 | Nit | doc v0.2 §4.2 | Missing routes; the line range is off; a hostname mismatch in ROUTING_ARCHITECTURE | Take || doc v0.3 §8, round 2 |
| 18 | Blocker | doc v0.4 §4.4 | The draft rule doesn't fit: `breaches` has no `updated_at`; metrics are hard-deleted on refresh; held rows are lost past the watermark; a re-scrape lifts a hold | Take || doc v1.0 §8, round 3 |
| 19 | Blocker | doc v0.4 §4.3 | No `Breach`/`Violation` resources exist (verified), only stale snapshots | Take || doc v1.0 §8, round 3 |
| 20 | Major | doc v0.4 §4.3 | No mechanism for passing `tenant:` to about 222 call sites (verified 0 today), or to jobs and triggers | Take (a design decision for Jason) || doc v1.0 §8, round 3 |
| 21 | Major | doc v0.4 §4.3 | Raw SQL (`metrics.ex`, `offender.ex`), unqualified Electric shapes, no `offences` in the gatekeeper, CI migrate | Take || doc v1.0 §8, round 3 |
| 22 | Major | doc v0.4 §4.3 | The table move is unproven: LIKE doesn't copy FKs; the migration records aren't reconciled | Take || doc v1.0 §8, round 3 |
| 23 | Major | doc v0.4 §4.3 | The tenant pipeline still reads local users (the LiveSession on mount, `Consent.Plug`) | Take || doc v1.0 §8, round 3 |
| 24 | Major | doc v0.4 §4.4 | The allowed-change list and sample size are undefined; release tests are missing | Take || doc v1.0 §8, round 3 |
| 25 | Major | doc v0.4 §7 | The decision source is outside the repo | Take || doc v1.0 §8, round 3 |
| 26 | Nit | doc v0.4 | Stale references; script path; step 3 too big | Take || doc v1.0 §8, round 3 |

## Read: legal's split (2026-11-28)

- **Source:** `sertantai-legal/.claude/plans/admin-prod-split.md` and `.claude/sessions/archive/admin-prod-split/` (meta, 01–05), done 2026-07-30..08-05. Also the research session `2026-07-30-plans-housekeeping-and-split-research.md` and `.claude/plans/DATA-SYNC.md`.
- **Shape:**
  - legal is admin and local only, with no public DNS;
  - compliance owns the single prod DB, `sertantai_compliance_prod`;
  - admin-only tables (scrape sessions, LAT sessions, edges, metrics) never reach prod;
  - compliance's reference resources are read-only Ash resources, defined in both repos;
  - in dev, compliance points straight at `sertantai_legal_dev`;
  - one Electric per environment.
- **Data path to prod:**
  - legal exports a delta with `mix data.export_delta`, which writes watermarked SQL plus a manifest to `scripts/sync/`;
  - the delta is applied to prod over SSH with `mix data.apply_delta`;
  - the last export was 2026-08-14;
  - the cutover pushed 471K rows in bulk.
- **Decisions recorded at the time:**
  - one prod DB, not two, so there's no FDW and only one Electric;
  - event-driven decoupling (Kafka) was rejected as premature;
  - the plan was reviewed twice by Gemini.
- **Lessons recorded:** the prod image can be months stale, so migrations "missing" in prod may be an old build, not a bug.
- **Remote use** is mentioned only as future work in DATA-SYNC.md: "Tailscale mesh or WireGuard tunnel to office network", for reaching the NAS snapshots. There is no plan for multi-user or remote admin.
- **Implicit costs** (inferred, to confirm with the peers):
  - the Ash resources are duplicated across two repos;
  - the schema is contracted through a shared seed;
  - pushes are manual, over SSH;
  - prod is only as fresh as the operator's last push.

## Read: compliance's answers (2026-11-28)

The compliance session checked these against both repos.

- **Data path to prod (it's legal's):**
  - per-table watermarks live in `scripts/sync/last_sync.json`;
  - the export is a transaction-wrapped SQL file with a sha256 manifest;
  - `apply_delta.exs` applies it to **`sertantai_legal_prod`** through an SSH tunnel on :5437, refuses dev targets, and asks for confirmation;
  - a NAS restore point is taken before each apply;
  - it's manual and occasional (last 2026-08-14), and the deltas don't carry change labels;
  - compliance's `deploy-prod.sh` pg_dumps the whole prod DB before each deploy, because the backend migrates on start.
- **The prod DB differs from the plan.** The plan said compliance would own `sertantai_compliance_prod`. In fact both apps use `sertantai_legal_prod` in the shared container, and `sertantai_legal_dev` (:5436) in dev.
- **Tables:**
  - compliance reads the legal reference tables through Ash resources with `migrate? false`, plus raw SQL in Screener, Vocabulary and ChangeDetector;
  - compliance also writes its own org tables to the same DB, so its migrations have to be idempotent.
- **Friction:**
  1. Ownership is blurred. Legal's docs list compliance's `law_change_snapshots` as an orphan to drop, because legal can't see the other repo.
  2. A restore is all-or-nothing: it rolls back both apps, and the stack's backups don't cover this DB.
  3. Schema ownership is mixed. A legal schema change can break compliance's raw SQL, and no check covers both repos.
  4. Electric is shared, and its shapes go stale after a restart; compliance recovers from that client-side.
  5. Prod lags the workbench until the next delta is applied.
  - **Their advice:** give each owner its own schema or database, with read access granted across.
- **Sharing and remote use:** no proposals they know of; "ask legal".
- **Admin identity:** `AuthPlug` assigns the role from the JWT, but no route or controller enforces it. `SyncController` claims "JWT auth + admin role" and doesn't check it. There's no operator concept and no `apps.compliance`.

## Review: research, data flow (C and D) (2026-11-28)

- **C. Oban workers anywhere:**
  - Oban nodes coordinate only through Postgres (`oban_peers`), with no distributed Erlang needed. A UI node runs `queues: []`, and the worker nodes run the scrape and enrich queues. Set `peer: false` on non-leaders.
  - Oban Web has been free since 2.19; DynamicQueues is still Pro.
  - A home PC as a worker needs Tailscale, Postgres bound to the tailnet, an ACL on 5432, SCRAM and a least-privilege role. A laptop that sleeps leaves orphaned jobs, so use Lifeline and idempotent jobs.
  - Sources: hexdocs.pm/oban/splitting-queues.html, hexdocs.pm/oban/Oban.Peer.html, tailscale.com/docs/privileged-access-management/how-to/access-database/postgresql.
- **D1. Logical replication from staging to prod:**
  - it doesn't replicate DDL or sequences, so migrations have to run on both sides;
  - Electric needs REPLICA IDENTITY FULL and table ownership;
  - there's no release boundary: bad curation streams straight into prod, and rollback means a point-in-time restore;
  - low ops, weak on safety.
  - Source: postgresql.org/docs/16/logical-replication-restrictions.html.
- **D2. pglogical** isn't worth adding on PG16.
- **D3. Versioned snapshot publish:**
  - a rename swap is atomic, but FKs and publication membership follow the table's OID, and Electric clients would likely all refetch;
  - an in-place `TRUNCATE` plus `COPY` in one transaction looks like a normal transaction to Electric;
  - gives explicit releases, an audit row and rollback;
  - best fit for curated reference data.
  - Sources: docs.gitlab.com/development/database/swapping_tables, electric-sql.com/docs/guides/postgres-permissions.
- **D4. Debezium/CDC:** too much ops for one person. Rejected.
- **Inverse (admin hosted next to prod, one DB):**
  - it removes the confused-volumes risk, works for several admins and from anywhere, and is the least migration;
  - scraper bugs land in prod directly;
  - it needs PITR backups (pgBackRest or WAL-G to a Storage Box) and draft/published status or paper-trail versions.
  - Source: pgbackrest.org.
- **Agent's recommendation:**
  - admin and Oban hosted on the VPS, reached only over Tailscale;
  - scrapers write to a staging schema or DB on the same instance;
  - a Publish job copies approved rows into the prod tables in one transaction and records a `data_releases` row with counts and a checksum;
  - PITR backups;
  - the home PC is optional extra worker capacity.
- **Untested:**
  - Electric's behaviour with changes applied by a subscriber;
  - Electric's behaviour on a table rename or swap;
  - Electric's behaviour on a large TRUNCATE and reload;
  - Oban Web with nodes behind NAT.

## Review: research, access (A and B) (2026-11-28)

- **A1. Local PC with Tailscale Serve:**
  - access is tailnet-only and works from a phone;
  - Serve injects a `Tailscale-User-Login` header and strips spoofed copies. The app must bind to localhost, or the header can be forged.
  - Funnel is public and carries no identity, so it's no use for admin.
  - The free Personal plan covers 6 users but is "non-commercial", and whether a not-for-profit counts is **unclear**. Not-for-profits get 50% off Standard.
  - It works only while the PC is on, and scrapers keep the residential IP.
  - Sources: tailscale.com/kb/1312/serve, tailscale.com/blog/pricing-v4, tailscale.com/kb/1154/free-plans.
- **A2. Cloudflare Tunnel with Access:**
  - browser only, no client to install, free for up to 50 users (one source says 3), with GitHub as the identity provider;
  - the origin must verify the `Cf-Access-Jwt-Assertion` JWT;
  - it works only while the PC is on, and the proxy has a 100 s request timeout.
  - Sources: developers.cloudflare.com/cloudflare-one/integrations/identity-providers/github/, developers.cloudflare.com/cloudflare-one/access-controls/applications/http-apps/authorization-cookie/validating-json/.
- **A3. Headscale, NetBird or WireGuard:** more ops than the hosted free tiers, for no gain.
- **B1. A separate admin container on the existing VPS:**
  - always on;
  - bound to the tailnet, or put behind oauth2-proxy (nginx `auth_request`, restricted to a GitHub org or team) or behind Access;
  - its own image and DB role;
  - identity in two layers: the proxy's at the network edge, and the hub JWT with an admin check in the app.
  - The risk is that the regulator sites block a datacenter IP. Bot vendors score Hetzner ranges down, but nothing specific to HSE, EA, SEPA, NRW or gov.uk turned up. **Test it from the VPS.**
  - Source: github.com/oauth2-proxy/oauth2-proxy.
- **B2. A second VPS:** about EUR 6 a month (after Hetzner's 2026 price rises) and twice the patching. It gives the best isolation.
- **B3. Admin routes inside the prod tenant app:** the worst option. Scrapers and AI keys sit in the internet-facing app. This is enforcement today.
- **Guidance:**
  - OWASP: separate admin and user applications, with admin on management networks.
  - NCSC: admin interfaces behind a VPN or an allow-list.
  - BeyondCorp: an identity-aware proxy, with direct bypass to the origin closed.
  - Sources: ncsc.gov.uk/collection/secure-system-administration/protect-your-administration-interfaces, cloud.google.com/iap.
- **No authoritative write-up** of "local workbench plus hosted product" turned up. It's the classic staging-CMS-publishes-to-a-read-only-site pattern.
- **Agent's recommendation:** A1 now. Move to B1 when the PC being off becomes the blocker. Never B3.

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| 2026-11-28 | Explore | (default) | Admin vs tenant inventory | 63k | Used |
| 2026-11-28 | general-purpose | (default) | Research: access A/B | 67k | Used |
| 2026-11-28 | general-purpose | (default) | Research: data flow C/D | 64k | Used |
| 2026-11-28 | plan-reviewer | Fable | Review of the decision doc | | 4 Blockers, 4 Majors, 1 Nit; all Take |
| 2026-11-28 | plan-reviewer | Fable | Second review (v0.2) | 60k | 3 Blockers, 4 Majors, 1 Nit; all Take |
| 2026-11-28 | plan-reviewer | Fable | Third review (v0.4) | 69k | 2 Blockers, 6 Majors, 1 Nit; all Take |
| 2026-11-28 | web-fetch | (default) | Tailscale's official pricing | 25k | Used |
