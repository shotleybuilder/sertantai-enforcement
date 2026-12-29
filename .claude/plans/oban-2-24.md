# Plan: Oban 2.24 (resumes the pending stub `2026-12-01-oban-2-24`)

**Type:** `ops` · **Version:** `"0.4"`, the Should row "Oban 2.24 (`2026-12-01-oban-2-24`): the v14 migration"
**Planned:** 2026-12-29 (read-only exploration; nothing changed yet).
**Aim:** move `oban` from 2.20.3 to 2.24.3 and `ash_oban` from 0.10.2 to 0.10.3, with Oban's v14 migration in both schemas and the config in 2.24's form.

## Context

- #12 held Oban at 2.20, because 2.21 and later need migration v14. No advisory is open, so this is upkeep.
- **What I read** (the packages, fetched into the scratchpad):
  - **v14 is one statement:** `ALTER TYPE <prefix>.oban_job_state ADD VALUE IF NOT EXISTS 'suspended' BEFORE 'scheduled'`. Its down moves `suspended` jobs back to `scheduled`.
    - It's additive and safe on PG 16: dev runs 16.16, and prod runs `postgres-pitr:16.10`.
    - Both `workbench` and `public` record Oban's version as 13.
    - Dev's `workbench.oban_jobs`: 118 completed, 1 discarded.
  - **Oban 2.24:**
    - `Oban.Plugins.Cron` and `Oban.Plugins.Pruner` are deprecated and renamed `Oban.Cron` and `Oban.Pruner`. The old names still work, by delegation.
    - Top-level `cron:` and `pruner:` keys are now the preferred config.
    - `max_age` accepts `{7, :days}`.
    - The rest is fixes: cron across DST changes, and the Pruner no longer prunes concurrently retried jobs.
  - **ash_oban 0.10.3:** fixes to triggers (it rechecks `where` and locks records properly, `on_error` for generic actions, no retry of signal inserts inside a transaction). Its `AshOban.config/2` reads both a top-level `:cron` key and a cron plugin in `:plugins`.
- **What touches us:**
  - `config/config.exs`: `plugins: [{Oban.Plugins.Cron, []}, {Oban.Plugins.Pruner, max_age: 604_800}]`.
  - `EhsEnforcement.Application.oban_config/0`: its `drop_off/2` matches `{Oban.Plugins.Cron, opts}` in `:plugins` to remove the switched-off schedules. After the rename it has to find the cron entry under its new form, or the switched-off HSE scrapes would come back on. This is the one real risk.
  - `config/test.exs`: `plugins: []`.
  - `test/ehs_enforcement/oban/scheduled_jobs_test.exs` and `hse_raw_schedule_test.exs`, which read the built config.

## Approach

1. **Migration.** Add `priv/repo/migrations/<ts>_oban_v14.exs`, following the pattern of `20250731184123_add_oban.exs`:
   - up: `Oban.Migration.up(version: 14, prefix: prefix() || "public")`;
   - down: `Oban.Migration.down(version: 14, prefix: prefix() || "public")`.

   `mix ehs.migrate` runs it in both passes, `workbench` then `public`. I'll show you the file before it runs anywhere but the test DB.
2. **Deps.**
   - In `mix.exs`: `{:oban, "~> 2.24"}` and `{:ash_oban, "~> 0.10.3"}`, and the hold comment removed.
   - Run `mix deps.update oban ash_oban`, then `mix deps.unlock --unused`, which drops `libgraph` and `number` (blocking-hooks Finding 13).
3. **Config, in 2.24's form.**
   - `config.exs`: `cron: [crontab: []]` and `pruner: [max_age: {7, :days}]`, in place of `plugins:`.
   - `test.exs`: `cron: false` and `pruner: false`, or whatever keeps AshOban's config building, so that tests start no cron.
   - `oban_config/0`'s `drop_off` works on the `:cron` key's crontab. It keeps a clause for a cron plugin in `:plugins`, if AshOban still puts one there.
4. **Tests.** `scheduled_jobs_test` and `hse_raw_schedule_test` must still show:
   - the switched-off workers missing from the built crontab;
   - `:load_hse_raw` present.

   I'll add one assertion on the new config shape if the existing ones don't cover it.
5. **Docs.**
   - CLAUDE.md: the "Oban held at 2.20" line goes.
   - The CHANGELOG gets an entry for operators: Oban 2.24, and its migration runs at the next deploy's `--migrate`.

## Scope

- **In:**
  - `mix.exs` and `mix.lock`;
  - `config/config.exs` and `config/test.exs`;
  - `lib/ehs_enforcement/application.ex` (`oban_config/0`);
  - the new migration;
  - the two Oban tests;
  - CLAUDE.md and CHANGELOG.
- **Out:**
  - the AshOban triggers and scheduled actions on the resources;
  - `ActorPersister`;
  - the queues;
  - any job's behaviour;
  - the dev DB, except on your go;
  - prod.
- **Image role:** admin only, since only the admin image starts Oban. The tenant compiles the dep but starts no Oban, so its test run must pass.
- **Cross-service:** none.

## Pass rule

1. `mix.lock` has oban 2.24.3 and ash_oban 0.10.3, and no `libgraph` or `number`.
2. The new migration's SQL, from the test DB's migration pass, adds `suspended` in `workbench` and `public`.
3. The built Oban config (`oban_config/0`) still leaves out the two switched-off HSE workers and still has `:load_hse_raw`. The tests show both.
4. All of the profile's checks pass: both roles, compile, format, credo, codegen (no resource change), Dialyzer, Sobelow and the audit. A deprecation warning from Oban counts as a FAIL under `--warnings-as-errors`.

**The stop:**
- AshOban 0.10.3 won't build a config with the top-level `cron:` key (then keep `plugins:` with the new module names, and tell you);
- the switched-off schedules can't be kept off;
- the upgrade pulls in a dep that breaks another floor, such as Ash, Ecto or Postgrex;
- the time box reaches its halfway point.

## Todos

- Build: v14 migration (both schemas, via `prefix()`); show Jason the file
- Build: bump `oban` ~> 2.24 and `ash_oban` ~> 0.10.3; `deps.unlock --unused` (libgraph, number); hold comment gone
- Build: config to 2.24's form (`cron:`/`pruner:` keys; test config); `oban_config/0`'s `drop_off` on the new shape
- Verify: the schedule tests (switched-off workers absent, `:load_hse_raw` present); all checks, both roles
- Build: CLAUDE.md (hold line), CHANGELOG (operators: Oban 2.24, migration at next `--migrate`)
- Verify (Jason's go): `mix ehs.migrate` on the dev DB, then an Oban job enqueued and run in dev (a non-scrape job)
- Close: `/sertantai:session-close`

## Agents

`sertantai:summariser` for long test or Dialyzer output. No review agents.

## Runs that write

- Commits by path.
- **Your go:** `mix ehs.migrate` on the dev DB (adds the enum value in both schemas), and the dev job run.
- **Your go:** the push.
- No deploy here (batched). Prod gets the migration through `deploy-prod.sh --migrate` in a later deploy.
- **Note:** once 2.24 is committed, a local `mix phx.server` against the un-migrated dev DB could fail Oban's unique inserts, so the dev migrate should follow the build closely.

## Time box

1.5 hours.

## Verification

- `mix test test/ehs_enforcement/oban/ test/ehs_enforcement/enforcement/hse_raw_schedule_test.exs`, then the full checks in both roles.
- `mix run -e 'IO.inspect(EhsEnforcement.Application.oban_config()[:cron])'` (read-only, with no Oban started), to check the crontab by eye.
- After your go: `mix ehs.migrate`, then `psql` `\dT+ workbench.oban_job_state` shows `suspended`, then one job is enqueued and completes in dev.
