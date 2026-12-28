---
session: Tenant dashboard and agencies
type: feature
status: closed
opened: 2026-12-28
closed: 2026-12-28
version: "0.4"
plan: .claude/plans/tenant-dashboard-agencies.md   # approved 2026-12-28
outcome: success
summary: >
  The dashboard shows all-time totals and a By regulator table (counts, newest dates, filtered links); Agencies
  is a top-level link; ?agency= filters cases and notices with a Show all chip. Metrics count notice_date-only
  notices (FRA, SEPA), and per-agency stats no longer read 0 (raw UUID keys, older than this session). The
  "stale cases" are HSE's offence dates, not a stalled scrape. Checks pass; Jason's browser check waits for a deploy.
decisions:
  - what: totals and newest dates, no period select
    why: Jason, 2026-12-28; offence dates lag hearings by years, so recent counts read as zeros
    result: the dashboard rewrite
  - what: fix the per-agency UUID keys here
    why: the regulator table needs them; same function
    result: af8e4291
  - what: no dev metrics refresh
    why: Jason on mobile, can't check dev; the dev containers run the old image
    result: the browser check waits for the next deploy
lessons:
  - "Raw SQL through Ecto.Adapters.SQL.query! returns uuid columns as 16-byte binaries; cast them (`::text`) before keying a map that Ash ids look up."
  - "HSE's registers publish only the offence (start) date, so any 'recent cases' figure by offence date stays near 0; freshness shows in the newest IDs and inserted_at, not the date."
artifacts:
  - .claude/sessions/2026-12-28-tenant-dashboard-agencies.md
  - .claude/plans/tenant-dashboard-agencies.md
  - .claude/sessions/2026-12-28-hse-raw-null-cases.md
---

# Session: Tenant dashboard and agencies (CLOSED)

## Problem

Jason's look at the tenant site after `2026-12-28-tenant-layout` (2026-12-28):
- **The dashboard is busy:** 6 columns of cards, with their buttons at different heights, and several cards showing zeros. Why they show zeros hasn't been checked yet: it may be the stats query (`$lib/query/dashboard.ts`, `GET /api/public/dashboard/stats`) or the period it asks for.
- **Agencies is a useful coarse filter** but sits under "More" in the header nav. It should be promoted.
- **The agency links don't filter.** `/agencies` links to `/cases?agency=<code>` and `/notices?agency=<code>`, but neither page reads `?agency=` (cases has its own `agencyFilter`, never set from the URL), so the link lands on the unfiltered list.

Plan: `~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md`, approved 2026-12-28.

## Explore (2026-12-28, read-only)

- **Cases aren't stale:** the nightly `hse-pull` ran 28 Dec and the newest HSE case IDs are loaded. HSE publishes only the offence (start) date, so the newest case *offence* date is 20 Oct 2025 even for cases added this month. "Recent cases" by offence date will always be near 0.
- **Metrics bug:** notices are counted by `offence_action_date` only; FRA and SEPA notices fill only `notice_date`, so ~2,300 notices a year are missing from every "recent" figure.
- **Fines 0:** `total_fines` sums cases in the period, and none falls in the last year.
- **The agency links:** neither cases nor notices reads `?agency=`.
- **Side finding:** some raw HSE case files are `null` (HSE withdrew the case, e.g. 4837287); the raw loader reports each as an error (GlitchTip ENFORCEMENT-BACKEND-D/E).
- Jason chose (2026-12-28): totals plus newest dates; drop the period select.

## Todo

- ✅ Build: metrics: notices dated by either date; all-time per-agency figures and newest dates (tests first)
- ✅ Build: cases and notices read `?agency=` (tests first)
- ✅ Build: Agencies in the main nav
- ✅ Build: the dashboard: 4 total cards, the "By regulator" table, 3 aligned navigation cards, no period select
- ✅ Verify: all checks; a dev metrics refresh (your go) and your browser check
- ✅ Close: changelog (end users: the dashboard, the agency links; Fixed: recent notices for FRA and SEPA); park the null-case loader errors; `/sertantai:session-close`

## Pass rule (fixed)

1. A metrics test: a notice with only `notice_date` inside the period counts in `recent_notices_count` and in its agency's counts. The new `agency_stats` keys are present with the right values. The existing metrics and dashboard controller tests still pass.
2. A cases test and a notices test: `?agency=<code>` starts the list filtered to that agency; an unknown code doesn't filter.
3. The dashboard has no period select. It has 4 total cards and a "By regulator" table whose links carry `?agency=`, and 3 navigation cards per row. Dashboard tests are updated to match.
4. Agencies is a top-level header link (the layout test).
5. All the backend and frontend checks pass, both test roles, Dialyzer and the hooks.
6. Jason's look through the tunnel, at desktop width and 390 px (after a dev metrics refresh, his go), or recorded as checked against the tests only.

**The stop:**
- the metrics change needs a migration or changes an existing response field;
- the notices `?agency=` path would bypass the 5,000 cap;
- more than 3 h.

## Scope

- **In:** `metrics.ex` and its tests; the dashboard page and `DashboardStats`; the root layout's links; the cases and notices pages and their tests.
- **Out:** the raw loader's null cases (parked); the HSE pull; gridlite; `/agencies`; the admin site.
- **Image role:** metrics: the admin image (weekly refresh) and publish (`Releases.Apply.refresh_metrics!`); the tenant image serves the endpoint; the tenant frontend is static.
- **Cross-service:** none. The `/api` change is additive keys inside `agency_stats` items.

## Dependencies

- ✅ `2026-12-28-tenant-layout` (#52 part 1: PageShell and PageHeader on every tenant page)

## Parking list

- The raw loader's `null` HSE case files (withdrawn cases) are reported as errors (GlitchTip ENFORCEMENT-BACKEND-D/E) → pending `2026-12-28-hse-raw-null-cases`, with a v0.4 Should row.

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Major | `metrics.ex` `calculate_agency_breakdown` | The per-agency SQL keyed its rows by raw UUID bytes, so `Map.get(stats_by_agency_id, agency.id)` never matched: every agency's `case_count`, `notice_count` and `total_fines` were 0, in every metrics row (prod `public` confirmed: all 16 agencies 0). Older than this session | Take (the same function, needed for the regulator table) | `af8e4291`: `agency_id::text` |
| 2 | Minor | `dashboard/+page.svelte` | The offender and legislation cards showed hard-coded `0` / `£0.00` figures, and every card had a search box that did nothing | Take (the dashboard rewrite) | `46f46710`: the section cards hold a line of text and one button |

## Build (2026-12-28)

- `af8e4291` metrics: notices are dated by `COALESCE(offence_action_date, notice_date)` in the recent stats, the agency breakdown and the recent activity. Each `agency_stats` entry gains `all_case_count`, `all_notice_count`, `all_total_fines`, `latest_case_date` and `latest_notice_date` (one grouped query, no migration). Finding 1 fixed. 2 new metrics tests (failed first: 2 vs 3 recent notices, nil all-time keys).
- `638c5af9` `agencyIdFromUrl` (`$lib/data/agencies`) maps `?agency=<code>` to the id; cases and notices start filtered, with an "Agency: X · Show all" chip. Notices passes the agency to `searchNotices`, so the 5,000 cap still applies. New `cases/page.test.ts` (2) and 2 notices tests; all 4 failed without the page change.
- `92b24f44` Agencies is a top-level header link (after Offenders); the layout test lists it.
- `46f46710` the dashboard: `period=year` only, no select; 4 totals (cases, notices, fines, regulators); a "By regulator" table (`$lib/dashboard/regulators.ts`: all-time figures, falling back to the period's for an older metrics row) with the newest case and notice dates and `?agency=` links; 6 section cards, `lg:grid-cols-3`, buttons at the bottom; Finding 2. Tests: `regulators.test.ts` (3), `dashboard/page.test.ts` (3).
- Checks: frontend `format:check`, `lint` (0 errors, 79 warnings), `check`, `check:admin`, `check:colours`, `test:run`, `build`, `build:admin` all exit 0; `mix format`, `credo --strict`, admin tests 1,522 passed, tenant 99 passed, Dialyzer passed.

## Verify (2026-12-28)

Jason asked about coverage; four tests were added (`640d8ed6`):
- `dashboard_controller_test.exs`: the API passes the all-time keys through, and a `notice_date`-only notice is counted and listed in recent activity;
- `publish_test.exs`: the published metrics row (`Releases.Apply.refresh_metrics!`) carries the all-time agency figures;
- the chip's Show all, on cases and on notices.

Then: admin tests 1,523 passed, tenant 99 passed, vitest 570 passed; the other checks as in Build. No dev metrics refresh: Jason is on mobile and can't check dev.

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|

## Outcome

**Success.** Every build todo is done and every check passes. The UI change ships with the next batched deploy. The dashboard's new figures appear in prod at the first metrics refresh or release after that.

Pass rule:
1. PASS: the metrics tests (a notice with only `notice_date` is counted, and the new keys), plus the dashboard API and publish tests; the existing tests pass.
2. PASS: `?agency=` on cases and notices (filtered, unknown code ignored, Show all), 6 tests.
3. PASS: the dashboard tests: no select, 4 totals, the By regulator links, 3 section cards a row.
4. PASS: the layout test, with Agencies top-level.
5. PASS: frontend checks, `mix format`, `credo --strict`, admin 1,523 and tenant 99 tests, Dialyzer.
6. Not checked: Jason is on mobile. The check waits for the next deploy (the dev dashboard would show the old 30 Nov metrics row).

- **Findings:** 2, both fixed: the per-agency UUID keys (`af8e4291`) and the hard-coded zero cards (`46f46710`).
- **Parked:** the null HSE case files → `2026-12-28-hse-raw-null-cases`.
- **Docs:** none needed. The `/api` change is additive keys inside `agency_stats` items; no route or contract changed.
- **Changelog:** Added (the By regulator table), Changed (the dashboard, Agencies in the menu) and Fixed (the agency links, the FRA and SEPA notices, the zero agency counts).
- **Roadmap:** the row is ✅; a row is added for the null-cases stub.
