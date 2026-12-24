---
session: Security floors and 0.3.1
type: ops
status: closed
opened: 2026-12-24
closed: 2026-12-24
version: "0.4"
plan: .claude/plans/security-floors.md   # approved 2026-12-24
issue: "#54, #55, #58, #62"
outcome: success
summary: >
  Enforcement's lock is past every fleet floor: 9 prod libraries (ash 3.42.1, phoenix 1.8.19, LiveView
  1.2.18 and others) and 2 dev tools, clearing all 34 advisories. CI pulls Postgres from AWS's mirror and
  skips docs-only pushes. 0.3.1 is in prod on 2026-12-24-93d6700; every stage, the smoke and Jason's check passed.
decisions:
  - what: move LiveView to the 1.2 line, not 1.1.36
    why: the fleet floor is 1.2.17, and enforcement uses only Phoenix.Component
    result: 1.2.18; no code change beyond the formatter's whitespace
  - what: take #62's paths-ignore and lib.sh re-copy with the mirror
    why: CI couldn't go green without the mirror, and the old lib.sh would refuse a docs-only HEAD once paths-ignore is in
    result: 9dedb494; drift DEPLOY PASS
  - what: deploy in this session, not a separate one
    why: Jason approved the plan with the release and deploy in scope
    result: start and prod gates each given by Jason
depends_on: [2026-12-24-roadmap-versioning]
lessons:
  - A LiveView minor bump changes the HEEx formatter, so the pre-commit format check fails until `mix format`.
  - tidewave 0.9 needs phoenix_live_reload >= 1.6.1; unlock it with tidewave.
  - GitHub's paths-ignore looks at the whole pushed range, so a push whose HEAD is docs-only still runs CI when code commits ride along.
artifacts:
  - mix.exs
  - mix.lock
  - .github/workflows/ci.yml
  - scripts/deployment/lib.sh
  - lib/ehs_enforcement_web/components/layouts/app.html.heex
  - lib/ehs_enforcement_web/components/layouts/root.html.heex
  - CHANGELOG.md
  - .claude/versions/v0.4.md
topics: [deploy]
---


# Session: Security floors and 0.3.1 (CLOSED)

## Problem

Prod runs 0.3.0, whose `mix.lock` has 34 open advisories across 11 packages: `audit.sh --repo enforcement` on 2026-12-24 lists ash (12, 4 of them high authorisation bypasses), ash_phoenix, phoenix (high), phoenix_live_view, plug, mint, hpax, postgrex, decimal, usage_rules and tidewave. CI can't go green either, because `ci.yml` pulls Postgres from Docker Hub, which refuses GitHub's runners (#62).

This is v0.4 Must row 2: the security floors, then a 0.3.x patch release in prod.

Plan: `~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md`, approved 2026-12-24.

## Todo

- ✅ Prepare: CI's Postgres mirror and the docs-only paths-ignore (#62's lines)
- ✅ Prepare: unlock and upgrade the 9 prod libraries; fix what the ash 3.42 changes break
- ✅ Prepare: the dev tools (usage_rules 1.2.8, tidewave 0.9.2)
- ✅ Prepare: the profile's Checks, the audit and drift
- ✅ Run: push, CI green, `release.sh` patch (0.3.1) with the Security entries — pushed `b7eb377f` (CI green, ECR Postgres); CHANGELOG `d36c9ad2`; `93d6700d` `chore(release): v0.3.1` + tag pushed; CI green
- ✅ Run: build, the local check, push the images, `deploy-dev.sh` — built `2026-12-24-93d6700`; local check 20 ✓ 0 FAIL; dev healthy on the tag, Jason's dev test passed; both images pushed
- ✅ Run: prod (`deploy-prod.sh` stages) — every stage passed; prod on `2026-12-24-93d6700` (0.3.1)
- ✅ Smoke-test: the prod checks and GlitchTip; close the issues; session close

## Pass rule (fixed)

1. `audit.sh --repo enforcement`: 0 mix advisories, npm clean; `mix deps.get` prints no `VULNERABLE!`.
2. `drift.sh --repo enforcement`: VERSIONS has no `BEHIND`.
3. The profile's Checks all pass (both test roles, dialyzer, sobelow, deps-audit; the frontend set).
4. CI green on the pushed HEAD (Postgres from the ECR mirror).
5. 0.3.1 healthy in dev, then in prod (tenant and admin):
   - the smoke passes;
   - the tenant gives 401 without a session, and 200 and 304 through the hub;
   - the admin gate redirects when signed out;
   - no new GlitchTip error within 30 minutes.
6. v0.4 Must row 2 is ✅, and #54, #55 and #58 are closed with a comment (Jason's go). #62 gets a comment that only its mirror and paths-ignore lines are done, if anything is left.

**The stop:**
- an ash upgrade forces a policy, an action or an `/api` change beyond a test fixture;
- LiveView 1.2 breaks a layout or error page that isn't a one-line fix;
- `usage_rules` 1.x needs more than a `mix.exs` line and the CLAUDE.md task names;
- a migration appears (`ash.codegen --check` not clean);
- any deploy step fails;
- 4 hours pass.

## Scope

- **In:**
  - `mix.exs`, `mix.lock`, `.github/workflows/ci.yml`;
  - test or code fixes forced by the upgrade (admin and tenant), within the Ash rules;
  - CHANGELOG, the release files, CLAUDE.md (the ash line, and the `usage_rules` tasks if they move);
  - this doc and v0.4's row.
- **Out:** Oban/ash_oban (#12); the frontend dependencies (npm is clean); the other devkit-drift items; any `/api` shape change.
- **Cross-service:** none expected. Both image roles change (the libraries and the base images). auth's JWKS and JWT checks are re-tested, not changed. Stack's health is only read.

## Dependencies

- ✅ `2026-12-24-roadmap-versioning`: its 5 unpushed commits, including the toolchain move, ride in 0.3.1.

## Runs that write (each Jason's go)

- The push to GitHub (with the 5 earlier commits).
- `release.sh` (the tag).
- The Docker builds and `push.sh`.
- `deploy-dev.sh` (it dumps the dev DB and migrates).
- Every prod stage.
- Closing and commenting on #54, #55, #58 and #62.

## Parking list

- The CI deprecation annotations (Finding 5): a v0.4 Should row.

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Note | `scripts/deployment/lib.sh` | The local copy was older than the master: its `require_ci_green` refuses a docs-only HEAD, which the new `paths-ignore` would leave with no run | Take | Re-copied with the CI change (`9dedb494`); drift DEPLOY now PASS |
| 2 | Note | the libraries | 9 moved, nothing else: ash 3.42.1, ash_phoenix 2.3.27, decimal 3.2.1, hpax 1.1.1, mint 1.12.1, phoenix 1.8.19, phoenix_live_view 1.2.18, plug 1.21.0, postgrex 0.23.1. Both suites unchanged (admin 1,448, tenant 96); no `authorize?: nil` in `lib/` | Take | `72c222af` |
| 3 | Nit | layouts | LiveView 1.2's HEEx formatter re-indents `app.html.heex` and `root.html.heex` (whitespace only; `git diff -w` empty) | Take | In `72c222af` |
| 5 | Nit | CI | CI annotations after the toolchain move: OTP 29.2 deprecates `catch …` (in `deps/yamerl`), and `mix.exs`'s `xref: [exclude: …]` is deprecated (use `elixirc_options: [no_warn_undefined: …]`). Warnings only | Parked | A v0.4 Should row (the `xref` line is ours; yamerl's is upstream) |
| 4 | Note | the dev tools | tidewave 0.9 needs `phoenix_live_reload >= 1.6.1`, so it moved too (1.7.0); usage_rules resolved to 1.3.0; `usage_rules.docs` and `usage_rules.search_docs` still exist | Take | `bd27a4c1` |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| 2026-12-24 | — | — | None: every output was short enough to read directly | — | — |

## Verification (2026-12-24, before the push)

| Rule | Result |
|---|---|
| 1. The audit | PASS: mix clean, npm clean; `deps.get` printed no `VULNERABLE!` |
| 2. drift VERSIONS | PASS: no `BEHIND` (DRIFT only on the toolchain, ahead of the hub's pin, as expected) |
| 3. The Checks | PASS: admin 1,448 passed (243 skipped), tenant 96; compile, format, credo, codegen; dialyzer 0 (17 skips); sobelow; deps-audit; frontend format:check, lint, check, check:admin, test:run 503, build, build:admin |

## Build and local check

- `build.sh`: `2026-12-24-93d6700`. Tenant `d5986c90af24` (295 MB), admin `4172e5018950` (296 MB), both labelled `0.3.1` / `93d6700d`. Tenant frontend built, prerender check 7 pages, 49 source maps.
- `test-container.sh`: 20 ✓, 0 FAIL, ending "Smoke test passed".

## Rollback line

Prod before (`--check-only`, 2026-12-24): `2026-12-07-c253f24` (0.3.0), tenant and admin healthy, up 2 weeks; `sertantai_auth_app` on `2026-12-24-bf077bf`, up 2 h (healthy); `.env` mode 600; disk 56%.
- **Images:** `scripts/deployment/deploy-prod.sh --rollback 2026-12-07-c253f24`
- **Tenant site:** re-run `scripts/deployment/deploy-frontend.sh` from a `v0.3.0` checkout
- **`.env`:** the backup `--pin` writes (named in the Deploy table)
- **DB:** the `--backup-db` dump (named in the Deploy table); no migrations in this release

## Deploy

| Stage | Gate | Check |
|---|---|---|
| push `main` (11 commits) | Jason, 2026-12-24 | pre-push passed; CI green on `b7eb377f` (Postgres from ECR) |
| `release.sh 0.3.1` | start (Jason, 2026-12-24) | `git show --stat v0.3.1`: `CHANGELOG.md`, `mix.exs`, `frontend/package.json`, `frontend/package-lock.json` |
| push `main` + `v0.3.1` | start | pre-push passed; CI green on `93d6700d` |
| `build.sh` | start | tag and labels as above |
| `test-container.sh` | start | 20 ✓, 0 FAIL |
| `deploy-dev.sh 2026-12-24-93d6700` | start | dev DB dumped (`sertantai_enforcement_dev-2026-12-24-204516.dump`, 391 entries); 0 migrations in either schema; both healthy; `/health` 0.3.1; tenant 401 without a token, admin 403 without the gate; `--check` both healthy on the tag |
| prod go | Jason, 2026-12-24 ("Dev passed: prod go") | — |
| `push.sh 2026-12-24-93d6700` | prod | both images pushed |
| `--check-only` | prod | prod on `2026-12-07-c253f24`, all healthy → the rollback line |
| `--pull 2026-12-24-93d6700` | prod | pulled, nothing restarted |
| `--backup-db` | prod | `~/backups/sertantai_enforcement_prod-2026-12-24.dump` (59,766,566 bytes, mode 600, 391 entries) |
| `--pin 2026-12-24-93d6700` | prod | dev runs the tag (both healthy); only `SERTANTAI_ENFORCEMENT_VERSION` changed (`.env.bak-2026-12-24-8`) |
| `--migrate` | prod | 0 migrations in `workbench` and `public` |
| `--up` | prod | auth healthy; tenant healthy after ~15 s |
| `--up admin` | prod | admin healthy after ~10 s |
| `deploy-frontend.sh` | prod | 77 files deployed, `index.html` present |
| `--smoke` | prod | both healthy; tenant `/health` 0.3.1 matches its label; admin 403 without the gate; `/` 200 |
| `--check-only` | prod | both on `2026-12-24-93d6700`, healthy; auth untouched (`2026-12-24-bf077bf`, up 2 h); oauth2-proxy untouched |

## Verify (prod, 2026-12-24)

- Signed out: tenant `/api/tables/cases` 401; admin `/` 302 to `/oauth2/start`; admin API with forged gate headers 401; `check-crawlable.sh` OK.
- GlitchTip right after the deploy: no new issue (7 open, newest 2026-12-16; frontend 0).
- Jason's own check in prod: PASS (2026-12-24): through the hub, the tenant pages, a filtered notices search, a 304 on cases, and the admin site through GitHub sign-in.
- GlitchTip at 21:21 UTC (32 min after the deploy): no new issue (backend 7 open, newest 2026-12-16; frontend 0).

## Outcome

**Success.**

| Rule | Result |
|---|---|
| 1. The audit | PASS: mix clean, npm clean; `deps.get` printed no `VULNERABLE!` |
| 2. drift VERSIONS | PASS: no `BEHIND` (PASS outright once the hub moved its pin, hub `7c9fa59`) |
| 3. The Checks | PASS (the Verification table) |
| 4. CI green | PASS: `b7eb377f` and `93d6700d`, Postgres from ECR |
| 5. 0.3.1 in dev, then prod | PASS: dev healthy and Jason's dev test; prod on `2026-12-24-93d6700`, smoke, check-only, tenant 401 signed out, admin 302 to sign-in, Jason's 200 and 304 through the hub, no new GlitchTip error in 30 min |
| 6. Roadmap and issues | PASS: v0.4 Must row 2 ✅; #54, #55 and #58 closed; #62 commented; its docs-only check passed after the close push (`701deed5`: no CI run; `require_ci_green` "CI green on 93d6700; docs only since"), so it can close on Jason's go |

- **Findings:** 5, all taken; Finding 5 (the CI deprecations) parked as a v0.4 Should row.
- **Docs:** CLAUDE.md's Ash line (now 3.42, at least 3.42.1). The hub was told: the pin, and the LiveView formatter note.
- **Changelog:** written in the release (0.3.1: the Security entries, the toolchain, CI). Nothing since.
- **Knowledge:** none changed.
- **Next:** v0.4 Must 3, the GlitchTip triage (NRW's "Unknown AI provider" looks like a prod setting).
