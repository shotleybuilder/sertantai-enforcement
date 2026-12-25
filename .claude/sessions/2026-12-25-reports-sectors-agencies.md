---
session: Reports by Sector and Agency
type: feature
status: pending
opened: 2026-12-25
version: "0.4"
---

# Session: Reports by Sector and Agency (PENDING)

## Problem

`/reports` has two "Specialized Reports" cards whose pages don't exist, so both 404:
- "Sector Analysis": `/reports/sectors` ("Enforcement patterns by industry sector");
- "Agency Performance": `/reports/agencies` ("Enforcement activity by regulator").

Only "Offenders Report" (`/reports/offenders`) has a page. Found in `2026-11-28-retire-legacy-liveviews`, carried by `2026-11-28-svelte-version-reports`. Jason chose a stub session for them on 2026-12-25 (#49's session).

## Draft todo

- ⬜ Decide with Jason: build both pages, build one, or remove the cards
- ⬜ If built: the data (cases and notices by `offender.industry` / sector and by agency, from `$lib/data` loaders, as `/reports/offenders` does), the page, tests first
- ⬜ If removed: drop the cards from `src/routes/reports/+page.svelte`
