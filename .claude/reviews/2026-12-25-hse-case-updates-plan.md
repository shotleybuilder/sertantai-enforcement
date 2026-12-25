# Plan review: HSE case updates (#41), draft

- Reviewer: `sertantai:plan-reviewer` (Fable), on Jason's direction, 2026-12-25
- Target: the draft plan (point 1 open), `~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md`; standard `plan`
- Triage by the main session follows each finding.

### Update success runs into offence creation — Blocker
- Where: Approach 2; `lib/ehs_enforcement/scraping/hse/case_processor.ex:132-154, 269, 555`
- Finding: Today the duplicate path returns `{:error, _}`, which short-circuits the `with`. Once an update returns `{:ok, case}`, the `with` goes on to `create_case_offences/3` for a case that already has offences. `Ash.bulk_create` then meets `unique_case_sequence` (`enforcement/resources/offence.ex:128`), so every update would return an error, and the existing test `raw_loader_test.exs:69` would see `errors: 1`. The plan doesn't say what an update does with offences, or whether `offence_breaches` joins `update_attrs` (the action accepts it, `case.ex:411`; the update omits it). `create_case/2` is also called by `create_cases_individual` (`:555`), which would count an update as created.
- Fix: Decide what happens to offences on update (skip, replace or upsert) and whether `offence_breaches` is updated. Say which function attaches the metadata and how `:555` counts it.
- **Triage: confirmed** (`case_processor.ex:132-154`). Jason chose "leave offences": the final plan creates offences only on `:created`, adds `offence_breaches` to the update, puts the metadata on in `create_case/2`, and leaves `:555` as it is (its only caller, `create_cases/2`, has no caller in `lib/`).

### Point 1 isn't buildable as written; choose C — Major
- Where: "Point 1: change detection"; Todo "Fix: point 1 as decided"
- Finding: The cited facts check out, with one exception below.
  - **Confirmed:** the search fields (`case_search_page.json`), `case_scraper.ex:182-187`, `needs_update?` (`hse_case_coordinator.ex:175`, `hse_notice_coordinator.ex:174`), `REFETCH_DAYS = 30` keyed on first-seen (`tools/hse-pull/src/run.rs:30, 276-292`), and README lines 55 and 75.
  - **Unevidenced:** "a case first appears with its result… later corrections" has no file behind it. The desktop store's index (`/var/mnt/ssd/sertantai-enforcement/hse-raw/index.jsonl`) shows 227 new case files, 13 changed case files and 2 changed breaches files since the catch-up of about 2026-12-02. So HSE does change cases, roughly 6% in three weeks.
  - **My choice: C.**
    - **B (and so D)** runs only on the desktop against dev's `workbench`. Prod reads only the raw store (`raw_loader.ex:1-7`), so nothing B finds reaches prod. It also adds two requests at 3 s for each known case on every manual scrape.
    - **A alone** drops every change made more than 30 days after first sight. If the whole catch-up cohort was first seen around 2026-12-02 (I didn't read `state.json`), it leaves the window around 2027-01-01.
    - **C** uses the path that already reaches prod. A full current-register re-fetch is about 227 × 3 = 680 requests, inside the 1,500 cap, and re-fetches are spent last.
  - C still leaves choices open: the window or cadence, cases only or notices too, and the state shape.
- Fix: Jason picks C's parameters. One option is cases only, every current-register id re-fetched on a 7-day rotation, with notices left at 30 days. Name the files (`run.rs`, `tests/pull.rs`, the README), the cargo checks, and `./install.sh` as a run that writes. The live coordinator stays as in A, and #41 records that. This could be its own session, if run before the cohort's window closes.
- **Triage: confirmed** (13 changed and 227 new, counted by the main session). The main session also found what changed: `caseSummary` in 10 cases, one address, and the 2 withdrawals; no fine, costs, result or hearing date. Both changed breaches files belong to the withdrawn cases. Jason chose C, in this session, with a 3-month window (`REFETCH_DAYS` 90, cases only).

### `Agencies.Hse` counting undecided — Major
- Where: Approach 1 and 3; `lib/ehs_enforcement/scraping/agencies/hse.ex:402-425, 486, 727`
- Finding: After the change, an update arrives in the `{:ok, case_record}` branch, which counts `:created`. "Existing-and-refreshed" doesn't say three things:
  - which session counter is used;
  - whether `find_and_update_existing_case/2` (the `last_synced_at` stamp, which `case.ex:416` says scraping shouldn't set) is still reached;
  - how `{:error, {:update_failed, _}}` is counted there.
- Fix: State the branch, the counter and the fate of the `last_synced_at` write.
- **Triage: accepted.** The final plan's Approach 3 names the branch, the counter (`cases_existing`), no `last_synced_at` stamp, and `{:update_failed, _}` as an error.

### "Every lookup" names two of four — Major
- Where: Approach 1
- Finding: Two other lookups by `regulator_id` alone are not mentioned: `CaseScraper.case_exists?/2` (`hse/case_scraper.ex:139`) and `:duplicate_detection` (`case.ex:645`, used by `create_cases/2`, `case_processor.ex:324`).
- Fix: List each as in or out, with the reason.
- **Triage: accepted.** Both are out: `case_exists?/2` is called only by `cases_exist?/2`, and neither `cases_exist?/2` nor `create_cases/2` has a caller in `lib/` (dead code).

### Tests under-specified — Major
- Where: Approach 4; Pass rule 1
- Finding:
  - "A failed update counts as an error" doesn't say how the failure is forced.
  - "The coordinator counts the update" names no entry point. `process_and_save_cases` is private and fetches details, and a known case reaches it only when `offence_action_date` differs.
  - Test files aren't named.
- Fix: Name the files, the entry point (`scrape_batch/5` with `Req.Test` stubs and a differing date), and the failure mechanism.
- **Triage: accepted.** The final plan's Approach 6 names the files, the entry point and the failure mechanism (an EA-only ID, so the HSE lookup finds nothing).

### Deploy has no rollback or stage list — Major
- Where: Approach 5; "Runs that write"
- Finding: The standard requires prod steps to carry a rollback. The deployment README (`scripts/deployment/README.md:154`) says to record the rollback line before the first write. The plan gives no previous tag (`2026-12-24-f17a407` per `git log`), no stage order, and doesn't say whether `--migrate` or `--backup-db` run.
- Fix: Add the ordered stages, the `--rollback <tag>` line, and "no migration".
- **Triage: accepted.** The final plan's Approach 7 has them.

### Wording — Nit
- Where: Context; Point 1 facts
- Finding: `agencies/hse.ex` is `scraping/agencies/hse.ex`. `:schedules_off` is in `config/config.exs:182`, so the schedules are off in every environment, not only prod.
- Fix: Correct both.
- **Triage: accepted.** The paths are corrected in the final plan.
