#!/usr/bin/env bash
# raw-colours.sh - list Tailwind palette classes that bypass the design kit's tokens.
#
# Usage: devkit/design/raw-colours.sh <file>...
#   e.g. from an app's frontend/ (the hub's own list, in its pre-commit and CI):
#   ../devkit/design/raw-colours.sh $(git ls-files 'src/*.svelte' 'src/*.ts' 'src/*.css' \
#        | grep -vE '\.test\.ts$|^src/lib/sertantai/')
#   (a git pathspec's * crosses directories; 'src/**/x' would skip files directly in src/).
#   The hub runs it as `npm run check:colours` (frontend/package.json).
# Prints file:line: class for each hit and exits 1 if there are any, 0 if none.
# Hits: (bg|text|border|ring|…)-<palette>-<shade> and -white / -black, with any
# variant prefixes (hover:, dark:, md:…) and an opacity suffix (/50). Use the
# tokens instead (devkit/design/README.md; skill sertantai:frontend-design).
# A whole file is exempt when it has a line with
#   sertantai-design: allow-raw: <reason>
# (a reason is required; the hub allows it only on the plan pages' own colours).
set -uo pipefail

RE='(?<![\w-])(?:[a-z0-9-]+:)*(?:bg|text|border(?:-[trblxyse])?|ring(?:-offset)?|outline|divide|from|via|to|fill|stroke|placeholder|accent|caret|decoration|shadow)-(?:(?:slate|gray|zinc|neutral|stone|red|orange|amber|yellow|lime|green|emerald|teal|cyan|sky|blue|indigo|violet|purple|fuchsia|pink|rose)-(?:50|[1-9]00|950)|white|black)(?:/\d+)?(?![\w-])'
MARK='sertantai-design: allow-raw: *[^ *>-]'

hits=0
for f in "$@"; do
  [ -f "$f" ] || continue
  grep -qE "$MARK" "$f" && continue
  out=$(grep -noP "$RE" "$f") || continue
  while IFS= read -r line; do
    printf '%s:%s\n' "$f" "${line/:/: }"
    hits=$((hits + 1))
  done <<< "$out"
done
if [ $hits -gt 0 ]; then
  echo "raw-colours: $hits palette class(es) bypass the design kit's tokens (devkit/design/README.md)" >&2
  exit 1
fi
exit 0
