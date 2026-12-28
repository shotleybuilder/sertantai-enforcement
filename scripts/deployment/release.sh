#!/usr/bin/env bash
#
# release.sh - cut a release: bump the version, update the changelog, commit and
# tag. Does not push, build or deploy (the deploy process: the devkit plugin's
# skills/deploy/process.md). The fleet master is sertantai-hub/devkit/deploy/release.sh;
# each repo keeps a byte-identical copy at scripts/deployment/release.sh, next to
# lib.sh, and its version files in deploy.conf (VERSION_MIX, VERSION_PACKAGES).
#
# Usage:
#   scripts/deployment/release.sh X.Y.Z               # final release
#   scripts/deployment/release.sh X.Y.Z-rc.N          # release candidate
#   scripts/deployment/release.sh X.Y.Z --any-branch  # rehearsal on a throwaway branch (then delete)
#
# Releases of X.Y are cut from release/X.Y once that branch exists, otherwise from
# $RELEASE_BRANCH (main).
#
# What it does:
#   1. Refuses unless: valid semver; a clean tree; the right branch (--any-branch
#      skips this); tag vX.Y.Z doesn't exist; the version files agree now; and, for a
#      final release, CHANGELOG.md has entries under [Unreleased]; and no advisory
#      in the locked dependencies (require_no_advisories, the hub's audit.sh).
#   2. Prints the commits since the previous tag, as material for the changelog.
#   3. Sets the version in $VERSION_MIX and each $VERSION_PACKAGES file (and its lockfile).
#   4. Final releases only: CHANGELOG.md "Unreleased" becomes "[X.Y.Z] - date".
#      Release candidates leave the changelog alone.
#   5. Commits "chore(release): vX.Y.Z" and creates the annotated tag vX.Y.Z.
#
# From sertantai-compliance's scripts/release.sh (2026-09), made generic.
set -euo pipefail

# shellcheck source=lib.sh
source "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/lib.sh"
cd "$PROJECT_ROOT"

VERSION=""
ANY_BRANCH=false
for arg in "$@"; do
    case "$arg" in
        --any-branch) ANY_BRANCH=true ;;
        -h | --help)
            sed -n '2,26p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
            exit 0
            ;;
        -*) die "unknown option: $arg" ;;
        *)
            [ -z "$VERSION" ] || die "one version only"
            VERSION="$arg"
            ;;
    esac
done

[ -n "$VERSION" ] || die "usage: $0 X.Y.Z[-rc.N] [--any-branch]"
[[ "$VERSION" =~ $SEMVER_RE ]] || die "version must be X.Y.Z or X.Y.Z-rc.N (got '$VERSION')"
TAG="v$VERSION"
IS_RC=false
[[ "$VERSION" == *-rc.* ]] && IS_RC=true

# -- Preconditions ---------------------------------------------------------------
[ -z "$(git status --porcelain)" ] || die "working tree not clean; commit or stash first"

BRANCH="$(git rev-parse --abbrev-ref HEAD)"
BASE="${VERSION%%-*}" # 0.1.2-rc.1 -> 0.1.2
LINE="${BASE%.*}"     # 0.1.2 -> 0.1
LINE_BRANCH="release/$LINE"
if [ "$ANY_BRANCH" = false ]; then
    if [ "$BRANCH" = "$RELEASE_BRANCH" ]; then
        if git rev-parse -q --verify "refs/heads/$LINE_BRANCH" > /dev/null ||
            git rev-parse -q --verify "refs/remotes/origin/$LINE_BRANCH" > /dev/null; then
            die "$LINE_BRANCH exists, so $LINE releases are cut from it, not $RELEASE_BRANCH"
        fi
    elif [ "$BRANCH" != "$LINE_BRANCH" ]; then
        die "$VERSION is cut from $LINE_BRANCH (or $RELEASE_BRANCH before that branch exists), not '$BRANCH'; use --any-branch only to rehearse"
    fi
fi

git rev-parse -q --verify "refs/tags/$TAG" > /dev/null && die "tag $TAG already exists"

CURRENT=$(release_version) || exit 1
[ -f CHANGELOG.md ] || die "no CHANGELOG.md (Keep a Changelog, with a ## [Unreleased] section)"

UNRELEASED_NOTES="$(awk '/^## \[Unreleased\]/{f=1;next} /^## \[/{f=0} f' CHANGELOG.md | grep -E '^- ' || true)"
if [ "$IS_RC" = false ] && [ -z "$UNRELEASED_NOTES" ]; then
    die "CHANGELOG.md has no entries under [Unreleased]; write the release notes first"
fi

# Advisories: what CI's deps.get would refuse, refused before anything is written.
require_no_advisories

# -- Material ----------------------------------------------------------------------
PREV_TAG="$(git describe --tags --abbrev=0 --match 'v*' 2> /dev/null || true)"
RANGE="${PREV_TAG:+$PREV_TAG..}HEAD"
info "Releasing $REPO $TAG (current $CURRENT, previous tag: ${PREV_TAG:-none})"
info "Commits since ${PREV_TAG:-the start} (check the changelog covers what matters):"
git log --no-merges --format='  %h %s' "$RANGE" | grep -vE ' (docs|chore|session)(\(|:)' | head -60 || true
echo

# -- Bump versions -----------------------------------------------------------------
FILES=("$VERSION_MIX")
sed -i -E "0,/^([[:space:]]*version: )\"[^\"]+\"/s//\1\"$VERSION\"/" "$VERSION_MIX"
for p in $VERSION_PACKAGES; do
    (cd "$(dirname "$p")" && npm version "$VERSION" --no-git-tag-version --allow-same-version > /dev/null)
    FILES+=("$p")
    lock="$(dirname "$p")/package-lock.json"
    [ -f "$lock" ] && FILES+=("$lock")
done
NEW=$(release_version) || die "version bump failed"
[ "$NEW" = "$VERSION" ] || die "version bump failed (now $NEW)"
ok "$VERSION_MIX${VERSION_PACKAGES:+ and $VERSION_PACKAGES} → $VERSION"

# -- Changelog (final releases only) -----------------------------------------------
if [ "$IS_RC" = false ]; then
    TODAY="$(date -u +%Y-%m-%d)"
    sed -i "0,/^## \[Unreleased\]/s//## [Unreleased]\n\n## [$VERSION] - $TODAY/" CHANGELOG.md
    FILES+=(CHANGELOG.md)
    ok "CHANGELOG.md: Unreleased → [$VERSION] - $TODAY"
    NOTES="$(awk -v v="$VERSION" '$0 ~ "^## \\[" v "\\]"{f=1;next} /^## \[/{f=0} f' CHANGELOG.md)"
else
    NOTES="Release candidate. Notes so far (CHANGELOG.md, Unreleased):
$UNRELEASED_NOTES"
fi

# -- Commit and tag ----------------------------------------------------------------
git add -- "${FILES[@]}"
git commit -q -m "chore(release): $TAG" -- "${FILES[@]}"
git tag -a "$TAG" -m "$REPO $TAG" -m "$NOTES"
ok "committed and tagged $TAG"

cat << EOF

Next (the deploy process, skills/deploy/process.md; each is Jason's go):
  git push origin $BRANCH && git push origin $TAG   # CI must pass on the tag's commit
  scripts/deployment/build.sh                       # build tag <date>-<sha>, labelled $VERSION
EOF
