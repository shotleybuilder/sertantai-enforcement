# Plan: HSE registers moved to JSON APIs (#23)

**Type:** `bugfix` · **Session:** resume the pending `.claude/sessions/2026-11-28-hse-host.md` (re-planned; this plan added to `plan:`) · **Issue:** #23 (closed by this work; Jason's go) · Bears on split step 8's done check (#18: "each regulator returns at least one page").

## Context

Every HSE scrape fails at DNS (`{:scrape_failed, %Req.TransportError{reason: :nxdomain}}`). What I found while planning (2026-12-01, 9 read-only GETs, nothing written):

- **Not an outage.** `resources.hse.gov.uk` is still NXDOMAIN 3 days after it was first seen. HSE's own pages (`www.hse.gov.uk/enforce/find-a-conviction.htm` and `find-an-improvement-or-prohibition-notice.htm`) now link to **`https://convictions.hse.gov.uk/`** and **`https://notices.hse.gov.uk/`**.
- **The shape changed completely.** Both are Angular apps (`ConvictionsClient`, `NoticesClient`) behind Azure Front Door, fed by a **JSON API**. The old scrapers parsed ASP HTML tables with Floki.
  - **Convictions** (`https://convictions.hse.gov.uk/api`):
    - `GetCaseSearchResults?timeframe=&defendant=&caseSummary=&caseNumber=&location=&localAuthority=&industry=&mainActivity=&fatality=&region=&page=N&includeTotal=1` returns `{totalRows, caseData: [{caseNo, defendant, localAuthority, offenceDate, mainActivity}]}`, 10 per page (`timeframe=all`: 2,391 rows).
    - `GetCaseById/{caseNo}`: the defendant and its address and status, the summary, the offence date, `totalFine`, `costsAwdHse`, the location, `fatality`, `region`, `industry`, `mainActivity`.
    - `GetBreachesByCaseId/{caseNo}`: one row per breach: `breachId`, `courtName`, `courtLevel`, `hearingDate`, `hearingResult`, `fine`, `act`, `regulation`.
    - Also `GetLinkedCasesByCaseId`.
  - **Notices** (`https://notices.hse.gov.uk/api/`):
    - `GetNotices?noticetype=all|improvement|prohibition&recipient=&…&country=&region=&page=N&includeTotal=1` returns `{totalRows, noticeData: [...]}`, 10 per page (30,006 rows).
    - `GetNoticeById/{noticeNo}`: the summary, issue and compliance dates, the type, the result, the location.
    - `GetBreachesByNoticeNo/{noticeNo}`: `breachNo`, `actOrRegulation`.
    - Also `GetRecipientById/{id}`.
  - **The IDs carry on from the old registers.** Notice `316288634` follows the dev DB's highest, `315435288`, and case numbers are still the old 7-digit form. So existing rows keep matching by `regulator_id`, and no data needs migrating.
- **The WAF:** a script sending a fake browser user agent got 403 ("The request is blocked"); curl's own UA and plain `Mozilla/5.0` got 200. Req's default UA should pass. The other agencies' scrapers send a fake WebKit UA, which HSE's front door may block, so the HSE client must not.
- **The temporary register:** `www.hse.gov.uk/enforce/assets/docs/temporary-register-notices.xlsx` is a spreadsheet of 1,096 notices (2024–2026) that are *not* on the main register. It has 4 sheets (Summary, Recipients, Notice Details, Location) and new-style IDs (`ENF-005106-22072026`).

**Aim:** HSE case and notice scrapes work again against the new APIs, giving the same scraped structs, so the processors, coordinators, strategies and DB writes don't change.

## Approach

1. **Diagnose the rest** (read-only, a handful of GETs at the normal rate):
   - the `timeframe` values (current vs history, which replaces the old `convictions` / `appeals` "database");
   - the sort order (newest first?), since the strategies stop at known IDs;
   - how a multi-defendant case looks;
   - how empty fields come back (`""` and `null` both seen).
   Then map every field the old parsers filled to its API field, and write the map into the session doc.
2. **One HTTP client:** `Scraping.Hse.Api` (new). It builds the URLs, calls `RateLimiter.rate_limited_request` (extended to decode JSON) with an honest UA, and returns decoded maps. The base URLs go in `config/settings.ex`, replacing `resources.hse.gov.uk`.
3. **`CaseScraper` and `NoticeScraper`:** same public functions, same `ScrapedCase` and notice maps. The Floki parsing is replaced by mapping JSON to the struct:
   - dates `dd/mm/yyyy` to ISO, through `Utility.iso_date`;
   - money from the strings;
   - `offence_breaches` and `offence_hearing_date` from the breach list;
   - fine and costs from `totalFine` / `costsAwdHse`.
   The `database` option maps to `timeframe`.
4. **The source URLs stored on records** (`case_processor.ex:465`, `notice_processor.ex:235`, `agencies/hse.ex:695`, `data_transformer.ex:231`) point at the new public detail pages. The SPA's routes are `details/{caseNo}` and the notice equivalent: confirm both in step 1.
5. **`BackfillBreachData`** is re-pointed at `GetBreachesByCaseId`.
6. **Tests:** the HTML fixtures under `test/fixtures/hse/` are replaced by JSON fixtures recorded from the API, with defendant names and addresses anonymised. The scraper tests assert the struct mapping, and no test fetches live.

## Scope

- **In:**
  - `lib/ehs_enforcement/scraping/hse/{case_scraper,notice_scraper,case_processor,notice_processor}.ex`;
  - `scraping/agencies/hse.ex`, `agencies/hse/data_transformer.ex`, `scraping/rate_limiter.ex` (JSON);
  - `scraping/backfill/backfill_breach_data.ex`, `config/settings.ex`;
  - the HSE case and notice strategies only if the `database` → `timeframe` change needs it;
  - `scraping/CLAUDE.md` (the URLs), `test/ehs_enforcement/scraping/hse/*` and `test/fixtures/hse/`.
- **Out:**
  - **the temporary register spreadsheet**: a pending stub, since it has a new ID scheme and a spreadsheet source;
  - the other agencies;
  - the resources and schema (no migration expected; if one is needed, stop);
  - `recent_activity.ex`'s example URLs;
  - the frontend.
- **Image role:** admin only (scrapers, Oban).
- **Cross-service:** none. Step 8's test scrape and the stack's outbound access now need `convictions.hse.gov.uk` and `notices.hse.gov.uk`; noted for step 8.

## Pass rule (fixed)

1. `grep -rn resources.hse.gov.uk lib config` is empty.
2. The HSE scraper tests pass on JSON fixtures, covering a case with several breaches, a notice with several breaches, empty fields, and a page of search results. No test makes a live call.
3. A **dry run against the live API** (Jason's go) at the normal rate gets page 1 and one detail each for cases and notices. It returns structs whose fields match the API's values for those IDs, with no 403, 429 or captcha.
4. A **one-page scrape into the dev DB** (Jason's go) creates or updates records through the existing processors. A re-run creates no duplicates.
5. The profile's Checks are all green, and the hooks pass on the commits.
6. No test changes in meaning without being listed with its reason.

**The stop.** Back to Jason if:
- the API needs auth or a token, or blocks at the normal rate;
- a field the processors need has no API equivalent (e.g. HSE's `offence_number` semantics);
- the change would need a migration or a new resource field;
- it's hour 3 and the case scraper isn't green on fixtures.

## Todos (bugfix phases)

- ⬜ Diagnose: the `timeframe` values, sort order, multi-defendant shape, empty-field forms, the SPA detail routes; field map written into the doc
- ⬜ Fix: `Hse.Api` client and JSON in `RateLimiter`; base URLs in settings
- ⬜ Fix: `CaseScraper` on the API (+ `BackfillBreachData`), fixtures and tests
- ⬜ Fix: `NoticeScraper` on the API, fixtures and tests; source URLs in the processors and transformer
- ⬜ Verify: the live dry run (Jason's go); a one-page dev DB scrape and a re-run (Jason's go); the profile's Checks
- ⬜ Docs: `scraping/CLAUDE.md`; the temporary-register stub; a step 8 note (outbound hosts); #23 comment and close (Jason's go)
- ⬜ Close

## Agents

- `summariser` (Haiku): test output if long.
- No Fable agents unless Jason asks.

## Runs that write (each Jason's go)

1. The live dry run against HSE's API: no DB writes, but outbound requests to a regulator.
2. The one-page scrape into `sertantai_enforcement_dev`, plus its re-run.
3. The push to GitHub.
4. The #23 comment and close; the stub doc is committed in-session.

No migrations, no Docker, no prod.

## Time box

5 hours, with the hour-3 check in the stop.
