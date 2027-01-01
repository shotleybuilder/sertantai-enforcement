---
session: Enforcement Date Provenance
type: bugfix
status: active
opened: 2026-11-30
resumed: 2027-01-01
version: "0.5"
plan: ~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md   # approved 2027-01-01
depends_on: [2026-11-30-admin-split-releases-ui]
---

# Session: Enforcement Date Provenance (ACTIVE)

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

- ⬜ Build: `NrwArticleParser` uses `CourtDate` first, with an explicit `hearing_date_basis`; tests on fixture text
- ⬜ Build: `DateBackfill.audit_nrw_hearing/2` and `--audit-nrw` on `mix ehs.backfill_dates`; tests with fake fetchers
- ⬜ Run: the dry-run audit of the 88 (a live NRW fetch: **Jason's go**); review the report with Jason
- ⬜ Run: `--apply` the corrections (**dev DB write: Jason's go**)
- ⬜ ORR: Jason gives the 2 PDFs' sentencing dates; `:correct_dates` and `:unarchive` the 3 (**dev DB write: Jason's go**)
- ⬜ MCA Bailey: one source search; restore it (Jason's go) or record why it stays archived
- ⬜ Verify: all checks; a release draft's validity check in dev
- ⬜ Close: `/sertantai:session-close`, with the prod data step parked for the next deploy

## Findings

| # | Severity | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Result |
|---|---|---|---|---|---|
