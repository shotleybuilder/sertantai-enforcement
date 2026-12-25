---
session: HSE case updates and 0.3.3
type: bugfix
status: closed
opened: 2026-12-25
closed: 2026-12-25
version: "0.4"
plan: .claude/plans/hse-case-updates.md   # approved 2026-12-25
issue: "#41"
depends_on: [2026-12-24-scrape-errors]
outcome: success
summary: >
  #41 is fixed and shipped as 0.3.3 (prod on 2026-12-25-fe545e1). A changed HSE case now updates our
  HSE copy only (431 HSE cases share their ID with an EA case, and their updates never ran), and the
  counts say created, updated or failed. tools/hse-pull re-checks a case for 90 days after first sight.
decisions:
  - what: point 1 by hse-pull's re-check (option C), 90 days for cases, 30 for notices
    why: the plan reviewer chose C (the live coordinator's finds never reach prod); Jason set 3 months
    result: REFETCH_CASE_DAYS 90, installed on the desktop 2026-12-25
  - what: an update leaves the case's offences as they are
    why: Jason, 2026-12-25; no real breach change in 3 weeks of the store
    result: offences only on :created; Finding 7 parked
  - what: the result is Ash metadata :scrape_result on {:ok, case}; a failed update is {:error, {:update_failed, _}}
    why: the issue's "return {:ok, record}", without breaking callers that match {:ok, _}
    result: the raw loader, HseCaseCoordinator.count_saved/2 and Agencies.Hse count from it
lessons:
  - The plan reviewer's blocker was real; an {:ok} from the update would have run on into offence creation and failed on unique_case_sequence.
  - Reading the raw store's changed files showed what HSE actually changes (caseSummary, an address), which none of our update fields cover.
  - Another session deployed auth a minute before the prod writes; a recheck 90 s later before going on was enough.
artifacts:
  - lib/ehs_enforcement/scraping/hse/case_processor.ex, raw_loader.ex
  - lib/ehs_enforcement/scraping/api/hse_case_coordinator.ex, scraping/agencies/hse.ex
  - test/ehs_enforcement/scraping/hse/raw_loader_test.exs, test/ehs_enforcement/scraping/api/hse_case_coordinator_count_test.exs
  - tools/hse-pull/src/run.rs, tests/pull.rs, README.md
  - CHANGELOG.md (0.3.3), .claude/versions/v0.4.md, .claude/reviews/2026-12-25-hse-case-updates-plan.md
enables:
  - "v0.4 Must row 5: #31 (SEPA penalties)"
---

# Session: HSE case updates and 0.3.3 (CLOSED)

## Problem

#41's points 1 and 3 are still open after `46ec655d` fixed point 2.

- **Point 3:** the raw loader's update of a known HSE case looks the case up by `regulator_id` alone. 431 of 6,526 HSE cases in dev share their ID with an EA case; for those the update never happens, yet the case is still counted as updated. The update also reports `{:error, _}` even when it succeeds.
- **Point 1:** `tools/hse-pull` re-checks a case only in its first 30 days.

Jason, 2026-12-25:
- point 1 is C, with a 3-month re-check in hse-pull;
- leave the offences on an update;
- include the deploy (0.3.3).

This is v0.4 Must row 4. Plan: `~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md`, approved 2026-12-25. Plan review: `.claude/reviews/2026-12-25-hse-case-updates-plan.md`.

## Todo

- ✅ Reproduce: the shared-ID, failed-update and coordinator-count tests; hse-pull's 90-day test
- ✅ Fix: HSE-scoped lookups; `:scrape_result` metadata; offences only on create; the callers count it
- ✅ Fix: hse-pull re-checks cases for 90 days; cargo checks; `./install.sh` (your go)
- ✅ Verify: the profile's Checks; push (your go); CI green
- ✅ Verify: release 0.3.3, build, local check, dev (start gate)
- ✅ Verify: prod (prod gate); the next hourly raw load clean
- ✅ Close: Findings (stale offences, `caseSummary`), #41 comment and close (your go), session close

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

## Scope

- **In:**
  - `scraping/hse/case_processor.ex`, `scraping/hse/raw_loader.ex`, `scraping/api/hse_case_coordinator.ex` and `scraping/agencies/hse.ex`, with their tests;
  - `tools/hse-pull` (`run.rs`, `tests/pull.rs`, the README);
  - CHANGELOG, this doc, v0.4 row 4, and a #41 comment.
- **Out:**
  - offences on update;
  - storing `caseSummary`;
  - the live coordinator's detection;
  - the notices;
  - the dead `create_cases/2` and `case_exists?/2`;
  - the other agencies;
  - any migration, identity or `/api` change.
- **Image role:** admin. hse-pull runs on the desktop. **Cross-service:** none.

## Dependencies

- ✅ `2026-12-24-scrape-errors` (0.3.2 in prod, `2026-12-24-f17a407`)

## Runs that write (each Jason's go)

- The pushes.
- `release.sh 0.3.3` and its tag.
- The builds and `push.sh`.
- `deploy-dev.sh`.
- Every prod stage.
- `./install.sh` for hse-pull.
- #41's comment and close.

## Start gate (Jason's go, 2026-12-25)

- Pushed `93abe01b..a7b04117` (pre-push green) ✓
- `release.sh 0.3.3`: `fe545e1a`, tag v0.3.3; only the version files and CHANGELOG ✓; CI green on `fe545e1a` (5 jobs) ✓
- `build.sh`: `2026-12-25-fe545e1`, tenant 331 MB, admin 332 MB ✓
- `test-container.sh`: 21 ✓, 0 FAIL ✓
- `deploy-dev.sh`: dev DB dumped (`sertantai_enforcement_dev-2026-12-25-085035.dump`, 391 entries), 0 migrations in both schemas, both healthy, `/health` 0.3.3, 401 and 403 ✓; `deploy-dev.sh --check` ✓

## Rollback line

- Previous tag: `2026-12-24-f17a407` (0.3.2), tenant and admin, healthy at `--check-only` on 2026-12-25 (pinned and running, up 10 h).
- Command: `./scripts/deployment/deploy-prod.sh --rollback 2026-12-24-f17a407`
- `.env` backup: `.env.bak-2026-12-25-3`. DB dump: `~/backups/sertantai_enforcement_prod-2026-12-25.dump` (59,766,679 bytes, mode 600, 391 entries). 0.3.3 has no migrations, so a rollback needs no restore.
- Dependencies at the start: auth `2026-12-25-a2fb43a`, started ~1 min before (another session's deploy), healthy, and still healthy 90 s later (up 3 min); oauth2-proxy up 2 weeks.

## Deploy (prod gate: Jason's go, 2026-12-25)

- `push.sh 2026-12-25-fe545e1`: both images pushed ✓
- `--check-only`: prod on `2026-12-24-f17a407`, all healthy, `.env` mode 600, disk 58% ✓
- `--pull 2026-12-25-fe545e1`: nothing restarted ✓
- `--backup-db`: `sertantai_enforcement_prod-2026-12-25.dump`, 59,766,679 bytes, mode 600, 391 entries ✓
- `--pin`: dev runs the tag (both healthy); only `SERTANTAI_ENFORCEMENT_VERSION` changed (backup `.env.bak-2026-12-25-3`) ✓
- `--migrate`: 0 in `workbench`, 0 in `public` ✓
- `--up` and `--up admin`: both up, `/health` 200 ✓
- `build-frontend.sh` and `deploy-frontend.sh`; `--check-only` OK; the site 200 ✓

## Verify

- `--smoke`: exit 0, every line ✓ (both healthy, tenant `/health` 0.3.3 matches the label, admin 403 without the gate's headers, the site 200).
- Final `--check-only`: tenant and admin on `2026-12-25-fe545e1`, healthy, 0.3.3; auth untouched by this deploy (`2026-12-25-a2fb43a`, up 5 min against 3 at the recheck); oauth2-proxy up 2 weeks.
- Jason's own prod check: not checked (remote on mobile).
- `load_hse_raw` on 0.3.3 at 09:20 UTC: "Scheduled job hse_raw completed" in prod and in dev, no error logged; GlitchTip: no new event.

## Parking list

None.

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 2 | Info | tests | Each new test failed first. Shared ID: `MultipleResults` (count 2), the fine stayed 27,300, and the run still counted `updated: 1` (prod's bug). Failed update: `updated: 1` for an update that never ran. Processor and coordinator: no `:scrape_result`, no `count_saved/2`. hse-pull: a case first seen 60 days ago wasn't re-fetched. All pass after the fixes; the scraping suite 736 passed, 73 skipped; hse-pull 27 + 13 passed, clippy `-D warnings` and fmt clean. | Fixed | this session |
| 3 | Low | tests | Deviations from the plan's tests: (a) the failed update is forced with an archived HSE case (it still holds the unique key, and reads hide it), not "an EA case alone": the identity is per agency, so an EA-only ID just lets the HSE case be created. (b) The coordinator's count is tested through a new `HseCaseCoordinator.count_saved/2` and `CaseProcessor.process_and_create_case/2`, not `scrape_batch/5`, whose stubbed run would spend 3 s per HSE request. The tests are in a new file: `hse/case_processor_test.exs` is skipped as a whole (`@moduletag :skip`). | Accepted | this session |
| 4 | Low | `agencies/hse.ex` | `find_and_update_existing_case/2` uses the expression filter (`regulator_id == ^id and agency.code == :hse`) the coordinator already uses, in place of a keyword filter, because the `Agencies.Hse` path has no test. | Accepted | this session |
| 5 | Info | checks | All the profile's Checks pass on `b7b0948c`: admin 1,461 passed (243 skipped), tenant 96, frontend 503; compile, format, credo, codegen, dialyzer, sobelow, deps-audit and both builds. Dialyzer first flagged an unmatched `with` in the coordinator, now `report_save_error/3`. | Fixed | `b7b0948c` |
| 6 | Info | hse-pull | Jason's go, 2026-12-25: `./install.sh` rebuilt and installed `~/.local/bin/hse-pull` (dated 2026-12-25 08:33, was 2026-12-02), built from `b7b0948c` with the 90-day case window. The timer is still enabled; next run 2026-12-26 02:44. (The script's "timer NOT enabled" line is its fixed message; `is-enabled` says enabled.) | Fixed | `b7b0948c` |
| 7 | Low | `case_processor.ex` | An update leaves the case's offences as they are (Jason). If HSE ever corrects a breach, the offences go stale: their fines may no longer add up to the case's total, and an added or removed breach is missed. In 3 weeks the store has no real breach change (the 2 changed breach files are the withdrawn cases). Revisit if the 90-day re-check shows one. | Parked | — |
| 8 | Low | HSE data | HSE's real case changes in 3 weeks are `caseSummary` (10 cases) and one address; we store neither (`caseSummary` appears only as a blank search parameter in `hse/api.ex`). Storing the summary needs a new `cases` field and a migration. | Parked | — |
| 1 | Info | plan review | `sertantai:plan-reviewer` gave a Blocker, 5 Majors and a Nit; all were triaged into the approved plan (report: `.claude/reviews/2026-12-25-hse-case-updates-plan.md`). It chose C for point 1. | Fixed | the plan |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| 2026-12-25 | sertantai:plan-reviewer | Fable | Review the draft plan; point 1's options | 83,986 | Blocker confirmed and fixed in the plan; chose C |

## Outcome

0.3.3 is in prod (`2026-12-25-fe545e1`), and #41 is closed.

**The pass rule:**
1. PASS: the shared-ID, failed-update and coordinator-count tests and hse-pull's 90-day test each failed first, and pass after the fixes.
2. PASS: the profile's Checks (admin 1,461, tenant 96, frontend 503; compile, format, credo, codegen, dialyzer, sobelow, deps-audit, both builds; then the pre-push hook and CI on `fe545e1a`) and hse-pull's cargo checks.
3. PASS: healthy in dev (21 container checks, `deploy-dev.sh` and `--check`) and in prod (smoke, final `--check-only`). The 09:20 raw load was clean in prod and in dev. Jason's own checks were not done (remote on mobile).
4. PASS: hse-pull installed on 2026-12-25 from `b7b0948c`, with the timer still enabled.
5. PASS: v0.4 Must row 4 ✅; #41 commented and closed, with point 1's decision.

**Findings:** 1-2, 5-6 fixed; 3-4 accepted deviations; 7 (stale offences) and 8 (`caseSummary`) parked.

**Docs:** `tools/hse-pull/README.md` (the re-fetch windows). No CLAUDE.md, `docs-dev/` or routing change: the scraping CLAUDE.md's raw store notes still hold.

**Changelog:** 0.3.3's Fixed and Operators entries.

