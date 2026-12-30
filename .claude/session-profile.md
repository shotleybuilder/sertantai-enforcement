# Session profile: sertantai-enforcement

Read by the shared `/sertantai:session-start` and `/sertantai:session-close` (devkit plugin `sertantai`, master in `sertantai-hub/devkit/`). This file holds only what differs for enforcement; edit the steps themselves in the hub, never here.

## Sessions
- Dir: `.claude/sessions/YYYY-MM-DD-<slug>.md`; format, types and the close: `.claude/sessions/README.md`. Types: `review`, `bugfix`, `feature`, `ops`.
- Find open work: `grep -l '^status: \(active\|pending\|suspended\)' .claude/sessions/*.md` (ignore README.md).
- Index: `scripts/maintenance/session_index.py --check` (validate; quote YAML values that contain `: `), then `scripts/maintenance/session_index.py` (rebuild `sessions.db`, gitignored).
- Plans: `.claude/plans/<name>.md`.
- Session docs are committed on their own: `session: <topic> — <what>`.
- After close, optional (when Jason asks, or it's been a while): `/housekeeping`.

## Scope
Name the Ash resources and actions, routes, plugs, controllers, scrapers, Svelte routes, stores and files that are in; what is out; and:
- **the image role(s)** the change touches: tenant, admin or both (`docs-dev/architecture/admin-production-split.md`; admin-only routes and Oban compile only into the admin image);
- **the cross-service impact**: auth's claims and JWKS, the hub's tile and sign-in, infrastructure (stack nginx, env vars, `~/Desktop/sertantai-stack/docs/ROUTING_ARCHITECTURE.md`).

## Agents
The plugin's `sertantai:summariser` (Haiku) can be planned freely, and so can `sertantai:clerk` (Sonnet) for large paperwork only, never for commits. `sertantai:code-reviewer`, `sertantai:plan-reviewer`, `sertantai:debugger` and the local `reviewer` (Fable) only when Jason has asked; approving the plan is the go for those calls. Record each call in the doc's "Agent use" table. CLAUDE.md's Agent Orchestration table is the reference.

## Stack
Read by the plugin's agents.
- A Phoenix/Ash backend at the **repo root**: `lib/ehs_enforcement/` (Ash domains: `Enforcement`, `Scraping`, `Configuration`, `Events`, `Consent`), `lib/ehs_enforcement_web/` (router, controllers, the plugs `JwtAuth`, `LoadFromCookie`, `RequireOrigin`, `RequireAdminActor` and `AdminStandIn`), `test/`, `config/`, `priv/repo/migrations/`, `priv/resource_snapshots/`. It verifies sertantai-auth's EdDSA JWTs through JWKS (`JwksClient`).
- Scrapers for the regulators (HSE, EA, SEPA, NRW, ORR, MCA, CAA, FRA, OPSS) under `lib/ehs_enforcement/scraping/` and `lib/ehs_enforcement/agencies/`, tested against saved fixtures.
- Two role images from one tree (`ENFORCEMENT_ROLE`, `admin-production-split.md`): `admin` (the working copy in the `workbench` schema, Oban, releases) and `tenant` (reads only the published `public` copy).
- A SvelteKit/TypeScript frontend (`frontend/`), two static builds (`src/routes` tenant, `src/routes-admin` admin). The list pages are GridLite grids over `GET /api/grid/:grid/:kind` (`$lib/grid`, backend `Grid.Registry`; 2026-12-28); other reads over HTTP (`$lib/data`, `GET /api/tables/:table`, `GET /api/notices`), with TanStack Query for the admin pages.
- Commands: `mix` from the repo root (not `backend/`), `npm` from `frontend/`. The tenant test run: `ENFORCEMENT_ROLE=tenant MIX_BUILD_PATH=_build/test_tenant mix test`.
- Search: `lib/`, `test/`, `config/`, `priv/`, `frontend/src/`, `frontend/tests/`, `docs-dev/`, `scripts/`.
- The route contract between nginx, the hub, auth and enforcement: `~/Desktop/sertantai-stack/docs/ROUTING_ARCHITECTURE.md`.

## Secrets
`.env*`, `SECRET_KEY_BASE`, `SENTRY_DSN`, `VITE_SENTRY_DSN`, AI provider keys (`RUNPOD_API_KEY`, `OPENAI_API_KEY`), `GHCR_TOKEN`, database URLs with credentials, real JWTs and `sertantai_token`/`sertantai_refresh` cookie values.

## Agent limits
- Never write to the dev database (`sertantai_enforcement_dev` on :5434): no `mix ash.migrate`, `ash.reset`, `ecto.rollback`, `ecto.reset`, seeds or imports. Never use `ehs_enforcement_dev`. Never touch a Docker volume, above all `sertantai-enforcement_postgres_data` (CLAUDE.md has the data-loss history).
- Never run a scraper against a live regulator site; use saved fixtures.
- Never edit `../sertantai-auth`, `../sertantai-hub` or `~/Desktop/sertantai-stack`.
- Never change an `/api` route's path or response shape that the frontend or `ROUTING_ARCHITECTURE.md` depends on.
- Never weaken: the JWT signature, `alg`, `exp`, `nbf`, `iss` or `aud` checks; the `Admin.Actor` / `Tenant.Actor` checks; an Ash policy; `TablesController`'s table allow-list; the notices count cap.
- Ash patterns only (CLAUDE.md): `Ash.read/create/update/destroy` with `actor:`, `AshPhoenix.Form`, no `Repo` or Ecto changesets, never `authorize?: false` in tests.
- Playwright only if the caller says the dev servers are running; reviewers never run it.

## Local agents
- `reviewer`: from sertantai-legal (2026-11-30), Fable; reviews one document against named `.claude/review-standards/` (plan, design). No plugin agent of that name.

## Checks
All of these pass at 0 since 2026-12-01 (`2026-11-30-blocking-hooks`), and the git hooks block on each, so a FAIL is a FAIL, not "against the baseline".
- From the **repo root** (not `backend/`):
  - `mix test --warnings-as-errors` (the admin role, the default), and the tenant role: `ENFORCEMENT_ROLE=tenant MIX_BUILD_PATH=_build/test_tenant mix test --warnings-as-errors`;
  - `mix compile --warnings-as-errors`; `mix format --check-formatted`; `mix credo --strict`; `mix ash.codegen --check`;
  - `MIX_ENV=test mix dialyzer`, `mix sobelow --exit`, `.githooks/deps-audit.sh`.
- From `frontend/`: `npm run format:check`, `npm run lint` (0 errors; warnings allowed), `npm run check`, `npm run check:admin`, `npm run test:run`, `npm run build`, `npm run build:admin`.
- Use the `summariser` for long output.

## Docs
CLAUDE.md, `docs-dev/` (including `docs-dev/architecture/` and `docs-dev/ai/`), a review standard (`.claude/review-standards/`), `.githooks/README.md`, `~/Desktop/sertantai-stack/docs/ROUTING_ARCHITECTURE.md`. A change to `/api` routes, the auth contract or the public pages names the hub, auth or infrastructure follow-up.
- **The help pages** (`frontend/src/routes/help/`, since 2026-12-30, #60; hub `devkit/help/README.md` §5): a change to a route named in a help page's `covers` updates that page, and its `verified` date, in the same session.

## Deploy
Read by `/sertantai:deploy` (the process: the plugin's `skills/deploy/process.md`).
- Scripts: `scripts/deployment/` (procedure: its `README.md`); conf `scripts/deployment/deploy.conf`; `lib.sh` and `release.sh` are byte-identical copies of the hub's masters.
- Release branch `main`; CI workflow `ci.yml`. Two role images from one tree share one tag (`admin-production-split.md` §4.1): `ghcr.io/shotleybuilder/sertantai-enforcement-{tenant,admin}` (`BACKEND_IMAGE` is the tenant one, `ADMIN_IMAGE` the admin one). The tenant frontend is static: `frontend/build`, deployed by rsync (`deploy-frontend.sh`), no image; `build-frontend.sh` uploads its source maps. The admin SPA is built inside the admin image (step 8a).
- Build `build.sh` (releasable HEAD only; `--force-unreleased` for local checks), push `push.sh <tag>`.
- Dev: `deploy-dev.sh <tag>` on the stack's dev services (`enforcement-tenant`, `enforcement-admin`; `DEV_BACKEND_CTR`, `DEV_ADMIN_CTR`). It dumps the dev DB and migrates, so each run is Jason's go. The services are in the stack (stack#9); the first run after the split release is their first start. A prod `--pin` needs both on the tag, healthy.
- Prod stages: `deploy-prod.sh` is a byte-identical copy of the hub's master (step 8b); the values are in `deploy-prod.conf` (version key `SERTANTAI_ENFORCEMENT_VERSION`), the admin image is the master's second backend (hub#43; `--up admin`, `--logs admin`), and the extras are in `deploy-prod.local.sh`: `--migrate` (the images don't migrate on start), the smoke. The first prod run is the cutover (step 8d). Order: the deployment README.
- Version files: `mix.exs`, `frontend/package.json` (one semver; `release.sh` bumps both; the images carry it as a label).
- Never touch: auth (`sertantai-auth`) and the hub, only their health is read.

## Extras
- **The dev DB** is always `sertantai_enforcement_dev` on :5434 (postgres/postgres), in the Docker volume `sertantai-enforcement_postgres_data`. Never `ehs_enforcement_dev`; CLAUDE.md has the data-loss history.
- **Runs that write**, each Jason's go: `mix ash.codegen` / `mix ash.migrate` (never `mix ecto.migrate` for Ash migrations), dev DB restores or resets, scrapes that write to the dev DB, Docker builds and pushes, anything touching prod, pushes to GitHub, GitHub issues.
- **Prod** enforcement is live since 2026-12-06 (split step 8d): 0.2.1, the tenant and the admin behind stack's gate. Verify in dev first; prod changes go through `deploy-prod.sh`, each on Jason's go.
- **Git:** commit straight to `main` (solo; no feature branches unless Jason asks). Stage by path; never `git add -f`. The git hooks run the shared light check (`.githooks/`), so never name tenants or customers in commits, issues or docs.
- **Code:** Ash patterns only, never raw Ecto (CLAUDE.md). The frontend is Svelte 5 (since 2026-12-01); most components are still Svelte 4 syntax and compile in legacy mode. Don't mix runes into a legacy component: a file is one mode or the other.
