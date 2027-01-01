---
session: Enforcement Date Provenance
type: bugfix
status: closed
opened: 2026-11-30
resumed: 2027-01-01
closed: 2027-01-01
version: "0.5"
plan: .claude/plans/enforcement-date-provenance.md   # approved 2027-01-01
depends_on: [2026-11-30-admin-split-releases-ui]
outcome: success
summary: >
  The NRW reader now reads the court date first across the whole article (weekdays included), treats
  NRW's redirect to its listing as a removed article, and labels any publication-date fallback. An audit
  of the 88 stored NRW hearing dates found 60 confirmed, no publication-date fallbacks, and one clear
  error, corrected in dev; two ORR Berkhampstead rows were restored with 2015-04-24, and Balfour Beatty
  and MCA Bailey stay archived with the reasons recorded.
decisions:
  - what: apply only the one clear NRW correction (nrw_20240106_541206cb to 2025-01-06)
    why: the other 4 proposed corrections were a POCA round-up, a likely incident date and 2 with no visible court date
    result: one correct_dates event; the 4 stay as they are
  - what: date the Berkhampstead rows by ORR's press release (2015-04-24)
    why: the PDF and the release give no sentencing day; the 6c rule takes the publication date
    result: both rows and their offenders restored in dev
  - what: leave orr_2015_balfour_beatty_rail_ltd archived
    why: the Pouparts PDF is BAM Nuttall's prosecution; Balfour Beatty was the subcontractor
    result: a BAM Nuttall row is Jason's call
  - what: the validity check read-only, not a dev draft
    why: a draft bundles every change since the last release into workbench
    result: 0 failures on the 3 cases and 3 offenders
lessons:
  - NRW answers a removed article with a 302 to its news listing; following it reads the listing's newest date as the article's
  - a multi-case article's per-offender text window can cut off the court sentence; fall back to the whole article
  - unarchiving a case refuses while its offender is archived (the orphan tidy-up archives them)
  - "mix run -e … file does not run the file: put the setup inside the script"
artifacts:
  - lib/ehs_enforcement/scraping/nrw/nrw_article_parser.ex
  - lib/ehs_enforcement/scraping/nrw/nrw_news_scraper.ex
  - lib/ehs_enforcement/scraping/date_backfill.ex
  - lib/ehs_enforcement/scraping/shared/court_date.ex
  - lib/mix/tasks/ehs.backfill_dates.ex
  - test/ehs_enforcement/scraping/nrw/nrw_article_parser_test.exs
  - test/ehs_enforcement/scraping/date_backfill_nrw_audit_test.exs
enables:
  - 2027-01-01-date-provenance-prod-data
---

# Session: Enforcement Date Provenance (CLOSED)

## Problem

Two leftovers from step 6c's date backfill (`2026-11-30-admin-split-releases-ui`, findings 9, 12 and 13):

1. **NRW "hearing" dates that may be publication dates.** `NrwArticleParser`'s regex path sets `hearing_date = extract_hearing_date(text) || article.publication_date`. Some of the 88 NRW cases dated by the `hearing` rule may carry the article's publication date rather than the court date, and today they can't be told apart. The backfill's own NRW rules label publication dates (`nrw-…-published`); the scraper's fallback doesn't.
2. **4 archived real gaps.** These were archived (soft, `:unarchive` restores them) so the first full release could go:
   - 3 ORR 2015 prosecutions: London & Birmingham Railway, JSS Rail/Sisk and Balfour Beatty. Their PDFs (`berkhampstead-station-prosecution.pdf`, `pouparts-bridge-website-form.pdf`) return 403 to automated fetches. Jason can open them in a browser;
   - MCA Trevor Bailey (2021): the report has no date for him anywhere.

## Draft todo

- ⬜ NRW: re-read the articles behind the 88 `hearing`-dated NRW cases with `CourtDate.from_text`, and list those whose stored date equals the article's publication date with no court date in the text. Decide with Jason how to label or correct them, and stop the regex parser's silent fallback
- ⬜ ORR: Jason reads the 2 PDFs and gives the sentencing dates; `:correct_dates`, then `:unarchive` the 3. **Dev DB write: Jason's go**
- ⬜ MCA Bailey: look for another source (a court listing or a news item), or leave it archived with the reason recorded
- ⬜ Verify: a release's validity check passes with the restored rows

## Resumed 2027-01-01

Plan approved 2027-01-01 (`plan:` above). Jason's choices: a live NRW fetch for the audit (read-only, rate-limited, on his go); no new column (the parser marks the basis; corrections via `:correct_dates` and the CSV).

**Scope:** `NrwArticleParser` (CourtDate first, explicit `hearing_date_basis`), `DateBackfill.audit_nrw_hearing/2`, `mix ehs.backfill_dates --audit-nrw`; the ORR 3 and MCA Bailey. Admin image only; no migration, no `/api` change; the prod data step goes in the next batched deploy.

**Pass rule:** see the plan (7 lines). **The stop:** >20 `corrected`, or a correction over a year from the stored date; a fetch refused; the validity check failing on other rows.

## Todos

- ✅ Build (dc20006b): `NrwArticleParser` uses `CourtDate` first, with an explicit `hearing_date_basis`; tests on fixture text
- ✅ Build (dc20006b): `DateBackfill.audit_nrw_hearing/2` and `--audit-nrw` on `mix ehs.backfill_dates`; tests with fake fetchers
- ✅ Run (3 dry runs 2027-01-01 on Jason's go; Findings 4–8): the dry-run audit of the 88 (a live NRW fetch: **Jason's go**); review the report with Jason
- ✅ Run: `--apply` the corrections (**dev DB write: Jason's go**). Jason, 2027-01-01: only the clear one. `nrw_20240106_541206cb` 2024-01-06 → 2025-01-06 (Updated: 1; errors: 0; a `correct_dates` event at 19:53). The other 4 stay as they are (Finding 8)
- ✅ ORR (2027-01-01; Jason: "Get the dates", then "Approved"): the PDFs were fetched (200 now) and read (Findings 10, 11). Berkhampstead's 2 rows: their offenders (archived 2026-12-26, one case each) and the cases unarchived, and both dated 2015-04-24 (the press release's date; no court date given) through `:correct_dates` (one event each). Balfour Beatty stays archived: it's BAM Nuttall's prosecution (Finding 11)
- ✅ MCA Bailey: one source search (2027-01-01). It found only the MCA's own Prosecutions Report 2021 (gov.uk, published 10 December 2021), the row's source, which gives no hearing date; no court listing or news item. It stays archived as a real gap at source (Finding 3)
- ✅ Verify: all checks (above); the release validity check (`Releases.Checks.Validity.scan/3` on the rows frozen as a draft freezes them, read-only): the 3 changed cases and their 3 offenders, 0 failures, `:pass`. No dev draft made: it would bundle every change since the last release (a `workbench` write)
- ✅ Close: `/sertantai:session-close`, with the prod data step parked for the next deploy (`2027-01-01-date-provenance-prod-data`)

**Checks, 2027-01-01 (after b82b48c7; dialyzer again after 65b61631):** admin 1,704 passed; tenant 225 passed; dialyzer passed; sobelow and the deps audit clean. Credo, format, compile and codegen passed in each commit's hook.

## Findings

| # | Severity | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Major | `NrwArticleParser` multi-case path | A multi-case article gives each offender only the 500 characters after its name, so the court sentence before it was cut off, and the real Crosskeys fixture got its publication date (2024-10-02, not 2024-09-03) even with `CourtDate` first | Take | dc20006b: the whole article's court date before the publication date |
| 3 | Fact | MCA `mca_2021_trevor_bailey_00000000` | No source gives a hearing date: the report says only "pleaded guilty … at Truro Magistrates Court". The report's publication date (10 December 2021) would be a guess, not a court date | Stays archived (soft; `:unarchive` if a date turns up) | — |
| 4 | Major | the NRW audit's dry run | 88 checked, nothing written: 19 confirmed, 7 corrected, 0 publication-date, 62 gaps (no court date found, and the stored date isn't the publication date read). 57 of the 62 read a publication date of 2026-12-18, which is not plausible for articles stored as 2018–2025, so the live pages' date is misread now (a site-wide date?) and the "publication date" class can't be judged. The 7 corrections include a round-up article ("three major prosecutions") that gives one date to every defendant, a shift of over a year (`nrw_20240509_e90df8d3`: 2024-05-09 → 2023-01-19), and two where the court date (2026-09-24) is nearly a year after the stored date. **The stop** (a correction over a year) | Jason | report `~/Desktop/nrw_hearing_audit.csv` |
| 5 | Major | `NrwNewsScraper.fetch_and_parse_article` | NRW now answers a removed article with a 302 to its news listing, not a 404. Followed, the listing parsed as the article, with its newest item's date (18 Dec 2026) as the publication date, and the Wayback fallback never ran: the cause of Finding 4's 57 | Take (Jason: fix the reader, re-run) | 9d3a3cef |
| 6 | Major | the NRW audit | A round-up article gives one court date to several cases with different dates | Take | 9d3a3cef: those stay gaps, for a person |
| 7 | Major | `Shared.CourtDate` | "On Tuesday 24 May at Mold Magistrates Court … pleaded guilty": a weekday before the day wasn't read, so the older patterns took an interview date (21 November 2021) | Take | b82b48c7 |
| 8 | Fact | the NRW audit, 3rd dry run | 88 checked: **60 confirmed**; **0 publication dates** (no gap row's stored date equals its article's publication date); 17 stored dates that the text doesn't give and that aren't the publication date either (AI-read dates); 5 round-up; 1 with no publication date; 5 corrected. Read by hand: only `nrw_20240106_541206cb` is clear ("sentenced on Monday 6 January", published 15 Jan 2025, so 2025-01-06, not 2024-01-06). The POCA application (several defendants), Monmouthshire (2023-01-19 looks like an incident date) and the 2 Carmarthen rows (no court date visible) are unclear | Jason | report `~/Desktop/nrw_hearing_audit.csv` |
| 9 | Minor | `NrwArticleParser.court_date/2` spec | `%{publication_date: …}` allowed no other keys, so dialyzer found every `ScrapedArticle` call would fail (exit 2) | Take | 65b61631 |
| 10 | Fact | ORR Berkhampstead PDF (the 2 London & Birmingham / JSS Rail rows) | On 2027-01-01 a plain fetch gave 200 (it was 403 on 2026-11-30). The PDF has one page: offence 13 June 2012, guilty pleas, "Sentenced", no date. ORR's press release (24 April 2015, ORR's own redirect to its National Archives copy) reports "the sentencing hearing at St Albans Crown Court" with no day. So the 6c rule applies: a prosecution with no court date takes the publication date, 2015-04-24 | Jason | — |
| 11 | Major | ORR `orr_2015_balfour_beatty_rail_ltd_00000000` | The Pouparts PDF is BAM Nuttall's prosecution (fined £140,000, costs £42,700, Southwark Crown Court, 30 September 2014). Balfour Beatty was only the lifting subcontractor and wasn't prosecuted. The row has the wrong defendant, and no fine. BAM Nuttall's Pouparts case isn't in the DB | Stays archived (not a Balfour Beatty prosecution); a BAM Nuttall row is Jason's call | — |
| 12 | Fact | ORR Berkhampstead offenders | Both were archived on 2026-12-26 (the orphan-offender tidy-up after their only case was archived), so `:unarchive` on the case refused until the offender was restored | Restored with the cases (Jason's go for the restore) | — |
| 13 | Parked | prod `workbench` | The 3 dev row changes (the NRW correction, the 2 ORR restores) aren't in prod | Parked: next batched deploy (Jason) | pending `2027-01-01-date-provenance-prod-data` |
| 14 | Parked | the 4 unclear NRW corrections (Finding 8) | `nrw_20220701_84e51b06`, `nrw_20240509_e90df8d3`, `nrw_20251014_0840d69c`, `nrw_20251014_7c7d2797` keep their stored dates | Parked: Jason, if a source turns up; `--audit-nrw` re-runs them | — |
| 15 | Parked | ORR Pouparts | BAM Nuttall's Pouparts prosecution (30 Sep 2014) isn't in the DB | Parked: Jason's call whether to add it | — |
| 2 | Minor | `mix ehs.backfill_dates` | `app.start` in dev booted Oban with its queues and cron, so the task's node could run jobs or take cron leadership against the dev DB while it read and fetched | Take | dc20006b: the task starts Oban with `testing: :manual` |

## Agent use

| Date | Agent | Model | Task | Tokens | Result |
|---|---|---|---|---|---|
| 2027-01-01 | — | — | No agents used | — | — |

## Outcome

**Pass rule:**
1. PASS: the parser tests (3) and the CourtDate weekday tests (2) fail on the old code and pass on the new.
2. PASS: the audit test covers confirmed, corrected, published and gap (plus archived and round-up).
3. PASS: the 3rd dry run puts each of the 88 in one class (60 confirmed, 17 gaps, 5 round-up, 1 no date, 5 corrected, 0 published), reviewed with Jason.
4. PASS: `--apply` of the one correction Jason chose: one `correct_dates` event, Updated 1, no other row changed.
5. PASS, amended with Jason: 2 of the ORR 3 dated and unarchived; Balfour Beatty explained and archived (Finding 11). Bailey explained (Finding 3).
6. PASS, amended: the validity check ran read-only on the frozen rows (0 failures), not from a dev draft, which would have written every pending change to `workbench`.
7. PASS: admin 1,704 and tenant 225 tests, dialyzer, sobelow, deps audit; credo, format, compile and codegen in each commit's hook. The pre-push hook re-runs them.

**Docs:** none of the profile's docs changed: the new task option is in its `mix help` text and the changelog, and no route, contract or help page moved.

**Changelog:** Fixed (the NRW court date, the removed-article redirect, the 3 corrected rows) and Added (`--audit-nrw`, for operators) under Unreleased. The v0.5 row is ✅.

**Knowledge:** none.

**Parked:** Findings 13–15; Finding 13 is the pending stub `2027-01-01-date-provenance-prod-data`.
