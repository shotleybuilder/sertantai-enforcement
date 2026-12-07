---
session: Ash 3.39 advisories
type: ops
status: closed
opened: 2026-12-07
closed: 2026-12-07
plan: .claude/plans/2026-12-07-ash-advisories-2.md
issue: "#47"
outcome: success
summary: >
  Took the Ash advisory round 2 (#47): ash 3.39.2, ash_sql 0.9.2 and yaml_elixir 2.13.0,
  with no code or migration changes. Both test roles, dialyzer, sobelow and the audit pass;
  CI green. #47 and #42 closed (drift.sh VERSIONS PASS). Reaches prod at the next deploy.
decisions:
  - what: "unlock only ash, ash_sql and yaml_elixir, and add a 3.39.2 floor to the ash requirement"
    why: "auth's tip; a plain deps.update drags ecto, postgrex and spark, which no fix needs"
    result: "only the three moved in mix.lock"
lessons:
  - "ash 3.39 refuses aggregates over resources whose read policy needs a runtime check; enforcement's checks are all SimpleChecks, so it doesn't apply here, but a future filter check would hit it"
  - "Offender totals are stored attributes, not aggregates; the only aggregates are on Agency"
  - "a before/after tenant read in dev needs auth on :4010 for a token; :4002 is the stack's dev container, not source"
artifacts:
  - mix.exs
  - mix.lock
  - CHANGELOG.md
  - CLAUDE.md
enables:
  - "the next release (0.2.2) carries the Ash and SvelteKit 3 security fixes"
---

# Session: Ash 3.39 advisories (CLOSED)

## Problem

Hub brief #47: four Hex advisories hit the locked ash 3.38.1, ash_sql 0.8.9 and yaml_elixir 2.12.2. The worst are medium: ash aggregates skip the read policies of the records they read (fixed 3.39.1; floor 3.39.2 for a low generic-action one), and yaml_elixir alias expansion exhausts memory (2.13.0). ash_sql 0.9.1 fixes a low tenant one. Hex 2.7+ in CI may fail `deps.get` on these.
Plan: `.claude/plans/2026-12-07-ash-advisories-2.md` (from `~/.claude/plans/wondrous-toasting-plum.md`), approved 2026-12-07.

## Todo

- ✅ Build: unlock and fetch ash, ash_sql, yaml_elixir; raise the ash floor in `mix.exs`; check `mix.lock` diff moves only what's needed. Only the three moved: ash 3.39.2, ash_sql 0.9.2, yaml_elixir 2.13.0 (37048317)
- ✅ Build: read the ash 3.38→3.39 and ash_sql 0.8→0.9 changelogs; log breaking changes in Findings.
- ✅ Test: `mix compile --warnings-as-errors`, `format`, `credo --strict`, `ash.codegen --check` (expect no migration). All clean; no migration
- ✅ Test: `mix test --warnings-as-errors` in both roles; inspect aggregate/policy tests (offender totals, tenant reads). Admin 1448 passed, tenant 96 passed, 0 failures (F1, F2)
- ✅ Test: `MIX_ENV=test mix dialyzer`, `sobelow`, `.githooks/deps-audit.sh` (0 advisories). Dialyzer passed (17 known, all skipped), sobelow and the audit clean
- ✅ Verify: dev smoke read-only — start the backend, hit `/api/tables/offenders` with a test tenant session and compare an offender's totals before/after (no DB writes). Done as a boot smoke instead (F3): the tenant role from source on :4092, `/health` 200, `/api/tables/cases` and `/api/notices` 401 unsigned; stopped after
- ✅ Close: commit, push (Jason's go), comment on and close #47 (Jason's go). Pushed `6170c970..109ed2a6` (pre-push passed), CI green (run 47781085258); #47 and #42 commented and closed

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
| 1 | Nit | ash 3.39.1 | Aggregates (and a page's count) are now refused over a resource whose read policy needs a runtime check. Ours can't: the only checks are `SystemActor`, `AdminActor` and `TenantRead`, all `Ash.Policy.SimpleCheck`s decided from the actor. The agency aggregates (archival tests) and the notices count cap (tables-controller tests) pass | Take | No change needed |
| 2 | Nit | plan | The plan's "offender totals" are stored attributes (`Offender.total_cases/total_notices`), not aggregates, so the aggregate fix can't change them. The only aggregates are `Agency.total_cases/total_fines/last_sync` over cases | Take | Pass rule 4 checked by the tests instead (F3) |
| 3 | Nit | dev | Pass rule 4's before/after tenant read wasn't possible: :4002 is the stack's dev container (old image, not source), and auth (:4010) is down, so no tenant token. A local admin-role server would start Oban against the dev DB (writes), so not used | Take | Boot smoke in the tenant role instead (todo 6) |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|

## Outcome

**Success.** The Ash advisory round 2 is cleared with no code change; it reaches prod at the next deploy.

Pass rule:
1. **PASS**: mix.lock has ash 3.39.2, ash_sql 0.9.2 and yaml_elixir 2.13.0.
2. **PASS**: `.githooks/deps-audit.sh` reports 0; CI green on all jobs (run 47781085258).
3. **PASS**: compile, format, credo, `ash.codegen --check`, tests in both roles (admin 1448, tenant 96, 0 failures), dialyzer, sobelow; the pre-push hook ran the frontend checks too.
4. **PASS, by other means** (F2, F3): the offender totals are stored columns, so the aggregate fix can't change them, and the tests cover the agency aggregates and the notices count. The dev before/after read wasn't possible (no auth on :4010; :4002 is the container), so a tenant boot smoke from source stood in.

Issues: #47 closed; #42 closed (drift.sh VERSIONS PASS, with #48).
Docs: CLAUDE.md's Key Dependencies line now says Ash 3.39 (floor 3.39.2). Nothing else changed: no route, auth contract or public page change.
Changelog: a Security entry under [Unreleased], Operators.
Knowledge: none; no fleet note changes.

