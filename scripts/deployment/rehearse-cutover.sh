#!/usr/bin/env bash
#
# rehearse-cutover.sh - rehearse the 8d prod cutover against a throwaway Postgres,
# on this machine, before any prod run (session 2026-12-06-cutover-fixes).
#
# Usage:
#   ./scripts/deployment/rehearse-cutover.sh <tag> [--keep]
#
# Steps, each a pass or a fail:
#   1. stop the dev enforcement containers; scripts/maintenance/prod-copy/dump.sh;
#      start them again (they're restarted on any exit);
#   2. a throwaway Postgres (tmpfs, --internal network) with the two roles
#      (schema-move/01-roles.sql); prod-copy/restore.sh and its post-checks;
#   3. bin/migrate (both passes "already up"); the admin and tenant images booted as
#      prod boots them: each role's own DB user, the gate's env, NO ENFORCEMENT_ROLE
#      (the image carries it, #46);
#   4. through the gate's headers: GET / redirects to /admin/releases (#45); a full
#      draft (items = every row of the six tables); every check passes; approve;
#      Publish (the admin's Oban job) reaches "published";
#   5. public's live row counts equal workbench's, read as enforcement_tenant; the
#      admin logged no JWKS fetch and no Logger :backends warning.
#
# Writes only the throwaway Postgres and a temp dir; --keep leaves them for a look.

set -euo pipefail
# shellcheck source=scripts/deployment/lib.sh
source "$(dirname "$0")/lib.sh"

TAG="${1:-}"
[ -n "$TAG" ] && [ "$TAG" != --help ] || { sed -n '3,22p' "$0" | sed 's/^# \{0,1\}//'; exit 0; }
KEEP=false
[ "${2:-}" = --keep ] && KEEP=true

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
RUN_ID="sert-enf-rehearse-$$"
NET="$RUN_ID"
DB_CTR="${RUN_ID}-db"
DB="sertantai_enforcement_prod"
OUT="$(mktemp -d)"
PROXY_TOKEN="rehearse-$(head -c 32 /dev/urandom | base64 | tr -d '\n/+=')"
GATE_LOGIN="rehearse-admin"
ADMIN_PW="admin-$$"
TENANT_PW="tenant-$$"
FAILED=0
DEV_STOPPED=false

pass() { echo -e "${GREEN}✓${NC} $*"; }
fail() {
    echo -e "${RED}✗${NC} $1${2:+: $2}"
    FAILED=$((FAILED + 1))
}

cleanup() {
    if [ "$DEV_STOPPED" = true ]; then
        docker start "$DEV_BACKEND_CTR" "$DEV_ADMIN_CTR" > /dev/null 2>&1 || true
    fi
    if [ "$KEEP" = true ]; then
        echo "Kept: network ${NET}, containers ${RUN_ID}-*, files ${OUT}"
        return
    fi
    docker rm -f "${RUN_ID}-admin" "${RUN_ID}-tenant" "$DB_CTR" > /dev/null 2>&1 || true
    docker network rm "$NET" > /dev/null 2>&1 || true
    rm -rf "$OUT"
}
trap cleanup EXIT

for image in "$BACKEND_IMAGE" "$ADMIN_IMAGE"; do
    docker image inspect "${image}:${TAG}" > /dev/null 2>&1 || die "Image not found locally: ${image}:${TAG}"
done

# -- 1. The dev dump ------------------------------------------------------------------
info "1. Dumping dev (its enforcement containers stopped meanwhile) ..."
DEV_STOPPED=true
docker stop "$DEV_ADMIN_CTR" "$DEV_BACKEND_CTR" > /dev/null
"${ROOT}/scripts/maintenance/prod-copy/dump.sh" "$OUT"
docker start "$DEV_BACKEND_CTR" "$DEV_ADMIN_CTR" > /dev/null
DEV_STOPPED=false
pass "dev dumped; dev containers started again"

# -- 2. A throwaway Postgres, the roles, the restore -----------------------------------
info "2. Throwaway Postgres, roles, restore ..."
docker network create --internal "$NET" > /dev/null
docker run -d --name "$DB_CTR" --network "$NET" --tmpfs /var/lib/postgresql/data \
    -e POSTGRES_PASSWORD=rehearse postgres:16 > /dev/null
for _ in $(seq 1 30); do
    docker exec "$DB_CTR" pg_isready -U postgres > /dev/null 2>&1 && break
    sleep 1
done
sleep 2
docker exec -i "$DB_CTR" psql -U postgres -q -v admin_pw="$ADMIN_PW" -v tenant_pw="$TENANT_PW" \
    < "${ROOT}/scripts/maintenance/schema-move/01-roles.sql" > /dev/null
docker exec "$DB_CTR" psql -U postgres -qc "CREATE DATABASE ${DB}" < /dev/null
if "${ROOT}/scripts/maintenance/prod-copy/restore.sh" "$OUT" "$DB_CTR" "$DB"; then
    pass "restore.sh and its post-checks"
else
    die "restore.sh failed"
fi

# -- 3. Migrate and boot, as prod does -------------------------------------------------
secret() { head -c 64 /dev/urandom | base64 | tr -d '\n/+='; }
common="-e PHX_HOST=localhost -e PORT=4002 -e SENTRY_DSN= -e AI_ENRICHMENT_PROVIDER=mock -e SERTANTAI_AUTH_URL=http://auth.invalid"
admin_env="${common} -e DATABASE_URL=ecto://enforcement_admin:${ADMIN_PW}@${DB_CTR}/${DB} -e SECRET_KEY_BASE=$(secret)$(secret)"
admin_env="${admin_env} -e ADMIN_PROXY_TOKEN=${PROXY_TOKEN} -e ADMIN_GITHUB_LOGINS=${GATE_LOGIN}"
tenant_env="${common} -e DATABASE_URL=ecto://enforcement_tenant:${TENANT_PW}@${DB_CTR}/${DB} -e SECRET_KEY_BASE=$(secret)$(secret)"

info "3. bin/migrate and both images ..."
# shellcheck disable=SC2086
mig=$(docker run --rm --network "$NET" $admin_env "${ADMIN_IMAGE}:${TAG}" /app/bin/migrate 2>&1 || true)
[ "$(grep -c 'ran 0 migration(s)' <<< "$mig")" = 2 ] && pass "migrate: both passes already up" ||
    fail "migrate" "$(tail -3 <<< "$mig" | tr '\n' ' ')"

# shellcheck disable=SC2086
docker run -d --name "${RUN_ID}-admin" --network "$NET" $admin_env "${ADMIN_IMAGE}:${TAG}" > /dev/null
# shellcheck disable=SC2086
docker run -d --name "${RUN_ID}-tenant" --network "$NET" $tenant_env "${BACKEND_IMAGE}:${TAG}" > /dev/null
for role in admin tenant; do
    health=""
    for _ in $(seq 1 60); do
        health=$(docker exec "${RUN_ID}-${role}" curl -fsS http://localhost:4002/health 2> /dev/null || true)
        [ -n "$health" ] && break
        sleep 1
    done
    [[ "$health" == *'"database":"connected"'* ]] && pass "${role}: healthy, database connected" ||
        fail "${role}: /health" "${health:-$(docker logs --tail 3 "${RUN_ID}-${role}" 2>&1 | tr '\n' ' ')}"
done

# -- 4. The release, through the gate --------------------------------------------------
gate() {
    docker exec "${RUN_ID}-admin" curl -s -H "X-Admin-Proxy-Token: ${PROXY_TOKEN}" \
        -H "X-Auth-Request-User: ${GATE_LOGIN}" -H "Content-Type: application/json" "$@"
}
field() { python3 -c "import json,sys; d=json.load(sys.stdin)['data']; print(eval(sys.argv[1]))" "$1"; }

info "4. The first release ..."
loc=$(gate -o /dev/null -w '%{http_code} %{redirect_url}' http://localhost:4002/)
[[ "$loc" == "302 "*"/admin/releases" ]] && pass "GET / redirects to /admin/releases" || fail "GET /" "$loc"

draft=$(gate -X POST http://localhost:4002/api/admin/releases)
id=$(field "d['id']" <<< "$draft" 2> /dev/null || true)
[ -n "$id" ] || die "draft failed: ${draft:0:300}"
items=$(field "sum(v.get('upsert',0)+v.get('delete',0) for v in d['counts'].values()) if isinstance(d['counts'],dict) else d['counts']" <<< "$draft" 2> /dev/null || echo "?")
rows=$(docker exec "$DB_CTR" psql -U postgres -d "$DB" -At -c \
    "SELECT (SELECT count(*) FROM workbench.agencies)+(SELECT count(*) FROM workbench.offenders)+(SELECT count(*) FROM workbench.legislation)+(SELECT count(*) FROM workbench.cases)+(SELECT count(*) FROM workbench.notices)+(SELECT count(*) FROM workbench.offences)" < /dev/null)
[ "$items" = "$rows" ] && pass "a full draft: ${items} items = the six tables' rows" ||
    fail "draft items ${items}, the six tables hold ${rows} (counts: $(field "d['counts']" <<< "$draft"))"

checked=$(gate -X POST "http://localhost:4002/api/admin/releases/${id}/checks")
results=$(field "{k: v['result'] for k, v in d['check_results'].items()}" <<< "$checked" 2> /dev/null || echo "${checked:0:300}")
not_pass=$(field "[k for k, v in d['check_results'].items() if v['result'] != 'pass']" <<< "$checked" 2> /dev/null || echo "?")
[ "$not_pass" = "[]" ] && pass "every check passes" || fail "checks" "$results"

status=$(field "d['status']" <<< "$checked" 2> /dev/null || echo "?")
if [ "$status" != published ] && [ "$status" != publishing ] && [ "$status" != approved ]; then
    approved=$(gate -X POST "http://localhost:4002/api/admin/releases/${id}/approve")
    status=$(field "d['status']" <<< "$approved" 2> /dev/null || echo "${approved:0:200}")
fi
for _ in $(seq 1 300); do
    [ "$status" = published ] && break
    [ "$status" = failed ] && break
    sleep 2
    status=$(gate "http://localhost:4002/api/admin/releases/${id}" | field "d['status']" 2> /dev/null || echo "?")
done
[ "$status" = published ] && pass "Publish: published" || fail "Publish" "status ${status}"

# -- 5. Parity, and the logs ----------------------------------------------------------
info "5. public against workbench ..."
for t in agencies offenders legislation cases notices offences; do
    want=$(docker exec "$DB_CTR" psql -U postgres -d "$DB" -At -c "SELECT count(*) FROM workbench.${t} WHERE archived_at IS NULL" < /dev/null)
    got=$(docker exec -e PGPASSWORD="$TENANT_PW" "$DB_CTR" psql -h localhost -U enforcement_tenant -d "$DB" -At -c "SELECT count(*) FROM public.${t}" < /dev/null)
    [ "$want" = "$got" ] && pass "${t}: public ${got} = workbench live ${want}" || fail "${t}: public ${got}, workbench live ${want}"
done

logs=$(docker logs "${RUN_ID}-admin" 2>&1)
grep -q "JWKS" <<< "$logs" && fail "the admin started the JWKS client" || pass "the admin has no JWKS client"
grep -q ":backends key for the :logger" <<< "$logs" && fail "the Logger :backends warning" || pass "no Logger :backends warning"

echo ""
if [ "$FAILED" -eq 0 ]; then
    ok "Rehearsal passed: ${TAG}"
else
    die "${FAILED} check(s) failed"
fi
