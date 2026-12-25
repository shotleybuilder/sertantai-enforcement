# Plan: `/reports` loads its own data, with named charts (#49; resume `2026-11-28-svelte-version-reports`)

**Type:** `bugfix` · **Slug:** `2026-11-28-svelte-version-reports` (pending since 2026-11-28; resumed) · **Issue:** #49
**Aim:** `/reports` shows real figures when opened directly, and its offender and agency charts and its agency filter show names.
**Version:** `"0.4"`, Should row "#49 `/reports` shows zeros when opened directly, with what's left of `2026-11-28-svelte-version-reports`".

## Context

- **#49:** `/reports` opened directly shows 0 cases, £0 and empty charts.
  - `useCasesQuery()` (`frontend/src/lib/query/cases.ts`) only reads `casesStore`, which only the `/cases` page fills (`cases.load()` in `$lib/data/loaders`), and it has `refetchOnMount: false`.
  - It has been like this since Electric was removed (2026-12-04).
  - `/reports/offenders` is fine: it calls `offenders.load()` on mount, and its totals are real since 0.3.5.
- **The pending session's open todos:**
  - The offender and agency charts group by `offender_name` and `agency_name`, which case rows don't carry, so each is one "Unknown" bucket. The agency filter has only "All Agencies" (a `TODO`).
  - The `/reports/sectors` and `/reports/agencies` cards link to pages that don't exist.
  - "Confirm `/reports` in the browser": no dev servers (Jason is remote), so a page test stands in for it.
- **Jason, 2026-12-25:**
  - join the names;
  - a **stub session** for the two missing pages;
  - code only.
- **What helps:**
  - `getJson` (`$lib/data/http.ts`) dedupes in-flight requests by path, so a second `cases.load()` while one is running makes no second request;
  - `loadAgencies()` (`$lib/data/agencies.ts`) fills `agenciesStore` (a handful of rows);
  - the `offenders` loader (`$lib/data/loaders.ts`) gives `rows` and `load()`.

## Approach

1. **Tests first** (they fail now):
   - **`src/routes/reports/page.test.ts`** (new; the pattern of `notices/page.test.ts`: stubbed `fetch`, `$app/env` browser true, a test QueryClient). It covers a cold open with `casesStore` empty: the page fetches `/api/tables/cases` and shows the real Total Cases and total fines. The agency filter lists the agencies by name.
   - **`src/lib/reports/aggregations.test.ts`**, extended or new, with two pure helpers:
     - `topByFine(cases, names)`: grouped by `offender_id`, labelled from an id→name map, with "Unknown" for a missing id, the top 10;
     - `countByAgency(cases, names)`: grouped by `agency_id`, labelled from the agencies.
2. **The fix:**
   - **`$lib/query/cases.ts` `fetchAllCases`:** if `cases.state` isn't `complete`, `await cases.load()`. If the load ends in `error`, throw, so the page shows its error, not zeros.
   - **`reports/+page.svelte`:**
     - on mount, `loadAgencies()` and `offenders.load()`;
     - the two charts use the helpers with name maps derived from `agenciesStore` and `offenders.rows`;
     - the agency `<select>` lists the agencies (`value` = id, which is what the filter already compares);
     - `handleAgencyClick` sets the id;
     - the stale comment about the missing names goes.
   - The cards are untouched; the stub session owns them.
3. **The stub session:** `.claude/sessions/2026-12-25-reports-sectors-agencies.md` (`status: pending`, type `feature`). Problem: the two cards 404. Draft todo: build `/reports/sectors` and `/reports/agencies`, or remove the cards. Plus a v0.4 Should row for it.
4. **Paperwork:**
   - CHANGELOG Unreleased, Fixed: `/reports` shows real figures when opened directly, and names its offender and agency charts (#49);
   - the v0.4 row;
   - a #49 comment and close (your go);
   - this session's old Problem is updated (the Svelte version part was done in `2026-11-30-blocking-hooks`).

## Scope

- **In:** `frontend/src/lib/query/cases.ts`, `frontend/src/routes/reports/+page.svelte`, `frontend/src/lib/reports/aggregations.ts` (two helpers), their tests; CHANGELOG, roadmap, the session docs.
- **Out:**
  - the backend and `/api` (no new fields: names come from the existing tables);
  - `/reports/offenders`;
  - the `/cases` page's behaviour;
  - the two missing pages (the stub);
  - migrating legacy components to runes;
  - any release or deploy.
- **Image role:** tenant (frontend only).
- **Cross-service:** none.

## Pass rule (fixed)

1. The cold-open page test and the helper tests fail before the fix and pass after.
2. The profile's Checks all pass (frontend format, lint, check, check:admin, test:run, both builds; the backend unchanged).
3. The `/cases` page still loads once: one `/api/tables/cases` request when `/cases` and its query both ask (a test, or the existing cases tests).
4. Pushed, with CI green (your go). #49 is commented on and closed (your go). The stub session and its row are committed.

**The stop:**
- the fix needs an `/api` change;
- loading 33k offenders on `/reports` turns out too slow to test (then ask: names from `/api/tables/offenders` vs a smaller source);
- 2 hours pass.

## Todos

- Reproduce: cold-open `/reports` page test; `topByFine` / `countByAgency` helper tests (fail first)
- Fix: `fetchAllCases` loads when the store is empty; `/reports` names its charts and agency filter from agencies and offenders
- Stub: pending session for `/reports/sectors` and `/reports/agencies`, with its v0.4 row
- Verify: the profile's Checks; `/cases` still one request; push (your go), CI green
- Close: CHANGELOG, v0.4 row, #49 comment and close (your go), session close

## Agents

`sertantai:summariser` for long output, if needed.

## Runs that write (each Jason's go)

- The push.
- The #49 comment and close.

## Time box

2 hours.

## Verification

- `npm run test:run -- src/routes/reports src/lib/reports`.
- Then the full frontend Checks; the hooks repeat them at commit and push.
- A browser check of `/reports` is left to you in dev (Playwright needs the dev servers running).
