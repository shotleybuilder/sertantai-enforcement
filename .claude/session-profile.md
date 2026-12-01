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
`summariser` (Haiku) can be planned freely, and so can `clerk` (Sonnet) for large paperwork only, never for commits. `code-reviewer`, `plan-reviewer` and `debugger` (Fable) only when Jason has asked; approving the plan is the go for those calls. Record each call in the doc's "Agent use" table. CLAUDE.md's Agent Orchestration table is the reference.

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

## Deploy
Read by `/sertantai:deploy` (the process: the plugin's `skills/deploy/process.md`).
- Scripts: `scripts/deployment/` (procedure: its `README.md`); conf `scripts/deployment/deploy.conf`; `lib.sh` and `release.sh` are byte-identical copies of the hub's masters.
- Release branch `main`; CI workflow `ci.yml`. Two role images from one tree share one tag (`admin-production-split.md` §4.1): `ghcr.io/shotleybuilder/sertantai-enforcement-{tenant,admin}` (`BACKEND_IMAGE` is the tenant one, `ADMIN_IMAGE` the admin one). The frontend is static: `frontend/build` (tenant) and `frontend/build-admin`, deployed by rsync, no image.
- Build `build.sh` (releasable HEAD only; `--force-unreleased` for local checks), push `push.sh <tag>`.
- Dev: none yet (dev runs from source; `DEV_*_CTR` empty, so a shared `--pin` refuses). Split step 8 adds dev containers and `deploy-dev.sh`.
- Prod stages: today's `deploy-prod.sh` still deploys the pre-split single container. Step 8 replaces it with the shared `deploy-prod.sh` and `deploy-prod.conf` (two containers, oauth2-proxy), which sets the stage order, the version variable and the smoke.
- Version files: `mix.exs`, `frontend/package.json` (one semver; `release.sh` bumps both; the images carry it as a label).
- Never touch: auth (`sertantai-auth`) and the hub, only their health is read; the Electric container is restarted with `docker restart`, never recreated with compose.

## Extras
- **The dev DB** is always `sertantai_enforcement_dev` on :5434 (postgres/postgres), in the Docker volume `sertantai-enforcement_postgres_data`. Never `ehs_enforcement_dev`; CLAUDE.md has the data-loss history.
- **Runs that write**, each Jason's go: `mix ash.codegen` / `mix ash.migrate` (never `mix ecto.migrate` for Ash migrations), dev DB restores or resets, scrapes that write to the dev DB, Docker builds and pushes, anything touching prod, pushes to GitHub, GitHub issues.
- **Prod** enforcement is intentionally down until the admin split's step 8: its 502s are not an incident. Verify in dev.
- **Git:** commit straight to `main` (solo; no feature branches unless Jason asks). Stage by path; never `git add -f`. The git hooks run the shared light check (`.githooks/`), so never name tenants or customers in commits, issues or docs.
- **Code:** Ash patterns only, never raw Ecto (CLAUDE.md). The frontend is Svelte 5 (since 2026-12-01); most components are still Svelte 4 syntax and compile in legacy mode. Don't mix runes into a legacy component: a file is one mode or the other.
