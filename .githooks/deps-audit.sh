#!/usr/bin/env bash
# mix deps.audit, ignoring the advisory IDs in .deps-audit-ignore (one per line;
# # starts a comment). The pre-push hook and CI both run this script.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ids=""
if [ -f "$ROOT/.deps-audit-ignore" ]; then
    ids=$(grep -v '^[[:space:]]*#' "$ROOT/.deps-audit-ignore" | awk '{print $1}' | sed '/^$/d' | paste -sd, - || true)
fi
cd "$ROOT"
if [ -n "$ids" ]; then
    exec mix deps.audit --ignore-advisory-ids="$ids"
else
    exec mix deps.audit
fi
