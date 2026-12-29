---
session: Scheduled-jobs log line
type: feature
status: active
opened: 2026-12-29
version: "0.4"
issue: "#56"
plan: ~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md
---

# Session: Scheduled-jobs log line (ACTIVE)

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
- ⬜ Build: copy `ScheduledLog` and its test (`cp`, byte-identical); attach in `Application.start/2` (admin)
- ⬜ Build: the 11 worker renames (the table); `hse_raw_schedule_test` and `scheduled_jobs_test:119` updated
- ⬜ Build: the log-line tests (metrics ok, hse_raw failed, the 11 enabled names via `line/5`)
- ⬜ Build: CLAUDE.md lines, CHANGELOG (operators: the line, the names, the deploy note)
- ⬜ Verify: drift JOBS PASS; all checks, both roles
- ⬜ Close: `/sertantai:session-close`; on Jason's go, the stack note and the #56 comment and close

## Runs that write

Commits by path. Jason's go: the push; the #56 comment and close; the stack message. No DB writes. At the next batched deploy: read prod `workbench.oban_jobs` for jobs in flight under the old worker names first.

## Findings

| # | Finding | Triage | Fix |
|---|---|---|---|
| 1 | Plan review (7 findings, all Take): option A; `cp` not `sync.sh` (MISSING master); `hse_raw_schedule_test` pins workers; pinned tests through `line/5`; the attach line; the pre-deploy `oban_jobs` read; docs wording. | Take, folded into the plan | Plan |

## Parking

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| 2026-12-29 | sertantai:plan-reviewer | Fable | Review the #56 plan; judge the naming options | 71,678 | 6 Major, 1 Nit; A chosen; all Take |
