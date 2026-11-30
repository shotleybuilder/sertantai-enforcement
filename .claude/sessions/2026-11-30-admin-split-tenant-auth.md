---
session: Admin split step 7 (tenant auth)
type: feature
status: active
opened: 2026-11-30
plan: ~/.claude/plans/greedy-wobbling-yao.md   # approved 2026-11-30; copied to .claude/plans/admin-split-tenant-auth.md at close (the 6c plan holds that name)
issue: "#15"
depends_on: 2026-11-30-admin-split-releases-ui
---

# Session: Admin split step 7, tenant auth (ACTIVE)

## Problem

In the tenant image every read is anonymous:
- the `/api` read scope pipes only `:api`;
- `TenantPublicRead` passes a nil actor;
- the SPA reads Electric directly, and Electric runs `ELECTRIC_INSECURE`;
- the gatekeeper's tokens are never verified.

`JwtAuth` checks only `exp`, and the tenant SPA has no sign-in. Step 7 (#15) makes every tenant read require a verified hub session, the way SIF (in prod) does, and closes SIF's own gaps: `kid` selection and a bounded refetch.
Plan: `~/.claude/plans/greedy-wobbling-yao.md`, approved 2026-11-30. It was reviewed by legal's `reviewer` (Fable): 3 Blockers and 7 Majors, all triaged into the plan.

## Todo

- ⬜ Build: adopt legal's `reviewer` agent (`.claude/agents/reviewer.md`, adapted to enforcement's paths) and its `design.md` standard; log auth's Q1–5 answers (gate)
- ⬜ Build: `JwksClient` kid map with bounded refetch; `LoadFromCookie` header rule; `JwtAuth` to D4 with `Tenant.Actor`; `RequireOrigin`; `:tenant_api`; `/api/session`; `TenantRead`; tests 1–5
- ⬜ Build: authenticated Electric proxy (both images) replacing the gatekeeper; CORS expose; Electric config; dev compose secret (Jason's go to recreate Electric); test 6
- ⬜ Build: remove NL Query (backend) and `set_current_org_id`; `drop_rls_tenant_context` migration (Jason's go)
- ⬜ Build: frontend `auth/` (refresh, authFetch, safeDest, store, `/auth/callback`), shapes and fetches through `authFetch`, NL Query and the agency writes out of the tenant build, env keys; Vitest
- ⬜ Verify: `code-reviewer` (Fable) on the diff; suites, static checks, codegen, greps, crawlable; dev end to end through the hub sign-in
- ⬜ Docs: split doc v1.15 (§4.2, step 7 and 8 rows, D1–D6), CLAUDE.md, NL Query retired; FYIs to the hub, stack and SIF; push (Jason's go), CI
- ⬜ Close (#15 comment, Jason's go)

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
| Q1 `aud` | pending | |
| Q2 `iss` | pending | |
| Q3 rotation | pending | |
| Q4 `act` / `purpose` | pending | |
| Q5 `apps.enforcement` | pending | |

## Dependencies

- ✅ Steps 1–6 (6c closed 2026-11-30)
- ⬜ Auth's answers to Q1–5

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Major | `router.ex`, the step 7 row | Consent has no tenant server path (its routes are admin-only, and the banner is client-side), so #15's "consent keyed by `:current_tenant_sub`" has nothing to key | Take (D5) | Dropped from step 7; the doc row is updated in the Docs todo |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| 2026-11-30 | Explore | (default) | SIF's tenant auth end to end | 64k | Reference implementation and its gaps (no `kid`, unbounded refetch, no `aud`) |
| 2026-11-30 | Explore | (default) | Enforcement's tenant auth today | 84k | Found Electric open, the gatekeeper dead, NL Query still called from the tenant |
| 2026-11-30 | reviewer (legal's, inline) | Fable | Plan v1 against the plan and design standards | 108k | 3 Blockers, 7 Majors, 1 Nit; all fixed in the plan |
