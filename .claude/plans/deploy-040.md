# Plan: Deploy 0.4.0

**Type:** `ops`. **Slug:** `2027-01-01-deploy-040`. **Version:** `"0.4"`: the line's first release (every Must row is ✅ since `2027-01-01-sepa-opss-rescrape`).

**Aim:** ship the SEPA and OPSS re-scrape fixes as release 0.4.0, closing the v0.4 line as released and opening v0.5, live in prod before the 1 February monthly runs.

## Context

- **Prod** runs `2026-12-31-ded88e1` (0.3.10), since yesterday.
- **8 commits since `v0.3.10`.** Code comes only from `2027-01-01-sepa-opss-rescrape` (closed; every check passed; CI green on `4af82175`):
  - `83a0b061` SEPA: penalties sharing a person and date get their own IDs;
  - `0c3eebff` and `7adddf26` OPSS: known notices and cases are duplicates, with no orphan offender.
- **No migrations, no frontend change, no env change** since `v0.3.10`. So no `--migrate`; and the tenant frontend is rebuilt only to keep its label, which is optional (below).
- **Advisory preflight:** mix clean, npm clean, exit 0. **No `devkit-drift` briefs.** **Open sessions:** only the two pending stubs.
- **The version: 0.4.0.** The rules give a patch for the fixes alone, but a line's first release is proposed once its Must rows are done, and #31 was the last. 0.4.0 was set to wait for #31 (2026-12-26).
- **The line's paperwork** (hub `devkit/versions/README.md`):
  - `v0.4.md` goes to `status: released` with `releases: [v0.4.0]`;
  - a repo keeps exactly one `active` line, so `v0.5.md` opens as `active`. It's a skeleton: the aim is yours to set later, and it carries v0.4's Later rows and open issues over, so every open issue keeps a row.
- **The changelog:** Unreleased holds only the two Fixed entries. The release notes plan in `v0.4.md` wants 0.4.0 to sum up the line, so before `release.sh`, Unreleased gains a short summary paragraph per audience, pointing at the `0.3.1`–`0.3.10` sections where the entries already are.
- **Dev test:** nothing in the UI changes. The fixes run only in the monthly SEPA and OPSS jobs, so your dev test is optional; the live proof is the 1 February runs.

## Todos

- ⬜ Prepare: the 0.4.0 summary in Unreleased; `v0.4.md` released and `v0.5.md` opened (one commit)
- ⬜ Prepare (start gate): `release.sh 0.4.0`; push `main` and `v0.4.0`; CI green on it
- ⬜ Prepare: `build.sh`, `test-container.sh <tag>`
- ⬜ Prepare: `deploy-dev.sh <tag>`, `--check` (your dev test optional: no UI change)
- ⬜ Prepare (prod gate): `push.sh <tag>`; `--check-only` gives the rollback line
- ⬜ Run: `--pull`, `--backup-db`, `--pin`, `--up`, `--up admin` (no `--migrate`); `build-frontend.sh` and `deploy-frontend.sh`, so the tenant's static build carries 0.4.0
- ⬜ Smoke-test: `--smoke`, the final `--check-only`, your prod check
- ⬜ Close: `/sertantai:session-close`

## Pass rule

1. `release.sh 0.4.0` passes the advisory guard. `git show --stat v0.4.0` touches only the version files and `CHANGELOG.md` (and the lock's version line), and CI is green on the tag.
2. `build.sh` gives a tag on clean, pushed, CI-green `main`, with both images labelled 0.4.0.
3. `test-container.sh` passes with no FAIL.
4. Dev is healthy on the tag:
   - `deploy-dev.sh` reports 0 migrations in both schemas;
   - `deploy-dev.sh --check` passes;
   - your test is recorded, or recorded as not done.
5. `push.sh` pushes both images.
6. The final `--check-only`:
   - tenant and admin are healthy on the tag at 0.4.0;
   - auth, oauth2-proxy and Postgres are untouched.
7. `--smoke` passes (no JWKS kid check, parked since 8d).
8. Your own prod check passes, or it's recorded as not checked.
9. Parked, for the 1 February runs:
   - SEPA: 0 updated and 3 new discriminated notices;
   - OPSS: no "Failed to create" lines.

**The stop:**
- a refused gate;
- an advisory at `release.sh` or `build.sh`;
- a local-check FAIL;
- dev unhealthy, or a migration running unexpectedly;
- a failed `--up` or an auto-rollback;
- a smoke FAIL after one retry;
- an unhealthy dependency;
- anything outside the stage recreated.

## Scope

- **In:**
  - the paperwork commit (CHANGELOG summary, `v0.4.md`, the new `v0.5.md`);
  - the release commit and tag;
  - both images;
  - dev and prod;
  - the tenant static frontend (for its version label only).
- **Out:**
  - code changes;
  - migrations;
  - env changes;
  - auth, the hub and the stack;
  - deleting the 6 orphan offenders (parked, needs your go);
  - resolving GlitchTip issues (after the 1 February runs).
- **Image role:** both images are built and deployed. The fixes are admin-only (scrapers).
- **Cross-service:** none.

## Agents

`sertantai:summariser` for long output, if needed. No Fable agents.

## Runs that write

- **Start gate** (one go): `release.sh 0.4.0`, the push of `main` and the tag, `build.sh`, `test-container.sh`, `deploy-dev.sh` (the dev DB dump, the `.env.dev` pin, the dev containers).
- **Prod gate** (one go): `push.sh` to GHCR, `--pull`, `--backup-db`, `--pin` (`.env`, backed up first), `--up`, `--up admin`, `build-frontend.sh` (source maps), `deploy-frontend.sh` (rsync).
- Local commits by path: the paperwork commit comes before the gate, and is pushed under the start gate with the release.

## Time box

1.5 hours.

## Verification

- CI green on the tag;
- `LOCAL CHECK PASS`;
- dev `--check`;
- in prod: the final `--check-only`, `--smoke`, your check;
- the 1 February SEPA and OPSS logs (parked).
