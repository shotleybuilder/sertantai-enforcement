#!/usr/bin/env bash
# devkit/ci/changed-parts.sh - which parts of a repo a CI run must check (fleet master;
# session 2026-12-17-ci-optimisation). A workflow's first job runs it, and each part's job
# runs only `if: needs.changes.outputs.<part> == 'true'`. A skipped job leaves the run
# `success`, so build.sh's require_ci_green is unchanged.
#
# Usage: changed-parts.sh --workflow ci.yml <part>='<glob> <glob>...' ... [all='<glob>...']
#   Globs are git :(glob) pathspecs, as in CI_DOCS_ONLY_GLOBS: `*` stops at `/`, `**` crosses it.
#   `all` names paths whose change runs every part (e.g. '.github/**').
# Writes `<part>=true|false` per part to $GITHUB_OUTPUT (stdout when unset), and the
# reason to stderr.
#
# The rule (safe by induction): compare HEAD with the nearest first-parent ancestor that
# has a run of this workflow, crossing docs-only commits as require_ci_green does. If that
# run is completed/success, a part runs only if it changed since; a skipped part is then
# unchanged since a green run, so every green run means every part is green at HEAD.
# Every part runs on any doubt:
#   - not a push to the default branch (pull requests, manual runs; the default is
#     CI_DEFAULT_BRANCH, else the push payload's repository.default_branch, else main);
#   - the nearest run failed, was cancelled or is still running;
#   - no run within 50 commits, or the history is too shallow;
#   - gh or git fails;
#   - a changed path in `all`, or in no part at all.
set -uo pipefail

WF="" ; declare -a NAMES=() ; declare -A GLOBS=() ; ALL=""
while [ $# -gt 0 ]; do
  case "$1" in
    --workflow) WF=${2:?--workflow <file>}; shift 2 ;;
    all=*) ALL=${1#all=}; shift ;;
    *=*) n=${1%%=*}; NAMES+=("$n"); GLOBS[$n]=${1#*=}; shift ;;
    *) echo "changed-parts.sh: unknown argument: $1" >&2; exit 2 ;;
  esac
done
[ -n "$WF" ] && [ ${#NAMES[@]} -gt 0 ] || { sed -n '2,12p' "$0" >&2; exit 2; }

OUT=${GITHUB_OUTPUT:-/dev/stdout}
emit() { # <true|false for every part> <reason>
  local n; for n in "${NAMES[@]}"; do echo "$n=$1" >> "$OUT"; done
  echo "changed-parts: every part $([ "$1" = true ] && echo runs || echo is skipped): $2" >&2
  exit 0
}
all() { emit true "$1"; }

# The default branch: CI_DEFAULT_BRANCH if set, else the push payload's
# repository.default_branch (so a repo whose default is `master` is read right), else main.
default_branch() {
  [ -n "${CI_DEFAULT_BRANCH:-}" ] && { echo "$CI_DEFAULT_BRANCH"; return; }
  local b=""
  [ -f "${GITHUB_EVENT_PATH:-}" ] && b=$(grep -o '"default_branch": *"[^"]*"' "$GITHUB_EVENT_PATH" | head -1 | sed 's/.*: *"\(.*\)"/\1/')
  echo "${b:-main}"
}
DEFAULT_REF="refs/heads/$(default_branch)"
[ "${GITHUB_EVENT_NAME:-}" = push ] || all "event ${GITHUB_EVENT_NAME:-none}, not a push"
[ "${GITHUB_REF:-}" = "$DEFAULT_REF" ] || all "ref ${GITHUB_REF:-none}, not $DEFAULT_REF"
head=$(git rev-parse --verify -q "${GITHUB_SHA:-HEAD}^{commit}") || all "git can't read HEAD"

# pathspecs <globs>: prints one :(glob) pathspec per glob, never expanded by the shell
pathspecs() { local -a g=(); local x; read -r -a g <<< "$1"; for x in "${g[@]}"; do printf ':(glob)%s\n' "$x"; done; }

base=""
ancestors=$(git rev-list --first-parent --max-count=50 "$head") || all "git rev-list failed"
for c in $(tail -n +2 <<< "$ancestors"); do
  state=$(gh run list --commit "$c" --workflow "$WF" --limit 1 --json status,conclusion \
    -q '.[0] | "\(.status)/\(.conclusion)"') || all "gh failed reading the run for ${c:0:7}"
  state=${state:-null/null}
  [ "$state" = null/null ] && continue
  [ "$state" = completed/success ] || all "the nearest run (${c:0:7}) is $state"
  base=$c; break
done
[ -n "$base" ] || all "no run within the $(( $(wc -l <<< "$ancestors") - 1 )) commits before ${head:0:7}"

changed=$(git diff --name-only "$base" "$head") || all "git diff failed"
[ -n "$changed" ] || emit false "nothing changed since ${base:0:7}'s green run"

if [ -n "$ALL" ]; then
  mapfile -t ps < <(pathspecs "$ALL")
  hit=$(git diff --name-only "$base" "$head" -- "${ps[@]}") || all "git diff failed"
  [ -z "$hit" ] || all "$(head -1 <<< "$hit") changed since ${base:0:7}"
fi

# A changed path outside every part could be anything CI checks: run everything.
declare -a every=()
for n in "${NAMES[@]}"; do mapfile -t ps < <(pathspecs "${GLOBS[$n]}"); every+=("${ps[@]}"); done
excl=(); for p in "${every[@]}"; do excl+=(":(exclude,${p#:(}"); done
# Docs-only paths are no part's: CI skips docs-only pushes, and docs never need a check.
# The set is the repo's copy of the deploy lib (devkit/deploy/lib.sh), unless the env gives it.
if [ -z "${CI_DOCS_ONLY_GLOBS:-}" ] && [ -f scripts/deployment/lib.sh ]; then
  CI_DOCS_ONLY_GLOBS=$(sed -nE 's/^CI_DOCS_ONLY_GLOBS="([^"]*)".*/\1/p' scripts/deployment/lib.sh)
fi
if [ -n "${CI_DOCS_ONLY_GLOBS:-}" ]; then
  mapfile -t ps < <(pathspecs "$CI_DOCS_ONLY_GLOBS"); for p in "${ps[@]}"; do excl+=(":(exclude,${p#:(}"); done
fi
stray=$(git diff --name-only "$base" "$head" -- . "${excl[@]}") || all "git diff failed"
[ -z "$stray" ] || all "$(head -1 <<< "$stray") is in no part"

summary=""
for n in "${NAMES[@]}"; do
  mapfile -t ps < <(pathspecs "${GLOBS[$n]}")
  if git diff --quiet "$base" "$head" -- "${ps[@]}"; then v=false; else
    [ $? = 1 ] || all "git diff failed"; v=true; fi
  echo "$n=$v" >> "$OUT"; summary+=" $n=$v"
done
echo "changed-parts: since ${base:0:7}'s green run:$summary" >&2
