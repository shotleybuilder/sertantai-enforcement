# scripts/deployment/deploy-prod.local.sh - enforcement's extras for deploy-prod.sh.
# Sourced by deploy-prod.sh (the fleet master's copy); see deploy-prod.conf.example.
# shellcheck shell=bash disable=SC2034  # REMOTE_EXTRA and LOCAL_STAGES_HELP are read by deploy-prod.sh
#
# Split step 8b. Enforcement differs from the master's assumptions in two ways:
# - two backends (tenant, admin) from one tag. The master handles the tenant; the admin
#   container's pull, up and logs are local stages until the hub brief gives the master a
#   second backend (then they go);
# - the images don't migrate on start: --migrate runs /app/bin/migrate (workbench, then
#   public) in a one-off admin container. Run it after --pin, before --up.
#
# Not carried over from the pre-split deploy-prod.sh: the frontend rsync (deploy-frontend.sh
# does it), --electric-clear-cache (rebuild Electric's cache by hand, in a session), and
# --logs -f.
#
# Order: --check-only, --pull <tag>, --pull-admin <tag>, --backup-db, --pin <tag>,
#   --migrate, --up, --up-admin, --electric-restart (after a schema change), --smoke,
#   --check-only

# Sourced without arguments, so "$@" here is deploy-prod.sh's own; the master calls a
# local stage with none, so --pull-admin reads its tag from this.
LOCAL_ARGS=("$@")

LOCAL_STAGES_HELP="  --pull-admin <tag>      pull the admin image at <tag> (the master pulls only the tenant)
  --migrate               run /app/bin/migrate in a one-off admin container (compose run
                          --rm --no-deps): both passes, on the pinned tag. After --pin
  --up-admin              compose up -d --no-deps the admin service on the pinned tag; wait
                          for healthy (no automatic rollback: --rollback, then --up-admin)
  --logs-admin            the last 50 lines of the admin service's log
  --electric-restart      docker restart sertantai_enforcement_electric (never compose up)"

read -r -d '' REMOTE_EXTRA << 'REMOTE' || true
ADMIN_SVC=sertantai-enforcement-admin
ADMIN_CTR=sertantai_enforcement_admin
# The ports inside the containers (the contract for step 8d's compose): the tenant keeps
# the stack's SERTANTAI_ENFORCEMENT_PORT default, the admin the image's default.
TENANT_PORT=4003
ADMIN_PORT=4002
ADMIN_IMAGE=ghcr.io/shotleybuilder/sertantai-enforcement-admin
ELECTRIC_CTR=sertantai_enforcement_electric

# A container's /health version (from inside it) and its image's version label.
versions_of() {
    local live label
    live=$(docker exec "$1" curl -sf http://localhost:"$2"/health 2>/dev/null |
        sed -nE 's/.*"version":"([^"]+)".*/\1/p')
    label=$(docker inspect --format '{{index .Config.Labels "org.opencontainers.image.version"}}' "$1" 2>/dev/null)
    echo "${live:-none} ${label:-none}"
}

check_extra() {
    local live label
    echo "== Admin: tag $(running_tag "$ADMIN_CTR"), $(health "$ADMIN_CTR")"
    if [ "$(running_tag "$ADMIN_CTR")" != "$(running_tag "$PROD_BACKEND_CTR")" ]; then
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

pull_admin() {
    docker pull -q "${ADMIN_IMAGE}:$1" || die "pull failed: ${ADMIN_IMAGE}:$1"
    echo "✓ pulled admin $1 (nothing restarted)"
}

pinned_admin_ready() {
    local want
    want=$(pinned)
    [ -n "$want" ] && [ "$want" != latest ] || die "${PROD_VERSION_KEY} is '${want:-unset}'; run --pin <tag> first"
    docker image inspect "${ADMIN_IMAGE}:${want}" >/dev/null 2>&1 || die "${ADMIN_IMAGE}:${want} isn't on the server; run --pull-admin ${want} first"
    echo "$want"
}

migrate() {
    local want
    want=$(pinned_admin_ready)
    echo "== migrate on ${want}"
    docker compose run --rm --no-deps "$ADMIN_SVC" /app/bin/migrate
}

up_admin() {
    local want prev
    require_deps_healthy
    want=$(pinned_admin_ready)
    prev=$(running_tag "$ADMIN_CTR")
    echo "== ${ADMIN_SVC}: ${prev:-none} -> ${want}"
    docker compose up -d --no-deps "$ADMIN_SVC"
    if wait_healthy "$ADMIN_CTR"; then
        docker compose logs --tail=15 "$ADMIN_SVC" | grep -viE 'secret|password|token' || true
        return 0
    fi
    docker compose logs --tail=30 "$ADMIN_SVC" | grep -viE 'secret|password|token' || true
    die "${ADMIN_SVC} unhealthy on ${want} (previous: ${prev:-none}); roll back with --rollback ${prev:-<tag>} and --up-admin"
}

logs_admin() { docker compose logs --tail=50 "$ADMIN_SVC" | grep -viE 'secret|password|token' || true; }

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
    for c in "$PROD_BACKEND_CTR" "$ADMIN_CTR" "$ELECTRIC_CTR"; do
        if [ "$(health "$c")" = healthy ]; then echo "✓ ${c} healthy"; else echo "✗ ${c} $(health "$c")"; fail=1; fi
    done
    read -r live label <<< "$(versions_of "$PROD_BACKEND_CTR" "$TENANT_PORT")"
    if [ "$live" != none ] && [ "$live" = "$label" ]; then echo "✓ tenant /health ${live} matches its image label"
    else echo "✗ tenant /health ${live}, image label ${label}"; fail=1; fi
    # The gate refuses a request without nginx's headers.
    code=$(docker exec "$ADMIN_CTR" curl -s -o /dev/null -w '%{http_code}' http://localhost:${ADMIN_PORT}/api/admin/releases 2>/dev/null || echo 000)
    if [ "$code" = 403 ]; then echo "✓ admin refuses a request without the gate's headers (403)"
    else echo "✗ admin answered ${code} without the gate's headers (want 403)"; fail=1; fi
    [ "$fail" = 0 ] || die "smoke failed"
}
REMOTE

require_local_tag() {
    [ -n "${1:-}" ] || die "$2 needs a tag"
    [ "$1" = latest ] && die "Refusing 'latest': prod pins a commit-named tag"
    [[ "$1" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9a-f]{7,}$ ]] || die "Tag '$1' doesn't match <YYYY-MM-DD>-<shortsha>"
}

local_stage_pull_admin() {
    local tag="${LOCAL_ARGS[1]:-}"
    require_local_tag "$tag" --pull-admin
    remote "pull_admin $(printf %q "$tag")"
}
local_stage_migrate() { remote "migrate"; }
local_stage_up_admin() { remote "up_admin"; }
local_stage_logs_admin() { remote "logs_admin"; }
local_stage_electric_restart() { remote "electric_restart"; }

# --smoke: the server-side checks, then the public site from here.
smoke() {
    local code
    remote "smoke_remote"
    code=$(curl -s -o /dev/null -w '%{http_code}' "${SITE_URL}/" || echo 000)
    if [ "$code" = 200 ]; then ok "${SITE_URL}/ 200"; else die "${SITE_URL}/ answered ${code}"; fi
    # A signed-in read (kid ${1}) needs a token smoke like the hub's; parked for step 8d.
}

# Refuse a bad --pull-admin tag before deploy-prod.sh opens ssh.
if [ "${LOCAL_ARGS[0]:-}" = --pull-admin ]; then require_local_tag "${LOCAL_ARGS[1]:-}" --pull-admin; fi
