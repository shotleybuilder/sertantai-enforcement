---
session: Admin Split, Step 1 (Compile-Time Role)
type: feature
status: active
opened: 2026-11-28
plan: ~/.claude/plans/sharded-noodling-fox.md   # approved 2026-11-28; copied to .claude/plans/ at close
issue: "#18"
---

# Session: Admin Split, Step 1 (Compile-Time Role) (ACTIVE)

## Problem

This is step 1 of #18 (`docs-dev/architecture/admin-production-split.md` v1.2, §4.1, §4.2 and §6 row 1). One repo builds a tenant image and an admin image, with the role fixed at compile time. The tenant image serves no admin route and starts no Oban. Nothing writes to a database, and nothing is deployed.
Plan: `~/.claude/plans/sharded-noodling-fox.md`, approved 2026-11-28.

## Todo

- ⬜ Build: record the baseline; `ENFORCEMENT_ROLE` in `config.exs` with validation and the prod guard; `EhsEnforcement.Role`
- ⬜ Build: router scopes by role; Oban child by role in `application.ex`
- ⬜ Build: split the write actions of the 5 mixed controllers into `Api.Admin.*`, with paths and shapes unchanged
- ⬜ Build: Dockerfile `ARG ENFORCEMENT_ROLE` (no default); `build.sh --role`
- ⬜ Test: tenant and admin router tests and the role test; `:tenant` tags; `test_helper` tenant mode; the CI `test-tenant` job
- ⬜ Verify in dev: pass rules 2–8 for both roles; the doc updated to v1.3
- ⬜ Close: `/session-close`; commit by path; push on Jason's go

## Pass rule (fixed)

1. A **baseline** of `mix test` at HEAD is recorded before any change.
2. `mix compile --warnings-as-errors` passes for the admin role (default) **and** with `ENFORCEMENT_ROLE=tenant MIX_BUILD_PATH=_build/test_tenant`.
3. `mix test` under admin has no failures beyond the baseline, and the new admin tests pass.
4. `ENFORCEMENT_ROLE=tenant mix test` (with the tenant build path) passes, including every 404 assertion and the Oban check.
5. `mix phx.routes` under each role matches the plan's lists exactly. The output is saved to the scratchpad.
6. With no role set, a prod-env config read raises: `elixir -e 'Config.Reader.read!("config/config.exs", env: :prod)'`.
7. `mix format --check-formatted` passes, and `mix credo --strict` shows no new issues against the baseline.
8. `git diff --stat` touches only the files in Scope. No `/api` path or response shape has changed, and there's no frontend change.

**The stop:** go back to Jason if:
- a controller split would change an `/api` path or a response shape;
- tenant-path code needs Oban, a local `User` or the browser scope;
- the baseline failures are too many to judge pass rules 3 and 4;
- the change grows past about 25 files.

## Scope

- **In:**
  - `config/config.exs`, `lib/ehs_enforcement/role.ex` (new), `router.ex`, `application.ex`;
  - the 5 mixed API controllers and the new `api/admin/*`;
  - `Dockerfile`, `scripts/deployment/build.sh`, `.github/workflows/ci.yml`, `test/test_helper.exs`;
  - the new tests, and `:tenant` tags on the tenant-safe tests;
  - the decision doc, updated to v1.3.
- **Out:**
  - auth (step 7);
  - the schemas and DB roles (step 3);
  - policies and the actor (step 4);
  - the frontend (step 5);
  - `deploy-prod.sh` and the stack (step 8);
  - removing NL Query (step 7).
- **Cross-service:** none. Prod nginx's `/live/` location becomes unused by the tenant image (a note for step 8).

## Dependencies

- ✅ Admin/production architecture decided (closed 2026-11-28; doc v1.2)

## Decision 1: Two details changed from doc v1.2 (approved with the plan, 2026-11-28)

- **The tenant router has no browser scope.** Prod nginx sends only `/api/`, `/live/`, `/health` and `/electric/` to Phoenix, so Phoenix's browser routes aren't reachable in prod anyway. This replaces §4.3's tenant `:browser` variant.
- **`/api/user` is admin-only in step 1.** It needs a local `User`. Step 7 adds a tenant version.
- **Inverse test tagging.** Tenant-safe tests get `@moduletag :tenant`, rather than about 90 files getting `role: :admin`.

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Major | stack nginx, enforcement conf | `/auth/*` (the GitHub OAuth callback) isn't proxied to Phoenix, so admin sign-in can't work in prod as deployed | Parked | Retired in step 4; the admin host in step 8 routes everything through oauth2-proxy |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
