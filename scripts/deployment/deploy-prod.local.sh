# scripts/deployment/deploy-prod.local.sh - enforcement's extras for deploy-prod.sh.
# Sourced by deploy-prod.sh (the fleet master's copy); see deploy-prod.conf.example.
# shellcheck shell=bash disable=SC2034  # REMOTE_EXTRA and LOCAL_STAGES_HELP are read by deploy-prod.sh
#
# Split step 8b; trimmed in 8c when the master took the admin image as its second backend
# (hub#43, brief #44): --pull, --pin, --up admin, --logs admin and --rollback cover it.
# What stays here:
# - the images don't migrate on start: --migrate runs /app/bin/migrate (workbench, then
#   public) in a one-off admin container. Run it after --pin, before --up;
# - --electric-restart (docker restart, never compose up);
# - the extra checks and the smoke.
#
# Not carried over from the pre-split deploy-prod.sh: the frontend rsync (deploy-frontend.sh
# does it), --electric-clear-cache (rebuild Electric's cache by hand, in a session), and
# --logs -f.
#
# Order: --check-only, --pull <tag>, --backup-db, --pin <tag>, --migrate, --up,
#   --up admin, --electric-restart (after a schema change), --smoke, --check-only

LOCAL_STAGES_HELP="  --migrate               run /app/bin/migrate in a one-off admin container (compose run
                          --rm --no-deps): both passes, on the pinned tag. After --pin
  --electric-restart      docker restart sertantai_enforcement_electric (never compose up)"

read -r -d '' REMOTE_EXTRA << 'REMOTE' || true
# The ports inside the containers (the contract for step 8d's compose): the tenant keeps
# the stack's SERTANTAI_ENFORCEMENT_PORT default, the admin the image's default.
TENANT_PORT=4003
ADMIN_PORT=4002
ELECTRIC_CTR=sertantai_enforcement_electric

# A container's /health version (from inside it) and its image's version label.
versions_of() {
    local live label
    live=$(docker exec "$1" curl -sf http://localhost:"$2"/health 2>/dev/null |
        sed -nE 's/.*"version":"([^"]+)".*/\1/p')
    label=$(docker inspect --format '{{index .Config.Labels "org.opencontainers.image.version"}}' "$1" 2>/dev/null)
    echo "${live:-none} ${label:-none}"
}

# The master prints the admin's tag and health; these add what it can't know.
check_extra() {
    local live label
    if [ -n "$(running_tag "$PROD_ADMIN_CTR")" ] &&
        [ "$(running_tag "$PROD_ADMIN_CTR")" != "$(running_tag "$PROD_BACKEND_CTR")" ]; then
        echo "  tenant and admin run different tags"
    fi
    read -r live label <<< "$(versions_of "$PROD_BACKEND_CTR" "$TENANT_PORT")"
    echo "  tenant /health ${live}, image label ${label}"
    if docker exec "$ELECTRIC_CTR" curl -sf http://localhost:3000/v1/health >/dev/null 2>&1; then
        echo "  electric: /v1/health ok"
    else
        echo "  electric: /v1/health failed"
    fi
}

migrate() {
    local want
    want=$(pinned)
    [ -n "$want" ] && [ "$want" != latest ] || die "${PROD_VERSION_KEY} is '${want:-unset}'; run --pin <tag> first"
    docker image inspect "${ADMIN_IMAGE}:${want}" >/dev/null 2>&1 || die "${ADMIN_IMAGE}:${want} isn't on the server; run --pull ${want} first"
    echo "== migrate on ${want}"
    docker compose run --rm --no-deps "$PROD_ADMIN_SVC" /app/bin/migrate
}

electric_restart() {
    docker restart "$ELECTRIC_CTR" >/dev/null
    local i
    for i in $(seq 1 24); do
        [ "$(health "$ELECTRIC_CTR")" = healthy ] && { echo "✓ electric healthy"; return 0; }
        sleep 5
    done
    die "electric not healthy after 2 min"
}

# --smoke: read-only, on the server. The admin container has no public port, so its
# checks run from inside it.
smoke_remote() {
    local fail=0 live label code
    for c in "$PROD_BACKEND_CTR" "$PROD_ADMIN_CTR" "$ELECTRIC_CTR"; do
        if [ "$(health "$c")" = healthy ]; then echo "✓ ${c} healthy"; else echo "✗ ${c} $(health "$c")"; fail=1; fi
    done
    read -r live label <<< "$(versions_of "$PROD_BACKEND_CTR" "$TENANT_PORT")"
    if [ "$live" != none ] && [ "$live" = "$label" ]; then echo "✓ tenant /health ${live} matches its image label"
    else echo "✗ tenant /health ${live}, image label ${label}"; fail=1; fi
    # The gate refuses a request without nginx's headers.
    code=$(docker exec "$PROD_ADMIN_CTR" curl -s -o /dev/null -w '%{http_code}' http://localhost:${ADMIN_PORT}/api/admin/releases 2>/dev/null || echo 000)
    if [ "$code" = 403 ]; then echo "✓ admin refuses a request without the gate's headers (403)"
    else echo "✗ admin answered ${code} without the gate's headers (want 403)"; fail=1; fi
    [ "$fail" = 0 ] || die "smoke failed"
}
REMOTE

local_stage_migrate() { remote "migrate"; }
local_stage_electric_restart() { remote "electric_restart"; }

# --smoke: the server-side checks, then the public site from here.
smoke() {
    local code
    remote "smoke_remote"
    code=$(curl -s -o /dev/null -w '%{http_code}' "${SITE_URL}/" || echo 000)
    if [ "$code" = 200 ]; then ok "${SITE_URL}/ 200"; else die "${SITE_URL}/ answered ${code}"; fi
    # A signed-in read (kid ${1}) needs a token smoke like the hub's; parked for step 8d.
}
