---
session: Scrape bugs
type: bugfix
status: closed
opened: 2026-12-26
closed: 2026-12-26
version: "0.4"
plan: .claude/plans/scrape-bugs.md   # approved 2026-12-26
issue: "#28, #32, #27"
outcome: success
summary: >
  MCA reads 2020's new GOV.UK page and treats a gone year as a warning (#28). FRA's since_date now reaches
  the scraper, it filters on our side too, and implausible years are skipped (#32). The dead Case/Offence
  :bulk_create and :scrape_ea_cases_historical are deleted (#27). Dev's 0026 FRA notice is archived. Checks
  pass, pushed, CI green; issues closed. The fleet-wide finalize rule is parked as #67.
decisions:
  - what: a 404 year is a warning, not an error, and one GOV.UK read finds 2020's new address
    why: Jason, 2026-12-26
    result: 2020's report path found; McaGoneYearTest
  - what: FRA also filters by date on our side
    why: Jason, 2026-12-26
    result: FraNoticeScraper.issued_since/2
  - what: delete the bulk actions rather than fix them
    why: no caller in lib/, and no stored events name them
    result: 145 lines gone from case.ex alone
lessons:
  - "A validate_params that whitelists keys can silently drop a new option: test that each scheduled option reaches the scraper."
  - "When cutting a block out of a resource, assert the bounds first: a cut to the next section header took two unrelated blocks."
artifacts:
  - .claude/sessions/2026-12-26-scrape-bugs.md
  - .claude/plans/scrape-bugs.md
  - https://github.com/shotleybuilder/sertantai-enforcement/issues/67
---

# Session: Scrape bugs (CLOSED)

## Problem

Three scrape bugs on the v0.4 Should row.
- **#28:** MCA's 2020 page 404s, so the monthly run fails and is retried 3 times.
- **#32:** FRA's weekly job reads the whole register, because `Agencies.Fra.validate_params/1` drops `since_date`. It also saves implausible dates (one notice in 0026) and once failed with raw constraint errors.
- **#27:** `Case`/`Offence :bulk_create` report success as an error, and `:scrape_ea_cases_historical` is dead code. None of them has a caller in `lib/`.

Jason, 2026-12-26: a 404 year is a warning, with one GOV.UK read to find 2020's new address; FRA also filters on our side.
Plan: `~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md`, approved 2026-12-26.

## Todo

- ✅ Fix: #27 delete the dead bulk actions, `:scrape_ea_cases_historical` and `create_cases/2`
- ✅ Fix: #32 `since_date` reaches the scraper; our-side date drop; implausible years rejected; constraint error test
- ✅ Fix: #28 a gone year is a warning; 2020's URL looked up once on GOV.UK
- ✅ Verify: the profile's backend Checks
- ✅ Verify: archive the 0026 FRA notice in dev (your go); the SQL at 0
- ✅ Verify: push (your go), CI green (`6e988d6b..1df322fd`, run 51978617791: backend ✓, frontend skipped)
- ✅ Close: CHANGELOG (Fixed), the v0.4 row, issues #27 #28 #32 commented and closed (your go), session close

## Pass rule (fixed)

1. Each new test fails before its fix and passes after.
2. The profile's backend Checks pass (both roles, compile, format, credo, codegen, dialyzer, sobelow, deps-audit).
3. `grep -n "scrape_ea_cases_historical\|:bulk_create\|bulk_result" lib/` finds nothing.
4. Dev (Jason's go): the 0026 notice is archived, and the read-only SQL finds 0 FRA notices with a year below 2000.
5. Pushed, with CI green (Jason's go).

**The stop:** the GOV.UK read is refused or ambiguous (then 2020 is dropped, and that's said); an AshEvents entry can't be removed without breaking a replay; a fix needs a migration; 3 hours pass.

## Scope

- **In:** `scraping/mca/mca_prosecution_scraper.ex`, `scraping/agencies/mca.ex`; `scraping/agencies/fra.ex`, `scraping/fra/fra_notice_scraper.ex`, `scraping/fra/fra_notice_processor.ex`; `enforcement/resources/case.ex`, `offence.ex`, `enforcement/enforcement.ex`, `scraping/hse/case_processor.ex`; tests, CHANGELOG, roadmap.
- **Out:** other scrapers; dev runs of the live jobs; prod (with the next batched deploy, plus the one bad FRA notice there).
- **Image role:** admin.
- **Cross-service:** none.

## Dependencies

- ✅ `2026-12-24-scrape-errors` (0.3.2: #28's duplicate part)

## Parking list

- Prod: archive any FRA notices with a year before 2000, with the next batched deploy. Moved to the pending stub `2026-12-26-prod-prune-offender-agencies` as a todo.
- Finding 2: #67.

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Major | `scraping/agencies/fra.ex` `validate_params/1` | The cause of #32's whole-register reads: `:since_date` was dropped before the scraper, so the 30-day window was never sent | Take | `e9504fbb`, `FraSinceDateTest` |
| 2 | Major | `agencies/fra.ex:295`, `agencies/mca.ex:283` (and likely other agencies) | `finalize_session` fails a session when it has any error and nothing new, so one bad row in a quiet week fails the job and Oban retries it 3 times | Parked | Not this session's scope: the same rule in 8 agencies. #67 (Jason's go, 2026-12-26); a v0.4 Should row |

## Build (2026-12-26)

- **#27, `50a0eaec`:** deleted `Case :bulk_create`, `:scrape_ea_cases_historical`, `Offence :bulk_create`, their code interfaces, PubSub topics and AshEvents entries, `Enforcement.bulk_create_cases`/`bulk_create_offences`, `CaseProcessor.create_cases/2` and its helpers, and the skipped `create_cases/2` tests. Dev's `workbench.events` names none of these actions.
  - `DeadBulkActionsTest` failed 2/2 before and passes after. Two local `bulk_result` variables (real `Ash.bulk_create` results) were renamed, so the pass-rule grep is literal.
  - A first cut also took Case's `calculations` and `oban` blocks. `HseRawScheduleTest` caught it before the commit; the file was restored and cut again with checked bounds.
- **#32, `e9504fbb`:**
  - `since_date` reaches the scraper (Finding 1);
  - `FraNoticeScraper.issued_since/2` filters on our side;
  - the processor rejects a year before 2000 or after next year.
  - Tests: 7 failed before the fix and pass after. The constraint test passed before the fix, because `a8e10d0c` already maps `dates_logical_order` to `:compliance_date`; it stays as a guard.
- **#28, `80a3b031`:**
  - the GOV.UK collection page (one `web-fetch` read) links 2020's report at `…/mca-enforcement-unit-prosecutions-2020/prosecutions-report-2020`; the map points there;
  - `Agencies.Mca.year_error_count/1` leaves a 404 year out of `errors_count`, and logs it.
  - `McaGoneYearTest` failed 4/4 before and passes after.
- **`1c419348` test fix:** an unused `require Ash.Query` left by the #27 deletion failed `--warnings-as-errors`.
- **Checks:** format, compile, credo (no issues), codegen (no migration), admin 1,505 passed, tenant 99 passed, dialyzer 0 (16 skipped), sobelow, deps-audit: PASS. The grep finds nothing.
- **Dev (Jason's go, 2026-12-26):** `4510119211_PRO_00260825` (0026-08-25) archived with `Ash.destroy`, actor `Actor.system("mix:scrape-bugs")`. The SQL now finds 0 live FRA notices with a notice or compliance year before 2000.

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| 2026-12-26 | web-fetch | (default) | Read the GOV.UK MCA collection page and the 2020 publication page for 2020's report path | 17,197 | 2020's report found; used in `80a3b031` |

## Outcome

**Success.** All three issues are fixed in code and closed (#27, #28, #32). They reach prod with the next batched deploy.

Pass rule:
1. PASS: each new test failed before its fix and passes after: `DeadBulkActionsTest` 2/2, the FRA tests 7, `McaGoneYearTest` 4/4. The constraint test passed before too (`a8e10d0c`), and stays as a guard.
2. PASS: the backend Checks (admin 1,505, tenant 99, compile, format, credo, codegen, dialyzer 0, sobelow, deps-audit). Only doc commits since.
3. PASS: the grep finds nothing in `lib/`.
4. PASS: dev's 0026 notice is archived; the SQL finds 0.
5. PASS: pushed `6e988d6b..1df322fd`, CI 51978617791 green.

- **Findings:** 1 fixed (`e9504fbb`); 1 parked as #67.
- **Docs:** none needed. The scrapers' behaviour is in their moduledocs, and no `/api` route, auth contract or public page changed.
- **Changelog:** three Fixed entries under Unreleased. The v0.4 row is ✅, and #67 has a new Should row.
- **Prod:** the next batched deploy, with the FRA archive added to `2026-12-26-prod-prune-offender-agencies`.
