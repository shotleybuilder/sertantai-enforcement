---
session: Admin Split, Step 1 (Compile-Time Role)
type: feature
status: closed
opened: 2026-11-28
closed: 2026-11-28
plan: .claude/plans/2026-11-28-admin-split-role-switch.md
issue: "#18"
outcome: success
summary: >
  One repo now builds a tenant image and an admin image, with the role fixed at compile time from ENFORCEMENT_ROLE.
  The tenant router has only the 10 read routes and starts no Oban; the admin router's verbs and paths are unchanged from HEAD, and the write actions moved to Api.Admin.* controllers.
  Both test legs pass (admin 1145, tenant 22), and decision doc v1.3 records what was built.
decisions:
  - what: The tenant router has no browser scope, /api/user is admin-only until step 7, and tests use inverse tagging (:tenant)
    why: Prod nginx never sends browser paths to Phoenix, so Svelte serves every public page; /api/user needs a local User; tagging ~90 admin test files would be fragile
    result: Approved with the plan; doc v1.3 §4.1-4.3 and §6 row 1
  - what: "Pass rule 2 amended: no new compile warning in a changed file"
    why: "--warnings-as-errors already fails at HEAD (~110 warnings); CI on main fails at that step"
    result: PASS on the amended rule; the cleanup is tracked in #19
  - what: Retire the legacy LiveViews in their own session, not in step 1
    why: "Jason: the app doesn't use LiveView. Svelte has all 10 pages; the gap is /reports/offenders"
    result: Pending session 2026-11-28-retire-legacy-liveviews
lessons:
  - "Never chain a script that can write (build.sh, a deploy) with ; after an edit that can fail. A failed assertion let the unedited build.sh start a real docker build. Use && and call it only on paths that refuse early"
  - Record a full baseline that includes compile --warnings-as-errors and Credo, not just mix test. Both were already broken at HEAD, and finding that out mid-build forced a pass-rule change
  - "Compile-time constants inline into the type checker: Role.role() == :tenant warns in the admin build. In tests, compare Application.fetch_env! instead"
  - "Overlapping sed ranges print a line twice. A 'duplicate' line in the output is not a duplicate in the file"
artifacts:
  - config/config.exs
  - lib/ehs_enforcement/role.ex
  - lib/ehs_enforcement/application.ex
  - lib/ehs_enforcement_web/router.ex
  - lib/ehs_enforcement_web/controllers/api/{cases,notices,offenders,offences,agency}_controller.ex
  - lib/ehs_enforcement_web/controllers/api/admin/*.ex
  - Dockerfile
  - scripts/deployment/build.sh
  - .github/workflows/ci.yml
  - test/test_helper.exs
  - test/support/role_routes.ex
  - test/ehs_enforcement_web/role/{tenant,admin}_router_test.exs
  - test/ehs_enforcement/role_test.exs
  - docs-dev/architecture/admin-production-split.md (v1.3)
  - .claude/sessions/2026-11-28-retire-legacy-liveviews.md (pending)
enables:
  - "#18 step 2: the spike (search_path, Electric, the MCP proof)"
  - 2026-11-28-retire-legacy-liveviews
  - "#19: compile-warnings cleanup"
---

# Session: Admin Split, Step 1 (Compile-Time Role) (CLOSED)

## Problem

This is step 1 of #18 (`docs-dev/architecture/admin-production-split.md` v1.2, §4.1, §4.2 and §6 row 1). One repo builds a tenant image and an admin image, with the role fixed at compile time. The tenant image serves no admin route and starts no Oban. Nothing writes to a database, and nothing is deployed.
Plan: `~/.claude/plans/sharded-noodling-fox.md`, approved 2026-11-28.

## Todo

- ✅ Build: record the baseline; `ENFORCEMENT_ROLE` in `config.exs` with validation and the prod guard; `EhsEnforcement.Role`
- ✅ Build: router scopes by role; Oban child by role in `application.ex`
- ✅ Build: split the write actions of the 5 mixed controllers into `Api.Admin.*`, with paths and shapes unchanged
- ✅ Build: Dockerfile `ARG ENFORCEMENT_ROLE` (no default); `build.sh --role`
- ✅ Test: tenant and admin router tests and the role test; `:tenant` tags; `test_helper` tenant mode; the CI `test-tenant` job
- ✅ Verify in dev: pass rules 2–8 for both roles; the doc updated to v1.3
- ✅ Close: `/session-close`; commit by path; push on Jason's go

## Pass rule (fixed)

1. A **baseline** of `mix test` at HEAD is recorded before any change.
2. ~~`mix compile --warnings-as-errors` passes for both roles~~ (amended 2026-11-28, Decision 2): **no new compile warning in a changed file**, for the admin role and for `ENFORCEMENT_ROLE=tenant MIX_BUILD_PATH=_build/test_tenant`. The tenant build may add only the verified-route warnings from the legacy LiveViews (Finding 3).
3. `mix test` under admin has no failures beyond the baseline, and the new admin tests pass.
4. `ENFORCEMENT_ROLE=tenant mix test` (with the tenant build path) passes, including every 404 assertion and the Oban check.
5. `mix phx.routes` under each role matches the plan's lists exactly. The output is saved to the scratchpad.
6. With no role set, a prod-env config read raises: `elixir -e 'Config.Reader.read!("config/config.exs", env: :prod)'`.
7. `mix format --check-formatted` passes, and `mix credo --strict` shows no new issues against the baseline.
8. `git diff --stat` touches only the files in Scope. No `/api` path or response shape has changed, and there's no frontend change.

**The stop:** go back to Jason if:
- a controller split would change an `/api` path or a response shape;
- tenant-path code needs Oban, a local `User` or the browser scope;
- the baseline failures are too many to judge pass rules 3 and 4;
- the change grows past about 25 files.

## Scope

- **In:**
  - `config/config.exs`, `lib/ehs_enforcement/role.ex` (new), `router.ex`, `application.ex`;
  - the 5 mixed API controllers and the new `api/admin/*`;
  - `Dockerfile`, `scripts/deployment/build.sh`, `.github/workflows/ci.yml`, `test/test_helper.exs`;
  - the new tests, and `:tenant` tags on the tenant-safe tests;
  - the decision doc, updated to v1.3.
- **Out:**
  - auth (step 7);
  - the schemas and DB roles (step 3);
  - policies and the actor (step 4);
  - the frontend (step 5);
  - `deploy-prod.sh` and the stack (step 8);
  - removing NL Query (step 7).
- **Cross-service:** none. Prod nginx's `/live/` location becomes unused by the tenant image (a note for step 8).

## Dependencies

- ✅ Admin/production architecture decided (closed 2026-11-28; doc v1.2)

## Decision 1: Two details changed from doc v1.2 (approved with the plan, 2026-11-28)

- **The tenant router has no browser scope.** Prod nginx sends only `/api/`, `/live/`, `/health` and `/electric/` to Phoenix, so Phoenix's browser routes aren't reachable in prod anyway. This replaces §4.3's tenant `:browser` variant.
- **`/api/user` is admin-only in step 1.** It needs a local `User`. Step 7 adds a tenant version.
- **Inverse test tagging.** Tenant-safe tests get `@moduletag :tenant`, rather than about 90 files getting `role: :admin`.

## Verification so far

- **Baseline (HEAD):** `mix test`: 1137 passed, 0 failures, 416 skipped, 34 excluded.
- **Pass 2 (amended):** PASS. No warning is in a changed file, and the tenant build adds only the verified-route warnings (Finding 3).
- **Pass 3, admin:** 1144/1145 (+7 new tests). The 1 failure is Finding 4, and varies by seed.
- **Pass 4, tenant:** 22 passed, 1578 excluded, 0 failures. This covers all 18 browser and 25 API admin-path 404s, an HTTP 404 sample, and the absence of Oban.
- **Pass 5:**
  - admin verbs and paths are identical to HEAD (diffed in a throwaway worktree), with only the 8 write routes moved to `Api.Admin.*`;
  - tenant has exactly the 10 shared routes, plus the endpoint socket (Finding 6).
- **Pass 6:** a prod config read with no role raises `ENFORCEMENT_ROLE must be set to "tenant" or "admin" for a prod build`.
- **Pass 7:** format passes; Credo, see Finding 7.
- **Pass 8:**
  - 25 files, all within scope, and no frontend change;
  - the moved action bodies are byte-identical, and only the serializers went from `defp` to `def`.

## Decision 2: Pass rule 2 amended (Jason, 2026-11-28)

`--warnings-as-errors` already fails at HEAD (Finding 2). Step 1 is judged on **no new warnings**, and the cleanup is tracked in #19 so it isn't lost. On the tenant warnings, Jason said "this app doesn't use LiveView". The LiveViews are therefore retired in their own session, not in step 1.

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Major | stack nginx, enforcement conf | `/auth/*` (the GitHub OAuth callback) isn't proxied to Phoenix, so admin sign-in can't work in prod as deployed | Parked | Retired in step 4; the admin host in step 8 routes everything through oauth2-proxy |
| 2 | Major | whole app, CI | `mix compile --warnings-as-errors` already fails at HEAD: ~110 warnings in 53 files under Elixir 1.20.5. CI on `main` fails at "Compile application" (1.18.4), Dialyzer and the frontend format check. Pass rule 2 can't be met as written | Decided | Jason, 2026-11-28: judge by no new warnings (Decision 2). Cleanup raised as **#19** |
| 3 | Minor | tenant build | The tenant build adds ~20 verified-route warnings (`no route path … matches "/contact"` and others) from the browser LiveViews, the `app` layout and `PageController`. That code is compiled into the tenant image but unreachable there | Parked | Jason: "this app doesn't use LiveView". Confirmed: Svelte has all 10 pages (`/reports/offenders` is the gap). Pending session `2026-11-28-retire-legacy-liveviews` |
| 4 | Minor | `test/ehs_enforcement/scraping/ea/case_scraper_test.exs:362-369` | Already-flaky test: `function_exported?/3` doesn't load the module, so a "function exports" test fails when it runs first in the file (1 in 6 seeds alone; seed 701694 fails). Unrelated to this change | Parked | `Code.ensure_loaded!(CaseScraper)` in a setup |
| 5 | Major | this session (process) | My mistake: an edit to `build.sh` failed its assertion, and the `;`-chained check then ran the unedited script, which started a real `docker build`. I stopped it within 2 minutes. No image was tagged; at most some layer cache was written | Fixed | I now chain with `&&` and only call `build.sh` on paths that refuse before Docker |
| 6 | Info | `endpoint.ex` | The LiveView socket (`/live/websocket`, `/live/longpoll`) is still mounted in the tenant image, though it has no LiveViews | Parked | Step 8, alongside nginx's `/live/` location |
| 7 | Info | tooling | Credo 1.7.13 crashes (`FunctionClauseError` in `Credo.Code.Token.position/1`) on the full run under Elixir 1.20.5, so the baseline Credo run produced no count. Credo on the 19 changed files is clean apart from 2 issues already there in `OffencesController.load_calculations` (moved, not changed) | Noted | — |
| 8 | Minor | `scripts/deployment/push.sh`, `deploy-prod.sh` | `build.sh` now tags `<tag>-<role>`, but push and deploy still use `:<tag>`. Until step 8, running build then push would push a stale `:latest` | Parked | Step 8 (out of scope here) |

## Outcome

**Success.** On close (2026-11-28), both suites were re-run after the last code edit.

| # | Pass rule | Result |
|---|---|---|
| 1 | Baseline recorded | PASS: 1137 passed, 0 failures |
| 2 | No new compile warning in a changed file (amended, Decision 2) | PASS. The tenant build adds only the LiveView verified-route warnings (Finding 3) |
| 3 | Admin `mix test` | PASS: 1145 passed, 0 failures on close. An earlier run hit the flaky test (Finding 4), which fails depending on seed and was already flaky |
| 4 | Tenant `mix test` | PASS: 22 passed, 0 failures (43 admin paths unrouted, the HTTP 404 sample, no Oban) |
| 5 | Routes per role | PASS: admin verbs and paths are identical to HEAD; tenant has exactly the 10 shared routes |
| 6 | Prod with no role raises | PASS |
| 7 | Format / Credo | PASS: format is clean. Credo on the changed files is clean; full Credo crashes under Elixir 1.20 (Finding 7, #19) |
| 8 | Scope | PASS: 25 files plus the doc, all within scope; no frontend change; action bodies byte-identical |

**Docs:**
- `docs-dev/architecture/admin-production-split.md` is now **v1.3**. It changes §4.1 (the CI matrix, inverse tagging and the compile check), §4.2 (static pages, `/api/user` and the admin superset), §4.3 (no tenant browser scope) and §6 row 1.
- CLAUDE.md is unchanged: no command or workflow changed. `build.sh` now needs `--role`, and its `--help` says so.
- No `/api` path or the auth contract changed, so there's no hub or auth follow-up. The infrastructure follow-up is in step 8 (Findings 6 and 8): nginx's `/live/`, and push and deploy using role tags.

**Parking list:** empty. Each item became a Findings row.

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| 2026-11-28 | — | — | No agents used this session | — | — |
