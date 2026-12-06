#!/bin/bash
#
# deploy-prod.sh - Deploy this repo to production in staged steps.
#
# The fleet master is sertantai-hub/devkit/deploy/deploy-prod.sh; each repo keeps a
# byte-identical copy at scripts/deployment/deploy-prod.sh (devkit/drift.sh, DEPLOY
# column). The repo's values are in scripts/deployment/deploy-prod.conf (see
# devkit/deploy/deploy-prod.conf.example), its extras in the optional
# scripts/deployment/deploy-prod.local.sh. The process is the devkit plugin's
# skills/deploy/process.md; record the rollback line in the session doc before the
# first prod write.
#
# Usage: ./scripts/deployment/deploy-prod.sh <stage>
#
#   --check-only            (default) read-only: containers, the pinned version key,
#                           running image tags, health, required .env keys by NAME
#                           (presence only, never values), the repo's extra checks, disk
#   --pull <tag>            pull the repo's images at <tag> on the server (no restart)
#   --backup-db             pg_dump -Fc <db> -> ~/backups/<db>-<date>.dump (mode 600),
#                           checked with pg_restore --list
#   --set-env KEY           read one value from stdin (never argv, never printed); back up
#                           .env (.env.bak-<date>-env[-N], cp -p), set only KEY, check
#                           that only KEY changed. Refuses the version key (use --pin)
#   --pin <tag>             refuse unless local dev runs <tag> (deploy-dev.sh <tag>);
#                           back up .env (.env.bak-<date>[-N], cp -p), set only the
#                           version key, check one key changed and that compose
#                           resolves the repo's images to <tag>
#   --up [backend|frontend|<extra>]  refuse unless the dependencies are healthy and the
#                           pinned image is on the server; docker compose up -d --no-deps
#                           <service>; wait up to 5 min for healthy; if not, re-pin the
#                           previous tag, bring it back up, and exit 1 ("ROLLED BACK").
#                           A repo with no frontend may omit backend. <extra> is a name
#                           in EXTRA_IMAGES (deploy.conf): images from the same tag, e.g.
#                           admin (hub#43) or redactor (hub#51)
#   --rollback <tag>        --pin <tag>, then --up for each service: backend, frontend,
#                           then the extras in EXTRA_IMAGES order (no auto-rollback). An
#                           extra with no image at <tag> (older than it) keeps its tag
#   --smoke [--kid KID]     the repo's smoke (deploy-prod.local.sh smoke()), default kid
#                           from deploy-prod.conf
#   --logs [backend|frontend|<extra>]  read-only: the last 50 lines of a service's log
#
# Never starts, restarts, pulls or re-pins another service: every compose call is
# `up -d --no-deps <this repo's service>`, and dependencies are only checked for
# health. Migrations run in the backend image's start command, so there is no
# --migrate; a repo whose images don't migrate on start keeps its own local --migrate
# stage. `latest` is never pulled or pinned.
#
# Typical order (dev first: deploy-dev.sh <tag>, test in dev, push.sh <tag>), then
#   --check-only, --pull <tag>, --backup-db, [--set-env KEY], --pin <tag>,
#   [--up <extra> a backend depends on], --up backend, --up frontend, [--up <extra>],
#   --smoke, --check-only

set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=scripts/deployment/lib.sh
source "$HERE/lib.sh"

# -- The repo's prod values: deploy-prod.conf -------------------------------------
PROD_CONF_KEYS="SERVER SITE_URL DEFAULT_KID PROD_VERSION_KEY PROD_BACKEND_SVC PROD_BACKEND_CTR PROD_FRONTEND_SVC PROD_FRONTEND_CTR PROD_DB PROD_PG_CTR PROD_REQUIRED_KEYS PROD_DEP_CTRS PROD_CTR_FILTER PROD_SHOW_HEALTH"
PROD_CONF="$HERE/deploy-prod.conf"
[ -f "$PROD_CONF" ] || die "No $PROD_CONF (this repo's prod values; see devkit/deploy/deploy-prod.conf.example)"
# shellcheck source=/dev/null
source "$PROD_CONF"
for _key in $PROD_CONF_KEYS; do
    [ -n "${!_key+x}" ] || die "deploy-prod.conf doesn't set $_key"
done
for _key in SERVER SITE_URL PROD_VERSION_KEY PROD_BACKEND_SVC PROD_BACKEND_CTR PROD_CTR_FILTER; do
    [ -n "${!_key}" ] || die "deploy-prod.conf sets $_key empty"
done
unset _key
[[ "$PROD_VERSION_KEY" =~ ^[A-Z_][A-Z0-9_]*$ ]] || die "PROD_VERSION_KEY '$PROD_VERSION_KEY' isn't an env key name"
if [ -z "$FRONTEND_IMAGE" ]; then
    [ -z "$PROD_FRONTEND_SVC$PROD_FRONTEND_CTR" ] || die "deploy-prod.conf sets a frontend service but deploy.conf has no FRONTEND_IMAGE"
else
    [ -n "$PROD_FRONTEND_SVC" ] && [ -n "$PROD_FRONTEND_CTR" ] || die "deploy-prod.conf needs PROD_FRONTEND_SVC and PROD_FRONTEND_CTR (deploy.conf has FRONTEND_IMAGE)"
fi
# Optional: the extra images (EXTRA_IMAGES in deploy.conf; hub#43, hub#51). Each name
# n needs PROD_N_SVC and PROD_N_CTR here.
PROD_ADMIN_SVC="${PROD_ADMIN_SVC:-}"
PROD_ADMIN_CTR="${PROD_ADMIN_CTR:-}"
if ! is_extra admin; then
    [ -z "$PROD_ADMIN_SVC$PROD_ADMIN_CTR" ] || die "deploy-prod.conf sets an admin service but deploy.conf has no ADMIN_IMAGE"
fi
for _n in $EXTRA_IMAGES; do
    _N=$(printf '%s' "$_n" | tr 'a-z' 'A-Z')
    [ -n "$(_extra_key PROD_ _SVC "$_n")" ] && [ -n "$(_extra_key PROD_ _CTR "$_n")" ] ||
        die "deploy-prod.conf needs PROD_${_N}_SVC and PROD_${_N}_CTR (deploy.conf has ${_N}_IMAGE)"
done
unset _n _N

# -- The repo's extras: deploy-prod.local.sh (optional) -----------------------------
# It may set REMOTE_EXTRA (server-side functions: check_extra, run by --check-only,
# and any a local stage calls), LOCAL_STAGES_HELP (lines for --help), define smoke()
# (called with the kid), and define local_stage_<name>() for an extra stage --<name>
# (dashes become underscores).
REMOTE_EXTRA=""
LOCAL_STAGES_HELP=""
# shellcheck source=/dev/null
[ -f "$HERE/deploy-prod.local.sh" ] && source "$HERE/deploy-prod.local.sh"

usage() {
    sed -n '3,47p' "$0" | sed 's/^# \{0,1\}//'
    [ -n "$LOCAL_STAGES_HELP" ] && printf '\nThis repo also has:\n%s\n' "$LOCAL_STAGES_HELP"
    exit 0
}

require_tag() {
    [ -n "$1" ] || die "$2 needs a tag"
    [ "$1" = "latest" ] && die "Refusing 'latest': prod pins a commit-named tag"
    [[ "$1" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9a-f]{7,}$ ]] || die "Tag '$1' doesn't match <YYYY-MM-DD>-<shortsha>"
}

require_service() {
    if [ -n "$1" ] && is_extra "$1"; then return 0; fi
    if [[ "$1" =~ ^[a-z][a-z0-9]*$ ]] && [ "$1" != backend ] && [ "$1" != frontend ]; then
        die "$2 $1: $REPO has no $1 image ($(printf '%s' "$1" | tr 'a-z' 'A-Z')_IMAGE and EXTRA_IMAGES in deploy.conf)"
    fi
    if [ -z "$FRONTEND_IMAGE" ] && [ -n "$EXTRA_IMAGES" ]; then
        [ -z "$1" ] || [ "$1" = backend ] || die "$2 takes backend (the default) or $(echo "$EXTRA_IMAGES" | sed 's/ / or /g'): $REPO has no frontend"
    elif [ -z "$FRONTEND_IMAGE" ]; then
        [ -z "$1" ] || [ "$1" = backend ] || die "$2 takes no service: $REPO has one image"
    else
        [ "$1" = backend ] || [ "$1" = frontend ] || die "$2 needs backend or frontend"
    fi
}

STAGE="check"
ARG=""
KID="$DEFAULT_KID"
ENV_VALUE=""
case "${1:-}" in
    "" | --check-only) STAGE="check" ;;
    -h | --help) usage ;;
    --pull | --pin | --rollback)
        STAGE="${1#--}"; ARG="${2:-}"; require_tag "$ARG" "$1" ;;
    --up | --logs)
        STAGE="${1#--}"; ARG="${2:-}"
        [ "$STAGE" = logs ] && [ -z "$ARG" ] && ARG=backend
        require_service "$ARG" "$1"; ARG="${ARG:-backend}" ;;
    --backup-db)
        STAGE="backup"; [ -n "$PROD_DB" ] || die "deploy-prod.conf has no PROD_DB: nothing to back up" ;;
    --set-env)
        STAGE="set_env"; ARG="${2:-}"
        [[ "$ARG" =~ ^[A-Z_][A-Z0-9_]*$ ]] || die "--set-env needs a KEY (A-Z, 0-9, _), got '${ARG}'"
        [ "$ARG" = "$PROD_VERSION_KEY" ] && die "Refusing --set-env $ARG: the version key is set only by --pin"
        if [ -t 0 ]; then
            IFS= read -r -s -p "Value for $ARG (not echoed): " ENV_VALUE; echo
        else
            IFS= read -r ENV_VALUE || true
        fi
        [ -n "$ENV_VALUE" ] || die "--set-env $ARG: empty value (pass it on stdin)"
        ;;
    --smoke)
        STAGE="smoke"
        if [ "${2:-}" = "--kid" ]; then KID="${3:-}"; [ -n "$KID" ] || die "--kid needs a value"; fi
        ;;
    --*)
        _fn="local_stage_$(printf '%s' "${1#--}" | tr '-' '_')"
        declare -F "$_fn" > /dev/null || die "Unknown stage: $1 (see --help)"
        STAGE="local"; ARG="$_fn" ;;
    *) die "Unknown stage: $1 (see --help)" ;;
esac

# -- What runs on the server ------------------------------------------------------
# The values go ahead of the functions, each quoted. Values from .env are never
# printed, except the version key, which holds an image tag.
remote_vars() {
    local v
    for v in PROD_VERSION_KEY PROD_BACKEND_SVC PROD_BACKEND_CTR PROD_FRONTEND_SVC PROD_FRONTEND_CTR \
        PROD_DB PROD_PG_CTR PROD_REQUIRED_KEYS PROD_DEP_CTRS PROD_CTR_FILTER PROD_SHOW_HEALTH \
        BACKEND_IMAGE FRONTEND_IMAGE EXTRA_IMAGES REPO; do
        printf '%s=%q\n' "$v" "${!v}"
    done
    local n N
    for n in $EXTRA_IMAGES; do
        N=$(printf '%s' "$n" | tr 'a-z' 'A-Z')
        for v in "${N}_IMAGE" "PROD_${N}_SVC" "PROD_${N}_CTR"; do printf '%s=%q\n' "$v" "${!v}"; done
    done
}

read -r -d '' REMOTE_LIB << 'REMOTE' || true
set -euo pipefail
cd ~/infrastructure/docker
# The value of <prefix><N><suffix> for extra image name $3.
_ek() { local k; k="${1}$(printf '%s' "$3" | tr 'a-z' 'A-Z')${2}"; echo "${!k:-}"; }
extra_imgs() { local n; for n in $EXTRA_IMAGES; do _ek "" _IMAGE "$n"; done; }

die() { echo "✗ $*" >&2; exit 1; }
# A stopped container keeps its last health status, so report its state instead.
health() {
    local h
    h=$(docker inspect --format '{{if not .State.Running}}{{.State.Status}}{{else if .State.Health}}{{.State.Health.Status}}{{else}}running{{end}}' "$1" 2>/dev/null) || h=""
    h=$(printf '%s' "$h" | tr -d '[:space:]')
    echo "${h:-absent}"
}
running_tag() { docker inspect --format '{{.Config.Image}}' "$1" 2>/dev/null | sed 's/.*://' || true; }
pinned() { sed -n "s/^${PROD_VERSION_KEY}=//p" .env | tail -1; }
# The key names that differ between two env files (values are never printed).
changed_keys() {
    { diff "$1" "$2" || true; } | sed -n 's/^[<>] \([A-Za-z_][A-Za-z0-9_]*\)=.*/\1/p' | sort -u | tr '\n' ' '
}
backup_env() {
    local base="$1" bak n=1
    bak=$base
    while [ -e "$bak" ]; do bak=$base-$n; n=$((n+1)); done
    cp -p .env "$bak"
    echo "$bak"
}

require_deps_healthy() {
    local c h
    for c in $PROD_DEP_CTRS; do
        h=$(health "$c")
        [ "$h" = "healthy" ] || die "${c} is '${h}'. A ${REPO} deploy never starts it; fix it in its own session first."
        echo "✓ ${c} healthy"
    done
}

check() {
    local f filters=() k pair
    for f in $PROD_CTR_FILTER; do filters+=(--filter "name=$f"); done
    echo "== Containers"
    docker ps -a "${filters[@]}" --format '{{.Names}}\t{{.Status}}\t{{.Image}}' | sed 's/^/  /'
    echo "== Pinned ${PROD_VERSION_KEY}: $(pinned || echo '(unset)')"
    if [ -n "$PROD_FRONTEND_CTR" ]; then
        echo "== Running tags: backend=$(running_tag "$PROD_BACKEND_CTR") frontend=$(running_tag "$PROD_FRONTEND_CTR")"
        printf '== Health: backend=%s frontend=%s' "$(health "$PROD_BACKEND_CTR")" "$(health "$PROD_FRONTEND_CTR")"
    else
        echo "== Running tag: $(running_tag "$PROD_BACKEND_CTR")"
        printf '== Health: %s=%s' "$PROD_BACKEND_SVC" "$(health "$PROD_BACKEND_CTR")"
    fi
    for pair in $PROD_SHOW_HEALTH; do printf ' %s=%s' "${pair%%=*}" "$(health "${pair#*=}")"; done
    echo
    local n c
    for n in $EXTRA_IMAGES; do
        c=$(_ek PROD_ _CTR "$n")
        echo "== $(printf '%s' "${n:0:1}" | tr 'a-z' 'A-Z')${n:1}: tag $(running_tag "$c"), $(health "$c")"
    done
    if [ -n "$PROD_REQUIRED_KEYS" ]; then
        echo "== .env keys (presence only)"
        for k in $PROD_REQUIRED_KEYS; do
            if grep -q "^${k}=." .env; then echo "  present  $k"; else echo "  MISSING  $k"; fi
        done
    fi
    if declare -F check_extra >/dev/null; then check_extra; fi
    echo "== .env mode: $(stat -c %a .env)"
    echo "== Disk: $(df -h --output=pcent,avail . | tail -1)"
}

pull() {
    local tag="$1" img
    for img in "$BACKEND_IMAGE" ${FRONTEND_IMAGE:+"$FRONTEND_IMAGE"} $(extra_imgs); do
        docker pull -q "${img}:${tag}" || die "pull failed: ${img}:${tag} (is the server's GHCR login current?)"
    done
    echo "✓ pulled ${tag} (nothing restarted)"
}

backup() {
    umask 077
    mkdir -p ~/backups && chmod 700 ~/backups
    local f=~/backups/${PROD_DB}-$(date +%F).dump n=1
    while [ -e "$f" ]; do f=~/backups/${PROD_DB}-$(date +%F)-$n.dump; n=$((n+1)); done
    docker exec "$PROD_PG_CTR" sh -c 'pg_dump -U "$POSTGRES_USER" -Fc "$0"' "$PROD_DB" > "$f" || { rm -f "$f"; die "pg_dump failed"; }
    local entries
    entries=$(docker exec -i "$PROD_PG_CTR" pg_restore --list < "$f" | grep -vc '^;' || true)
    [ "${entries:-0}" -gt 0 ] || die "pg_restore --list read no entries from $f"
    echo "✓ backup $f ($(stat -c %s "$f") bytes, mode $(stat -c %a "$f"), ${entries} entries)"
}

set_env() {
    local key="$1" bak tmp changed
    [ "$key" != "$PROD_VERSION_KEY" ] || die "the version key is set only by --pin"
    bak=$(backup_env ".env.bak-$(date +%F)-env")
    tmp=$(mktemp .env.tmp.XXXXXX)
    cp -p .env "$tmp"
    if grep -q "^${key}=" .env; then
        # Replace the line in place; awk reads the value from the environment, not argv.
        K="$key" V="$ENV_VALUE" awk 'BEGIN { k = ENVIRON["K"] "=" } index($0, k) == 1 { print k ENVIRON["V"]; next } { print }' .env > "$tmp"
    else
        { cat .env; printf '%s=%s\n' "$key" "$ENV_VALUE"; } > "$tmp"
    fi
    mv "$tmp" .env
    changed=$(changed_keys "$bak" .env)
    if [ "$changed" != "${key} " ] && [ -n "$changed" ]; then
        cp -p "$bak" .env
        die "unexpected keys changed (${changed}); .env restored from $bak"
    fi
    echo "✓ set ${key} (backup ${bak}; keys changed: ${changed:-none, same value})"
}

pin() {
    local tag="$1" bak changed imgs want greps=() i
    bak=$(backup_env ".env.bak-$(date +%F)")
    if grep -q "^${PROD_VERSION_KEY}=" .env; then
        sed -i "s/^${PROD_VERSION_KEY}=.*/${PROD_VERSION_KEY}=${tag}/" .env
    else
        printf '%s=%s\n' "$PROD_VERSION_KEY" "$tag" >> .env
    fi
    changed=$(changed_keys "$bak" .env)
    if [ "$changed" != "${PROD_VERSION_KEY} " ] && [ -n "$changed" ]; then
        cp -p "$bak" .env
        die "unexpected keys changed (${changed}); .env restored from $bak"
    fi
    for i in "$BACKEND_IMAGE" ${FRONTEND_IMAGE:+"$FRONTEND_IMAGE"} $(extra_imgs); do greps+=(-e "${i}:"); done
    imgs=$({ docker compose config --images 2>/dev/null || true; } |
        { grep -F "${greps[@]}" || true; } | sort -u | tr '\n' ' ')
    want=$(for i in "$BACKEND_IMAGE" ${FRONTEND_IMAGE:+"$FRONTEND_IMAGE"} $(extra_imgs); do echo "${i}:${tag}"; done | sort -u | tr '\n' ' ')
    [ "$imgs" = "$want" ] || { cp -p "$bak" .env; die "compose resolves '${imgs}', not ${tag}; .env restored from $bak"; }
    echo "✓ pinned ${PROD_VERSION_KEY}=${tag} (backup ${bak}; keys changed: ${changed:-none})"
}

wait_healthy() {
    local ctr="$1" i h
    for i in $(seq 1 "${WAIT_TRIES:-60}"); do
        h=$(health "$ctr")
        [ "$h" = "healthy" ] && { echo "✓ ${ctr} healthy after ~$((i * ${WAIT_STEP:-5}))s"; return 0; }
        sleep "${WAIT_STEP:-5}"
    done
    echo "✗ ${ctr} not healthy after $(( ${WAIT_TRIES:-60} * ${WAIT_STEP:-5} ))s (status: ${h})"
    return 1
}

svc_of() { case "$1" in frontend) echo "$PROD_FRONTEND_SVC" ;; backend | "") echo "$PROD_BACKEND_SVC" ;; *) _ek PROD_ _SVC "$1" ;; esac; }
ctr_of() { case "$1" in frontend) echo "$PROD_FRONTEND_CTR" ;; backend | "") echo "$PROD_BACKEND_CTR" ;; *) _ek PROD_ _CTR "$1" ;; esac; }
img_of() { case "$1" in frontend) echo "$FRONTEND_IMAGE" ;; backend | "") echo "$BACKEND_IMAGE" ;; *) _ek "" _IMAGE "$1" ;; esac; }

up() {
    local which="$1" auto_rollback="${2:-yes}" svc ctr img want prev
    svc=$(svc_of "$which"); ctr=$(ctr_of "$which"); img=$(img_of "$which")
    require_deps_healthy
    want=$(pinned)
    [ -n "$want" ] && [ "$want" != latest ] || die "${PROD_VERSION_KEY} is '${want:-unset}'; run --pin <tag> first"
    docker image inspect "${img}:${want}" >/dev/null 2>&1 || die "${img}:${want} isn't on the server; run --pull ${want} first"
    prev=$(running_tag "$ctr")
    echo "== ${svc}: ${prev:-none} -> ${want}"
    docker compose up -d --no-deps "$svc"
    if wait_healthy "$ctr"; then
        docker compose logs --tail=15 "$svc" | grep -viE 'secret|password|token' || true
        return 0
    fi
    docker compose logs --tail=30 "$svc" | grep -viE 'secret|password|token' || true
    if [ "$auto_rollback" = yes ] && [ -n "$prev" ] && [ "$prev" != "$want" ] && [ "$prev" != latest ]; then
        echo "== rolling back ${svc} to ${prev}"
        pin "$prev"
        docker compose up -d --no-deps "$svc"
        wait_healthy "$ctr" || die "ROLLBACK ALSO UNHEALTHY: ${svc} on ${prev}. Stop and report."
        die "ROLLED BACK ${svc} to ${prev} (pinned ${prev}; any other service keeps its running image until it is recreated)"
    fi
    die "${svc} unhealthy on ${want}, no automatic rollback (previous: ${prev:-none})"
}

rollback() {
    pin "$1"
    up backend no
    if [ -n "$PROD_FRONTEND_SVC" ]; then up frontend no; fi
    # An extra with no image at <tag> (a tag from before it existed, e.g. sif's redactor,
    # hub#51) stays on its running tag: the old release never used it.
    local n img
    for n in $EXTRA_IMAGES; do
        img=$(img_of "$n")
        if docker image inspect "${img}:$1" >/dev/null 2>&1; then
            up "$n" no
        else
            echo "⚠ ${n}: no ${img}:$1 on the server (older than this image); left on $(running_tag "$(ctr_of "$n")")"
        fi
    done
}

logs() { docker compose logs --tail=50 "$(svc_of "$1")" | grep -viE 'secret|password|token' || true; }
REMOTE

# $1 = a server-side function and its arguments, already shell-quoted.
remote() {
    { remote_vars; [ -n "$ENV_VALUE" ] && printf 'ENV_VALUE=%q\n' "$ENV_VALUE"
      printf '%s\n%s\n%s\n' "$REMOTE_LIB" "$REMOTE_EXTRA" "$1"; } |
        ssh -o BatchMode=yes -o ConnectTimeout=10 "$SERVER" bash -s
}

# Dev before prod: a pin needs dev on the same tag (checked before any ssh).
[ "$STAGE" = pin ] && require_dev_runs "$ARG"

case "$STAGE" in
    local) banner "${REPO} - Production: ${1#--}" ;;
    set_env) banner "${REPO} - Production: set-env ${ARG}" ;;
    *) banner "${REPO} - Production: ${STAGE}${ARG:+ ${ARG}}" ;;
esac
ssh -o BatchMode=yes -o ConnectTimeout=5 "$SERVER" true 2> /dev/null || die "Cannot ssh to ${SERVER}"

case "$STAGE" in
    check) remote "check" ;;
    pull) remote "pull $(printf %q "$ARG")" ;;
    backup) remote "backup" ;;
    set_env) remote "set_env $(printf %q "$ARG")" ;;
    pin) remote "pin $(printf %q "$ARG")" ;;
    up) remote "up $(printf %q "$ARG")" ;;
    rollback) remote "rollback $(printf %q "$ARG")" ;;
    logs) remote "logs $(printf %q "$ARG")" ;;
    smoke)
        declare -F smoke > /dev/null || die "no smoke() in deploy-prod.local.sh"
        smoke "$KID"
        ;;
    local) "$ARG" ;;
esac
