---
session: HSE Raw Load
type: feature
status: active
opened: 2026-12-03
plan: ~/.claude/plans/greedy-wobbling-yao.md   # approved 2026-12-03
issue: "#18"
topics: [deploy]
depends_on: [2026-12-02-hse-raw-pull, 2026-12-02-hse-from-prod]
enables: [2026-12-01-admin-split-cutover]
---

# Session: HSE Raw Load (ACTIVE)

## Problem

`tools/hse-pull` stores HSE's raw JSON on the PC (`/var/mnt/ssd/sertantai-enforcement/hse-raw/`) and pushes it to the VPS. stack#13 asks for it to be mounted read-only into the admin container as `HSE_RAW_STORE`. The app doesn't read it yet, and 8d needs it to.

**Aim:** the admin app loads new and changed HSE cases and notices from `HSE_RAW_STORE` every hour, with no HTTP call.

Plan: `~/.claude/plans/greedy-wobbling-yao.md`, approved 2026-12-03.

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

- ⬜ Build: `RawStore` and the HTTP-free builders (`CaseScraper`, `NoticeScraper`, `NoticeProcessor.process_enriched` and the upsert), with tests
- ⬜ Build: `RawStoreCursor`, then `ash.codegen` and `ash.migrate` — Jason's go
- ⬜ Build: `RawLoader`, `mix hse.raw_load` and the fixture-store tests
- ⬜ Build: the `:load_hse_raw` schedule, the switch-off of the live HSE schedules, `HSE_RAW_STORE`; tests
- ⬜ Test: the profile's Checks (summariser for long output)
- ⬜ Run: the dev load and an idempotent re-run — Jason's go (dev DB write)
- ⬜ Docs: CLAUDE.md (scraping), the design doc, the README, `hse-api.md`; the note to HSE stays parked for Jason
- ⬜ Close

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

- The live HSE notice paths (`Agencies.Hse`, `HseNoticeCoordinator`) enrich a notice, then `process_notice/2` fetches it again: twice the requests.
- `HseNoticeCoordinator`'s "updated" notices go to create and fail on the identity; the new upsert could fix it.
- The note to HSE asking to allow the VPS (drafted in `.claude/reviews/2026-12-02-hse-vps-review.md`): Jason sends it.

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
