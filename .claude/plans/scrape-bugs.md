# Plan: Scrape bugs (#28 MCA, #32 FRA, #27 bulk_create)

**Type:** `bugfix` · **Slug:** `2026-12-26-scrape-bugs`
**Aim:** the monthly MCA and weekly FRA jobs finish without failing or retrying, FRA writes only recent and plausible notices, and the dead "success as an error" bulk actions are gone.
**Version:** `"0.4"`, the Should row "Scrape bugs: #28 MCA 2020 page and duplicate, #32 FRA bad dates, #27 `Case.bulk_create`".

## Context

- **#28 (MCA):** the duplicate part was fixed in 0.3.2 (`c86d83cc`). What's left is the 404 on the 2020 page (`mca_prosecution_scraper.ex:49`). `Agencies.Mca.finalize_session/1` (`agencies/mca.ex:280`) marks a session failed when `errors_count > 0 and cases_created == 0`. A monthly run that finds only known cases and hits the 404 therefore fails, and Oban retries it 3 times. The next run is 2027-01-15.
- **#32 (FRA):** the cause, found in planning: `Agencies.Fra.validate_params/1` (`agencies/fra.ex:38`) drops `:since_date`, so `FraNoticeScraper.scrape_all/1` never gets it. `ScheduledScrapes.agency(:fra, …)` passes 30 days, but the register is asked for everything (9,208 notices).
  - **Bad years:** dev has one notice dated 0026-08-25 (`4510119211_PRO_00260825`). Its regulator id shows the source itself gave "0026", so it isn't a two-digit parse. The 17 `dates_logical_order` failures were raw `Ecto.ConstraintError`s on 2026-11-30. `Notice`'s `check_constraints` block arrived the next day (`a8e10d0c`, #12) but has no test.
- **#27:** `Case :bulk_create` and `Offence :bulk_create` end with `add_error(… :bulk_result, success_msg)`, so they always return an error. But neither has a caller in `lib/`: only `CaseProcessor.create_cases/2` uses Case's, and nothing calls that except `@moduletag :skip` tests. `Case :scrape_ea_cases_historical` has no caller at all. So the fix is to delete them.
- **Jason, 2026-12-26:**
  - MCA: a 404 year is a warning, not an error, and one read of the GOV.UK collection page may be used to find 2020's new address;
  - FRA: filter on our side as well.

## Approach (tests first)

1. **MCA (#28):**
   - `scrape_all/1` returns a missing year (`{:not_found, url}`) separately from real errors.
   - `Agencies.Mca` logs and reports it (in the session's results), but doesn't add it to `errors_count`, so a run with only known cases and a gone year ends `completed`.
   - **The URL lookup:** one `web-fetch` read of `https://www.gov.uk/government/collections/prosecutions-and-detentions-mca-enforcement-policy-and-information` (the page, not the scraper) for 2020's link. If 2020 is listed, its new path goes in `@html_year_urls`; if not, 2020 is dropped from the map.
   - Tests: a year that 404s counts as a warning and the session completes; a real error still counts. The tests stub the scraper or call `finalize_session` through the public path, whichever the module allows without HTTP. Check `mca_prosecution_scraper_test.exs` for the existing Req stub pattern.
2. **FRA (#32):**
   - `validate_params/1` keeps `:since_date`, and `execute_fra_scraping_session/1` passes it to `scrape_all/1`.
   - `FraNoticeScraper` drops notices issued before `since_date` after parsing (the filter on our side), as a public helper.
   - `FraNoticeProcessor.parse_date/1` returns nil for a year before 2000 or after next year. `process_notice/1` then returns `{:error, {:implausible_date, raw}}` when the issue date is missing or implausible, so the notice is skipped and counted as an error, not saved.
   - Tests:
     - `validate_params` keeps `since_date`;
     - the drop helper on `wpdatatables_page1.json`;
     - "25/08/0026" is rejected;
     - a `Notice :create` with `compliance_date` before `notice_date` returns an `Ash.Error.Invalid` naming `compliance_date`, not an `Ecto.ConstraintError`.
3. **#27:** delete:
   - `Case :bulk_create`, `:scrape_ea_cases_historical` and their `define`s, `publish(:bulk_create, …)`, and the `current_action_versions` / `only_actions` entries;
   - `Offence :bulk_create`, the same way;
   - `Enforcement.bulk_create_cases` / `bulk_create_offences` and their doc lines;
   - `CaseProcessor.create_cases/2` with `create_cases_bulk` / `create_cases_individual` (if unused after), and the skipped `describe "create_cases/2"` tests.

   Before deleting the AshEvents entries, check that no stored events name these actions (dev `workbench`, read-only). If any do, keep the version entries so a replay still resolves.

## Scope

- **In:**
  - `scraping/mca/mca_prosecution_scraper.ex`, `scraping/agencies/mca.ex`;
  - `scraping/agencies/fra.ex`, `scraping/fra/fra_notice_scraper.ex`, `scraping/fra/fra_notice_processor.ex`;
  - `enforcement/resources/case.ex`, `offence.ex`, `enforcement/enforcement.ex`, `scraping/hse/case_processor.ex`;
  - tests, CHANGELOG, the roadmap.
- **Out:**
  - other agencies' scrapers;
  - a dev run of the live jobs (the rules forbid scraping live sites);
  - prod. These reach prod with the next batched deploy, with no prod data step except the one bad FRA notice. That one is noted for the deploy plan, as #34's prune is.
- **Image role:** admin (scrapers, Oban). No migration expected; `ash.codegen --check` must stay clean (no attribute change).
- **Cross-service:** none.

## Pass rule (fixed)

1. Each new test fails before its fix and passes after.
2. The profile's backend Checks pass (both roles, compile, format, credo, codegen, dialyzer, sobelow, deps-audit).
3. `grep -n "scrape_ea_cases_historical\|:bulk_create\|bulk_result" lib/` finds nothing.
4. Dev (Jason's go): the 0026 notice is archived, and the read-only SQL finds 0 FRA notices with a year below 2000.
5. Pushed, with CI green (Jason's go).

**The stop:**
- the GOV.UK read is refused or ambiguous (then 2020 is dropped, and that's said);
- an AshEvents entry can't be removed without breaking a replay;
- a fix needs a migration;
- 3 hours pass.

## Todos

- Fix: #27 delete the dead bulk actions, `:scrape_ea_cases_historical` and `create_cases/2`
- Fix: #32 `since_date` reaches the scraper; our-side date drop; implausible years rejected; constraint error test
- Fix: #28 a gone year is a warning; 2020's URL looked up once on GOV.UK
- Verify: the profile's backend Checks
- Verify: archive the 0026 FRA notice in dev (your go); the SQL at 0
- Verify: push (your go), CI green
- Close: CHANGELOG (Fixed), the v0.4 row, issues #27 #28 #32 commented and closed (your go), session close

## Agents

- `web-fetch` for the one GOV.UK read (approved by Jason's answer);
- `sertantai:summariser` for long output.

## Runs that write (each Jason's go)

- archive one FRA notice in dev `workbench` (an `Ash.destroy` with `Actor.system("mix:scrape-bugs")` via `mix run -e`);
- the push;
- issue comments and closes.

## Time box

3 hours.

## Verification

- The targeted tests (`test/ehs_enforcement/scraping/mca`, `…/fra`, `…/agencies`, a Notice constraint test), then both full roles.
- `mix compile` shows no reference to the deleted actions.
- The read-only SQL on dev FRA dates before and after.
