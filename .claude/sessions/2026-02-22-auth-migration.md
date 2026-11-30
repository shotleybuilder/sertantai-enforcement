---
session: 'Auth migration: HS256 to EdDSA/JWKS'
status: closed
opened: 2026-02-22
closed: 2026-11-30
outcome: partial
summary: 'Legacy session doc. Phase 1 (EdDSA/JWKS backend) is in code; the rest is superseded by
  2026-11-30-admin-split-tenant-auth (admin split step 7, #15), which closes this session.'
---

# Auth Migration: HS256 to EdDSA/JWKS

**Started**: 2026-02-22
**Reference**: `~/Desktop/sertantai-auth/.claude/skills/client-auth-migration/SKILL.md`
**Prior art**: sertantai-legal (completed), sertantai-hub (completed, commit be31da2)

## Context

Enforcement is the most complex migration (per the SKILL.md service-specific notes). It has 3 auth strategies in `FlexibleAuth`:
1. **Tenant JWT** (HS256 via `SERTANTAI_SHARED_TOKEN_SECRET`) — **migrate this to EdDSA/JWKS**
2. **Admin OAuth JWT** (HS256 via `TOKEN_SIGNING_SECRET`) — keep for now
3. **Session auth** (AshAuthentication) — keep for now

Additionally, enforcement has a Gatekeeper controller for ElectricSQL shape authorization that signs shape tokens with the shared secret — this also needs migrating.

## Todo

### Phase 1: Backend Auth (COMPLETE)

- [x] 1a: Add `{:jose, "~> 1.11"}` to mix.exs deps
- [x] 1b: Create `lib/ehs_enforcement/auth/jwks_client.ex`
- [x] 1c: Create `lib/ehs_enforcement_web/plugs/load_from_cookie.ex`
- [x] 1d: Update `lib/ehs_enforcement_web/plugs/jwt_auth.ex` — EdDSA/JOSE via JwksClient, kept RLS + assigns
- [x] 1e: Update `lib/ehs_enforcement_web/plugs/flexible_auth.ex` — tenant JWT branch to EdDSA, kept admin OAuth + session
- [x] 1f: Update `lib/ehs_enforcement_web/controllers/gatekeeper_controller.ex` — switched shape tokens from Joken/shared-secret to `Phoenix.Token` (uses app's `secret_key_base`). sertantai-legal forwards to auth's `/api/gatekeeper` instead; enforcement keeps local Gatekeeper
- [x] 1g: Add JwksClient to supervision tree in `application.ex` (before Endpoint)
- [x] 1h: Wire LoadFromCookie before JwtAuth in `:api_jwt_authenticated` and before FlexibleAuth in `:api_flexible_authenticated`
- [x] 1i: Config updates: `auth_url` in dev.exs/test.exs/runtime.exs, `test_mode` + `jwks_req_plug` in test.exs, `SERTANTAI_AUTH_URL` required in prod

### Phase 2: Test Infrastructure

- [ ] 2a: Create `test/support/auth_helpers.ex` — Ed25519 test keypair, `setup_auth/1`, `build_token/1`, `build_expired_token/1`, `put_auth_header/2`, default user/org IDs
- [ ] 2b: Update `test/support/conn_case.ex` — import `EhsEnforcement.AuthHelpers`
- [ ] 2c: Rewrite `test/ehs_enforcement_web/plugs/jwt_auth_test.exs` — use `setup :setup_auth`, EdDSA tokens via AuthHelpers instead of Joken/HS256. All 9 existing test cases should be preserved with updated token generation
- [ ] 2d: Create `test/ehs_enforcement/auth/jwks_client_test.exs` — test mode (no key, set key), HTTP fetch with `Req.Test.stub` + `Req.Test.set_req_test_to_shared()`
- [ ] 2e: Run `mix test` — all tests pass

### Phase 3: Frontend Auth (if applicable)

- [ ] 3a: Handle 401 in Electric/TanStack DB client — redirect to hub (`VITE_HUB_URL`)
- [ ] 3b: Verify cookie transport works (browser auto-sends `sertantai_token` cookie to same-domain)
- [ ] 3c: Add `VITE_HUB_URL` to frontend `.env.development`

### Cleanup

- [ ] Remove `SERTANTAI_SHARED_TOKEN_SECRET` from all config files and env examples
- [ ] `mix test` — all pass
- [ ] `mix format` — clean
- [ ] Verify Gatekeeper endpoint still works with new auth

## Key Decisions

1. **Tenant JWT auth → EdDSA/JWKS**: Align with hub and legal. All three client services use the same pattern — JwksClient fetches public key from sertantai-auth's JWKS endpoint, AuthPlug verifies with `JOSE.JWT.verify_strict(jwk, ["EdDSA"], token)`.

2. **Admin GitHub OAuth — keep**: Enforcement has GitHub OAuth for admin users (separate concern from tenant JWT). This uses `TOKEN_SIGNING_SECRET` via Joken/HS256 and AshAuthentication session management. Not part of this migration — leave untouched.

3. **Gatekeeper shape token signing**: Check how sertantai-legal handles this — clients only have the public key so can't sign new tokens with EdDSA.

4. **Joken dependency**: Keep for now (admin OAuth still uses it). Can be removed when/if admin OAuth migrates separately.

## Files to Modify

### New Files
- `lib/ehs_enforcement/auth/jwks_client.ex`
- `lib/ehs_enforcement_web/plugs/load_from_cookie.ex`
- `test/support/auth_helpers.ex`
- `test/ehs_enforcement/auth/jwks_client_test.exs`

### Modified Files
- `mix.exs` — add `{:jose, "~> 1.11"}`
- `lib/ehs_enforcement/application.ex` — add JwksClient to children
- `lib/ehs_enforcement_web/plugs/jwt_auth.ex` — HS256 → EdDSA
- `lib/ehs_enforcement_web/plugs/flexible_auth.ex` — tenant JWT branch HS256 → EdDSA
- `lib/ehs_enforcement_web/controllers/gatekeeper_controller.ex` — shape token signing TBD
- `lib/ehs_enforcement_web/router.ex` — add LoadFromCookie to pipelines
- `config/dev.exs` — add `auth_url`
- `config/test.exs` — add `test_mode`, `auth_url`, `jwks_req_plug`
- `config/runtime.exs` — swap shared secret for auth_url
- `test/support/conn_case.ex` — import AuthHelpers
- `test/ehs_enforcement_web/plugs/jwt_auth_test.exs` — rewrite for EdDSA

## Pitfalls to Watch (from SKILL.md)

1. **Req.Test stubs are process-scoped** — use `jwks_req_plug` config key + `Req.Test.set_req_test_to_shared()` for GenServer cross-process access
2. **Always start JwksClient** even in test mode — use `set_test_key/1` to reset, never `GenServer.stop`
3. **FlexibleAuth multi-strategy** — only change tenant JWT branch, keep OAuth + session untouched
4. **JOSE not Joken for EdDSA** — Joken doesn't support Ed25519
5. **`sub` claim format** — parse both `user?id=<uuid>` and bare UUID
6. **Don't remove shared secret from auth service** until all clients migrated

## Notes
