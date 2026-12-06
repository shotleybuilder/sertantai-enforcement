#!/usr/bin/env bash
#
# dump.sh - dump the dev working copy for prod (admin split 8d; Finding 8 of the
# first attempt). Run on the dev machine, with the dev enforcement containers
# stopped (the caller stops and restarts them).
#
# Usage: scripts/maintenance/prod-copy/dump.sh OUT_DIR [PG_CTR] [DB]
#   PG_CTR  default sertantai_enforcement_postgres
#   DB      default sertantai_enforcement_dev
#
# Writes to OUT_DIR:
#   enf.dump          every schema's structure, owners and grants; the data of
#                     workbench only, without Oban's jobs and peers and WITHOUT
#                     the release history (workbench.release*): prod's first
#                     release must be a full one, not one incremental to dev's
#   enf-pubmig.dump   public.schema_migrations' rows (so --migrate is a no-op)
#   workbench-rowcounts.txt, live-notices.txt, rowcounts.sql (for restore.sh), SHA256SUMS
set -euo pipefail

OUT="${1:?usage: dump.sh OUT_DIR [PG_CTR] [DB]}"
CTR="${2:-sertantai_enforcement_postgres}"
DB="${3:-sertantai_enforcement_dev}"
HERE="$(cd "$(dirname "$0")" && pwd)"
ROWCOUNTS="${HERE}/../schema-move/rowcounts.sql"

mkdir -p "$OUT"
chmod 700 "$OUT"

busy=$(docker exec "$CTR" psql -U postgres -d "$DB" -Atc \
    "SELECT count(*) FROM pg_stat_activity WHERE datname = current_database() AND pid <> pg_backend_pid()" < /dev/null)
[ "$busy" = 0 ] || { echo "✗ ${busy} other connection(s) to ${DB}: stop the dev writers first" >&2; exit 1; }

docker exec "$CTR" pg_dump -U postgres -Fc -d "$DB" \
    --exclude-table-data='public.*' --exclude-table-data='app.*' \
    --exclude-table-data='workbench.oban_jobs' --exclude-table-data='workbench.oban_peers' \
    --exclude-table-data='workbench.release*' > "${OUT}/enf.dump"
docker exec "$CTR" pg_dump -U postgres -Fc -a -t public.schema_migrations -d "$DB" > "${OUT}/enf-pubmig.dump"

docker exec -i "$CTR" psql -U postgres -d "$DB" -v schema=workbench -At -F' ' < "$ROWCOUNTS" > "${OUT}/workbench-rowcounts.txt"
docker exec "$CTR" psql -U postgres -d "$DB" -Atc \
    "SELECT count(*) FROM workbench.notices WHERE archived_at IS NULL" < /dev/null > "${OUT}/live-notices.txt"

cp "$ROWCOUNTS" "${OUT}/rowcounts.sql"
(cd "$OUT" && sha256sum enf.dump enf-pubmig.dump rowcounts.sql > SHA256SUMS)
echo "✓ dumped ${DB} to ${OUT} ($(du -h "${OUT}/enf.dump" | cut -f1); live notices $(cat "${OUT}/live-notices.txt"))"
