# Plan: FRA records total (resume pending `2026-12-30-fra-records-total`, GlitchTip ENFORCEMENT-BACKEND-F)

**Type:** `bugfix` · **Version:** `"0.4"`. There's no row yet, so the plan adds one under Should: "ENFORCEMENT-BACKEND-F: the FRA scrape crashes on an integer record count."
**Aim:** a weekly FRA run with nothing new completes and reports zero, instead of raising.

## Context

- **The error:** GlitchTip issue 106, prod 0.3.8, 2026-12-30 06:00 UTC. It happened three times: the weekly cron and its retries.
  - The stack ends at `:erlang.binary_to_integer(0)`, at `lib/ehs_enforcement/scraping/fra/fra_notice_scraper.ex:206` in `fetch_all_pages/4`.
  - The register's wpDataTables endpoint answered `recordsTotal` as the integer `0`, where the code expects a string.
- **The data's shape:** the saved fixtures (`test/fixtures/fra/wpdatatables_page1.json`, `_prohibition_only.json`) have strings ("7723", "2145"). So the register sends strings when there are rows. With none, it sent an integer. That's the likely shape for the empty window that `since_date` gives (#32, `e9504fbb`).
- **Same pattern elsewhere:** `get_total_count/0` (line ~173) has the same `String.to_integer(total)`. No other scraper reads `recordsTotal` or `recordsFiltered`; a grep of `lib/` and `test/` finds only FRA's.
- **With a zero count,** the code that follows already works: `ceil(0 / size) = 0`, and with `pages_to_fetch` at 0 nothing more is fetched, and `parse_data_rows([])` gives `[]`. So the run completes with no notices, and `SessionOutcome` treats no errors as completed.
- **FRA has no HTTP stub,** and adding a `Req.Test` plug is more than this fix needs. So the count conversion becomes a small pure function that tests can call directly.

## Approach

1. **In `FraNoticeScraper`,** add `@doc false def to_count/1`. It takes an integer as it is, a numeric string through `Integer.parse/1` (surrounding whitespace allowed), and `nil` as 0. Anything else gives `{:error, {:bad_count, value}}`.
   - It's used for both counts in `fetch_all_pages/4`, and in `get_total_count/0`.
   - A count that isn't a number makes the run fail with a logged reason (`{:error, {:bad_count, …}}`), and Oban retries it. It never raises an `ArgumentError`.
2. **Tests** (`fra_notice_scraper_test.exs`, a new `describe "record counts"`):
   - `to_count/1` gives "7723" → 7723, 0 → 0, "0" → 0, nil → 0, and "abc" → an error;
   - the fixture's counts still parse;
   - a regression test for the empty first page. There's no HTTP stub, so the test builds an empty-page map (`%{"recordsTotal" => 0, "recordsFiltered" => 0, "data" => []}`) and checks that `to_count/1` gives 0 pages. If building the page map turns out cleaner as its own pure step, I extract it as `@doc false` and test it end to end, still without HTTP.
3. **Changelog,** for operators, under Fixed: the weekly FRA scrape no longer fails in a week with no new notices.
4. **The scraping CLAUDE.md** needs no change.

## Scope

- **In:**
  - `lib/ehs_enforcement/scraping/fra/fra_notice_scraper.ex` (`fetch_all_pages/4`, `get_total_count/0`, the new `to_count/1`);
  - `test/ehs_enforcement/scraping/fra/fra_notice_scraper_test.exs`;
  - CHANGELOG;
  - `.claude/versions/v0.4.md` (the row).
- **Out:**
  - the FRA processor and the notice resource;
  - a `Req.Test` stub for FRA;
  - calling the live register;
  - resolving the issue in GlitchTip (yours, after the deploy).
- **Image role:** admin (the scraper and Oban). **Cross-service:** none.

## Pass rule

1. `to_count/1` gives 7723 for "7723", 0 for 0, "0" and nil, and an error tuple, not a raise, for a value that isn't a number. Tests show each.
2. `fetch_all_pages/4` and `get_total_count/0` no longer call `String.to_integer` on a count, and a grep confirms it.
3. An empty first page with integer counts leads to `{:ok, []}`, or 0 pages, in a test.
4. All of the profile's backend checks pass, in both roles.

**The stop:** the fix needs the live register to confirm the shape (it doesn't: both shapes are handled); the time box reaches its halfway point.

## Todos

- Build: `to_count/1`; use it in `fetch_all_pages/4` and `get_total_count/0`
- Build: tests for both count shapes, nil, a bad value, and the empty first page
- Build: CHANGELOG Fixed; the v0.4 row
- Verify: all checks, both roles
- Close: `/sertantai:session-close`; on Jason's go, the push. You resolve ENFORCEMENT-BACKEND-F after the next deploy

## Agents

None (`sertantai:summariser` if any output is long).

## Runs that write

- Commits by path.
- **Your go:** the push.
- No DB writes, and no live scrapes.

## Time box

45 minutes.

## Verification

- `mix test test/ehs_enforcement/scraping/fra/`;
- the full checks;
- `grep -n 'String.to_integer' lib/ehs_enforcement/scraping/fra/fra_notice_scraper.ex`.
