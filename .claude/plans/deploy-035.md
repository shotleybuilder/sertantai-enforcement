# Plan: deploy 0.3.5 (offender totals)

**Type:** `ops` · **Slug:** `2026-12-25-deploy-035`
**Aim:** ship 0.3.5 to dev and then prod, so the offender totals are real and the `offender_id` indexes are in place.
**Version:** `"0.4"`, Must row "Offender totals" (✅ for the code; this deploy puts it live).

## Context

- **Prod** runs `2026-12-25-0976a3c` (0.3.4), which deployed cleanly today; the rollback tag before it was `2026-12-25-fe545e1`.
- **Shipping:** only `b0a4f667` (offender totals as Ash aggregates), plus session docs. CI is green on `e392dd61`. There is no frontend change since `0976a3c`.
- **CHANGELOG Unreleased:**
  - Fixed: real offender totals;
  - Operators: the migration.

  So this is a patch: **0.3.5**, as Jason named it. There's no change to the four surfaces (`/api` shapes are unchanged). The v0.4 Musts aren't all done (#31 waits for its live check, and #65), so it isn't 0.4.0.
- **The migration** `20261225141723_offender_totals_aggregates` is **not additive**:
  - it creates `cases_offender_id_index` and `notices_offender_id_index`, then drops `offenders.total_cases`, `total_notices` and `total_fines`;
  - it runs twice, into `workbench` then `public`: in dev by `deploy-dev.sh`, in prod by `--migrate`.
- **What the drop means for timing:**
  - **The window:** between `--migrate` and `--up`/`--up admin`, the running 0.3.4 images still select the dropped columns, so offender reads fail for about a minute (the steps are back to back). I accept this; migrating after `--up` would leave the new code without its indexes, and the aggregate queries would be slow.
  - **Rollback after `--migrate`:** 0.3.4 can't read offenders on the new schema. So a failed `--up` that rolls back automatically is a stop, and recovery is Jason's call. Either fix forward on 0.3.5, or restore the schema: the migration's `down` re-adds the columns at 0, matching 0.3.4's near-zero data, or restore the `--backup-db` dump.

## Todos

- Prepare (start gate): `release.sh 0.3.5`; push the commit and tag; CI green on it
- Prepare: `build.sh`, `test-container.sh` (each its own step)
- Prepare: `deploy-dev.sh <tag>` (dev dump, migration), `--check`; read-only dev SQL: the columns are gone and the indexes exist in both schemas; the count of offenders with totals is about 34,800 (Jason's dev check)
- Prepare (prod gate): `push.sh <tag>`; `--check-only` → the rollback line in the doc
- Run: `--pull <tag>`, `--backup-db`, `--pin <tag>`, `--migrate`
- Run: `--up`, `--up admin`, `build-frontend.sh`, `deploy-frontend.sh`
- Smoke-test: `--smoke`, final `--check-only`; Jason's own check on `/offenders` and `/reports/offenders`
- Close: /sertantai:session-close

## Pass rule (fixed)

1. `build.sh` gives a tag on clean, pushed, CI-green `main`, labelled 0.3.5.
2. `test-container.sh` ends `LOCAL CHECK PASS`.
3. The tag runs healthy in dev (`deploy-dev.sh --check`), with the migration applied in both schemas, and Jason has tested it there (or recorded it as not tested).
4. `push.sh` pushes both images (tenant, admin).
5. `--migrate` applies `20261225141723` in prod, in `workbench` and `public`.
6. The final `--check-only`: tenant and admin healthy on the new tag, version 0.3.5; auth (`2026-12-25-a2fb43a`), the hub and Postgres untouched.
7. `--smoke` passes, including the JWKS kid.
8. Jason's own prod check passes, or it's recorded as not checked.

**The stop:**
- a refused gate;
- a FAIL in the local check;
- `deploy-dev.sh`'s migration fails, or dev is unhealthy;
- `--migrate` fails;
- a failed `--up` (or its auto-rollback), which here also means 0.3.4 can't read offenders, so back to Jason at once;
- a smoke FAIL after one retry;
- an unhealthy dependency;
- anything outside the stage would be recreated.

## Scope

- **In:** the release commit and tag; both role images; the dev and prod deploy; the tenant static frontend, rebuilt so its version label reads 0.3.5.
- **Out:** code changes; auth, the hub and the stack; any env change (no `--set-env`).
- **Image role:** both.
- **Cross-service:** none.

## Agents

`sertantai:summariser` for long output (the local check, logs), if needed.

## Runs that write

- **The start gate (Jason's go):**
  - `release.sh 0.3.5` (a commit and the tag `v0.3.5`);
  - `git push` of the commit and tag;
  - `build.sh`;
  - `test-container.sh`;
  - `deploy-dev.sh <tag>`, which writes the dev DB dump, the `.env.dev` pin, the dev containers, **and the migration on the dev DB**.
- **The prod gate (Jason's go, with his dev check):**
  - `push.sh`;
  - `--pull`, `--backup-db`, `--pin`, `--migrate` (drops 3 columns), `--up`, `--up admin`;
  - `build-frontend.sh`, `deploy-frontend.sh`, `--smoke`.
- Pushing the session doc's commits is covered by the gates (rule 10: the doc is stashed around `build.sh`).

## Time box

2 hours.

## Verification

- **In dev, read-only SQL** on `sertantai_enforcement_dev`:
  - `\d workbench.offenders` and `\d public.offenders` have no total columns;
  - the `pg_indexes` rows for `cases_offender_id_index` and `notices_offender_id_index` exist in both schemas.
- **In prod:** the smoke, then the final `--check-only`, then Jason's check that `/offenders` shows real fines and counts.
