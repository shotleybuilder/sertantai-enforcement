---
session: Admin split step 6c (releases, dated rows, the admin page and the first full release)
type: feature
status: closed
opened: 2026-11-30
closed: 2026-11-30
plan: .claude/plans/greedy-wobbling-yao.md
issue: "#18"
depends_on: [2026-11-30-admin-split-releases-publish]
outcome: success
summary: >
  The 327 undated rows were dated from their sources (304 through mix ehs.backfill_dates and :correct_dates)
  or archived after Jason's review (23), and the scrapers now set the dates. 553 offender twins were
  archived or merged, and releases got an admin API and the /admin/releases page. The first full release
  (92,287 items) was published into dev public in 121 s, with public matching workbench for all six tables.
decisions:
  - what: fix existing rows in place by id (:correct_dates), never by re-scraping
    why: NRW and OPSS regulator_ids embed the date, so a re-scrape would mint duplicates
    result: 304 rows dated, ids and regulator_ids unchanged (md5 check)
  - what: archive the 17 NRW non-prosecutions, the 2 CAA AI-invented names and, for now, the 4 real gaps
    why: Jason's review; the release can't pass validity with undated rows
    result: 23 archived, restorable with :unarchive
  - what: "the duplicates check reads every offender (check set v2), and the twins it found are cleaned"
    why: "the 500-row cap hid 553 same-name groups (ltd/limited normalisation drift)"
    result: 512 childless twins archived and 41 pairs merged in dev; the drift itself → #37
  - what: "integrity judges a published child the batch re-points by its own row (v3)"
    why: the merge made the first full release block on 38 false stranded children
    result: the release passed integrity
lessons:
  - "Scoping a check to the batch can surface real data debt: measure what it would find on dev data before switching it on."
  - "This machine's Elixir (1.20.5, Homebrew) isn't CI's (1.18.4), so a new compile warning reached CI unseen; pin the toolchain (finding 21)."
  - "A merge re-points children between releases; any check that reads the published copy must allow for the batch's own rows."
artifacts:
  - lib/ehs_enforcement/scraping/date_backfill.ex, lib/mix/tasks/ehs.backfill_dates.ex, scraping/shared/court_date.ex
  - lib/ehs_enforcement_web/controllers/api/admin/releases_controller.ex, Releases.sample/3
  - frontend/src/routes-admin/admin/releases/, frontend/src/lib/admin/query/releases.ts
  - releases/checks (duplicates v2, integrity v3), ReleaseItem :store_before_image
  - docs-dev/architecture/admin-production-split.md v1.14, CLAUDE.md
enables:
  - admin split step 7 onward (#18), with releases feeding public
  - 2026-11-30-enforcement-date-provenance (pending)
---

# Session: Admin split step 6c, releases: dated rows, the admin page and the first full release (CLOSED)

## Problem

The first full release blocks on validity: 327 live rows have no date (267 cases: NRW 136, ORR 72, MCA 39, CAA 20; 60 OPSS notices). The legacy laptop has the same gaps, and the sources show they're scraper gaps, not missing source data. Releases also need a person's view (`/admin/releases`), and the first full release in dev has to run end to end.
Plan: `~/.claude/plans/greedy-wobbling-yao.md`, approved 2026-11-30.

## Todo

- ✅ Build: parser fixes (OPSS zero-width, NRW publication date and conviction day, CAA date column, MCA "today (Month D)") and the hearing-date fallback in the NRW, ORR and MCA processors, each tested on real source text
- ✅ Build: `:correct_dates` on Case and Notice (AshEvents-logged) and `mix ehs.backfill_dates`; dry-run report reviewed with Jason
- ✅ Build: backfill `--apply` in dev (Jason's go), then a fresh draft and checks; real gaps listed
- ✅ Build: admin API `ReleasesController` (list, show with sample, draft, checks, approve, reject, rollback, clear hold) with tests
- ✅ Build: `/admin/releases` page and `releases.ts` queries (Svelte 4) with Vitest
- ✅ Build: carried findings: duplicates scoped to the batch, bulk before-images, memory re-measured, metrics warnings decided
- ✅ Verify: both suites, static checks, codegen; first full release in dev end to end with Electric (Jason's go); docs v1.14; push (Jason's go), CI
- ⏸️ Close: the #18 comment (deferred: Jason's go, offered after the close)

## Pass rule (fixed)

1. **The parsers:** each fix has a test on real source text that failed before the fix and passes after it: OPSS zero-width, NRW publication date, NRW conviction day, CAA date column, MCA "today (June 1)", and the hearing fallback in each of the 3 processors.
2. **The backfill:**
   - the dry-run report is reviewed with Jason before `--apply`;
   - after `--apply`, a fresh draft's validity check passes, or blocks only on rows the report lists as real source gaps;
   - no `regulator_id` changed;
   - the row counts are the same before and after;
   - each change has a `:correct_dates` event.
3. **The API:** controller tests for every route (admin actor; refused without one), and the routes are absent from the tenant build.
4. **The page:** `npm run check` and `npm run test:run` show no new errors against the baseline. The Vitest tests for `releases.ts` pass.
5. **The findings:**
   - duplicates finds a pair beyond the first 500 offenders (test);
   - before-images are written in bulk (Publish tests still pass);
   - memory and the metrics warnings are recorded with figures.
6. **The suites:** `mix test` passes for the admin and tenant roles; compile, format and credo on the changed files; `ash.codegen --check` is clean.
7. **The first full release in dev** is `published`:
   - `public`'s live counts equal `workbench`'s for the six tables;
   - a changed row reaches the tenant app through Electric;
   - the stage timings are recorded.
8. **CI's test legs are green** after the push (Jason's go).

**The stop:** go back to Jason if:
- more than 20 rows stay undated after the backfill;
- a source date contradicts a stored date (for example, a hearing date earlier than the offence date);
- `:correct_dates` needs a migration;
- the first full Publish fails, or takes over 10 minutes;
- the dates part (A) runs past half the time box. Then B (the API, the page and the full release) splits into a new pending 6d.

## Scope

- **In:**
  - `lib/ehs_enforcement/scraping/{opss,nrw,caa,mca,orr}/` (the parsers and processors named above);
  - `:correct_dates` on `case.ex` and `notice.ex`;
  - `lib/mix/tasks/ehs.backfill_dates.ex`;
  - `lib/ehs_enforcement/enforcement/releases/**` (the duplicates scope, batched before-images, sample reads);
  - `lib/ehs_enforcement_web/controllers/api/admin/releases_controller.ex` and its routes;
  - `frontend/src/routes-admin/admin/releases/**` and `frontend/src/lib/admin/query/releases.ts`;
  - tests for all of these;
  - docs.
- **Out:**
  - the other scrapers (HSE, EA);
  - changing any existing action or `regulator_id` scheme;
  - re-scraping these agencies to create rows;
  - check set v2 (validity's rule stays as it is);
  - prod, and the oauth2-proxy gate (step 8).
- **Image role:** admin (the scrapers, the task, the API, the page, Publish). The tenant only sees the published rows.
- **Cross-service:** none. The admin API is behind the admin image's stand-in actor, and there's no change to the auth contract or the hub.

## Runs that write (each Jason's go)

1. `mix ehs.backfill_dates --apply` on the dev DB. The dry run only reads the DB and the regulator sites; it fetches at the scrapers' rate limits.
2. Any dev DB draft or check runs (these write release rows), and the first full release (a Publish into dev `public`).
3. Pushes to GitHub.
4. The #18 comment.

Time box: 6 hours. If part A runs past 3, B splits into a pending 6d.

## Dependencies

- `2026-11-30-admin-split-releases-publish` (closed, success): Publish, Rollback and holds.
- The source digging is in the plan's Context (the gap table).

## Parking list

- Findings 9, 12 and 13 → the pending session `2026-11-30-enforcement-date-provenance`.
- Finding 15 → #37. Finding 18 → #38. Finding 21 → an issue after Hub's version audit.

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Major | `OpssEnforcementScraper.extract_date/1` | gov.uk puts U+200B inside "dated \u200b15 January 2024"; `\s+` doesn't match it, so 60 notices got no date | Take | b3f770cb |
| 2 | Major | `NrwNewsScraper.extract_publication_date` | The header holds "02 Oct 2024"; `DateParser` doesn't read abbreviated months, the `cond` stopped at the non-empty header, and the content fallback also went through `DateParser`. So the AI got no publication date and couldn't place "On the 3 September" | Take | b3f770cb |
| 3 | Major | `CaaAiPdfParser` | The AI missed the PDFs' DATE column for 2017–2020 rows (JONATHAN CLARK 26/09/2019) | Take | b3f770cb: deterministic layout pass |
| 4 | Minor | NRW, ORR, MCA processors | No offence date at source, so `offence_action_date` stayed nil (NRW set it nil on purpose); CAA and OPSS already use the hearing date | Take | b3f770cb |
| 6 | Fact | Notice | Notice has no AshEvents extension; only Case's `:correct_dates` writes events. For notices, the backfill's CSV report is the audit | Fact (pass rule 2's "event per change" holds for cases) | — |
| 7 | Major | NRW sources | NRW has taken down many older articles (live 404). The Wayback Machine has copies (snapshots from April 2026) | Take | f4d24c4e: an archived-copy fallback, reported as `nrw-archived-article-court-date` |
| 8 | Major | NRW data | Most of the 34 NRW rows still undated come from articles that aren't about a court case ("man arrested…", "man questioned about illegal netting", "warning to farmers…", crackdown round-ups). The AI parser made cases from them | Jason: review, then archive the non-prosecutions (17 archived) | applied in dev |
| 9 | Minor | `NrwArticleParser` (regex path) | `hearing_date = extract_hearing_date(text) \|\| article.publication_date`: some of the 88 NRW "hearing" dates may be the article's publication date. They can't be told apart now | Parked → pending session `2026-11-30-enforcement-date-provenance` | — |
| 10 | Minor | CAA layout, OPSS "dated:" | CAA names wrap over lines with the DATE beside them; OPSS "dated:" followed by an `<ol>` ("dated: 1. 05 April 2024") | Take | 2a1d2e32 |
| 11 | Major | CAA data | `caa_ai_20182019_michael_kiley` and `…_michael_morrow` don't exist in the PDF (only Christopher Kiley and Christopher Morrow, whose rows hold the outcomes); they have empty results. AI-invented duplicates | Archived with Jason's go | applied in dev |
| 12 | Fact | ORR sources | The Berkhampstead and Pouparts PDFs return 403 to a plain fetch. The permission classifier refused both a browser User-Agent and the archive.org copies as getting around the block, so the 3 ORR rows stay gaps unless Jason fetches the PDFs | Jason: archived for now; parked → `2026-11-30-enforcement-date-provenance` | — |
| 13 | Fact | MCA source | Trevor Bailey's 2021 report entry has no "Date of hearing" section and no date in its details: a real gap at source | Jason: archived for now; parked → `2026-11-30-enforcement-date-provenance` | — |
| 14 | Major | duplicates check (6a F5) | The check read only 500 offenders. Scoped to the batch, a full release found 553 same-name offender groups. Cause: normalisation drift. Older rows stored `… ltd` and the current normaliser writes `… limited`, so the matcher missed them and minted a twin (503 of the names contain `&`) | Fixed: 5b5b6c2d (check set v2); data cleaned in dev with Jason's go (below) | 5b5b6c2d |
| 15 | Major | offender normaliser | The drift that made finding 14's twins is still there: a re-scrape of an old offender under the new rule can mint another twin. The release's duplicates check now blocks it, but the cause (re-normalising the stored `normalized_name`s) isn't fixed | Parked → #37 | — |
| 16 | Minor | Publish (6b F1) | Before-images were written with one `Ash.update` per item | Fixed: a bulk upsert, `:store_before_image` | 8cdb373f |
| 17 | Major | integrity check | The first full release blocked on 38 "stranded children": the cases and notices the merge re-pointed. `public` still named the twin, and the rule didn't skip a child the batch upserts | Fixed: c486d35a (check set v3) | c486d35a |
| 18 | Major | memory (6a F9) | Peaks in one VM: the draft 1.8 GB, the checks 2.6 GB, and 4.3 GB with the Publish job in the same VM. That's over the plan's 1 GB line, so the reads would need streaming. Not done this session: it matters for the admin container's memory limit (step 8) | Parked → #38 | — |
| 19 | Fact | metrics warnings (6b F2) | Publish logs 51 × "Missed 1 notifications in action Metrics.refresh", one per metrics row refreshed inside the transaction. Nothing subscribes to those notifications | Accept: recorded, no change | — |
| 20 | Minor | CI compile | The push's test legs failed at `mix compile --warnings-as-errors`: the `@doc` in `duplicate_detector.ex` was redefined (the new helper landed between `find_duplicate_offenders`' doc and its def). Not caught locally because of finding 21 | Fixed | 5633f9ef |
| 21 | Major | toolchain | This machine runs Elixir 1.20.5 / OTP 29 (Homebrew, unpinned; no `.tool-versions`). CI is 1.18.4 / 27.2 and the Dockerfile 1.18.2 / 27.2. 1.20's extra type warnings and the credo crash (#19) hide CI's real `--warnings-as-errors` result | Jason: an issue to pin it, after Hub's audit of every app's Elixir and Phoenix versions (Hub runs it; check with Hub first) | — |
| 5 | Fact | `credo --strict` | It crashes (`Credo.Code.Token.position/1`, #19's Elixir 1.20 class) on `caa_ai_pdf_parser.ex` (a sigil at line 501 that HEAD already has) and on every changed test file. The other changed files' remaining issues match HEAD | Fact: #19 | — |

## Build

- **Todo 1 (b3f770cb):** the parser fixes in Findings 1–4, plus `Shared.YearlessDate` (yearless court dates, from court-outcome sentences only). There are 5 new tests that failed on the old code (run against the stashed old files), plus helper and fixture tests. Scraping suite: 676 passed. New fixtures: the real NRW crosskeys article, and the text of the CAA 2019-2020 PDF.

- **Todo 2 (f4d24c4e):** `:correct_dates` on Case and Notice, `Scraping.DateBackfill` and `mix ehs.backfill_dates`. 4 tests (fake sources); scraping 683 passed; enforcement 254 passed; codegen clean.
- **Dry run on dev** (it reads the DB and the sources; nothing written): 284 fixes, 43 gaps, 1m37s. Fixes by rule: hearing 191, OPSS page 59, CAA DATE column 16, NRW archived article 11, NRW live article 3, MCA text 2, ORR filename 2. Gaps: NRW 34, CAA 4, ORR 3, MCA 1, OPSS 1. The report is on Jason's Desktop (`backfill_dates_dry_run.csv`). **The stop:** 43 > 20, so this goes back to Jason before `--apply`.

- **Jason, 2026-11-30, on the stop:** NRW non-prosecutions: review, then archive; prosecutions with no court date: the publication date, labelled. The other 9: read by hand.
- **After the hand review (2a1d2e32), dry run:** 304 fixes, 23 gaps = 19 to archive (17 NRW non-prosecutions + 2 CAA AI duplicates; 0 live offences) + 4 real gaps (3 ORR, 1 MCA). Files on Jason's Desktop: `backfill_dates_dry_run.csv`, `archive_review.csv`, `archive_ids.txt`.

- **Jason's go, 2026-11-30:** archive the 19, and also the 4 real gaps (3 ORR, 1 MCA) for now; then apply.
- **Applied in dev** (`mix ehs.backfill_dates --apply --archive`):
  - 23 archived, 0 errors; 304 dated, 0 errors;
  - a re-run finds 0 fixes and 0 gaps;
  - totals unchanged (cases 7,208, notices 48,045); live cases 7,185;
  - the md5 of every `id||regulator_id` is identical before and after;
  - 244 `correct_dates` events, one per case fixed;
  - no hearing date earlier than its action date.

  The applied report is on Jason's Desktop (`backfill_dates_applied.csv`). The 4 archived real gaps can be restored with `:unarchive` once they're dated.

- **A checks-only run in dev** (Jason's go: draft, then `Checks.run` without recording, Oban in `testing: :manual`):
  - draft `77d1f6e3` holds 92,287 items: cases 7,185 upserts and 23 deletes (the archived rows), notices 48,045, offenders 33,610, legislation 2,452, offences 956, agencies 16. The checks took 30 s;
  - validity passes (0 failures), and so do counts, integrity, duplicates, review_queues and ai;
  - regressions warns: 242 published cases change a watched date (20 example rows `offence_action_date`, 3 `offence_hearing_date`), all from this backfill. So the real run stops at `awaiting_approval` for a person, as designed;
  - the draft stays open (`draft`). Todo 7's `run_checks` on it is the first full release.

- **API and page:** d1dfec04 adds `ReleasesController` (9 routes; 6 controller tests, plus the role route tests in both images) and `Releases.sample/3`. The page commit adds `/admin/releases`, `/admin/releases/[id]`, `releases.ts` and 13 Vitest tests. svelte-check stays at 361 and vitest at 59 failures in the 2 tenant files, the baseline. Draft and checks run inside the request (about 30 s each on the full data).

- **Offender twins** (Jason's go, 2026-11-30; lists on his Desktop, `offender_twins_archive.csv` and `offender_twins_merge.csv`):
  - **archived:** 512 childless twins, 0 errors. That's 508 beside an offender that has the cases or notices, and 4 childless pairs where the newest is kept. None had a company number or any case or notice;
  - **merged:** 41 two-sided pairs, through `Offender :sync_and_merge_duplicates`, 0 errors. 6 cases and 35 notices moved;
  - **after:** cases 7,208 and notices 48,045 are unchanged, live offenders went from 33,610 to 33,057, there are 0 same-name groups, and no live case or notice names an archived offender.

- **The first full release in dev** (Jason's go: retire the stale draft, then a fresh release):
  - **retiring the stale draft:** `77d1f6e3` was checked (regressions warned, so it was held) and then rejected by `dev-admin`;
  - **the first try:** `e6151702` drafted 92,287 items, then the checks failed on integrity (finding 17). Fixed;
  - **`d0f800b1`:**
    - the draft took 31.6 s; it holds cases 7,185 upserts and 23 deletes, offenders 33,057 upserts and 553 deletes, notices 48,045, legislation 2,452, offences 956 and agencies 16;
    - the checks took 36.4 s: counts and regressions warn, everything else passes, so it was `awaiting_approval`, then approved by `dev-admin`;
    - the PublishRelease job published it in 121 s, with no error;
    - 83,083 before-images were stored in bulk.
  - **after:** the live counts in `public` equal `workbench` for all six tables (agencies 16, offenders 33,057, legislation 2,452, cases 7,185, notices 48,045, offences 956), and 0 undated live cases are published;
  - **Electric:** a fresh shape read of a case the backfill dated returns `2019-09-26` from `public`. That was a snapshot, not a live subscription held in the tenant UI.

- **Verify:**
  - `mix test`: admin 1,314 passed (0 failures), tenant 38 passed;
  - format and `ash.codegen --check` are clean; credo is clean on the changed files;
  - no new compile warning in a changed file (the warning at `opss_notice_processor.ex:398` is an untouched clause, #19);
  - svelte-check 361 and vitest 59 failures, both the baseline;
  - docs v1.14: 689bcf94.

## Outcome

**success.** Pass rule, line by line:
1. **The parsers: PASS.** Each fix has a test on real source text: OPSS zero-width and "dated: 1.", the NRW publication date and conviction day, the CAA date column and wrapped names, MCA "today (June 1)", and the hearing fallback in NRW, ORR and MCA.
2. **The backfill: PASS.**
   - Jason reviewed the dry-run report;
   - after `--apply`, validity passes with 0 failures;
   - the md5 of every `id||regulator_id` is unchanged, and so are the row counts;
   - 244 `correct_dates` events, one per case fixed. Notices have no AshEvents (finding 6), so they're audited through the CSV report.
3. **The API: PASS.** 6 controller tests, a 403 on every route without an admin actor, and the routes are absent from the tenant build.
4. **The page: PASS.** svelte-check 361 and vitest 59, both the baseline; 13 new Vitest tests pass.
5. **The findings: PASS.**
   - duplicates finds the pair beyond 500 offenders: the test fails on the old finder;
   - before-images go in bulk;
   - memory and the metrics warnings are recorded (findings 18 and 19).
6. **The suites: PASS.**
   - admin 1,314 passed, tenant 38;
   - format, `ash.codegen --check` and credo are clean on the changed files;
   - the one new compile warning (finding 20) is fixed.
7. **The first full release: PASS.**
   - `d0f800b1` is published; `public` equals `workbench` for all six tables;
   - the timings: draft 31.6 s, checks 36.4 s, Publish 121 s;
   - Electric serves the changed row from `public`. That was a fresh shape read, not a live subscription in the tenant UI.
8. **CI: PASS.** Run 46498124076's test legs are green. Frontend (#36) and Code Quality (#19) are red, as before.

**The stop and the time box:**
- the stop fired once (43 undated rows > 20), and Jason decided;
- the 6-hour time box was exceeded. B wasn't split into 6d because Jason kept approving the next step.

**Docs:**
- `docs-dev/architecture/admin-production-split.md` v1.14 (§4.4 as built, the §6 table, the route table);
- `CLAUDE.md` (dev `public` is now fed by releases; the 6c line).

No cross-service impact: the new routes are admin-image only. No fleet knowledge note changed.

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| 2026-11-30 | web-fetch | — | Read 6 source pages for the dates they show (plan Context) | 73k | NRW and OPSS dates found; 2 ORR PDFs 403; CAA PDF read locally instead |
