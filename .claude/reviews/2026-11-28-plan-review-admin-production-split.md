# Plan review: docs-dev/architecture/admin-production-split.md

- **Reviewer:** `plan-reviewer` (Fable), fresh context, given only the doc path.
- **Standard:** `.claude/review-standards/plan.md`.
- **Date:** 2026-11-28.
- **Session:** `.claude/sessions/2026-11-28-admin-production-architecture.md` (Findings 1–9 hold the triage).

### 1. Role switch mechanism undecided — Blocker
- **Where:** §4.1; §6 step 1.
- **Finding:**
  - The doc says a "runtime `role` setting" but also that admin routes are removed "at compile time or boot". These give different builds: one image, or two.
  - `lib/ehs_enforcement_web/router.ex` is one compile-time router.
  - The config key and env var are unnamed.
  - The crons are AshOban triggers inside the tenant-read resources (`case.ex:1083-1179`, `notice.ex:541-577`, `metrics.ex:277`). How the tenant role keeps them off is not stated.
- **Fix:** choose compile-time or runtime, and one image or two. Name the key and env var. State how Oban and AshOban are disabled in the tenant role.

### 2. No admin/tenant route list — Blocker
- **Where:** §4.1; §6 step 1 ("404 for every admin path").
- **Finding:**
  - The admin scope mixes reads and writes (`router.ex:199-241`): `GET /api/cases/:id` sits beside `PATCH`, and `GET /api/agencies` and `GET /api/offences` are in it too.
  - These routes aren't assigned to a role: `/api/unified-data`, `/api/user` (`:179-184`), the LiveView pages (`:98-118`), `/consent`, and the GitHub auth routes (`:72-75`).
  - `/api/nl-query` "needs a decision" (§5) but isn't in §7.
- **Fix:** add a table giving every route's role, and move NL Query to §7.

### 3. Admin gate contradicts itself — Blocker
- **Where:** §4.3; §6 step 5.
- **Finding:**
  - §4.3 has the container listen on the tailnet interface. Step 5 tests "didn't come from localhost". The session doc records that the app must bind to localhost, or the header can be forged.
  - In Docker, Serve's requests arrive from a bridge address.
  - Prod binds all interfaces (`config/runtime.exs:147`).
  - Also unstated: the Ash actor for admin calls (CLAUDE.md requires `actor:`), and how the gate behaves in dev and test.
- **Fix:** settle the bind address and Serve target, the trusted-source rule, the actor, and the dev and test behaviour.

### 4. Schema split leaves choices open — Blocker
- **Where:** §4.2; §6 step 2.
- **Finding:**
  - (a) The tenant's "own few tables" are unnamed. `consent_settings` is listed as shared, yet the tenant role is SELECT-only.
  - (b) `users`, `tokens` and `user_identities` move to `admin`, yet §4.3 removes GitHub OAuth. Whether they're kept or dropped is unstated. `plugs/jwt_auth.ex:150` runs raw SQL in the tenant path.
  - (c) `oban_jobs` in `admin` needs an Oban `prefix`, and Oban's other tables moved with it. Not mentioned.
  - (d) Electric: `frontend/src/lib/electric/sync.ts:341-353` syncs `scrape_sessions`. The doc doesn't say whether admin uses Electric, through which gatekeeper, or with which DB role.
  - (e) "With Ash migrations": codegen may emit drop/create, not `ALTER TABLE ... SET SCHEMA`. Role names and grants are unnamed.
- **Fix:** decide each, with the migration approach.

### 5. Frontend split unspecified — Major
- **Where:** §4.1; §6 step 4.
- **Finding:**
  - There's no mechanism for excluding `/admin/*` under adapter-static (`frontend/svelte.config.js:23`), no `PUBLIC_*` variable, and nothing named to serve the admin build.
  - The frontend deploys as "static files via nginx" (`scripts/deployment/README.md:11`), but §4.3 gives admin no nginx route.
- **Fix:** name the mechanism, the variable, and what serves the admin build.

### 6. Prod runs lack approval, path and rollback — Major
- **Where:** §6 steps 7 and 8.
- **Finding:**
  - Step 7 scrapes from the VPS, which writes to the prod DB while prod is down. It has no "ask Jason first", no rate, no write target, and no definition of "blocks".
  - Step 8 names neither `scripts/deployment/` (which handles one container today) nor a rollback.
- **Fix:** add these to both steps.

### 7. Steps lack files and done checks — Major
- **Where:** §6.
- **Finding:**
  - No step names its files.
  - Steps 2, 4, 6 and 7 name no tests.
  - Step 2's dev backup and role creation aren't listed as separate write runs.
- **Fix:** add them, or state that each step gets its own plan first.

### 8. Unrecorded decision — Major
- **Where:** §4.3.
- **Finding:** "admin is GitHub-based (Jason, 2026-11-27)" appears nowhere else in `.claude/` or `docs-dev/`.
- **Fix:** cite the record, or list it in §7.

### 9. Small factual errors — Nit
- **Where:** §1; §4.4.
- **Finding:**
  - FRA is weekly, not monthly (`notice.ex:573-577`).
  - Lifeline isn't configured (`config/config.exs:108`), so §4.4 implies adding it.
- **Fix:** correct both.
