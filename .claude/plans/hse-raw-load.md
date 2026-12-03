# Plan: HSE raw load — the admin app reads the raw store

**Type:** `feature` · **Resumes:** `2026-12-03-hse-raw-load` (pending stub) · **Issue:** #18 (feeds 8d)
**Version:** none. The repo has no `.claude/versions/`; that's brief #43.
**Open briefs:** #42 (version baseline) and #43 (roadmap); not taken here.
**GlitchTip:** no enforcement project.

## Context

**Why.** HSE refuses the VPS, so `tools/hse-pull` pulls HSE's JSON on Jason's PC. It stores the JSON as raw files and pushes them nightly to `~/sertantai-data/enforcement/hse-raw` on the VPS (session `hse-from-prod`). stack#13 mounts that folder read-only into the admin container as `HSE_RAW_STORE`. The app doesn't read it yet, and 8d needs it to.

**The contract** (`tools/hse-pull/README.md`): `index.jsonl` is append-only, one line per file written:

```
{kind, id, path, sha256, change: new|changed}
```

Each record has its own folder:
- `cases/<id>/`: `case`, `breaches` and `linked`;
- `notices/<id>/`: `notice` and `breaches`.

**What I found:**
- **Cases need no search row.** `case.json` has `caseNo`, `defendant`, `dateOffenceStarted`, `localAuthority` and `mainActivity`, which is what `CaseScraper.scrape_case_by_id/2` already builds from. Its `dateOffenceStarted` matched the search row's `offenceDate` (4593195).
- **Cases are already idempotent.** `CaseProcessor.process_and_create_case/2` turns a duplicate into an update (`handle_duplicate_case_update`).
- **Notices need no search row either.** `notice.json` has `recipient`, `noticeTypeDesc`, `noticeIssuedDate`, `laDesc`, `mainActivity`, `industry` and `country`.
- **But notices can't load from stored data yet:**
  - `NoticeProcessor.process_notice/2` fetches the details and breaches itself, so it can't take stored data;
  - a notice that already exists fails on the identity `unique_regulator_per_agency`. There's no update path, and the coordinator's "updated" notices fail the same way.
- **The dev DB overlaps the store very little:** 10 of the store's 220 cases and 263 of its 6,940 listed notices. The notice details haven't been fetched yet; the timer brings them in from 2026-12-04.
- **The paused state needs Oban Pro.** AshOban's `state :paused` raises without Pro, so switching a schedule off needs another route.

**Jason's choices (2026-12-03):**
- the offset goes in a new Ash resource;
- the live HSE schedules are replaced by the loader, and **switched off, not deleted**.

**Aim:** the admin app loads new and changed HSE cases and notices from `HSE_RAW_STORE` every hour, with no HTTP call.

## Approach

### 1. `Scraping.Hse.RawStore`: reading the store (pure, no DB)

- **`read_new(store, offset, max_lines)`** returns `{:ok, lines, new_offset}`:
  - it reads only complete lines, ending `\n`, from `offset`;
  - it decodes each line with Jason;
  - a bad line is a `{:error, {:bad_line, offset}}`.
- **`records(lines)`** keeps unique `{:case | :notice, dir}` pairs, in order:
  - `dir` is the line's `path` folder (already percent-encoded);
  - `search` lines are skipped.
- **`read_json(store, path)`** gunzips a file and decodes it, giving `{:ok, term}` or `{:error, _}`. A missing optional file (`linked`, `breaches`) gives `nil`.

### 2. Shared HTTP-free builders (small refactors, same behaviour)

- **`CaseScraper`:**
  - `basic_from_detail/1` is taken out of `scrape_case_by_id/2`;
  - `related_from(linked, case_no)` is taken out of the private `related_cases/2`, which then calls it.
- **`NoticeScraper`:**
  - `breaches_from(list)` is taken out of `get_notice_breaches/2`;
  - a new `basic_from_detail(detail)` builds the search-row fields from the detail: `regulator_id`, `offender_name` (`recipient`), `offence_action_type` (`noticeTypeDesc`), `offence_action_date` (`noticeIssuedDate`), `offender_local_authority` (`laDesc`), `offender_sic` (`mainActivity`) and `offender_country` (`country`).
- **`NoticeProcessor`:**
  - `process_notice/2` = fetch, then a new public **`process_enriched/2`** (the current body after the fetch). The live callers don't change;
  - a new **`upsert_notice_from_processed/2`** creates the notice. If it already exists, it reads the notice (`regulator_id` and HSE) and updates it with `Notice :update`, using the same attributes and keeping its offender.

### 3. `Scraping.Hse.RawLoader`: one batch

`run(store, actor, max_lines: 2_000)`:
1. Read the cursor named `"hse"`.
2. Run `RawStore.read_new`.
3. Load each record:
   - **a case:** `basic_from_detail` and `details_from(detail, breaches, related_from(linked))`, merged into a `%ScrapedCase{}`, then `CaseProcessor.process_and_create_case/2`;
   - **a notice:** `basic_from_detail`, `notice_details_from` and `breaches_from`, then `process_enriched` and `upsert_notice_from_processed`.
4. Advance the cursor to `new_offset`.
5. Return `{:ok, %{lines, cases, notices, created, updated, errors, offset}}`.

**A record that fails** is logged with its id and counted in `errors`, and the cursor still moves past it. It's reloaded when its file changes, or by a full re-read (`--from-start`). No store means `{:ok, %{skipped: :no_store}}`.

### 4. The cursor: `EhsEnforcement.Scraping.RawStoreCursor` (new Ash resource)

**In the `Scraping` domain, table `raw_store_cursors`:**
- `name` (string, an identity);
- `byte_offset` (integer, default 0);
- `lines_read` (integer);
- `last_line_ts` (string);
- timestamps.

**Actions:** `:read`; `:advance`, a create that upserts on `name`; `:reset` (the offset back to 0).

**Policies:** the same `Admin.Actor` checks as the other Scraping resources.

**Migration:** `mix ash.codegen hse_raw_cursor`. Strip `prefix: "public"`. `mix ash.migrate` applies it to both schemas (Jason's go).

### 5. The schedule: on, and the live HSE ones off

- **The new schedule:** `Case` gets the scheduled action `:load_hse_raw`, `"20 * * * *"`, queue `:scraping`, `max_attempts 1`. It runs the action `:load_hse_raw`, whose body is `ScheduledScrapes.hse_raw/2`, which calls `RawLoader.run`.
- **The store setting:** `config :ehs_enforcement, :hse_raw_store`, from `HSE_RAW_STORE` in `runtime.exs`; `nil` when unset.
- **The switch-off:**
  - a new `config :ehs_enforcement, :schedules_off, [ScheduledScrapeHse, WeeklyScrapeDeep]` (worker modules);
  - `Application.oban_child/0` drops those workers' entries from the crontab that `AshOban.config/2` built;
  - the `schedule` blocks, their actions and their workers all stay, so emptying the list turns them back on;
  - a comment beside them points to the switch.

### 6. `mix hse.raw_load`

For the dev load and for reloads:
- the options are `--store PATH` (default `HSE_RAW_STORE`), `--max-lines N`, and `--from-start` (`:reset` first);
- it runs as `Actor.system("mix:hse.raw_load")`;
- it loops batches until nothing is new and prints the totals.

### 7. Tests

**The fixture store:** a test helper builds it in a tmp dir from the existing `test/fixtures/hse/api/*.json`, gzipped and with an `index.jsonl`. There are no binary fixtures.

**`RawStore`:**
- partial last line not read;
- the offset advanced exactly;
- `search` lines skipped;
- the three case lines give one record;
- a bad line is an error.

**`RawLoader`, in DataCase:**
- a case is created with its fields and offences, and the `related` string;
- a notice is created with its fields;
- the cursor is advanced;
- **an idempotent second run:** 0 lines, and the row counts don't change;
- **a changed file:**
  - a new `case.json` with another fine and a `changed` line → the case is updated, not duplicated;
  - the same for a notice summary;
- a notice already in the DB is updated, not an error;
- no store → skipped;
- `--from-start` reloads with no duplicates.

**The others:**
- the refactored builders, against the existing scraper tests, which stay green;
- **the schedule:** the built Oban config holds the `LoadHseRaw` cron and not `ScheduledScrapeHse` or `WeeklyScrapeDeep`;
- Companies House matching is stubbed the way `notice_processor_test.exs` already stubs it.

### 8. Docs

- `lib/ehs_enforcement/scraping/CLAUDE.md`: the loader, the cursor, the switch-off;
- `admin-production-split.md` §4: the loader's place;
- `tools/hse-pull/README.md`: the app's side of the contract;
- `docs-dev/dev/scraping/hse-api.md`: a line on the loader.

## Scope

**In:**
- new: `scraping/hse/raw_store.ex`, `raw_loader.ex`, `scraping/resources/raw_store_cursor.ex` (+ migration and snapshot), `lib/mix/tasks/hse.raw_load.ex`;
- changed: `CaseScraper`, `NoticeScraper` and `NoticeProcessor` (the builders and `process_enriched`/upsert), `Case` (the `:load_hse_raw` action and schedule), `ScheduledScrapes`, `application.ex` (the switch-off filter), `config.exs`, `runtime.exs`;
- tests, and the docs in §8.

**Out:**
- the live paths' double notice fetch (parked);
- the `HseNoticeCoordinator` "updated" bug, beyond the new upsert being available (parked);
- the history register and the temporary register;
- the stack mount (stack#13);
- deploying an image.

**Image role:** admin only. Oban and the schedule run only in the admin image. The cursor table goes into both schemas, as every migration does, and the tenant never reads it.

**Cross-service:** the stack (stack#13 already asks for `HSE_RAW_STORE` and the mount). Auth, the hub and nginx are untouched.

## Pass rule (fixed)

1. Every test named in §7 is present and passes.
2. The profile's Checks pass:
   - both roles' `mix test --warnings-as-errors`;
   - compile, format, credo, `ash.codegen --check`;
   - dialyzer, sobelow, deps-audit.
3. The live scraper tests are unchanged and green: `case_scraper`, `notice_scraper`, `notice_processor`, `case_processor`.
4. **The built crontab** (in an `iex` read, and in the test) has `LoadHseRaw` and no `ScheduledScrapeHse` or `WeeklyScrapeDeep`.
5. **The dev load** (Jason's go): `mix hse.raw_load` against `/var/mnt/ssd/…/hse-raw`:
   - 220 cases loaded, 0 errors, with 10 updated and 210 created (±, given the dev overlap);
   - **a second run:** 0 lines, and no change in the `workbench.cases` HSE count;
   - every notice detail fetched by then loads with 0 errors.
6. The hooks pass, `session_index.py --check` is clean, and `git status` is clean.

**The stop.** Back to Jason if:
- the migration would touch anything but the new table;
- a refactor changes a live scraper test's expectations;
- the dev load errors on more than 2 % of records, or creates duplicate cases;
- 4 hours pass.

## Todos (feature phases)

- ⬜ Build: `RawStore` and the HTTP-free builders (`CaseScraper`, `NoticeScraper`, `NoticeProcessor.process_enriched` and the upsert), with tests
- ⬜ Build: `RawStoreCursor`, then `ash.codegen` and `ash.migrate` — Jason's go
- ⬜ Build: `RawLoader`, `mix hse.raw_load` and the fixture-store tests
- ⬜ Build: the `:load_hse_raw` schedule, the switch-off of the live HSE schedules, `HSE_RAW_STORE`; tests
- ⬜ Test: the profile's Checks (summariser for long output)
- ⬜ Run: the dev load and an idempotent re-run — Jason's go (dev DB write)
- ⬜ Docs: CLAUDE.md (scraping), the design doc, the README, `hse-api.md`; the note to HSE stays parked for Jason
- ⬜ Close

## Agents

`sertantai:summariser` for long check output. No Fable calls.

## Runs that write (each Jason's go)

- `mix ash.codegen` and `mix ash.migrate` (the dev DB);
- the dev load (`mix hse.raw_load`);
- the push to GitHub.

## Time box

4 hours of session time.
