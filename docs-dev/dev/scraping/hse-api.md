# HSE's register APIs

HSE publishes two public registers. Each is an Angular app backed by a JSON API, and HSE doesn't document either API. This file records what the apps call and what we've seen the APIs do.

**Sources:**
- the apps' own scripts, read on 2026-12-02 from `convictions.hse.gov.uk/main.39a8b64844446e44.js` and `notices.hse.gov.uk/main.62daf0a7c2619089.js`;
- our live calls that day, using `tools/hse-pull`'s user agent.

The script names change whenever HSE redeploys, so re-read them if anything here stops matching.

**Which parts were tested:**
- **Tested live:** the endpoints `tools/hse-pull` and `Scraping.Hse.Api` call.
- **From the source only:** everything marked _(source)_.

| Register | App | API base |
|---|---|---|
| Convictions (prosecution cases) | `https://convictions.hse.gov.uk/` | `https://convictions.hse.gov.uk/api` |
| Enforcement notices | `https://notices.hse.gov.uk/` | `https://notices.hse.gov.uk/api/` |

## Paging: fixed at 10 rows

Both list endpoints take only `page` (1-based) and `includeTotal` (`1` adds `totalRows`). **There is no page-size parameter.**
- The apps never send one.
- `pageSize=50` was ignored when tried: the same 10 rows and the same 1,801 bytes came back (2026-12-02).

A page past the end returns `{"totalRows":N,"caseData":null}` (or `"noticeData":null`): the list is `null`, not `[]`. So walk to `ceil(totalRows / 10)`.

So walking a whole register costs `totalRows / 10` requests, and there's no cheaper way to list it.

The ids can't be enumerated instead. Notice numbers are sparse: 360 notices spanned 565,688 numbers. The list is the only index.

## Convictions

### `GET /GetCaseSearchResults`: the case list

The app sends these parameters in this order, and `api.ex` and `hse-pull` send the same:
1. `timeframe`;
2. `defendant`, `caseSummary`, `caseNumber`, `location`, `localAuthority`, `industry`, `mainActivity`, `fatality`, `region`;
3. `page`, `includeTotal`.

Blank means any.

| Param | Values |
|---|---|
| `timeframe` | `current` (up to 1 year), `history` (1 to 10 years), `all` _(source: the app's third option)_ |
| `fatality` | `""`, `Yes`, `No` |

**The response:** `{"totalRows": N, "caseData": [ {caseNo, defendant, localAuthority, offenceDate, mainActivity}, … ]}`.

**The order:** newest **offence** date first. An offence can come years before its conviction: the current register's 220 rows ran back to an offence in 2004. So a date cut-off on this list is wrong. Walk it to the end instead.

There's no hearing-date filter on this endpoint; the breach search has one.

### `GET /GetCaseById/<caseNo>`, `/GetBreachesByCaseId/<caseNo>`, `/GetLinkedCasesByCaseId/<caseNo>`

These are a case's detail (28 fields), its breaches (a list) and its linked cases. Tested.

### `GET /GetBreachSearchResults/` _(source)_

Breach-level search. The app builds the query string by hand:
- `timeframe`, `defendant`, `casesummary`, `location`, `localauthority`, `industry`, `mainworkactivity`, `ukregions`, `act`, `regulation`;
- `hearingdatetype`, `hearingdatefrom`, `hearingdateto`, `hearingresult`, `courtname`;
- `page`, `includeTotal`.

`hearingdatetype` is one of:

| Value | Meaning |
|---|---|
| `""` | all |
| `=` | on |
| `lt` | before |
| `lt=` | on or before |
| `gt=` | on or after |
| `gt` | after |
| `between` | between |

This is the only endpoint with a **hearing (conviction) date** filter. It could slice the backfill by conviction date. Untested.

### Lookups _(source)_

`GetIndustrySectors/`, `GetRegions/`, `GetActs/`, `GetRegulations/`, `GetHearingResults/` fill the dropdowns. The app caches them in `sessionStorage`.

### Not ours to call

These are the app's own operations, not the register:
- `WarmUp` (it wakes the database);
- `GetHealthCheckResults/`, `PerformManualHealthChecks/`;
- `/api/GetUser`, `GetAuthorisedUsers`.

## Notices

### `GET /GetNotices`: the notice list

The app sends these parameters in this order (and so do we):
1. `noticetype`;
2. `recipient`, `noticesummary`, `noticeno`, `locationname`;
3. `dateissuedtype`, `dateissuedfrom`, `dateissuedto`;
4. `localauthority`, `industry`, `country`, `mainactivity`, `multiplesites`, `fatality`, `region`;
5. `page`, `includeTotal`.

| Param | Values |
|---|---|
| `noticetype` | `all`, `improvement`, `prohibition` |
| `dateissuedtype` | _(source)_ `between`, and as far as the code shows the same `=`/`lt`/`gt` set as the cases; the dates are `YYYY-MM-DD` (the app splits on `-`) |

**The response:** `{"totalRows": N, "noticeData": [ {noticeNo, …17 fields} ]}`. `noticeIssuedDate` is often null; `offenceDate` is set.

**The order:** newest `offenceDate` first. About 15 notices a day (10 pages a week) in late 2026. `totalRows` was 30,006 on 2026-12-02.

**Speed:** about 11 s per list page from home, against about 0.1 s for the cases list. The app calls `WarmUp/` before its first search; whether a cold database explains the 11 s is untested.

### `GET /GetNoticeById/<noticeNo>`, `/GetBreachesByNoticeNo/<noticeNo>`

These are a notice's detail (23 fields) and its breaches. Tested.

### `GET /GetRecipientById/<id>` _(source)_

A notice recipient's detail. We don't call it.

### Lookups _(source)_

`GetIndustrySectors`, `GetCountries`, `GetRegions`; also `WarmUp/`.

## Access

**`robots.txt`:**
- it disallows the app's record pages: `/case-results/`, `/breach-results/`, `/details/`, `/defendant-details/`;
- it doesn't mention `/api/`, the front page or its scripts;
- it names ClaudeBot.

**Blocking:**
- Azure Front Door refuses the prod VPS (`.claude/reviews/2026-12-02-hse-vps-review.md`).
- A home UK connection is served, with requests answered from London.
- A block or challenge comes back as 403, 429 or an HTML 200. Treat all three as "stop".

**Our clients:**
- `lib/ehs_enforcement/scraping/hse/api.ex`, the app's scraper;
- `tools/hse-pull`, the raw pull from Jason's PC: 3 s pacing, a cap per run, and a stop at the first block. The app loads its store with `Scraping.Hse.RawLoader`, which needs no HTTP: `GetCaseById` and `GetNoticeById` carry every field the search rows give (a case's `dateOffenceStarted` is the row's `offenceDate`; a notice's `noticeIssuedDate` is taken as its `offenceDate`).
