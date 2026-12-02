#!/bin/bash
#
# deploy-dev.sh - Put an enforcement tag on the dev stack's enforcement containers, before prod.
#
# Dev goes first: a tag reaches prod only after dev has run it (deploy-prod.sh --pin
# refuses a tag the dev containers aren't on). Adapted from compliance's deploy-dev.sh
# (split step 8b, admin-production-split.md §6 row 8).
#
# The shared dev stack is sertantai-stack's docker/docker-compose.dev.yml (project
# sertantai-dev), profile "enforcement": the services enforcement-tenant and
# enforcement-admin (containers in deploy.conf: DEV_BACKEND_CTR, DEV_ADMIN_CTR). Their
# pin and dev secrets are in docker/.env.dev (gitignored, mode 600). This sets only
# SERTANTAI_ENFORCEMENT_VERSION there (backup first, key names compared) and recreates
# only the two enforcement services (--no-deps): never auth, Electric or Postgres.
#
# The data is enforcement's own dev DB, sertantai_enforcement_dev on
# sertantai_enforcement_postgres (:5434), shared with from-source dev. The images don't
# migrate on start, so after the pin this runs /app/bin/migrate (workbench, then public)
# in a one-off admin container. That writes to the dev DB, so the whole DB is dumped
# first (mode 600). Every run is Jason's go.
#
# Usage: ./scripts/deployment/deploy-dev.sh <tag>
#        ./scripts/deployment/deploy-dev.sh --check     # read-only: what dev runs now
#
# If either container isn't healthy within 3 min, the previous pin is restored, both
# are brought back up on it, and the script exits 1 ("ROLLED BACK"). Migrations aren't
# rolled back: restore the dump if a tag's migration has to be undone.

set -euo pipefail
# shellcheck source=scripts/deployment/lib.sh
source "$(dirname "$0")/lib.sh"

STACK_DIR="${SERTANTAI_STACK_DIR:-$HOME/Desktop/sertantai-stack}"
ENV_FILE="$STACK_DIR/docker/.env.dev"
# Profile "enforcement", no restart policy: the services share :4002 with from-source
# dev (sert-enf-start), so a bare `up -d` never starts them.
COMPOSE=(docker compose -p sertantai-dev -f "$STACK_DIR/docker/docker-compose.dev.yml" --env-file "$ENV_FILE"
    --profile enforcement)
BACKUPS="${XDG_STATE_HOME:-$HOME/.local/state}/sertantai-enforcement/dev-backups"
KEY=SERTANTAI_ENFORCEMENT_VERSION
PG_CTR=sertantai_enforcement_postgres
DB=sertantai_enforcement_dev
TENANT_PORT=4002
ADMIN_PORT=4012
# container:service:port:image
TARGETS=("${DEV_BACKEND_CTR}:enforcement-tenant:${TENANT_PORT}:${BACKEND_IMAGE}"
    "${DEV_ADMIN_CTR}:enforcement-admin:${ADMIN_PORT}:${ADMIN_IMAGE}")

ctr_of() { echo "${1%%:*}"; }
svc_of() { local r=${1#*:}; echo "${r%%:*}"; }
port_of() { local r=${1#*:*:}; echo "${r%%:*}"; }
img_of() { echo "${1#*:*:*:}"; }

wait_healthy() { # 3 min for both
    local t all
    for _ in $(seq 1 60); do
        all=1
        for t in "${TARGETS[@]}"; do
            [ "$(dev_health "$(ctr_of "$t")")" = healthy ] || all=0
        done
        [ $all = 1 ] && return 0
        sleep 3
    done
    return 1
}

# Read-only checks against the running dev containers.
smoke() {
    local tag="$1" code live label
    code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "http://localhost:${TENANT_PORT}/health")
    [ "$code" = 200 ] || { warn "tenant /health answered ${code}"; return 1; }
    live=$(curl -s --max-time 5 "http://localhost:${TENANT_PORT}/health" | sed -nE 's/.*"version":"([^"]+)".*/\1/p')
    label=$(docker image inspect --format "{{index .Config.Labels \"${VERSION_LABEL}\"}}" "${BACKEND_IMAGE}:${tag}")
    [ "$live" = "$label" ] || { warn "tenant /health version ${live}, image label ${label}"; return 1; }
    ok "tenant /health ${live}, matches the image label"
    code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "http://localhost:${TENANT_PORT}/api/session")
    [ "$code" = 401 ] || { warn "the tenant API without a token answered ${code}, not 401"; return 1; }
    ok "the tenant API refuses a request with no token (401)"
    code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "http://localhost:${ADMIN_PORT}/api/admin/releases")
    [ "$code" = 403 ] || { warn "the admin API without the gate's headers answered ${code}, not 403"; return 1; }
    ok "the admin API refuses a request without the gate's headers (403)"
}

if [ "${1:-}" = "--check" ]; then
    for t in "${TARGETS[@]}"; do
        echo "$(ctr_of "$t"): $(dev_image "$(ctr_of "$t")") ($(dev_health "$(ctr_of "$t")"))"
    done
    if [ -f "$ENV_FILE" ]; then
        echo "pinned: $(sed -n "s/^${KEY}=//p" "$ENV_FILE" 2> /dev/null | tail -1)"
    else
        echo "pinned: (no $ENV_FILE)"
    fi
    if [ -f "$ENV_FILE" ] && "${COMPOSE[@]}" config --services 2> /dev/null | grep -qx enforcement-tenant; then
        echo "the dev stack has the enforcement services"
    else
        echo "the dev stack has no enforcement services yet (sertantai-stack docker/docker-compose.dev.yml)"
    fi
    exit 0
fi

# -- Checks (no writes) --------------------------------------------------------
TAG="${1:-}"
[ -n "$TAG" ] || die "usage: deploy-dev.sh <tag> | --check"
[ "$TAG" = latest ] && die "Refusing 'latest': dev runs a commit-named tag, as prod does"
case "$TAG" in *-unreleased) die "Refusing '$TAG': an unreleased build never goes to dev or prod (test it with test-container.sh)" ;; esac
[[ "$TAG" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9a-f]{7,}$ ]] || die "Tag '$TAG' doesn't match <YYYY-MM-DD>-<shortsha>"
[ -n "$DEV_BACKEND_CTR" ] && [ -n "$DEV_ADMIN_CTR" ] || die "deploy.conf needs DEV_BACKEND_CTR and DEV_ADMIN_CTR"
require_docker
[ -f "$ENV_FILE" ] || die "No $ENV_FILE (sertantai-stack's docker/.env.dev.example, mode 600)"
[ "$(stat -c %a "$ENV_FILE")" = 600 ] || die "$ENV_FILE is mode $(stat -c %a "$ENV_FILE"), not 600"
for t in "${TARGETS[@]}"; do
    "${COMPOSE[@]}" config --services 2> /dev/null | grep -qx "$(svc_of "$t")" ||
        die "the dev stack has no $(svc_of "$t") service yet (sertantai-stack docker/docker-compose.dev.yml; the stack brief from session 2026-12-01-admin-split-deploy-tooling)"
done
[ "$(dev_health "$PG_CTR")" = healthy ] || [ "$(dev_health "$PG_CTR")" = running ] ||
    die "${PG_CTR} isn't running: ./scripts/development/sert-enf-start (or docker compose -f docker-compose.dev.yml up -d postgres electric)"
for t in "${TARGETS[@]}"; do
    docker image inspect "$(img_of "$t"):${TAG}" > /dev/null 2>&1 || docker pull -q "$(img_of "$t"):${TAG}" > /dev/null 2>&1 ||
        die "$(img_of "$t"):${TAG} is neither local nor pullable (build.sh first)"
done
for t in "${TARGETS[@]}"; do
    if [ "$(dev_health "$(ctr_of "$t")")" != healthy ] && [ -n "$(ss -ltnH "sport = :$(port_of "$t")" 2> /dev/null)" ]; then
        die ":$(port_of "$t") is in use but $(ctr_of "$t") isn't running: enforcement from source? Stop its Phoenix first (keep Postgres and Electric up)"
    fi
done

# -- Backups -------------------------------------------------------------------
umask 077
mkdir -p "$BACKUPS"
stamp=$(date +%F-%H%M%S)
dump="$BACKUPS/${DB}-$stamp.dump"
docker exec "$PG_CTR" pg_dump -U postgres -Fc "$DB" > "$dump" || { rm -f "$dump"; die "dev DB dump failed"; }
entries=$(docker exec -i "$PG_CTR" pg_restore --list < "$dump" | grep -vc '^;' || true)
[ "${entries:-0}" -gt 0 ] || die "pg_restore --list read no entries from $dump"
ok "${DB} dumped to $dump (${entries} entries)"
env_bak="$BACKUPS/env.dev-$stamp"
cp -p "$ENV_FILE" "$env_bak"
prev=$(sed -n "s/^${KEY}=//p" "$ENV_FILE" | tail -1)

restore_env() { cp -p "$env_bak" "$ENV_FILE"; }

# -- Pin (one key) -------------------------------------------------------------
if grep -q "^${KEY}=" "$ENV_FILE"; then
    sed -i "s/^${KEY}=.*/${KEY}=${TAG}/" "$ENV_FILE"
else
    printf '%s=%s\n' "$KEY" "$TAG" >> "$ENV_FILE"
fi
changed=$({ diff "$env_bak" "$ENV_FILE" || true; } |
    sed -n 's/^[<>] \([A-Za-z_][A-Za-z0-9_]*\)=.*/\1/p' | sort -u | tr '\n' ' ')
if [ -n "$changed" ] && [ "$changed" != "${KEY} " ]; then
    restore_env
    die "unexpected keys changed (${changed}); .env.dev restored"
fi
images=$("${COMPOSE[@]}" config --images 2> /dev/null || true)
for t in "${TARGETS[@]}"; do
    grep -qx "$(img_of "$t"):${TAG}" <<< "$images" || { restore_env; die "compose doesn't resolve $(img_of "$t"):${TAG}; .env.dev restored"; }
done
ok "${KEY} ${prev:-unset} -> ${TAG} in .env.dev (backup $env_bak)"

# -- Migrate (both passes; the dev DB was dumped above) --------------------------
info "== migrate on ${TAG} (one-off enforcement-admin container)"
"${COMPOSE[@]}" run --rm --no-deps enforcement-admin /app/bin/migrate ||
    { restore_env; die "migrate failed on ${TAG}; .env.dev restored. The dump is $dump"; }

# -- Up (enforcement's two containers only) ---------------------------------------
services=()
for t in "${TARGETS[@]}"; do services+=("$(svc_of "$t")"); done
info "== up -d --no-deps ${services[*]} on ${TAG}"
"${COMPOSE[@]}" up -d --no-deps "${services[@]}"

if ! wait_healthy; then
    warn "not healthy after 3 min on ${TAG}; rolling back to ${prev:-nothing}"
    [ -n "$prev" ] || die "no previous pin to roll back to; dev is down on ${TAG}"
    restore_env
    "${COMPOSE[@]}" up -d --no-deps "${services[@]}"
    wait_healthy || die "ROLLBACK to ${prev} not healthy either; check docker logs"
    die "ROLLED BACK to ${prev}: ${TAG} did not come up healthy (migrations stay applied; the dump is $dump)"
fi
for t in "${TARGETS[@]}"; do ok "$(ctr_of "$t") healthy on $(dev_image "$(ctr_of "$t")")"; done

# -- Smoke ---------------------------------------------------------------------
smoke "$TAG" || die "dev smoke failed on ${TAG} (containers left up; roll back with deploy-dev.sh ${prev:-<previous tag>})"
ok "dev on ${TAG}. Test it in dev; then push.sh ${TAG} and the prod stages"
