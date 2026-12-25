# Plan: HSE case updates (#41) and 0.3.3

**Type:** `bugfix` · **Slug:** `2026-12-25-hse-case-updates` · **Issue:** #41
**Aim:** a reloaded HSE case that HSE has changed updates our copy of that case, and only that case, is counted as updated, and is re-checked for 3 months after first sight.
**Version:** `"0.4"`, Must row 4 (#41, "A re-scrape updates a known case").

## Context

#41 (2026-11-28) listed three faults. `46ec655d` (0.2.0) fixed point 2 (`duplicate_error?/1` matches the identity's constraint). What's left, checked on 2026-12-25:

- **Point 3, the update path (hits prod):** the raw loader (`scraping/hse/raw_loader.ex`, hourly in prod's admin) sends each changed case through `HSE.CaseProcessor.process_and_create_case/2`. A duplicate goes to `handle_duplicate_case_update/4` (`scraping/hse/case_processor.ex:369`), which looks the case up by `regulator_id` alone with `read_one`.
  - In dev, **431 of 6,526 live HSE cases share their `regulator_id` with an EA case** (a read-only count of `workbench.cases`). For those, `read_one` fails, the update never happens, and `RawLoader.case_result/2` still counts `:updated`.
  - `update_existing_case_with_scraping_data/5` returns the duplicate `{:error, _}` even after a successful update.
  - `HseCaseCoordinator` (`scraping/api/hse_case_coordinator.ex:208`) counts that as a failure and never counts an update.
  - `Agencies.Hse.find_and_update_existing_case/2` (`scraping/agencies/hse.ex:727`) reads by `regulator_id` with `limit: 1`, so it can stamp the EA case.
- **Point 1, change detection:**
  - HSE's search results carry no fine, costs, result or hearing date. The live coordinator runs only from Jason's desktop, against dev, so nothing it finds reaches prod, which gets HSE only through the raw store.
  - `tools/hse-pull` (on the desktop, nightly timer 02:30) re-fetches a case's details only in its first 30 days after first sight (`run.rs:30`, `refetch_recent`). For the catch-up cohort (about 2026-12-02), re-checks stop around 2027-01-01.
  - The store shows 13 changed case files against 227 new since the catch-up. They're `caseSummary` in 10, one address, and the two withdrawals; no fine, costs, result or hearing date has changed yet.
- **Plan review** (`sertantai:plan-reviewer`, on Jason's direction): it chose C. Its blocker (an update would go on to re-create the case's offences and fail on `unique_case_sequence`) is checked and fixed below, and so are its other findings. Report: `.claude/reviews/2026-12-25-hse-case-updates-plan.md`.

**Jason's choices (2026-12-25):**
- point 1 is C, in this session, with a **3-month** re-check;
- **leave offences** on an update;
- include the deploy (0.3.3).

## Approach

1. **Scope the lookups to HSE** with `regulator_id == ^id and agency.code == :hse`, the filter `HseCaseCoordinator.filter_against_db/2` uses:
   - `handle_duplicate_case_update/4`;
   - `Agencies.Hse.find_and_update_existing_case/2`.
   - **Out:** `CaseScraper.case_exists?/2` and `cases_exist?/2`, and `CaseProcessor.create_cases/2` with `Case :duplicate_detection`. They have no caller in `lib/` (dead code, as in #27).
2. **An honest result from `process_and_create_case/2`:**
   - `create_case/2` puts Ash metadata `:scrape_result` on the record (`Ash.Resource.put_metadata/3`): `:created` on a create, `:updated` after a successful `update_case_from_scraping`.
   - A failed update or lookup returns `{:error, {:update_failed, reason}}`, logged as an error.
   - **An update skips the offences** (Jason): the `with` creates offences only when `:scrape_result` is `:created`, so an update never meets `unique_case_sequence`.
   - The update adds `offence_breaches` to its attrs (the action already accepts it).
   - `create_cases_individual/2` (`case_processor.ex:555`), whose only caller is the dead `create_cases/2`, keeps counting `{:ok, _}`. That's no harm, and it isn't touched.
3. **The callers count it:**
   - `RawLoader.case_result/2` maps `:created` and `:updated` from the metadata, and `{:update_failed, _}` to an error. The summary keys stay the same.
   - `HseCaseCoordinator` counts `:updated` as updated.
   - In `Agencies.Hse`, an `{:ok, case}` with `:updated` counts as `:existing` (`cases_existing`, as a duplicate does today) and logs "updated". It doesn't call `refresh_existing_case/2`, so there's no `last_synced_at` stamp, which `case.ex:416` says scraping shouldn't set. `{:update_failed, _}` counts as an error. The old duplicate branch stays, for an error from another path.
4. **hse-pull re-checks for 3 months:**
   - `REFETCH_DAYS` becomes 90, for cases only; notices stay at 30. The re-fetch is still spent last, inside the cap.
   - About 230 cases over 90 days is a few requests a night.
   - Files: `tools/hse-pull/src/run.rs`, `tests/pull.rs` (a case first seen 60 days ago is re-fetched; a notice 60 days ago isn't), and the README's line 75.
   - Then `cargo fmt --check`, `cargo clippy -- -D warnings` and `cargo test`, and `./install.sh` on the desktop (Jason's go). The timer stays as it is.
5. **The live coordinator stays as it is** (a known case with the same date counts as existing). #41 records why.
6. **Tests first**, in ExUnit (no HSE calls):
   - `test/ehs_enforcement/scraping/hse/raw_loader_test.exs`: an HSE case and an EA case share a `regulator_id`. The store carries a changed fine for the HSE one. The reload updates the HSE case only, leaves the EA case and the offences untouched, and counts `updated: 1, errors: 0`. Before the fix, the update doesn't happen and the run still counts `updated: 1`.
   - A failed update: the EA case alone holds the ID, so the HSE-scoped lookup finds nothing and the result is `{:update_failed, :not_found}`, counted as an error.
   - `test/ehs_enforcement/scraping/api/hse_case_coordinator_*_test.exs`: `scrape_batch/5` with the `Req.Test` stubs (`:hse_req_plug`) and a known case whose `offence_action_date` differs counts `updated: 1`.
7. **Release and deploy 0.3.3.**
   - The start gate: `release.sh 0.3.3`, push, CI, `build.sh`, `test-container.sh`, `deploy-dev.sh`.
   - The prod gate: `push.sh`; `--check-only` and the rollback line (`./scripts/deployment/deploy-prod.sh --rollback 2026-12-24-f17a407`) before the first write; `--pull`; `--backup-db`; `--pin`; `--migrate` (expected 0: no migration); `--up`; `--up admin`; `build-frontend.sh` and `deploy-frontend.sh`; `--smoke`; `--check-only`.

## Scope

- **In:**
  - `scraping/hse/case_processor.ex`, `scraping/hse/raw_loader.ex`, `scraping/api/hse_case_coordinator.ex` and `scraping/agencies/hse.ex`, with their tests;
  - `tools/hse-pull` (`run.rs`, `tests/pull.rs`, the README);
  - CHANGELOG, the session doc, v0.4 row 4, and a #41 comment.
- **Out:**
  - offences on update (stale breaches go to the Findings);
  - storing `caseSummary` (a new field, so a migration: a Finding);
  - the live coordinator's detection;
  - the notices (their upsert is already right);
  - the dead `create_cases/2` path and `case_exists?/2`;
  - the other agencies;
  - any migration, identity or `/api` change.
- **Image role:** admin (the raw loader, the coordinators). hse-pull runs on the desktop. **Cross-service:** none.

## Pass rule (fixed)

1. The shared-ID test fails before the fix and passes after. So do the failed-update test, the coordinator-count test and hse-pull's 90-day test.
2. The profile's Checks and hse-pull's cargo checks all pass.
3. 0.3.3 runs healthy in dev, then in prod (the deploy's checks; Jason's own checks, or recorded as not done). The next hourly raw load after the deploy is clean.
4. hse-pull is installed with the 90-day window (`hse-pull --version` or the binary's date, and the timer unchanged).
5. v0.4 Must row 4 ✅; #41 commented and closed on Jason's go, with point 1's decision recorded.

**The stop:**
- a migration or identity change is needed;
- the raw loader's summary keys or an `/api` shape would change;
- hse-pull's state format would need a migration;
- a deploy step fails;
- 4 hours pass.

## Todos

- Reproduce: the shared-ID, failed-update and coordinator-count tests; hse-pull's 90-day test
- Fix: HSE-scoped lookups; `:scrape_result` metadata; offences only on create; the callers count it
- Fix: hse-pull re-checks cases for 90 days; cargo checks; `./install.sh` (your go)
- Verify: the profile's Checks; push (your go); CI green
- Verify: release 0.3.3, build, local check, dev (start gate)
- Verify: prod (prod gate); the next hourly raw load clean
- Close: Findings (stale offences, `caseSummary`), #41 comment and close (your go), session close

## Agents

- `sertantai:plan-reviewer` (Fable): already run, on Jason's direction. Its report is saved to `.claude/reviews/` after approval.
- `sertantai:summariser` for long output.

## Runs that write (each Jason's go)

- The pushes.
- `release.sh 0.3.3` and its tag.
- The builds and `push.sh`.
- `deploy-dev.sh`.
- Every prod stage.
- `./install.sh` for hse-pull.
- #41's comment and close.

## Time box

4 hours, including the deploy.

## Verification

- ExUnit in both roles, plus the full Checks.
- `cargo test` in `tools/hse-pull`.
- `test-container.sh`.
- In prod: the smoke and `--check-only`, then the next `load_hse_raw` log and GlitchTip.
