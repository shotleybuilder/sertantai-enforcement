# Plan: deploy 0.3.6 (the viewer refusal, and `/reports`)

**Type:** `ops` · **Slug:** `2026-12-25-deploy-036`
**Aim:** ship 0.3.6 to dev and then prod, so prod refuses a tenant role of `viewer` (#65) and `/reports` shows real, named figures when opened directly (#49).
**Version:** `"0.4"`. The rows for #65 and #49 are already ✅ for the code; this deploy puts them live. No new row.

## Context

- **Prod** runs `2026-12-25-76cc9ea` (0.3.5), deployed cleanly today. That is the rollback tag.
- **Shipping since `v0.3.5`:** three code commits, plus session docs. CI is green on `092a2495`.
  - `e3c60b2a` (#65): `Tenant.Actor` refuses a tenant role of `viewer`. This is backend code, in the tenant image. The `session.ts` type changed too.
  - `8b4d9d5d` (#64): CI only. Nothing in either image changes.
  - `bd6dde5b` (#49): the tenant frontend (`/reports`).
- **No migrations:** `priv/repo/migrations` and `priv/resource_snapshots` are unchanged since `v0.3.5`. So prod needs no `--migrate`; I'll skip that stage and record why. A rollback is plain `--rollback 2026-12-25-76cc9ea`.
- **CHANGELOG Unreleased** has one Fixed entry (#49) and one Security entry (#65).
  - That makes this a **patch, 0.3.6**, as you named it. The viewer refusal follows auth's own contract v3, which no longer issues such tokens, so no client breaks.
  - It isn't 0.4.0: #31's v0.4 Must row waits for the 2027-01-01 SEPA run.
- **Auth** was on `2026-12-25-1ebdde2` at the last deploy. The final check compares against whatever the opening `--check-only` finds.
- **The smoke** has had no JWKS kid check since step 8d (`deploy-prod.local.sh:83`). Pass line 6 records that, as on every deploy.

## Todos

- Prepare (start gate): `release.sh 0.3.6`; push the commit and tag; CI green on it
- Prepare: `build.sh`, `test-container.sh` (each its own step)
- Prepare: `deploy-dev.sh <tag>` (dev dump; no migrations to run), then `--check` (your dev check, or recorded as not tested)
- Prepare (prod gate): `push.sh <tag>`; `--check-only` → the rollback line in the doc
- Run: `--pull <tag>`, `--backup-db`, `--pin <tag>` (no `--migrate`: none pending)
- Run: `--up`, `--up admin`, `build-frontend.sh`, `deploy-frontend.sh`
- Smoke-test: `--smoke`, final `--check-only`; your own check on `/reports` (opened directly)
- Close: /sertantai:session-close

## Pass rule (fixed)

1. `build.sh` gives a tag on clean, pushed, CI-green `main`, labelled 0.3.6.
2. `test-container.sh` ends `LOCAL CHECK PASS`.
3. The tag runs healthy in dev (`deploy-dev.sh --check`), and you've tested it there (or it's recorded as not tested).
4. `push.sh` pushes both images (tenant, admin).
5. The final `--check-only`: tenant and admin are healthy on the new tag, version 0.3.6. Auth (as the opening `--check-only` finds it), the hub and Postgres are untouched.
6. `--smoke` passes. It has no JWKS kid check (parked since 8d); the outcome records that.
7. Your own prod check passes, or it's recorded as not checked.

**The stop:**
- a refused gate;
- a FAIL in the local check;
- dev is unhealthy after `deploy-dev.sh`;
- a failed `--up` (or its auto-rollback);
- a smoke FAIL after one retry;
- an unhealthy dependency;
- any sign of a pending migration (none is expected);
- anything outside the stage would be recreated.

## Scope

- **In:** the release commit and tag; both role images; the dev and prod deploy; the tenant static frontend, which carries the #49 fix.
- **Out:** code changes; auth, the hub and the stack; any env change (no `--set-env`).
- **Image role:** both are rebuilt. The change is the tenant's: its backend for #65, its static frontend for #49.
- **Cross-service:** none. Auth already stopped issuing `viewer` tenant roles (contract v3).

## Agents

`sertantai:summariser` for long output (the local check, logs), if needed.

## Runs that write

- **The start gate (your go):**
  - `release.sh 0.3.6` (a commit and the tag `v0.3.6`);
  - `git push` of the commit and the tag;
  - `build.sh`;
  - `test-container.sh`;
  - `deploy-dev.sh <tag>`, which writes the dev DB dump, the `.env.dev` pin and the dev containers. No migration runs.
- **The prod gate (your go, with your dev check):**
  - `push.sh`;
  - `--pull`, `--backup-db`, `--pin`, `--up`, `--up admin`;
  - `build-frontend.sh`, `deploy-frontend.sh`, `--smoke`.
- The gates cover the pushes of the session doc's commits. Under rule 10, the doc is stashed around `build.sh`.

## Time box

1.5 hours.

## Verification

Every stage is followed by its check from the process table.
- **The end check:** the final `--check-only` shows both containers on the tag at 0.3.6, with auth untouched.
- **What's left for you:** opening `/reports` directly in prod.
- **The #65 refusal:** prod has no viewer token to test with. The tests cover it (`jwt_auth_test.exs`, "role viewer" refused).
