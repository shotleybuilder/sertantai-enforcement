#!/bin/bash
#
# lib.sh - Shared helpers for a sertantai repo's build, push and deploy scripts.
# Sourced, not run. The fleet master is sertantai-hub/devkit/deploy/lib.sh; each
# repo keeps a byte-identical copy at scripts/deployment/lib.sh (devkit/drift.sh,
# DEPLOY column), and its own values in scripts/deployment/deploy.conf. Never edit
# a copy: change the master, then recopy. The process is the devkit plugin's
# skills/deploy/process.md.
#
# Tag rule (the hub's, auth's and sif's, 2026-11-21):
#   <YYYY-MM-DD>-<shortsha>             releasable: clean $RELEASE_BRANCH, HEAD == origin, CI green
#   <YYYY-MM-DD>-<shortsha>-unreleased  local-only build for checks; push refuses it
#   `latest` is never built, pushed or deployed.
#
# Versions (session fleet-versioning, 2026-11-29): one semver per app, kept equal in
# $VERSION_MIX and every $VERSION_PACKAGES file, cut by release.sh (tag vX.Y.Z). The
# build tag stays the prod pin; the semver rides along as the image's version label.
# Releasable images come from $RELEASE_BRANCH, or from a release/X.Y branch.

# shellcheck disable=SC2034  # colours are used by the scripts that source this
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

REVISION_LABEL="org.opencontainers.image.revision"
VERSION_LABEL="org.opencontainers.image.version"
SEMVER_RE='^[0-9]+\.[0-9]+\.[0-9]+(-rc\.[0-9]+)?$'
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

die() {
    echo -e "${RED}✗ $*${NC}" >&2
    exit 1
}

info() { echo -e "${BLUE}$*${NC}"; }
ok() { echo -e "${GREEN}✓ $*${NC}"; }
warn() { echo -e "${YELLOW}⚠ $*${NC}"; }

banner() {
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BLUE}  $*${NC}"
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
}

# -- The repo's values: scripts/deployment/deploy.conf ------------------------------
# Every key must be set. The DEV_*_CTR keys may be empty (no dev stack yet), and then
# require_dev_runs refuses every pin. VERSION_PACKAGES may be empty (no frontend).
# A repo with one image (no frontend, e.g. auth) leaves FRONTEND_IMAGE and
# DEV_FRONTEND_CTR empty together; require_dev_runs then checks the backend only.
DEPLOY_CONF_KEYS="REPO BACKEND_IMAGE FRONTEND_IMAGE RELEASE_BRANCH CI_WORKFLOW BUILD_CONTEXTS DEV_BACKEND_CTR DEV_FRONTEND_CTR VERSION_MIX VERSION_PACKAGES"
DEPLOY_CONF="$(dirname "${BASH_SOURCE[0]}")/deploy.conf"
[ -f "$DEPLOY_CONF" ] || die "No $DEPLOY_CONF (the repo's deploy values; see devkit/deploy/deploy.conf.example)"
# shellcheck source=/dev/null
source "$DEPLOY_CONF"
for _key in $DEPLOY_CONF_KEYS; do
    [ -n "${!_key+x}" ] || die "deploy.conf doesn't set $_key"
done
for _key in REPO BACKEND_IMAGE RELEASE_BRANCH CI_WORKFLOW BUILD_CONTEXTS VERSION_MIX; do
    [ -n "${!_key}" ] || die "deploy.conf sets $_key empty"
done
unset _key
if [ -z "$FRONTEND_IMAGE" ] && [ -n "$DEV_FRONTEND_CTR" ]; then
    die "deploy.conf sets DEV_FRONTEND_CTR but FRONTEND_IMAGE empty: a repo with one image leaves both empty"
fi
# Optional: extra images built from the same tree and tag (hub#43 enforcement's admin,
# hub#51 sif's redactor). EXTRA_IMAGES lists lowercase names; for each name n (upper N):
#   N_IMAGE        the image (required)
#   DEV_N_CTR      its dev container (empty: --pin refuses, as for the backend)
#   N_DOCKERFILE   for build_extra_image (optional), e.g. redactor/Dockerfile
#   N_CONTEXT      for build_extra_image (optional, default .), relative to the repo root
# and deploy-prod.conf sets PROD_N_SVC and PROD_N_CTR. Back-compat: a conf with
# ADMIN_IMAGE and no EXTRA_IMAGES means EXTRA_IMAGES=admin.
ADMIN_IMAGE="${ADMIN_IMAGE:-}"
DEV_ADMIN_CTR="${DEV_ADMIN_CTR:-}"
if [ -z "$ADMIN_IMAGE" ] && [ -n "$DEV_ADMIN_CTR" ]; then
    die "deploy.conf sets DEV_ADMIN_CTR but ADMIN_IMAGE empty: a repo with no admin image leaves both empty"
fi
if [ -z "${EXTRA_IMAGES:-}" ] && [ -n "$ADMIN_IMAGE" ]; then EXTRA_IMAGES="admin"; fi
EXTRA_IMAGES="${EXTRA_IMAGES:-}"

# The value of key <prefix><N><suffix> for extra image name $3 (empty if unset).
_extra_key() { local k; k="${1}$(printf '%s' "$3" | tr 'a-z' 'A-Z')${2}"; echo "${!k:-}"; }
extra_image() { _extra_key "" "_IMAGE" "$1"; }
extra_dev_ctr() { _extra_key "DEV_" "_CTR" "$1"; }
is_extra() { case " $EXTRA_IMAGES " in *" $1 "*) return 0 ;; *) return 1 ;; esac; }

_seen=" "
for _n in $EXTRA_IMAGES; do
    [[ "$_n" =~ ^[a-z][a-z0-9]*$ ]] || die "EXTRA_IMAGES: '$_n' isn't a lowercase name (letters and digits)"
    case "$_n" in backend | frontend) die "EXTRA_IMAGES: '$_n' is reserved" ;; esac
    case "$_seen" in *" $_n "*) die "EXTRA_IMAGES lists '$_n' twice" ;; esac
    _seen="$_seen$_n "
    [ -n "$(extra_image "$_n")" ] ||
        die "EXTRA_IMAGES lists '$_n' but deploy.conf sets $(printf '%s' "$_n" | tr 'a-z' 'A-Z')_IMAGE empty"
done
unset _n _seen
if [ -n "$ADMIN_IMAGE" ] && ! is_extra admin; then
    die "deploy.conf sets ADMIN_IMAGE but EXTRA_IMAGES doesn't list admin"
fi

# Every image of this repo: the backend, the frontend if any, then each extra.
all_images() {
    local n
    echo "$BACKEND_IMAGE"
    [ -z "$FRONTEND_IMAGE" ] || echo "$FRONTEND_IMAGE"
    for n in $EXTRA_IMAGES; do extra_image "$n"; done
}

head_sha() { git -C "$PROJECT_ROOT" rev-parse HEAD; }
head_short() { git -C "$PROJECT_ROOT" rev-parse --short=7 HEAD; }

# Tracked changes anywhere, or untracked files inside a build context.
tree_dirty() {
    local tracked untracked
    tracked=$(git -C "$PROJECT_ROOT" status --porcelain --untracked-files=no)
    # shellcheck disable=SC2086  # BUILD_CONTEXTS is a list of paths
    untracked=$(git -C "$PROJECT_ROOT" status --porcelain -- $BUILD_CONTEXTS | grep '^??' || true)
    [ -n "$tracked" ] || [ -n "$untracked" ]
}

# Tag for this build. $1 = "unreleased" for a local-only build.
build_tag() {
    local tag
    tag="$(date +%F)-$(head_short)"
    [ "${1:-}" = "unreleased" ] && tag="${tag}-unreleased"
    echo "$tag"
}

# Value for the image's revision label: the full sha, "-dirty" if the tree isn't clean.
build_revision() {
    if tree_dirty; then echo "$(head_sha)-dirty"; else head_sha; fi
}

# Refuse unless HEAD is releasable: on $RELEASE_BRANCH or a release/X.Y branch, clean,
# equal to origin, CI green.
require_releasable() {
    local branch sha remote b="$RELEASE_BRANCH"
    branch=$(git -C "$PROJECT_ROOT" rev-parse --abbrev-ref HEAD)
    [[ "$branch" =~ ^release/[0-9]+\.[0-9]+$ ]] && b="$branch"
    [ "$branch" = "$b" ] || die "Not on $b (on '$branch'). Releasable images come from $b or a release/X.Y branch only."

    tree_dirty && die "Working tree not clean (tracked changes, or untracked files in: ${BUILD_CONTEXTS}). Commit or stash first."

    git -C "$PROJECT_ROOT" fetch --quiet origin "$b" || die "git fetch origin $b failed"
    sha=$(head_sha)
    remote=$(git -C "$PROJECT_ROOT" rev-parse "origin/$b")
    [ "$sha" = "$remote" ] || die "HEAD ($(head_short)) is not origin/$b ($(git -C "$PROJECT_ROOT" rev-parse --short=7 "origin/$b")). Push or pull first."

    require_ci_green "$sha"
    ok "Releasable: $b @ $(head_short), clean, pushed, CI green"
}

# The docs-only set: CI workflows skip pushes that touch only these paths (paths-ignore,
# each glob quoted, on push and pull_request), and require_ci_green accepts such a HEAD over
# its nearest green run. Git's :(glob) magic reads them as GitHub's filters do: `*` stops at
# `/`, `**` crosses it, so `*.md` is the root files only and a nested .md is code.
# drift.sh VERSIONS checks every workflow against this list.
CI_DOCS_ONLY_GLOBS=".claude/sessions/** .claude/plans/** .claude/versions/** .claude/reviews/** .claude/session-profile.md docs/** *.md"

# The latest $CI_WORKFLOW run for one commit as "<status>/<conclusion>" ("null/null": none).
# Dies when gh itself fails, so an auth or network error never reads as "no run".
ci_run_state() {
    local c="$1" r
    r=$(cd "$PROJECT_ROOT" && gh run list --commit "$c" --workflow "$CI_WORKFLOW" --limit 1 \
        --json status,conclusion -q '.[0] | "\(.status)/\(.conclusion)"') \
        || die "gh failed reading CI for ${c:0:7} (auth or network?); refusing."
    echo "${r:-null/null}"
}

# Refuse unless CI is green for this commit: its own latest $CI_WORKFLOW run, or, when it has
# none (a docs-only push), the nearest first-parent ancestor's run (within 50 commits) with
# only docs-only paths changed since.
require_ci_green() {
    local sha="$1" r c changed g
    local -a excl=() globs=()
    command -v gh > /dev/null || die "gh CLI not found; it is needed to check CI"
    r=$(ci_run_state "$sha") || exit 1
    [ "$r" = "completed/success" ] && return 0
    [ "$r" = "null/null" ] || die "CI not green for ${sha:0:7} (${CI_WORKFLOW}: $r)."
    # read -a, not an unquoted loop: the globs must reach git as text, never expanded here.
    read -r -a globs <<< "$CI_DOCS_ONLY_GLOBS"
    for g in "${globs[@]}"; do excl+=(":(exclude,glob)$g"); done
    for c in $(git -C "$PROJECT_ROOT" rev-list --first-parent --max-count=50 "$sha" | tail -n +2); do
        r=$(ci_run_state "$c") || exit 1
        [ "$r" = "null/null" ] && continue
        [ "$r" = "completed/success" ] || die "No CI run for ${sha:0:7}, and the nearest run (${c:0:7}) is $r."
        changed=$(git -C "$PROJECT_ROOT" diff --name-only "$c" "$sha" -- . "${excl[@]}")
        [ -z "$changed" ] || die "No CI run for ${sha:0:7}, and code changed since ${c:0:7}'s green run: $(echo "$changed" | paste -sd' ')"
        ok "CI green on ${c:0:7}; docs only since"
        return 0
    done
    die "No CI run for ${sha:0:7} or any of the 49 commits before it."
}

# Refuse tags that must never leave this machine.
require_pushable_tag() {
    local tag="$1"
    [ -n "$tag" ] || die "A tag is required (e.g. $(date +%F)-$(head_short)). 'latest' is never pushed."
    [ "$tag" = "latest" ] && die "Refusing to push 'latest'. Prod pins a commit-named tag."
    case "$tag" in
        *-unreleased) die "Refusing to push '$tag': unreleased builds are for local checks only." ;;
    esac
    [[ "$tag" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9a-f]{7,}$ ]] || die "Tag '$tag' doesn't match <YYYY-MM-DD>-<shortsha>."
}

# Check the local image's revision label matches the sha in its tag.
require_label_matches_tag() {
    local image="$1" tag="$2" rev tag_sha
    rev=$(docker image inspect --format "{{ index .Config.Labels \"${REVISION_LABEL}\" }}" "${image}:${tag}" 2> /dev/null) \
        || die "Image not found locally: ${image}:${tag}"
    tag_sha="${tag##*-}"
    case "$rev" in
        *-dirty) die "${image}:${tag} was built from a dirty tree (revision ${rev})." ;;
        "${tag_sha}"*) ;;
        *) die "${image}:${tag} has revision '${rev:-none}', which doesn't match the tag's sha ${tag_sha}." ;;
    esac
}

# -- Versions -----------------------------------------------------------------------
# The version in a mix.exs (the first `version: "..."` line).
mix_version() { sed -nE 's/^[[:space:]]*version: "([^"]+)",?.*/\1/p' "$1" | head -1; }
# The top-level "version" of a package.json.
package_version() { node -p "require(process.argv[1]).version" "$1" 2> /dev/null; }

# The app's release version: $VERSION_MIX's, refused unless it is semver and every
# $VERSION_PACKAGES file carries the same one (release.sh bumps them together; CI
# runs this). Call it as `v=$(release_version) || exit 1`.
release_version() {
    local v p pv
    [ -f "$PROJECT_ROOT/$VERSION_MIX" ] || die "No $VERSION_MIX (VERSION_MIX in deploy.conf)"
    v=$(mix_version "$PROJECT_ROOT/$VERSION_MIX")
    [[ "$v" =~ $SEMVER_RE ]] || die "$VERSION_MIX version '${v}' isn't X.Y.Z or X.Y.Z-rc.N"
    for p in $VERSION_PACKAGES; do
        [ -f "$PROJECT_ROOT/$p" ] || die "No $p (VERSION_PACKAGES in deploy.conf)"
        pv=$(package_version "$PROJECT_ROOT/$p")
        [ "$pv" = "$v" ] || die "Version mismatch: $VERSION_MIX '$v', $p '${pv}'. release.sh bumps them together."
    done
    echo "$v"
}

# Refuse unless the repo's locked dependencies have no advisory that would fail CI
# (session 2026-12-28-fleet-hex-checks-earlier: v0.3.0's release commit was the first
# to meet ash's new advisories, because CI checks deps only when the backend changes).
# Runs the hub's devkit/versions/audit.sh --repo <name> (mix_audit plus OSV, Hex's own
# feed; ignore_advisories in mix.exs is honoured): exit 1 (an advisory) and exit 2
# (couldn't check, e.g. offline) both refuse; it never skips silently. The audit is
# the hub checkout's beside this repo, or $ADVISORY_AUDIT (tests). "warn" as $1 only
# warns, for local-only builds (build.sh --force-unreleased).
require_no_advisories() {
    local mode="${1:-refuse}" name="${REPO#sertantai-}" audit out rc msg
    audit="${ADVISORY_AUDIT:-$PROJECT_ROOT/../sertantai-hub/devkit/versions/audit.sh}"
    [ -x "$audit" ] || die "No advisory audit at ${audit} (the hub checkout beside this repo, or ADVISORY_AUDIT); refusing."
    rc=0
    out=$("$audit" --repo "$name" 2>&1) || rc=$?
    if [ "$rc" -eq 0 ]; then
        ok "No advisories in ${name}'s locked dependencies"
        return 0
    fi
    if [ "$rc" -eq 1 ]; then
        msg="Advisories in ${name}'s locked dependencies (above). Fix them first: the floor in the hub's devkit/versions/floors.conf, then mix deps.unlock <pkgs> && mix deps.get (or npm update <pkg>), the checks, a commit and CI. To accept one, list it in mix.exs hex: [ignore_advisories: [...]] with the reason."
    else
        msg="Couldn't check ${name}'s advisories (audit.sh exit ${rc}: offline, or OSV unreachable?)."
    fi
    printf '%s\n' "$out" >&2
    if [ "$mode" = warn ]; then
        warn "$msg Local-only build: not refused."
        return 0
    fi
    die "$msg"
}

# Check the local image's version label is the checked-out release version.
require_version_label() {
    local image="$1" tag="$2" label want
    label=$(docker image inspect --format "{{ index .Config.Labels \"${VERSION_LABEL}\" }}" "${image}:${tag}" 2> /dev/null) \
        || die "Image not found locally: ${image}:${tag}"
    want=$(release_version) || exit 1
    [ -n "$label" ] || die "${image}:${tag} has no ${VERSION_LABEL} label. Rebuild it with build.sh."
    [ "$label" = "$want" ] || die "${image}:${tag} is labelled version '${label}', but this commit is ${want}."
}

require_docker() {
    docker info > /dev/null 2>&1 || die "Docker is not running"
}

# -- The local dev containers (DEV_BACKEND_CTR, DEV_FRONTEND_CTR in deploy.conf) ----
# docker inspect prints an empty line for a missing container, so keep only a real image.
dev_image() {
    local i
    i=$(docker inspect --format '{{.Config.Image}}' "$1" 2> /dev/null) || i=""
    echo "${i:-absent}"
}
# A stopped container keeps its last health status, so report its state instead.
dev_health() {
    local h
    h=$(docker inspect --format '{{if not .State.Running}}{{.State.Status}}{{else if .State.Health}}{{.State.Health.Status}}{{else}}running{{end}}' "$1" 2> /dev/null) || h=""
    echo "${h:-absent}"
}

# Dev before prod (Jason, 2026-11-21): refuse unless the local dev containers (the
# backend's, the frontend's unless FRONTEND_IMAGE is empty, and each extra image's)
# run <tag> and are healthy. deploy-prod.sh --pin calls this before any ssh;
# --rollback doesn't (it returns to a tag prod already ran).
require_dev_runs() {
    require_dev_runs_main "$1"
    local tag="$1" n N img ctr a
    for n in $EXTRA_IMAGES; do
        N=$(printf '%s' "$n" | tr 'a-z' 'A-Z')
        img=$(extra_image "$n"); ctr=$(extra_dev_ctr "$n")
        [ -n "$ctr" ] ||
            die "no $n dev container for $REPO (DEV_${N}_CTR empty in deploy.conf, ${N}_IMAGE set): dev before prod can't be checked, so --pin refuses"
        a=$(dev_image "$ctr")
        if [ "$a" != "${img}:${tag}" ] || [ "$(dev_health "$ctr")" != healthy ]; then
            die "dev $n runs ${a##*:} ($(dev_health "$ctr")), not ${tag}. Run deploy-dev.sh ${tag} and test in dev first"
        fi
        ok "dev runs ${tag} ($n healthy)"
    done
}

# Build extra image <name> as <image>:<tag>, labelled like the main images, from
# N_DOCKERFILE in N_CONTEXT (default the repo root). A repo's build.sh calls it.
build_extra_image() {
    local n="$1" tag="$2" version="$3" revision="$4" img df ctx
    is_extra "$n" || die "build_extra_image: '$n' isn't in EXTRA_IMAGES"
    img=$(extra_image "$n")
    df=$(_extra_key "" "_DOCKERFILE" "$n"); ctx=$(_extra_key "" "_CONTEXT" "$n")
    [ -n "$df" ] || die "build_extra_image: $(printf '%s' "$n" | tr 'a-z' 'A-Z')_DOCKERFILE isn't set in deploy.conf"
    [ -f "$PROJECT_ROOT/$df" ] || die "build_extra_image: no $df"
    info "Building ${img}:${tag} (${df}, context ${ctx:-.})"
    docker build -f "$PROJECT_ROOT/$df" \
        --label "${REVISION_LABEL}=${revision}" \
        --label "${VERSION_LABEL}=${version}" \
        --tag "${img}:${tag}" "$PROJECT_ROOT/${ctx:-.}" || die "build failed: ${img}:${tag}"
    ok "Built ${img}:${tag}"
}

# The backend and frontend half of require_dev_runs.
require_dev_runs_main() {
    local tag="$1" b f
    [ -n "$DEV_BACKEND_CTR" ] ||
        die "no dev stack for $REPO (DEV_BACKEND_CTR empty in deploy.conf): dev before prod can't be checked, so --pin refuses"
    if [ -z "$FRONTEND_IMAGE" ]; then
        b=$(dev_image "$DEV_BACKEND_CTR")
        if [ "$b" != "${BACKEND_IMAGE}:${tag}" ] || [ "$(dev_health "$DEV_BACKEND_CTR")" != healthy ]; then
            die "dev runs ${b##*:} ($(dev_health "$DEV_BACKEND_CTR")), not ${tag}. Run deploy-dev.sh ${tag} and test in dev first"
        fi
        ok "dev runs ${tag} (backend healthy)"
        return 0
    fi
    [ -n "$DEV_FRONTEND_CTR" ] ||
        die "no dev stack for $REPO (DEV_FRONTEND_CTR empty in deploy.conf): dev before prod can't be checked, so --pin refuses"
    b=$(dev_image "$DEV_BACKEND_CTR"); f=$(dev_image "$DEV_FRONTEND_CTR")
    if [ "$b" != "${BACKEND_IMAGE}:${tag}" ] || [ "$f" != "${FRONTEND_IMAGE}:${tag}" ] ||
        [ "$(dev_health "$DEV_BACKEND_CTR")" != healthy ] || [ "$(dev_health "$DEV_FRONTEND_CTR")" != healthy ]; then
        die "dev runs ${b##*:} ($(dev_health "$DEV_BACKEND_CTR")) / ${f##*:} ($(dev_health "$DEV_FRONTEND_CTR")), not ${tag}. Run deploy-dev.sh ${tag} and test in dev first"
    fi
    ok "dev runs ${tag} (backend and frontend healthy)"
}
