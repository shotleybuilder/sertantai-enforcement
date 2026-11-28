# Plan: Retire Legacy LiveViews

## Context

The Svelte frontend replaced the Phoenix LiveViews. Prod nginx never routes browser paths to Phoenix, and Jason said on 2026-11-28 that "this app doesn't use LiveView". The LiveView layer is still compiled into both images, though. It accounts for about 39 of the ~110 compile warnings (#19), and for every verified-route warning in the tenant build (admin split step 1, Findings 2–3).

The one page without a Svelte equivalent is `/reports/offenders` (`ReportsLive.Offenders`). Jason decided to **port it** first. The Svelte `/reports` page already links to it, so in prod that link is a dead end today.

This resumes the pending stub `.claude/sessions/2026-11-28-retire-legacy-liveviews.md`. Its draft todos are replaced by this plan.

## Facts found while planning

- **The whole of `lib/ehs_enforcement_web/live/` goes.** All 26 files, including `error_boundary.ex` and `generic/sync_live_components.ex`, are used only by each other.
- **Seven components are used only by LiveViews or their own tests:** `agency_card`, `dashboard_action_card`, `legislation_action_card`, `offender_filter`, `offenders_action_card`, `progress_component` and `reports_action_card`. **Kept:** `core_components.ex`, `layouts.ex` and `layouts/*`.
- **The `app` layout stays.** The GitHub sign-in page (`sign_in_route`, retired in step 4) sets no layout, so it falls back to the default LiveView layout (`ehs_enforcement_web.ex:56`). That layout's 6 links of the form `~p"/about"` become plain `href`s; `~p"/"` stays, since `/` is still routed.
- **The `html_helpers` in `lib/ehs_enforcement_web.ex:97-101`** import and alias five of the removed modules.
- **Tests:**
  - 9 files in `test/ehs_enforcement_web/live/` and 3 in `test/ehs_enforcement_web/components/` go.
  - `test/support/dashboard_test_helpers.ex` and `test_live_session.ex` are used by nothing, and go.
  - `ConnCase.live_no_warn/2` is used only by LiveView tests, and its removal clears the `live/3 is undefined` warning on every ConnCase test.
- **Kept:**
  - `PageController` and `/`, `/home`: sign-in redirects to `/`;
  - `/consent`: the root layout's consent modal posts to it;
  - the auth routes (until step 4);
  - `/dev/*`;
  - the LiveView socket in `endpoint.ex`, which sign-in and LiveDashboard need.
- **Data for the port:** the Svelte `Offender` type (`frontend/src/lib/db/schema.ts:91-100`) has `industry`, `total_fines`, `total_cases` and `total_notices`. `initOffendersSync()` and the `cachedOffenders` store (`src/lib/electric/sync-offenders.ts`) load every offender, exactly as `/offenders` does, so the port needs no backend change.

## Design

**The port** keeps the LiveView's content, read client-side:
- **`frontend/src/lib/reports/offender-analytics.ts`** (new): pure functions, mirroring `ReportsLive.Offenders`.
  - `industryStats(offenders)`: per industry ("Unknown" for null), the count, total fines and average fines.
  - `topOffenders(offenders, 10)`: by `total_fines`, descending.
  - `repeatOffenderPercentage(offenders)`: the share with `total_cases + total_notices > 2`, rounded.
  - `analyticsCsv(...)`: the same sections and headers as `generate_analytics_csv/1`.
  - It reuses `formatCurrency` and `formatNumber` from `src/lib/reports/aggregations.ts`.
- **`frontend/src/lib/reports/offender-analytics.test.ts`** (new): Vitest unit tests for each function, covering nulls, an empty list and the >2 boundary.
- **`frontend/src/routes/reports/offenders/+page.svelte`** (new):
  - it calls `checkElectricHealth()` and then `initOffendersSync()` in `onMount`, the `/offenders` pattern, and reads `$cachedOffenders`;
  - it has sections for Industry Analysis, Top Offenders, Repeat Offenders and Summary Statistics, and an "Export CSV" button that downloads a client-side Blob;
  - "Back to reports" links to `/reports`;
  - loading, offline and empty states follow `/reports`;
  - Svelte 5 runes, Tailwind classes as on `/reports`, and no prerendering (it's a data page, like `/reports`).

**The removal:**
- Delete the files listed above.
- **`router.ex`:**
  - remove the `live_session :public` block (all LiveViews and static pages) and the empty `live_session :admin` block, with its `:admin_required` scope;
  - keep the auth routes, `/`, `/home` and `/consent`;
  - drop the now-unused `:auth_required` and `:admin_required` pipelines only if nothing else uses them.
- **`lib/ehs_enforcement_web.ex`:** drop the five imports and aliases.
- **`layouts/app.html.heex`:** turn the `~p` links to removed routes into `href`s.
- **`test/support/conn_case.ex`:** drop `live_no_warn/2`.
- **`test/support/role_routes.ex`:** the retired browser paths move to a `retired/0` list, which both router tests assert is unrouted. `admin_browser/0` keeps `/`, `/home`, `/sign-in`, `/sign-out` and `POST /consent`.

## Session

- **Type:** `feature`. **Title:** Retire Legacy LiveViews.
- **Aim:** port `/reports/offenders` to Svelte, then remove the Phoenix LiveView layer that Svelte replaced.

## Scope

- **In:**
  - the 3 new frontend files;
  - deleting `lib/ehs_enforcement_web/live/**`, the 7 components, 12 test files and 2 test-support files;
  - editing `router.ex`, `ehs_enforcement_web.ex`, `layouts/app.html.heex`, `test/support/conn_case.ex`, `test/support/role_routes.ex` and the two role router tests;
  - updating decision doc §4.2's LiveView row and §4.3's note.
- **Out:**
  - the broken `/reports/sectors` and `/reports/agencies` links on the Svelte `/reports` page (to be logged as a Finding for Jason);
  - the other #19 warnings;
  - the GitHub sign-in itself (step 4);
  - `endpoint.ex`'s socket;
  - stack nginx (step 8);
  - `test/README.md` and other test planning docs that mention LiveView.
- **Cross-service:** none. No `/api` path changes. A public page is added at `/reports/offenders` (Svelte, same origin). The hub and auth are unaffected.

## Pass rule (fixed)

1. **Baseline** at HEAD, before any change:
   - admin and tenant `mix test`;
   - compile warning counts for both roles (forced compile; `└─` locations in `lib/` and `test/support/`);
   - in `frontend/`: `npm run test:run` and `npm run check`, errors and warnings.
2. **Admin `mix test`:** 0 failures, apart from the known seed-flaky `case_scraper_test` "function exports" test, which already flakes. **Tenant `mix test`:** 0 failures.
3. **Compile:**
   - no new warning in any changed file;
   - the admin count drops by at least 35;
   - the tenant build has **zero** `no route path … matches` warnings.
4. **`mix phx.routes` (admin):**
   - no `live` routes other than the sign-in and reset LiveViews from AshAuthentication;
   - every `/api` route is identical to the baseline (diffed).
5. **The two router tests pass:** the retired paths are unrouted in both roles.
6. **`grep -rn` for each removed module name in `lib/` and `test/` (excluding `.md` files) finds nothing.**
7. **Frontend:**
   - the new Vitest tests pass, and `npm run test:run` has no failures beyond the baseline;
   - `npm run check` has no new errors or warnings;
   - `npx prettier --check` and `npx eslint` pass on the 3 new files.
8. **In dev, `http://localhost:5174/reports/offenders`:**
   - it renders the four sections with synced data;
   - the CSV downloads;
   - the link from `/reports` reaches it.

   Checked in the browser, with a screenshot.
9. **`mix format --check-formatted`** passes. **Credo** on the changed `.ex` files shows no new issues.

**The stop.** Go back to Jason if:
- the sign-in page, error pages or any non-LiveView test needs a removed module;
- the port needs a field or endpoint the frontend doesn't have;
- a removal would change an `/api` route;
- a file outside the lists above needs a change.

## Todo

- ⬜ Build: record the baseline (both suites, warning counts, frontend test and check)
- ⬜ Build: `offender-analytics.ts` and its Vitest tests; the `/reports/offenders` Svelte page
- ⬜ Verify in dev: `/reports/offenders` in the browser (sections, CSV, the link from `/reports`)
- ⬜ Build: delete the LiveViews, the LiveView-only components, their tests and the unused test support
- ⬜ Build: router `live_session` blocks; `ehs_enforcement_web.ex` imports; the `app` layout links; `ConnCase.live_no_warn`; `role_routes` retired list
- ⬜ Verify: pass rules 2–9; doc §4.2 and §4.3 updated
- ⬜ Close: `/session-close`; commit by path to `main`; push on Jason's go

## Agents

`summariser` for long `mix test`, compile and `npm run check` output. No Fable agents.

## Runs that write

None to any database. Starting the frontend dev server, if it isn't running, only reads. The browser check reads synced data from the dev Electric. **Pushing to GitHub needs Jason's go**, and commits go straight to `main`.

## Time box

One session, about half a day.

## Verification

Pass rules 1–9, each with its figures in the session doc. The dev check (rule 8) is done in the browser, with a screenshot.
