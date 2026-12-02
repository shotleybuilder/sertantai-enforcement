# Sertantai Enforcement Deployment Scripts

Automated deployment scripts for building, testing, and deploying the Sertantai Enforcement application.

## Architecture Overview

This application uses a modern full-stack architecture:

| Component | Technology | Port | Deployment |
|-----------|------------|------|------------|
| **Frontend** | Svelte 5 + TanStack | - | Static files via nginx |
| **Backend** | Phoenix API | 4003 | Docker container |
| **Real-time** | ElectricSQL | 3000 | Docker container |
| **Auth** | sertantai-auth (JWT SSO) | 4001 | Separate service |
| **Database** | PostgreSQL 16 | 5432 | Shared infrastructure |

**Production URL:** https://enforcement.sertantai.com

## Tags, versions and the shared lib (since 2026-12-01)

`build.sh`, `build-frontend.sh`, `push.sh` and `deploy-prod.sh` source `lib.sh`, a byte-identical copy of the fleet master `sertantai-hub/devkit/deploy/lib.sh`; this repo's values are in `deploy.conf`. Never edit `lib.sh` or `release.sh` here: change the hub's master, then recopy.

- **Tags:** `<YYYY-MM-DD>-<shortsha>`, computed, never typed. Only a releasable HEAD gets one: on `main`, clean, equal to `origin/main`, CI green. `--force-unreleased` builds from any HEAD with the suffix `-unreleased`, for local checks; `push.sh` refuses it. `latest` is never built, pushed or deployed.
- **Two role images, one tag** (`admin-production-split.md` §4.1): `ghcr.io/shotleybuilder/sertantai-enforcement-tenant` and `…-admin`, built with `ENFORCEMENT_ROLE`. Each carries the revision label (the commit) and the version label (the semver).
- **Versions:** `mix.exs` and `frontend/package.json` carry one semver. `release.sh X.Y.Z` bumps both, dates the changelog, commits and tags `vX.Y.Z`; CI checks they agree.

## Quick Start

```bash
./scripts/deployment/build.sh                       # both role images + the tenant frontend, releasable HEAD only
./scripts/deployment/build.sh --force-unreleased    # local checks from any HEAD (no source-map upload)
./scripts/deployment/test-container.sh <tag>        # smoke both images in isolation
./scripts/deployment/deploy-dev.sh <tag>            # dev before prod (the stack's dev services)
GHCR_TOKEN=$(gh auth token) ./scripts/deployment/push.sh <tag>
./scripts/deployment/deploy-prod.sh --check-only    # then the staged prod run (below)
```

**Since split step 8b (2026-12-02)** the deploy is the fleet's: `deploy-prod.sh` is a byte-identical copy of the hub's master. Its prod values are in `deploy-prod.conf`, and enforcement's extras in `deploy-prod.local.sh`. The first run is the cutover, step 8d. Until then the prod compose still has the pre-split single container, and two changes are briefed:
- **hub#43:** a second backend in the master, so `--pull`, `--pin`, `--up` and `--rollback` cover the admin container. Until it lands, the admin container has its own local stages.
- **stack#9:** enforcement's dev services in the stack's dev compose. Until they exist, `deploy-dev.sh <tag>` refuses, and so does a prod `--pin`, because dev must run the tag first.

## Available Scripts

| Script | Purpose |
|--------|---------|
| **lib.sh** | The fleet's shared helpers (sourced, not run; a copy of the hub's master) |
| **release.sh** | Cut a release: bump both versions, date the changelog, tag `vX.Y.Z` (a copy of the hub's master) |
| **build.sh** | Build the role images and the static tenant frontend |
| **build-frontend.sh** | Build the static tenant frontend only, with its source maps |
| **test-container.sh** | Smoke-test the role images in isolation |
| **deploy-dev.sh** | Put a tag on the dev stack's tenant and admin containers |
| **push.sh** | Push the role images to GHCR |
| **deploy-prod.sh** | The staged prod deploy (the hub's master; `deploy-prod.conf`, `deploy-prod.local.sh`) |
| **deploy-frontend.sh** | Deploy the tenant frontend via rsync |

## Script Details

### build.sh

```bash
./scripts/deployment/build.sh [--backend|--frontend] [--role tenant|admin|both] [--no-cache] [--check] [--no-sourcemaps] [--force-unreleased]
```

`--no-cache` replaces the old `build-cacheless.sh`. The admin SPA (`frontend/build-admin`) is built inside the admin image (the Dockerfile's `admin_spa` stage, split step 8a), never here.

### build-frontend.sh

```bash
./scripts/deployment/build-frontend.sh [--clean] [--check] [--no-sourcemaps]
```

**Output:** `frontend/build/`, the tenant site, as static files for nginx. It reads the tracked `frontend/.env.production`, which holds public values only. Vite loads that file over `.env` for `vite build`.

**Source maps:**
- `vite.config.ts` emits hidden maps (no `sourceMappingURL`) for the tenant build only.
- The script stamps each JS file with a debug ID (`sentry-cli sourcemaps inject`), moves every map out of `build/`, and uploads the maps to GlitchTip project `enforcement-frontend` with `~/.config/sertantai/glitchtip-upload-token`.
- With no token, it refuses before building. `--no-sourcemaps` skips the upload, and the maps are still moved out.
- Until the hub creates the project (step 8d: `glitchtip.sh setup enforcement`), build with `--no-sourcemaps` and leave `VITE_SENTRY_DSN` empty.

---

### deploy-dev.sh

```bash
./scripts/deployment/deploy-dev.sh <tag>     # pin, dump, migrate, up, smoke
./scripts/deployment/deploy-dev.sh --check   # read-only: what dev runs
```

It runs against the stack's `docker/docker-compose.dev.yml` (project `sertantai-dev`, profile `enforcement`). The services and their containers are in `deploy.conf`:

| Service | Container (`deploy.conf`) | Port |
|---|---|---|
| `enforcement-tenant` | `DEV_BACKEND_CTR` | :4002 |
| `enforcement-admin` | `DEV_ADMIN_CTR` | :4012 |

Both use enforcement's own dev Postgres (`sertantai_enforcement_dev` on :5434).

What a run does:
1. It sets only `SERTANTAI_ENFORCEMENT_VERSION` in `docker/.env.dev`, with a backup first.
2. It dumps the whole dev DB, mode 600, under `~/.local/state/sertantai-enforcement/dev-backups/`.
3. It runs `/app/bin/migrate` in a one-off admin container. The images don't migrate on start.
4. It recreates the two services with `--no-deps`.
5. It smoke-tests them:
   - tenant `/health` (the version must match the image label);
   - tenant `/api/session` gives 401;
   - admin `/api/admin/releases` gives 403 without the gate's headers.

If the containers aren't healthy within 3 minutes, it restores the previous pin and brings that back up. Migrations aren't rolled back: restore the dump for that.

Stop the from-source Phoenix (:4002) first; keep Postgres and Electric up. **Every run writes to the dev DB, so each is Jason's go.**

---

### push.sh

```bash
GHCR_TOKEN=$(gh auth token) ./scripts/deployment/push.sh <tag> [--role tenant|admin|both]
```

Refuses `latest`, `-unreleased` tags, and an image whose revision or version label doesn't match. The token goes to a private docker config dir and is never printed.

### deploy-prod.sh

The fleet's staged prod deploy (`./scripts/deployment/deploy-prod.sh --help`). Every stage is its own run, and every write is Jason's go. It never starts, restarts or re-pins another service: each compose call is `up -d --no-deps <this service>`. It never pulls or pins `latest`.

The master's stages (they act on the tenant container, `sertantai_enforcement_app`):

| Stage | Does |
|---|---|
| `--check-only` (default) | Read-only status: containers, the pinned `SERTANTAI_ENFORCEMENT_VERSION`, tags, health, `.env` key names (never values), disk, and the extra checks below |
| `--pull <tag>` | Pulls the tenant image on the server |
| `--backup-db` | `pg_dump -Fc sertantai_enforcement_prod` into `~/backups/`, checked with `pg_restore --list` |
| `--set-env KEY` | Sets one `.env` value, read from stdin |
| `--pin <tag>` | Refuses unless dev runs `<tag>`; sets the version key; checks compose resolves the images |
| `--up` | Brings the tenant up; rolls back automatically if it's unhealthy |
| `--rollback <tag>` | Re-pins and brings the tenant up (then run `--up-admin`) |
| `--smoke` | Runs the checks below |
| `--logs` | The tenant's last 50 log lines |

Enforcement's stages (`deploy-prod.local.sh`, until hub#43):

| Stage | Does |
|---|---|
| `--pull-admin <tag>` | Pulls the admin image |
| `--migrate` | `/app/bin/migrate` (`workbench`, then `public`) in a one-off admin container, on the pinned tag. After `--pin` |
| `--up-admin` | Brings the admin container (`sertantai_enforcement_admin`) up, with no automatic rollback |
| `--logs-admin` | The admin container's logs |
| `--electric-restart` | `docker restart sertantai_enforcement_electric`, never `compose up` |

`--check-only` also shows the admin container's tag and health, the tenant's `/health` version against its image label, and Electric's health.

`--smoke` checks, server-side:
- the three containers are healthy;
- the tenant's version matches its image label;
- admin gives 403 without the gate's headers.

Then it checks, from here, that the site's `/` gives 200. A signed-in read is still to come (8d).

**Order:** `--check-only`, `--pull <tag>`, `--pull-admin <tag>`, `--backup-db`, `--pin <tag>`, `--migrate`, `--up`, `--up-admin`, `--electric-restart` (after a schema change), `--smoke`, `--check-only`. Record the rollback line in the session doc before the first write.

Not carried over from the pre-split script:
- the frontend rsync (`deploy-frontend.sh` does it);
- `--electric-clear-cache` (do it by hand, in a session);
- following the logs.

---

### deploy-frontend.sh

```bash
./scripts/deployment/deploy-frontend.sh [--build] [--dry-run] [--check-only]
```

Rsyncs `frontend/build/` (the tenant site only) to `sertantai-hz:/var/www/enforcement-frontend`. It refuses a build that still has source maps in it.

---

### test-container.sh

Smoke-tests the built role images in isolation, before a push:

```bash
./scripts/deployment/test-container.sh <tag> [--role tenant|admin|both] [--keep]
```

For each image, it checks:
- the labels match the tag and this commit's version;
- it boots with `SENTRY_DSN=""`, which the CMD unsets;
- `/health` reports the database connected;
- the tenant image has no admin routes;
- the admin gate refuses requests without valid headers and accepts valid ones, and the admin SPA is served.

The admin image first runs `bin/migrate` on a fresh database.

It runs on its own `--internal` Docker network, so nothing goes out: no scrape reaches a regulator, and no report reaches GlitchTip. The throwaway Postgres keeps its data on tmpfs. It never touches a compose file, the dev stack or a named volume.

## Typical Workflows

### A release to prod

```bash
./scripts/deployment/build.sh                       # images + tenant frontend (source maps uploaded)
./scripts/deployment/test-container.sh <tag>
./scripts/deployment/deploy-dev.sh <tag>            # Jason's go; test in dev
GHCR_TOKEN=$(gh auth token) ./scripts/deployment/push.sh <tag>
./scripts/deployment/deploy-prod.sh --check-only
./scripts/deployment/deploy-prod.sh --pull <tag>
./scripts/deployment/deploy-prod.sh --pull-admin <tag>
./scripts/deployment/deploy-prod.sh --backup-db
./scripts/deployment/deploy-prod.sh --pin <tag>
./scripts/deployment/deploy-prod.sh --migrate
./scripts/deployment/deploy-prod.sh --up
./scripts/deployment/deploy-prod.sh --up-admin
./scripts/deployment/deploy-frontend.sh             # the tenant site
./scripts/deployment/deploy-prod.sh --smoke
```

### Frontend-only

```bash
./scripts/deployment/build-frontend.sh
./scripts/deployment/deploy-frontend.sh --dry-run
./scripts/deployment/deploy-frontend.sh
```

---

## Environment Variables

### Frontend (`frontend/.env.production`, tracked)

```bash
PUBLIC_API_URL=https://enforcement.sertantai.com
PUBLIC_HUB_URL=https://sertantai.com
PUBLIC_HUB_API_URL=https://sertantai.com
PUBLIC_ENV=production
VITE_SENTRY_DSN=          # enforcement-frontend's DSN, once the project exists (8d)
```

### Backend (infrastructure `.env`)

`deploy-prod.conf`'s `PROD_REQUIRED_KEYS` are the names `--check-only` checks for. They're the contract for step 8d's compose:

```bash
SERTANTAI_ENFORCEMENT_VERSION=<tag>   # a build.sh tag, never latest; pins both images
SERTANTAI_ENFORCEMENT_SECRET_KEY_BASE=<mix phx.gen.secret>
SERTANTAI_ENFORCEMENT_ELECTRIC_SECRET=<shared with Electric; the tenant's shape proxy adds it>
SERTANTAI_ENFORCEMENT_ADMIN_PROXY_TOKEN=<32+ bytes; also nginx's X-Admin-Proxy-Token>
SERTANTAI_ENFORCEMENT_ADMIN_GITHUB_LOGINS=<comma-separated>
POSTGRES_USER / POSTGRES_PASSWORD
```

### The admin container (split step 8a; wired in step 8d)

The admin image refuses to boot without these (`config/runtime.exs`):

```bash
ADMIN_PROXY_TOKEN=<at least 32 bytes; the same secret nginx sends as X-Admin-Proxy-Token>
ADMIN_GITHUB_LOGINS=<comma-separated GitHub logins, behind oauth2-proxy's own allowlist>
```

The admin SPA is built into the admin image (the Dockerfile's `admin_spa` stage), so `frontend/build-admin` isn't deployed by rsync. Its `PUBLIC_*` values are build args with prod defaults (`PUBLIC_API_URL` empty: same origin).

---

## Prerequisites

### For Building
- Docker installed and running
- Node.js as `.tool-versions` pins it, and npm (for the frontend)
- `frontend/.env.production` configured

### For Pushing
- GHCR authentication configured
- Image built locally

### For Deploying
- SSH access to `sertantai-hz` server
- SSH key configured
- Image pushed to GHCR (for backend)

---

## Infrastructure Requirements

The production infrastructure (managed in `~/Desktop/infrastructure`) needs:

1. **PostgreSQL** with logical replication enabled (`wal_level=logical`)
2. **ElectricSQL** container for real-time sync
3. **nginx** configured to:
   - Serve frontend static files at root
   - Proxy `/api/` to Phoenix backend
   - not proxy `/electric/` (dropped in step 8d; shapes go through the tenant's `/api/electric/v1/shape`)
4. **sertantai-auth** for JWT SSO

See `~/Desktop/infrastructure/.claude/sessions/2025-12-15-sertantai-enforcement-deployment.md` for full infrastructure setup instructions.

---

## Troubleshooting

### Build fails
```bash
# Check Docker is running
docker info

# Check Node.js version (.tool-versions)
node --version

# Check frontend .env exists
cat frontend/.env.production
```

### Push fails
```bash
# Login to GHCR
echo $GITHUB_PAT | docker login ghcr.io -u YOUR_USERNAME --password-stdin

# Verify image exists
docker images | grep sertantai-enforcement
```

### Frontend deploy fails
```bash
# Test SSH connection
ssh sertantai-hz

# Check build exists
ls -la frontend/build/

# Try dry run
./scripts/deployment/deploy-frontend.sh --dry-run
```

### Backend deploy fails
```bash
# Check status
./scripts/deployment/deploy-prod.sh --check-only

# SSH and check logs
ssh sertantai-hz
cd ~/infrastructure/docker
docker compose logs sertantai-enforcement
```

### ElectricSQL not syncing
```bash
# Check Electric health (from the server; Electric isn't public since step 7)
./scripts/deployment/deploy-prod.sh --check-only

# Check PostgreSQL replication
ssh sertantai-hz
docker exec shared_postgres psql -U postgres -c "SHOW wal_level;"
# Should return: logical
```

---

## Production Details

| Item | Value |
|------|-------|
| **Server** | sertantai-hz (Hetzner) |
| **URL** | https://enforcement.sertantai.com |
| **Infrastructure Path** | `~/infrastructure/docker` |
| **Frontend Path** | `/var/www/enforcement-frontend` |
| **Tenant Container** | `sertantai_enforcement_app` |
| **Admin Container** | `sertantai_enforcement_admin` (from step 8d) |
| **Electric Container** | `sertantai_enforcement_electric` |
| **Database** | `sertantai_enforcement_prod` |
| **Backend Port** | 4003 |

---

## Related Documentation

- [Infrastructure Setup](~/Desktop/infrastructure/.claude/sessions/2025-12-15-sertantai-enforcement-deployment.md)
- [Development Scripts](../development/README.md)
- [Getting Started](../../docs-dev/GETTING_STARTED.md)

---

**Last Updated:** 2026-12-02 (split step 8b)
