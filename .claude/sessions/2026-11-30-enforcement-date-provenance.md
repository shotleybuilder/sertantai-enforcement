---
session: Enforcement Date Provenance
type: bugfix
status: pending
opened: 2026-11-30
version: "0.4"
depends_on: [2026-11-30-admin-split-releases-ui]
---

# Session: Enforcement Date Provenance (PENDING)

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
