# Plan: Tenant auth (admin split step 7, #15)

**Type:** `feature` · **Issue:** #15 · **Session:** new, `.claude/sessions/2026-11-30-admin-split-tenant-auth.md`
**Depends on:** steps 1–6 (closed, success). It supersedes the suspended `2026-02-22-auth-migration`: its phase 1 is in code, and the rest is folded in here. That session closes with the reason "superseded by step 7".
**References:**
- `docs-dev/architecture/admin-production-split.md` v1.14: §4.2, §4.6, §4.10, the §6 step 7 row;
- auth `CLAUDE.md` "Session contract" (line 1226);
- auth `lib/sertantai_auth_web/token_issuer.ex` (claims, socket tickets) and `controllers/jwks_controller.ex`;
- hub `docs/knowledge/{app-access,user-model}.md`;
- SIF, in prod, as the reference implementation: `backend/lib/sertantai_sif_web/plugs/{load_from_cookie,auth_plug,require_origin}.ex`, `auth/jwks_client.ex`, `frontend/src/lib/api/client.ts`, `frontend/src/lib/auth/{refresh,redirect}.ts`;
- legal `backend/lib/sertantai_legal_web/controllers/electric_proxy_controller.ex`, for the streaming pattern.

**Review:** legal's `reviewer` (Fable) reviewed v1 of this plan against the plan and design standards: 3 Blockers, 7 Majors, 1 Nit. All are triaged into this version; the table is at the end.

## Context: what is true today (HEAD 5467a8bc)

- **The tenant reads are anonymous.**
  - The `/api` read scope (`router.ex:77-96`) pipes only `:api`.
  - `Admin.Checks.TenantPublicRead` (`tenant_public_read.ex:15`) lets a nil actor read in the tenant image.
- **Electric is open.**
  - The SPA calls it directly: `PUBLIC_ELECTRIC_URL=http://localhost:3001`, the `ShapeStream`s in `frontend/src/lib/electric/sync*.ts`, and a raw `fetch` at `sync.ts:371`.
  - Its `where` clauses are built on the client.
  - Electric runs `ELECTRIC_INSECURE: "true"` (`docker-compose.dev.yml:65`, `docker-compose.yml:63`). No `ELECTRIC_FEATURE_FLAGS` is set, so subqueries are off.
  - Prod nginx proxies `/electric/` straight to Electric (`sertantai-stack/nginx/conf.d/enforcement.sertantai.com.conf:46`).
- **The gatekeeper is dead code.** `POST /api/gatekeeper/authorize_shape` signs a `Phoenix.Token` that nothing verifies, and nothing calls it. Its allowlist lacks `offences`.
- **`JwtAuth`** (`plugs/jwt_auth.ex`):
  - checks EdDSA and `exp` only: no `nbf`/`iss`/`aud`/`act`/`kid`;
  - sets no Ash actor;
  - calls `set_current_org_id` on a pooled connection, which has no effect (no RLS policies exist).
- **`LoadFromCookie`** skips the cookie only for a `Bearer ` header (`load_from_cookie.ex:28`), and sets no `:auth_source`.
- **`JwksClient`** caches the first key only, never refetches on an unknown kid, and `refresh/0` stacks a second timer chain.
- **CORS:** `CORSPlug` (`endpoint.ex:67-69`) has no `expose:`, so the browser hides Electric's `electric-*` headers on cross-origin dev calls.
- **NL Query:**
  - routed only in admin;
  - the tenant SPA still calls the hard-coded `http://localhost:4002/api/nl-query` from `lib/components/NaturalLanguageQuery.svelte` (on `/cases`, `/legislation`, `/offences`, `/offenders`, `/data`) and directly at `routes/+page.svelte:61`.
- **Admin writes in tenant lib code:** `lib/query/agencies.ts` has create, update and delete mutations that hit `localhost:4002`. They're used only by `routes-admin/admin/agencies/{+page,new,[id]/edit}`.
- **The tenant frontend has no auth:** no store, no `/auth/callback`, no credentials, no 401 handling. `frontend/.env` is untracked, and there's no `.env.example`.
- **Consent routes are admin-only**; tenant consent is the client-side banner.
- **The auth contract:**
  - claims `sub, org_id, role, tier, name, email, org_name, apps`;
  - `iss` = `"AshAuthentication v4.x.y"`;
  - `aud` = `"~> 4.x"`, a library version requirement, not a service audience;
  - socket tickets carry `act: "socket"`;
  - the JWKS serves one key, with `kid` derived from `x`;
  - the cookie domain is `localhost` in dev and `.sertantai.com` in prod; the cookies are `SameSite=Strict`, `HttpOnly`.
- **The hub's refresh** (`/api/auth/refresh`) allows the dev origin 5174 (hub `backend/config/dev.exs:96`). The hub runs on `:5173`, its API on `:4006`, and in prod both are `https://sertantai.com` (SIF `frontend/.env.production`).

**Aim:** every tenant read, the API and the Electric shapes, requires a verified hub session, with an actor built from its claims. The tenant SPA uses the cookie, refreshes through the hub on a 401 and holds no token.

## Gate before building: auth's answers

These went to auth's session (`prod-deploy-error-tracking`) on 2026-11-30. **Todo 2 doesn't start until they're answered, or Jason says to go on without them.** The answers are logged in the session doc.

| Q | Question | If the answer differs from the assumption |
|---|---|---|
| Q1 | Ignore `aud` until auth#23? | If auth names a value now, `:jwt_audience` is set to it in all envs (D4) |
| Q2 | Is the `iss` prefix `"AshAuthentication"` stable? | If auth will set its own issuer, check the exact value via `:jwt_issuer` |
| Q3 | Rotation: will both keys be served during an overlap? | If not, a kid miss is just a 401, and the refetch is still harmless |
| Q4 | Is rejecting `act` enough to keep out non-session tokens? | If not, also require `purpose` to be absent or equal to the named value |
| Q5 | No `apps.enforcement` gate? | If auth plans one, **stop**: D3 goes back to Jason |

Jason decides whether an answer changes D3 or D4.

## Decisions (proposed; Jason confirms at approval)

**D1. Electric goes only through an authenticated Phoenix proxy**, which replaces the gatekeeper (deleted).
- The route is `GET /api/electric/v1/shape`. It uses legal's streaming pattern, with the changes in D2 and Approach 5.
- Electric requires `ELECTRIC_SECRET`, which only Phoenix holds and sends upstream. The dev compose drops `ELECTRIC_INSECURE`.
- In step 8, stack nginx drops `/electric/`.
- **Rejected:**
  - Gatekeeper tokens: Electric can't verify a `Phoenix.Token`, so it needs an nginx `auth_request` hop for every shape request. That's more infrastructure for the same check.
  - Per-shape JWTs from auth: not offered.
  - Leaving Electric public and authenticating only the API: that's a bypass.

**D2. The proxy owns the table, the params and the secret. Electric's own parser owns the `where`.**
- Published data is the same for every signed-in user, with no org scoping. `sync.ts:76`'s unused `organization_id` filter is removed. So a `where` can only narrow one table the user may already read in full.
- **`table`** must be exactly one of `cases, notices, offenders, offences, legislation, agencies`. Anything else, `workbench.cases` included, gets a 400.
- **`where`:**
  - at most 2,000 bytes, and no `;`; otherwise 400;
  - there's **no keyword denylist**: it would reject real search terms (`sync-offenders.ts:85` interpolates names such as "Selecta Ltd");
  - Electric's parser accepts only single-table expressions, with subqueries off (no `ELECTRIC_FEATURE_FLAGS`; pass rule 9 checks that a subquery is refused);
  - Electric's DB role reads only `public`.
- **Forwarded params** are exactly what client 1.1.5 sends (`node_modules/@electric-sql/client/src/constants.ts`): `table, where, params[*], columns, offset, handle, live, cursor, replica, expired_handle, log, live_sse`. Everything else is dropped, `secret`/`api_secret` included. `subset__*` is dropped because the app doesn't use it.
- This is #15's "gatekeeper sets `where` on the server", read as "the server owns what may be asked".
- **Rejected:** a `where` built on the server from structured params. It rewrites every `sync-*.ts` search for no gain in confidentiality.

**D3. Who may read:** any valid hub session with a UUID `org_id`, with no `apps.enforcement` gate.
- The data is free to any account holder (§4.10, Jason 2026-11-28), and the hub shows the Enforcement tile to everyone signed in (`app-access.md`).
- This is subject to Q5.

**D4. Token checks** (SIF's, plus the gaps SIF has):
- **alg:** `JOSE.JWT.verify_strict(jwk, ["EdDSA"], token)`, so `none` and HS256 fail.
- **kid:**
  - the header must carry one; a missing `kid` gives 401;
  - the key is picked from a kid→JWK map;
  - an unknown kid gives one synchronous refetch (single-flight, at most once per 60 s), then 401 if still unknown;
  - a known kid with a bad signature gives 401, with no refetch.
- **Claims:**
  - `exp`: an integer, not past, with no leeway; missing or non-integer gives 401;
  - `nbf`: optional, with 60 s leeway;
  - `iss`: a binary starting with `"AshAuthentication"` (`:jwt_issuer_prefix`);
  - `act`: present gives 401;
  - `sub`: required; `"user?id=<uuid>"` is stripped to the bare UUID, and it must cast as a UUID;
  - `org_id`: must cast as a UUID;
  - `role`: in `~w(owner admin member viewer)`, mapped to an atom by an explicit map, never `String.to_atom`;
  - `aud`: checked only when `:jwt_audience` is set, and then it must be equal. It's nil in every env until auth#23 or Q1.
- **Fail closed:** no key loaded (auth unreachable since boot) gives 401. A refetch failure keeps the existing keys. The refetch call has a 5 s timeout, and a timeout means 401.
- **Transport, which is SIF's rule:** if any `Authorization` header is present, it alone decides (the cookie is ignored), and `:auth_source` is `:header`; otherwise the cookie is copied in and `:auth_source` is `:cookie`.

**D5. Consent leaves step 7.** The tenant stays read-only and keeps no consent server path. It's logged as a Finding, and the doc's step 7 row is updated.

**D6. The tenant actor:**
- `EhsEnforcement.Tenant.Actor{sub: uuid_string, org_id: uuid_string, role: :owner | :admin | :member | :viewer}`.
- `Admin.Checks.TenantRead` replaces `TenantPublicRead`: it passes only a `%Tenant.Actor{}` on a `:read` action in the tenant image. A nil actor is refused, and so is any action that isn't a read.

## Approach

**Backend** (tenant image, unless a step says both):
1. **`JwksClient`**:
   - its state is `%{keys: %{kid => JOSE.JWK}, last_fetch: ms}`;
   - `key_for(kid)` does a `GenServer.call` with a 5 s timeout, refetching on a miss when `now - last_fetch >= 60_000`;
   - there's one timer chain, cancelling the previous ref before scheduling;
   - `set_test_key/1` (kid derived the way auth's `KeyManager.key_id/1` does it) and the new `set_test_keys/1` stay test-only.
2. **`LoadFromCookie`:** SIF's rule from D4. **`JwtAuth`:** D4, `Ash.PlugHelpers.set_actor(conn, %Tenant.Actor{})`, the assign `:current_tenant_sub`, and a 401 body of `{"success": false, "error": "unauthorized"}`, logged with the reason atom only, never the token. The `set_current_org_id` call is deleted.
3. **`Plugs.RequireOrigin`**, ported from SIF: a cookie-sourced request with a method other than GET, HEAD or OPTIONS needs `Origin` in `:allowed_origins`, otherwise 403. The values:
   - dev: `["http://localhost:5174"]`;
   - test: `["http://localhost:5174"]`;
   - prod: `[System.get_env("FRONTEND_URL", "https://enforcement.sertantai.com")]` in `runtime.exs`.
4. **The pipeline `:tenant_api`**: `accepts json`, then `LoadFromCookie`, then `JwtAuth`, then `RequireOrigin`.
   - In the tenant image, the read scope (`router.ex:77-96`) and the new routes use it.
   - In the admin image, the read scope keeps `:api` (the stand-in and `RequireAdminActor`), unchanged.
   - `/health` stays unauthenticated in both.
5. **`GET /api/session`** (tenant, `Api.SessionController`) returns `{sub, org_id, role, name, email, org_name}` from the verified claims.
6. **`Api.ElectricProxyController`, `GET /api/electric/v1/shape`, in both images** (tenant `:tenant_api`; admin `:api`, because `/admin/agencies` reads Electric):
   - it applies the D2 validation;
   - upstream is `#{:electric_url}/v1/shape?<forwarded params>&secret=<:electric_secret>`. The secret is a query param, which is how Electric 1.x reads it; pass rule 9 confirms this against dev Electric. The upstream URL is never logged.
   - **Response headers:**
     - all `electric-*` headers, `content-type` and `etag` are forwarded;
     - `cache-control` is rewritten as Electric's value with `public` replaced by `private`;
     - `vary: cookie, authorization` is added.
   - Errors: an upstream failure gives a fixed `502 {"success": false, "error": "electric unavailable"}` with no detail.
   - It keeps legal's chunked streaming, the empty long-poll path and the `Bandit.TransportError` rescue.
   - **Config:** `:electric_url` is `http://localhost:3001` in dev and `http://electric.test` in test (a `Req.Test` stub). `:electric_secret` is `"dev-electric-secret"` in dev (a dev-only literal in `config/dev.exs`, the same value in `docker-compose.dev.yml`) and `"test-secret"` in test. In prod, `runtime.exs` raises if `ELECTRIC_URL` or `ELECTRIC_SECRET` is missing.
7. **CORS** (`endpoint.ex`): add `expose: ~w(electric-cursor electric-handle electric-offset electric-schema electric-up-to-date)`.
8. **Policies:** add `lib/ehs_enforcement/tenant/actor.ex` and `admin/checks/tenant_read.ex`; `Admin.PublishedPolicies` uses `TenantRead`; delete `tenant_public_read.ex`. Check that each tenant read controller passes `Ash.PlugHelpers.get_actor(conn)`, and fix any that don't.
9. **Removals:**
   - `GatekeeperController` and its route; `NLQueryController`, its two admin routes and its tests;
   - `role_routes.ex`: the gatekeeper and NL entries go, `GET /api/electric/v1/shape` joins `shared/0`, and the new `tenant_only/0` lists `GET /api/session`.
   - The migration `priv/repo/migrations/<ts>_drop_rls_tenant_context.exs`:
     - `up` runs `DROP FUNCTION IF EXISTS` on `set_current_org_id(uuid)`, `get_current_org_id()` and `has_org_context()`;
     - `down` re-creates them with the SQL from `20251120085618_add_rls_tenant_context.exs`;
     - **Jason's go.**

**Frontend** (tenant build):

10. **Env**, through `$env/static/public`. Create `frontend/.env.example` (tracked) and add the keys to the untracked `.env` and to `.env.production`:
    - `PUBLIC_HUB_URL`: `http://localhost:5173` in dev, `https://sertantai.com` in prod;
    - `PUBLIC_HUB_API_URL`: `http://localhost:4006` in dev, `https://sertantai.com` in prod.

    `PUBLIC_ELECTRIC_URL` is removed from `.env`, from `scripts/deployment/build-frontend.sh` (lines 23, 172) and from `scripts/deployment/README.md` (lines 90, 286).
11. **`src/lib/auth/`**:
    - `refresh.ts`: single-flight `POST ${PUBLIC_HUB_API_URL}/api/auth/refresh` with `credentials:'include'`; 200 means `ok`, 409 means `superseded` (retry), anything else means `failed`;
    - `client.ts`: `authFetch(url, init, {onAuthFail: 'redirect' | 'return'})`, which sends `credentials:'include'`, refreshes and retries once on a 401, and if it's still a 401 calls `redirectToLogin()` (`${PUBLIC_HUB_URL}/login`);
    - `redirect.ts`: `safeDest`, SIF's rules;
    - `src/lib/stores/auth.ts`: a readable session store from `GET /api/session` with `onAuthFail:'return'`.
12. **Electric:** every `ShapeStream` and Electric collection (`sync.ts`, `sync-*.ts`, `example-shape.ts`) uses `url: ${PUBLIC_API_URL}/api/electric/v1/shape` and `fetchClient: authFetch`. `sync.ts:371`'s raw fetch moves to `authFetch`. A 400 from the proxy shows the query's existing error state.
13. **Fetches:** `query/dashboard.ts`, `query/unified.ts` and the reads in `lib/query/*` move to `authFetch`.
14. **`src/routes/auth/callback/+page.svelte`** (SPA, `prerender = false`): it ignores `token`, and goes to `safeDest(dest)`, otherwise `/cases`.
15. **NL Query:** delete `NaturalLanguageQuery.svelte` and its uses on the 5 pages, plus the direct call at `routes/+page.svelte:61`.
16. **Admin writes:** move the create, update and delete mutations from `lib/query/agencies.ts` to `src/lib/admin/query/agencies.ts`. The three admin agency pages import them from there; the reads stay in `$lib/query/agencies`.

**Dev infrastructure:**

17. `docker-compose.dev.yml` and `docker-compose.yml`: Electric gets `ELECTRIC_SECRET: dev-electric-secret` (the dev compose; prod's `docker-compose.yml` reads `${ELECTRIC_SECRET}`), and `ELECTRIC_INSECURE` is removed. `sert-enf-start`'s Electric line now says the shapes go through `:4002/api/electric`. Recreating the dev Electric container is **Jason's go**.

## Risks and limits

- **A refetch blocks verification:** an unknown kid stalls that request for up to 5 s, and others queue on the GenServer. The 60 s floor stops a forged-kid flood from causing more than one fetch a minute.
- **The interim if the frontend splits to 7b:** the backend 401s every tenant read while the SPA has no sign-in. That's acceptable only because prod is down until step 8, and step 8 needs 7b. Dev's tenant pages are then broken, which goes in the doc.
- **Browser cache:** `private` shape responses stay in the browser cache after sign-out. They're published data, identical for every account, so this is accepted.
- **The secret is in the upstream URL:** it travels on the internal Docker network only, and is never logged. The proxy's 502 body is fixed.
- **`aud` is unchecked:** auth can't bind tokens to a service until auth#23. A valid session token for any sertantai app reads enforcement, which is D3's intent.

## Backing out

- **The code:** revert the session's commits. Prod is unaffected (down until step 8).
- **The migration:** `mix ecto.rollback --step 1` per pass, through the `down` above. **Jason's go.**
- **Electric:** restore `ELECTRIC_INSECURE` in the compose and recreate the container. **Jason's go.**

## Scope

- **In:**
  - backend: `auth/jwks_client.ex`; `plugs/{load_from_cookie,jwt_auth,require_origin}.ex`; `tenant/actor.ex`; `admin/checks/tenant_read.ex` (`tenant_public_read.ex` deleted); `admin/published_policies.ex`; `router.ex`; `endpoint.ex`; `controllers/api/{electric_proxy,session}_controller.ex`; `gatekeeper_controller.ex` and `nl_query_controller.ex` (deleted); the migration;
  - config and scripts: `config/{dev,test,runtime}.exs`; `docker-compose{,.dev}.yml`; `scripts/development/sert-enf-start`; `scripts/deployment/{build-frontend.sh,README.md}`;
  - frontend: `src/lib/{auth/*,stores/auth.ts,electric/*,query/*,admin/query/agencies.ts}`; `src/lib/components/NaturalLanguageQuery.svelte` (deleted); the 6 pages; `src/routes/auth/callback`; `.env.example`;
  - tests and docs: `test/support/role_routes.ex` and the tests; the split doc v1.15, `CLAUDE.md`, and `docs-dev/ai/{README,nl-query}.md` (retired).
- **Out:**
  - MCP and `/api/v1` (auth#23);
  - tenant consent (D5);
  - the admin gate and stack nginx (step 8);
  - an `apps.enforcement` gate (D3);
  - any auth, hub or SIF code.
- **Image role:** both.
  - The tenant gets the auth.
  - The admin image gets the Electric proxy behind its existing actor and the CORS exposure, and loses NL Query and the gatekeeper.
- **Cross-service:**
  - **auth:** Q1–5, a gate; no auth change.
  - **hub:**
    - prod `SERVICE_ORIGINS` needs `https://enforcement.sertantai.com` (step 8);
    - its dev `:service_origins` lists 5179, enforcement's admin app, which doesn't use the hub session. Tell the hub; FYI.
  - **stack** (step 8; written into the doc's step 8 row and as the `ROUTING_ARCHITECTURE.md` follow-up):
    - drop `/electric/`;
    - Electric gets `ELECTRIC_SECRET`;
    - the tenant container gets `ELECTRIC_URL` and `ELECTRIC_SECRET`.
  - **SIF:** its gaps (no kid selection; an unbounded refetch on a bad signature, with timer stacking), sent as an FYI.

## Pass rule (fixed)

**1. Token tests** (`test/ehs_enforcement_web/plugs/jwt_auth_test.exs`, `:tenant`, ExUnit plug tests). Each of these gives 401:
- no token;
- expired;
- missing `exp`;
- non-integer `exp`;
- `nbf` more than 60 s in the future;
- forged: an unknown key with an unknown kid;
- a known kid signed by the wrong key;
- no `kid` header;
- `alg: none`;
- HS256;
- wrong `iss`;
- `act: "socket"`;
- missing `sub`;
- non-UUID `org_id`;
- role `"superuser"`;
- `aud` mismatch with `:jwt_audience` set.

Header precedence:
- a `Basic x` header plus a valid cookie gives 401;
- a junk `Bearer` header plus a valid cookie gives 401.

Each of these gives 200 with a `%Tenant.Actor{}` whose `sub` is a bare UUID:
- a valid cookie;
- a valid header;
- `nbf` 30 s in the future.

**2. `RequireOrigin` tests** (a test-only POST route on the `:tenant_api` pipeline):
- a cookie POST with no `Origin` gives 403;
- a cookie POST with a foreign `Origin` gives 403;
- a cookie POST from `http://localhost:5174` passes;
- a header-authenticated POST with no `Origin` passes;
- GET is never checked.

**3. `JwksClient` tests** (`test/ehs_enforcement/auth/jwks_client_test.exs`, `Req.Test`):
- a kid hit makes no fetch;
- a miss fetches once;
- a second miss within 60 s makes no fetch;
- with no keys and auth unreachable, `key_for` gives an error and the plug gives 401;
- a refetch failure keeps the old keys;
- after `refresh`, exactly one timer is live.

**4. The routes:**
- every `shared/0` and `tenant_only/0` route except `/health` gives 401 without a session in the tenant image, and is not a 401 with one;
- `/health` gives 200 without one;
- the gatekeeper and `/api/nl-query` give 404 in both images.

**5. Policy** (`:tenant`, DataCase), on `Case` and `Agency`:
- a nil actor is refused;
- a `%Tenant.Actor{}` can read and is refused create, update and destroy;
- an `Admin.Actor` read still passes in the admin image.

**6. The proxy** (`test/ehs_enforcement_web/controllers/api/electric_proxy_controller_test.exs`, `Req.Test` upstream). In the tenant image:
- no session gives 401;
- a 400 for each of: `table=users`, `table=workbench.cases`, a missing table, a `where` with `;`, and a `where` over 2,000 bytes;
- a forwarded upstream URL carries every client-1.1.5 param, drops `secret`, `api_secret` and `foo`, and adds the server secret;
- a chunked body passes through intact;
- an empty long-poll (204 or 200 with no body) relays its status and the `electric-*` headers;
- `cache-control: public, max-age=60` arrives as `private, max-age=60`, with `vary` set;
- an upstream error gives the fixed 502, and the response body contains neither `secret` nor the upstream host;
- a client disconnect (`Bandit.TransportError`) doesn't crash.

In the admin image: no stand-in gives 403, and the stand-in gives 200. A CORS test shows `access-control-expose-headers` includes `electric-handle`.

**7. Frontend** (Vitest):
- `refresh.ts`: single-flight; 409 means `superseded`;
- `authFetch`: a 401, then a refresh and retry once, then a redirect; `onAuthFail:'return'` doesn't redirect;
- `safeDest`: absolute, `//host` and `/\host` fall back;
- a Shape `fetchClient` sends credentials.

`npm run check` and `npm run test:run` show no new errors against the baseline; `npm run check:prerender` and `scripts/check-crawlable.sh` pass.

**8. Greps:**
- `frontend/src` has no match for `nl-query`, `NaturalLanguageQuery`, `localStorage.*token`, `?token=` or `localhost:3001`;
- `frontend/` and `scripts/` have no match for `PUBLIC_ELECTRIC_URL`;
- `frontend/src/routes` and the non-admin `frontend/src/lib` have no match for `useCreateAgencyMutation`, `useUpdateAgencyMutation` or `useDeleteAgencyMutation`.

**9. Suites and the dev end to end:**
- both roles' `mix test` pass;
- no new compile warning in a changed file;
- format and credo are clean on the changed files;
- `ash.codegen --check` is clean;
- after the migration (Jason's go), `\df *org*` shows no `set_current_org_id` in `workbench` or `public`.

**Dev, through the hub (:5173):**
1. sign in, then the Enforcement tile, `/auth/callback`, and `/cases` loads rows through the proxy;
2. live mode keeps updating: one `:correct_dates` edit published by a release reaches the open page;
3. deleting `sertantai_token` and reloading `/cases` refreshes silently. If the refresh cookie is gone too, it redirects to the hub `/login`;
4. `curl localhost:3001/v1/shape?table=cases&offset=-1` without the secret is refused;
5. `where=id IN (SELECT id FROM cases)` through the proxy is refused by Electric;
6. the public pages (`/`, `/about`) load signed out, with no API call in the network tab.

**The stop.** Go back to Jason if:
- auth's answers contradict D3 or D4;
- Electric 1.x won't take the secret as a query param;
- the Electric client won't send credentials through `fetchClient`;
- the shapes stall through the proxy in live mode;
- the hub sign-in can't be reached in dev;
- the backend (todos 2–4) isn't done by hour 3. Then the frontend splits to a pending 7b, with the interim noted in Risks.

## Todos (phases of `feature`)

- ⬜ Build: adopt legal's `reviewer` agent (`.claude/agents/reviewer.md`, adapted to enforcement's paths) and its `design.md` standard; log auth's Q1–5 answers (gate)
- ⬜ Build: `JwksClient` kid map with bounded refetch; `LoadFromCookie` header rule; `JwtAuth` to D4 with `Tenant.Actor`; `RequireOrigin`; `:tenant_api`; `/api/session`; `TenantRead`; tests 1–5
- ⬜ Build: authenticated Electric proxy (both images) replacing the gatekeeper; CORS expose; Electric config; dev compose secret (Jason's go to recreate Electric); test 6
- ⬜ Build: remove NL Query (backend) and `set_current_org_id`; `drop_rls_tenant_context` migration (Jason's go)
- ⬜ Build: frontend `auth/` (refresh, authFetch, safeDest, store, `/auth/callback`), shapes and fetches through `authFetch`, NL Query and the agency writes out of the tenant build, env keys; Vitest
- ⬜ Verify: `code-reviewer` (Fable) on the diff; suites, static checks, codegen, greps, crawlable; dev end to end through the hub sign-in
- ⬜ Docs: split doc v1.15 (§4.2, step 7 and 8 rows, D1–D6), CLAUDE.md, NL Query retired; FYIs to the hub, stack and SIF; push (Jason's go), CI
- ⬜ Close (#15 comment, Jason's go)

## Agents

- `reviewer` (Fable, legal's definition): reviewed this plan's v1 against the plan and design standards (Jason asked). It reviews again only if Jason asks.
- `code-reviewer` (Fable): the full step 7 diff before the push (Jason asked for review: "auth has to be right"). Approving this plan is the go.
- `summariser` (Haiku): long output.

## Runs that write (each needs Jason's go)

1. Recreating the dev Electric container with the secret (Docker).
2. `mix ash.migrate`: `drop_rls_tenant_context`, two passes, on `sertantai_enforcement_dev`.
3. Pushes to GitHub.
4. The #15 comment.

The messages to the hub, stack and SIF sessions are FYIs, with no writes.

## Time box

6 hours. If the backend (todos 2–4) isn't done by hour 3, the frontend splits to a pending 7b.

## Review triage (reviewer v1 → this version)

| Finding | Severity | Triage |
|---|---|---|
| `RequireOrigin` never fires; header-wins wrong | Blocker | Fixed: D4 transport, Approach 2–3, pass rules 1–2 |
| Dev CORS hides `electric-*` headers | Blocker | Fixed: Approach 7, pass rule 6 |
| Choices left to the builder | Blocker | Fixed: the secret value and place, agency writes, secret transport, config values, env reading and prod values, missing `kid`, the `where` rules (keyword denylist dropped, so "Selecta" works), `sub` and `role` forms |
| Allowlist drops client params | Major | Fixed: `expired_handle`, `log`, `live_sse` added; `subset__*` dropped with a reason; tested |
| Public cache headers | Major | Fixed: `private` + `vary`; tested; risk accepted |
| 502 echoes detail | Major | Fixed: fixed body; URL never logged; tested |
| Negative test gaps | Major | Fixed: every named case is added to pass rules 1, 3, 6 |
| Pass rule vs repo | Major | Fixed: deploy scripts in scope; `shared/0` and `tenant_only/0` defined; `sync.ts:371`, `+page.svelte:61` and `example-shape.ts` named |
| Auth Q1–5 not recorded | Major | Fixed: the gate table |
| No backing out; the 7b interim | Major | Fixed: Backing out, Risks |
| `.env.example` doesn't exist | Nit | Fixed: "create" |
