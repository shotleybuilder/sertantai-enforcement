---
session: Admin split step 4b (retire the local login)
type: feature
status: pending
opened: 2026-11-29
issue: "#18"
depends_on: 2026-11-29-admin-split-policies
---

# Session: Admin split step 4b, retire the local login (PENDING)

## Problem

Step 4a (`2026-11-29-admin-split-policies`) gave every admin request an `Admin.Actor` from the stand-in, so enforcement's own GitHub login (AshAuthentication, `GITHUB_ALLOWED_USERS`, the collaborators check) is now unused. Decision doc §4.6 and §6 row 4: retire it and drop `users`, `tokens` and `user_identities`. D4 (v1.8) decides the foreign keys:
- `enrichment_validations.user_id` becomes `validated_by_login`, back-filled from `github_login`, else `email`, else `"unknown"`;
- `offender_match_reviews.reviewed_by_id` and the `reviewed_by` relationship go, since 4a added `reviewed_by_login`;
- `consent_settings.user_id` keeps its column and loses its foreign key.

## Draft todo

- ⬜ Plan: list every reference to `Accounts.*`, `current_user`, `auth_helpers.ex`, `/sign-in` and `/auth/*`, and `GITHUB_*` config; the frontend's match-review page switches to `reviewed_by_login`
- ⬜ Build: the login-string migration and back-fill (Jason's go: dev DB backup, codegen, migrate)
- ⬜ Build: remove `accounts/*`, the auth routes and plugs, and the config; the migration that drops the three tables (Jason's go)
- ⬜ Test: no `GITHUB_*` config remains; `/sign-in` and `/auth/*` return 404; both roles green
- ⬜ Close
