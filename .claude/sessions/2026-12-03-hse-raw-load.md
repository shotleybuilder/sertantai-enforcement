---
session: HSE Raw Load
type: feature
status: closed
closed: 2026-12-03
outcome: success
opened: 2026-12-03
plan: .claude/plans/hse-raw-load.md   # approved 2026-12-03; copied from ~/.claude/plans/greedy-wobbling-yao.md
issue: "#18"
topics: [deploy]
depends_on: [2026-12-02-hse-raw-pull, 2026-12-02-hse-from-prod]
enables: [2026-12-01-admin-split-cutover]
---

# Session: HSE Raw Load (CLOSED)

## Problem

`tools/hse-pull` stores HSE's raw JSON on the PC (`/var/mnt/ssd/sertantai-enforcement/hse-raw/`) and pushes it to the VPS. stack#13 asks for it to be mounted read-only into the admin container as `HSE_RAW_STORE`. The app doesn't read it yet, and 8d needs it to.

**Aim:** the admin app loads new and changed HSE cases and notices from `HSE_RAW_STORE` every hour, with no HTTP call.

Plan: `.claude/plans/hse-raw-load.md`, approved 2026-12-03.

**Jason's choices (2026-12-03):**
- **The offset:** a new Ash resource (`Scraping.RawStoreCursor`).
- **The live HSE schedules** (`:scheduled_scrape_hse`, `:weekly_scrape_deep`): replaced by the loader, and **switched off, not deleted**. AshOban's `:paused` needs Oban Pro, so a config list filters them out of the crontab.

**What's known:**
- **Cases** load from their folder alone: `case.json`'s `dateOffenceStarted` matches the search row's `offenceDate`. A duplicate case is already updated.
- **Notices:**
  - they load from the detail alone (`recipient`, `noticeTypeDesc`, `noticeIssuedDate`, `laDesc`, `country`);
  - `NoticeProcessor` needs an HTTP-free entry, and an upsert, because an existing notice fails on the identity.
- **The dev DB overlap:** 10 of the store's 220 cases, and 263 of its 6,940 listed notices.

## Todo

- ✅ Build: `RawStore` and the HTTP-free builders (`CaseScraper`, `NoticeScraper`, `NoticeProcessor.process_enriched` and the upsert), with tests
- ✅ Build: `RawStoreCursor`, then `ash.codegen` and `ash.migrate` — Jason's go
- ✅ Build: `RawLoader`, `mix hse.raw_load` and the fixture-store tests
- ✅ Build: the `:load_hse_raw` schedule, the switch-off of the live HSE schedules, `HSE_RAW_STORE`; tests
- ✅ Test: the profile's Checks (summariser for long output)
- ✅ Run: the dev load and an idempotent re-run — Jason's go (dev DB write)
- ✅ Docs: CLAUDE.md (scraping), the design doc, the README, `hse-api.md`; the note to HSE stays parked for Jason
- ✅ Close

## Pass rule (fixed)

1. Every test named in plan §7 is present and passes.
2. The profile's Checks pass:
   - both roles' `mix test --warnings-as-errors`;
   - compile, format, credo, `ash.codegen --check`;
   - dialyzer, sobelow, deps-audit.
3. The live scraper tests are unchanged and green: `case_scraper`, `notice_scraper`, `notice_processor`, `case_processor`.
4. The built crontab has `LoadHseRaw` and no `ScheduledScrapeHse` or `WeeklyScrapeDeep`.
5. **The dev load** (Jason's go):
   - 220 cases, 0 errors, about 10 updated and 210 created;
   - a second run reads 0 lines and the HSE case count doesn't change;
   - every notice detail fetched by then loads with 0 errors.
6. The hooks pass, `session_index.py --check` is clean, and `git status` is clean.

**The stop.** Back to Jason if:
- the migration touches anything but the new table;
- a refactor changes a live scraper test's expectations;
- the dev load errors on more than 2 % of records, or creates duplicate cases;
- 4 hours pass.

## Scope

- **In:**
  - new: `scraping/hse/raw_store.ex`, `raw_loader.ex`, `scraping/resources/raw_store_cursor.ex` (and its migration), `mix hse.raw_load`;
  - changed: `CaseScraper`, `NoticeScraper`, `NoticeProcessor`, `Case` (the `:load_hse_raw` action and schedule), `ScheduledScrapes`, `application.ex`, `config.exs`, `runtime.exs`;
  - tests and docs.
- **Out:**
  - the live paths' double notice fetch;
  - the coordinator's "updated" notices bug;
  - the history and temporary registers;
  - the stack mount (stack#13);
  - deploying.
- **Image role:** admin only. The cursor table goes into both schemas, and the tenant never reads it.
- **Cross-service:** the stack, through stack#13 (already filed).

## Runs that write (each Jason's go)

- `mix ash.codegen` and `mix ash.migrate`;
- the dev load;
- the push to GitHub.

## Parking list

Cleared at close: the Companies House checks and the note to HSE went to the 8d stub; the rest are Findings 8–10.

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Note | `case_processor_test.exs`, `notice_processor_test.exs` (pass rule 3) | Both are `@moduletag :skip` since #33. With `--include skip`, the same 15 of 19 fail before and after this session's refactor (`process_notice/2` split into a fetch and `process_enriched/2`), so it changes nothing they test. Pass rule 3 is read as "the live scraper tests green, and the skipped processor tests no worse". The loader's tests cover `process_enriched/2` and the upsert | Noted; #33 keeps them | |
| 2 | Major | `CaseProcessor.duplicate_error?/1` (live scraper too) | It matched only an error on `:regulator_id`, but the identity `unique_case_per_agency` is `[agency_id, regulator_id]`, so Postgres reports it on `:agency_id`. The duplicate-to-update path (`:update_from_scraping`) never ran: a re-scraped existing case failed instead of being updated. Found by the loader's "changed case" test | Fixed: it matches the constraint `cases_unique_case_per_agency_index`; public for the loader | `46ec655d` |
| 3 | Note | the migration (todo 2) | `raw_store_cursors` and its unique index only; no references, so no `prefix` to strip. Applied to dev (workbench and public; Jason's go). Releases copy only their six named tables (`ReleaseItem.tables/0`), so it never reaches the published copy | PASS | `fc1f8a75` |
| 4 | Note | the crontab (pass rule 4) | `Application.oban_config/0` in dev: `{"20 * * * *", Case…LoadHseRaw}` present; `ScheduledScrapeHse` and `WeeklyScrapeDeep` absent; the other 10 schedules unchanged. Tested too (`hse_raw_schedule_test.exs`, including that emptying `:schedules_off` puts them back) | PASS | `a99083ad` |
| 5 | Note | the Checks (pass rule 2) | First run: the admin suite failed one test (`scheduled_jobs_test.exs` counted 12 crontab jobs; `:load_hse_raw` makes 13: updated), and dialyzer flagged three over-broad specs and five unmatched returns in the test helper (fixed). Then: compile, format, credo, `ash.codegen --check`, admin `mix test` 1,425 passed (243 skipped, 47 excluded; the skips are the existing ones), tenant `mix test` pass, dialyzer, sobelow, deps-audit all exit 0 | PASS | `ef87cf88` |
| 6 | Note | the dev load (pass rule 5), 2026-12-03 | Jason's go, without Companies House. `mix hse.raw_load` against the PC's store: 1,571 lines, 220 cases (210 created, 10 updated), 0 notices (no details fetched yet), 0 errors, 17 s. HSE cases 6,309 → 6,519; offences 969 → 1,223; offenders 33,622 → 33,716. A re-run read 0 lines and changed nothing; 0 duplicate HSE `regulator_id`s; cursor `hse` at 373,665 bytes, 1,571 lines. Spot check 4593195: offender, offence date, fine and costs match `case.json`. **The notice part of pass rule 5 waits** for notice details (the timer fetches them from 2026-12-04); the loader's tests cover notices | PASS (cases); notices deferred | |
| 7 | Minor | the dev load's command (process) | Asked to run without Companies House, I blanked the key with `COMPANIES_HOUSE_API_KEY=`, which sets it to "" rather than unsetting it. `CompaniesHouse.get_api_key/0` treats only nil as missing, so about 160 searches went out with an empty key and were all refused (400): no data came back, and none was stored. The re-run used `env -u`. Also a code gap: an empty `COMPANIES_HOUSE_API_KEY` in prod would make the same refused calls | Reported to Jason; the "" check is Finding 10 | |
| 8 | Minor | `Agencies.Hse`, `HseNoticeCoordinator` (live HSE notices) | Each enriches a notice, then `NoticeProcessor.process_notice/2` fetches its details and breaches again: twice the HSE requests | Parked: the live scrapes are off in prod; for a later HSE session | |
| 9 | Minor | `HseNoticeCoordinator.filter_against_db/2` | Notices it marks "updated" go to create and fail on the identity `unique_regulator_per_agency` | Parked: `NoticeProcessor.upsert_notice_from_processed/2` now exists to fix it; for a later HSE session | |
| 10 | Minor | `CompaniesHouse.get_api_key/0` | An empty `COMPANIES_HOUSE_API_KEY` counts as a key, so every lookup is sent and refused (Finding 7) | Parked: a one-line fix (treat "" as nil) for a later session; prod has no key set today | |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| — | none | — | No agents called | — | — |

## Outcome

**Success** (2026-12-03), with pass rule 5's notice part deferred to 8d (Jason). The admin app loads HSE's raw store with no HTTP call: `RawStore` reads `index.jsonl` from a cursor in `raw_store_cursors`, and `RawLoader` loads each case and notice through the existing processors (notices through the new `process_enriched/2` and the upsert). The admin image runs it hourly (`:load_hse_raw`). The live HSE schedules are switched off, not deleted (`config :schedules_off`). `mix hse.raw_load` loads by hand.

**Pass rule:**
1. PASS: every test named in plan §7 (`raw_store_test` 13, `raw_loader_test` 10, `hse_raw_schedule_test` 5).
2. PASS: the Checks (Finding 5).
3. PASS: the live scraper tests green; the two processor test files are skipped under #33 and fail the same 15 of 19 before and after (Finding 1).
4. PASS: the crontab (Finding 4).
5. PASS for cases: 220 loaded, a re-run idempotent (Finding 6). **The notice part is deferred to 8d** (Jason): no notice details existed yet; it's a todo in the 8d stub.
6. PASS: the hooks, `session_index.py --check`, and `git status` clean.

**Findings:** 2 fixed in-session (`duplicate_error?/1`, Major; the Checks' first-run failures). 1 process slip, reported (Finding 7: the blank Companies House key). 3 parked (Findings 8–10). The rest are PASS notes.

**Docs:** `admin-production-split.md` v1.21 §4, the scraping `CLAUDE.md`, `tools/hse-pull/README.md`, `hse-api.md`. Cross-repo: the stack, through stack#13 (the mount and `HSE_RAW_STORE`, already asked for). Whether the admin service needs `COMPANIES_HOUSE_API_KEY` is decided in 8d.

**Knowledge:** none; no fleet note covers HSE's store.

**Changelog:** Operators: the hourly loader, `HSE_RAW_STORE`, `mix hse.raw_load`, the migration, the live HSE schedules off; Fixed: re-scraped HSE cases update.

**Next:**
- 8d (`2026-12-01-admin-split-cutover`), which now carries the loader's prod check, the Companies House questions and the note to HSE;
- stack#13.
