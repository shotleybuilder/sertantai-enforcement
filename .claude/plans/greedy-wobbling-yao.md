# Plan: Releases 6c, dated rows, the admin page and the first full release (admin split step 6c, #18)

**Type:** `feature` · **Issue:** #18 (step 6, part c of 3) · **Session:** resumes the pending stub `.claude/sessions/2026-11-30-admin-split-releases-ui.md`
**Depends on:** 6b, `2026-11-30-admin-split-releases-publish` (closed, success).

## Context

- **Why the release is blocked:** the 6a dry run stopped at the validity check. 327 live rows have no date: 267 cases (NRW 136, ORR 72, MCA 39, CAA 20) and 60 OPSS notices.
- **The legacy laptop doesn't help:** its copy has the same gaps.
- **What digging into the sources showed:** almost all of it is scraper gaps, not missing source data.

  | Rows | The source has | The gap | Fix |
  |---|---|---|---|
  | 191 cases (NRW 88, ORR 67, MCA 36) | a hearing or sentencing date, already stored | the source gives no offence date, and these 3 processors leave `offence_action_date` nil. CAA and OPSS already set it to the hearing date | action date := hearing date |
  | 60 OPSS notices | "Recall Notice dated ​15 January 2024" | `OpssEnforcementScraper.extract_date/1` uses `\s+`, which doesn't match the zero-width space | strip zero-width characters |
  | 20 CAA cases | the yearly PDFs have a hearing-date column (e.g. JONATHAN CLARK 26/09/2019) | the AI PDF parser missed it | read the column deterministically from `pdftotext -layout` |
  | 48 NRW cases | a publication date under the H1; the body gives the conviction day without a year ("On the 3 September") | probably `NrwNewsScraper.extract_publication_date/2`'s `cond`: non-empty header text that won't parse returns nil, without trying the content date. Not yet confirmed | fix the fall-through; hearing date = the body's day and month, with the year from the article date (no later than the article) |
  | 5 ORR cases | 2 PDF filenames carry dates (2015-12-21, 2016-01-11); 3 PDFs returned 403 to WebFetch | — | the filename dates; the scraper's own client for the other 3 |
  | 3 MCA cases | "today (June 1)" on the yearly page (2021) | not parsed | day and month from the text, year from the page |

- **The trap:** OPSS and NRW `regulator_id`s embed the date (`opss_…_20240000_…`, `nrw_00000000_…`). A re-scrape after a parser fix would mint new ids and create duplicates. So the backfill updates the existing rows by `id` and never changes `regulator_id`.
- **Then the drafted 6c:** a person's view of releases (the API and `/admin/releases`), 6a and 6b's carried findings, and the first full release in dev.

**Aim:** the existing rows get the dates their sources publish, the scrapers stop creating the gap, and the first full release in dev goes from draft through checks and approval to published, visible in `/admin/releases`.

## Approach

### A. Dates

1. **Parser fixes**, each with a unit test on the real source text (a fixture copied from the page or PDF):
   - **OPSS:** `extract_date/1` strips `​`, `‌`, `‍`, `﻿` and NBSP before matching.
   - **NRW:**
     - `extract_publication_date/2` falls through to the content date when the header text won't parse; confirm this against a saved article first;
     - the article parser reads "On the 3 September" or "on 3 September", with the year from the article date (the year before, if the result would be later than the article).
   - **CAA:** `CaaAiPdfParser` gets a deterministic pass over `pdftotext -layout` that reads the `NAME … DD/MM/YYYY … Court` row. The AI's `hearing_date` is used only when that pass finds nothing.
   - **MCA:** "today (Month D)" and "on Month D" are read, with the year from the publication's year.
   - **The hearing-date fallback:** the NRW, ORR and MCA processors set `offence_action_date = offence_action_date || offence_hearing_date`, as CAA and OPSS already do. The DB check `hearing >= action` holds when they're equal.
2. **A dedicated update action `:correct_dates`** on Case (accepts `offence_action_date` and `offence_hearing_date`) and on Notice (`notice_date` and `offence_action_date`):
   - nothing else; the existing actions don't change;
   - added to each resource's AshEvents `only_actions`, so every correction is in the event log;
   - covered by the existing policies (admin and system actors).

   No migration: actions only, so `ash.codegen --check` should stay clean.
3. **Backfill task `mix ehs.backfill_dates`**, run as `Actor.system("mix:backfill_dates")`:
   - Dry run by default: it writes a CSV of `id, table, agency, regulator_id, field, old, new, source`, plus a count per agency and rule. `--apply` writes the changes through `:correct_dates`.
   - Rules, in order:
     1. hearing → action, from the DB, with no fetch;
     2. OPSS: re-fetch the 2 pages, parse them with the fixed scraper, and match by the business slug in the existing `regulator_id`;
     3. CAA: fetch the yearly PDFs and match by defendant name;
     4. NRW: re-fetch each article;
     5. ORR: the filename dates, then the scraper's client for the 3 PDFs;
     6. MCA: the yearly page.
   - It never changes `regulator_id` or creates a row. It fetches at the scrapers' existing rate limits.
   - A row still undated afterwards is a real source gap: it's listed in the report, not guessed.
4. **Re-run** a draft and the checks in dev. Validity should now pass, or block only on the listed real gaps, which go back to Jason.

### B. Releases for a person (the drafted 6c)

5. **The admin API**, `Api.Admin.ReleasesController` (admin image only, in the `@admin_image?` block of `router.ex`):
   - `GET /api/admin/releases` (list) and `GET /:id`: the counts, the check results, and a 50-row sample per table, seeded by `sample_seed`, with before-images where they exist;
   - `POST /draft`, `POST /:id/checks`, `POST /:id/approve`, `POST /:id/reject`, `POST /:id/rollback` (calls `request_rollback`), and `POST /holds/:id/clear`.

   All of these go through the `Releases` API. The actor comes from `Ash.PlugHelpers.get_actor(conn)`.
6. **The page `/admin/releases`** in `frontend/src/routes-admin/admin/releases/` (Svelte 4, no runes), with TanStack queries in `src/lib/admin/query/releases.ts`, following `duplicates.ts`:
   - a list of releases;
   - a release's detail: the checks, the sample diff and the action buttons;
   - the active holds;
   - Vitest tests for the query module.
7. **The carried findings:**
   - **duplicates** inherits `find_duplicate_offenders`' 500-row cap (6a F5): scope it to the batch's offender ids;
   - **before-images** are written one item at a time (6b F1): batch them with `Ash.bulk_update`;
   - **the full draft's memory** (about 1.1 GB peak; 6a F9): measure it again; stream the reads only if the peak is still over 1 GB;
   - **the metrics "missed notifications" warnings** (6b F2): accept them and record that, unless they can be quieted without changing behaviour.
8. **The first full release in dev** (Jason's go):
   - draft, then checks, then approval if a warning holds it, then the `PublishRelease` job;
   - then compare the counts of `public` and `workbench`;
   - then check that Electric streams a changed row to the tenant app;
   - and time each stage.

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

## Todos (phases of `feature`)

- ⬜ Build: parser fixes (OPSS zero-width, NRW publication date and conviction day, CAA date column, MCA "today (Month D)") and the hearing-date fallback in the NRW, ORR and MCA processors, each tested on real source text
- ⬜ Build: `:correct_dates` on Case and Notice (AshEvents-logged) and `mix ehs.backfill_dates`; dry-run report reviewed with Jason
- ⬜ Build: backfill `--apply` in dev (Jason's go), then a fresh draft and checks; real gaps listed
- ⬜ Build: admin API `ReleasesController` (list, show with sample, draft, checks, approve, reject, rollback, clear hold) with tests
- ⬜ Build: `/admin/releases` page and `releases.ts` queries (Svelte 4) with Vitest
- ⬜ Build: carried findings: duplicates scoped to the batch, bulk before-images, memory re-measured, metrics warnings decided
- ⬜ Verify: both suites, static checks, codegen; first full release in dev end to end with Electric (Jason's go); docs v1.14; push (Jason's go), CI
- ⬜ Close (#18 comment — Jason's go)

## Agents

`summariser` (Haiku) for long test, credo or svelte-check output. No Fable agents.

## Runs that write (each needs Jason's go)

1. `mix ehs.backfill_dates --apply` on the dev DB. The dry run only reads the DB and the regulator sites; it fetches at the scrapers' rate limits.
2. Any dev DB draft or check runs (these write release rows), and the first full release (a Publish into dev `public`).
3. Pushes to GitHub.
4. The #18 comment.

## Time box

6 hours. If part A runs past 3, B splits into a pending 6d.
