---
session: Admin split step 7 (tenant auth)
type: feature
status: closed
opened: 2026-11-30
closed: 2026-11-30
plan: .claude/plans/admin-split-tenant-auth.md   # approved 2026-11-30 (was ~/.claude/plans/greedy-wobbling-yao.md)
issue: "#15"
depends_on: [2026-11-30-admin-split-releases-ui]
outcome: success
topics: [session-tokens, app-access, dev-stack]
summary: >
  Every tenant read, the API and the Electric shapes, now needs a verified hub
  session: JwtAuth checks the token by kid and sets a Tenant.Actor, and Electric
  is reached only through an authenticated Phoenix proxy holding ELECTRIC_SECRET.
  The tenant SPA signs in through the hub, refreshes on a 401 and holds no token;
  NL Query and set_current_org_id are gone. Passed in dev through a real hub
  sign-in; CI's admin and tenant test jobs are green.
decisions:
  - what: "Electric only through GET /api/electric/v1/shape, with the secret on the server; the gatekeeper deleted (D1/D2)"
    why: Electric was open and the gatekeeper's token was never verified
    result: Dev Electric refuses a request without the secret (401); subqueries are refused by Electric's parser
  - what: "Token checks per D4, beyond SIF: kid selection, a bounded single-flight refetch, act and purpose refused"
    why: Auth's answers (Q1-Q5) and SIF's gaps
    result: 36 token tests; held keys read from ETS after code review finding 1
  - what: Consent dropped from step 7 (D5)
    why: The tenant has no consent server path to key
    result: Split doc v1.15 D5
  - what: The live-mode check done by observing a 20 s live long-poll through the proxy, not by publishing a release
    why: No dev DB write needed; step 7 changes the transport, not the release flow
    result: 9.2 PASS
lessons:
  - "The pre-push hook runs no frontend checks, so six unformatted .svelte pages reached CI; and the session profile's 'format:check can't run' note is stale (prettier-plugin-svelte is installed)"
  - "An advisory hook check (Dialyzer, #19) lets new errors through silently: CI's Dialyzer total went 29 to 31 with step 7"
  - "A GenServer-held cache with a synchronous fetch blocks every lookup when the upstream hangs; Req's 30 s default connect timeout outlasts a 5 s call timeout"
  - "A prefix check on a redirect dest is not enough: the URL parser strips tabs, so '/\t/evil' resolves off-origin"
artifacts:
  - lib/ehs_enforcement/auth/jwks_client.ex
  - lib/ehs_enforcement_web/plugs/{jwt_auth,load_from_cookie,require_origin}.ex
  - lib/ehs_enforcement/tenant/actor.ex
  - lib/ehs_enforcement/admin/checks/tenant_read.ex
  - lib/ehs_enforcement_web/controllers/api/{electric_proxy,session}_controller.ex
  - priv/repo/migrations/20261130210000_drop_rls_tenant_context.exs
  - frontend/src/lib/auth/*, frontend/src/lib/electric/shape.ts, frontend/src/lib/stores/{auth,session}.ts, frontend/src/routes/auth/callback
  - docs-dev/architecture/admin-production-split.md (v1.15), CLAUDE.md, docs-dev/ai/*
  - .claude/reviews/2026-11-30-admin-split-step-7-code.md
enables:
  - Admin split step 8 (prod cutover), with its item (i) follow-ups
  - 2026-11-30-tenant-auth-e2e (pending)
---

# Session: Admin split step 7, tenant auth (CLOSED)

## Problem

In the tenant image every read is anonymous:
- the `/api` read scope pipes only `:api`;
- `TenantPublicRead` passes a nil actor;
- the SPA reads Electric directly, and Electric runs `ELECTRIC_INSECURE`;
- the gatekeeper's tokens are never verified.

`JwtAuth` checks only `exp`, and the tenant SPA has no sign-in. Step 7 (#15) makes every tenant read require a verified hub session, the way SIF (in prod) does, and closes SIF's own gaps: `kid` selection and a bounded refetch.
Plan: `~/.claude/plans/greedy-wobbling-yao.md`, approved 2026-11-30. It was reviewed by legal's `reviewer` (Fable): 3 Blockers and 7 Majors, all triaged into the plan.

## Todo

- ✅ Build: adopt legal's `reviewer` agent (`.claude/agents/reviewer.md`, adapted to enforcement's paths) and its `design.md` standard; log auth's Q1–5 answers (gate)
- ✅ Build: `JwksClient` kid map with bounded refetch; `LoadFromCookie` header rule; `JwtAuth` to D4 with `Tenant.Actor`; `RequireOrigin`; `:tenant_api`; `/api/session`; `TenantRead`; tests 1–5
- ✅ Build: authenticated Electric proxy (both images) replacing the gatekeeper; CORS expose; Electric config; dev compose secret (Jason's go to recreate Electric); test 6 — done (ba28b676); dev Electric recreated with the secret (Jason's go): 401 without it, 200 with it
- ✅ Build: remove NL Query (backend) and `set_current_org_id`; `drop_rls_tenant_context` migration (Jason's go) — done (ba28b676); migrated in both passes (Jason's go); `\df` clean in `workbench` and `public`
- ✅ Build: frontend `auth/` (refresh, authFetch, safeDest, store, `/auth/callback`), shapes and fetches through `authFetch`, NL Query and the agency writes out of the tenant build, env keys; Vitest
- ✅ Verify: `code-reviewer` (Fable) on the diff; suites, static checks, codegen, greps, crawlable; dev end to end through the hub sign-in — review: 0 Blockers, 3 Majors, 2 Nits, all fixed (8f90789f; `.claude/reviews/2026-11-30-admin-split-step-7-code.md`); admin 1,354 and tenant 93 passed; Vitest 27 failures (baseline 59, all in the stale landing test), svelte-check 360 (baseline 361); greps, prerender and crawlable clean; dev end to end 9.1–9.6 passed (Jason signed in; cookie deleted 4–5 times, each refreshed, including mid long-poll; live long-poll held 20 s)
- ✅ Docs: split doc v1.15 (§4.2, step 7 and 8 rows, D1–D6), CLAUDE.md, NL Query retired; FYIs to the hub, stack and SIF; push (Jason's go), CI — docs done (b64e187c); FYIs sent to the hub, stack and SIF sessions; pushed 5467a8bc..99f22d3f (Jason's go); CI run 46515317717: Test admin and Test tenant green. The follow-up 90dc9f00 (prettier on six pages) is committed, not pushed (Jason, at close)
- ✅ Close — ⏸️ the #15 comment deferred (Jason's go; not asked at close)

## Pass rule (fixed)

The full case lists are in the plan's "Pass rule" (rules 1–9). In summary:

1. **Token tests:** 16 negative cases give 401; the header-precedence cases give 401; a valid cookie, a valid header, and an `nbf` inside the leeway give 200 with a `%Tenant.Actor{}`.
2. **`RequireOrigin`:** a cookie POST with no `Origin`, or a foreign one, gives 403. An allowed `Origin`, a header-authenticated POST, and GET pass.
3. **`JwksClient`:** a kid hit means no fetch; a miss means one fetch; a second miss within 60 s means no fetch; no keys means 401; a failed refetch keeps the old keys; one timer.
4. **Routes:** every tenant route except `/health` gives 401 with no session. The gatekeeper and NL Query routes give 404 in both images.
5. **Policy:** a nil actor is refused; `Tenant.Actor` can read but not write; the admin actor is unchanged.
6. **Proxy:** 401 with no session. The table allowlist and the `;` and length rules give 400. Params are forwarded exactly and the secret is injected. Streaming, the empty long-poll, the `private` cache header and `vary`, the fixed 502 and a client disconnect all behave. Admin gives 403 without the stand-in. CORS exposes `electric-*`.
7. **Frontend:** Vitest covers refresh, authFetch, safeDest and the fetchClient. `check` and `test:run` show nothing new against the baseline; `check:prerender` and `check-crawlable.sh` pass.
8. **Greps:** no NL Query, no JS token, no `localhost:3001`, no `PUBLIC_ELECTRIC_URL`, and no agency mutations in the tenant code.
9. **Suites:** both `mix test` roles, compile, format and credo on the changed files, and `codegen --check` all pass. After the migration, `set_current_org_id` is gone. The dev end to end through the hub sign-in covers: the tile, then `/cases`; live updates; a silent refresh, then a redirect; Electric refusing a request without the secret; a subquery refused; and the public pages making no API call.

**The stop:** go back to Jason if:
- auth's answers contradict D3 or D4;
- Electric won't take the secret as a query param;
- the client won't send credentials through `fetchClient`;
- the shapes stall in live mode through the proxy;
- the hub sign-in can't be reached in dev;
- the backend (todos 2–4) isn't done by hour 3. Then the frontend splits to a pending 7b.

## Scope

- **In:**
  - backend: `auth/jwks_client.ex`; `plugs/{load_from_cookie,jwt_auth,require_origin}.ex`; `tenant/actor.ex`; `admin/checks/tenant_read.ex`; `admin/published_policies.ex`; `router.ex`; `endpoint.ex`; `controllers/api/{electric_proxy,session}_controller.ex`; the gatekeeper and NL Query controllers (deleted); the `drop_rls_tenant_context` migration;
  - config: `config/{dev,test,runtime}.exs`, `docker-compose{,.dev}.yml`, `sert-enf-start`, `scripts/deployment/{build-frontend.sh,README.md}`;
  - frontend: `src/lib/{auth,stores/auth.ts,electric,query,admin/query/agencies.ts}`; `NaturalLanguageQuery.svelte` (deleted); `src/routes/auth/callback`; `.env.example`;
  - tests and docs.
- **Out:**
  - MCP and `/api/v1` (auth#23);
  - tenant consent (D5);
  - the admin gate and stack nginx (step 8);
  - an `apps.enforcement` gate;
  - any code in auth, the hub or SIF.
- **Cross-service:**
  - **auth:** Q1–5, the gate; no change to auth.
  - **hub:** prod `SERVICE_ORIGINS` needs the enforcement origin (step 8); dev 5179 is an FYI.
  - **stack** (step 8): drop `/electric/`; Electric and the tenant get `ELECTRIC_SECRET`.
  - **SIF:** an FYI on its `kid` and refetch gaps.

## Decisions (approved with the plan, 2026-11-30)

The full text is in the plan, D1–D6.
- **D1:** Electric only goes through an authenticated Phoenix proxy, which replaces the gatekeeper.
- **D2:** the proxy owns the table, the params and the secret; Electric's parser owns the `where`.
- **D3:** any valid session with a UUID `org_id`; no `apps` gate (subject to Q5).
- **D4:** the token checks: EdDSA; `kid` with a bounded refetch; `exp`; `nbf` with leeway; `iss` prefix; `act` rejected; `sub`, `org_id` and `role` checked; `aud` only when configured. The header decides alone.
- **D5:** consent leaves step 7.
- **D6:** `Tenant.Actor`; `TenantRead` replaces `TenantPublicRead`.

## Auth's answers (the gate before todo 2)

Q1–5 were sent to auth's session on 2026-11-30. Answers:

| Q | Answer | Effect |
|---|---|---|
| Q1 `aud` | Ignore it: AshAuthentication's version range, not an audience; per-service audiences wait on auth#23 (undecided) | none: `:jwt_audience` stays nil |
| Q2 `iss` | Only the `"AshAuthentication"` prefix is stable; never compare exactly. A change would be announced first | none |
| Q3 rotation | Not planned; prod serves one key (kid `D-ggMhE9`). A kid map with one bounded refetch and then fail-closed is the right consumer behaviour | none |
| Q4 `act` / `purpose` | Rejecting `act` plus a UUID `org_id` is the contract. No session token carries `purpose`, so refusing one is safe though not required | **Taken:** a `purpose` claim also gives 401 (an added case in test 1) |
| Q5 `apps.enforcement` | No objection to no gate. Auth's `:app_services` is `["sif"]` and no enforcement key is planned; a later one would be Jason's product decision | none: D3 stands |

Auth also noted that a revocation (kill, role change, password change) reaches consumers only when the token expires, within 15 min. That's accepted, the same as SIF.

## Dependencies

- ✅ Steps 1–6 (6c closed 2026-11-30)
- ✅ Auth's answers to Q1–5 (2026-11-30)

## Parking list

Cleared at close: the browser e2e is the pending session `2026-11-30-tenant-auth-e2e` (Finding 7); the rest are Findings 2, 3, 5, 12, 14 and 15, parked with owners.

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Major | `router.ex`, the step 7 row | Consent has no tenant server path (its routes are admin-only, and the banner is client-side), so #15's "consent keyed by `:current_tenant_sub`" has nothing to key | Take (D5) | Dropped from step 7; the doc row is updated in the Docs todo |
| 2 | Minor | `frontend/.env.production` | It doesn't exist, so `build-frontend.sh` builds prod from `.env` (dev URLs). `PUBLIC_HUB_URL`/`PUBLIC_HUB_API_URL` are now required at build (`$env/static/public`) | Park: step 8 | Step 8's deploy creates `.env.production` (prod values in `.env.example`) |
| 3 | Minor | `src/routes/page.test.ts` | 27 failures are in the landing-page test, which tests a dashboard the homepage no longer has. They were in the baseline (59 failures before step 7, 27 after: `/data` now passes without NL Query) | Park: the Svelte session | none in step 7 |
| 4 | Note | `scripts/check-crawlable.sh` | `vite preview` falls back to `index.html`, not `200.html`, so the SPA rows fail locally. With a `200.html` fallback (as prod nginx) all pass | Note | Ran it against a local fallback server: exit 0 |
| 5 | Minor | dev, tenant role | Phoenix's dev `CheckRepoStatus` logs "Could not create schema migrations table" on every request: `schema_migrations` lives in `workbench`, and the tenant role's `search_path` is `public`. Requests are served. It predates step 7 | Park: a small dev-config fix (skip the check in the tenant role) | none in step 7 |
| 6 | Note | dev sign-in | The first cookie the SPA sent was refused `:no_kid`: most likely a `sertantai_token` left on `localhost` from before auth added `kid` (2026-11-20; both sign-in and refresh go through `token_for_user`, which sets it). The client refreshed and `/api/session` returned 200 | Note | none |
| 7 | Major | `frontend/e2e` (none) | Enforcement has no browser end-to-end test of the hub sign-in and the refresh. SIF's `e2e/hub-signin.spec.ts` (Playwright, Firefox) seeds a `@test.sertantai.com` user through auth's `/dev/test/seed`, signs in at the hub, clears `sertantai_token` and asserts one refresh (200) and a loaded page. It needs auth from source on :4010 (the auth session owns the port) and the hub pointed at it | Park: a pending session (Jason asked, 2026-11-30) | Pending stub at close |
| 8 | Major | `auth/jwks_client.ex` | Code review 1: the JWKS fetch ran inside the GenServer, so a hung auth (Req's 30 s connect default) 401'd valid sessions | Take | 8f90789f: held keys in ETS, the fetch bounded; a sleeping-stub test |
| 9 | Major | `frontend/src/lib/auth/redirect.ts` | Code review 2: `safeDest`'s prefix check passed `/\t/evil.example` | Take | 8f90789f: same-origin URL check; control-character tests |
| 10 | Major | `frontend/src/lib/auth/client.ts` | Code review 3: an ended session left the synced data and saved views in localStorage | Take | 8f90789f: `endSession()` clears the session store and the `ehs-enforcement-*` keys before the redirect; tested |
| 11 | Nit | `frontend/eslint.config.js`; leftovers | Code review 4–5: `no-undef` on browser globals; dead NL handlers, `query-state`, the org-filtered example shape, a committed compose fallback secret | Take | 8f90789f. The one lint error left (`withoutOptimistic` in the moved agency writes) came with the code |
| 12 | Major | CI Code Quality (Dialyzer) | CI's Dialyzer total rose from 29 (run 46499081310) to 31 (run 46515317717), so step 7 probably added 2 errors. They aren't named yet: `--format github` leaves no file lines in the log and no annotations. The pre-push hook let them through because Dialyzer is advisory until #19 | Park: #19 (Jason, at close) | Run `mix dialyzer --format short` and fix any error in step 7's files |
| 13 | Minor | CI Frontend Quality (Check formatting) | Six `.svelte` pages step 7 edited weren't prettier-formatted; the step had passed before | Take | 90dc9f00, committed, **not pushed** (Jason, at close). After it, the job fails at ESLint, as before (#36) |
| 14 | Minor | `.githooks/pre-push` | The hook runs no frontend checks (prettier, ESLint, Vitest), so 13 reached CI | Park: a git-hooks session | Add `npm run format:check` on pushes that touch `frontend/` |
| 15 | Nit | the session profile (hub devkit) | "`npm run lint` and `npm run format:check` can't run until the Svelte session installs their plugins" is stale: `prettier-plugin-svelte` is installed and `format:check` passes | Park: a hub devkit session | Update enforcement's profile in `sertantai-hub/devkit/` |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| 2026-11-30 | Explore | (default) | SIF's tenant auth end to end | 64k | Reference implementation and its gaps (no `kid`, unbounded refetch, no `aud`) |
| 2026-11-30 | Explore | (default) | Enforcement's tenant auth today | 84k | Found Electric open, the gatekeeper dead, NL Query still called from the tenant |
| 2026-11-30 | reviewer (legal's, inline) | Fable | Plan v1 against the plan and design standards | 108k | 3 Blockers, 7 Majors, 1 Nit; all fixed in the plan |
| 2026-11-30 | code-reviewer | Fable | The step 7 diff (9f1ccf7c..dbad019f) against `code.md` | 127k | 0 Blockers, 3 Majors, 2 Nits; all fixed (8f90789f) |

## Outcome

**Success.** Step 7 is built and passes in dev; CI's test jobs are green. Commits: af83bf39, 9f1ccf7c, ba28b676, dbad019f, 8f90789f, b64e187c, 99f22d3f (pushed); 90dc9f00 (local).

**Pass rule:**
1. Token tests: **PASS** (36, every named refusal plus the `purpose` case).
2. RequireOrigin: **PASS** (5).
3. JwksClient: **PASS** (9, with the sleeping-stub test from review finding 1).
4. Routes (tenant 401 without a session, `/health` open, retired routes 404 in both images): **PASS**.
5. Policy (`TenantRead`): **PASS** (8).
6. The proxy: **PASS** (12 tenant, 3 admin).
7. Frontend Vitest: **PASS** (27 auth tests). Full suite 27 failures vs a 59 baseline, all in the stale landing test (Finding 3); `npm run check` 360 vs 361.
8. Greps: **PASS** (all three empty).
9. Suites and dev: **PASS**. Admin 1,354 and tenant 93; format and credo clean on the changed files; `ash.codegen --check` clean; `\df` clean after the migration. Dev end to end through the hub: 9.1 sign-in → `/cases` rows; 9.2 a 20 s live long-poll through the proxy; 9.3 the cookie deleted 4–5 times, each refreshed, including mid-poll; 9.4 Electric 401 without the secret; 9.5 a subquery refused; 9.6 no API call on the public pages. `check:prerender` and `check-crawlable.sh` (against a `200.html` fallback) pass.

**Not in the pass rule but found:** CI Dialyzer +2 (Finding 12, parked to #19) and the CI formatting regression (Finding 13, fixed locally, not pushed).

**Docs changed:** `docs-dev/architecture/admin-production-split.md` v1.15 (§4.11 D1–D6, §4.2, the step 7 and 8 rows), CLAUDE.md (the tenant actor, a tenant-auth section, NL Query retired), `docs-dev/ai/{README,nl-query,prompts}.md` and `.claude/skills/runpod-ai/SKILLS.md` (NL Query retired), `frontend/.env.example` (new), `scripts/deployment/{build-frontend.sh,README.md}`, `frontend/{README,STARTUP}.md`.

**Cross-repo follow-ups** (notes sent 2026-11-30): stack (`sertantai-stack-59`): step 8 drops `/electric/`, sets the Electric secret and the tenant's `ELECTRIC_URL`/`ELECTRIC_SECRET`/`FRONTEND_URL`. Hub (`source-maps-error-tracking`): :5179 needn't be in `:service_origins`; prod `SERVICE_ORIGINS` needs enforcement at step 8. SIF (`prod-deploy-user-store`): its kid selection, refetch and timer, and `safeDest` gaps.

Knowledge: session-tokens — enforcement is now a hub-session consumer (cookie, `/api/session`, refresh through the hub, the same as SIF), with kid-keyed JWKS and `act`/`purpose` refused
Knowledge: app-access — enforcement's admin app (:5179) doesn't use the hub session, so it needn't be in the hub's `:service_origins`
Knowledge: dev-stack — enforcement's Electric (:3001) now requires `ELECTRIC_SECRET`; the browser reaches it only through `:4002/api/electric/v1/shape`

