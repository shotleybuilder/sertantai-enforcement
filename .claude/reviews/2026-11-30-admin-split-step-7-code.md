---
target: "git diff 9f1ccf7c..dbad019f (ba28b676 backend, dbad019f frontend)"
standard: code
reviewer: code-reviewer (Fable)
date: 2026-11-30
session: 2026-11-30-admin-split-tenant-auth
---

# Code review: admin split step 7 (tenant auth)

Saved by the main session; the reviewer is read-only.

**Summary:** 0 Blockers, 3 Majors, 2 Nits. Nothing in the diff lets a request be authenticated or authorised wrongly, bypasses Ash, or exposes a token.

**Runs (reviewer):**
- Admin build, the four changed test files: 54 passed.
- Tenant build, with `--include tenant_only`: 32 passed.
- `vitest run src/lib/auth`: 19 passed.
- `npm run check`: 361 errors. The reviewer didn't compare these with the baseline; the main session found the count identical, file by file.
- `npm run lint`: 250 errors, 7 of them in files the diff adds or touches.

## 1. JWKS fetch can block every key lookup — Major
- **Where:** `lib/ehs_enforcement/auth/jwks_client.ex:158` (also `:40`, `:100`, `:111`).
- **Finding:** The fetch runs inside the GenServer, on the hourly timer, on the 30 s retry, and on a kid miss.
  - Req's connect timeout stays at its 30 s default; only `receive_timeout` is 4 s.
  - `key_for/1` gives up after 5 s and returns `:unavailable`, which `JwtAuth` turns into a 401.
  - So with auth blackholed (packets dropped, not refused), every request during a fetch gets a 401, even for a kid already held. Any caller can trigger one such fetch a minute with an unknown kid.
  - It fails closed. No test covers a slow or hung fetch.
- **Fix:** Serve held kids without the GenServer (ETS or `persistent_term`). Bound the whole fetch with a connect timeout and a pool timeout. Add a test with a stub that sleeps.

## 2. `safeDest` passes an off-origin target — Major
- **Where:** `frontend/src/lib/auth/redirect.ts:11`, used by `frontend/src/routes/auth/callback/+page.svelte:14`.
- **Finding:** The check is by prefix only.
  - `dest=/%09/evil.example` decodes to `"/\t/evil.example"`, which passes.
  - The URL parser strips tabs and newlines, so it resolves to `//evil.example`.
  - Only SvelteKit's `goto`, which rejects external URLs, stops a redirect today.
- **Fix:** Resolve against `location.origin`, require the same origin, and return path + search + hash. Add control-character cases to the test.

## 3. An ended session leaves gated data in localStorage — Major
- **Where:** `frontend/src/lib/auth/client.ts:42`, `frontend/src/lib/stores/auth.ts`.
- **Finding:** On an unrecoverable 401, `authFetch` only redirects.
  - The TanStack DB collections are persisted in localStorage (`frontend/src/lib/db/index.client.ts:40-68`). `clearDB()` exists, but nothing calls it on this path.
  - The `session` store isn't reset either.
  - There's no logout, and no test of the session ending.
- **Fix:** On a failed refresh, call `session.set(null)` and `clearDB()`, then test it.

## 4. New lint errors in the files this diff adds — Nit
- **Where:** `frontend/src/lib/auth/client.ts:30`, `client.test.ts:12,35,112,113`, `query/dashboard.ts:49`, `query/unified.ts:75`.
- **Finding:** `no-undef` for `Response`, `Headers` and `URLSearchParams`. It's the same missing-browser-globals class as the existing lint errors.
- **Fix:** Add the browser globals to the ESLint config, or name the existing failures.

## 5. Leftovers — Nit
- `handleQuerySuccess` and `handleAIQuery` remain in the five pages.
- `CLAUDE.md` and `docs-dev/ai/*` still document NL Query.
- `frontend/src/lib/electric/example-shape.ts:30` still filters on `organization_id`.
- `docker-compose.yml` has a committed fallback secret.

## Triage (main session)

| # | Triage | Fix |
|---|---|---|
| 1 | Take | Held kids are read from ETS with no call; the fetch is bounded; a sleeping-stub test is added |
| 2 | Take | Same-origin URL check; control-character tests |
| 3 | Take | `endSession()`: `session.set(null)` + `clearDB()` before the redirect; tested |
| 4 | Take | The ESLint browser globals are fixed if it's a one-line config change, otherwise named as pre-existing |
| 5 | Take | Handlers, example and compose fixed here; the NL Query docs in the Docs todo |
