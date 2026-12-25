# Plan: auth contract v3 (#65)

**Type:** `bugfix` · **Slug:** `2026-12-25-auth-contract-v3` · **Issue:** #65
**Aim:** the tenant image accepts only `owner`, `admin` and `member` as the tenant `role`, as auth's contract v3 requires (K17). `org_kind` is recorded as not used (K46 `n.a.`).
**Version:** `"0.4"`, Must row "#65 Auth contract v3 (`role` owner/admin/member, `org_kind`)".

## Context

- Auth's contract v3 (2026-12-22, C9):
  - the tenant `role` is `owner`, `admin` or `member`; anything else, `viewer` included, gets **no access** (K17);
  - a new claim, `org_kind` (`personal` or `company`); an app that uses it reads a missing or unknown value as `personal` (K46, `n.a.` if unused).
- **Auth prod runs v0.16.0** (`2026-12-25-1ebdde2`), so v3 is live now, and contract v4 (`apps.enforcement`, nothing required) has shipped too.
- **Enforcement today still accepts `viewer`:**
  - `lib/ehs_enforcement/tenant/actor.ex:15,18`: the `@roles` map and the type list four roles;
  - `frontend/src/lib/stores/session.ts:11`: the type does too.

  A `viewer` token would get access, against K17. Auth no longer issues one (every org viewer became a member), so this is contract hygiene, not a live hole.
- **Tests that use `viewer` as a tenant role:**
  - `test/ehs_enforcement_web/plugs/jwt_auth_test.exs:80` ("with every tenant role");
  - `test/ehs_enforcement/admin/tenant_read_test.exs:34`;
  - `frontend/src/routes/layout.test.ts:28,84`.
  - `apps.test.ts:57`'s `control: 'viewer'` is an app role and stays.
- **`org_kind`:** enforcement serves the same published data to every account, with no org features. So it doesn't read `org_kind`, and K46 is `n.a.` (my answer to the issue's "decide" item). The tenant-model decision gives personal workspaces "data-out features only"; enforcement is read-only data, so nothing differs.
- **C3c (org re-key):** answered in the issue; nothing to do. Enforcement keeps no rows keyed by `org_id` (`app.consent_settings` is keyed by user).

## Approach

1. **Tests first** (they fail now):
   - `jwt_auth_test.exs`:
     - "with every tenant role" becomes `~w(owner admin member)`;
     - a new refused case, `role viewer` (beside "role superuser"), gets a 401;
     - a test that `org_kind` (`personal`, `company`, missing) doesn't change access.
   - `tenant_read_test.exs`: the helper's role becomes `member`.
   - `layout.test.ts`: `signIn('viewer')` becomes `member`, and the union type drops `viewer`.
2. **The fix:**
   - `Tenant.Actor`: drop `viewer` from `@roles` and `@type role`, and update the moduledoc ("auth's three tenant roles, contract v3").
   - `session.ts`: the `role` union drops `'viewer'`.
3. **Check C3c's claim:** confirm nothing keys rows by `org_id` (grep `org_id` in `lib/`, the resources); if anything does, stop.
4. **Paperwork:**
   - CHANGELOG Unreleased, Security: "a tenant `role` of `viewer` is refused (auth contract v3, K17)";
   - the v0.4 row;
   - a comment on #65 (your go) giving K17 done, K46 `n.a.`, C3c none, v4 none; then close it.

## Scope

- **In:** `Tenant.Actor`, `JwtAuth`'s tests, `TenantRead`'s test, `frontend/src/lib/stores/session.ts`, `layout.test.ts`; CHANGELOG, roadmap, session doc.
- **Out:**
  - `apps.<app>` handling (enforcement doesn't gate on it; C10 open to all);
  - `org_kind` reading;
  - `GET /api/session`'s response shape (unchanged: `role` stays, and only its allowed values narrow);
  - any release or deploy (Jason, 2026-12-25: code only; it ships with the next release).
- **Image role:** tenant (the admin image doesn't read auth tokens).
- **Cross-service:** none. This follows auth's published contract, and the hub and auth are untouched.

## Pass rule (fixed)

1. The new `viewer`-refused test and the edited tests fail before the fix and pass after.
2. The profile's Checks all pass (admin and tenant ExUnit, and the frontend's).
3. A grep finds no `viewer` as a tenant role left in `lib/`, `test/` or `frontend/src` (app roles excepted).
4. Pushed, with CI green (your go). #65 is commented on and closed (your go).

**The stop:**
- `org_id`-keyed rows turn up (C3c needs an answer);
- the `/api/session` shape would have to change;
- a hub or auth change is needed;
- 2 hours pass.

## Todos

- Reproduce: `viewer` refused and `org_kind` tests (fail first); `viewer` fixtures moved to `member`
- Fix: `Tenant.Actor` roles and type; `session.ts` role type
- Verify: C3c (no `org_id`-keyed rows); the profile's Checks; grep for tenant `viewer`
- Push (your go), CI green
- Close: CHANGELOG, v0.4 row, #65 comment and close (your go), session close

## Agents

`sertantai:summariser` for long output, if needed. No review or debug agents.

## Runs that write (each Jason's go)

- The push.
- The #65 comment and close.

## Time box

2 hours.

## Verification

- `mix test test/ehs_enforcement_web/plugs/jwt_auth_test.exs test/ehs_enforcement/admin/tenant_read_test.exs`, in the admin role and in the tenant role (`ENFORCEMENT_ROLE=tenant MIX_BUILD_PATH=_build/test_tenant`).
- `npm run test:run` in `frontend/`.
- Then the full Checks; the hooks run them again at commit and push.
