# Plan: Reports by Sector and Agency (resume `2026-12-25-reports-sectors-agencies`)

**Type:** `feature` · **Slug:** `2026-12-25-reports-sectors-agencies` (a pending stub, resumed)
**Aim:** every card on `/reports` leads to a real page: a new `/reports/agencies`, and the sector card merged into the Offenders card.
**Version:** `"0.4"`, Should row "`/reports/sectors` and `/reports/agencies` (`2026-12-25-reports-sectors-agencies`)".

## Context

- `/reports` has two "Specialized Reports" cards that 404: Sector Analysis (`/reports/sectors`) and Agency Performance (`/reports/agencies`). #49's session (2026-12-25) left them to this stub.
- `/reports/offenders` already has an **Industry Analysis** section (`industryStats`, `$lib/reports/offender-analytics.ts`), so a sector page would repeat it.
- **Jason, 2026-12-26:**
  - build `/reports/agencies`;
  - send the sector card to the offenders report, not to a duplicate page;
  - per regulator, show cases, fines and notice counts.
- **The data, with no backend change:**
  - The cases come from `fetchAllCases` / `casesLoader` (`$lib/query/cases.ts`, `$lib/data/loaders`), the whole table, as `/reports` uses since #49. Each case carries `agency_id` and `offence_fine` (a decimal string; `toNumber` in `$lib/reports/aggregations.ts`).
  - The agencies come from `loadAgencies()` (`$lib/data/agencies.ts`) into `agenciesStore`, 17 rows.
  - Notice counts come from `getJson(noticesPath({ agencyId }))` (`$lib/data/notices.ts`, `$lib/data/http.ts`). An agency filter alone means all time, not the default 12-month window (`notice_search.ex`). Over the 5,000 cap the answer is the count only (dev: HSE 31,885, FRA 14,370). Under it, the rows come too (dev: EA 1,193, OPSS 345, SEPA 206); that's accepted. I won't call `searchNotices`, because it writes the shared `notices` store.
- **The merge:** an anchor link (`#industry`) wouldn't scroll, because the offenders page renders its sections after an async load. So the Sector card is removed, the Offenders card's text says it covers industries, and the grid goes to 2 columns.

## Approach (tests first)

1. **`$lib/reports/agency-analytics.ts`** (new), with pure helpers and tests in `agency-analytics.test.ts`:
   - `agencyStats(agencies, cases, noticeCounts)` returns, per agency: name, cases, total fines (summed as numbers), the average fine, notices (or `null` while unknown or failed), and the share of all cases. It is sorted by cases plus notices, descending, and agencies with neither still appear, at the bottom;
   - `agencyCsv(stats, date)` for an Export CSV button, as the offenders report has.
2. **`src/routes/reports/agencies/+page.svelte`** (new), a legacy-mode component like `/reports/offenders`:
   - the header has a back link, the title and Export CSV;
   - the loading, error and empty states;
   - a table: Regulator, Cases, Total fines, Average fine, Notices, % of cases;
   - summary tiles: total cases, total fines, total notices, active regulators;
   - on mount: `loadAgencies()`, `fetchAllCases()`, then the notice counts in parallel (`Promise.allSettled`), each filled in as it lands. A failed count shows "—" and doesn't fail the page.
   - Test: `agencies/page.test.ts`, with a stubbed fetch, as in `reports/page.test.ts`. It checks the rows, the figures and that a failed notice count shows "—".
3. **`src/routes/reports/+page.svelte`:**
   - the Sector card is removed;
   - the Offenders card reads "Industries, top offenders and repeat offenders";
   - `md:grid-cols-3` becomes `md:grid-cols-2`.
   - Its page test asserts the two links (`/reports/offenders`, `/reports/agencies`) and no `/reports/sectors`.

## Scope

- **In:**
  - `frontend/src/lib/reports/agency-analytics.ts` and its test;
  - `frontend/src/routes/reports/agencies/+page.svelte` and its test;
  - `frontend/src/routes/reports/+page.svelte` (the cards) and its test;
  - CHANGELOG, roadmap, the session doc.
- **Out:**
  - the backend and `/api` (no new route or field);
  - `/reports/offenders`;
  - charts on the new page (a table and tiles, which jsdom can test);
  - the layout standard (#52, PageShell and PageHeader). The page follows the offenders report's markup and tokens.
- **Image role:** tenant (its static frontend only).
- **Cross-service:** none.

## Pass rule (fixed)

1. The new helper and page tests fail before the code and pass after.
2. The profile's frontend Checks all pass (format, lint with 0 errors, check, check:admin, test:run, both builds). The backend is unchanged, so CI skips it.
3. `/reports` links only to pages that exist: the page test, and the build's route list includes `/reports/agencies`.
4. No `/api` change: `git diff` touches only `frontend/` and the docs.
5. Pushed with CI green (Jason's go).

**The stop:**
- a figure needs a backend or `/api` change;
- the per-agency notice requests are too slow or heavy in testing;
- 2 hours pass.

## Todos

- Build: `agencyStats` / `agencyCsv` helpers, tests first
- Build: `/reports/agencies` page, with its page test (cases, fines, notice counts; a failed count shows "—")
- Build: `/reports` cards: drop Sector, Offenders card names industries, 2 columns; page test asserts the links
- Verify: the profile's frontend Checks; push (your go), CI green
- Close: CHANGELOG (Added), the v0.4 row, session close

## Agents

`sertantai:summariser` for long output, if needed.

## Runs that write (each Jason's go)

- The push.

## Time box

2 hours.

## Verification

- `npm run test:run -- src/lib/reports src/routes/reports`, then the full frontend Checks (the hooks repeat them).
- A browser check of `/reports/agencies` is yours, after the next deploy (no dev servers while you're remote).
