---
session: Scrape bugs
type: bugfix
status: active
opened: 2026-12-26
version: "0.4"
plan: ~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md   # approved 2026-12-26; copied to .claude/plans/ at close
issue: "#28, #32, #27"
---

# Session: Scrape bugs (ACTIVE)

## Problem

Three scrape bugs on the v0.4 Should row.
- **#28:** MCA's 2020 page 404s, so the monthly run fails and is retried 3 times.
- **#32:** FRA's weekly job reads the whole register, because `Agencies.Fra.validate_params/1` drops `since_date`. It also saves implausible dates (one notice in 0026) and once failed with raw constraint errors.
- **#27:** `Case`/`Offence :bulk_create` report success as an error, and `:scrape_ea_cases_historical` is dead code. None of them has a caller in `lib/`.

Jason, 2026-12-26: a 404 year is a warning, with one GOV.UK read to find 2020's new address; FRA also filters on our side.
Plan: `~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md`, approved 2026-12-26.

## Todo

- ⬜ Fix: #27 delete the dead bulk actions, `:scrape_ea_cases_historical` and `create_cases/2`
- ⬜ Fix: #32 `since_date` reaches the scraper; our-side date drop; implausible years rejected; constraint error test
- ⬜ Fix: #28 a gone year is a warning; 2020's URL looked up once on GOV.UK
- ⬜ Verify: the profile's backend Checks
- ⬜ Verify: archive the 0026 FRA notice in dev (your go); the SQL at 0
- ⬜ Verify: push (your go), CI green
- ⬜ Close: CHANGELOG (Fixed), the v0.4 row, issues #27 #28 #32 commented and closed (your go), session close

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

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
