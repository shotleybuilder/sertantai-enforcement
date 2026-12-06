# prod-copy: the dev working copy into prod (admin split 8d)

Prod's enforcement data is dev's `workbench` (Jason, 2026-12-04). These two scripts are the copy, written after the first 8d attempt (2026-12-06; session `2026-12-06-cutover-fixes`), which ran them by hand and found two gaps: the dump carried dev's release history (so prod's first release was incremental), and `docker exec -i` swallowed a script fed on stdin.

| Step | Where | What |
|---|---|---|
| 1 | dev machine | `docker stop` the dev enforcement admin and tenant (no other connection may be open) |
| 2 | dev machine | `dump.sh OUT_DIR`, then restart the dev containers |
| 3 | dev → prod | `scp` OUT_DIR to the server (`restore.sh` checks the sha256s) |
| 4 | prod | fresh dumps of `sertantai_enforcement_prod` (and the legacy DB) into `~/backups`; the enforcement containers stopped |
| 5 | prod | `restore.sh DUMP_DIR` (drops and recreates the DB, restores, runs the post-checks) |
| 6 | prod | stack: `enforcement-roles.sh verify`; then `deploy-prod.sh --pull`, `--backup-db`, `--pin`, `--migrate` |

What the dump leaves out: the data of `public` and `app` (prod publishes its own), Oban's jobs and peers, and `workbench.release*` (the release history: prod's first release must be a full one). It keeps every schema's structure, owners and grants, and `public.schema_migrations`' rows.

`scripts/deployment/rehearse-cutover.sh` runs steps 1, 2 and 5 against a throwaway Postgres, then a full release, before any prod run.
