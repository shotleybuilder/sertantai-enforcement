---
session: Admin Split, Step 2 (Schema Spike)
type: review
status: active
opened: 2026-11-28
plan: ~/.claude/plans/greedy-wobbling-yao.md   # approved 2026-11-28; copied to .claude/plans/ at close
issue: "#18"
---

# Session: Admin Split, Step 2 (Schema Spike) (ACTIVE)

## Problem

Step 2 of #18 (`docs-dev/architecture/admin-production-split.md` v1.3, §4.3, §4.10 and §6 row 2). Before any step writes to the dev DB, prove on a scratch copy that the per-role `search_path` design holds with real data, unchanged code, Oban, Electric and a Publish transaction, and that the MCP/JSON API proof fits on top. If any criterion fails, stop and go back to Jason before choosing the fallback (Ash context multitenancy).
Plan: `~/.claude/plans/greedy-wobbling-yao.md`, approved 2026-11-28.

## Todo

- ⬜ Prepare: record dev DB row counts; dump into `enforcement_spike` (Jason's go); create the spike branch
- ⬜ Run: the move script (§4.3 steps 1–5) and roles on `enforcement_spike`; criteria 1–2
- ⬜ Run: admin role — Oban prefix, scrape job, AshOban trigger, metrics raw SQL; criterion 3
- ⬜ Run: tenant role reads and refused writes; Publish pattern; criteria 4–5
- ⬜ Run: scratch Electric with `enforcement_electric` and the `cases` shape; criterion 6
- ⬜ Run: `ash_ai` `/mcp`, `/api/v1/cases` + OpenAPI, the `:mcp` token pipeline; criteria 7–9
- ⬜ Report: findings and verdict in the session doc; decision doc §4.3/§4.10/§6 updated (v1.4) with what the spike learned
- ⬜ Close: clean up (criterion 10); spike branch kept local, not pushed, unless Jason says otherwise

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
| 3 | Nit | dev Electric | `sertantai_enforcement_electric` is unhealthy (up 27 h); the spike uses its own container | Parked | not this session |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
