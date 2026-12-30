---
session: FRA records total
type: bugfix
status: pending
opened: 2026-12-30
version: "0.4"
glitchtip: ENFORCEMENT-BACKEND-F
---

# Session: FRA records total (PENDING)

Stub raised 2026-12-30 at Jason's request, from GlitchTip ENFORCEMENT-BACKEND-F. Plan it in plan mode at start.

## Problem

GlitchTip ENFORCEMENT-BACKEND-F (issue 106): `Ash.Error.Unknown` in `Notice.scrape_fra_notices`, 3 events, prod 0.3.8, 2026-12-30 06:00:03–06:00:43 UTC. That's the weekly FRA cron, at `0 6 * * 3`, with its retries.

The stack: `ArgumentError` from `:erlang.binary_to_integer(0)` at `lib/ehs_enforcement/scraping/fra/fra_notice_scraper.ex:206`, in `fetch_all_pages/4`. The FRA register's first page answered `recordsTotal` (and probably `recordsFiltered`) as the **integer** `0`, but the code expects a string (`String.to_integer(total_str)`). That's most likely an empty result: the window since the last run (`since_date`, #32, `e9504fbb`) found no notices, so the week's run crashes instead of reporting nothing new.

## Draft todo

- Investigate: confirm from a saved fixture or the register's shape that an empty result gives integer counts. Never call the live register in tests.
- Build: take counts as an integer or a numeric string; an empty page gives a clean `{:ok, []}`. Add a test with a stubbed response for both shapes.
- Build: check the other DataTables-style scrapers (SEPA?) for the same `String.to_integer` on counts.
- Verify: the FRA scraper tests and all checks.
- Close: resolve ENFORCEMENT-BACKEND-F in GlitchTip (Jason) after the fix is deployed.

## Notes

- Until it's fixed, each weekly FRA run with nothing new fails after its retries, and from the next deploy it logs `[scheduled] job=enforcement.fra status=failed`. It writes no data, so there's no harm to data.
