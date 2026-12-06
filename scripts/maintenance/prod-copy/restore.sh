#!/usr/bin/env bash
#
# restore.sh - recreate the enforcement prod database from dump.sh's files and
# check it (admin split 8d). Run where PG_CTR runs: on the prod server, or in the
# dev rehearsal against a throwaway Postgres. The roles enforcement_admin and
# enforcement_tenant must exist (schema-move/01-roles.sql; stack's
# enforcement-roles.sh in prod).
#
# Usage: restore.sh DUMP_DIR [PG_CTR] [DB]
#   PG_CTR  default shared_postgres
#   DB      default sertantai_enforcement_prod
#
# DROPS DB. Take a fresh dump of it first (the caller's step).
# Every psql reads /dev/null: `docker exec -i` would otherwise swallow the rest of
# a script fed on stdin (first attempt, 2026-12-06).
set -euo pipefail

DIR="${1:?usage: restore.sh DUMP_DIR [PG_CTR] [DB]}"
CTR="${2:-shared_postgres}"
DB="${3:-sertantai_enforcement_prod}"
cd "$DIR"

sha256sum -c SHA256SUMS

P() { docker exec "$CTR" psql -U postgres -v ON_ERROR_STOP=1 "$@" < /dev/null; }
Q() { docker exec "$CTR" psql -U postgres -d "$DB" -v ON_ERROR_STOP=1 -At "$@" < /dev/null; }

busy=$(P -Atc "SELECT count(*) FROM pg_stat_activity WHERE datname = '${DB}'")
[ "$busy" = 0 ] || { echo "✗ ${busy} connection(s) to ${DB}: stop the enforcement containers first" >&2; exit 1; }

P -c "DROP DATABASE IF EXISTS ${DB}"
P -c "CREATE DATABASE ${DB} TEMPLATE template0"
P -c "REVOKE CONNECT ON DATABASE ${DB} FROM PUBLIC"
P -c "GRANT CONNECT ON DATABASE ${DB} TO enforcement_admin, enforcement_tenant"
docker exec -i "$CTR" pg_restore -U postgres --exit-on-error --single-transaction -d "$DB" < enf.dump
docker exec -i "$CTR" pg_restore -U postgres --exit-on-error -a -d "$DB" < enf-pubmig.dump
echo "✓ restored"

# -- Post-checks: any failure exits non-zero ----------------------------------------
fail() { echo "✗ $*" >&2; exit 1; }
docker exec -i "$CTR" psql -U postgres -d "$DB" -v schema=workbench -At -F' ' < rowcounts.sql > restored-rowcounts.txt
grep -vE '^(oban_jobs|oban_peers|releases|release_items|release_holds) ' workbench-rowcounts.txt > want.txt
grep -vE '^(oban_jobs|oban_peers|releases|release_items|release_holds) ' restored-rowcounts.txt > got.txt
diff want.txt got.txt > /dev/null || { diff want.txt got.txt; fail "workbench row counts differ from the dump"; }
echo "✓ workbench row counts equal the dump's"

[ "$(Q -c "SELECT count(*) FROM workbench.notices WHERE archived_at IS NULL")" = "$(cat live-notices.txt)" ] ||
    fail "live notices differ"
[ "$(Q -c "SELECT (SELECT count(*) FROM workbench.releases) + (SELECT count(*) FROM workbench.release_items) + (SELECT count(*) FROM workbench.release_holds) + (SELECT count(*) FROM workbench.oban_jobs)")" = 0 ] ||
    fail "release history or Oban jobs came across"
[ "$(Q -c "SELECT count(*) FROM information_schema.tables WHERE table_schema = 'public' AND table_type = 'BASE TABLE'")" = 22 ] ||
    fail "public doesn't have 22 tables"
[ "$(Q -c "SELECT count(*) FROM public.schema_migrations")" -gt 0 ] || fail "public.schema_migrations is empty"
[ "$(Q -c "SELECT count(*) FROM pg_extension e JOIN pg_namespace n ON n.oid = e.extnamespace WHERE n.nspname = 'extensions'")" = 4 ] ||
    fail "the four extensions aren't in extensions"
[ "$(Q -c "SELECT has_schema_privilege('enforcement_tenant','extensions','USAGE') AND has_table_privilege('enforcement_tenant','public.cases','SELECT') AND has_schema_privilege('enforcement_admin','workbench','CREATE')")" = t ] ||
    fail "role privileges"
echo "✓ post-checks pass (live notices $(cat live-notices.txt); no release history; public 22 tables)"
