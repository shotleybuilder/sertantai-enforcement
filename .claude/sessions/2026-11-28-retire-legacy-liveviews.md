---
session: Retire Legacy LiveViews
type: feature
status: active
opened: 2026-11-28
plan: ~/.claude/plans/sharded-noodling-fox.md   # approved 2026-11-28; copied to .claude/plans/ at close
issue: "#19"
---

# Session: Retire Legacy LiveViews (ACTIVE)

## Problem

The Svelte frontend replaced the Phoenix LiveViews, and prod nginx never routes browser paths to Phoenix. Jason, 2026-11-28: "this app doesn't use LiveView". The layer is still compiled into both images, though. It accounts for about 39 of the ~110 compile warnings (#19), and for every verified-route warning in the tenant build (admin split step 1, Findings 2–3).

`/reports/offenders` is the one page without a Svelte equivalent. **Jason decided to port it first.**
Plan: `~/.claude/plans/sharded-noodling-fox.md`, approved 2026-11-28.

## Todo

- ⬜ Build: record the baseline (both suites, warning counts, frontend test and check)
- ⬜ Build: `offender-analytics.ts` and its Vitest tests; the `/reports/offenders` Svelte page
- ⬜ Verify in dev: `/reports/offenders` in the browser (sections, CSV, the link from `/reports`)
- ⬜ Build: delete the LiveViews, the LiveView-only components, their tests and the unused test support
- ⬜ Build: router `live_session` blocks; `ehs_enforcement_web.ex` imports; the `app` layout links; `ConnCase.live_no_warn`; `role_routes` retired list
- ⬜ Verify: pass rules 2–9; doc §4.2 and §4.3 updated
- ⬜ Close: `/session-close`; commit by path to `main`; push on Jason's go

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

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Minor | `frontend/src/routes/reports/+page.svelte:293,301` | The `/reports` page links to `/reports/sectors` and `/reports/agencies`, neither of which exists, so both are dead ends in prod | Ask Jason | — |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
