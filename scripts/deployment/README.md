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
./scripts/deployment/build.sh                       # both role images + both frontends, releasable HEAD only
./scripts/deployment/build.sh --force-unreleased    # local checks from any HEAD
GHCR_TOKEN=$(gh auth token) ./scripts/deployment/push.sh <tag>
```

Deploying is split step 8's: today's `deploy-prod.sh` still deploys the pre-split single container, and step 8 replaces it with the shared one and two containers.

## Available Scripts

| Script | Purpose |
|--------|---------|
| **lib.sh** | The fleet's shared helpers (sourced, not run) |
| **release.sh** | Cut a release: bump both versions, date the changelog, tag `vX.Y.Z` |
| **build.sh** | Build the role images and the static frontends |
| **build-frontend.sh** | Build both static frontends only |
| **push.sh** | Push the role images to GHCR |
| **deploy-prod.sh** | Deploy to production (pre-split; replaced in step 8) |
| **deploy-frontend.sh** | Deploy the tenant frontend via rsync |
| **test-container.sh** | Smoke-test the role images in isolation |

## Script Details

### build.sh

```bash
./scripts/deployment/build.sh [--backend|--frontend] [--role tenant|admin|both] [--no-cache] [--check] [--force-unreleased]
```

`--no-cache` replaces the old `build-cacheless.sh`.

### build-frontend.sh

Build only the Svelte frontend for production.

```bash
./scripts/deployment/build-frontend.sh [options]

# Options:
#   --clean   Remove node_modules and reinstall
#   --check   Run type checking and linting

# Examples:
./scripts/deployment/build-frontend.sh           # Standard build
./scripts/deployment/build-frontend.sh --clean   # Clean install first
./scripts/deployment/build-frontend.sh --check   # Build with checks
```

**Output:** `frontend/build/` (static files for nginx)

**Requires:** `frontend/.env.production` with:
```bash
PUBLIC_API_URL=https://enforcement.sertantai.com
PUBLIC_HUB_URL=https://sertantai.com
PUBLIC_HUB_API_URL=https://sertantai.com
PUBLIC_ENV=production
```

---

### push.sh

```bash
GHCR_TOKEN=$(gh auth token) ./scripts/deployment/push.sh <tag> [--role tenant|admin|both]
```

Refuses `latest`, `-unreleased` tags, and an image whose revision or version label doesn't match. The token goes to a private docker config dir and is never printed.

### deploy-prod.sh

Deploy to production server.

```bash
./scripts/deployment/deploy-prod.sh [options]

# Options:
#   --all              Deploy both frontend and backend (default)
#   --frontend         Deploy frontend only
#   --backend          Deploy backend only
#   --electric         Restart ElectricSQL only (safe restart)
#   --with-electric    Also restart ElectricSQL when deploying backend
#   --electric-clear-cache  Restart Electric and clear shape cache
#   --migrate          Run database migrations
#   --check-only       Check status without deploying
#   --logs             Follow logs after deployment
#   --help             Show help message

# Examples:
./scripts/deployment/deploy-prod.sh                         # Deploy full stack
./scripts/deployment/deploy-prod.sh --frontend              # Frontend only
./scripts/deployment/deploy-prod.sh --backend --migrate     # Backend with migrations
./scripts/deployment/deploy-prod.sh --all --migrate --logs  # Full deploy + watch
./scripts/deployment/deploy-prod.sh --check-only            # Check status only
./scripts/deployment/deploy-prod.sh --electric              # Restart Electric only
./scripts/deployment/deploy-prod.sh --backend --with-electric --migrate  # Backend + Electric
./scripts/deployment/deploy-prod.sh --electric-clear-cache  # Electric with cache clear
```

**What it does:**
1. **Frontend**: Calls `deploy-frontend.sh` to rsync static files to nginx
2. **Backend**: Pulls Docker image, optionally migrates, restarts container
3. **Electric**: Safe restart using `docker restart` (never `docker compose up`!)
4. Validates health endpoints
5. Shows deployment status

**ElectricSQL Safety:**
- Uses `docker restart` for safe restarts (preserves database)
- Uses `--no-deps` when recreating container (prevents PostgreSQL recreation)
- NEVER uses `docker compose up electric` directly (can wipe database!)
- Use `--electric-clear-cache` after schema changes or when shapes are stale

---

### deploy-frontend.sh

Deploy frontend static files to production via rsync.

```bash
./scripts/deployment/deploy-frontend.sh [options]

# Options:
#   --build        Build frontend before deploying
#   --dry-run      Show what would be transferred
#   --check-only   Check server status only

# Examples:
./scripts/deployment/deploy-frontend.sh              # Deploy existing build
./scripts/deployment/deploy-frontend.sh --build      # Build then deploy
./scripts/deployment/deploy-frontend.sh --dry-run    # Preview changes
```

**Server:** `sertantai-hz`
**Deploy path:** `/var/www/enforcement-frontend`

---

### test-container.sh

Smoke-tests the built role images in isolation, before a push:

```bash
./scripts/deployment/test-container.sh <tag> [--role tenant|admin|both] [--keep]
```

For each image: the labels match the tag and this commit's version; it boots with `SENTRY_DSN=""`, which the CMD unsets; `/health` reports the database connected; and the tenant image has no admin routes. The admin image first runs `bin/migrate` on a fresh database.

It runs on its own `--internal` Docker network, so nothing goes out: no scrape reaches a regulator, and no report reaches GlitchTip. The throwaway Postgres keeps its data on tmpfs. It never touches a compose file, the dev stack or a named volume. Before 2026-12-01 it drove `docker-compose.yml` under the dev stack's compose project, with `down -v`, and never ran the image.

## Typical Workflows

### Full Stack Deployment

```bash
# 1. Build everything
./scripts/deployment/build.sh

# 2. Push backend image
GHCR_TOKEN=$(gh auth token) ./scripts/deployment/push.sh <tag>

# 3. Deploy full stack
./scripts/deployment/deploy-prod.sh --all --migrate --logs
```

### Frontend-Only Deployment

When only frontend changes were made:

```bash
# Option A: Build and deploy in one command
./scripts/deployment/deploy-frontend.sh --build

# Option B: Separate steps
./scripts/deployment/build-frontend.sh
./scripts/deployment/deploy-frontend.sh
```

### Backend-Only Deployment

When only backend changes were made:

```bash
./scripts/deployment/build.sh --backend
GHCR_TOKEN=$(gh auth token) ./scripts/deployment/push.sh <tag>
./scripts/deployment/deploy-prod.sh --backend --migrate
```

### Pre-deployment Testing

```bash
# 1. Build
./scripts/deployment/build.sh

# 2. Test locally
./scripts/deployment/test-container.sh

# 3. Clean up
./scripts/deployment/test-container.sh --clean

# 4. Deploy
GHCR_TOKEN=$(gh auth token) ./scripts/deployment/push.sh <tag>
./scripts/deployment/deploy-prod.sh --all --migrate
```

### Version Release

```bash
# Build with version tag
./scripts/deployment/build.sh --check

# Test
./scripts/deployment/test-container.sh

# Push versioned image
GHCR_TOKEN=$(gh auth token) ./scripts/deployment/push.sh <tag>

# Deploy (update SERTANTAI_ENFORCEMENT_VERSION in .env first)
./scripts/deployment/deploy-prod.sh --all --migrate --logs
```

---

## Environment Variables

### Frontend (`frontend/.env.production`)

```bash
PUBLIC_API_URL=https://enforcement.sertantai.com
PUBLIC_HUB_URL=https://sertantai.com
PUBLIC_HUB_API_URL=https://sertantai.com
PUBLIC_ENV=production
PUBLIC_ENABLE_DEBUG=false
```

### Backend (infrastructure `.env`)

```bash
SERTANTAI_ENFORCEMENT_VERSION=<tag>   # a build.sh tag, never latest
SERTANTAI_ENFORCEMENT_PORT=4003
SERTANTAI_ENFORCEMENT_PHX_HOST=enforcement.sertantai.com
SERTANTAI_ENFORCEMENT_SECRET_KEY_BASE=<generate with mix phx.gen.secret>
SERTANTAI_ENFORCEMENT_POOL_SIZE=10
SHARED_TOKEN_SECRET=<must match sertantai-auth>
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
- Node.js 18+ and npm (for frontend)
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
   - Proxy `/electric/` to ElectricSQL
4. **sertantai-auth** for JWT SSO

See `~/Desktop/infrastructure/.claude/sessions/2025-12-15-sertantai-enforcement-deployment.md` for full infrastructure setup instructions.

---

## Troubleshooting

### Build fails
```bash
# Check Docker is running
docker info

# Check Node.js version (need 18+)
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
# Check Electric health
curl https://enforcement.sertantai.com/electric/v1/health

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
| **Backend Container** | `sertantai_enforcement_app` |
| **Electric Container** | `sertantai_enforcement_electric` |
| **Database** | `sertantai_enforcement_prod` |
| **Backend Port** | 4003 |

---

## Related Documentation

- [Infrastructure Setup](~/Desktop/infrastructure/.claude/sessions/2025-12-15-sertantai-enforcement-deployment.md)
- [Development Scripts](../development/README.md)
- [Getting Started](../../docs-dev/GETTING_STARTED.md)

---

**Last Updated:** 2025-12-15
**Scripts Version:** 2.0 (Full-stack architecture)
