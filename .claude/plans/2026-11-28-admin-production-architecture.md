# Plan: Admin/Production Architecture (review session)

## Context

Legal was split on 2026-07-30..08-05 (`sertantai-legal/.claude/plans/admin-prod-split.md`; sessions in `sertantai-legal/.claude/sessions/archive/admin-prod-split/01..05 + meta.md`):
- **legal** is the local admin workbench;
- **compliance** is the production SaaS;
- both use one shared Postgres in dev, and the prod DB is updated from the workbench.

Enforcement likely needs the same split, which takes all admin paths out of prod. Legal's split still has two problems:
- **Sharing:** how does a local admin app serve more than one user?
- **Remote use:** how is it used when nobody is at the PC it runs on?

The answers may apply across the stack, not just to enforcement. #15 (auth alignment) is on hold until this is decided: if admin leaves prod, #15 shrinks to "signed-in tenants get read-only access" and the admin-identity question may go away.

**Outcome:** a decision document with a recommended architecture, reviewed by Fable, put to Jason. No code changes.

## Session

- **Type:** `review`. **Title:** Admin/Production Architecture. **Slug:** `2026-11-28-admin-production-architecture`.
- **Aim:** choose how enforcement separates admin data work from the production tenant app, and how admin is reached by more than one user and away from the PC.
- **Issue:** none yet. One is raised at close for the chosen work (Jason's go).

## Scope

- **In (read-only):**
  - legal's split plan, its session docs and its current deploy and sync setup;
  - compliance's data-access setup;
  - enforcement's routes (`router.ex`), controllers, scrapers, Mix tasks, Oban/jobs, tables, frontend admin routes;
  - the stack compose and nginx for enforcement, legal and compliance (read only);
  - web sources.
- **Written:**
  - `docs-dev/architecture/admin-production-split.md`, the decision doc;
  - this session's doc;
  - the review report in `.claude/reviews/`.
- **Out:**
  - app code, config, migrations, the dev DB;
  - other repos (they are read only; messages to peers are questions);
  - prod.
- **Cross-service:** the decision may affect legal, compliance, the hub (the tile, admin sign-in), auth (an admin or app-owner role) and the stack (nginx, a private network or tunnel). This session only records those effects; changes are later sessions.

## Criteria every option is judged on

1. More than one admin user.
2. Use away from the PC (phone or laptop elsewhere).
3. Data safety: no repeat of the 2025-12-17 data loss, backups, and a clear source of truth.
4. Prod attack surface: what admin exposes on the internet.
5. Running cost and ops load for a one-person not-for-profit.
6. Scraper fit: regulator rate limits, IP and blocking, long runs, AI enrichment costs.
7. Admin identity: what proves an admin (auth, the hub, GitHub), and how that ties to #15.
8. Fit with legal and compliance: one pattern for the stack.
9. Migration effort from today.

## Candidate patterns (the research tests these and may add others)

- **A.** Local workbench, reached remotely through a private network (Tailscale and the like) or a login-gated tunnel (Cloudflare Access and the like).
- **B.** Admin as a separate hosted service: its own subdomain or internal only, with scrapers on the server.
- **C.** Control and data planes split: a hosted admin UI and job queue (Oban), with workers that run anywhere.
- **D.** Staging database, then publish: the workbench writes to staging, then publishes to the prod read DB by logical replication or versioned snapshots.

These can combine. For example, A or B for access with D for data.

## Todo

- ⬜ Read: legal's split plan and its 6 session docs. Ask the legal and compliance sessions what friction remains (the shared dev DB, prod DB updates, deploys, remote use).
- ⬜ Read: inventory enforcement's admin versus tenant split (routes, scrapers, jobs, tables, frontend pages).
- ⬜ Review: web research on patterns A–D against the criteria, with sources.
- ⬜ Review: draft `docs-dev/architecture/admin-production-split.md`. It holds:
  - the problem;
  - options scored against the criteria;
  - the recommendation;
  - the migration outline;
  - the effects on #13, #15, #16 and #17 and on the other apps.
- ⬜ Triage: a Fable `plan-reviewer` reviews the decision doc. Triage each finding in the session doc.
- ⬜ Fix: revise the doc, then put the recommendation to Jason as `## Decision 1`.
- ⬜ Close: `/session-close`. Commit the doc, the session doc, the plan and the review report by path (Jason's go). Write the new #15 scope. Draft notes to the peers, which are sent on Jason's go.

## Agents

| Part | Agent | Notes |
|---|---|---|
| Enforcement inventory | `Explore` (1) | Read-only sweep; returns the split table only |
| Legal split and friction | main session plus messages to the legal and compliance sessions | Questions only; their answers are recorded in the session doc |
| Web research | `general-purpose` (2, in parallel) | One on access (A/B: private network, tunnel, separate hosted admin, zero-trust). One on data flow (C/D: control and data planes, staging-to-prod publish, replication or snapshots, Oban workers). Each returns sources and how each pattern meets the criteria |
| Decision doc review | `plan-reviewer` (Fable), once | Jason asked for this. It gets only the doc's path. Report to `.claude/reviews/` |
| Long output | `summariser` | If needed |

## Runs that write (each needs Jason's go)

- Commits and pushes at close.
- Messages to peers that go beyond questions.
- Creating a GitHub issue.

No DB, Docker or prod runs.

## Pass rule (fixed)

1. The doc exists and covers every pattern A–D, plus any the research adds, scored against all 9 criteria, with at least one source per pattern.
2. It makes one recommendation and gives the reason, a migration outline in at most 8 steps, and its effect on #13, #15, #16 and #17 and on legal, compliance, the hub, auth and the stack.
3. The friction answers from legal and compliance are recorded in the session doc. If a peer can't answer, the doc says so.
4. The plan-reviewer report is saved in `.claude/reviews/`, and every finding has a triage of Take, Contest (with evidence) or Parked.
5. `git diff --stat` shows only docs: the decision doc, the session doc, the plan copy and the review report.

**The stop:** go back to Jason before carrying on if:
- the research points to changing legal or compliance as well, not just enforcement;
- the recommendation needs a change to auth's model, such as an app-owner or admin role;
- the peers' friction contradicts the legal split's recorded outcome;
- the plan-reviewer finds a Blocker.

## Time box

One session (about half a day). If the research runs over, park the extra questions and decide on what's known.

## Verification

- Pass-rule checks 1–5, run at close.
- `scripts/maintenance/session_index.py --check` is clean before the session doc is committed.

---

## Appendix: inputs carried over from the stopped #15 planning (2026-11-27)

### Jason's answers so far
- Admin routes get data in. They're operator-only, not for tenants, and GitHub-based admin is kept because auth has no app-owner role.
- Reads require sign-in: no anonymous API reads.
- The hub has its own GitHub sign-in, which issues the same EdDSA JWT with no `github_login` claim.
- #15 is split into two sessions: backend, then frontend.
- **Still open:** how enforcement recognises its admin. This review may settle it.

### Enforcement today
- **The `:api` pipeline:**
  - it loads a bearer token but doesn't require one, so all admin, write and scrape routes are open;
  - `/api/scraping/subscribe` has no pipeline at all.
- **Token checks:**
  - `JwtAuth` checks EdDSA and `exp`, but not iss, aud, kid or `act`, and sets no actor;
  - `FlexibleAuth` falls back to HS256, then to the session;
  - `JwksClient` takes the first key and ignores kid.
- **Local users:**
  - users sign in with GitHub only, with `is_admin` set from the GitHub collaborators API or `GITHUB_ALLOWED_USERS`;
  - only User has policies.
- **Gatekeeper:** it takes `where` from the client. Electric requests send no auth.
- **Frontend:**
  - the token is kept in `localStorage`;
  - there's no credentials mode, no 401 or refresh handling, and no guard on `/admin`.

### Target model (auth, hub, SIF)
- **Token:**
  - EdDSA with a kid;
  - JWKS fetched over the internal network, `http://sertantai-auth:4001`;
  - claims `sub`, `org_id`, `role`, `tier`, `name`, `email`, `apps`;
  - access tokens last 15 minutes;
  - the HttpOnly cookie `sertantai_token` is set on `.sertantai.com`;
  - refresh and logout go through the hub.
- **SIF:** builds its actor from the claims, uses Ash policies with `Can`, `RequireOrigin`, and has negative tests.
- **App access:** `apps.<service>` is granted per org and per user. Only SIF is registered so far.

### Cross-service facts
- **Prod JWKS URL:** prod compose points enforcement at the public JWKS address, which returns 404. It should use `http://sertantai-auth:4001`.
- **Auth's port doc is stale for enforcement:** it still lists 5173 and `ehs_enforcement_dev`.
- **Electric:** the nginx `/electric/` route for enforcement may be open to anyone.
