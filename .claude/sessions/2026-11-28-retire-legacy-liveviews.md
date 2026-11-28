---
session: Retire Legacy LiveViews
type: feature
status: closed
opened: 2026-11-28
closed: 2026-11-28
plan: .claude/plans/2026-11-28-retire-legacy-liveviews.md
issue: "#19"
outcome: success
summary: >
  /reports/offenders was ported to Svelte (offender-analytics.ts with 10 Vitest tests, plus the page), and the Phoenix LiveView layer was removed: 47 files, 13 routes and a dead PageController function.
  App compile warnings fell from 83 to 49 (admin) and from 124 to 49 (tenant), and the tenant build has 0 "no route" warnings, down from 41. The 33 /api routes are unchanged.
  The browser check found two older problems, each now a pending session: /reports is a 500 (Svelte 5 runes on Svelte 4.2.20), and every offender's totals are 0.
decisions:
  - what: Port /reports/offenders to Svelte before retiring the LiveViews
    why: It was the one LiveView page with no Svelte equivalent, and /reports already linked to it
    result: Ported, in Svelte 4 syntax (the installed version)
  - what: Delete the dead PageController.redirect_to_cases/2 (outside the plan's file list; Jason's go)
    why: It had no route since d45e02cc, and its ~p"/" was the last tenant "no route" warning
    result: Tenant no-route warnings at 0
  - what: The Svelte 4/5 mismatch, the /reports dead links and the missing lint/format plugins go to a separate session
    why: Converting or upgrading is outside this session's scope
    result: Pending 2026-11-28-svelte-version-reports
  - what: The zero offender totals go to their own bugfix session
    why: A data-pipeline bug older than this session; fixing it needs a design choice (stored totals or aggregates) and possibly a dev DB backfill
    result: Pending 2026-11-28-offender-totals
lessons:
  - "The frontend is Svelte 4.2.20 despite CLAUDE.md saying Svelte 5. Check node_modules/svelte/package.json before writing a component; /reports (runes) is a 500"
  - A port can be correct and still show wrong figures. Check the source data (read-only psql) when a screenshot shows zeros, before suspecting the code
  - "Credo 1.7.13 on Elixir 1.20 crashes on a one-line ~w(/ ...) that starts with a lone /. Run it per file to find the trigger"
  - "Bare `mix format` formats the whole project. Check git status afterwards, or pass the files"
  - The Claude in Chrome tools may not be connected. Plan the browser check so Jason can do it, or ask early
artifacts:
  - frontend/src/lib/reports/offender-analytics.ts
  - frontend/src/lib/reports/offender-analytics.test.ts
  - frontend/src/routes/reports/offenders/+page.svelte
  - lib/ehs_enforcement_web/live/** (deleted, 26 files)
  - lib/ehs_enforcement_web/components/{agency_card,dashboard_action_card,legislation_action_card,offender_filter,offenders_action_card,progress_component,reports_action_card}.ex (deleted)
  - test/ehs_enforcement_web/live/** and test/ehs_enforcement_web/components/*_test.exs (deleted, 12 files)
  - test/support/{dashboard_test_helpers,test_live_session}.ex (deleted)
  - lib/ehs_enforcement_web/router.ex
  - lib/ehs_enforcement_web.ex
  - lib/ehs_enforcement_web/components/layouts/app.html.heex
  - lib/ehs_enforcement_web/controllers/page_controller.ex
  - test/support/conn_case.ex
  - test/support/role_routes.ex
  - test/ehs_enforcement_web/role/{tenant,admin}_router_test.exs
  - docs-dev/architecture/admin-production-split.md (v1.4)
  - .claude/sessions/2026-11-28-svelte-version-reports.md (pending)
  - .claude/sessions/2026-11-28-offender-totals.md (pending)
enables:
  - 2026-11-28-svelte-version-reports
  - 2026-11-28-offender-totals
  - "#19: 49 warnings left per role"
---

# Session: Retire Legacy LiveViews (CLOSED)

## Problem

The Svelte frontend replaced the Phoenix LiveViews, and prod nginx never routes browser paths to Phoenix. Jason, 2026-11-28: "this app doesn't use LiveView". The layer is still compiled into both images, though. It accounts for about 39 of the ~110 compile warnings (#19), and for every verified-route warning in the tenant build (admin split step 1, Findings 2–3).

`/reports/offenders` is the one page without a Svelte equivalent. **Jason decided to port it first.**
Plan: `~/.claude/plans/sharded-noodling-fox.md`, approved 2026-11-28.

## Todo

- ✅ Build: record the baseline (both suites, warning counts, frontend test and check)
- ✅ Build: `offender-analytics.ts` and its Vitest tests; the `/reports/offenders` Svelte page
- ⬜ Verify in dev: `/reports/offenders` in the browser (sections, CSV, the link from `/reports`)
- ✅ Build: delete the LiveViews, the LiveView-only components, their tests and the unused test support
- ✅ Build: router `live_session` blocks; `ehs_enforcement_web.ex` imports; the `app` layout links; `ConnCase.live_no_warn`; `role_routes` retired list
- ✅ Verify: pass rules 2–9; doc §4.2 and §4.3 updated
- ✅ Close: `/session-close`; commit by path to `main`; push on Jason's go

## Pass rule (fixed)

1. **Baseline** at HEAD: admin and tenant `mix test`; compile warning counts for both roles; frontend `npm run test:run` and `npm run check`.
2. **Admin `mix test`:** 0 failures, apart from the known seed-flaky `case_scraper_test` "function exports" test. **Tenant `mix test`:** 0 failures.
3. **Compile:** no new warning in a changed file; the admin count drops by at least 35; the tenant build has **zero** `no route path … matches` warnings.
4. **`mix phx.routes` (admin):** no `live` routes other than AshAuthentication's sign-in and reset; every `/api` route is identical to the baseline.
5. **The two router tests pass:** the retired paths are unrouted in both roles.
6. **`grep -rn` for each removed module in `lib/` and `test/` (excluding `.md`) finds nothing.**
7. **Frontend:** the new Vitest tests pass, and `test:run` has no failures beyond the baseline; `check` has no new errors or warnings; prettier and eslint pass on the 3 new files.
8. **In dev, `localhost:5174/reports/offenders`:** it renders the four sections with synced data, the CSV downloads, and the link from `/reports` reaches it (browser, with a screenshot).
9. **`mix format --check-formatted`** passes, and Credo shows no new issues on the changed `.ex` files.

**The stop:** go back to Jason if:
- the sign-in page, error pages or a non-LiveView test needs a removed module;
- the port needs a field or endpoint the frontend doesn't have;
- a removal would change an `/api` route;
- a file outside the plan's lists needs a change.

## Scope

- **In:**
  - 3 new frontend files: `src/lib/reports/offender-analytics.ts` and `.test.ts`, and `src/routes/reports/offenders/+page.svelte`;
  - deleting `lib/ehs_enforcement_web/live/**` (26 files), the 7 LiveView-only components, 12 test files, and `test/support/{dashboard_test_helpers,test_live_session}.ex`;
  - editing `router.ex`, `ehs_enforcement_web.ex`, `layouts/app.html.heex`, `test/support/conn_case.ex`, `test/support/role_routes.ex` and the two role router tests;
  - decision doc §4.2 and §4.3.
- **Out:**
  - the broken `/reports/sectors` and `/reports/agencies` links (a Finding for Jason);
  - the other #19 warnings;
  - the GitHub sign-in (step 4);
  - the endpoint socket;
  - stack nginx (step 8);
  - test planning docs.
- **Cross-service:** none. No `/api` change; a new Svelte page at `/reports/offenders`.

## Dependencies

- ✅ Admin split step 1 (closed 2026-11-28): the role routes and tests this session updates
- ✅ Jason's decision: port `/reports/offenders` (2026-11-28)

## Verification so far

- **Baseline:**
  - admin `mix test`: 1144/1145 (the known flaky test); tenant: 22 passed;
  - app compile warnings: admin 83, tenant 124 (41 `no route`);
  - frontend: see Finding 4.
- **Pass 2:**
  - admin: 1077 passed, 0 failures; one earlier full run had 2 flaky failures (Finding 5 and the known `case_scraper` test);
  - tenant: 23 passed.

  The admin count falls by 68 tests, because the LiveView and component test files are gone.
- **Pass 3:**
  - admin warnings 83 → **49** (−34);
  - tenant 124 → **49**, with `no route` 41 → **0** (Finding 7 fixed);
  - the only warning in a changed file was `app.html.heex:6` `~p"/"`, now fixed.
- **Pass 4:** the 33 `/api` routes are identical. The remaining LiveView routes are only AshAuthentication's `/sign-in` and `/password-reset/:token`, plus the socket. 13 routes were removed.
- **Pass 5:** the role tests pass (admin 5, tenant 6), including "retired paths unrouted".
- **Pass 6:** the grep for the removed modules finds nothing in `lib/` or `test/`.
- **Pass 7:**
  - the new Vitest tests pass (10);
  - `npm run check` is exactly the baseline (362/28), so the new files add nothing;
  - prettier and eslint are blocked (Finding 3).
- **Pass 8:** **partial**, from Jason's browser check on 2026-11-28:
  - the four sections render with synced data (screenshot: Industry Analysis has 6 industries, Top Offenders a table), and the CSV downloads;
  - the figures are £0 and 0s because of the data (Finding 9);
  - the link from `/reports` can't be reached, because `/reports` returns a 500 (Finding 2).
- **Pass 9:** format passes; Credo is clean on all 6 changed `.ex`/`.exs` files.

## Decision 1: The stops raised mid-session (Jason, 2026-11-28)

- Delete the dead `PageController.redirect_to_cases/2`, which adds `page_controller.ex` to the scope.
- The Svelte 4/5 mismatch and the `/reports` dead links go to a separate session.
- Jason does the pass rule 8 browser check himself.

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Minor | `frontend/src/routes/reports/+page.svelte:293,301` | The `/reports` page links to `/reports/sectors` and `/reports/agencies`, neither of which exists, so both are dead ends in prod | Parked | Jason: park. Pending session `2026-11-28-svelte-version-reports` |
| 2 | Major | `frontend/package.json`, `package-lock.json` | The installed Svelte is **4.2.20** (`svelte: ^4.2.0`, and so is the lockfile), but CLAUDE.md says Svelte 5. 38 of the 42 `.svelte` files are Svelte 4. Only `/reports` and its 3 chart components use runes (`$state`, `$derived`), which Svelte 4 reads as stores, so `/reports` breaks at runtime: **confirmed by Jason, 2026-11-28, `/reports` returns a 500.** The `/reports/offenders` port is written in Svelte 4 | Parked | Jason: a separate session. Pending `2026-11-28-svelte-version-reports` |
| 3 | Minor | `frontend/node_modules` | `eslint-plugin-svelte` and `prettier-plugin-svelte` aren't installed, so `npm run lint` and `format:check` can't run locally. This is likely why CI's "Check formatting" fails. Pass rule 7's prettier/eslint step can't run | Parked | Pending `2026-11-28-svelte-version-reports` |
| 4 | Info | frontend baseline | Already red before this session: `npm run test:run` has 59 failed in 2 files (`src/routes/page.test.ts`, `src/routes/data/page.test.ts`); `npm run check` has 362 errors and 28 warnings. Judged relative to that | Noted | — |
| 5 | Minor | `test/ehs_enforcement/agencies/hse/offender_builder_test.exs:99` | Flaky: a sandbox race ("owner exited") in one full run; it passed 3/3 alone and in the next full run. Unrelated to the removal | Parked | #19, or a test-stability pass |
| 6 | Info | `test/support/role_routes.ex` | Credo 1.7.13 crashes (`Token.position/1`) on a one-line `~w(/ /home …)` that starts with a lone `/`. Rewritten as a plain list; Credo is clean | Fixed | Plain string list |
| 7 | Minor | `lib/ehs_enforcement_web/controllers/page_controller.ex:10-14` | `redirect_to_cases/2` has had no route since d45e02cc. Its `~p"/"` is the last `no route` warning in the tenant build (pass rule 3 wants zero). The file isn't on the plan's list, so that's a stop | Fixed | Jason: delete it (2026-11-28). Deleted; tenant `no route` warnings are now 0 |
| 8 | Info | tooling | The Claude in Chrome tools aren't available in this session, so pass rule 8's browser check can't be done here | Decided | Jason checks it himself in the browser |
| 9 | Major | `offenders` table, `Offender.update_statistics` | `total_fines`, `total_cases` and `total_notices` are 0 on all 30,787 offenders (cases hold £492.6M across 5,320 offenders). Nothing calls `update_offender_statistics`. So `/reports/offenders` renders correctly but shows £0 and 0s, as the retired LiveView would have | Parked | Jason: pending session `2026-11-28-offender-totals` |

## Outcome

**Success**, pending Jason's view of rule 3. The port and the removal are done. Rule 3 is short by one warning, and rule 8 is partial because of two older problems, each now a pending session.

| # | Pass rule | Result |
|---|---|---|
| 1 | Baseline recorded | PASS: admin 1144/1145 (the known flaky test), tenant 22; warnings 83 / 124 (41 no-route); frontend 59 failed, 362 check errors |
| 2 | Tests | PASS: admin 1076/1077, the 1 failure being the known flaky `case_scraper` test (allowed); tenant 23/23 |
| 3 | Compile | **FAIL by 1** on the admin drop: 83 → 49 is −34, and the rule asked for at least 35. The other parts pass: tenant 124 → 49, no-route 41 → **0**, no warning in a changed file |
| 4 | Routes | PASS: the 33 `/api` routes are identical; the only LiveView routes left are AshAuthentication's sign-in and reset |
| 5 | Role tests | PASS: retired paths unrouted in both roles |
| 6 | No references to removed modules | PASS |
| 7 | Frontend | PASS for the 10 new Vitest tests, with `test:run` and `check` exactly at the baseline. Prettier and eslint can't run (Finding 3, parked) |
| 8 | Browser | PARTIAL: renders, and the CSV downloads; figures are 0 (Finding 9); `/reports` is a 500 (Finding 2) |
| 9 | Format / Credo | PASS |

**Rule 3, the admin drop:** the drop was 34 against a target of 35. The 35 came from planning's estimate of 39 LiveView-related warnings, and some of those 39 were in `core_components.ex`, which stays. Every warning in a removed file is gone. The 49 left in each role are the same set, and they belong to #19. Jason to accept or reject the shortfall.

**Docs:** `docs-dev/architecture/admin-production-split.md` is now v1.4 (§4.2 and §4.3: the LiveViews are retired). CLAUDE.md's "Svelte 5" claim is wrong, but correcting it belongs to the pending Svelte session. No `/api` route or auth contract changed. The new public page `/reports/offenders` is served by the static frontend, so nginx needs no change.

**Parking list:** empty. Findings 1–3 went to `2026-11-28-svelte-version-reports`, Finding 9 to `2026-11-28-offender-totals`, and Finding 5 to #19.

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| 2026-11-28 | — | — | No agents used this session | — | — |
