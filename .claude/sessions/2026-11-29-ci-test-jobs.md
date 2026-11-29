---
session: CI test jobs
type: bugfix
status: closed
opened: 2026-11-29
closed: 2026-11-29
plan: .claude/plans/2026-11-29-ci-test-jobs.md
issue: "#19"
outcome: success
summary: >
  Both CI test jobs (Elixir 1.18.4, admin and tenant) pass on main for the first time in at
  least 40 runs (run 46291902396). Three causes, each found only once the one before was
  fixed: the dev-only AshDiagram task, the CI Postgres port, and about 37 test files of
  compile warnings. Hub brief #24 was already done in the files; proven and closed.
decisions:
  - what: "Map the CI Postgres service to 5434 rather than make test.exs read an env var (Jason)"
    why: "One line; the local Docker port stays the single value"
    result: "Create database and both migration passes green in CI"
  - what: "Fix all ~37 test files here, past the stop's 5 (Jason)"
    why: "CI already passed every test; only the warnings aborted the run, and 4c needs CI as its net"
    result: "Both test jobs green; 3 dead test files of removed code deleted"
lessons:
  - "A red CI step hides every step after it: the compile fix only revealed the DB port, and that only revealed the test warnings. Budget push rounds for a long-red pipeline."
  - "Elixir's 'default value for the last optional argument is never used' means the lowest-arity call never happens, i.e. the first default is unused, not the last."
  - "A parser that keeps one location per warning misses repeat sites of an undefined function: verify with a full local run before pushing."
  - "Local 1.20 and CI 1.18 warn differently (1.20 adds unused require and type checks): judge CI fixes on CI's list."
artifacts:
  - lib/mix/tasks/diagrams.generate.ex
  - .github/workflows/ci.yml
  - 34 test files changed; 3 deleted (breaches_deduplication_test, hse_notices_test, notice_scraping_integration_test)
enables:
  - 2026-11-29-admin-split-actor-sweep
---

# Session: CI test jobs (CLOSED)

## Problem

None of the last 40 CI runs on main is green: both test jobs (Elixir 1.18.4 / OTP 27.2) stop at `mix compile --warnings-as-errors`, so CI hasn't run a test. Under 1.18 the only app warnings are in `lib/mix/tasks/diagrams.generate.ex` (`AshDiagram` is dev-only). This is a slice of #19, done before 4c so 4c's sweep has CI running the tests. Hub brief #24 rides along: its file work is already done, so only the proof and the close are left.
Plan: `~/.claude/plans/greedy-wobbling-yao.md`, approved 2026-11-29.

## Todo

- ✅ Reproduce: the CI compile failure, from run 46282400527 (done in planning) and locally (`MIX_ENV=test mix compile --force --warnings-as-errors`, filtered to the file)
- ✅ Fix: guard `diagrams.generate.ex` on `AshDiagram`; both roles' local tests green
- ✅ Verify: push (Jason's go), then read both CI test jobs; fix what 1.18 shows next, within the stop
- ✅ Verify: #24's refused fake-tenant commit; comment on and close #24 (Jason's go); comment on #19 with what's left
- ✅ Close

## Pass rule (fixed)

1. `MIX_ENV=test mix compile --force --warnings-as-errors` gives no warning from `diagrams.generate.ex` locally (1.20), in both roles; `MIX_ENV=dev mix help diagrams.generate` still lists the task.
2. In CI on the pushed commit, `Test admin` and `Test tenant` both pass every step, including `Run tests`.
3. Locally, both roles have 0 failures (admin ≥ 1,200, tenant ≥ 37).
4. #24: a test commit with a fake tenant name (`SERTANTAI_TENANT_NAMES=<scratch file>`) is refused by the hook and leaves no commit; `drift.sh --repo enforcement` LIGHT and CALLS PASS.
5. Format clean; credo on changed files.

**The stop:** back to Jason if CI's 1.18 run shows more than about 5 files of new warnings or test failures; if a failure isn't reproducible locally and would need more than two push rounds; or if the fix needs a dependency or workflow change.

## Scope

- **In:** `lib/mix/tasks/diagrams.generate.ex`; warnings and failures that only CI's 1.18 test jobs report; #24's proof and close.
- **Out (stays with #19):** Dialyzer's unused filters (5, plus `.dialyzer_ignore.exs:12` possibly); the frontend format check (`prettier-plugin-svelte`); credo under 1.20; the rest of the 1.20 warnings and the legacy LiveViews.
- **Image roles:** both (the same compile).
- **Cross-service:** none. #24's close is reported to the hub (its `/fleet-check` re-runs drift). Drift's INDEX, AGENTS and DEPLOY columns aren't #24's: reported only.

## Dependencies

- ✅ `2026-11-29-admin-split-retire-login` (4b, closed, success)

## Parking list

## Detail

- Reproduced locally: `MIX_ENV=test mix compile --force` gave 7 warnings in `diagrams.generate.ex`; after the guard, 0 in both roles, 0 in dev, and `mix help diagrams.generate` still lists the task. Both roles green (admin 1,200, tenant 37, 0 failures); format and credo clean. Commit `fix(ci)` after `f200c61c`.
- #24 proof: `SERTANTAI_TENANT_NAMES=<scratch file with a fake name>` + `git commit --allow-empty` naming it: refused by commit-msg ("tenant name in the commit message"), rc 1, HEAD unchanged. Drift (planning): LIGHT PASS, CALLS PASS.

- CI run 46291902396 (f2f9c593): `Test admin` and `Test tenant` both pass every step. Admin 1,476 tests, 0 failures (26 excluded, 250 skipped); tenant 0 failures (1,439 excluded, i.e. 37 run). Three push rounds: compile (d2044632), DB port (2b809212), test warnings (4f08a2cd). Still red, out of scope (#19): Frontend Check formatting; Code Quality (Dialyzer).

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Major | CI / `config/test.exs:29` | Run 46289413755 (9491b507): both test jobs now pass Compile and Check formatting, then fail at Create database: `config/test.exs` connects to `localhost:5434` (the local dev port, since `206e761d`), but the CI Postgres service maps `5432:5432`. Latent: CI never got past compile before | Take (Jason: map 5434 in CI) | `ci.yml` service port `5434:5432` |
| 2 | Major | 37 test files | Run 46290562102 (75957ec3): DB and migrations pass; Run tests passes every test (admin 1,502 run, 0 failures; tenant 0 failures) then aborts on ~106 compile warnings in ~37 test files: past the stop's 5 files | Take (Jason: fix them all here) | Unused vars/imports/aliases and unused defaults fixed; tenant route warnings → plain paths; processing_log_test → Info API; 3 dead files deleted (breaches_deduplication, hse_notices, notice_scraping_integration: tested removed code) |
| 3 | Nit | `no_live_children.ex:55` | 50 Ash runtime warnings "Comparing values with nil" when the record's id is nil; logged, not compile warnings, and a nil id has no children, so the result is right | Parked | With 4c, which reworks this file's `authorize?: false` anyway |
| 4 | Nit | local (1.20) | Locally `mix test --warnings-as-errors` still aborts: 1.20-only "unused require" in ~24 test files, a type-check in `client_test.exs:167`, and #19's lib warnings. 1.18 (CI) raises none of these | Parked | #19 |

## Outcome

**Success.** Commits: f200c61c (opened), d2044632 (diagram task), 9491b507, 2b809212 (CI DB port), 75957ec3, 4f08a2cd (test warnings), f2f9c593, plus this close.

Pass rule:
1. **PASS:** the test build gives 0 warnings from `diagrams.generate.ex` in both roles; `mix help diagrams.generate` still lists the task in dev.
2. **PASS:** run 46291902396: `Test admin` and `Test tenant` pass every step (admin 1,476 tests, 0 failures; tenant 0 failures).
3. **PASS:** locally admin 1,200 passed, tenant 37 passed, 0 failures.
4. **PASS:** the fake-tenant commit was refused with no commit made; drift LIGHT and CALLS PASS. #24 closed.
5. **PASS with a note:** format clean; credo on the diagram task clean; on the changed test files credo crashes under 1.20 (#19), so not run.

Issues: #24 closed with the proof; #19 commented (done and left: Dialyzer filters, the frontend prettier plugin, credo under 1.20, the 1.20-only warnings), left open.
Docs: none changed. No process or contract changed; the CI fixes are in the workflow and the tests.
Next: 4c (`2026-11-29-admin-split-actor-sweep`), now with CI running the tests. Finding 3 goes with it.

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| 2026-11-29 | — | — | No agents used | — | — |
