---
session: Admin split step 6c (releases, dated rows, the admin page and the first full release)
type: feature
status: active
opened: 2026-11-30
plan: ~/.claude/plans/greedy-wobbling-yao.md   # approved 2026-11-30; copied to .claude/plans/ at close
issue: "#18"
depends_on: 2026-11-30-admin-split-releases-publish
---

# Session: Admin split step 6c, releases: dated rows, the admin page and the first full release (ACTIVE)

## Problem

The first full release blocks on validity: 327 live rows have no date (267 cases: NRW 136, ORR 72, MCA 39, CAA 20; 60 OPSS notices). The legacy laptop has the same gaps, and the sources show they're scraper gaps, not missing source data. Releases also need a person's view (`/admin/releases`), and the first full release in dev has to run end to end.
Plan: `~/.claude/plans/greedy-wobbling-yao.md`, approved 2026-11-30.

## Todo

- ⬜ Build: parser fixes (OPSS zero-width, NRW publication date and conviction day, CAA date column, MCA "today (Month D)") and the hearing-date fallback in the NRW, ORR and MCA processors, each tested on real source text
- ⬜ Build: `:correct_dates` on Case and Notice (AshEvents-logged) and `mix ehs.backfill_dates`; dry-run report reviewed with Jason
- ⬜ Build: backfill `--apply` in dev (Jason's go), then a fresh draft and checks; real gaps listed
- ⬜ Build: admin API `ReleasesController` (list, show with sample, draft, checks, approve, reject, rollback, clear hold) with tests
- ⬜ Build: `/admin/releases` page and `releases.ts` queries (Svelte 4) with Vitest
- ⬜ Build: carried findings: duplicates scoped to the batch, bulk before-images, memory re-measured, metrics warnings decided
- ⬜ Verify: both suites, static checks, codegen; first full release in dev end to end with Electric (Jason's go); docs v1.14; push (Jason's go), CI
- ⬜ Close (#18 comment — Jason's go)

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

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| 2026-11-30 | web-fetch | — | Read 6 source pages for the dates they show (plan Context) | 73k | NRW and OPSS dates found; 2 ORR PDFs 403; CAA PDF read locally instead |
