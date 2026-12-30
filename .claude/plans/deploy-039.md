# Plan: Deploy 0.3.9

**Type:** `ops`. **Version:** `"0.4"`. No row of its own: it ships the rows already ticked since 0.3.8.
**Aim:** ship everything since 0.3.8 to dev, then to prod, as release 0.3.9.

## Context

Prod runs `2026-12-28-c781214` (0.3.8). Since then main has gained:

| Change | Commit | Image |
|---|---|---|
| Oban 2.24, ash_oban 0.10.3, and Oban's **v14 migration** (adds the `suspended` state, additive) | `0d0ce7a1` | admin (and the migration in both schemas) |
| The scheduled-jobs line, with **11 AshOban workers renamed** (stack's digest knows the new names, stack#33) | `2ebc9828` | admin |
| HSE withdrawals archive the held case or notice | `0529ddbd` | admin |
| The FRA count crash (ENFORCEMENT-BACKEND-F) | `9b99611c` | admin |
| `authFetch`: one hub refresh where it sometimes made two | `fe8502bd` | the tenant frontend |
| e2e specs, docs (#59, #68), the flaky test and CI actions (#11) | — | none at runtime |

- **Sessions:** each change's session closed with every check passing, and CI is green on HEAD `00bd6ccc` (run 52746977349).
- **Advisory preflight:** `audit.sh --repo enforcement` reports mix clean; npm 0 high/critical, 1 moderate/low; exit 0.
- **Open sessions:** 3 pending (date provenance, the HSE temporary register, admin phone width). None is in this deploy.
- **Open `devkit-drift` issues:** #60 (help) and #52 (layout). Neither is in this deploy.
- **Version:** Unreleased has entries (Added, Changed, Fixed and Removed, all for operators or other apps), so this is a release.
  - I propose **`release.sh 0.3.9`**, a patch. There's no break on the four surfaces.
  - The worker renames affect operators only, and the digest already expects the new names.
  - 0.4.0 waits for #31 SEPA (Jason, 2026-12-26).
- **Special to this release:**
  1. **Migration v14:** dev applies it through `deploy-dev.sh`; prod at `--migrate`, after `--pin` and before `--up admin`, so the new Oban never runs against the old schema. It's additive: the old 2.20 admin keeps working until it's replaced.
  2. **The worker renames:** an Oban job queued under an old worker name would fail once the new image runs (the module is gone). Before `--pin`, a read-only query of prod's `workbench.oban_jobs` lists the jobs in states available, scheduled, retryable or executing by worker. If any carries an old name, that's the stop: you choose between waiting it out and cancelling it.

## Todos

- ⬜ Prepare (start gate): `release.sh 0.3.9`; push `main` and `v0.3.9`; CI green on it
- ⬜ Prepare: `build.sh`, `test-container.sh <tag>`
- ⬜ Prepare: `deploy-dev.sh <tag>` (v14 in `workbench` and `public` of dev), `--check`; Jason's dev test (or recorded as not tested)
- ⬜ Prepare (prod gate): `push.sh <tag>`; `--check-only` gives the rollback line; the prod `oban_jobs` read
- ⬜ Run: `--pull`, `--backup-db`, `--pin`, `--migrate`
- ⬜ Run: `--up`, `--up admin`, `build-frontend.sh`, `deploy-frontend.sh`
- ⬜ Smoke-test: `--smoke`, the final `--check-only`, the admin log showing Oban 2.24's cron (and the first `[scheduled]` line, if one fires), Jason's prod check
- ⬜ Close: `/sertantai:session-close`

## Pass rule

1. `release.sh 0.3.9` passes the advisory guard. `git show --stat v0.3.9` touches only the version files and `CHANGELOG.md`, and CI is green on the tag.
2. `build.sh` gives a tag on clean, pushed, CI-green `main`, with both images labelled 0.3.9.
3. `test-container.sh` passes with no FAIL.
4. Dev is healthy on the tag:
   - `deploy-dev.sh` ran v14 in both schemas;
   - `deploy-dev.sh --check` passes;
   - Jason tested it there, or it's recorded as not tested.
5. `push.sh` pushes both images.
6. Before `--pin`, prod's `oban_jobs` has no live job under an old worker name.
7. `--migrate` runs v14 in `workbench` and `public` with no error.
8. The final `--check-only`:
   - tenant and admin are healthy on the tag at 0.3.9;
   - auth, oauth2-proxy and Postgres are untouched.
9. `--smoke` passes (no JWKS kid check, parked since 8d).
10. Jason's own prod check passes, or it's recorded as not checked.

**The stop:**
- a refused gate;
- an advisory at `release.sh` or `build.sh`;
- a local-check FAIL;
- dev unhealthy, or v14 failing in dev;
- a live old-name Oban job in prod;
- a `--migrate` error;
- a failed `--up` or an auto-rollback;
- a smoke FAIL after one retry;
- an unhealthy dependency;
- anything outside the stage recreated.

## Scope

- **In:**
  - the release commit and tag (`mix.exs`, `frontend/package.json` and its lock, `CHANGELOG.md`);
  - both images;
  - dev and prod deploy, with `--migrate`;
  - the tenant static frontend;
  - `.claude/versions/v0.4.md` (only the "live in 0.3.9" notes at the close).
- **Out:**
  - code changes;
  - auth, the hub and the stack;
  - env changes;
  - cancelling Oban jobs (only on your separate go, if the read finds any).
- **Image role:** both.
- **Cross-service:**
  - stack's digest starts seeing `enforcement.*` lines once the admin is up (stack#33 already knows the names);
  - no auth or hub change.

## Runs that write

- **The start gate:**
  - the `release.sh` commit and tag;
  - the push of `main` and `v0.3.9`;
  - `build.sh` (local images);
  - `test-container.sh`;
  - `deploy-dev.sh` (the dev DB dump, the `.env.dev` pin, the dev containers, **v14 into the dev DB**).
- **The prod gate:**
  - `push.sh` (GHCR);
  - the `oban_jobs` read (read-only);
  - `--pull`, `--backup-db` and `--pin` (the `.env` backup);
  - `--migrate` (prod DB);
  - `--up` and `--up admin`;
  - `build-frontend.sh` (the source-map upload) and `deploy-frontend.sh`.
- The session doc's own commits are by path, and pushed only on your go. Per rule 10: the doc is committed after `build.sh`, and stashed around the build.

## Agents

`sertantai:summariser` for long output (a build log or a check), if needed.

## Time box

1.5 hours, plus waiting for your dev test.

## Verification

- `deploy-dev.sh --check` and `deploy-prod.sh --check-only` (tag, health, version);
- `--smoke`;
- `--logs admin` for Oban starting and the cron registered;
- prod `oban_jobs` before the pin.
