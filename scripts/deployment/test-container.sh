#!/bin/bash
#
# test-container.sh - Smoke-test the built role images in isolation, before a push.
#
# Usage:
#   ./scripts/deployment/test-container.sh <tag> [--role tenant|admin|both] [--keep]
#
#   <tag> is a build.sh tag (an -unreleased one is fine). For each role image it checks:
#     - the revision label matches the tag's commit, and the version label is this
#       commit's release version (lib.sh);
#     - it boots with SENTRY_DSN="" (as compose passes it) and the CMD unsets it;
#     - /health reports the database connected;
#     - the tenant image has no admin routes (/api/admin/releases is 404);
#     - the admin image's gate (split step 8a): /api/admin/releases is 403 without
#       nginx's headers, with a forged token or a login off the allowlist, and 200
#       with the token and an allowed login; /admin/releases serves the admin SPA.
#   The admin image first runs bin/migrate on a fresh database (both passes).
#
#   --keep  Leave the containers and network up for a look; the script prints the
#           command that removes them.
#
# Isolation (2026-12-01, Finding 1 of session devkit-deploy-errors): everything runs on
# its own --internal Docker network (no outbound access, so no scrape reaches a
# regulator and no report reaches GlitchTip), with a throwaway Postgres whose data is
# tmpfs. It never uses a compose file, the dev stack's containers or any named volume.

set -euo pipefail
# shellcheck source=scripts/deployment/lib.sh
source "$(dirname "$0")/lib.sh"

usage() {
    sed -n '3,25p' "$0" | sed 's/^# \{0,1\}//'
    exit 0
}

TAG=""
ROLE="both"
KEEP=false

while [ $# -gt 0 ]; do
    case "$1" in
        -h | --help) usage ;;
        --role)
            ROLE="${2:-}"
            [ $# -gt 1 ] && shift
            ;;
        --keep) KEEP=true ;;
        -*) die "Unknown option: $1" ;;
        *)
            [ -z "$TAG" ] || die "Only one tag, please"
            TAG="$1"
            ;;
    esac
    shift
done

[ -n "$TAG" ] || die "A tag is required (from build.sh), e.g. $(build_tag unreleased)"
case "$ROLE" in
    tenant) ROLES=(tenant) ;;
    admin) ROLES=(admin) ;;
    both) ROLES=(admin tenant) ;; # admin first: it migrates the fresh database
    *) die "--role must be tenant, admin or both (got '${ROLE}')" ;;
esac

require_docker

RUN_ID="sert-enf-smoke-$$"
# The admin gate's values for this run only (never a real secret)
PROXY_TOKEN="smoke-$(head -c 32 /dev/urandom | base64 | tr -d '\n/+=')"
GATE_LOGIN="smoke-admin"
NET="$RUN_ID"
DB_CTR="${RUN_ID}-db"
DB_URL="ecto://postgres:smoke@${DB_CTR}/sertantai_enforcement_smoke"
PG_IMAGE="postgres:16"
FAILED=0

cleanup() {
    if [ "$KEEP" = true ]; then
        warn "Kept: docker rm -f \$(docker ps -aq --filter name=${RUN_ID}); docker network rm ${NET}"
        return
    fi
    docker ps -aq --filter "name=${RUN_ID}" | xargs -r docker rm -f > /dev/null 2>&1 || true
    docker network rm "$NET" > /dev/null 2>&1 || true
}
trap cleanup EXIT

pass() { ok "$1"; }
fail() {
    echo -e "${RED}✗ $1${NC}${2:+ ($2)}"
    FAILED=$((FAILED + 1))
}

role_image() {
    case "$1" in
        tenant) echo "$BACKEND_IMAGE" ;;
        admin) echo "$ADMIN_IMAGE" ;;
    esac
}

# The env a prod container needs to boot (config/runtime.exs). Dummy values: the
# network is internal, so nothing outside is reached.
app_env() {
    local role="$1"
    echo "-e DATABASE_URL=${DB_URL} -e SECRET_KEY_BASE=$(head -c 48 /dev/urandom | base64 | tr -d '\n/+=')$(head -c 48 /dev/urandom | base64 | tr -d '\n/+=')"
    echo "-e PHX_HOST=localhost -e PORT=4002 -e SENTRY_DSN="
    # No ENFORCEMENT_ROLE: the image must carry its own, as in prod (#46).
    echo "-e SERTANTAI_AUTH_URL=http://auth.invalid"
    echo "-e AI_ENRICHMENT_PROVIDER=mock"
    [ "$role" = admin ] && echo "-e ADMIN_PROXY_TOKEN=${PROXY_TOKEN} -e ADMIN_GITHUB_LOGINS=${GATE_LOGIN}"
    return 0
}

banner "Sertantai Enforcement - Image Smoke Test"
echo -e "${YELLOW}Tag:${NC}   ${TAG}"
echo -e "${YELLOW}Roles:${NC} ${ROLES[*]}"
echo ""

# -- Labels ------------------------------------------------------------------------
want_version=$(release_version) || exit 1
tag_sha="${TAG%-unreleased}"
tag_sha="${tag_sha##*-}"
for role in "${ROLES[@]}"; do
    image=$(role_image "$role")
    docker image inspect "${image}:${TAG}" > /dev/null 2>&1 || die "Image not found locally: ${image}:${TAG} (build.sh first)"
    rev=$(docker image inspect --format "{{ index .Config.Labels \"${REVISION_LABEL}\" }}" "${image}:${TAG}")
    ver=$(docker image inspect --format "{{ index .Config.Labels \"${VERSION_LABEL}\" }}" "${image}:${TAG}")
    case "$rev" in
        "${tag_sha}"*) pass "${role}: revision label ${rev:0:12} matches the tag" ;;
        *) fail "${role}: revision label '${rev:-none}' doesn't match the tag's ${tag_sha}" ;;
    esac
    [ "$ver" = "$want_version" ] && pass "${role}: version label ${ver}" ||
        fail "${role}: version label '${ver:-none}', this commit is ${want_version}"
    docker image inspect --format '{{ range .Config.Env }}{{ println . }}{{ end }}' "${image}:${TAG}" |
        grep -qx "ENFORCEMENT_ROLE=${role}" && pass "${role}: the image carries ENFORCEMENT_ROLE=${role}" ||
        fail "${role}: the image doesn't carry ENFORCEMENT_ROLE=${role} (#46)"
done
echo ""

# -- An isolated network and a throwaway database ---------------------------------
info "Starting a throwaway Postgres on an internal network (${NET}) ..."
docker network create --internal "$NET" > /dev/null
docker run -d --name "$DB_CTR" --network "$NET" --tmpfs /var/lib/postgresql/data \
    -e POSTGRES_PASSWORD=smoke -e POSTGRES_DB=sertantai_enforcement_smoke "$PG_IMAGE" > /dev/null
for _ in $(seq 1 30); do
    docker exec "$DB_CTR" pg_isready -U postgres -d sertantai_enforcement_smoke > /dev/null 2>&1 && break
    sleep 1
done
docker exec "$DB_CTR" pg_isready -U postgres -d sertantai_enforcement_smoke > /dev/null 2>&1 ||
    die "The throwaway Postgres didn't start"
pass "Throwaway Postgres ready (tmpfs, no volume)"
echo ""

# -- Each role -----------------------------------------------------------------------
status_of() {
    local ctr="$1"
    shift
    docker exec "$ctr" curl -s -o /dev/null -w '%{http_code}' "$@" || true
}

health_of() {
    docker exec "$1" curl -fsS http://localhost:4002/health 2> /dev/null || true
}

for role in "${ROLES[@]}"; do
    image=$(role_image "$role")
    ctr="${RUN_ID}-${role}"
    env_flags=$(app_env "$role")

    if [ "$role" = admin ]; then
        info "admin: bin/migrate on the fresh database ..."
        log=$(mktemp)
        # shellcheck disable=SC2086
        if docker run --rm --network "$NET" $env_flags "${image}:${TAG}" /app/bin/migrate > "$log" 2>&1; then
            pass "admin: migrations ran ($(grep -c 'migration(s)' "$log") passes)"
        else
            fail "admin: bin/migrate failed" "$(tail -3 "$log" | tr '\n' ' ')"
        fi
        rm -f "$log"
    fi

    info "${role}: starting ${image}:${TAG} ..."
    # shellcheck disable=SC2086
    docker run -d --name "$ctr" --network "$NET" $env_flags "${image}:${TAG}" > /dev/null

    health=""
    for _ in $(seq 1 60); do
        health=$(health_of "$ctr")
        [ -n "$health" ] && break
        [ "$(docker inspect --format '{{.State.Running}}' "$ctr" 2> /dev/null)" = true ] || break
        sleep 1
    done
    if [[ "$health" == *'"database":"connected"'* ]]; then
        pass "${role}: /health ok, database connected"
    else
        fail "${role}: /health" "${health:-no answer; last log: $(docker logs --tail 3 "$ctr" 2>&1 | tr '\n' ' ')}"
    fi

    if docker exec "$ctr" sh -c 'tr "\0" "\n" < /proc/1/environ | grep -q "^SENTRY_DSN="'; then
        fail "${role}: an empty SENTRY_DSN reached the app (the CMD should unset it)"
    else
        pass "${role}: the empty SENTRY_DSN was unset"
    fi

    if [ "$role" = admin ]; then
        api=http://localhost:4002/api/admin/releases
        code=$(status_of "$ctr" "$api")
        [ "$code" = 403 ] && pass "admin: no gate headers, 403" || fail "admin: no gate headers gave ${code}, want 403"
        code=$(status_of "$ctr" -H "X-Admin-Proxy-Token: forged" -H "X-Auth-Request-User: ${GATE_LOGIN}" "$api")
        [ "$code" = 403 ] && pass "admin: a forged proxy token, 403" || fail "admin: a forged proxy token gave ${code}, want 403"
        code=$(status_of "$ctr" -H "X-Admin-Proxy-Token: ${PROXY_TOKEN}" -H "X-Auth-Request-User: intruder" "$api")
        [ "$code" = 403 ] && pass "admin: a login off the allowlist, 403" || fail "admin: a login off the allowlist gave ${code}, want 403"
        code=$(status_of "$ctr" -H "X-Admin-Proxy-Token: ${PROXY_TOKEN}" -H "X-Auth-Request-User: ${GATE_LOGIN}" "$api")
        [ "$code" = 200 ] && pass "admin: the token and an allowed login, 200" || fail "admin: the gate's headers gave ${code}, want 200"
        page=$(docker exec "$ctr" curl -s http://localhost:4002/admin/releases || true)
        [[ "$page" == *"<html"* && "$page" == *"/_app/"* ]] && pass "admin: /admin/releases serves the admin SPA" ||
            fail "admin: /admin/releases didn't serve the admin SPA"
        docker exec "$ctr" pdftotext -v > /dev/null 2>&1 && pass "admin: pdftotext runs (the CAA scraper)" ||
            fail "admin: pdftotext is missing (poppler-utils; the CAA scraper needs it)"
        loc=$(docker exec "$ctr" curl -s -o /dev/null -w '%{http_code} %{redirect_url}' http://localhost:4002/ || true)
        [[ "$loc" == "302 "*"/admin/releases" ]] && pass "admin: / redirects to /admin/releases" ||
            fail "admin: / gave '${loc}', want a 302 to /admin/releases (#45)"
    fi

    if [ "$role" = tenant ]; then
        code=$(docker exec "$ctr" curl -s -o /dev/null -w '%{http_code}' http://localhost:4002/api/admin/releases || true)
        [ "$code" = 404 ] && pass "tenant: no admin routes (/api/admin/releases is 404)" ||
            fail "tenant: /api/admin/releases gave ${code}, want 404"
    fi
    echo ""
done

if [ "$FAILED" -eq 0 ]; then
    ok "Smoke test passed: ${TAG}"
    [[ "$TAG" == *-unreleased ]] || echo -e "${BLUE}Next:${NC} GHCR_TOKEN=\$(gh auth token) ./scripts/deployment/push.sh ${TAG}"
else
    die "${FAILED} check(s) failed"
fi
