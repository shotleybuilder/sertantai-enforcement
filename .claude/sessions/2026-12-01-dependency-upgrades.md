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

- ⬜ Prepare: baseline (audit, warnings, tests, codegen, Dialyzer in background); read the breaking changes for ash, ash_postgres, ash_graphql, ash_json_api, ash_oban, ash_events, ash_rate_limiter, req
- ⬜ Change: remove `tesla` and `hackney`; HTTP stack upgrades (phoenix, plug, bandit, finch/mint, postgrex, swoosh)
- ⬜ Change: Ash family to latest, `ash_archival` pin dropped; codegen check (migration = Jason's go)
- ⬜ Change: `req` 0.7; `decimal` 3 / `absinthe_plug` if reachable, else documented exceptions
- ⬜ Verify: pass rule 1–5, 7; dev smoke in both roles
- ⬜ Docs: #12 comment with what moved and the exceptions (Jason's go); session doc; CLAUDE.md "Key Dependencies" if versions named there change
- ⬜ Close; then resume `2026-11-30-blocking-hooks`

## Pass rule (fixed)

1. `mix deps.audit` shows 0 advisories, or only those recorded as documented exceptions with a reason (expected: at most `decimal` and `absinthe_plug`).
2. `mix compile --warnings-as-errors` passes in dev and test, both roles (the 6 Ash `input/1` warnings gone).
3. `mix test` passes, admin and tenant; `mix format --check-formatted` and `mix credo --strict` stay at 0.
4. `mix ash.codegen --check` reports no changes (or the migration Jason approved is generated and applied).
5. Dialyzer has no errors beyond the baseline's.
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

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
