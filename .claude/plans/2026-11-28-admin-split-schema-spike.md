# Plan: Admin Split, Step 2 (Schema Spike)

**Type:** `review` (a spike: proves or disproves a design; nothing it builds is kept except the findings and the decision doc update)
**Title:** Admin Split, Step 2 (Schema Spike) · **Issue:** #18 · **Depends on:** `2026-11-28-admin-split-role-switch` (closed, success), `2026-11-28-retire-legacy-liveviews` (closed)

## Context

Step 1 made the role (tenant/admin) a compile-time switch. Step 2 of `docs-dev/architecture/admin-production-split.md` §6 is the spike that must pass before any step writes to the dev DB: does the per-role `search_path` design (§4.3) hold with real data, unchanged code, Oban, Electric and a Publish transaction, and does the MCP/JSON API proof (§4.10) fit on top? If any of the 9 criteria fails, we stop and go back to Jason before choosing the fallback (Ash context multitenancy).

**Aim:** run the 9 spike criteria of §4.3 and §4.10 on a scratch copy of the dev DB, and record pass/fail with evidence.

## Facts found while planning (feed the spike)

- Dev DB is 264 MB, 32 tables in `public`, publication `electric_publication_default` (not all-tables) exists.
- `public` holds **four** extensions: citext, pg_trgm, uuid-ossp **and `pg_stat_statements`** — the doc names only three. The spike decides where `pg_stat_statements` goes (likely `extensions` too).
- **Oban qualifies its tables with `prefix` (default `"public"`)**, so it won't follow `search_path`. The admin image will need `prefix: "workbench"` in the Oban config. Criterion 3 tests this; it's an expected config change, not a design failure.
- `release.ex` runs `Ecto.Migrator.run(…, all: true)` once, no prefix; the spike's version adds the two prefix passes.
- `ash_ai` is **not** a dependency yet (Ash 3.7.6, ash_json_api 1.4.45 are). The spike branch adds it.
- Dev Electric (`electricsql/electric:latest`, image from 2026-06-23) is currently **unhealthy**; the spike runs its own scratch Electric container against the scratch DB, so it doesn't depend on that.

## Scope

**In** (all on a throwaway git branch `spike/schema-search-path`, never merged):
- A scratch DB `enforcement_spike` on :5434, made by `pg_dump sertantai_enforcement_dev | psql enforcement_spike` (a read of the dev DB).
- A move script (`scratchpad` SQL, §4.3 steps 1–5) and three roles: `enforcement_admin`, `enforcement_tenant`, `enforcement_electric`, created **only in the scratch DB's cluster** (roles are cluster-wide on :5434 — they're dropped at the end).
- `lib/ehs_enforcement/release.ex` (two prefix passes), Oban `prefix` config, a dev-only config pointing at `enforcement_spike` with the right role per image.
- A throwaway Publish module: `SET LOCAL search_path`, then an Ash bulk upsert of 1,000 cases.
- A scratch Electric container on another port, role `enforcement_electric`, plus one shape request for `cases`.
- `ash_ai` dep, an `/mcp` route with one `search_cases` tool, `ash_json_api` route `/api/v1/cases` + OpenAPI, an `:mcp` pipeline verifying a test-key JWT (`aud` check), `/.well-known/oauth-protected-resource`, 401 + `WWW-Authenticate`. Tenant role build only.
- Resources touched read-only: `Enforcement.Case` (`:read` actions), `Metrics` raw SQL (`metrics.ex:480-786`), one scrape job / AshOban trigger as found in `lib/ehs_enforcement/scraping/`.

**Out:** the dev DB itself (read only, for the dump), any migration of it, `mix ash.codegen` writing files on main, the frontend code, prod, the hub/auth, `ash_archival`, release QA tables (§4.4), real auth#23 integration.

**Image roles:** both (admin: migrations, Oban, scrape; tenant: reads, MCP, JSON API).
**Cross-service impact:** none in this session. Findings may name follow-ups: auth#23 (token `aud`/resource metadata shape), stack (Electric role and publication in prod), the hub (none).

## Pass rule (fixed now)

Each criterion gets PASS/FAIL with evidence (command + output excerpt) in the session doc:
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

## Todos (phases of `review`)

- ⬜ Prepare: record dev DB row counts; dump into `enforcement_spike` (Jason's go); create the spike branch
- ⬜ Run: the move script (§4.3 steps 1–5) and roles on `enforcement_spike`; criteria 1–2
- ⬜ Run: admin role — Oban prefix, scrape job, AshOban trigger, metrics raw SQL; criterion 3
- ⬜ Run: tenant role reads and refused writes; Publish pattern; criteria 4–5
- ⬜ Run: scratch Electric with `enforcement_electric` and the `cases` shape; criterion 6
- ⬜ Run: `ash_ai` `/mcp`, `/api/v1/cases` + OpenAPI, the `:mcp` token pipeline; criteria 7–9
- ⬜ Report: findings and verdict in the session doc; decision doc §4.3/§4.10/§6 updated (v1.4) with what the spike learned
- ⬜ Close: clean up (criterion 10); spike branch kept local, not pushed, unless Jason says otherwise

## Agents

- `summariser` (Haiku): long outputs — the schema-only dump diff, `mix test`/compile output on the branch, Electric logs.
- No Fable agents (not asked).

## Runs that write — each Jason's go (approving the plan doesn't give it)

1. Create `enforcement_spike` from a dump of `sertantai_enforcement_dev` (reads the dev DB, writes a new DB on :5434).
2. Create the three roles on the :5434 cluster (cluster-wide; dropped at close).
3. `mix deps.get` for `ash_ai` on the spike branch (fetches from Hex; `mix.lock` change stays on the branch).
4. Start a scratch Electric container (`docker run`, another port) against `enforcement_spike`.
5. `npx @modelcontextprotocol/inspector` (downloads from npm) for criterion 7.
6. Cleanup: drop `enforcement_spike`, the roles, the container.

No push, no GitHub issue, no prod.

## Checks

On the spike branch: `mix compile` (no new warnings in changed files), `mix test` both roles against the normal test DB (to show nothing else broke) — informational, the branch isn't merged. On `main` at close: only docs change, so `session_index.py --check` and the git hooks.

## Time box

One working day. If criteria 1–6 take most of it, suspend before 7–9 and resume rather than rush the MCP proof.
