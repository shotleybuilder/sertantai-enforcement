---
session: Deployment scripts review for Svelte/ElectricSQL architecture
status: closed
opened: 2025-12-15
closed: 2025-12-15
outcome: success
summary: 'Legacy session doc (before the 2026-11-27 session format). Frontmatter added on 2026-11-28:
  status and outcome come from the doc''s own status line, and `closed` is the file''s last-modified date.'
---

# Session: Deployment Scripts Review for Svelte/ElectricSQL Architecture

**Date**: 2025-12-15
**Status**: In Progress
**Goal**: Review and update deployment scripts for the new Svelte frontend + ElectricSQL + TanStack architecture

---

## Context

This project was forked from a full Phoenix LiveView app and has undergone a radical architecture change.

### Important: Clean Slate Deployment

**This is a completely new application** - not a migration of the existing Phoenix monolith:
- **New database**: Fresh PostgreSQL database (`sertantai_enforcement_prod` or new name TBD)
- **New infrastructure setup**: New nginx config, new Electric service, new frontend hosting
- **No data migration**: The old app's data is not being carried over
- **Old app will be removed**: The legacy Phoenix LiveView enforcement app currently in production will be decommissioned when this new app goes live

The infrastructure repo currently handles the old monolith. This deployment will:
1. Add the new Svelte+Phoenix+Electric stack alongside (or replacing) the old app
2. Eventually remove the old `ehs-enforcement` service entirely
3. Repurpose or rename services as needed

### Old Architecture (Phoenix LiveView)
- Monolithic Phoenix app with LiveView frontend
- Server-rendered HTML with WebSocket-based interactivity
- Single Dockerfile builds everything
- Assets compiled via esbuild/tailwind within Phoenix

### New Architecture (Svelte + ElectricSQL + TanStack)
- **Phoenix Backend**: API-only (port 4002) - JSON APIs, scraping, business logic
- **Svelte Frontend**: Separate SvelteKit app with static adapter (port 5173 dev)
- **ElectricSQL**: Real-time PostgreSQL sync to client (port 3001)
- **TanStack DB**: Client-side reactive database (IndexedDB)
- **sertantai-auth**: Centralized authentication service (port 4001)

### Key Dependencies
1. **ElectricSQL** - Requires PostgreSQL with logical replication (`wal_level=logical`)
2. **sertantai-auth** - JWT-based SSO with shared `SHARED_TOKEN_SECRET`
3. **Svelte Frontend** - Static build deployed separately from Phoenix

---

## Current Deployment Scripts Analysis

### scripts/deployment/build.sh
**Purpose**: Build production Docker image
**Issues Identified**:
- Builds ONLY the Phoenix backend image
- Does NOT build the Svelte frontend
- Dockerfile compiles assets for Phoenix (legacy LiveView remnants)
- No integration with frontend build process

### scripts/deployment/build-cacheless.sh
**Purpose**: Fresh build without Docker cache
**Issues**: Same as build.sh - Phoenix only

### scripts/deployment/push.sh
**Purpose**: Push to GitHub Container Registry
**Issues**:
- Only pushes `ghcr.io/shotleybuilder/ehs-enforcement` (backend)
- No frontend image/artifacts pushed

### scripts/deployment/deploy-prod.sh
**Purpose**: Deploy to production (Hetzner)
**Issues**:
- Deploys only `ehs-enforcement` service
- No ElectricSQL deployment
- No frontend deployment
- No sertantai-auth coordination
- Health check on port 4002 only (backend)

### scripts/deployment/test-container.sh
**Purpose**: Local testing
**Issues**:
- Tests Phoenix container only
- No ElectricSQL container testing
- No frontend testing

---

## Infrastructure Review

### Production Infrastructure (infrastructure/docker/docker-compose.yml)
**Services Running**:
- `shared_postgres` - PostgreSQL 16 (shared across apps)
- `shared_redis` - Redis 7
- `nginx_proxy` - Reverse proxy with SSL
- `sertantai-auth` - Auth service (port 4001)
- `ehs-enforcement` - Phoenix backend (port 4002)

**Missing Services**:
- **ElectricSQL** - NOT in production docker-compose!
- **Frontend hosting** - NOT configured (needs nginx static file serving OR separate container)

### Local Development (docker-compose.yml in project root)
**Services**:
- `postgres` - With logical replication enabled
- `electric` - ElectricSQL sync service (port 3001)

**Note**: Local dev has ElectricSQL, production does NOT.

---

## Critical Gaps Identified

### Gap 1: ElectricSQL Not in Production
The local-first architecture requires ElectricSQL for real-time sync.
- Frontend expects `PUBLIC_ELECTRIC_URL` to be available
- Production has no Electric service
- Options:
  a) Add ElectricSQL to infrastructure docker-compose
  b) Use Electric Cloud (managed service)
  c) Fallback to REST API only (degrades local-first experience)

### Gap 2: Frontend Not Deployed
The Svelte frontend is completely unaccounted for in deployment:
- Uses `@sveltejs/adapter-static` - builds to static files
- Needs to be:
  a) Built and served by nginx as static files, OR
  b) Built and served by Phoenix static plug, OR
  c) Deployed to CDN/Vercel/Cloudflare Pages

### Gap 3: Environment Variables Missing
Frontend needs runtime configuration:
```
PUBLIC_API_URL=https://ehs-enforcement.sertantai.com
PUBLIC_ELECTRIC_URL=???  # Not available in production!
PUBLIC_AUTH_URL=https://auth.sertantai.com  # When auth integrated
```

### Gap 4: No Auth Integration in Deployment
- `sertantai-auth` service exists in infrastructure
- `SHARED_TOKEN_SECRET` must match across services
- ehs-enforcement doesn't currently use sertantai-auth (uses GitHub OAuth)

### Gap 5: Dockerfile Still Has LiveView Assets
The Dockerfile still builds Phoenix assets:
```dockerfile
COPY assets assets
RUN mix assets.deploy
```
These are legacy LiveView assets, not the Svelte frontend.

---

## TODO List

### Phase 1: Assess Current State
- [x] Read deployment scripts
- [x] Read infrastructure CLAUDE.md
- [x] Read sertantai-auth CLAUDE.md
- [x] Understand frontend architecture (Svelte + ElectricSQL + TanStack)
- [x] Review production docker-compose.yml
- [x] Document gaps

### Phase 2: Frontend Deployment Strategy (Decision Required)

#### Frontend Hosting Options Analysis

##### Option A: Nginx serves static files from Phoenix container
**How it works**: Build frontend, copy into Phoenix Docker image, serve via Phoenix static plug or copy to nginx.

| Pros | Cons |
|------|------|
| Single Docker image to manage | Couples frontend/backend deployments |
| Simpler deployment (one artifact) | Must rebuild entire image for frontend-only changes |
| No additional infrastructure | Larger Docker image size |
| Works offline (embedded) | Phoenix container doing static file serving (not its strength) |

**Best for**: Small teams, simple deployments, when frontend/backend always deploy together.

---

##### Option B: Separate nginx location for frontend static files ⭐ RECOMMENDED
**How it works**: Build frontend separately, deploy static files to nginx volume/directory, nginx serves frontend at root and proxies `/api` to Phoenix.

| Pros | Cons |
|------|------|
| **Independent deployments** - update frontend without touching backend | Requires coordination between repos/builds |
| **Nginx excels at static files** - fast, efficient, proper caching headers | Additional deployment step |
| **Leverages existing infrastructure** - nginx_proxy already exists | Must manage two deployment artifacts |
| **Clean separation of concerns** - frontend team can deploy independently | Slightly more complex initial setup |
| **Smaller Docker images** - backend image doesn't include frontend | Need to sync API contract between frontend/backend |
| **Better caching** - nginx can set long cache headers for immutable assets | |
| **Matches production patterns** - industry standard for SPA deployment | |

**Best for**: Teams wanting deployment flexibility, production-grade setups, when frontend iterates faster than backend.

**Implementation sketch**:
```nginx
# In nginx/conf.d/ehs-enforcement.conf
server {
    listen 443 ssl;
    server_name ehs-enforcement.sertantai.com;
    
    # Frontend static files (root)
    location / {
        root /var/www/ehs-enforcement-frontend;
        try_files $uri $uri/ /index.html;  # SPA fallback
        expires 1y;
        add_header Cache-Control "public, immutable";
    }
    
    # API proxy to Phoenix
    location /api {
        proxy_pass http://ehs-enforcement:4002;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "upgrade";
    }
    
    # ElectricSQL proxy (when added)
    location /electric {
        proxy_pass http://electric:3000;
    }
}
```

**Deployment flow**:
1. `build-frontend.sh` → builds to `frontend/build/`
2. `deploy-frontend.sh` → rsync/scp to server's `/var/www/ehs-enforcement-frontend/`
3. `deploy-prod.sh` → deploys Phoenix container (unchanged)

---

##### Option C: CDN deployment (Cloudflare Pages, Vercel, etc.)
**How it works**: Frontend deployed to external CDN, completely separate from self-hosted infrastructure.

| Pros | Cons |
|------|------|
| **Global edge deployment** - fastest possible load times | **External dependency** - another service to manage |
| **Automatic CI/CD** - push to deploy | **CORS complexity** - cross-origin API calls |
| **Free tier available** - Cloudflare Pages is free | **Split infrastructure** - some self-hosted, some cloud |
| **Automatic HTTPS** - handled by CDN | **Environment variable management** - different system |
| **Preview deployments** - per-PR preview URLs | **Vendor lock-in** - tied to CDN provider |
| | **Network latency for API** - frontend fast, but API calls still hit your server |

**Best for**: Teams prioritizing global performance, already using CDN for other projects, willing to manage split infrastructure.

**Considerations**:
- ElectricSQL WebSocket connections may have issues with some CDN configurations
- Would need to handle CORS headers on Phoenix API
- Environment variables injected at build time (not runtime)

---

#### Decision: Option B - Separate nginx location ✅

**Rationale**:
1. Infrastructure already has nginx_proxy - no new services needed
2. Matches standard SPA deployment patterns
3. Independent frontend/backend deployments
4. Keeps everything self-hosted (no external dependencies)
5. Best performance for static assets (nginx is optimized for this)
6. Simplifies future ElectricSQL integration (same nginx can proxy)

---

#### ElectricSQL Production Strategy

##### Option A: Self-hosted Electric in infrastructure ⭐ CONFIRMED
**How it works**: Add ElectricSQL container to infrastructure docker-compose, configure PostgreSQL for logical replication.

| Pros | Cons |
|------|------|
| **Full control** - no external dependencies | Additional container to manage |
| **No ongoing costs** - runs on existing infrastructure | Requires PostgreSQL logical replication config |
| **Low latency** - same network as database | Must monitor and maintain |
| **Consistent with self-hosted philosophy** | |
| **Already working in dev** - same setup, just production config | |

##### Option B: Electric Cloud managed service
| Pros | Cons |
|------|------|
| Managed service, less ops burden | Monthly cost |
| Automatic scaling | External dependency |
| | Data leaves your infrastructure |

##### Option C: REST API fallback (no real-time sync)
| Pros | Cons |
|------|------|
| Simplest to deploy | Loses local-first benefits |
| No additional services | No real-time sync |
| | Degrades user experience |

#### Decision: Option A - Self-hosted Electric ✅

**Rationale**:
1. Already working in local development - proven setup
2. Keeps everything self-hosted (consistent philosophy)
3. No additional costs
4. Full control over the sync layer
5. PostgreSQL logical replication is a one-time config change

### Phase 3: Update Deployment Scripts
- [x] Create `build-frontend.sh` - Build Svelte frontend ✅ DONE
- [x] Create `deploy-frontend.sh` - Deploy frontend to server ✅ DONE
- [x] Create `frontend/.env.production` - Production environment config ✅ DONE
- [x] Update `build.sh` - Coordinate backend + frontend builds ✅ DONE
- [x] Update `deploy-prod.sh` - Deploy both services ✅ DONE
- [x] Update `test-container.sh` - Test full stack locally ✅ DONE

#### build-frontend.sh (Created)
**Location**: `scripts/deployment/build-frontend.sh`
**Purpose**: Build Svelte frontend for production

**Features**:
- Builds frontend to `frontend/build/` (static files)
- `--clean` flag: Remove node_modules and reinstall
- `--check` flag: Run type checking and linting before build
- Validates Node.js/npm installation
- Checks for `.env.production` file
- Shows build output summary (file count, size)

**Usage**:
```bash
./scripts/deployment/build-frontend.sh           # Standard build
./scripts/deployment/build-frontend.sh --clean   # Clean build
./scripts/deployment/build-frontend.sh --check   # Build with checks
```

**Requires**: `frontend/.env.production` ✅ CREATED with:
```
PUBLIC_API_URL=https://enforcement.sertantai.com
PUBLIC_ELECTRIC_URL=https://enforcement.sertantai.com/electric
PUBLIC_ENV=production
```

#### deploy-frontend.sh (Created)
**Location**: `scripts/deployment/deploy-frontend.sh`
**Purpose**: Deploy built frontend to production server via rsync

**Features**:
- Deploys `frontend/build/` to `/var/www/enforcement-frontend` on server
- `--build` flag: Build frontend before deploying
- `--dry-run` flag: Show what would be transferred without doing it
- `--check-only` flag: Check server status without deploying
- Validates SSH connectivity
- Creates deploy directory if needed
- Uses rsync with `--delete` to sync exactly

**Usage**:
```bash
./scripts/deployment/deploy-frontend.sh              # Deploy existing build
./scripts/deployment/deploy-frontend.sh --build      # Build then deploy
./scripts/deployment/deploy-frontend.sh --dry-run    # Preview changes
./scripts/deployment/deploy-frontend.sh --check-only # Check status
```

**Server Details**:
- Server: `sertantai-hz`
- Deploy path: `/var/www/enforcement-frontend`
- URL: `https://enforcement.sertantai.com`

#### build.sh (Updated)
**Location**: `scripts/deployment/build.sh`
**Purpose**: Build full stack production artifacts

**Changes**:
- Now builds BOTH frontend and backend by default
- Calls `build-frontend.sh` for Svelte build
- Builds Docker image for Phoenix backend
- New options: `--backend-only`, `--frontend-only`, `--no-cache`, `--check`

**Usage**:
```bash
./scripts/deployment/build.sh              # Build full stack
./scripts/deployment/build.sh --backend-only   # Backend only
./scripts/deployment/build.sh --frontend-only  # Frontend only
./scripts/deployment/build.sh --no-cache       # Fresh Docker build
./scripts/deployment/build.sh --check v1.2.3   # With checks + version tag
```

#### deploy-prod.sh (Updated)
**Location**: `scripts/deployment/deploy-prod.sh`
**Purpose**: Deploy full stack to production

**Changes**:
- Now deploys BOTH frontend and backend by default
- Frontend: Calls `deploy-frontend.sh` (rsync to nginx)
- Backend: Pulls image, optionally migrates, restarts container
- New options: `--all`, `--frontend`, `--backend`
- Updated URL to `https://enforcement.sertantai.com`

**Usage**:
```bash
./scripts/deployment/deploy-prod.sh                    # Deploy full stack
./scripts/deployment/deploy-prod.sh --frontend         # Frontend only
./scripts/deployment/deploy-prod.sh --backend --migrate # Backend with migrations
./scripts/deployment/deploy-prod.sh --check-only       # Check status
./scripts/deployment/deploy-prod.sh --all --logs       # Deploy all + follow logs
```

#### test-container.sh (Updated)
**Location**: `scripts/deployment/test-container.sh`
**Purpose**: Test production builds locally before deployment

**Changes**:
- Tests both frontend build and backend Docker image
- Includes ElectricSQL in test environment
- New options: `--backend-only`, `--frontend-only`, `--skip-electric`, `--clean`
- References development scripts for day-to-day dev work

**Usage**:
```bash
./scripts/deployment/test-container.sh              # Test full stack
./scripts/deployment/test-container.sh --backend-only   # Backend only
./scripts/deployment/test-container.sh --skip-electric  # Skip Electric
./scripts/deployment/test-container.sh --clean          # Clean up
```

**Note**: For development, use `./scripts/development/sert-enf-start` instead.

### Phase 4: Infrastructure Updates
- [x] Create infrastructure session doc with full deployment instructions ✅ DONE
- [x] Document ElectricSQL service configuration ✅ DONE
- [x] Document nginx config for frontend routing + Electric proxy ✅ DONE
- [x] Document PostgreSQL logical replication settings ✅ DONE
- [x] Document new environment variables ✅ DONE

**Note**: Infrastructure changes documented in `~/Desktop/infrastructure/.claude/sessions/2025-12-15-sertantai-enforcement-deployment.md`
This keeps infrastructure changes separate and allows them to be applied when working in that project.

### Phase 5: Documentation
- [x] Update scripts/deployment/README.md ✅ DONE
- [x] Document new deployment workflow ✅ DONE
- [x] Document environment variable requirements ✅ DONE

---

## Recommendations

### Immediate (Required for Production)

1. **Frontend Hosting Decision**: The simplest approach is to have nginx serve the Svelte static build:
   - Build frontend to `frontend/build/`
   - Copy to infrastructure nginx volume or embed in Phoenix container
   - Configure nginx to serve frontend at root, proxy `/api` to Phoenix

2. **ElectricSQL Decision**: For MVP, consider:
   - REST API fallback mode (frontend already has this pattern)
   - Add ElectricSQL to production later
   - This allows deployment without blocking on Electric setup

3. **Clean Up Dockerfile**: Remove LiveView asset compilation if not needed, or keep for admin pages if any remain.

### Medium-Term

1. **Unified Build Pipeline**: Create a single script that:
   - Builds frontend (`npm run build`)
   - Copies static files to appropriate location
   - Builds Docker image with everything

2. **ElectricSQL Production**: Add to infrastructure when ready for full local-first experience.

3. **Auth Integration**: When ready to integrate sertantai-auth:
   - Add `SHARED_TOKEN_SECRET` to ehs-enforcement env
   - Update frontend to use auth service for login

---

## Questions for User

1. **Frontend Hosting Preference**: 
   - Serve from nginx directly?
   - Embed in Phoenix container?
   - Use external CDN?

2. **ElectricSQL Priority**:
   - Required for production launch?
   - Can use REST fallback initially?

3. **Auth Integration Timeline**:
   - Continue with GitHub OAuth?
   - Switch to sertantai-auth?

---

## Session Log

### 2025-12-15 - Initial Review
- Analyzed all deployment scripts
- Read infrastructure and sertantai-auth documentation
- Identified 5 critical gaps between old and new architecture
- Created comprehensive TODO list
- Need user input on hosting/deployment decisions before proceeding

### 2025-12-15 - Decisions Confirmed
**Frontend Hosting**: Option B - Separate nginx location for frontend static files ✅
- Nginx serves Svelte static build at root
- Proxies `/api` to Phoenix backend
- Independent frontend/backend deployments

**ElectricSQL**: Option A - Self-hosted in infrastructure ✅
- Add Electric container to infrastructure docker-compose
- Configure PostgreSQL for logical replication
- Same setup as local dev, just production config

**Deployment Context**: Clean slate - this replaces the old Phoenix monolith entirely
- New database, new setup, no data migration
- Old app will be removed from production when this deploys

### 2025-12-15 - Phase 3 Progress
**Created `build-frontend.sh`** - Script to build Svelte frontend for production
- Location: `scripts/deployment/build-frontend.sh`
- Builds to `frontend/build/` (static files for nginx)
- Supports `--clean` and `--check` flags
- Validates environment and shows build summary

**Created `deploy-frontend.sh`** - Script to deploy frontend to production
- Location: `scripts/deployment/deploy-frontend.sh`
- Deploys to `sertantai-hz:/var/www/enforcement-frontend`
- Supports `--build`, `--dry-run`, `--check-only` flags
- Uses rsync with `--delete` for exact sync

**Created `frontend/.env.production`** - Production environment config
- `PUBLIC_API_URL=https://enforcement.sertantai.com`
- `PUBLIC_ELECTRIC_URL=https://enforcement.sertantai.com/electric`
- `PUBLIC_ENV=production`

### 2025-12-15 - Phase 3 Complete
**Updated `build.sh`** - Now builds full stack (frontend + backend)
- Added `--backend-only`, `--frontend-only`, `--no-cache`, `--check` options
- Calls `build-frontend.sh` for Svelte build
- Maintains backward compatibility for backend-only builds

**Updated `deploy-prod.sh`** - Now deploys full stack
- Added `--all`, `--frontend`, `--backend` options
- Frontend deployed via `deploy-frontend.sh` (rsync)
- Backend deployed via docker compose (unchanged pattern)
- Updated URLs to `enforcement.sertantai.com`

**Updated `test-container.sh`** - Tests production builds
- Added `--backend-only`, `--frontend-only`, `--skip-electric`, `--clean` options
- Tests frontend build exists and has correct structure
- Tests backend Docker image and database connectivity
- References `./scripts/development/sert-enf-start` for day-to-day dev work

**Phase 3 Complete** - All deployment scripts updated for new architecture.

### 2025-12-15 - Phase 4 Complete
**Created infrastructure session document** at `~/Desktop/infrastructure/.claude/sessions/2025-12-15-sertantai-enforcement-deployment.md`

The infrastructure changes are documented separately because:
1. Infrastructure is a separate git repository
2. Changes should be applied when working in that project context
3. Keeps deployment instructions close to where they'll be executed

**Infrastructure doc includes**:
- docker-compose.yml updates:
  - PostgreSQL `command` for logical replication (`wal_level=logical`)
  - New `sertantai-enforcement-electric` service (ElectricSQL)
  - New `sertantai-enforcement` service (Phoenix API on port 4003)
  - Nginx volume for `/var/www/enforcement-frontend`
- Database initialization script for `sertantai_enforcement_prod`
- Full nginx config for `enforcement.sertantai.com`:
  - Static frontend at root (`/var/www/enforcement-frontend`)
  - API proxy at `/api/` to Phoenix backend
  - Electric proxy at `/electric/` for real-time sync
  - SPA routing with `try_files $uri $uri/ /index.html`
- New environment variables for `.env`
- SSL certificate instructions
- Deployment order checklist
- Testing/verification commands

**Key decisions documented**:
- Database: `sertantai_enforcement_prod` (NOT `ehs_enforcement_prod`)
- Port: 4003 (ehs-enforcement stays on 4002)
- URL: `enforcement.sertantai.com`
- ehs-enforcement config left completely untouched

### 2025-12-15 - Phase 5 Complete
**Updated `scripts/deployment/README.md`** - Complete rewrite for new architecture

**Key changes**:
- Updated title from "EHS Enforcement" to "Sertantai Enforcement"
- Added architecture overview table (Frontend, Backend, Real-time, Auth, Database)
- Updated production URL to `https://enforcement.sertantai.com`
- Added new scripts to available scripts table (`build-frontend.sh`, `deploy-frontend.sh`)
- Updated `build.sh` docs with new options (`--backend-only`, `--frontend-only`, `--no-cache`, `--check`)
- Added `build-frontend.sh` documentation
- Updated `deploy-prod.sh` docs with new options (`--all`, `--frontend`, `--backend`)
- Added `deploy-frontend.sh` documentation
- Updated `test-container.sh` docs with new options
- Added typical workflows for:
  - Full stack deployment
  - Frontend-only deployment
  - Backend-only deployment
  - Pre-deployment testing
  - Version release
- Added environment variables section (frontend + backend)
- Added infrastructure requirements section
- Updated troubleshooting for new architecture (ElectricSQL, frontend deploy)
- Updated production details table with new values
- Added related documentation links

**Session complete** - All phases finished.

---

## Session Summary

### What was accomplished:

**Phase 1-2: Analysis & Decisions**
- Reviewed deployment scripts against new Svelte + ElectricSQL + TanStack architecture
- Identified 5 critical gaps between old Phoenix LiveView and new architecture
- Decided: nginx static files for frontend (Option B)
- Decided: self-hosted ElectricSQL (Option A)
- Confirmed: clean slate deployment (new database, new app)

**Phase 3: Script Updates**
- Created `build-frontend.sh` - builds Svelte frontend
- Created `deploy-frontend.sh` - deploys frontend via rsync
- Created `frontend/.env.production` - production environment config
- Updated `build.sh` - now builds full stack
- Updated `deploy-prod.sh` - now deploys full stack
- Updated `test-container.sh` - tests full stack

**Phase 4: Infrastructure Documentation**
- Created infrastructure session doc at `~/Desktop/infrastructure/.claude/sessions/2025-12-15-sertantai-enforcement-deployment.md`
- Documented: docker-compose.yml changes, nginx config, PostgreSQL replication, environment variables

**Phase 5: Documentation**
- Rewrote `scripts/deployment/README.md` for new architecture

### Files created/modified in this project:
- `scripts/deployment/build-frontend.sh` (new)
- `scripts/deployment/deploy-frontend.sh` (new)
- `frontend/.env.production` (new)
- `scripts/deployment/build.sh` (updated)
- `scripts/deployment/deploy-prod.sh` (updated)
- `scripts/deployment/test-container.sh` (updated)
- `scripts/deployment/README.md` (updated)

### Files created in infrastructure project:
- `~/Desktop/infrastructure/.claude/sessions/2025-12-15-sertantai-enforcement-deployment.md` (new)
