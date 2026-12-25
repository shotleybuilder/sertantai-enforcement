# Plan: fleet re-copies and 0.3.4

**Type:** `ops` · **Slug:** `2026-12-25-fleet-recopies-034` · **Issues:** #66, #57, #61, #63 (and #51, which the same copy closes)
**Aim:** the hub's kit files byte-identical again, with the stale-chunk reload wired in, then 0.3.4 (this, plus #31's SEPA fix) in dev and prod.
**Version:** `"0.4"`, Should row "Fleet re-copies" (#51, #57, #61, #63; drift's LIGHT, DEPLOY and ERRORS). #66 is added to that row.

## Context

- **#66** (hub, 10:09 today): a tab left open over a deploy asks for chunks the new build no longer has, and errors. The fix: copy `staleChunk.ts` and its test, then make `handleError` in `frontend/src/hooks.client.ts` reload once before reporting.
- **#57:** the error scrubbers redact `sk_sert_` API keys, in the backend (`lib/sertantai/error_tracking.ex`) and the frontend (`errorTracking/index.ts`).
- **#61:** `apps.ts` and its test. They are new here; enforcement passes `apps={[]}`, so nothing changes on screen.
- **#63:** `sertantai-light.sh`'s docs-only rule now matches CI's `paths-ignore`, which `ci.yml` already has. Our hooks list files without `--diff-filter` (good). One gap: if `git diff` fails in `pushed_files` (`.githooks/pre-push`), the list is empty, and the hook prints "No changed files" and skips every check. #63 says to run the full checks then.
- **#51:** `sertantai.css`, where the accent `assessment` became `control`; we are `data-app="enforcement"`, so that part is unaffected.

A dry run of `devkit/sync.sh enforcement` lists 21 files:
- 14 differ: light.sh, error_tracking.ex and its test, index.ts and its test, sertantai.css, Header and Footer with their tests, NoAccess, contrast.test.
- 7 are new: staleChunk and its test, apps and its test, PageHeader and PageShell with their tests, `frontend/scripts/raw-colours.sh`.

The header and footer move from `max-w-7xl` to `max-w-page`, which is `--sx-page-max: 80rem`, the same width as before. The new components are unused here.

Dev and prod are on 0.3.3 (`2026-12-25-fe545e1`). Unreleased holds #31's two Fixed entries.

## Approach

1. **Copy:** `~/Desktop/sertantai-hub/devkit/sync.sh enforcement --apply`, run from the hub. It writes only into this repo, and I read the diff before committing.
2. **By hand:**
   - `hooks.client.ts`: `if (isStaleChunk(error) && reloadOnce(event.url.href)) return;` before `captureError`, with a test modelled on the hub's `frontend/src/hooks.client.test.ts`;
   - `.githooks/pre-push`: a `git diff` or `git log` failure in `pushed_files` runs the full checks instead of skipping them.
3. **Check:** the profile's Checks; `drift.sh --repo enforcement` shows LIGHT, ERRORS and DESIGN PASS. E2E, JOBS and DOCS stay as they are (out of scope).
4. **CHANGELOG** (Unreleased): Fixed: a page open over a deploy reloads once instead of erroring (#66). Security: API keys are redacted from error reports (#57).
5. **Release 0.3.4** (a patch: fixes only, no new surface), then deploy by the deployment README's stages.

## Scope

- **In:**
  - the 21 kit copies;
  - `frontend/src/hooks.client.ts` and its test;
  - `.githooks/pre-push`;
  - CHANGELOG, the v0.4 row, and comments on and closes for #66, #57, #61, #63 and #51;
  - the release and deploy.
- **Out:**
  - E2E, JOBS and DOCS drift;
  - adopting PageShell or PageHeader in routes;
  - the `check:colours` wiring (it still runs the hub's copy);
  - GlitchTip setup;
  - any backend logic beyond the scrubber copy.
- **Image role:** both (the backend scrubber, and both SPAs through `hooks.client.ts`).
- **Cross-service:** none. Auth and the hub only have their health read.

## Pass rule (fixed)

1. The new hooks test fails before the wiring and passes after; the kit's tests (staleChunk, index, apps, header, footer, error_tracking) pass.
2. The profile's Checks all pass; `drift.sh` shows LIGHT, ERRORS and DESIGN PASS.
3. CI is green on the release commit; `test-container.sh` passes; dev is healthy on the new tag (`deploy-dev.sh --check`).
4. Prod: both images are on the new tag, healthy, version 0.3.4; smoke ✓; the final `--check-only` ✓; auth and the hub untouched.
5. The issues are commented on and closed (your go); the v0.4 row is ✅ if every item in it is done, otherwise it gets the remaining ones.

**The stop:**
- a copied file breaks a check that isn't a one-line fix in our own code;
- a visible layout change in the header or footer;
- any deploy check fails, or an auto-rollback happens;
- a migration appears (0.3.4 should have none);
- 3 hours pass.

## Todos

- Copy: `sync.sh --apply`; read the diff
- Wire: `hooks.client.ts` stale-chunk reload with its test (fail first); `pre-push` full checks when git can't list
- Verify: Checks; drift LIGHT/ERRORS/DESIGN PASS; commit; CHANGELOG
- Start gate (your go): push, `release.sh 0.3.4`, CI green, `build.sh`, `test-container.sh`, `deploy-dev.sh`, `--check`
- Prod gate (your go): `push.sh`, `--check-only` (rollback line), `--pull`, `--backup-db`, `--pin`, `--migrate`, `--up`, `--up admin`, `build-frontend.sh`, `deploy-frontend.sh`, `--smoke`, `--check-only`
- Close: issue comments and closes (your go), v0.4 row, #31's live check noted (the 2027-01-01 05:00 SEPA run on 0.3.4), session close

## Agents

`sertantai:summariser` for long output. No review or debug agents.

## Runs that write (each Jason's go)

- **The start gate:**
  - the push;
  - `release.sh 0.3.4` (its commit and tag);
  - `build.sh`;
  - `deploy-dev.sh`, which dumps the dev DB and migrates (0 expected).
- **The prod gate:** every prod stage listed in the Todos.
- **GitHub issue comments and closes.**

## Time box

3 hours (about 30 minutes of code, then the deploy).

## Verification

- Vitest (the hooks test plus the kit tests), ExUnit in both roles, the full Checks, and drift.
- Dev: `deploy-dev.sh --check`.
- Prod: `--smoke` and the final `--check-only`.
- #31's live check is the 2027-01-01 05:00 UTC `:monthly_scrape_sepa` on 0.3.4. A later session reads its log.
