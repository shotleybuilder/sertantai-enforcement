# Plan: tenant dashboard and agencies (resumes `2026-12-28-tenant-dashboard-agencies`)

**Type:** `feature` · **Version:** `"0.4"`, the Should row "The tenant dashboard and agencies" (added 2026-12-28)
**Aim:** the dashboard shows what the data really holds (totals, and each regulator's newest records), Agencies is a first-class filter, and its links open filtered lists.

## Context

Your review (2026-12-28) found three things:
- a busy dashboard, with zero cards;
- Agencies hidden under "More";
- "View cases" / "View notices" on `/agencies` not filtering.

What I found, read-only (prod `public` and `workbench` SQL, the code, the HSE raw store):

1. **"Stale cases" are not stale.**
   - The nightly `hse-pull` ran last night (28 Dec). The newest HSE case IDs (up to 4895766) are in the store and in prod.
   - HSE's register only publishes `offenceDate` / `dateOffenceStarted`: when the offence began, not the hearing. Prosecutions follow offences by 1–3 years, so the newest *offence date* is 20 Oct 2025, even for cases added this month.
   - The other agencies' newest cases are older still (NRW Oct 2025, CAA Mar 2025 …).
   - So "recent cases" by offence date will always be near 0. It isn't a scraper fault.
2. **A real metrics bug.** `metrics.ex` counts notices by `offence_action_date` only, in `get_recent_stats`, the agency stats and `fetch_recent_activity_json`. FRA (14,598) and SEPA (206) notices fill only `notice_date`, and HSE only `offence_action_date`. So FRA's ~2,275 notices a year and SEPA's are missing from every "recent" figure.
3. **Fines show 0** because `total_fines` sums cases in the period, and no case's offence date falls in the last year.
4. **The agency filter:** `/agencies` links to `/cases?agency=<code>` and `/notices?agency=<code>`. Neither page reads the URL: cases has an `agencyFilter` that only its own select sets.
5. **A side finding:** some raw HSE case files are `null`, because HSE withdrew the case (e.g. 4837287). The raw loader reports each as an error (GlitchTip ENFORCEMENT-BACKEND-D/E: "failed: {:ok, nil}"). Parked: it belongs to the raw loader, not this UI.

You chose: **totals plus newest dates; drop the period select.**

## Approach

1. **Metrics** (`lib/ehs_enforcement/enforcement/resources/metrics.ex`; no migration: `agency_stats` is a `:map` column):
   - Notices are dated by `COALESCE(offence_action_date, notice_date)` everywhere metrics filters or orders them.
   - Each `agency_stats` entry gains all-time figures from one extra grouped query: `all_case_count`, `all_notice_count`, `all_total_fines`, `latest_case_date`, `latest_notice_date`.
   - This is additive JSON only: `/api/public/dashboard/stats` keeps every existing field (the `/api` rule). The dashboard controller passes it through unchanged (`convert_agency_stats_to_list`).
   - Tests: a metrics test with an FRA-style notice (only `notice_date`) counted as recent, and the new keys.
2. **The dashboard** (`frontend/src/routes/dashboard/+page.svelte`, `$lib/query/dashboard.ts` types):
   - The period select goes. The page asks for `period=year`, the widest metrics row, for the recent activity list.
   - **The top row has 4 cards:** Cases, Notices and Fines (all time), and Agencies (active). There are no "recent" or "time period" cards, so there are no zeros for want of recent offence dates.
   - **"By regulator"** is a table, one row per agency with any records: cases, notices, the newest case and newest notice dates, and **View cases / View notices**, which go to `?agency=<code>`. This is where Agencies is promoted on the dashboard.
   - **The navigation cards** go from 6 across to 3 (`lg:grid-cols-3`), each a flex column with its button at the bottom (`mt-auto`), so the buttons line up.
3. **Agencies in the nav** (`src/routes/+layout.svelte` `links`): Agencies moves out of "More" and sits after Offenders.
4. **`?agency=` filtering** (`src/routes/cases/+page.svelte`, `src/routes/notices/+page.svelte`):
   - Read `page.url.searchParams.get('agency')` (`$app/state`) on load. Map the code to the agency id through `loadAgencies()` (`$lib/data/agencies`) and preselect the page's agency filter.
   - Notices passes it on to `searchNotices` (`noticesPath({ agencyId })`, as the agency report already does), so the capped search narrows to that agency.
   - An unknown code is ignored (the unfiltered list).
   - Tests for each page.
5. **Out of the dashboard:** the Recent Activity table stays as it is, apart from the period (now the year).

## Scope

- **In:**
  - `metrics.ex` (its SQL and the `agency_stats` map) and its tests;
  - the dashboard page and the `DashboardStats` type;
  - the root layout's links;
  - the cases and notices pages and their tests.
- **Out:**
  - the raw loader's null cases (parked);
  - the HSE pull;
  - gridlite (`2026-12-28-gridlite-cases-notices`);
  - `/agencies` itself, which already links correctly;
  - the admin site.
- **Image role:**
  - metrics run in the admin image (weekly refresh) and at publish (`Releases.Apply.refresh_metrics!`, which writes the `public` copy);
  - the tenant image serves the endpoint;
  - the tenant frontend is static.
- **Cross-service:** none. The `/api` change is additive keys inside `agency_stats` items.
- **Prod effect:** the new figures appear after the next deploy, at the first metrics refresh or release.

## Pass rule

1. A metrics test: a notice with only `notice_date` inside the period counts in `recent_notices_count` and in its agency's counts. The new `agency_stats` keys are present with the right values. The existing metrics and dashboard controller tests still pass.
2. A cases test and a notices test: `?agency=<code>` starts the list filtered to that agency; an unknown code doesn't filter.
3. The dashboard has no period select. It has 4 total cards and a "By regulator" table whose links carry `?agency=`, and 3 navigation cards per row. Dashboard tests are updated to match.
4. Agencies is a top-level header link (the layout test).
5. All the backend and frontend checks pass, both test roles, Dialyzer and the hooks.
6. Your look through the tunnel, at desktop width and 390 px. The dev tenant container reads dev `public`, so its metrics are the stale 30 Nov row until a dev metrics refresh: the new keys show only after one. That refresh is a dev DB write, your go; or check against the tests and record it.

**The stop:**
- the metrics change needs a migration or changes an existing response field;
- the notices `?agency=` path would bypass the 5,000 cap;
- more than 3 h.

## Todos

- Build: metrics: notices dated by either date; all-time per-agency figures and newest dates (tests first)
- Build: cases and notices read `?agency=` (tests first)
- Build: Agencies in the main nav
- Build: the dashboard: 4 total cards, the "By regulator" table, 3 aligned navigation cards, no period select
- Verify: all checks; a dev metrics refresh (your go) and your browser check
- Close: changelog (end users: the dashboard, the agency links; Fixed: recent notices for FRA and SEPA); park the null-case loader errors; `/sertantai:session-close`

## Agents

`sertantai:summariser` for long check output. No review agents.

## Runs that write

- Commits by path.
- **Your go:** the push.
- **Your go:** a dev metrics refresh (`Metrics` `:refresh` into dev `workbench`, then the dev release/publish path, or a direct published refresh). Without it, the dev dashboard shows the old row, and the check rests on the tests.
- No prod writes; nothing is deployed.

## Time box

3 hours.

## Verification

- `mix test` (both roles) for metrics and the dashboard controller; `npm run test:run` for the pages.
- The tunnel check at http://localhost:5174/dashboard, `/agencies` → View cases / View notices, and `/cases?agency=hse`.
