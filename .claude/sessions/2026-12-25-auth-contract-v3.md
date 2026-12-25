---
session: Auth contract v3
type: bugfix
status: active
opened: 2026-12-25
version: "0.4"
plan: ~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md   # approved 2026-12-25; copied to .claude/plans/ at close
issue: "#65"
---

# Session: Auth contract v3 (ACTIVE)

## Problem

Auth's contract v3 (C9, 2026-12-22) narrows the tenant `role` to `owner`, `admin` and `member`. Any other value, `viewer` included, gets no access (K17). It also adds `org_kind`, which an app that uses it must read as `personal` when missing or unknown (K46). Auth prod runs v0.16.0, so v3 is live.

Enforcement still accepts `viewer` (`Tenant.Actor` `@roles`, and `frontend/src/lib/stores/session.ts`). Auth no longer issues it, so this is contract hygiene, not a live hole. Enforcement doesn't use `org_kind`: published data is the same for every account, so K46 is `n.a.`

Jason, 2026-12-25: code only (no release or deploy).

Plan: `~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md`, approved 2026-12-25.

## Todo

- ✅ Reproduce: `viewer` refused and `org_kind` tests (fail first); `viewer` fixtures moved to `member`
- ✅ Fix: `Tenant.Actor` roles and type; `session.ts` role type
- ⬜ Verify: C3c (no `org_id`-keyed rows); the profile's Checks; grep for tenant `viewer`
- ⬜ Push (your go), CI green
- ⬜ Close: CHANGELOG, v0.4 row, #65 comment and close (your go), session close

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

## Scope

- **In:** `Tenant.Actor`, `JwtAuth`'s tests, `TenantRead`'s test, `frontend/src/lib/stores/session.ts`, `layout.test.ts`; CHANGELOG, roadmap, session doc.
- **Out:** `apps.<app>` handling; `org_kind` reading; `GET /api/session`'s response shape; any release or deploy.
- **Image role:** tenant.
- **Cross-service:** none (it follows auth's published contract).

## Parking list

None.

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|

## Reproduce and fix (`e3c60b2a`)

- **Tests:**
  - `jwt_auth_test.exs`: a new refused case, "role viewer", and an `org_kind` case (personal, company and missing all get access as a member); "every tenant role" is now owner, admin and member;
  - `tenant_read_test.exs` and `layout.test.ts`: the viewer fixtures are now member;
  - `TenantSession.claims/1` carries `org_kind: "company"`, as v3 tokens do.
- **Before the fix:** the viewer case failed (36/37). After it, admin 37 passed and tenant 45 passed.
- **The fix:** `Tenant.Actor` `@roles` and `@type` drop viewer, and the moduledoc records K46 `n.a.`; the `session.ts` role type drops `'viewer'`.
- **Grep:** no tenant-role `viewer` is left. The remaining hits are the refusal test, a comment, and `apps.test.ts`'s app role `control: 'viewer'`.
- **C3c:** nothing in `lib/` keys data by `org_id` (it's only on `Tenant.Actor`), so there's nothing to re-key.
- **The pre-commit hook passed:** format, compile, credo, codegen, and the frontend's format, lint, check and check:admin. The pre-push hook runs the rest.

