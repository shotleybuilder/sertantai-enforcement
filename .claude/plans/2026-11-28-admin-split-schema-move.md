# Plan: Admin Split, Step 3a (Schema Move in Dev)

**Type:** `ops` · **Title:** Admin Split, Step 3a (Schema Move in Dev) · **Issue:** #18
**Depends on:** `2026-11-28-admin-split-schema-spike` (closed, success; all 9 passed), `2026-11-28-admin-split-role-switch` (closed), Jason's `962a5c57` (restores lost migration `20251125125436`, the 5 legislation aggregate columns)

## Context

Step 2 proved the per-role `search_path` design on a scratch copy. Step 3a does it for real on the dev DB and makes the code fit: one migration set run twice (`workbench`, then `public`), DB roles per image, Oban in `workbench`, Electric as a non-owner on `public`. Decision doc §4.3 and §6 row 3a are the spec; the spike branch `spike/schema-search-path` (e9367cef, local) has working pieces to lift (`release.ex` passes, `move_part1.sql`/`move_part2.sql`).

**Aim:** the dev DB has the `workbench` / `public` / `app` / `extensions` layout, both images connect with their own role, and every migration path (dev, test, CI, release) runs the two passes.

Decided with Jason before planning:
- **Legislation drift (spike Finding 6):** resolved by `962a5c57`. The columns now come from a migration, so both passes build them; `add_if_not_exists` makes it a no-op on workbench.
- **Published copy until step 6:** a **one-off copy** of the 7 shared tables workbench → public right after the move, so the dev frontend still shows data. Step 6's first release supersedes it.

## Scope

**In:**
- `lib/ehs_enforcement/release.ex`: `migrate/0` runs the two passes, each with its `search_path` (`after_connect`, as on the spike branch); `rollback/2` and `status/0` take the prefix. **A guard:** refuse to migrate when `public` has app tables but `workbench` doesn't exist ("run the schema move first"), so the new runner can't half-migrate an unmoved DB such as prod before step 8. On an empty DB it creates the `workbench`, `extensions` and `app` schemas first.
- `lib/mix/tasks/` (new, e.g. `ehs.migrate`): a mix task calling the same runner; `mix.exs` aliases point `ecto.migrate`, `ash.migrate` and the `test` alias at it, so nothing runs a single pass by accident.
- The 4 extension migrations (`20250725083906_*`, `20250812081847_*`, `20250816070003_*`, `20251024091315_*`): `CREATE EXTENSION IF NOT EXISTS … WITH SCHEMA extensions`. A no-op on the dev DB (already present); needed so a **fresh** DB (test, CI) puts them in `extensions`, not `workbench`. The spike only tested a moved DB.
- `priv/repo/migrations/*_add_oban.exs`: `Oban.Migration.up(prefix: prefix() || "public", create_schema: false)` and the same for `down`.
- `config/config.exs`: admin Oban `prefix: "workbench"`. `config/dev.exs`: Repo username by role (`enforcement_admin` / `enforcement_tenant`, dev-only passwords); the roles' `search_path` is set on the role. `config/test.exs`: postgres user with `parameters: [search_path: …]` by role (`workbench, extensions` / `public, app, extensions`), Oban prefix for admin.
- `.github/workflows/ci.yml:76`: the two-pass task instead of `mix ecto.migrate`.
- `docker-compose.dev.yml` Electric: `enforcement_electric`, `ELECTRIC_MANUAL_TABLE_PUBLISHING=true`, `ELECTRIC_REPLICATION_STREAM_ID=default`, `?sslmode=disable` (also fixes spike Finding 3, dev Electric unhealthy).
- A move script, kept in the repo under `scripts/maintenance/schema-move/` (step 8 reuses it on prod): schemas, the 4 extensions, every table + `oban_job_state` to `workbench`, owners to `enforcement_admin`; then (after the public pass) fresh `public.consent_settings` → `app`, grants, Electric publication on the published tables, `REPLICA IDENTITY FULL`. And the one-off copy script.
- The test DB (`ehs_enforcement_test`) is dropped and rebuilt by the two passes (sandbox DB, disposable).
- Docs: decision doc §4.3/§6 (v1.6: what 3a found), CLAUDE.md "Database Configuration" (roles, schemas, which psql role to use), `docs-dev/` dev DB notes.

**Out:** 3b (`ash_archival`, legacy table drops, stale snapshots); the Publish job and releases (step 6); consent rekey (step 7); prod and `deploy-prod.sh` beyond what `release.ex` does; the frontend code (its shapes are unqualified and stay valid); `mix populate_legislation_aggregates` (Jason's, from `962a5c57`; can run after the move, before the copy).

**Image roles:** both (admin: migrations, Oban, the workbench; tenant: reads `public` as `enforcement_tenant`).
**Cross-service impact:** none in this session. Follow-ups named in the Outcome: the stack (prod roles, Electric stream id and manual publishing at step 8), `deploy-prod.sh --migrate` now runs two passes (step 8).

## Pass rule (fixed now)

1. Dev DB row counts of every table: before (in `public`) == after (in `workbench`).
2. Spike criterion 1 on the dev DB: the shared tables in `workbench` and `public` have the same constraints, indexes and FKs (only `consent_settings` differs, by design).
3. `mix ehs.migrate` (both passes) reports nothing pending in either schema; `mix ash.codegen --check` clean.
4. Admin dev server as `enforcement_admin`: an Ash read, a raw-SQL metrics refresh and an Oban job hit `workbench` only.
5. Tenant dev build as `enforcement_tenant`: reads return the copied `public` rows; a write is refused (42501).
6. Dev Electric (healthy) streams a change to `public.cases`; the dev frontend shows data via its unqualified shapes.
7. A fresh test DB built by the two passes: extensions in `extensions`, Oban tables in `workbench`, `mix test` passes in both roles (admin: 1,077-ish baseline, 0 failures; tenant: 23).
8. The guard: the runner refuses on a DB with app tables in `public` and no `workbench` (tested in ExUnit against a scratch schema layout, or on a throwaway DB).
9. Checks: no new compile warning in a changed file, `mix format --check-formatted`, credo on changed files (advisory until #19).

**The stop:** go back to Jason if a row count differs, a call-site change is needed, the move script errors partway (restore from the backup is then his go), or anything touches a DB other than `sertantai_enforcement_dev` / `ehs_enforcement_test`.

## Todos (phases of `ops`)

- ⬜ Prepare: code changes (runner + guard + mix task + aliases, extension and Oban migration edits, config by role, CI); fresh test DB; both test roles green
- ⬜ Prepare: the move script and copy script in `scripts/maintenance/schema-move/`; record dev row counts; dev DB backup (Jason's go)
- ⬜ Run: stop dev Phoenix and Electric; create the 3 roles (Jason's go); the move (Jason's go); the public pass; consent, grants, publication
- ⬜ Run: populate legislation aggregates (if Jason wants it now), then the one-off copy into `public` (Jason's go)
- ⬜ Run: dev Electric reconfigured, slot dropped and cache cleared; start the dev environment
- ⬜ Verify: pass rule 1–8 with evidence in the session doc
- ⬜ Report: decision doc v1.6, CLAUDE.md DB section, findings
- ⬜ Close

## Agents

- `summariser` (Haiku): `mix test` output (both roles), the catalog diff, Electric logs.
- No Fable agents (not asked).

## Runs that write — each Jason's go (approving the plan doesn't give it)

1. Dropping and recreating the test DB `ehs_enforcement_test` (sandbox only; listed for completeness).
2. Dev DB backup: `docker exec … pg_dump -Fc sertantai_enforcement_dev` to a file outside the repo.
3. Creating the 3 cluster-wide roles on :5434.
4. The move script on `sertantai_enforcement_dev`, and the public migration pass.
5. The one-off copy workbench → public (and `mix populate_legislation_aggregates` if wanted).
6. Recreating the dev Electric container (compose change), dropping `electric_slot_default`, clearing its cache.
7. Pushing to GitHub at close.

**Rollback:** restore backup (2) into `sertantai_enforcement_dev`, revert the config commits, recreate Electric as before.

## Checks

From the repo root: `mix test` (admin) and `ENFORCEMENT_ROLE=tenant MIX_BUILD_PATH=_build/test_tenant mix test`; `mix compile` (no new warning in a changed file); `mix format --check-formatted`; credo on changed files. Frontend: no frontend file changes, so not run (recorded). `session_index.py --check` at close.

## Time box

One working day. If the code and tests (todo 1) take most of it, suspend before the move: the dev DB is untouched until todo 3.
