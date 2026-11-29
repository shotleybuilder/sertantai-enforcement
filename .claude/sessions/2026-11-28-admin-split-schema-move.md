---
session: Admin Split, Step 3a (Schema Move in Dev)
type: ops
status: closed
opened: 2026-11-28
closed: 2026-11-29
plan: .claude/plans/2026-11-28-admin-split-schema-move.md
issue: "#18"
outcome: success
topics: [dev-stack, deploy]
summary: >
  The dev DB now has the split layout: the data in workbench, a published copy in public (a one-off dev copy until step 6),
  consent in app, the four extensions in extensions; each image connects with its own role, and every migration path runs two passes.
  A fresh DB and a real relationship load showed two places where AshPostgres names public itself (codegen'd references, lateral-join subqueries); both are fixed and tested.
  Pass rule 1-9 PASS; the browser look at the dev frontend is deferred.
decisions:
  - what: The 5 drifted legislation columns are a lost migration, restored
    why: "Migration 20251125125436 ran in dev from a nested repo removed the same day; Jason restored it (962a5c57) with add_if_not_exists"
    result: Both passes build the columns; aggregates populated before the copy
  - what: A one-off dev copy of the 7 shared tables into public, until step 6
    why: Electric and the dev frontend read public; an empty published copy would blank dev for several sessions
    result: 04-copy-dev.sql, refuses any database not named *_dev
  - what: Rehearse the move on a scratch restore before the real run
    why: 03-publish.sql and 04-copy-dev.sql were new
    result: The rehearsal and the real run gave the same output at every step
  - what: The repo's default_prefix follows the image; codegen pins it to public
    why: "AshPostgres's lateral-join subqueries name default_prefix explicitly; with workbench at codegen it would drop and re-add every foreign key"
    result: "config :repo_default_prefix; mix.exs alias; SchemaPrefixTest"
lessons:
  - "A moved DB hides what a fresh one shows: the workbench pass on a moved DB runs nothing, so literal prefixes in migrations only fail on a fresh build (test, CI, prod)"
  - "AshPostgres doesn't leave every query to search_path: set_subquery_prefix uses the repo's default_prefix"
  - "A codegen check that passes right after editing its own alias may not have run: re-check by running it again"
  - "mix tasks that boot the app (populate_*) also boot Oban: check that no job is available before running one against a real DB"
  - "Dev Electric's 'unhealthy' was its healthcheck (an _electric_metadata shape, 400) as much as ssl; /v1/health is the check"
artifacts:
  - lib/ehs_enforcement/release.ex, lib/mix/tasks/ehs.migrate.ex, lib/ehs_enforcement/repo.ex
  - config/config.exs, config/dev.exs, config/test.exs, mix.exs, .github/workflows/ci.yml, docker-compose.dev.yml
  - priv/repo/migrations (26 literal prefixes stripped; extensions WITH SCHEMA extensions; add_oban.exs prefix)
  - test/ehs_enforcement/release_test.exs, test/ehs_enforcement/schema_prefix_test.exs
  - scripts/maintenance/schema-move/ (01-roles, 02-move, 03-publish, 04-copy-dev, rowcounts, README)
  - docs-dev/architecture/admin-production-split.md (v1.6), CLAUDE.md (schemas and roles), docs-dev/DEVELOPMENT_WORKFLOW.md
  - .claude/plans/2026-11-28-admin-split-schema-move.md
  - "~/Backups/sertantai-enforcement/sertantai_enforcement_dev-2026-11-28-pre-schema-move.dump (outside the repo)"
enables:
  - "#18 step 3b: ash_archival, the legacy table drops, the stale snapshots"
  - "#18 step 5: the frontend split (takes the admin scrape-sessions shape, Finding 4)"
  - "#18 step 8: the prod move reuses scripts/maintenance/schema-move/"
---

# Session: Admin Split, Step 3a (Schema Move in Dev) (CLOSED)

## Problem

Step 2 proved the per-role `search_path` design on a scratch copy (all 9 criteria). Step 3a does it for real on the dev DB and makes the code fit: one migration set run twice (`workbench`, then `public`), a DB role per image, Oban in `workbench`, Electric as a non-owner on `public`. The spec is decision doc §4.3 and §6 row 3a; the spike branch `spike/schema-search-path` (e9367cef, local) has pieces to lift.
Plan: `~/.claude/plans/greedy-wobbling-yao.md`, approved 2026-11-28.

Decided with Jason before planning:
- **Legislation drift (spike Finding 6):** resolved by his `962a5c57`, which restores the lost migration `20251125125436` (`add_if_not_exists`), so both passes build the 5 columns.
- **Published copy until step 6:** a one-off copy of the 7 shared tables workbench → public right after the move, so the dev frontend still shows data. Step 6's first release supersedes it.

## Todo

- ✅ Prepare: code changes (runner + guard + mix task + aliases, extension and Oban migration edits, config by role, CI); fresh test DB; both test roles green
- ✅ Prepare: the move script and copy script in `scripts/maintenance/schema-move/`; record dev row counts; dev DB backup (Jason's go)
- ✅ Run: stop dev Phoenix and Electric; create the 3 roles (Jason's go); the move (Jason's go); the public pass; consent, grants, publication
- ✅ Run: populate legislation aggregates (if Jason wants it now), then the one-off copy into `public` (Jason's go)
- ✅ Run: dev Electric reconfigured, slot dropped and cache cleared; start the dev environment
- ✅ Verify: pass rule 1–8 with evidence in the session doc
- ✅ Report: decision doc v1.6, CLAUDE.md DB section, findings
- ✅ Close

## Pass rule (fixed)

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

## Scope

- **In:**
  - `lib/ehs_enforcement/release.ex`: two passes, each with its `search_path`; prefix-aware `rollback/2` and `status/0`; a guard against an unmoved DB; schemas created first on an empty DB.
  - A new mix task (`ehs.migrate`) on the same runner; `mix.exs` aliases (`ecto.migrate`, `ash.migrate`, `test`) point at it.
  - The 4 extension migrations: `WITH SCHEMA extensions`. `add_oban.exs`: the prefix.
  - `config/config.exs` (admin Oban prefix), `config/dev.exs` (Repo user by role), `config/test.exs` (`search_path` by role).
  - `.github/workflows/ci.yml` (the two-pass task), `docker-compose.dev.yml` (Electric as `enforcement_electric`, manual publishing, stream id, `sslmode=disable`).
  - `scripts/maintenance/schema-move/` (the move and the one-off copy); the test DB rebuild.
  - Docs: decision doc v1.6, CLAUDE.md DB section, `docs-dev/` dev DB notes.
- **Out:** 3b (`ash_archival`, legacy drops, stale snapshots); the Publish job and releases (step 6); the consent rekey (step 7); prod and `deploy-prod.sh` beyond `release.ex`; the frontend code; `mix populate_legislation_aggregates` itself (Jason's, from `962a5c57`).
- **Image roles:** both.
- **Cross-service:** none in this session. Follow-ups for the Outcome: the stack (prod roles, Electric stream id and manual publishing at step 8); `deploy-prod.sh --migrate` now runs two passes.

**Runs that write, each Jason's go:**
1. Drop and rebuild the test DB `ehs_enforcement_test`.
2. Dev DB backup (`docker exec … pg_dump -Fc`) to a file outside the repo.
3. Creating the 3 roles on :5434.
4. The move script and the public migration pass on `sertantai_enforcement_dev`.
5. The one-off copy (and `mix populate_legislation_aggregates`, if wanted).
6. Recreating dev Electric, dropping `electric_slot_default`, clearing its cache.
7. Pushing to GitHub at close.

**Rollback:** restore backup (2), revert the config commits, recreate Electric as before.

## Dependencies

- ✅ `2026-11-28-admin-split-schema-spike` (closed, success)
- ✅ `2026-11-28-admin-split-role-switch` (closed)
- ✅ `962a5c57` (the restored legislation aggregates migration)

## Parking list

- ✅ Taken into the decision doc v1.6 §4.3 (so dropped from here): Step 6 (Publish): inside `SET LOCAL search_path = public, extensions`, AshPostgres's own subqueries still use the admin `default_prefix` (`workbench`), so the Publish job must not load relationships or aggregates, or must set the prefix on them (Finding 2). Goes to the decision doc.

## Todo 1: code and tests (done 2026-11-29, `9a9389cc`)

- Test DB dropped and rebuilt by `mix ehs.migrate`: `[workbench] ran 68`, `[public] ran 68`.
- `mix test` (admin): **1,087 passed**, 272 skipped, 24 excluded, exit 0 (baseline 1,077 + 10 new). Tenant: **31 passed**, 1,352 excluded, exit 0 (23 + 8).
- `SchemaPrefixTest` with `:repo_default_prefix` set back to `"public"`: both tests fail (the lateral-join load returns no cases), so it catches Finding 2.
- `mix ash.codegen --check` exit 0 (with the pin; 9 pending files without it). Format clean; no warning in a changed file; credo on the changed lib/test files (consistency checks off, they crash until #19): no issues.
- Dev DB backup: `~/Backups/sertantai-enforcement/sertantai_enforcement_dev-2026-11-28-pre-schema-move.dump` (24.7 MB, 30 tables' data).

## Todos 2–4: scripts, rehearsal, the move (2026-11-29)

- Scripts in `scripts/maintenance/schema-move/` (`20ceb0d2`): `01-roles.sql`, `02-move.sql`, `03-publish.sql`, `04-copy-dev.sql` (refuses any DB not named `*_dev`: checked), `rowcounts.sql`, README.
- Jason's go (2026-11-29): rehearse on a scratch restore, then the real move; populate the aggregates before the copy.
- **Rehearsal** on `enforcement_move_rehearsal` (restored from the backup; counts identical to dev): `02-move` left only the 3 org functions in `public`; `mix ehs.migrate` as `enforcement_admin`: `[workbench] ran 0`, `[public] ran 68`; `03-publish`: 7 tables in `electric_publication_default`, app 1 / public 29 / workbench 30 tables; aggregates populated; copy; workbench counts = before except `oban_peers` 0 → 1; catalog diff clean except `consent_settings` (in `app`). Dropped.
- **Real run** on `sertantai_enforcement_dev`, dev Electric stopped, 0 other connections: the same outputs at every step. Oban's job states before and after: 13 completed, 63,691 discarded, none available, so booting the app for the aggregates task ran no job.
- `oban_peers` 0 → 1 is the live peer row of the Oban that `mix populate_legislation_aggregates` booted (as `enforcement_admin`, so in `workbench`): not data.
- Extensions: citext, pg_stat_statements, pg_trgm, uuid-ossp all in `extensions`. `public.legislation`: 4 rows with `total_offences > 0`, the same as workbench.
- `electric_slot_default` dropped; dev Electric recreated as `enforcement_electric`, manual publishing, stream id `default`, `sslmode=disable`.

## Todos 5–6: Electric and verification (2026-11-29)

Dev Electric recreated (`cfbe6db5`): log "Connected to Postgres", status `active`, healthy (the old healthcheck asked for an `_electric_metadata` shape, which returns 400; it now uses `/v1/health`). Phoenix and the frontend are started from Jason's terminal tabs (`sert-enf-start` opens desktop tabs), so the checks below use `mix run` scripts (scratchpad `rule4_admin.exs`, `rule5_tenant.exs`, `rule5c.exs`). A marker row, case `0001044e-…`, has `updated_at` one second later in `public` (…:25) than in `workbench` (…:24), so a read shows which schema it came from.

| # | Result | Evidence |
|---|---|---|
| 1 | PASS | `rowcounts.sql`: workbench after == public before for all 30 tables, except `oban_peers` 0 → 1 (Oban's live peer row) |
| 2 | PASS | Catalog diff (columns with types, defaults and NOT NULL; constraints; indexes; schema names stripped) workbench vs public: only `consent_settings` (now in `app`) differs, plus how my psql session prints sequence and enum names |
| 3 | PASS | `mix ehs.migrate`: `[workbench] ran 0`, `[public] ran 0`; `Release.status/0`: no `✗` in either schema; `mix ash.codegen --check` exit 0 |
| 4 | PASS | Admin: conn `enforcement_admin` / `workbench, extensions`; Oban prefix and repo `default_prefix` `workbench`. `Ash.get!(Case, marker)` → …:24 (workbench); the lateral-join load `cases: limit(5)` → …:24. `Metrics.refresh_all_metrics/1` (raw SQL + Ash): 51 rows, workbench.metrics 0 → 51, public.metrics 0 → 0. `workbench.oban_peers` has the node; `public.oban_peers` 0 |
| 5 | PASS | Tenant build (`_build/dev_tenant`): conn `enforcement_tenant` / `public, app, extensions`; no Oban; repo `default_prefix` `public`. `Ash.read!(Case)` 7,194; marker → …:25 (public). `Agency` create, a forced `Case` update, a raw insert: `ERROR 42501 permission denied for table …`; `select … from workbench.cases`: 42501 |
| 6 | PASS (Electric); browser ⏸️ deferred (Jason, 2026-11-29: 5174 not running) | `GET /v1/shape?table=cases` (the frontend's unqualified param): 7,194 rows. A live long-poll got the `update` of the marker, `relation: ["public","cases"]`. `scrape_sessions` → 503 (Finding 4). The browser look at `localhost:5174` waits for Jason's dev tabs |
| 7 | PASS | Todo 1: fresh test DB by two passes; admin 1,087 passed, tenant 31 passed; `ReleaseTest` checks the extensions in `extensions`, Oban in both schemas |
| 8 | PASS | `ReleaseTest` `layout_action/1`: the old layout → `{:error, "…schema move…"}`; and `02-move.sql` refuses an already-moved DB (its own guard) |
| 9 | PASS | Format clean; no warning in a changed file; credo on the changed lib/test files: no issues (consistency checks off until #19) |

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Major | `priv/repo/migrations` | AshPostgres codegen writes `prefix: "public"` into every reference (26 in 16 files). On a **fresh** DB the workbench pass then fails (`relation "public.cases" does not exist`); on a moved DB the workbench pass runs nothing, which is why the spike didn't see it. Ecto's references default to the pass's prefix when none is named | Take | stripped; `ReleaseTest` "the migrations name no schema" fails on any new literal |
| 2 | Major | AshPostgres `set_subquery_prefix` (`deps/ash_postgres/lib/data_layer.ex:1453`) | The subqueries AshPostgres builds itself (lateral joins: a has_many loaded with a limit for several parents, `from_many?`, aggregates) name their schema from the repo's `default_prefix/0`, default `"public"`, not through `search_path`. In the admin image those loads would silently read the **published** copy. The spike didn't load a relationship that way | Take | `Repo.default_prefix/0` from `:repo_default_prefix` (admin `"workbench"`, tenant `"public"`); `SchemaPrefixTest` fails with the old value (checked). Codegen pinned to `"public"` in `mix.exs`, or it drops and re-adds every FK (checked: 9 files) |
| 4 | Major | `frontend/src/lib/electric/sync.ts:353`, admin `/admin/scrape-sessions` | The admin scrape-sessions page syncs `scrape_sessions` through Electric. After the move it lives in `workbench`, which Electric can't read, and it isn't in the publication (it isn't in today's dev publication either, and dev Electric is down). Admin shapes need their own route: the admin API/SSE, or an Electric on `workbench` | Parked | step 5 (frontend split); decision doc |
| 3 | Nit | extension migrations | On a fresh DB `CREATE EXTENSION` without a schema lands in the first schema on the path (`workbench`), so the public pass can't see `citext` | Take | `WITH SCHEMA extensions` in the 5 statements; the runner creates the schemas on an empty DB |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| — | none | — | The summariser wasn't needed: the test summaries and diffs were short enough to read directly | — | — |

## Outcome

**Success.** The dev DB has the split layout (§4.3) and both images run on it with their own roles. Commits: `899982ff` (two-pass migrations, the prefixes, tests), `1d1f9ee2` (move scripts), `473edc4f` (dev roles, Electric), `e8e4ac54` (docs v1.6), on `main` and pushed.

**Pass rule:**
1. PASS: workbench row counts = before, all 30 tables (`oban_peers` 0 → 1 is Oban's live peer row).
2. PASS: workbench and public match in columns, constraints and indexes; only `consent_settings` differs (moved to `app`).
3. PASS: both passes run 0 on a second run; nothing pending; `ash.codegen --check` clean.
4. PASS: the admin image reads and writes workbench only, including a lateral-join load; metrics 0 → 51 in workbench, 0 in public.
5. PASS: the tenant image reads public only; every write is refused with 42501.
6. PASS for Electric (7,194 rows on the unqualified `cases` shape; a live update tagged `public.cases`). The browser look at `localhost:5174` is **deferred** (Jason, 2026-11-29: the frontend wasn't running).
7. PASS: a fresh test DB by two passes; admin 1,087 passed, tenant 31 passed.
8. PASS: the guard refuses the old layout (`ReleaseTest`); `02-move.sql` refuses an already-moved DB.
9. PASS: format clean, no warning in a changed file, credo clean on the changed lib/test files (consistency checks off until #19). Checks ran at `899982ff`; later commits touched only config, compose, scripts and docs. Frontend checks not run: no frontend file changed.

**Findings:** fixed 1 (literal prefixes in migrations), 2 (AshPostgres lateral-join prefix), 3 (extensions schema on a fresh DB); parked 4 (the admin scrape-sessions Electric shape) to step 5, written into the decision doc §4.7. None contested.

**Docs:** decision doc v1.6 (§0, §4.3, §4.7, §6 row 3); CLAUDE.md "Schemas and roles"; `docs-dev/DEVELOPMENT_WORKFLOW.md` (strip prefixes after codegen); `scripts/maintenance/schema-move/README.md`.

**Cross-repo follow-ups:**
- The stack, at step 8: the three prod roles, Electric as `enforcement_electric` with `ELECTRIC_MANUAL_TABLE_PUBLISHING=true` and its own stream id, and `deploy-prod.sh --migrate` now running two passes (and refusing an unmoved prod DB until the move).
- Knowledge: dev-stack — enforcement's dev DB has four schemas (workbench, public, app, extensions) and three roles; dev Electric connects as `enforcement_electric` with `sslmode=disable` and is healthy via `/v1/health`.
- Knowledge: deploy — enforcement's `Release.migrate` runs two passes and refuses a DB with the old single-schema layout.

**Deferred:** the browser check of the dev frontend on the moved DB (next time the dev tabs run). **Next:** #18 step 3b.
