#!/bin/bash
#
# push.sh - Push enforcement's role images to GHCR under one commit-named tag.
#
# Usage:
#   GHCR_TOKEN=$(gh auth token) ./scripts/deployment/push.sh <tag> [--role tenant|admin|both]
#
#   <tag> is required: <YYYY-MM-DD>-<shortsha> as built by build.sh. Refuses
#   `latest`, any -unreleased tag, and an image whose revision or version label
#   doesn't match. GHCR_TOKEN needs write:packages and is never printed.
#   --role picks the images (default both: deploy.conf's BACKEND_IMAGE, the
#   tenant image, and ADMIN_IMAGE).
#
# Next: the deploy (deploy-prod.sh; each prod write is Jason's go).

set -euo pipefail
# shellcheck source=scripts/deployment/lib.sh
source "$(dirname "$0")/lib.sh"

usage() {
    sed -n '3,14p' "$0" | sed 's/^# \{0,1\}//'
    exit 0
}

TAG=""
ROLE="both"

while [ $# -gt 0 ]; do
    case "$1" in
        -h | --help) usage ;;
        --role)
            ROLE="${2:-}"
            [ $# -gt 1 ] && shift
            ;;
        -*) die "Unknown option: $1" ;;
        *)
            [ -z "$TAG" ] || die "Only one tag, please"
            TAG="$1"
            ;;
    esac
    shift
done

case "$ROLE" in
    tenant) IMAGES=("$BACKEND_IMAGE") ;;
    admin) IMAGES=("$ADMIN_IMAGE") ;;
    both) IMAGES=("$BACKEND_IMAGE" "$ADMIN_IMAGE") ;;
    *) die "--role must be tenant, admin or both (got '${ROLE}')" ;;
esac

require_pushable_tag "$TAG"
require_docker

for image in "${IMAGES[@]}"; do
    require_label_matches_tag "$image" "$TAG"
    require_version_label "$image" "$TAG"
done

banner "Sertantai Enforcement - Push to GHCR"
echo -e "${YELLOW}Tag:${NC} ${TAG}"
echo ""

[ -n "${GHCR_TOKEN:-}" ] || die "GHCR_TOKEN is not set. Run: GHCR_TOKEN=\$(gh auth token) $0 ${TAG}"
GHCR_USER="${GHCR_USER:-shotleybuilder}"

# A private docker config dir keeps the token out of the desktop credential store
# and is removed on exit.
DOCKER_CFG=$(mktemp -d)
chmod 700 "$DOCKER_CFG"
trap 'rm -rf "$DOCKER_CFG"' EXIT

info "Logging in to ghcr.io as ${GHCR_USER}..."
if ! printf '%s' "$GHCR_TOKEN" | docker --config "$DOCKER_CFG" login ghcr.io \
    -u "$GHCR_USER" --password-stdin > /dev/null 2> "$DOCKER_CFG/login.err"; then
    die "GHCR login failed: $(grep -vi 'token' "$DOCKER_CFG/login.err" | tail -3)"
fi
ok "Logged in to GHCR"
echo ""

for image in "${IMAGES[@]}"; do
    info "Pushing ${image}:${TAG}..."
    if ! docker --config "$DOCKER_CFG" push "${image}:${TAG}"; then
        die "Push failed: ${image}:${TAG}"
    fi
    ok "Pushed ${image}:${TAG}"
    echo ""
done

ok "Push complete: ${TAG}"
echo -e "${BLUE}Next (Jason's go per prod step):${NC} ./scripts/deployment/deploy-prod.sh"
