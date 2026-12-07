# Plan: Ash advisory round 2 (#47)

**Type:** ops · **Title:** Ash 3.39 advisories · **Slug:** `2026-12-07-ash-advisories-2`

## Context

"Priority gh issue(s)": of the 26 open issues, #47 is the only security one. Five Hex advisories hit this repo's locked versions (ash 3.38.1, ash_sql 0.8.9, yaml_elixir 2.12.2):

| Package | Advisory | Sev | Fixed |
|---|---|---|---|
| ash | EEF-CVE-2026-140867: aggregates skip the read policies of the records they read | MEDIUM | 3.39.1 |
| ash | GHSA-q472-8jmg-pv57: generic actions ran transaction hooks before authorization | LOW | 3.39.2 (the floor) |
| ash_sql | EEF-CVE-2026-128360: aggregates given a tenant read in the enclosing tenant | LOW | 0.9.1 |
| yaml_elixir | EEF-CVE-2026-140436: alias expansion, memory exhaustion | MEDIUM | 2.13.0 |

ash_authentication isn't used here (not in mix.lock). The hub and calibration took these with no code changes. Hex 2.7+ in CI may fail `deps.get` on the old versions, so CI is at risk until this lands.

**The one real behaviour risk:** the ash fix makes aggregates apply the related resource's read policies. Our aggregates (offender totals, counts on agencies/legislation) now get filtered by the policies of `Case`/`Notice`/etc. For an `Admin.Actor`/`system` actor that changes nothing; for a `Tenant.Actor` reading the published copy it should also change nothing (tenants may read the published resources), but that's exactly what the tests must prove. An aggregate that drops to 0 for a tenant = a policy gap, which is the stop (we don't loosen policies without Jason).

**Not taken (one line each for Jason):** #49 `/reports` zeros → belongs with the pending `2026-11-28-svelte-version-reports` session (resume it next); #50 fleet design kit (large; its own session); #42 frontend rows done by #48, backend rows here; #43 roadmap (no `.claude/versions/` yet). GlitchTip: 0 open in both projects.

**Version:** none — no `.claude/versions/` (adopting it is #43). Serves #47 and #42's backend floors.

## Scope

**In:** `mix.lock` only (plus `mix.exs` if a floor `>= 3.39.2` is wanted in the requirement — yes: `{:ash, "~> 3.39 and >= 3.39.2"}` so the floor can't regress). Updated via `mix deps.unlock ash ash_sql yaml_elixir && mix deps.get` (auth's tip; doesn't drag ecto/postgrex/spark). If ash 3.39.2 needs a newer ash_postgres/spark/ash_phoenix, move only what `deps.get` demands.
Any code fix the tests force (expected: none).

**Out:** ash_authentication (unused), Oban (#12), unrelated deps bumps, any policy change (that's a stop), frontend.

**Image roles:** both (shared deps). **Cross-service:** none (no auth contract or route changes).

## Todos (Build / Test / Verify / Close)

1. Build: unlock and fetch ash, ash_sql, yaml_elixir; raise the ash floor in `mix.exs`; check `mix.lock` diff moves only what's needed.
2. Build: read the ash 3.38→3.39 and ash_sql 0.8→0.9 changelogs; log breaking changes in Findings.
3. Test: `mix compile --warnings-as-errors`, `format`, `credo --strict`, `ash.codegen --check` (expect no migration).
4. Test: `mix test --warnings-as-errors` in both roles; inspect aggregate/policy tests (offender totals, tenant reads).
5. Test: `MIX_ENV=test mix dialyzer`, `sobelow`, `.githooks/deps-audit.sh` (0 advisories).
6. Verify: dev smoke read-only — start the backend, hit `/api/tables/offenders` with a test tenant session and compare an offender's totals before/after (no DB writes).
7. Close: commit, push (Jason's go), comment on and close #47 (Jason's go).

## Pass rule
- mix.lock: ash ≥ 3.39.2, ash_sql ≥ 0.9.1, yaml_elixir ≥ 2.13.0.
- `.githooks/deps-audit.sh` reports 0; CI green on all jobs after push.
- All profile backend checks pass in both roles; frontend checks untouched (hook runs them).
- Offender/aggregate figures for a tenant read unchanged in dev.

**The stop:** back to Jason if (a) a test shows an aggregate changing for a tenant or admin actor (a policy question); (b) the upgrade needs a migration or pulls in ecto/postgrex/spark majors; (c) two honest attempts fail on one error (offer the debugger); (d) the time box runs out.

## Agents
`sertantai:summariser` (Haiku) for test/dialyzer output. No Fable agents.

## Runs that write (each Jason's go)
- `git push` to main; comment/close #47. No migrations, no dev DB writes (`ash.codegen --check` only), no images or deploys — release at the next deploy.

## Time box
~1.5 h.

## Verification
Repo root: `mix compile --warnings-as-errors && mix format --check-formatted && mix credo --strict && mix ash.codegen --check && mix test --warnings-as-errors && ENFORCEMENT_ROLE=tenant MIX_BUILD_PATH=_build/test_tenant mix test --warnings-as-errors && MIX_ENV=test mix dialyzer && mix sobelow --exit && .githooks/deps-audit.sh`. After push: CI green; `gh run list -L1`.
