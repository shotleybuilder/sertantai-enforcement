---
session: Admin Split, Step 1 (Compile-Time Role)
type: feature
status: pending
opened: 2026-11-28
---

# Session: Admin Split, Step 1 (Compile-Time Role) (PENDING)

## Problem

Step 1 of `docs-dev/architecture/admin-production-split.md` (§4.1, §4.2, §4.3, §6). It builds tenant and admin images from one repo, with the role fixed at compile time (`ENFORCEMENT_ROLE`). The tenant image's router has no admin scopes and starts no Oban. Its `:browser` pipeline and live sessions don't read local users. The mixed controllers are split. CI runs both roles. Nothing writes to a database.

## Todo (draft; re-plan in plan mode)

- ⬜ Build: `config :ehs_enforcement, :role` from the build arg; the router, `application.ex` and Oban by role
- ⬜ Build: the tenant `:browser` and live-session variant; `Consent.Plug` on `:current_tenant_sub`
- ⬜ Build: split the mixed controllers (cases, notices, offenders, offences, agencies) into tenant reads and admin writes
- ⬜ Test: two CI jobs; the `role: :admin` tag; tenant 404s on every admin path in §4.2
- ⬜ Verify in dev: both roles compile with warnings as errors; `mix test` passes for both
- ⬜ Close
