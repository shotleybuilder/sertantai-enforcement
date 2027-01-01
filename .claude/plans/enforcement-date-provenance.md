# Plan: Enforcement Date Provenance (resume)

**Type:** `bugfix`. **Slug:** `2026-11-30-enforcement-date-provenance` (the pending stub, resumed). **Version:** `"0.5"`, moved from 0.4. It fills the v0.5 row "Enforcement date provenance".

**Aim:** find out which of the 88 NRW "hearing" dates are really publication dates, and correct them; stop the NRW regex parser's silent fallback; and restore or explain the 4 archived gaps.

## Context

- **Where this comes from:** step 6c's date backfill (`2026-11-30-admin-split-releases-ui`, findings 9, 12 and 13).
- **The 88 rows are known.** They are the NRW rows with `source = hearing` in `~/Desktop/backfill_dates_applied.csv`. Each one's `regulator_id` embeds the same date as its hearing date.
- **No article text is stored.** `cases` has `url` but no body, so checking a row means fetching its article again.
  - **Jason, today:** a live fetch, read-only and rate-limited, run on his go.
  - **Jason, today:** no new column. When there is no court date, the publication date is marked in the parser's output and logged. Row corrections are recorded by `:correct_dates` (AshEvents) and the report CSV.
- **The cause** is `NrwArticleParser.parse_case_from_text/3` (`lib/ehs_enforcement/scraping/nrw/nrw_article_parser.ex:239`): `extract_hearing_date(text) || article.publication_date`. It never uses `Shared.CourtDate`.
  - The AI path (`nrw_ai_article_parser.ex:229`) already falls back to `CourtDate.from_text(content, publication_date, today: true)`.
  - The regulator_id uses `hearing_date || article_date` (`nrw_case_processor.ex:194`). A new row with no court date therefore keeps the same id, so dropping the fallback mints no duplicates.
- **What I can reuse:**
  - `DateBackfill`'s `live_fetchers/0`, `nrw_live_or_archived/1` (the Wayback fallback, a pause before each fetch) and `report_csv`;
  - `mix ehs.backfill_dates` (dry run by default, `--apply`);
  - `CourtDate.from_text/3`;
  - the fixtures in `test/fixtures/nrw/`.
- **Preflight:** mix and npm are clean. There are no `devkit-drift` briefs. The only other open session is the pending HSE temporary register stub.

## Scope

**In:**
- `NrwArticleParser`: read the court date with `CourtDate.from_text` first, then `extract_hearing_date`. When neither finds one, use the publication date, but explicitly: a new `ParsedCase` field, `hearing_date_basis: :court | :published`, and an info log line.
- `NrwCaseProcessor` keeps setting both dates. Ids don't change.
- `DateBackfill.audit_nrw_hearing/2`: a new function. It takes ids and fetchers, reads the cases through Ash (with the actor), fetches each article and classifies the row:
  - `confirmed`: the court date equals the stored date;
  - `corrected`: the court date differs (this becomes a `Fix` for `:correct_dates`);
  - `published`: no court date, and the stored date equals the publication date. The row stays as it is, and the report says so;
  - `gap`: the fetch failed.
- `mix ehs.backfill_dates` gains `--audit-nrw IDS_FILE`. It is a dry run unless `--apply` is given.
- ORR: Jason gives the 2 sentencing dates. Then `:correct_dates` and `:unarchive` the 3 rows.
- MCA Bailey: look for one public source (a court listing or a news item). If there is none, the row stays archived and the reason is recorded.
- Tests: the parser (real fixture text, one case with no court date, one with a court date) and the audit's classification (fake fetchers, as `date_backfill_test.exs` does).

**Out:**
- a schema change or migration;
- any `/api` shape change;
- a re-scrape or a change to `regulator_id`;
- the AI parser;
- the prod data run. It goes into the next batched deploy as a data step (the same audit, run through a release eval in the admin container, on Jason's go).

**Image role:** admin only (scrapers, mix task). **Cross-service:** none.

## Pass rule

1. The new parser tests fail on the old code and pass on the new.
2. The audit test covers all 4 classes.
3. The dry-run audit of the 88 has a report with each row in exactly one class, reviewed with Jason.
4. After `--apply` (Jason's go): one `correct_dates` event for each `corrected` row, and no other row changes.
5. The ORR 3 are dated and unarchived. Bailey is restored or explained in Outcome.
6. A release draft's validity check passes with the restored rows (dev, run from `/admin/releases`, draft only).
7. Every Check in the profile passes (admin and tenant tests, credo, format, codegen, dialyzer, sobelow, deps audit).

**The stop:**
- more than 20 `corrected` rows, or any `corrected` date more than a year from the stored date;
- any fetch refused by the auto-mode check (I report it and don't work around it);
- a court date earlier than the date in the id by more than a year;
- the validity check failing on something other than these rows.

## Todos

- ⬜ Build: `NrwArticleParser` uses `CourtDate` first, with an explicit `hearing_date_basis`; tests on fixture text
- ⬜ Build: `DateBackfill.audit_nrw_hearing/2` and `--audit-nrw` on `mix ehs.backfill_dates`; tests with fake fetchers
- ⬜ Run: the dry-run audit of the 88 (a live NRW fetch: **Jason's go**); review the report with Jason
- ⬜ Run: `--apply` the corrections (**dev DB write: Jason's go**)
- ⬜ ORR: Jason gives the 2 PDFs' sentencing dates; `:correct_dates` and `:unarchive` the 3 (**dev DB write: Jason's go**)
- ⬜ MCA Bailey: one source search; restore it (Jason's go) or record why it stays archived
- ⬜ Verify: all checks; a release draft's validity check in dev
- ⬜ Close: `/sertantai:session-close`, with the prod data step parked for the next deploy

## Agents

`sertantai:summariser` for the test and check output and for the 88-row report. No Fable agents.

## Runs that write (each Jason's go)

- the live NRW fetch (read-only, but a regulator site);
- `--apply` to the dev DB;
- ORR `:correct_dates` and `:unarchive`;
- the Bailey restore, if a source turns up;
- creating the release draft in dev (a `workbench` write; it is not published);
- the push to GitHub.

## Time box

3 hours.

## Verification

- `mix test test/ehs_enforcement/scraping/` and then the full suites in both roles;
- the audit CSV reviewed with Jason;
- the dev DB, read-only afterwards: the 88 classified as the report says, the ORR 3 live with dates;
- the release validity check in dev.
