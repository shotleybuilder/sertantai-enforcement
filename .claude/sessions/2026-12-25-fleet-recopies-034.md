---
session: Fleet re-copies and 0.3.4
type: ops
status: closed
opened: 2026-12-25
closed: 2026-12-25
version: "0.4"
plan: .claude/plans/fleet-recopies-034.md   # approved 2026-12-25
issue: "#66, #57, #61, #63, #51"
depends_on: [2026-12-25-sepa-updates]
outcome: success
summary: >
  The hub's kit is byte-identical again (21 files; drift LIGHT, ERRORS, DESIGN and DEPLOY PASS), with
  the stale-chunk reload wired into hooks.client.ts and pre-push running every check when git can't
  list a push. 0.3.4 (this plus #31's SEPA fix) is in prod on 2026-12-25-0976a3c; five issues closed.
decisions:
  - what: re-copy the whole kit with sync.sh, including the unused PageShell and PageHeader
    why: drift wants byte-identical copies, and the header and footer width is unchanged (80rem)
    result: no visible change; NoAccess is unused outside the kit
  - what: an unlisted push runs both suites, through stand-in paths
    why: "#63 point 2: a failed git diff left the list empty and skipped every check"
    result: unlisted() in .githooks/pre-push
  - what: wait 30 minutes and re-run CI on the release commit, rather than go on with 76d8fb16's green run
    why: Jason, 2026-12-25; the pass rule names the release commit
    result: the 11:05 re-run passed all 5 jobs
lessons:
  - public.ecr.aws's "Data limit exceeded" hit CI twice in two days. It clears within about 30 minutes; a re-run after a wait is enough.
  - build.sh needs HEAD on origin/main, so a session-doc commit written at a stop has to be pushed before the build (process rule 10).
  - deploy-prod.sh --pull takes the tag as an argument.
artifacts:
  - the 21 kit copies (.githooks/sertantai-light.sh, lib/sertantai/error_tracking.ex, frontend/src/lib/errorTracking/*, frontend/src/lib/sertantai/*, frontend/scripts/raw-colours.sh)
  - frontend/src/hooks.client.ts, frontend/src/hooks.client.test.ts, .githooks/pre-push
  - CHANGELOG.md (0.3.4), .claude/versions/v0.4.md
enables:
  - "#31's live check: the 2027-01-01 05:00 UTC :monthly_scrape_sepa, now on 0.3.4"
  - "v0.4 Must: offender totals"
---

# Session: Fleet re-copies and 0.3.4 (CLOSED)

## Problem

The hub's kit files have moved on, and five briefs are open:
- #66, the stale-chunk reload (today);
- #57, API-key scrubbing;
- #61, `apps.ts`;
- #63, the light hook's docs-only rule;
- #51, `sertantai.css`.

A dry run of `devkit/sync.sh` lists 14 files that differ and 7 that are new. Then 0.3.4 ships them with #31's SEPA fix. That puts 0.3.4 in place before the 2027-01-01 monthly SEPA run, which is #31's live check.

v0.4 Should row "Fleet re-copies" (#66 added to it). Plan: `~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md`, approved 2026-12-25.

## Todo

- ✅ Copy: `sync.sh --apply`; read the diff
- ✅ Wire: `hooks.client.ts` stale-chunk reload with its test (fail first); `pre-push` full checks when git can't list
- ✅ Verify: Checks; drift LIGHT/ERRORS/DESIGN PASS; commit; CHANGELOG
- ✅ Start gate (your go): push, `release.sh 0.3.4`, CI green, `build.sh`, `test-container.sh`, `deploy-dev.sh`, `--check`
- ✅ Prod gate (your go): `push.sh`, `--check-only` (rollback line), `--pull`, `--backup-db`, `--pin`, `--migrate`, `--up`, `--up admin`, `build-frontend.sh`, `deploy-frontend.sh`, `--smoke`, `--check-only`
- ✅ Close: issue comments and closes (your go), v0.4 row, #31's live check noted (the 2027-01-01 05:00 SEPA run on 0.3.4), session close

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
- a migration appears;
- 3 hours pass.

## Scope

- **In:**
  - the 21 kit copies;
  - `frontend/src/hooks.client.ts` and its test;
  - `.githooks/pre-push`;
  - CHANGELOG, the v0.4 row, and the issue comments;
  - the 0.3.4 release and deploy.
- **Out:**
  - E2E, JOBS and DOCS drift;
  - adopting PageShell or PageHeader in routes;
  - the `check:colours` wiring;
  - GlitchTip setup;
  - other backend logic.
- **Image role:** both.
- **Cross-service:** none (auth and the hub: health read only).

## Dependencies

- ✅ `2026-12-25-sepa-updates` (#31's fix on main, CI green)

## Parking list

None.

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Minor | `.githooks/pre-push` `pushed_files` | If `git diff`/`git log` fails (a remote sha not local), the list is empty, and the hook prints "No changed files" and skips every check (#63 point 2). | Take | `4f0c1383`; `unlisted()` names a backend and a frontend stand-in; checked with an unknown remote sha |
| 2 | Info | CI, `da1e8972` (v0.3.4) | Test admin failed twice in "Initialize containers": `public.ecr.aws` Postgres pull "Data limit exceeded" (as on 2026-12-24, `a86a5d5a`). The tests never ran. The other 4 jobs passed, and `76d8fb16` passed all 5 three minutes earlier. | Stop (start gate): Jason chose to wait and re-run | A re-run at 11:05 passed all 5 jobs |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|

## Copy, wire, verify

- **The sync:** `sync.sh enforcement --apply` wrote 21 files (14 changed, 7 new).
- **The diff, read:**
  - The scrubbers add `sk_sert_` before the JWT and email patterns.
  - `NoAccess` drops its `<main>` (it now goes inside a PageShell), but we use it nowhere outside the kit.
  - The header and footer move `max-w-7xl` to `max-w-page` (80rem, the same).
  - `data-app` `assessment` became `control`; we are `enforcement`.
- **The reload:** `hooks.client.test.ts` comes from the hub's, with enforcement URLs. Before the wiring, 1 of its 3 tests failed (the reload); after it, all pass.
- **Checks, 2026-12-25:**
  - backend: format, compile, credo, codegen, sobelow, deps-audit and dialyzer pass; admin 1,468 passed (243 skipped); tenant 96;
  - frontend: format, lint, check, check:admin, check:colours, test:run and both builds pass.
- **Drift:** LIGHT, ERRORS and DESIGN are PASS; E2E, JOBS and DOCS are unchanged (out of scope).
- **Commit:** `4f0c1383`.


## Start gate

- `git push`: `57f5034c..76d8fb16` ✓ (CI on `76d8fb16`: all 5 passed).
- `release.sh 0.3.4`: `da1e8972`, with tag `v0.3.4`; pushed ✓.
- CI on `da1e8972`: ✗. Test admin hit the registry limit, then hit it again on one re-run of the failed job. **Stopped here** (Finding 2); nothing is built.
- **Jason, "Wait and re-run":** a re-run at about 11:05 UTC passed all 5 jobs on `da1e8972` ✓.
- `build.sh`: HEAD was the stop's doc commit, so it was pushed first (`da1e8972..0976a3c6`, docs only). Built `2026-12-25-0976a3c` (tenant 331 MB, admin 332 MB), both labelled 0.3.4 ✓.
- `test-container.sh 2026-12-25-0976a3c`: 21 ✓.
- `deploy-dev.sh`:
  - the dump: `sertantai_enforcement_dev-2026-12-25-111504.dump` (391 entries);
  - migrations: 0 and 0;
  - health: both healthy, and `/health` reports 0.3.4;
  - auth: 401 without a token, and the admin API refuses (403) without the gate's headers ✓.
- `deploy-dev.sh --check`: both on `2026-12-25-0976a3c`, healthy, pinned ✓.

## Prod gate (Jason, "Go prod")

- `push.sh 2026-12-25-0976a3c`: both images pushed to GHCR ✓.
- `--check-only`: prod was on `2026-12-25-fe545e1`, healthy. Auth was healthy, up 2 hours on `2026-12-25-a2fb43a`.
  - **Rollback:** `./scripts/deployment/deploy-prod.sh --rollback 2026-12-25-fe545e1`
- `--pull 2026-12-25-0976a3c` ✓. The first call, without the tag, refused ("needs a tag") and wrote nothing.
- `--backup-db`: `~/backups/sertantai_enforcement_prod-2026-12-25-1.dump`, 59,766,716 bytes, mode 600, 391 entries ✓.
- `--pin`: dev on the tag, both healthy; only `SERTANTAI_ENFORCEMENT_VERSION` changed (`.env.bak-2026-12-25-6`) ✓.
- `--migrate`: 0 in workbench and 0 in public ✓.
- `--up`: the tenant was healthy after about 10 s, with 200s ✓. `--up admin`: healthy after about 15 s, with 200s ✓.
- `build-frontend.sh`: built, with source maps uploaded ✓. `deploy-frontend.sh`: 77 files, `index.html` present ✓.
- `--smoke`: exit 0, 5 ✓.
- Final `--check-only`: both on `2026-12-25-0976a3c`, healthy, `/health` 0.3.4 matching the label. Auth is untouched (same tag, up 2 hours) ✓.

## Outcome

0.3.4 is in prod (`2026-12-25-0976a3c`). #66, #57, #61, #63 and #51 are commented on and closed. #31 stays open for the 2027-01-01 SEPA run, now on 0.3.4.

**The pass rule:**
1. PASS: the hooks test's reload case failed before the wiring and passes after; the kit's tests pass (86 frontend), and so does `error_tracking_test.exs`.
2. PASS: the profile's Checks (admin 1,468, tenant 96, the frontend checks with `check:colours`, compile, format, credo, codegen, dialyzer, sobelow, deps-audit, both builds). Drift is LIGHT, ERRORS, DESIGN and DEPLOY PASS.
3. PASS: CI on `da1e8972` was green after the wait and re-run (Finding 2); `test-container.sh` 21 ✓; dev healthy on the tag, with `--check` ✓.
4. PASS: in prod, both images are on `2026-12-25-0976a3c`, healthy, at 0.3.4; smoke ✓; the final `--check-only` ✓; auth untouched (the same tag, up 2 hours). Jason's own prod check was not done (remote on mobile).
5. PASS: all five issues are closed with comments; the v0.4 row is ✅.

**Findings:** 1 fixed; 2 (the CI registry limit) cleared by a re-run.

**Docs:** none in the profile's list. `.githooks/README.md` still describes the hooks as they are; the fail-safe is commented in `pre-push`.

**Changelog:** 0.3.4's Security entry (#57) and Fixed entry (#66), released with #31's two entries.

