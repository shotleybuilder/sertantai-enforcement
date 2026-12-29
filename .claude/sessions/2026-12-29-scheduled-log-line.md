---
session: Scheduled-jobs log line
type: feature
status: closed
opened: 2026-12-29
closed: 2026-12-29
version: "0.4"
issue: "#56"
plan: .claude/plans/scheduled-log-line.md
outcome: success
summary: >
  Enforcement's cron jobs log the fleet's [scheduled] line through Sertantai.ScheduledLog (byte-identical
  copies, attached in the admin image). Eleven AshOban workers were renamed so the derived names are the
  digest's (hse_raw, ea, nrw, caa, opss, orr; new mca, sepa, caa_undertakings, fra, metrics). drift JOBS PASS (2ebc9828).
decisions:
  - what: Rename the AshOban workers rather than the digest's registry (option A)
    why: "The standard says a name never changes once the digest knows it; a plan review Jason directed chose A"
    result: The six registered names kept; five new names for stack; the CAA name clash gone
lessons:
  - "Oban.Testing.perform_job re-raises a worker's exception after the telemetry fires, so a failure test wraps it in assert_raise and then checks the log"
  - "sync.sh copies only adopted masters; a MISSING column is wired by hand (cp) the first time"
artifacts:
  - lib/sertantai/scheduled_log.ex
  - test/sertantai/scheduled_log_test.exs
  - lib/ehs_enforcement/application.ex
  - lib/ehs_enforcement/enforcement/resources/case.ex
  - lib/ehs_enforcement/enforcement/resources/notice.ex
  - lib/ehs_enforcement/enforcement/resources/metrics.ex
  - test/ehs_enforcement/oban/scheduled_log_test.exs
  - CLAUDE.md
  - CHANGELOG.md
enables:
  - Stack's digest sees all eleven enforcement jobs (after the stack note and the next deploy)
---

# Session: Scheduled-jobs log line (CLOSED)

Plan approved by Jason 2026-12-29 (`~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md`), after a plan review he directed (`.claude/reviews/2026-12-29-scheduled-log-line-plan.md`).

## Problem

#56: stack's ops digest reads a standard `[scheduled] job=<app>.<job> status=… duration_ms=…` line (stack `docs/standardisation/SCHEDULED_JOBS.md`), and enforcement still writes legacy "Scheduled job <x> completed|failed" lines. The fleet's `Sertantai.ScheduledLog` (hub#59) writes the line from Oban telemetry, naming a job after its worker module, and AshOban's worker names (`LoadHseRaw`, `ScheduledScrapeEa`…, two `MonthlyScrapeCAA`) don't give the digest's names (`hse_raw`, `ea`…).

## Aim

Every enforcement cron job writes the fleet's line, under names the digest recognises.

## Scope

- **In:** `lib/sertantai/scheduled_log.ex` and its test (fleet copies); `lib/ehs_enforcement/application.ex`; the `worker_module_name`s in `case.ex`, `notice.ex`, `metrics.ex`; `test/ehs_enforcement/oban/` and `hse_raw_schedule_test.exs`; CLAUDE.md, the scraping CLAUDE.md, CHANGELOG.
- **Out:** removing the legacy lines; the stack repo (a message only); job behaviour, crons, queues; `:schedules_off`.
- **Image role:** admin. **Cross-service:** stack's digest registry (a message on Jason's go).

## Pass rule

1. The two copies are byte-identical to the hub's master; `drift.sh` JOBS is PASS.
2. A cron run logs `status=ok` and a failing one `status=failed` at error level (tests).
3. Every enabled cron worker's name is unique and the one stack is told; `hse_raw`, `ea`, `nrw`, `caa`, `opss`, `orr` match the digest (a test checks the full list).
4. `oban_config/0` still leaves out the two switched-off HSE workers.
5. All the profile's checks pass, both roles.

**The stop:** AshOban rejects the renamed workers; prod jobs in flight under old names can't be waited out (at the deploy); half the time box (1.5 hours).

## Todo

- ✅ Review: plan-reviewer on this plan (Jason's direction); triaged into this plan (option A); report saved to `.claude/reviews/`
- ✅ Build: copy `ScheduledLog` and its test (`cp`, byte-identical); attach in `Application.start/2` (admin)
- ✅ Build: the 11 worker renames (the table); `hse_raw_schedule_test` and `scheduled_jobs_test:119` updated
- ✅ Build: the log-line tests (metrics ok, hse_raw failed, the 11 enabled names via `line/5`)
- ✅ Build: CLAUDE.md lines, CHANGELOG (operators: the line, the names, the deploy note)
- ✅ Verify: drift JOBS PASS; all checks, both roles
- ✅ Close: `/sertantai:session-close`; on Jason's go, the stack note and the #56 comment and close

## Runs that write

Commits by path. Jason's go: the push; the #56 comment and close; the stack message. No DB writes. At the next batched deploy: read prod `workbench.oban_jobs` for jobs in flight under the old worker names first.

## Findings

| # | Finding | Triage | Fix |
|---|---|---|---|
| 1 | Plan review (7 findings, all Take): option A; `cp` not `sync.sh` (MISSING master); `hse_raw_schedule_test` pins workers; pinned tests through `line/5`; the attach line; the pre-deploy `oban_jobs` read; docs wording. | Take, folded into the plan | Plan |
| 2 | The failure test uses a `chmod 000` index. It would pass the open as root, so it assumes the suite runs unprivileged, as it does locally and on GitHub's runners. | Accepted | — |
| 3 | At the next batched deploy, read prod's `workbench.oban_jobs` for jobs that are available, scheduled, retryable or executing under the old worker names, before the new admin image starts. Wait them out, or cancel them on Jason's go. | Parked: the next deploy's prepare step (the changelog says so) | — |

## Parking

- The stack note (Jason's go): the 5 new names and their gaps (sepa, mca and caa_undertakings 32d; fra and metrics 8d); the 6 known names unchanged, with `caa` now logged; `LEGACY_LINE` can go once the standard lines show; the standard's example `enforcement.weekly_scrape_nrw` should be corrected.
- #56: comment and close (Jason's go).
- The pre-deploy `oban_jobs` read (Finding 3).

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| 2026-12-29 | sertantai:plan-reviewer | Fable | Review the #56 plan; judge the naming options | 71,678 | 6 Major, 1 Nit; A chosen; all Take |

## Outcome

The scheduled-jobs line is in, under the digest's names (`2ebc9828`).

Pass rule:
1. **PASS.** `diff` against the hub's master is empty for both files, and drift JOBS is PASS.
2. **PASS.** The metrics run logs `status=ok`. The `hse_raw` run with an unreadable index logs `status=failed` at error level. A run that isn't cron logs nothing.
3. **PASS.** The 11 crontab workers give 11 unique names, exactly the list stack is told. `hse_raw`, `ea`, `nrw`, `caa`, `opss` and `orr` are the digest's own.
4. **PASS.** `hse_raw_schedule_test` still shows the two HSE scrapes off and `HseRaw` hourly.
5. **PASS.** Format, compile, credo, codegen, Sobelow, the audit and Dialyzer all pass. Admin role: 1,674 tests pass. Tenant role: 225 pass.

Docs: CLAUDE.md (the line and the naming rule) and the scraping CLAUDE.md. Changelog: Added, for operators, with the deploy note. Cross-service: stack's digest registry needs the stack note (Parking).
