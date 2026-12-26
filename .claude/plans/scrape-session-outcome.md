# Plan: Scrape session outcome (#67)

**Type:** `bugfix` · **Slug:** `2026-12-26-scrape-session-outcome`
**Aim:** a scheduled scrape fails, and Oban retries it, only when the whole run failed, not because one row errored in a quiet week.
**Version:** `"0.4"`, the Should row "#67 a scrape session fails on one bad row when nothing is new…".

## Context

- Seven agencies' `finalize_session/1` use the same rule: `errors_count > 0 and cases_created == 0 -> :failed`. The seven are CAA `caa.ex:616`, FRA `fra.ex:295`, MCA `mca.ex:299`, NRW `nrw.ex:306`, OPSS `opss.ex:355`, ORR `orr.ex:507` and SEPA `sepa.ex:264`.
- EA's `determine_final_status/1` is stricter: `errors_count > 0 -> :failed` (`ea.ex:703`).
- `ScheduledScrapes.summarise/2` (`enforcement/scheduled_scrapes.ex:161`) turns a `:failed` session into `{:error, {:scrape_failed, …}}`, so Oban retries it.
- **The effect:** a weekly or monthly run that finds only known records, plus one bad row, fails and re-scrapes the source 3 times. Found as Finding 2 of `2026-12-26-scrape-bugs`.
- **Source failures:** FRA, NRW and SEPA set `status: :failed` themselves. CAA, MCA, OPSS, ORR and EA count a failed page or year in `errors_count`. Either way, a run where nothing could be read still has 0 good rows, so it still fails under the new rule.
- **The counters:** every agency counts good rows in `cases_created` and `cases_exist_total`; none uses `cases_updated`.
- **Jason, 2026-12-26:** fail only all-error runs, and EA uses the same rule. EA's `:stopped` and partial-run logic stays.

## Approach (tests first)

1. **A new pure module, `EhsEnforcement.Scraping.SessionOutcome`** (`lib/ehs_enforcement/scraping/session_outcome.ex`):
   - `failed?(session)`: true when `status == :failed`, or when `errors_count > 0` and `cases_created + cases_updated + cases_exist_total == 0`. Nil counters count as 0.
   - `final_status(session)`: `:failed` or `:completed`. When the run completes with errors, it logs a warning: `"<AGENCY>: completed with N row errors"`.
2. **The seven `finalize_session/1`s** replace their `cond` with `SessionOutcome.final_status(session)`.
3. **EA:** the `errors_count > 0 -> :failed` clause becomes `SessionOutcome.failed?(session) -> :failed`. The `:stopped` and partial clauses stay.
4. **Tests,** in `test/ehs_enforcement/scraping/session_outcome_test.exs` (pure, async):
   - one error with only known rows: completed (fails before the fix, against the old rule as written);
   - errors with nothing good: failed;
   - `status: :failed`: failed;
   - no rows and no errors: completed;
   - nil counters.

   Plus one agency-level check per rule site:
   - a `grep` in the pass rule shows that no `finalize_session` keeps the old `cond`;
   - an existing agency test (e.g. `caa_test.exs`) still passes;
   - `scheduled_jobs_test.exs`'s "an error when the session ended :failed" still holds.
5. **Docs:** a line in `lib/ehs_enforcement/scraping/CLAUDE.md` on when a session fails.

## Scope

- **In:**
  - `scraping/agencies/{caa,fra,mca,nrw,opss,orr,sepa,ea}.ex` (the final-status rule only);
  - the new `scraping/session_outcome.ex`;
  - tests; `scraping/CLAUDE.md`; CHANGELOG; the roadmap.
- **Out:**
  - HSE (it has no such rule);
  - `ScheduledScrapes.summarise/2` (unchanged: `:failed` still means retry);
  - the per-row counting;
  - admin UI;
  - prod (the next batched deploy, with no data step).
- **Image role:** admin (scrapers, Oban). No attribute change, so `ash.codegen --check` stays clean.
- **Cross-service:** none.

## Pass rule (fixed)

1. `SessionOutcomeTest`'s "one error, only known rows: completed" case fails against the old rule and passes after.
2. The profile's backend Checks pass (both roles, compile, format, credo, codegen, dialyzer, sobelow, deps-audit).
3. `grep -n "errors_count > 0" lib/ehs_enforcement/scraping/agencies/` finds nothing.
4. Pushed, with CI green (Jason's go).

**The stop:**
- an agency's tests show a failure that the new rule hides, i.e. a source failure that ends with good rows and should still fail;
- the change needs a migration;
- 2 hours pass.

## Todos

- Fix: `SessionOutcome` with its tests (tests first)
- Fix: the seven `finalize_session/1`s and EA's `determine_final_status/1` use it
- Verify: the profile's backend Checks; the pass-rule grep
- Verify: push (your go), CI green
- Close: CHANGELOG (Fixed), the v0.4 row, comment on and close #67 (your go), session close

## Agents

- `sertantai:summariser` for long output.

## Runs that write (each Jason's go)

- the push;
- the #67 comment and close.

No dev DB writes.

## Time box

2 hours.

## Verification

- `mix test test/ehs_enforcement/scraping/session_outcome_test.exs`, then `test/ehs_enforcement/scraping` and `test/ehs_enforcement/oban`, then both full roles.
- The grep in pass rule 3.
