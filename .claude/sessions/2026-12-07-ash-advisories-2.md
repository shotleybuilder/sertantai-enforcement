---
session: Ash 3.39 advisories
type: ops
status: active
opened: 2026-12-07
plan: ~/.claude/plans/wondrous-toasting-plum.md   # approved 2026-12-07; copied to .claude/plans/ at close
issue: "#47"
---

# Session: Ash 3.39 advisories (ACTIVE)

## Problem

Hub brief #47: four Hex advisories hit the locked ash 3.38.1, ash_sql 0.8.9 and yaml_elixir 2.12.2. The worst are medium: ash aggregates skip the read policies of the records they read (fixed 3.39.1; floor 3.39.2 for a low generic-action one), and yaml_elixir alias expansion exhausts memory (2.13.0). ash_sql 0.9.1 fixes a low tenant one. Hex 2.7+ in CI may fail `deps.get` on these.
Plan: `~/.claude/plans/wondrous-toasting-plum.md`, approved 2026-12-07.

## Todo

- ⬜ Build: unlock and fetch ash, ash_sql, yaml_elixir; raise the ash floor in `mix.exs`; check `mix.lock` diff moves only what's needed.
- ⬜ Build: read the ash 3.38→3.39 and ash_sql 0.8→0.9 changelogs; log breaking changes in Findings.
- ⬜ Test: `mix compile --warnings-as-errors`, `format`, `credo --strict`, `ash.codegen --check` (expect no migration).
- ⬜ Test: `mix test --warnings-as-errors` in both roles; inspect aggregate/policy tests (offender totals, tenant reads).
- ⬜ Test: `MIX_ENV=test mix dialyzer`, `sobelow`, `.githooks/deps-audit.sh` (0 advisories).
- ⬜ Verify: dev smoke read-only — start the backend, hit `/api/tables/offenders` with a test tenant session and compare an offender's totals before/after (no DB writes).
- ⬜ Close: commit, push (Jason's go), comment on and close #47 (Jason's go).

## Pass rule (fixed)

1. mix.lock: ash ≥ 3.39.2, ash_sql ≥ 0.9.1, yaml_elixir ≥ 2.13.0.
2. `.githooks/deps-audit.sh` reports 0; CI green on all jobs after push.
3. All profile backend checks pass in both roles; frontend checks untouched (the hook runs them).
4. Offender/aggregate figures for a tenant read unchanged in dev.

**The stop:** back to Jason if (a) a test shows an aggregate changing for a tenant or admin actor (a policy question); (b) the upgrade needs a migration or pulls in ecto/postgrex/spark majors; (c) two honest attempts fail on one error (offer the debugger); (d) the ~1.5 h time box runs out.

## Scope

- **In:** `mix.lock`; the ash requirement in `mix.exs` (`~> 3.39 and >= 3.39.2`); any code fix the tests force (expected none). Both image roles (shared deps).
- **Out:** ash_authentication (unused here), Oban (#12), unrelated dep bumps, any policy change (a stop), the frontend. #49 → the pending `2026-11-28-svelte-version-reports`; #50 → its own session.
- **Cross-service:** none.

## Dependencies

- ✅ `2026-12-01-sveltekit-3-vite-8` (closed; #48 frontend floors)

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
