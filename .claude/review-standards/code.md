# Code Standard

For a diff to sertantai-enforcement, before it is committed or merged. That covers the Phoenix/Ash backend at the repo root (`lib/`, `config/`, `priv/`), the scrapers, and the SvelteKit/TypeScript frontend (`frontend/`). Adapted from sertantai-hub's `code.md` (2026-11-27).

## Rule

A diff fails if any of these holds:
- a request path it touches can be authenticated or authorised wrongly;
- it reads or writes data in a way that bypasses Ash;
- it puts a token, session or secret where the browser's scripts, URLs or logs can reach it.

That includes a JWT honoured that should be rejected, a write or admin route reachable without the right actor, a redirect an attacker can steer, and a scraper that can be turned against a site or the database.

**Known debt (#15):**
- Most `/api` scopes use the `:api` pipeline, which only loads a bearer token and requires none.
- The Ash resources have no policies.
- A diff may reduce that debt. A diff that adds a new write, admin or scraping route to `:api`, or a new resource action reachable without an actor check, is a Blocker.

## Token verification (`JwtAuth`, `LoadFromCookie`, `FlexibleAuth`)

- **Signature:** the signature is checked against sertantai-auth's JWKS, with the algorithm pinned (EdDSA). No `none`, and no algorithm taken from the token header.
- **Claims:** `exp` is checked, and so are `iss` and `aud` where they're configured.
- **Keys:** the key is chosen by the header `kid`; no `kid` means 401.
  - A JWKS fetch failure or an unknown `kid` fails closed (401), never open.
  - Refetching is bounded.
- **Token types:** only session tokens are honoured. A token carrying `act` (confirmation, magic link) is rejected.
- **Claim names:** claims are read as auth issues them (`sub`, `org_id`, `role`, `tier`).
- **Header and cookie:** the precedence between the cookie (`sertantai_token`) and the `Authorization` header is defined, and the same checks apply to both.

## Authorisation and Ash

- **Pipelines:** every route sits in the right pipeline: `:health`, `:api` (public reads only), `:api_jwt_authenticated`, `:api_flexible_authenticated`, or `:browser` with `:auth_required` or `:admin_required`. Moving a route to a weaker pipeline is a Blocker.
- **Ash only:** data access goes through Ash actions (`Ash.read/create/update/destroy`, code interfaces, `AshPhoenix.Form`). No `Repo` calls, Ecto queries or Ecto changesets (CLAUDE.md).
- **Actor:** calls pass `actor:`, and new policies come with tests. An `authorize?: false` needs a comment saying why.
- **Server-side filters:** ElectricSQL shape requests (`GatekeeperController`) get their table, columns and `where` from the server, never from the client unchecked.
- **Admin and destructive actions** (scrapes, deletes, merges, duplicate and match-review decisions) require the admin role, checked on the server.

## Scrapers and external calls

- Scrapers keep their rate limit and backoff, identify themselves honestly, and fetch only the regulator hosts in config. A URL never comes from request input.
- Parsed regulator data is validated by Ash before it's stored. A malformed page fails that record, not the run, and never writes partial or garbage data silently.
- AI calls go through the `AI.Client` behaviour (CLAUDE.md), never direct HTTP. Prompts and responses are never logged with keys.

## Frontend (SvelteKit / TypeScript)

- **Tokens:** no new code reads, writes or passes a JWT in JavaScript, `localStorage`, `sessionStorage` or a URL. The existing `localStorage` token (`frontend/src/lib/stores/auth.ts`) is known debt (#15). A diff may reduce it, never widen it.
- **XSS:** no `{@html}` on data a user, a scraped page, a service or a URL can influence. That includes regulator text and AI enrichment output. No `eval`, `new Function`, or dynamic `import()` of a computed URL.
- **Redirects:** every post-login or callback redirect target (`?next=`, `redirect_to`) is checked as a same-origin path before use.
- **Config:** `PUBLIC_*` variables hold no secret, and no secret is bundled into the client.
- **Requests:** `fetch` to the API uses the credentials mode the cookie flow needs, and no other origin receives credentials. State-changing requests that rely on cookies have CSRF protection (SameSite plus an origin or token check).
- **Session end:** logout and a 401 clear every client-side store that holds user data.
- **Public pages:** the prerendered public pages (`frontend/src/lib/seo.ts`, `PRERENDERED_PATHS`) stay SSR-safe and keep their `<title>` and meta description. `npm run check:prerender` passes.

## Tests

- Backend behaviour changes have a controller test through the real router pipeline, not only a unit test.
- Each new gate has a negative test: no cookie or header, an expired or forged JWT, the wrong `kid`, a non-admin user on an admin route.
- Scraper changes are tested against saved fixtures, never live sites.
- Frontend store, API-client and component changes have Vitest tests.
- No test is weakened, skipped or deleted without a stated reason.

## Code health

- **Backend (from the repo root):**
  - `mix compile --warnings-as-errors`, `mix format --check-formatted`, `mix credo --strict` and `mix test` pass, or the failures were already there and are named.
  - Ash schema changes come with migrations generated by `mix ash.codegen`, and `mix ash.codegen --check` is clean.
  - Existing migrations and resource snapshots are not edited.
- **Frontend (from `frontend/`):** `npm run check`, `npm run lint`, `npm run format:check` and `npm run test:run` pass, or the failures were already there and are named.
