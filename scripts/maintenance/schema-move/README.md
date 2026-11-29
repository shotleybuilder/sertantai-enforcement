# The schema move

Moves an enforcement database from the old single-schema layout (everything in
`public`) to the split layout in `docs-dev/architecture/admin-production-split.md`
§4.3:

| Schema | Holds | Role |
|---|---|---|
| `workbench` | the admin working copy: every table, Oban, `schema_migrations` | `enforcement_admin` (owner) |
| `public` | the published copy, built fresh by the migrations | `enforcement_tenant` and `enforcement_electric` read the shared tables |
| `app` | tenant-owned writes (`consent_settings`) | `enforcement_tenant` reads and writes |
| `extensions` | citext, pg_trgm, uuid-ossp, pg_stat_statements | everyone has `USAGE` |

Dev ran it in session `2026-11-28-admin-split-schema-move` (#18 step 3a). Prod
runs it at step 8, each step with Jason's go.

## Order

Stop everything connected to the database first (Phoenix, Electric, psql).
Take a `pg_dump -Fc` backup. Then, with `PSQL` a superuser psql on the database:

1. `PSQL -v admin_pw=… -v tenant_pw=… -v electric_pw=… -f 01-roles.sql`: the three roles and their `search_path`s (cluster-wide, idempotent).
2. `PSQL -v db=<database> -f 02-move.sql`: schemas, extensions, every table and Oban's enum into `workbench`; drops the old Electric publication. One transaction; it refuses the wrong database or an already-moved one.
3. The public migration pass, as `enforcement_admin`: `mix ehs.migrate` (dev) or `bin/ehs_enforcement eval 'EhsEnforcement.Release.migrate'` (release). The workbench pass runs nothing; the public pass builds the published tables.
4. `PSQL -v db=<database> -v stream_id=<ELECTRIC_REPLICATION_STREAM_ID> -f 03-publish.sql`: consent to `app`, the grants, Electric's publication and `REPLICA IDENTITY FULL`.
5. **Dev only:** `PSQL -v db=sertantai_enforcement_dev -f 04-copy-dev.sql` copies the seven shared tables into `public` until step 6's first real release. Prod's `public` is filled only by the Publish job.
6. Electric: drop its old slot (`electric_slot_<stream id>`) and clear its cache, then start it as `enforcement_electric` with `ELECTRIC_MANUAL_TABLE_PUBLISHING=true`.

`PSQL -v schema=<schema> -f rowcounts.sql` lists exact row counts, for the before-and-after check.

**Rollback:** restore the backup over the database.
