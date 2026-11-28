---
session: Admin Split, Step 3a (Schema Move in Dev)
type: ops
status: active
opened: 2026-11-28
plan: ~/.claude/plans/greedy-wobbling-yao.md   # approved 2026-11-28; copied to .claude/plans/ at close
issue: "#18"
---

# Session: Admin Split, Step 3a (Schema Move in Dev) (ACTIVE)

## Problem

Step 2 proved the per-role `search_path` design on a scratch copy (all 9 criteria). Step 3a does it for real on the dev DB and makes the code fit: one migration set run twice (`workbench`, then `public`), a DB role per image, Oban in `workbench`, Electric as a non-owner on `public`. The spec is decision doc §4.3 and §6 row 3a; the spike branch `spike/schema-search-path` (e9367cef, local) has pieces to lift.
Plan: `~/.claude/plans/greedy-wobbling-yao.md`, approved 2026-11-28.

Decided with Jason before planning:
- **Legislation drift (spike Finding 6):** resolved by his `962a5c57`, which restores the lost migration `20251125125436` (`add_if_not_exists`), so both passes build the 5 columns.
- **Published copy until step 6:** a one-off copy of the 7 shared tables workbench → public right after the move, so the dev frontend still shows data. Step 6's first release supersedes it.

## Todo

- ⬜ Prepare: code changes (runner + guard + mix task + aliases, extension and Oban migration edits, config by role, CI); fresh test DB; both test roles green
- ⬜ Prepare: the move script and copy script in `scripts/maintenance/schema-move/`; record dev row counts; dev DB backup (Jason's go)
- ⬜ Run: stop dev Phoenix and Electric; create the 3 roles (Jason's go); the move (Jason's go); the public pass; consent, grants, publication
- ⬜ Run: populate legislation aggregates (if Jason wants it now), then the one-off copy into `public` (Jason's go)
- ⬜ Run: dev Electric reconfigured, slot dropped and cache cleared; start the dev environment
- ⬜ Verify: pass rule 1–8 with evidence in the session doc
- ⬜ Report: decision doc v1.6, CLAUDE.md DB section, findings
- ⬜ Close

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

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
