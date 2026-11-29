# Plan: Admin Split, Step 4b (Retire the Local Login)

**Type:** `feature` · **Issue:** #18 step 4 · **Session:** `.claude/sessions/2026-11-29-admin-split-retire-login.md` (stub, resumed 2026-11-29)
**Depends on:** 4a (`2026-11-29-admin-split-policies`, closed, success). §6 row 4's pass rule is met when this closes.

## Context

4a gave every admin request an `Admin.Actor` (stand-in now, `admin_gate.ex` at step 8). Enforcement's own GitHub login (AshAuthentication, the `Accounts` domain, `GITHUB_ALLOWED_USERS` / the collaborators check) no longer authorises anything. Decision doc §4.6 and D4: retire it, turn the foreign keys into login strings, and drop `users`, `tokens` and `user_identities`.

**Aim:** the admin image has no local login, no `Accounts` code or tables, and no `GITHUB_*` config; reviewer and validator columns hold GitHub logins.

## Facts (2026-11-29, read-only)

- **lib, to delete:** `accounts/` (domain + User, Token, UserIdentity), `controllers/auth_controller.ex`, `controllers/api/current_user_controller.ex`, `plugs/auth_helpers.ex` (`load_current_user`, collaborators check), `plugs/flexible_auth.ex`, `mix/tasks/debug_admin.ex`.
- **Router:** `use AshAuthentication.Phoenix.Router`; `:load_current_user` in `:browser`; `:load_from_bearer` in `:api`; the `sign_in_route` / `sign_out_route` / `auth_routes` / `reset_route` scope; `/api/user` on `:api_flexible_authenticated` (that pipeline goes too).
- **Kept:** `JwtAuth` + `LoadFromCookie` (the hub's EdDSA JWT for the Electric gatekeeper; uses JOSE directly, and `jose`/`joken` are direct deps in `mix.exs:133,135`).
- **Config:** `config.exs:142` lists `EhsEnforcement.Accounts`; `runtime.exs` dev and prod blocks read `GITHUB_CLIENT_ID/SECRET/REDIRECT_URI`, `GITHUB_REPO_OWNER/NAME/ACCESS_TOKEN`, `GITHUB_ALLOWED_USERS` and `token_signing_secret` (prod **raises** if `GITHUB_CLIENT_ID` is missing); `test.exs:72-74` the signing secret; `validate_env.ex` checks the `GITHUB_*` vars; `mix.exs:48` docs group regex; deps `ash_authentication`, `ash_authentication_phoenix` (pull in `assent`, `bcrypt_elixir`).
- **Resources with user links:**
  - `EnrichmentValidation`: `belongs_to :user` (`:164`), `user_id` in accept + `validate(present(:user_id))`, identity `[:enrichment_id, :user_id, :section]`, two indexes, `read :by_user` + `define(:by_user)`, `calculate_reputation_score(user_id)`. No caller in lib outside the resource and domain.
  - `OffenderMatchReview`: `belongs_to :reviewed_by` (`:136`); 4a added `reviewed_by_login`. `match_reviews_controller.ex`'s `serialize_reviewer` still has the User branch.
  - `ConsentSettings`: `belongs_to :user` (`:36`, nilable). `Consent.Plug`/`Storage`/`ConsentController` read `:current_user`, which is now always nil → session-only consent.
- **Dev DB rows:** workbench users 1, tokens 0, identities 1, enrichment_validations 0, reviewed match reviews 0; public all 0; `app.consent_settings` 0; `workbench.consent_settings` (leftover copy) 0.
- **Foreign keys point across schemas:** `app.consent_settings → public.users`, `workbench.consent_settings → workbench.users`. The public migration pass's `search_path` is `public, extensions` (`release.ex:17`), so an unqualified `ALTER TABLE consent_settings` fails there. That FK drop must be hand-written, schema-qualified and `IF EXISTS` per pass.
- **Frontend:** `stores/auth.ts` and `routes/auth/callback/+page.svelte` call `/api/user`; `LoginButton.svelte` is imported nowhere; `routes/dashboard/+page.svelte:41` links to `:4002/sign-in`; `query/match-reviews.ts:61,78-79` and `admin/offenders/reviews/[id]/+page.svelte:405-406` use `reviewed_by_id` / `reviewed_by.email`.
- **Tests:** 6 test files seed `Accounts.User` as an actor (`agencies/ea/{duplicate_handling,roofing_specialists_bug}`, `scraping/ea/{integration,date_parameter}`, `scraping/workflows/notice_scraping_integration`, `enforcement/enrichment_validation_test`); `consent/storage_test.exs`; `conn_case.ex`'s 5 login helpers (used by no test); `data_case.ex:49` (a doc example); `role_routes.ex` lists `/api/user`, `/sign-in`, `/sign-out`.

## Decisions (recommended; Jason approves with the plan)

- **E1, two migrations,** so the back-fill runs while `users` still exists:
  1. `mix ash.codegen retire_user_fks` after the resource edits: add `enrichment_validations.validated_by_login` (string, not null) with a hand-inserted back-fill `UPDATE … FROM users` (`github_login`, else `email`, else `'unknown'`) **before** `user_id` is dropped; swap the identity and indexes to `validated_by_login`; drop `offender_match_reviews.reviewed_by_id`; drop the consent FK by hand-written SQL (`ALTER TABLE IF EXISTS workbench.consent_settings …` in the workbench pass, `app.consent_settings` in the public pass, both `DROP CONSTRAINT IF EXISTS`).
  2. A hand-written `drop_accounts_tables`, like `DropLegacyTables` but **without** its refuse-if-rows guard: the rows are login records (dev: 1 user, 1 identity) and nothing references them after migration 1. It drops `user_identities`, `tokens`, `users` with `IF EXISTS`, children first, in each pass. The snapshots under `priv/resource_snapshots/repo/{users,tokens,user_identities}` are deleted.
- **E2, the API shape:** match-review JSON drops `reviewed_by_id`/`reviewed_by` and carries `reviewed_by_login`; enrichment validations take `validated_by_login`, and `by_user` becomes `by_validator(login)`. Admin-only, our frontend is the only client.
- **E3, deps removed:** `ash_authentication` and `ash_authentication_phoenix` out of `mix.exs`, then `mix deps.unlock --unused`.
- **E4, ConsentSettings policies stay out** (4a left them "for 4b"): its writers are anonymous visitors, and its owner actor (the hub-JWT tenant) arrives in step 7. Recorded as a Finding, owner step 7 (#15). The leftover `workbench.consent_settings` copy is reported, not touched.
- **E5, the frontend:** delete `stores/auth.ts`, `routes/auth/callback/`, `LoginButton.svelte`; remove the dashboard's "Admin Login" link; switch the match-review type and page to `reviewed_by_login`. The tenant sign-in UI is step 7's.

## Scope

**In:** the files above; `EnrichmentValidation`, `OffenderMatchReview`, `ConsentSettings` resources (+ the Enforcement and Consent domains' defines); the router; config; mix tasks; the frontend files in E5; the tests listed.
**Out:** `JwtAuth`/gatekeeper; ConsentSettings policies (step 7); `admin_gate.ex`, nginx, oauth2-proxy (step 8); the 4c sweep; hub brief #24 (unless Jason adds it).
**Image roles:** both compile (the router's auth scope was admin-only; `:load_from_bearer` was in both images' `:api`).
**Cross-service:** none for auth or the hub. **Infrastructure follow-up:** prod's env no longer needs `GITHUB_CLIENT_ID/SECRET/…` or `TOKEN_SIGNING_SECRET`; remove them from the stack env at step 8 (named in the decision doc; stack repo not touched).

## Pass rule (fixed)

1. `grep -rE 'Accounts\.|AshAuthentication|current_user|AuthHelpers|FlexibleAuth|GITHUB_' lib config mix.exs test/support` finds nothing (except `Consent.*`'s generic `user_id_key` option if kept, which is renamed off `:current_user`). `mix.lock` has no `ash_authentication*`, `assent` or `bcrypt_elixir`.
2. `role_routes` test: `/sign-in`, `/sign-out`, `/auth/user/github`, `/api/user` give 404 in both images.
3. The back-fill SQL, run on dev in a **rolled-back transaction** with 3 seeded users (login / email-only / neither) and a validation each, yields `login`, `email`, `'unknown'`.
4. After both migrations on dev: `users`, `tokens`, `user_identities` absent in `workbench` and `public`; no FK to them anywhere (`pg_constraint`); `enrichment_validations.validated_by_login` exists in both schemas; `mix ash.codegen --check` clean.
5. Tests: `enrichment_validation_test` covers `validated_by_login` + the identity + `by_validator`; `match_reviews_controller_test` asserts `reviewed_by_login` and no `reviewed_by`; both roles 0 failures (admin ≥ 1,199 minus deleted login-only tests, tenant ≥ 36).
6. Dev: server boots with no `GITHUB_*` env; `GET /api/cases/:id` 200 with the stand-in; a match-review approve via API stores `reviewed_by_login = "dev-admin"` (on a pending review if one exists; else via the test only); frontend `npm run check` and `npm run test:run` no worse than baseline.
7. No new warning in a changed file; format clean; credo on changed files.

**The stop:** back to Jason if the back-fill finds non-`unknown`-able rows that it can't map; if codegen wants to touch tables beyond the three resources; if removing the deps breaks anything other than the deleted files (e.g. `JwtAuth`); or if the change passes ~35 files.

## Todos (phases of `feature`)

- ⬜ Build: resources to login strings (EnrichmentValidation, OffenderMatchReview, ConsentSettings), domain defines, match-review controller serializer
- ⬜ Build: migration 1 via codegen + hand-written back-fill and schema-qualified consent FK drop; back-fill check in a rolled-back transaction; migrate (dev backup first)
- ⬜ Build: delete `accounts/`, auth controller/plugs, `/api/user`, the router auth scope and `:load_from_bearer`, `debug_admin`; config and `validate_env`; drop the two deps
- ⬜ Build: migration 2 (drop the three tables) and the snapshots; migrate
- ⬜ Build: frontend (E5)
- ⬜ Test: the 6 User-actor tests → `Admin.Actor`; storage, conn_case, data_case, role_routes; the named tests; both roles green
- ⬜ Verify in dev (pass rule 6); Report: decision doc v1.9 (§4.6, §6 row 4 done, the step-8 env follow-up), CLAUDE.md (drop GitHub-OAuth mentions), env examples
- ⬜ Close

## Agents

- `summariser` (Haiku): long test and check output. No Fable agents (not asked).

## Runs that write (each needs Jason's go)

1. Dev DB backup (`pg_dump` to `~/backups/`).
2. The back-fill check: seeded rows in a `BEGIN … ROLLBACK` on dev.
3. `mix ash.codegen retire_user_fks`.
4. `mix ash.migrate` for migration 1, then for migration 2 (dev; the test DB rebuilds through `mix test`).
5. `mix deps.unlock --unused` (lockfile only; listed for visibility).
6. The push at close.

## Time box

Half a day to a day. Suspend after todo 4 if the frontend and tests would run past it.
