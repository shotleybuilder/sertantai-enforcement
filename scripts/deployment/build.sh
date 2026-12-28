#!/bin/bash
#
# build.sh - Build enforcement's role images and the static tenant frontend under one commit-named tag.
#
# Usage:
#   ./scripts/deployment/build.sh [--backend|--frontend] [--role tenant|admin|both]
#                                 [--no-cache] [--check] [--no-sourcemaps] [--force-unreleased]
#
#   Default: both role images and the tenant frontend, tag <YYYY-MM-DD>-<shortsha>, only
#   from a releasable HEAD (on main, clean, equal to origin/main, ci.yml green).
#
#   --backend           Build the images only.
#   --frontend          Build the static tenant frontend only (build-frontend.sh). The
#                       admin SPA is built inside the admin image (split step 8a).
#   --role ROLE         tenant, admin or both (default both). The role is fixed at
#                       compile time (ENFORCEMENT_ROLE; admin-production-split.md §4.1).
#   --no-cache          Build the images without Docker's cache.
#   --check             Run the frontend's type checks and lint first.
#   --no-sourcemaps     Don't upload the frontend's source maps (build-frontend.sh).
#   --force-unreleased  Build from any HEAD for local checks. The tag gets the suffix
#                       -unreleased, and push.sh refuses it. Its source maps aren't uploaded.
#
# Images (deploy.conf): BACKEND_IMAGE is the tenant image, ADMIN_IMAGE the admin one.
# Each carries the revision and version labels (lib.sh). Tags follow the fleet rule in
# lib.sh: never `latest`, never a hand-typed tag.
#
# Next: ./scripts/deployment/test-container.sh <tag>, then push.sh <tag>

set -euo pipefail
# shellcheck source=scripts/deployment/lib.sh
source "$(dirname "$0")/lib.sh"

usage() {
    sed -n '3,28p' "$0" | sed 's/^# \{0,1\}//'
    exit 0
}

BUILD_BACKEND=true
BUILD_FRONTEND=true
ROLE="both"
NO_CACHE=()
FRONTEND_ARGS=()
UNRELEASED=false

while [ $# -gt 0 ]; do
    case "$1" in
        -h | --help) usage ;;
        --backend) BUILD_FRONTEND=false ;;
        --frontend) BUILD_BACKEND=false ;;
        --role)
            ROLE="${2:-}"
            [ $# -gt 1 ] && shift
            ;;
        --no-cache) NO_CACHE=(--no-cache) ;;
        --check) FRONTEND_ARGS+=(--check) ;;
        --no-sourcemaps) FRONTEND_ARGS+=(--no-sourcemaps) ;;
        --force-unreleased) UNRELEASED=true ;;
        *) die "Unknown argument: $1 (tags are computed, not given; see --help)" ;;
    esac
    shift
done

case "$ROLE" in
    tenant) ROLES=(tenant) ;;
    admin) ROLES=(admin) ;;
    both) ROLES=(tenant admin) ;;
    *) die "--role must be tenant, admin or both (got '${ROLE}')" ;;
esac

cd "$PROJECT_ROOT"
[ "$BUILD_BACKEND" = true ] && require_docker

if [ "$UNRELEASED" = true ]; then
    warn "Unreleased build: for local checks only; push.sh will refuse it"
    require_no_advisories warn
    TAG=$(build_tag unreleased)
else
    require_releasable
    require_no_advisories
    TAG=$(build_tag)
fi
REVISION=$(build_revision)
VERSION=$(release_version) || exit 1

banner "Sertantai Enforcement - Build"
echo -e "${YELLOW}Tag:${NC}      ${TAG}"
echo -e "${YELLOW}Revision:${NC} ${REVISION}"
echo -e "${YELLOW}Version:${NC}  ${VERSION}"
echo ""

role_image() {
    case "$1" in
        tenant) echo "$BACKEND_IMAGE" ;;
        admin) echo "$ADMIN_IMAGE" ;;
    esac
}

build_role() {
    local role="$1" image
    image=$(role_image "$role")
    [ -f Dockerfile ] || die "Dockerfile not found in ${PROJECT_ROOT}"
    info "Building ${image}:${TAG} (ENFORCEMENT_ROLE=${role}) ..."
    if ! docker build "${NO_CACHE[@]}" \
        --build-arg "ENFORCEMENT_ROLE=${role}" \
        --label "${REVISION_LABEL}=${REVISION}" \
        --label "${VERSION_LABEL}=${VERSION}" \
        --tag "${image}:${TAG}" \
        --file Dockerfile \
        .; then
        die "Build failed: ${image}:${TAG}"
    fi
    ok "Built ${image}:${TAG} ($(docker images --format '{{.ID}} {{.Size}}' "${image}:${TAG}" | head -1))"
    echo ""
}

if [ "$BUILD_FRONTEND" = true ]; then
    # An unreleased build's maps never go to GlitchTip (the hub's rule).
    if [ "$UNRELEASED" = true ] && [[ " ${FRONTEND_ARGS[*]-} " != *" --no-sourcemaps "* ]]; then
        FRONTEND_ARGS+=(--no-sourcemaps)
    fi
    ./scripts/deployment/build-frontend.sh "${FRONTEND_ARGS[@]}" || die "Frontend build failed"
    echo ""
fi

if [ "$BUILD_BACKEND" = true ]; then
    for role in "${ROLES[@]}"; do build_role "$role"; done
fi

ok "Build complete: ${TAG}"
[ "$BUILD_BACKEND" = true ] && echo -e "${BLUE}Next:${NC} ./scripts/deployment/test-container.sh ${TAG}"
[ "$UNRELEASED" = false ] && [ "$BUILD_BACKEND" = true ] &&
    echo -e "${BLUE}Then:${NC} GHCR_TOKEN=\$(gh auth token) ./scripts/deployment/push.sh ${TAG}"
exit 0
