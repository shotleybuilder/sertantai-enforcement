#!/bin/bash
#
# build-frontend.sh - Build Svelte frontend for production
#
# This script builds the tenant site for production deployment, in
# frontend/build/ (static, served by nginx). The admin SPA isn't built here: since
# split step 8a it's built into the admin image (Dockerfile, admin_spa stage).
#
# Source maps (split step 8b; vite.config.ts: hidden): each JS file is stamped with
# a debug ID (sentry-cli sourcemaps inject), the maps are moved out of build/ (so
# deploy-frontend.sh never ships them) and uploaded to GlitchTip project
# enforcement-frontend with the token in ~/.config/sertantai/glitchtip-upload-token
# (read into the environment, never printed). No token, or a failed upload, fails
# the build; --no-sourcemaps skips the upload (frames stay minified).
# Env: GLITCHTIP_URL, GLITCHTIP_ORG, SOURCEMAP_PROJECT, GLITCHTIP_TOKEN_DIR.
#
# Usage:
#   ./scripts/deployment/build-frontend.sh [options]
#
# Options:
#   --clean        Remove node_modules and reinstall before building
#   --check        Run type checking and linting before build
#   --no-sourcemaps  Don't upload the source maps (they're still moved out of build/)
#   --help         Show this help message
#
# Prerequisites:
#   - Node.js 20+ installed
#   - npm installed
#
# Environment Variables (set in frontend/.env.production):
#   PUBLIC_API_URL      - Phoenix backend URL (e.g., https://enforcement.sertantai.com)
#   PUBLIC_HUB_URL      - the hub's sign-in (https://sertantai.com)
#   PUBLIC_HUB_API_URL  - the hub's API, for /api/auth/refresh (https://sertantai.com)
#   (No Electric URL: shapes go through PUBLIC_API_URL/api/electric, split step 7)
#   PUBLIC_ENV          - Environment identifier (production)
#
# Next steps after successful build:
#   - Deploy frontend: ./scripts/deployment/deploy-frontend.sh
#

set -e  # Exit on any error

# shellcheck source=scripts/deployment/lib.sh
source "$(dirname "$0")/lib.sh"

# Configuration
FRONTEND_DIR="frontend"
BUILD_DIR="frontend/build"
SOURCEMAPS=true
GLITCHTIP_URL="${GLITCHTIP_URL:-https://errors.sertantai.com}"
GLITCHTIP_ORG="${GLITCHTIP_ORG:-sertantai}"
SOURCEMAP_PROJECT="${SOURCEMAP_PROJECT:-enforcement-frontend}"
UPLOAD_TOKEN_FILE="${GLITCHTIP_TOKEN_DIR:-$HOME/.config/sertantai}/glitchtip-upload-token"

# Parse command line options
CLEAN_BUILD=false
RUN_CHECKS=false

while [[ $# -gt 0 ]]; do
    case $1 in
        --clean)
            CLEAN_BUILD=true
            shift
            ;;
        --check)
            RUN_CHECKS=true
            shift
            ;;
        --no-sourcemaps)
            SOURCEMAPS=false
            shift
            ;;
        --help)
            echo "Usage: $0 [options]"
            echo ""
            echo "Options:"
            echo "  --clean        Remove node_modules and reinstall before building"
            echo "  --check        Run type checking and linting before build"
            echo "  --no-sourcemaps  Don't upload the source maps (still moved out of build/)"
            echo "  --help         Show this help message"
            echo ""
            echo "Environment Variables (in frontend/.env.production):"
            echo "  PUBLIC_API_URL      - Phoenix backend URL"
            echo "  PUBLIC_HUB_URL      - The hub's sign-in URL"
            echo "  PUBLIC_HUB_API_URL  - The hub's API URL (session refresh)"
            echo "  PUBLIC_ENV          - Environment identifier"
            echo ""
            exit 0
            ;;
        *)
            echo -e "${RED}Unknown option: $1${NC}"
            echo "Use --help for usage information"
            exit 1
            ;;
    esac
done

# Navigate to project root (two levels up from scripts/deployment/)
cd "$PROJECT_ROOT"

# Checked before building, so a missing token never costs a build.
if [ "$SOURCEMAPS" = true ]; then
    [ -s "$UPLOAD_TOKEN_FILE" ] || die "No GlitchTip upload token at ${UPLOAD_TOKEN_FILE} (or pass --no-sourcemaps)"
fi

echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${BLUE}  Sertantai Enforcement - Frontend Build${NC}"
echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""

# Check if frontend directory exists
if [ ! -d "${FRONTEND_DIR}" ]; then
    echo -e "${RED}✗ Error: Frontend directory not found: ${FRONTEND_DIR}${NC}"
    echo -e "${YELLOW}  Current directory: $(pwd)${NC}"
    exit 1
fi

# Check Node.js is installed
if ! command -v node &> /dev/null; then
    echo -e "${RED}✗ Error: Node.js is not installed${NC}"
    echo -e "${YELLOW}  Please install Node.js 20+ and try again${NC}"
    exit 1
fi

# Check npm is installed
if ! command -v npm &> /dev/null; then
    echo -e "${RED}✗ Error: npm is not installed${NC}"
    echo -e "${YELLOW}  Please install npm and try again${NC}"
    exit 1
fi

# Display versions
NODE_VERSION=$(node --version)
NPM_VERSION=$(npm --version)
echo -e "${YELLOW}Node.js:${NC} ${NODE_VERSION}"
echo -e "${YELLOW}npm:${NC} ${NPM_VERSION}"
echo ""

# Change to frontend directory
cd "${FRONTEND_DIR}"

# Clean build if requested
if [ "$CLEAN_BUILD" = true ]; then
    echo -e "${BLUE}[1/5] Cleaning previous build and dependencies...${NC}"
    rm -rf node_modules build .svelte-kit
    echo -e "${GREEN}✓ Cleaned${NC}"
    echo ""
else
    echo -e "${YELLOW}[1/5] Skipping clean (use --clean to force)${NC}"
    echo ""
fi

# Install dependencies
echo -e "${BLUE}[2/5] Installing dependencies...${NC}"
npm ci --silent 2>/dev/null || npm install --silent
echo -e "${GREEN}✓ Dependencies installed${NC}"
echo ""

# Run checks if requested
if [ "$RUN_CHECKS" = true ]; then
    echo -e "${BLUE}[3/5] Running type checks and linting...${NC}"

    # Type check
    echo -e "${YELLOW}  Running svelte-check...${NC}"
    if npm run check; then
        echo -e "${GREEN}  ✓ Type checks passed${NC}"
    else
        echo -e "${RED}  ✗ Type checks failed${NC}"
        exit 1
    fi

    # Lint
    echo -e "${YELLOW}  Running eslint...${NC}"
    if npm run lint; then
        echo -e "${GREEN}  ✓ Linting passed${NC}"
    else
        echo -e "${RED}  ✗ Linting failed${NC}"
        exit 1
    fi
    echo ""
else
    echo -e "${YELLOW}[3/5] Skipping checks (use --check to enable)${NC}"
    echo ""
fi

# Check for production environment file
if [ -f ".env.production" ]; then
    echo -e "${GREEN}✓ Found .env.production${NC}"
    # Show configured URLs (without revealing secrets)
    if grep -q "PUBLIC_API_URL" .env.production; then
        API_URL=$(grep "PUBLIC_API_URL" .env.production | cut -d '=' -f2)
        echo -e "${YELLOW}  API URL:${NC} ${API_URL}"
    fi
    if grep -q "PUBLIC_HUB_URL" .env.production; then
        HUB_URL=$(grep "PUBLIC_HUB_URL" .env.production | head -1 | cut -d '=' -f2)
        echo -e "${YELLOW}  Hub URL:${NC} ${HUB_URL}"
    fi
elif [ -f ".env" ]; then
    echo -e "${YELLOW}⚠ No .env.production found, using .env${NC}"
    echo -e "${YELLOW}  Consider creating .env.production for production builds${NC}"
else
    echo -e "${YELLOW}⚠ No environment file found${NC}"
    echo -e "${YELLOW}  Build will use default/hardcoded values${NC}"
fi
echo ""

# Build for production
echo -e "${BLUE}[4/5] Building the tenant site for production...${NC}"
if ! npm run build; then
    echo ""
    echo -e "${RED}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${RED}✗ Build failed${NC}"
    echo -e "${RED}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""
    echo -e "${YELLOW}Check the output above for error details${NC}"
    exit 1
fi

echo -e "${GREEN}✓ Build complete${NC}"
echo ""

# Public pages must be prerendered .html with real content, and the SPA
# fallback must be 200.html (nginx: try_files $uri $uri.html $uri/ /200.html)
if ! npm run --silent check:prerender; then
    echo -e "${RED}✗ Prerender check failed: public pages would not be crawlable${NC}"
    exit 1
fi
echo ""

# Source maps: stamp debug IDs, then move every map out of build/ into a temp dir.
SENTRY_CLI="node_modules/.bin/sentry-cli"
[ -x "$SENTRY_CLI" ] || die "sentry-cli not found (cd frontend && npm ci)"
MAPS_DIR=$(mktemp -d)
trap 'rm -rf "$MAPS_DIR"' EXIT
"$SENTRY_CLI" sourcemaps inject build > /dev/null || die "sentry-cli sourcemaps inject failed"
MAP_COUNT=0
while IFS= read -r -d '' map; do
    mkdir -p "${MAPS_DIR}/$(dirname "$map")"
    mv "$map" "${MAPS_DIR}/${map}"
    MAP_COUNT=$((MAP_COUNT + 1))
done < <(find build -name '*.map' -print0)
[ -z "$(find build -name '*.map')" ] || die "source maps left in build/"
[ "$MAP_COUNT" -gt 0 ] || die "the build emitted no source maps (vite.config.ts build.sourcemap)"
ok "${MAP_COUNT} source maps stamped and moved out of build/"
if [ "$SOURCEMAPS" = true ]; then
    SENTRY_AUTH_TOKEN="$(tr -d '\r\n' < "$UPLOAD_TOKEN_FILE")" "$SENTRY_CLI" \
        --url "$GLITCHTIP_URL" sourcemaps upload \
        --org "$GLITCHTIP_ORG" --project "$SOURCEMAP_PROJECT" "${MAPS_DIR}/build" ||
        die "Source map upload failed (the build is done; re-run, or pass --no-sourcemaps)"
    ok "Source maps uploaded to ${SOURCEMAP_PROJECT}"
else
    warn "Source maps not uploaded: GlitchTip will show this build's frames minified"
fi
echo ""

# Verify build output
echo -e "${BLUE}[5/5] Verifying build output...${NC}"
cd ..  # Back to project root

[ -d "${BUILD_DIR}" ] || die "Build directory not found: ${BUILD_DIR}"

# Count files and calculate size
FILE_COUNT=$(find "${BUILD_DIR}" -type f | wc -l)
BUILD_SIZE=$(du -sh "${BUILD_DIR}" | cut -f1)

echo -e "${GREEN}✓ Build verified${NC}"
echo ""

# Success summary
echo -e "${GREEN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${GREEN}✓ Frontend build successful!${NC}"
echo -e "${GREEN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""
echo -e "${YELLOW}Output:${NC} ${BUILD_DIR}/"
echo -e "${YELLOW}Files:${NC} ${FILE_COUNT}"
echo -e "${YELLOW}Size:${NC} ${BUILD_SIZE}"
echo ""

# Show key files
echo -e "${BLUE}Build contents:${NC}"
ls -la "${BUILD_DIR}/" | head -10
echo ""

echo -e "${BLUE}Next steps:${NC}"
echo -e "  ${GREEN}→${NC} Deploy frontend:     ${YELLOW}./scripts/deployment/deploy-frontend.sh${NC}"
echo -e "  ${GREEN}→${NC} Preview locally:     ${YELLOW}cd frontend && npm run preview${NC}"
echo ""
