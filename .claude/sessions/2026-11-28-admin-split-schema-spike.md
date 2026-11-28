---
session: Admin Split, Step 2 (Schema Spike)
type: review
status: closed
opened: 2026-11-28
closed: 2026-11-28
plan: .claude/plans/2026-11-28-admin-split-schema-spike.md
issue: "#18"
outcome: success
summary: >
  On a scratch copy of the dev DB, all 9 spike criteria of the decision doc's §4.3 and §4.10 passed, with no call-site change.
  The per-role search_path design holds (two migration passes, admin in workbench, tenant read-only on public, an Ash Publish transaction, Electric as a non-owner), and an ash_ai /mcp plus /api/v1 sits on it behind a test-key resource-server check.
  The decision doc is now v1.5 with the spike's fixes; the scratch DB, roles and Electric are gone, and the dev DB is unchanged.
decisions:
  - what: Keep the per-role search_path design; no Ash-multitenancy fallback, no Electric-ownership fallback
    why: All 9 criteria passed; the needed changes are config, the migration runner, one migration edit and the move script
    result: Doc v1.5 §4.3, §6 rows 2-3
  - what: "Use ash_ai 1.0.2 for the proof"
    why: "ash_ai >= 1.0.3 needs Ash >= 3.33; the app is on 3.7.6"
    result: Proof passed; the real MCP build needs an Ash upgrade first (Finding 13, overlaps #12)
  - what: The metrics trigger and the HSE host go to their own bugfix sessions
    why: Both are older than the spike and independent of the schema design
    result: Pending 2026-11-28-metrics-refresh-trigger and 2026-11-28-hse-host
lessons:
  - "The host's pg_dump (newer) emits SET transaction_timeout, which PG 16 rejects; dump with the container's own pg_dump (docker exec)"
  - "Oban.Migration.up() and Oban's config both default to \"public\" explicitly; search_path doesn't reach Oban"
  - "AshOban.config needs queues; to keep a dev app from running jobs, use Oban testing: :manual and drain_queue"
  - "Ash skips the query on an update with no changes, so a write-refusal test must force a real change"
  - "A broad pkill of mix phx.server is blocked as destructive; stop your own server with TaskStop on its task id"
artifacts:
  - docs-dev/architecture/admin-production-split.md (v1.5)
  - .claude/plans/2026-11-28-admin-split-schema-spike.md
  - .claude/sessions/2026-11-28-metrics-refresh-trigger.md (pending)
  - .claude/sessions/2026-11-28-hse-host.md (pending)
  - "local branch spike/schema-search-path (e9367cef, not pushed): release.ex, config/dev.exs, the :publish actions, Spike.Publish, Spike.McpAuth, router, ash_ai, spike/ move scripts"
enables:
  - "#18 step 3a: the schema move in dev"
  - 2026-11-28-metrics-refresh-trigger
  - 2026-11-28-hse-host
---

# Session: Admin Split, Step 2 (Schema Spike) (CLOSED)

## Problem

Step 2 of #18 (`docs-dev/architecture/admin-production-split.md` v1.3, §4.3, §4.10 and §6 row 2). Before any step writes to the dev DB, prove on a scratch copy that the per-role `search_path` design holds with real data, unchanged code, Oban, Electric and a Publish transaction, and that the MCP/JSON API proof fits on top. If any criterion fails, stop and go back to Jason before choosing the fallback (Ash context multitenancy).
Plan: `.claude/plans/2026-11-28-admin-split-schema-spike.md` (from `~/.claude/plans/greedy-wobbling-yao.md`), approved 2026-11-28.

## Todo

- ✅ Prepare: record dev DB row counts; dump into `enforcement_spike` (Jason's go); create the spike branch
- ✅ Run: the move script (§4.3 steps 1–5) and roles on `enforcement_spike`; criteria 1–2
- ✅ Run: admin role — Oban prefix, scrape job, AshOban trigger, metrics raw SQL; criterion 3
- ✅ Run: tenant role reads and refused writes; Publish pattern; criteria 4–5
- ✅ Run: scratch Electric with `enforcement_electric` and the `cases` shape; criterion 6
- ✅ Run: `ash_ai` `/mcp`, `/api/v1/cases` + OpenAPI, the `:mcp` token pipeline; criteria 7–9
- ✅ Report: findings and verdict in the session doc; decision doc §4.3/§4.10/§6 updated (v1.4) with what the spike learned
- ✅ Close: clean up (criterion 10); spike branch kept local, not pushed, unless Jason says otherwise

## Pass rule (fixed)

Each criterion gets PASS/FAIL with evidence (command + output excerpt) in this doc:
1. After the move, `pg_dump --schema-only` diff of shared tables in `workbench` vs `public`: same constraints, indexes, FKs.
2. `Release.migrate/0` (both prefixes) reports nothing pending in either; `mix ash.codegen --check` clean (on the branch).
3. Admin role: an unchanged scrape job, an AshOban trigger and the `metrics.ex` raw SQL read/write `workbench` only; `public` row counts unchanged.
4. Tenant role: unchanged read actions return `public` rows; any write is refused (permission denied).
5. Publish pattern copies 1,000 rows into `public` in one transaction; a deliberate error rolls all back.
6. Scratch Electric streams a change to `public.cases` under the grants; the frontend's unqualified `cases` shape still works.
7. Tenant build serves `/mcp` with `search_cases` to MCP Inspector and Claude Code with a test token.
8. Same action at `/api/v1/cases` with an OpenAPI document.
9. No token / expired / wrong-aud → 401 with `WWW-Authenticate` pointing at resource metadata; no anonymous read.
10. Cleanup: scratch DB, scratch roles and scratch Electric container gone; `main` unchanged except the session doc and the decision doc update; dev DB row counts equal to before.

Expected config changes (Oban prefix, `pg_stat_statements` placement) count as PASS with a finding, not FAIL, provided no call-site change is needed.

**The stop:** any criterion that needs a call-site change, a schema design change, or the fallback → stop and go back to Jason. Also stop if the dump/restore touches anything but `enforcement_spike`.

## Scope

- **In** (throwaway branch `spike/schema-search-path`, never merged): scratch DB `enforcement_spike` on :5434 (from a dump of the dev DB); a move script (§4.3 steps 1–5); roles `enforcement_admin`, `enforcement_tenant`, `enforcement_electric`; `lib/ehs_enforcement/release.ex` (two prefix passes); Oban `prefix` config; a dev-only config for `enforcement_spike` per role; a throwaway Publish module; a scratch Electric container; `ash_ai`, `/mcp` (`search_cases`), `/api/v1/cases` + OpenAPI, an `:mcp` test-key JWT pipeline, `/.well-known/oauth-protected-resource`. Read-only use of `Enforcement.Case`, `Metrics` raw SQL, one scrape job / AshOban trigger. Image roles: both.
- **Out:** the dev DB itself (read only, for the dump), any migration of it, `mix ash.codegen` writing files on main, the frontend code, prod, the hub/auth, `ash_archival`, release QA tables (§4.4), real auth#23 integration.
- **Cross-service:** none in this session. Findings may name follow-ups for auth#23 (token `aud`, resource metadata) and the stack (Electric role and publication in prod).

## Dependencies

- ✅ `2026-11-28-admin-split-role-switch` (step 1, closed, success)
- ✅ `2026-11-28-retire-legacy-liveviews` (closed, success)

## Runs that write (each Jason's go)

1. Create `enforcement_spike` from a dump of `sertantai_enforcement_dev`.
2. Create the three roles on the :5434 cluster (cluster-wide; dropped at close).
3. `mix deps.get` for `ash_ai` on the spike branch.
4. Start a scratch Electric container against `enforcement_spike`.
5. `npx @modelcontextprotocol/inspector` for criterion 7.
6. Cleanup: drop `enforcement_spike`, the roles, the container.

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Nit | dev DB, §4.3 | `public` holds four extensions, not three: `pg_stat_statements` too. The move must place it | Take | spike decides |
| 2 | Major | Oban config, §4.3 | Oban qualifies its tables with `prefix` (default `"public"`), so it won't follow `search_path`; the admin image needs `prefix: "workbench"` | Take | criterion 3 tests |
| 4 | Major | `add_oban.exs`, §4.3 | `Oban.Migration.up()` ignores Ecto's `prefix` and hard-codes `"public"` (`deps/oban/lib/oban/migrations/postgres.ex:10`). On a fresh DB the workbench pass would never create `workbench.oban_jobs`. Step 3a: `Oban.Migration.up(prefix: prefix() \|\| "public", create_schema: false)` (a migration edit, no call site) | Take | step 3a |
| 5 | Major | `release.ex`, §4.3 | `prefix:` reaches only Ecto's DDL; the migrations' `execute/1` raw SQL (trgm indexes, functions) and unqualified `citext` resolve through the connection's `search_path`. Each pass must also set `search_path` (spike: `after_connect` per pass) | Take | step 3a |
| 6 | Major | dev DB `legislation` | 5 columns exist only in the dev DB (`first_used_date`, `last_used_date`, `total_cases`, `total_notices`, `total_offences`): in no migration, snapshot or resource. The published copy, built from migrations, lacks them. Drift from a hand edit | Take | step 3a decides: drop, or add to the resource |
| 7 | Nit | move step 3 | `oban_job_state` (an enum in `public`) must move with the Oban tables, or the public pass collides with it. And the RLS functions (`set/get_current_org_id`, `has_org_context`) stay in `public`, not on admin's path; only `jwt_auth.ex` (tenant, removed in step 7) uses them | Take | move script |
| 8 | Nit | §4.3 step 5 | Which `consent_settings` goes to `app` is unstated. Spike moved the fresh `public` copy and left `workbench`'s for admin `/consent`. `app.consent_settings.user_id` still FKs to `public.users` (empty), so a tenant insert with a `user_id` fails until step 7 rekeys | Take | doc v1.4 |
| 9 | Major | `metrics.ex:277` | The AshOban trigger `weekly_metrics_refresh` points at a **create** action (`:scheduled_refresh`). The scheduler reads every metrics row and the worker then fails each one (`for_create` given an update changeset): 51 failures. Older than the spike, independent of search_path: the weekly refresh has never worked as a trigger. Should be a `scheduled_actions` entry | Parked | pending `2026-11-28-metrics-refresh-trigger` |
| 10 | Major | HSE scrapers | `resources.hse.gov.uk` does not resolve (NXDOMAIN, inside and outside the sandbox, 2026-11-28); `www.hse.gov.uk` does. Every HSE scrape and the breach backfill fail at DNS | Parked | pending `2026-11-28-hse-host` |
| 11 | Nit | Publish job | Publishing a resource needs a dedicated upsert action that copies the frozen row as is (`id`, timestamps), not the scrape `:create` actions with their changes. Spike: `:publish` with a `row` map argument + `force_change_attributes`, upsert on the primary key. Parents first (agencies → offenders → cases), for the FKs | Take | step 6 design |
| 12 | Nit | Electric, §4.3 | Replication slots and publications are named from `ELECTRIC_REPLICATION_STREAM_ID` (`electric_slot_<id>`), and slot names are cluster-wide. Two Electrics on one cluster (spike vs dev; prod's shared_postgres) need distinct stream ids; the move must create the publication under the name Electric expects | Take | doc v1.4 |
| 13 | Major | deps | `ash_ai` ≥ 1.0.3 (latest 1.5.6) needs Ash ≥ 3.33; the app is on Ash 3.7.6. The proof uses `ash_ai` 1.0.2 (`>= 3.7.1`). Building the real MCP server (after auth#23) means a large Ash upgrade first, which overlaps #12 | Take | before the MCP build; #12 |
| 14 | Major | every Ash resource | No attribute anywhere is `public? true` (Ash 3 defaults to `false`), so `ash_json_api` and `ash_ai` expose only `id`. The spike marked 4 `Case` attributes public, and they then appeared in both. The MCP/API build must choose each resource's public fields: that's the published contract | Take | the MCP build |
| 15 | Major | `Case :read` | The default `:read` has no pagination: `/api/v1/cases` with no `page` returns every published row (1,000 here; 7,194 when full). §4.10's "page sizes are capped" needs a paginated read action (`pagination keyset?: true, default_limit, max_page_size`) for the API and tools | Take | the MCP build |
| 16 | Nit | `search_cases` | The generated tool description is "Call the read tool". With its own guessed filter shapes, Haiku got unfiltered rows back and gave up (cause not traced); with the documented shape it was right first time. Real tools need descriptions and typed action arguments, not just the generic filter | Take | the MCP build |
| 3 | Nit | dev Electric | `sertantai_enforcement_electric` is unhealthy (up 27 h); its log shows `failed to connect to Postgres: ssl not available` at start. Its `DATABASE_URL` probably needs `?sslmode=disable`, which the spike's container used. The spike uses its own container | Parked | dev environment; one-line `DATABASE_URL` fix, next ops or housekeeping session |

## Verdict

**All 9 criteria pass. The per-role search_path design holds, so the Ash-multitenancy fallback isn't needed.** No call site changed. The changes are config (Oban `prefix`), the migration runner (a `search_path` per pass), one migration edit (`add_oban.exs` prefix) and the move script (a 4th extension, Oban's enum). Electric works as a non-owner, so the ownership fallback isn't needed either. Decision doc v1.5 folds this into §4.3, §4.10 and §6 rows 2–3. Findings 6 (legislation drift), 9 (the metrics trigger) and 10 (the HSE host) need attention outside the design.

## Criteria results

| # | Result | Evidence |
|---|---|---|
| 1 | PASS | Catalog diff of `pg_constraint`/`pg_indexes`, schema names stripped: only `consent_settings` (pkey, user FK, pkey index) differs, as it moved to `app`. FKs 22/21, constraints 64/62, indexes 120/119 (workbench/public). Column diff: Finding 6 |
| 2 | PASS | Before: `[{"workbench", 0}, {"public", 67}]` pending. `Release.migrate/0`: `[workbench] ran 0`, `[public] ran 67`. After: `pending: [{"workbench", []}, {"public", []}]`. `mix ash.codegen --check` exit 0 |
| 3 | PASS (with Findings 9, 10) | Admin conn `enforcement_admin`, search_path `workbench, extensions`, Oban prefix `workbench` (config only). (a) `Metrics.refresh_all_metrics/1` (raw SQL + Ash destroy/create): 51 rows into `workbench.metrics`. (b) `AshOban.schedule(Metrics, :weekly_metrics_refresh)`: scheduler job in `workbench.oban_jobs`, it read the 51 workbench rows; the worker fails on Finding 9. (c) `BackfillBreachData` on one HSE case: read from `workbench.cases`, job state in `workbench.oban_jobs`; the fetch failed at DNS (Finding 10). `public` counts identical before and after (`crit3_before.txt` / `crit3_after.txt`); `public.oban_jobs` 0, `public.metrics` 0 |
| 4 | PASS | Tenant build (`ENFORCEMENT_ROLE=tenant`, `_build/dev_tenant`): conn `enforcement_tenant`, search_path `public, app, extensions`, no Oban process. Unchanged `Ash.read!(Case)` → 1,000 (public; workbench has 7,194), Offender 879, Agency 16. `Agency.create`, `Case.update` (a forced attribute change), `Case.destroy`, raw `INSERT` and raw `UPDATE`: all `ERROR 42501 permission denied for table …`. `select … from workbench.cases`: `permission denied for schema workbench`. (An update with no changes returns `{:ok}` because Ash sends no query) |
| 5 | PASS | `EhsEnforcement.Spike.Publish.run/2`: broken run (case 1,000 given an unknown `agency_id`) → `{:error, %Ash.Error.Invalid{field: :agency_id, "does not exist"}}`, `public` stays 0/0/0 (agencies/offenders/cases), though agencies and offenders went in first. Clean run: 16 / 879 / 1,000 in one transaction, 328 ms. The connection's search_path is `workbench, extensions` again afterwards (`SET LOCAL` ended) |
| 6 | PASS | Scratch `electricsql/electric:latest` on :3011 as `enforcement_electric` (`REPLICATION`, `SELECT` on the shared tables, owns nothing), `ELECTRIC_MANUAL_TABLE_PUBLISHING=true`, stream id `spike`. Status `active`; "Verified publication … ["public.cases"] with REPLICA IDENTITY FULL". `GET /v1/shape?table=cases` (the frontend's unqualified param, `sync.ts:77`): 1,000 rows from `public.cases`. A live long-poll got the `update` of one row (`relation: ["public","cases"]`) within 2 s. The same role on `workbench.cases`: `permission denied for schema workbench`. The ownership fallback isn't needed |
| 7 | PASS (with Findings 14, 16) | Tenant build on :4012, `ash_ai` 1.0.2, `forward "/mcp", AshAi.Mcp.Router, tools: [:search_cases]` (tenant router only) behind the `:mcp` pipeline. MCP Inspector CLI (`--transport http`, bearer test token): `tools/list` → `search_cases` with filter/limit/offset/sort schema; `tools/call` with `offence_fine greater_than 100000` → published rows, `isError: false`. Claude Code (`claude -p --strict-mcp-config --mcp-config`, Haiku): called the tool and answered 4567632 £1,275,000, 4508019 £1,020,000, 4427026 £3,000,000 from `public` |
| 8 | PASS (with Findings 14, 15) | `AshJsonApi.Router` forwarded at `/api/v1`; `GET /api/v1/cases` → 200, JSON:API (`data`, `links`, `meta`, `jsonapi`), `type: "case"`, rows from `public` (the spike-changed row first). `page[limit]=2` → 2. `GET /api/v1/open_api` → OpenAPI 3.0.0, paths `["/api/v1/cases"]` |
| 9 | PASS | `/mcp` and `/api/v1/cases`, each: no token → 401 `WWW-Authenticate: Bearer resource_metadata="http://localhost:4012/.well-known/oauth-protected-resource"`; expired, wrong `aud`, other key → 401, same header plus `error="invalid_token", error_description="expired"` / `"wrong_audience"` / `"bad_signature"`; good token → 200. The metadata endpoint serves RFC 9728 JSON. Inspector with no token turns the 401 into an OAuth discovery prompt |
| 10 | PASS | Scratch Electric container removed; `electric_slot_spike` dropped; `enforcement_spike` dropped; the three roles dropped (`pg_roles` has none). Dev DB row counts identical to the baseline (`diff` empty), no `workbench`/`app`/`extensions` schema in it, and its publication and `electric_slot_default` untouched. `main` changes only this doc and the decision doc (v1.5). The spike code is commit `e9367cef` on the local branch `spike/schema-search-path` (not pushed; it includes the move scripts in `spike/`, but not the test keys) |

**Checks on the spike branch** (informational): `mix test` admin 1,077 passed, 272 skipped, 24 excluded, exit 0; tenant 23 passed, 1,350 excluded, exit 0. No compile warning in a changed file. `mix format` clean on the commit. Credo is advisory until #19.

Scripts and logs: scratchpad `move_part1.sql`, `move_part2.sql`, `migrate.log`, `dev-rowcounts-before.txt`.

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| 2026-11-28 | none | — | Outputs were short enough to read directly; the summariser wasn't needed | — | — |
| 2026-11-28 | `claude -p` (headless, criterion 7 only) | Haiku | Called `search_cases` through `/mcp` twice | small | Test client, not a delegated agent |

## Outcome

**Success.** Pass rule, line by line:
1. PASS: same constraints, indexes and FKs (only `consent_settings` differs, by design)
2. PASS: nothing pending in either schema; `ash.codegen --check` clean
3. PASS: admin reads and writes `workbench` only; `public` untouched (Findings 9, 10 are older bugs)
4. PASS: tenant reads `public` only; every write `42501`
5. PASS: Publish of 1,000 cases in one transaction; the broken run rolled everything back
6. PASS: Electric streams `public.cases` as a non-owner; the unqualified shape works
7. PASS: `/mcp` `search_cases` served to MCP Inspector and Claude Code
8. PASS: `/api/v1/cases` and an OpenAPI 3.0 doc
9. PASS: 401 with `WWW-Authenticate` for no, expired, wrong-audience and wrong-key tokens
10. PASS: scratch DB, roles, slot and container gone; dev DB counts equal; `main` has only doc changes

**Checks:** on the spike branch, `mix test` admin 1,077 passed (0 failures) and tenant 23 passed; no new warning in a changed file; format clean. `main` changed only docs, so its code checks don't apply. Frontend checks weren't run because no frontend file changed.

**Findings:** 16 in all. Taken into doc v1.5 for steps 3a, 6 and the MCP build: 1, 2, 4–8 and 11–16. Parked with an owner: 3 (dev Electric), 9 and 10 (pending stubs). None contested.

**Docs:** `docs-dev/architecture/admin-production-split.md` → v1.5 (§4.3, §4.10, §6 rows 2–3). Cross-repo follow-ups:
- sertantai-auth #23: the resource-server shape the proof used (an `aud` equal to the resource URL, RFC 9728 metadata, `WWW-Authenticate` with `resource_metadata`);
- the stack: Electric's distinct stream id per database on shared_postgres, and the move's publication name, for step 8.

No knowledge note changed.
