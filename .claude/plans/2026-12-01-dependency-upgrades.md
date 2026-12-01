# Plan: Dependency upgrades (#12)

**Type:** `ops` · **Session:** new, `.claude/sessions/2026-12-01-dependency-upgrades.md` · **Issue:** #12 (closed by this work; Jason's go)
**Depends on:** `2026-11-30-blocking-hooks` (suspended for this; resumes after). Closed sessions it builds on: the admin split steps 4b (removed `ash_authentication`) and 7 (tenant auth).

## Context

`mix deps.audit` today: **34 advisories in 13 packages** (#12 listed 36; `ash_authentication`'s critical one went with step 4b's removal of local login). The blocking-hooks session can't make `deps.audit` block until these are cleared or documented, and the Ash 3.7.6 `input/1` compile warnings (6 left under Elixir 1.20) go only with Ash ≥ 3.20.

What I measured (2026-12-01):
- **`tesla` and `hackney` are unused:** no reference in `lib/` or `config/`, and nothing depends on them. Removing both clears 9 advisories with no code change.
- **`req` 0.5.15 → 0.7.x:** 24 files in `lib/` use it (the scrapers, the AI client). 0.6/0.7 changed defaults, so read the changelog and run the scraper tests.
- **The Ash family is far behind:** ash 3.7.6 → 3.38.1, ash_postgres 2.6 → 2.16, ash_graphql 1.8 → 1.13 (pulls absinthe ≥ 1.10.2), ash_json_api 1.4 → 1.8, ash_oban 0.5 → 0.10, ash_events 0.5 → 0.8, ash_archival pinned `== 2.0.4` (2.0.5 needs ash ~> 3.34), ash_rate_limiter 0.2 → 2.0.
- **The HTTP stack is patch/minor:** phoenix 1.8.1 → 1.8.17, plug → ≥ 1.18.3, bandit 1.8 → 1.15, mint → ≥ 1.9 (via finch 0.20 → 0.25), postgrex 0.21 → 0.23, swoosh → 1.30.
- **Likely leftovers:** `decimal` 2.x → 3.0 needs ecto/ash/absinthe to allow `~> 3.0`; `absinthe_plug` has no patched release.

**Aim:** every advisory in #12 is fixed by an upgrade, or (only where no fix is reachable) listed with its reason for the ignore file, and the app behaves as before.

## Approach (one commit per stage; tests green after each)

1. **Baseline:** record `deps.audit`, the compile warnings in both roles, both test suites, `ash.codegen --check`, and one Dialyzer run (in the background, as the "no new errors" reference).
2. **Remove the unused:** `tesla` and `hackney` out of `mix.exs`; `mix deps.unlock --unused`.
3. **HTTP stack:** `mix deps.update phoenix plug bandit finch mint postgrex swoosh phoenix_ecto ecto_sql`. Fix any deprecation the compile shows.
4. **Ash family:** raise the requirements and update together: ash, ash_postgres, ash_phoenix, ash_graphql (+ absinthe), ash_json_api, ash_oban (+ oban), ash_events, ash_archival (drop the `== 2.0.4` pin), ash_rate_limiter, ash_cookie_consent if it constrains. Read each changelog's breaking changes first and list the ones that touch us. Then `mix ash.codegen --check`: if it wants a migration (new snapshot shape or real schema change), **stop and show Jason** before generating anything.
5. **`req` to 0.7:** fix call sites for changed options/defaults; scraper and AI-client tests.
6. **`decimal` 3 / `absinthe_plug`:** take them if the tree allows; otherwise record each as a documented exception (advisory ID, why it can't move, what unblocks it) in the session doc and on #12. The blocking-hooks session writes those into `.deps-audit-ignore`.
7. **Smoke in dev:** the admin app on :4002 (a scrape dry-run page, `/admin/releases`, a JSON:API read) and the tenant app's read path through `:tenant_api` + the Electric shape proxy.

Other minor bumps that `hex.outdated` shows (ex_doc, dialyxir, sobelow, oban, joken/jose, telemetry) ride along where they're compatible; major bumps with no advisory (gettext 1.0, tailwind 0.5, phoenix_live_view 1.2, usage_rules 1.x, igniter 0.9, dns_cluster 0.3) are **out**, unless an Ash upgrade forces one.

## Scope

- **In:** `mix.exs`, `mix.lock`; code changes forced by the upgrades (resources, the `Req` call sites, plugs, config); tests that break because an API changed (each listed with its reason); `priv/resource_snapshots/` only if codegen needs it (Jason's go).
- **Out:** the hooks and `.deps-audit-ignore` (blocking-hooks session); frontend npm deps; feature changes; migrations without Jason's go; prod.
- **Image role:** both (shared deps). Admin-only: Oban/ash_oban, the scrapers. Tenant: the `:tenant_api` pipeline, Electric proxy.
- **Cross-service:** none expected. JWT verification uses `joken`/`jose` (minor bumps only); auth's claims and JWKS unchanged. If `jose` changes, re-run the tenant auth tests.

## Pass rule (fixed)

1. `mix deps.audit` shows 0 advisories, or only those recorded as documented exceptions with a reason (expected: at most `decimal` and `absinthe_plug`).
2. `mix compile --warnings-as-errors` passes in dev and test, both roles (the 6 Ash `input/1` warnings gone).
3. `mix test` passes, admin and tenant; `mix format --check-formatted` and `mix credo --strict` stay at 0.
4. `mix ash.codegen --check` reports no changes (or the migration Jason approved is generated and applied).
5. Dialyzer has no errors beyond the baseline's.
6. The dev smoke (Approach 7) works in both roles.
7. No test changed in meaning; each edited test is listed with its reason.

**The stop.** Back to Jason if:
- an upgrade needs a migration, a data change, or a behaviour change;
- the Ash jump breaks more than ~30 tests, or needs a policy rewrite (then split: Ash to an intermediate version here, the rest in a follow-on);
- a critical/high advisory can't be fixed by any upgrade;
- at hour 4 the Ash stage isn't green.

## Todos (phases of `ops`)

- ⬜ Prepare: baseline (audit, warnings, tests, codegen, Dialyzer in background); read the breaking changes for ash, ash_postgres, ash_graphql, ash_json_api, ash_oban, ash_events, ash_rate_limiter, req
- ⬜ Change: remove `tesla` and `hackney`; HTTP stack upgrades (phoenix, plug, bandit, finch/mint, postgrex, swoosh)
- ⬜ Change: Ash family to latest, `ash_archival` pin dropped; codegen check (migration = Jason's go)
- ⬜ Change: `req` 0.7; `decimal` 3 / `absinthe_plug` if reachable, else documented exceptions
- ⬜ Verify: pass rule 1–5, 7; dev smoke in both roles
- ⬜ Docs: #12 comment with what moved and the exceptions (Jason's go); session doc; CLAUDE.md "Key Dependencies" if versions named there change
- ⬜ Close; then resume `2026-11-30-blocking-hooks`

## Agents

- `summariser` (Haiku): test runs, Dialyzer, long changelogs if needed.
- No Fable agents unless Jason asks.

## Runs that write (each Jason's go)

1. `mix ash.codegen` / `mix ash.migrate`, if the Ash upgrade needs a migration.
2. Pushes to GitHub (the 5 commits already waiting plus this session's).
3. The #12 comment and closing #12.

No dev DB data changes, Docker builds or prod.

## Time box

6 hours, with the hour-4 check in the stop.
