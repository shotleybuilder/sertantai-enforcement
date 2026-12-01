---
session: Dependency upgrades
type: ops
status: active
opened: 2026-12-01
plan: ~/.claude/plans/dependency-upgrades-12.md   # approved 2026-12-01; copied to .claude/plans/ at close
issue: "#12"
---

# Session: Dependency upgrades (ACTIVE)

## Problem

`mix deps.audit` reports 34 advisories in 13 packages (#12 listed 36; `ash_authentication`'s critical one went when step 4b removed local login). The suspended blocking-hooks session can't make `deps.audit` block until they're cleared or documented, and Ash 3.7.6's generated `input/1` leaves 6 compile warnings under Elixir 1.20 (fixed from Ash 3.20).
Plan: `~/.claude/plans/dependency-upgrades-12.md`, approved 2026-12-01.

## Todo

- ✅ Prepare: baseline (audit, warnings, tests, codegen, Dialyzer in background); read the breaking changes for ash, ash_postgres, ash_graphql, ash_json_api, ash_oban, ash_events, ash_rate_limiter, req — audit 35; 6 Ash warnings; admin 1,359 / tenant 93; codegen clean; Dialyzer 18 (after stage 2, Finding 3). Ash minors list no breaking changes; req 0.6/0.7's do (below)
- ✅ Change: remove `tesla` and `hackney`; HTTP stack upgrades (phoenix, plug, bandit, finch/mint, postgrex, swoosh) — also `ash_graphql`, `ash_rate_limiter`, `hammer` (Decision 1); audit 35 → 5; admin 1,359 / tenant 93 passed, only the 6 Ash warnings
- ✅ Change: Ash family to latest, `ash_archival` pin dropped; codegen check (migration = Jason's go) — ash 3.38.1, ash_postgres 2.16, ash_json_api 1.8, ash_events 0.8.2, ash_archival 2.0.5, ash_oban 0.10.2 (oban held at 2.20, parked), ecto 3.15, decimal 3.2; `number` removed (Finding 4); codegen: no changes; both suites green, 0 app warnings
- ✅ Change: `req` 0.7; `decimal` 3 / `absinthe_plug` if reachable, else documented exceptions — req 0.7.5 (with `ash_diagram` 0.2.3, whose 0.1 pinned req 0.5); decimal 3.2 came with Ash; absinthe_plug went with ash_graphql. **`mix deps.audit`: No vulnerabilities found**, so there are no exceptions and `.deps-audit-ignore` can start empty
- ✅ Verify: pass rule 1–5, 7; dev smoke in both roles — audit clean; 4 builds `--warnings-as-errors`; admin 1,359 / tenant 93 (`--warnings-as-errors`); codegen clean; format, credo 0; Dialyzer 17 (baseline 18, none new, Finding 11); smoke below. signed-in tenant read through the hub done (Jason, 2026-12-01)
- ✅ Docs: #12 comment with what moved and the exceptions (Jason's go); session doc; CLAUDE.md "Key Dependencies" if versions named there change — CLAUDE.md updated (b7ca29b7); 12 commits pushed and the #12 comment posted, #12 closed (Jason's go, 2026-12-01)
- ⬜ Close; then resume `2026-11-30-blocking-hooks`

## Pass rule (fixed)

1. `mix deps.audit` shows 0 advisories, or only those recorded as documented exceptions with a reason (expected: at most `decimal` and `absinthe_plug`).
2. `mix compile --warnings-as-errors` passes in dev and test, both roles (the 6 Ash `input/1` warnings gone).
3. `mix test` passes, admin and tenant; `mix format --check-formatted` and `mix credo --strict` stay at 0.
4. `mix ash.codegen --check` reports no changes (or the migration Jason approved is generated and applied).
5. Dialyzer has no errors beyond the baseline's (18 after the ignores, taken after stage 2 with `--no-list-unused-filters`: dialyxir drops the list when the 7 stale filters are present).
6. The dev smoke works in both roles: admin on :4002 (a scrape dry-run page, `/admin/releases`, a JSON:API read); tenant's read path through `:tenant_api` and the Electric shape proxy.
7. No test changed in meaning; each edited test is listed with its reason.

**The stop:** back to Jason if an upgrade needs a migration, a data change or a behaviour change; the Ash jump breaks more than ~30 tests or needs a policy rewrite (then split: Ash to an intermediate version here, the rest in a follow-on); a critical/high advisory can't be fixed by any upgrade; at hour 4 the Ash stage isn't green.

## Scope

- **In:** `mix.exs`, `mix.lock`; code changes forced by the upgrades (resources, the `Req` call sites, plugs, config); tests that break because an API changed; `priv/resource_snapshots/` only if codegen needs it (Jason's go). Minor bumps with no advisory ride along where compatible; majors with no advisory (gettext 1.0, tailwind 0.5, phoenix_live_view 1.2, usage_rules 1.x, igniter 0.9, dns_cluster 0.3) are out unless Ash forces one.
- **Out:** the hooks and `.deps-audit-ignore` (blocking-hooks session); frontend npm deps; feature changes; migrations without Jason's go; prod.
- **Image role:** both (shared deps). Admin-only: Oban/ash_oban, the scrapers. Tenant: the `:tenant_api` pipeline, the Electric proxy.
- **Cross-service:** none expected. JWT verification uses `joken`/`jose` (minor bumps only); if `jose` changes, re-run the tenant auth tests.

## Dependencies

- ✅ Admin split step 4b (removed `ash_authentication`) and step 7 (tenant auth), closed.
- ⏸️ `2026-11-30-blocking-hooks`: suspended for this session; resumes after close.

## Parking list

- **Ash's new-behaviour flags** (`deps/ash/documentation/topics/development/backwards-compatibility-config.md`): `keyset_signing_secret` (signed pagination keysets: real security value for the JSON:API), `default_string_length_count: :codepoints`, `policies.no_filter_static_forbidden_reads?: false`, and the rest. Each can change behaviour; a later session should adopt them one by one, with tests.
- **Unmounted JSON:API** (Finding 10): `AshJsonApi.Domain` blocks (e.g. `Configuration`'s `/api/configuration`) with no router forward. Remove them or mount them: like Decision 1, worth a decision.
- **phoenix_live_view 1.2**: held at `~> 1.1.0` (1.1.34); nothing needs 1.2.
- **Oban 2.20 → 2.24** (with `ash_oban` ≥ 0.10.3): Oban 2.21+ ships migration v14 (adds `suspended` to `oban_job_state`) and lists `suspended` in its unique-job states, so it needs the v14 migration in `workbench` (and `public`) first. No advisory on Oban; held at `~> 2.20.0` here so this session needs no migration. Belongs in its own small session (a migration: Jason's go).

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Major | `mix.exs` | `tesla` and `hackney` are unused (no reference in `lib/`, `config/`, or any dep): 9 advisories for nothing. | Take | removed (stage 2) |
| 2 | Major | `Configuration` domain | `ash_graphql` was wired on one domain with queries and mutations (`authorize?(false)`), but there's no Absinthe schema or `/graphql` route, so nothing served it. It pulled `absinthe` and `absinthe_plug` (3 advisories, one unpatched). `ash_rate_limiter` and `hammer` were unused apart from a config block. | Take (Decision 1) | removed (stage 2) |
| 3 | Nit | Dialyzer | dialyxir 1.4.6 crashes formatting warnings under Elixir 1.20 (`Enumerable not implemented for BitString` in `PatternMatch.format_short/1`), so there's no pre-upgrade Dialyzer baseline. | Take | dialyxir bumped; baseline taken after stage 2, before Ash |
| 4 | Major | `mix.exs` | `number` is unused, and it held `decimal` at ≤ 2.x, which blocked ecto 3.14 and so Ash ≥ 3.27.8. | Take (as Decision 1) | removed (stage 3) |
| 5 | Major | `Case`, `Notice`, `Enrichment`, `EnrichmentValidation` | The 8 `check_constraint`s had their arguments shifted: the constraint name sat in the attribute slot and the SQL in the name slot. So no database violation was ever mapped to a field error. Ash 3.38's verifier rejects them. | Take ("do what was intended", as blocking-hooks' Decision 3) | `check_constraint(attribute, "<db name>")`, SQL kept as a comment; no `check:`, so codegen is unchanged (stage 3) |
| 6 | Nit | `Offence` | `load` on two expression calculations (`legislation_reference`, `parent_reference`) does nothing, and Ash 3.38 warns. | Take | removed (stage 3) |
| 7 | Nit | `config/config.exs` | Ash 3.38 requires `default_string_length_count`. | Take | `:mixed` (keeps the old behaviour) |
| 8 | Major | `JwksClient` | Req 0.7 deprecates the top-level `pool_timeout` (a runtime warning on every JWKS fetch). Moving it to `finch:` broke the fetch: `finch:` and `connect_options:` can't be combined (`ArgumentError`, caught by the dev smoke, not the tests, because the tests stub with `plug:`). | Take | `finch: [pool_timeout:, conn_opts: [transport_opts: [timeout:]]]`; checked against auth (200) and an unroutable host (timeout); JwksClient tests 9 passed |
| 9 | Nit | `endpoint.ex` | In the tenant role, the dev-only `Phoenix.Ecto.CheckRepoStatus` logs "Could not create schema migrations table" on every request (the tenant DB role can't see `workbench.schema_migrations`). Seen after the upgrade (ecto 3.15 / phoenix_ecto 4.7). | Take | the plug is compiled in the admin role only |
| 10 | Nit | plan | The plan's smoke named "a JSON:API read", but no `AshJsonApi.Router` is mounted: the `json_api` blocks on the domains serve nothing. | Note | none (parked) |
| 11 | Major | `Releases` specs | Dialyzer 18 → 39: 22 × `Unknown type: Ash.Resource.record/0`. Ash 3.38 defines `Ash.Resource.record()` only on OTP < 29. | Take | `Ash.Resource.Record.t()` (the same type) in the 5 Releases files; Dialyzer 17, none new |

## Decision 1: unused dependencies

`ash_graphql` (no schema, no route), `ash_rate_limiter` and `hammer` are unused. Remove them, or upgrade them? Recommended: remove (clears the `absinthe` advisories, including `absinthe_plug`'s, which has no patch). **Jason, 2026-12-01: remove all three.**

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|

## req 0.5 → 0.7: what changed for us

The breaking changes in 0.6/0.7, checked against our 27 call sites (`lib/`):
- `follow_redirects` / `output` steps removed, `run_finch` / `run_plug` replaced: none used. The `plug:` option (the `Req.Test` stubs in `JwksClient` and `ElectricProxyController`) still works; their tests pass.
- GET with a body becomes POST; `params` overwrite instead of appending: no GET sends a body; the one `params:` call (`DateBackfill`, archive.org) sets it once.
- **Decompression is opt-in (0.6.1), and CSV/archive decoding is off (0.6.0):** the scrapers parse HTML, and the two PDF parsers stream into files. A read-only fetch (`mix run --no-start`, no app, no DB) of 6 regulator pages (SEPA, NRW, NFCC, OPSS, ORR, EA) under 0.7: every one 200, plain HTML, no `content-encoding`. JSON still decodes by default.

## Dev smoke (2026-12-01)

- **Tenant** (`ENFORCEMENT_ROLE=tenant`, :4002, Bandit 1.15): JWKS fetched from auth (1 key); `/api/session` and `/api/electric/v1/shape` 401 without a session; Electric 401 without the secret; no errors or deprecations in the log after Findings 8–9. Signed-in read (Jason through the hub, then `/cases`, `/notices`, `/offenders` on :5174): `/api/session` 200 and 35 shape requests through the proxy, all 200 (the ~20 s ones are Electric's live long-polls); no errors, warnings or 401s.
- **Admin** (:4003, Oban in `testing: :manual`, so no cron and no queues: the monthly ORR scrape is due at 07:00 today): `/health`, `/api/agencies`, `/api/offences`, `/api/admin/stats`, `/api/scraping/sessions`, `/api/duplicates?type=cases|notices|offenders`, `/api/admin/releases` and a release's detail, `/api/admin/release-holds`, `/api/unified-data`, `/api/public/dashboard/stats`, `/`: all 200 with the dev admin actor. No new errors in the log.
