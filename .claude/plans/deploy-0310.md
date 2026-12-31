# Plan: Deploy 0.3.10

**Type:** `ops`. **Slug:** `2026-12-31-deploy-0310`. **Version:** `"0.4"` (no row of its own: a deploy ships rows already ticked).

**Aim:** ship everything since 0.3.9 to dev and then prod as release 0.3.10, with your dev check of the help pages and the legislation buttons before the prod go.

## Context

- **Prod** runs `2026-12-30-e0864a0` (0.3.9) since 2026-12-30.
- **18 commits since `v0.3.9`, from 4 closed sessions,** all with every check passing and CI green on `dd987656`:
  - `2026-12-28-tenant-layout` / `2026-12-07-admin-phone-width` (#52): the admin layout, phone width, the GridLite theme;
  - `2026-12-30-help-pages` (#60): `/help`, with `/docs` redirecting there;
  - `2026-12-30-legislation-links`: `legislation_ids` on the cases and notices grids, and `?legislation=` with its chip;
  - the `ws` fix (test tooling only).
- **No migrations** since `v0.3.9` (`priv/repo/migrations` and `priv/resource_snapshots` unchanged), so `--migrate` is skipped and the rollback needs no down step.
- **No env changes.**
- **Advisory preflight:** mix clean, npm clean, exit 0. Dependabot: 0 open.
- **Open sessions:** only the two pending stubs (date provenance, HSE temporary register). **No `devkit-drift` briefs.**
- **The version: 0.3.10, a patch.** The rules would give a minor, because Unreleased has an Added entry (the help pages). But you set 0.4.0 to wait for #31 (2026-12-26), so this follows 0.3.9's precedent. Choose 0.4.0 at approval if you'd rather.

## Todos

- ⬜ Prepare (start gate): `release.sh 0.3.10`; push `main` and `v0.3.10`; CI green on it
- ⬜ Prepare: `build.sh`, `test-container.sh <tag>`
- ⬜ Prepare: `deploy-dev.sh <tag>`, `--check`; your dev test (`/help`, a legislation page's two buttons, an admin page at phone width), or recorded as not tested
- ⬜ Prepare (prod gate): `push.sh <tag>`; `--check-only` gives the rollback line
- ⬜ Run: `--pull`, `--backup-db`, `--pin` (no `--migrate`: nothing new)
- ⬜ Run: `--up`, `--up admin`, `build-frontend.sh`, `deploy-frontend.sh`
- ⬜ Smoke-test: `--smoke`, the final `--check-only`, `/docs` → `/help` and `/help` loading in prod, your prod check
- ⬜ Close: `/sertantai:session-close`

## Pass rule

1. `release.sh 0.3.10` passes the advisory guard. `git show --stat v0.3.10` touches only the version files and `CHANGELOG.md` (and the lock's version line), and CI is green on the tag.
2. `build.sh` gives a tag on clean, pushed, CI-green `main`, with both images labelled 0.3.10.
3. `test-container.sh` passes with no FAIL.
4. Dev is healthy on the tag:
   - `deploy-dev.sh` reports 0 migrations in both schemas, as expected;
   - `deploy-dev.sh --check` passes;
   - you tested it there, or it's recorded as not tested.
5. `push.sh` pushes both images.
6. The final `--check-only`:
   - tenant and admin are healthy on the tag at 0.3.10;
   - auth, oauth2-proxy and Postgres are untouched.
7. `--smoke` passes (no JWKS kid check, parked since 8d). In prod, `/help` gives 200 and `/docs` sends you on to `/help`.
8. Your own prod check passes, or it's recorded as not checked.

**The stop:**
- a refused gate;
- an advisory at `release.sh` or `build.sh`;
- a local-check FAIL;
- dev unhealthy, or a migration that dev unexpectedly runs;
- a failed `--up` or an auto-rollback;
- a smoke FAIL after one retry;
- an unhealthy dependency;
- anything outside the stage recreated.

## Scope

- **In:**
  - the release commit and tag;
  - both images;
  - dev and prod;
  - the tenant static frontend;
  - the v0.4 roadmap's notes (each shipped row gains "live in 0.3.10").
- **Out:**
  - code changes;
  - auth, the hub and the stack;
  - env changes;
  - migrations.
- **Image role:** both.
- **Cross-service:** none. The grid rows' new `legislation_ids` field is additive, and only enforcement's own SPA reads it.

## Agents

`sertantai:summariser` for long output (the local check, logs), if needed. No Fable agents.

## Runs that write

- **Start gate** (one go): `release.sh 0.3.10` (a commit and tag), the push of `main` and the tag, `build.sh`, `test-container.sh`, and `deploy-dev.sh` (the dev DB dump, the `.env.dev` pin, the dev containers).
- **Prod gate** (one go, with your dev result): `push.sh` to GHCR, `--pull`, `--backup-db`, `--pin` (`.env`, backed up first), `--up`, `--up admin`, `build-frontend.sh` (source maps uploaded), `deploy-frontend.sh` (rsync).
- Session-doc commits by path. Rule 10: the opening doc is committed after the build, or pushed under the start gate.

## Time box

1.5 hours.

## Verification

- CI green on the tag;
- `LOCAL CHECK PASS`;
- dev `--check`, and your test there;
- in prod: the final `--check-only`, `--smoke`, `/help` and `/docs`, your check.
