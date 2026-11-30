# Review: admin split step 7 plan (v1) — plan + design standards

- **Reviewer:** `reviewer` (sertantai-legal's definition, run inline before its adoption), Fable
- **Target:** `~/.claude/plans/greedy-wobbling-yao.md`, v1 (2026-11-30)
- **Standards:** `plan`, `design` (legal's copy, adopted here as `.claude/review-standards/design.md`)
- **Result:** 3 Blockers, 7 Majors, 1 Nit. All were taken and fixed in plan v2. The triage table is at the end of the plan; the session is `2026-11-30-admin-split-tenant-auth`.

---

### RequireOrigin as ported never fires; "header wins" claim is wrong — Blocker
- Where: Approach 2–3, D4 last bullet
- Finding: The plan says "`Plugs.LoadFromCookie` is unchanged; it already honours the header-wins rule". It doesn't match SIF's contract in two ways.
  - SIF's `RequireOrigin` blocks only when `conn.assigns[:auth_source] == :cookie` (`sertantai-sif/.../plugs/require_origin.ex:26`). Enforcement's `load_from_cookie.ex` never assigns `:auth_source`, so a ported plug passes every unsafe request.
  - Enforcement skips the cookie only for a header starting with `"Bearer "` (`has_bearer_header?`, line 28). So `Authorization: Basic x` plus a valid cookie is overwritten by the cookie, and the request authenticates. SIF treats any `Authorization` header as deciding (`!= []`).
  - Pass rule 1 tests only a junk *Bearer* header, and no item tests `RequireOrigin`.
- Fix: change `LoadFromCookie` to SIF's version (any header decides, and `:auth_source` is assigned). Add tests: a non-Bearer header plus a valid cookie gives 401; a cookie POST with no `Origin`, or a foreign one, gives 403; an allowed `Origin` passes. State the `:allowed_origins` values per env and per file.

### Dev CORS will break the proxied shapes — Blocker
- Where: Approach 5 and 9, pass rule 8
- Finding: in dev the SPA (`:5174`, `:5179`) calls the proxy on `:4002`, which is cross-origin, and the plan has no CORS step.
  - `endpoint.ex:67-69` sets `CORSPlug` with no `expose`, and the default is `expose: []` (`deps/cors_plug/lib/cors_plug.ex:23`).
  - Legal's `merge_headers` forwards only `electric-*`, `content-type`, `cache-control` and `etag`, so Electric's own expose header is dropped.
  - The client must read `electric-handle`, `electric-offset`, `electric-schema`, `electric-cursor` and `electric-up-to-date` (`@electric-sql/client/src/constants.ts:1-5`). Without `Access-Control-Expose-Headers` the browser hides them.
- Fix: add the `expose:` list to `CORSPlug` (in the named file), and a proxy test that asserts the header.

### Choices left to the builder — Blocker
- Where: Approach 5, 8, 11 and 12; D2; D4; D6
- Finding: these are left undecided:
  - the dev secret's location ("`.env.dev` or the compose default"; there is no `.env.dev`), and its value;
  - the agency writes ("move … if the admin pages use them, otherwise delete");
  - how the secret travels (a `secret` param, but legal sends `authorization: Bearer`, `electric_proxy_controller.ex:40`);
  - the dev and test values of `:electric_url`, `:electric_secret`, `:allowed_origins` and `:jwt_audience`;
  - how `PUBLIC_HUB_URL` is read (`$env/static/public` fails if it's unset) and its prod values; `scripts/deployment/build-frontend.sh:23,172` isn't in scope;
  - what happens to a token with no `kid`;
  - whether the `where` denylist is case-sensitive, and what the UI shows on a 400. Search terms are interpolated (`sync-offenders.ts:85`), so "Selecta Ltd" would get a 400;
  - the `Tenant.Actor` `sub` form and the `role` type.
- Fix: decide each one in the plan.

### D2 allowlist drops params the installed client sends — Major
- Where: D2 rules
- Finding: client 1.1.5 also sends `expired_handle`, `log` and `live_sse` (`constants.ts:8,20,23,31-38`). Dropping `expired_handle` breaks its 409 recovery.
- Fix: add them, or reject each explicitly with the reason. Test that an unlisted param is dropped.

### Authenticated shape responses forwarded with Electric's cache headers — Major
- Where: Approach 5
- Finding: legal forwards `cache-control` and `etag` verbatim, and Electric marks shape responses as publicly cacheable. Behind a cookie, they stay in the browser cache after sign-out, and a shared cache could serve them.
- Fix: decide between `private`/`no-store` and `Vary: Cookie, Authorization`, and test it.

### Proxy error path can echo upstream detail — Major
- Where: Approach 5, pass rule 4
- Finding: legal returns `detail: Exception.message(exception)` on a 502. With the secret in a query param, any message or log that includes the URL leaks it.
- Fix: return a fixed 502 body, and assert that the secret never appears in a body or a log.

### Negative tests leave gaps — Major
- Where: pass rules 1, 2 and 4
- Finding: these cases are missing:
  - an `exp` that's missing or isn't an integer;
  - a missing `sub`;
  - a bad `role`;
  - `alg: none`;
  - no `kid`;
  - a valid `kid` signed with the wrong key;
  - a `where` with `--`, `/*` or `\`;
  - a schema-qualified table;
  - a long-poll with an empty body;
  - a client disconnect.
- Fix: name each case and its test layer.

### Pass rule contradicts the repo and scope — Major
- Where: pass rules 3 and 5, Context
- Finding:
  - `PUBLIC_ELECTRIC_URL` is in `scripts/deployment/build-frontend.sh:23,172` and `scripts/deployment/README.md:90,286`.
  - `role_routes.ex` has no "tenant list", only `shared/0`, and that includes `/health` and the gatekeeper.
  - `sync.ts:371` is a raw `fetch`.
  - `routes/+page.svelte:61` calls `nl-query` directly.
  - `example-shape.ts` isn't mentioned.
- Fix: name these files, define the tenant route list, and give the grep's paths.

### Auth questions Q1–5 are not in the document — Major
- Where: D3, D4, Cross-service
- Finding: the questions, who decides on the answers, and whether the build waits for them aren't recorded.
- Fix: list each question and its effect, and make the answers a gate.

### No backing-out, and the split leaves a broken state — Major
- Where: Decisions, Time box, Runs that write
- Finding: there's no rollback for the migration, the Electric recreate, or the `ELECTRIC_INSECURE` removal. If the frontend splits off as 7b, the backend returns 401 on every read while the SPA has no auth. There's also no risks section (for example, the synchronous refetch blocking).
- Fix: give a rollback for each write, and state the interim for 7b.

### Env files — Nit
- Where: Approach 8
- Finding: `frontend/.env.example` doesn't exist, and `frontend/.env` is untracked.
- Fix: say "create".
