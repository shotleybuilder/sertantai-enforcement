---
session: Admin split step 4b (retire the local login)
type: feature
status: active
opened: 2026-11-29
plan: ~/.claude/plans/greedy-wobbling-yao.md   # approved 2026-11-29; copied to .claude/plans/ at close
issue: "#18"
depends_on: 2026-11-29-admin-split-policies
---

# Session: Admin split step 4b, retire the local login (ACTIVE)

## Problem

Step 4a gave every admin request an `Admin.Actor`, so enforcement's own GitHub login (AshAuthentication, the `Accounts` domain, `GITHUB_ALLOWED_USERS` and the collaborators check) no longer authorises anything. Decision doc §4.6, §6 row 4 and D4: retire it, turn the user foreign keys into GitHub-login strings, and drop `users`, `tokens` and `user_identities`.
Plan: `~/.claude/plans/greedy-wobbling-yao.md`, approved 2026-11-29 (decisions E1–E5 there).

## Todo

- ⬜ Build: resources to login strings (EnrichmentValidation, OffenderMatchReview, ConsentSettings), domain defines, match-review controller serializer
- ⬜ Build: migration 1 via codegen + hand-written back-fill and schema-qualified consent FK drop; back-fill check in a rolled-back transaction; migrate (dev backup first)
- ⬜ Build: delete `accounts/`, auth controller/plugs, `/api/user`, the router auth scope and `:load_from_bearer`, `debug_admin`; config and `validate_env`; drop the two deps
- ⬜ Build: migration 2 (drop the three tables) and the snapshots; migrate
- ⬜ Build: frontend (E5)
- ⬜ Test: the 6 User-actor tests → `Admin.Actor`; storage, conn_case, data_case, role_routes; the named tests; both roles green
- ⬜ Verify in dev (pass rule 6); Report: decision doc v1.9 (§4.6, §6 row 4 done, the step-8 env follow-up), CLAUDE.md (drop GitHub-OAuth mentions), env examples
- ⬜ Close

## Pass rule (fixed)

1. `grep -rE 'Accounts\.|AshAuthentication|current_user|AuthHelpers|FlexibleAuth|GITHUB_' lib config mix.exs test/support` finds nothing (except `Consent.*`'s generic `user_id_key` option if kept, which is renamed off `:current_user`). `mix.lock` has no `ash_authentication*`, `assent` or `bcrypt_elixir`.
2. `role_routes` test: `/sign-in`, `/sign-out`, `/auth/user/github`, `/api/user` give 404 in both images.
3. The back-fill SQL, run on dev in a rolled-back transaction with 3 seeded users (login / email-only / neither) and a validation each, yields `login`, `email`, `'unknown'`.
4. After both migrations on dev: `users`, `tokens`, `user_identities` absent in `workbench` and `public`; no FK to them anywhere (`pg_constraint`); `enrichment_validations.validated_by_login` exists in both schemas; `mix ash.codegen --check` clean.
5. Tests: `enrichment_validation_test` covers `validated_by_login`, the identity and `by_validator`; `match_reviews_controller_test` asserts `reviewed_by_login` and no `reviewed_by`; both roles 0 failures (admin ≥ 1,199 minus deleted login-only tests, tenant ≥ 36).
6. Dev: the server boots with no `GITHUB_*` env; `GET /api/cases/:id` 200 with the stand-in; a match-review approve via the API stores `reviewed_by_login = "dev-admin"` (on a pending review if one exists, else via the test only); frontend `npm run check` and `npm run test:run` no worse than baseline.
7. No new warning in a changed file; format clean; credo on changed files.

**The stop:** back to Jason if the back-fill finds rows it can't map; if codegen wants to touch tables beyond the three resources; if removing the deps breaks anything other than the deleted files (e.g. `JwtAuth`); or if the change passes about 35 files.

## Scope

- **In:** `accounts/`, `auth_controller.ex`, `api/current_user_controller.ex`, `plugs/auth_helpers.ex`, `plugs/flexible_auth.ex`, `mix/tasks/debug_admin.ex`, `validate_env.ex`; the router; `config/{config,runtime,test}.exs`; `mix.exs` and `mix.lock`; `EnrichmentValidation`, `OffenderMatchReview`, `ConsentSettings` (and the Enforcement and Consent domains' defines); `match_reviews_controller.ex`; frontend `stores/auth.ts`, `routes/auth/callback/`, `LoginButton.svelte`, `routes/dashboard/+page.svelte`, `query/match-reviews.ts`, `admin/offenders/reviews/[id]/+page.svelte`; the tests named in the plan.
- **Out:** `JwtAuth` and the gatekeeper; ConsentSettings policies (step 7, E4); `admin_gate.ex`, nginx, oauth2-proxy (step 8); the 4c sweep; hub brief #24.
- **Image roles:** both.
- **Cross-service:** none for auth or the hub. Infrastructure follow-up at step 8: prod's env no longer needs `GITHUB_*` or `TOKEN_SIGNING_SECRET` (stack repo not touched).

## Dependencies

- ✅ `2026-11-29-admin-split-policies` (4a, closed, success)

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Major | `consent_settings.ex` | ConsentSettings has no policies (4a left it for 4b). Its writers are anonymous visitors and its owner actor, the hub-JWT tenant, arrives in step 7 | Parked (E4) | Step 7 (#15) |
| 2 | Nit | dev DB | A leftover, empty `workbench.consent_settings` copy exists beside `app.consent_settings` | Parked | Reported only |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
