---
session: CI test jobs
type: bugfix
status: active
opened: 2026-11-29
plan: ~/.claude/plans/greedy-wobbling-yao.md   # approved 2026-11-29; copied to .claude/plans/ at close
issue: "#19"
---

# Session: CI test jobs (ACTIVE)

## Problem

None of the last 40 CI runs on main is green: both test jobs (Elixir 1.18.4 / OTP 27.2) stop at `mix compile --warnings-as-errors`, so CI hasn't run a test. Under 1.18 the only app warnings are in `lib/mix/tasks/diagrams.generate.ex` (`AshDiagram` is dev-only). This is a slice of #19, done before 4c so 4c's sweep has CI running the tests. Hub brief #24 rides along: its file work is already done, so only the proof and the close are left.
Plan: `~/.claude/plans/greedy-wobbling-yao.md`, approved 2026-11-29.

## Todo

- ✅ Reproduce: the CI compile failure, from run 46282400527 (done in planning) and locally (`MIX_ENV=test mix compile --force --warnings-as-errors`, filtered to the file)
- ✅ Fix: guard `diagrams.generate.ex` on `AshDiagram`; both roles' local tests green
- ⬜ Verify: push (Jason's go), then read both CI test jobs; fix what 1.18 shows next, within the stop
- ⬜ Verify: #24's refused fake-tenant commit; comment on and close #24 (Jason's go); comment on #19 with what's left
- ⬜ Close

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

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Major | CI / `config/test.exs:29` | Run 46289413755 (9491b507): both test jobs now pass Compile and Check formatting, then fail at Create database: `config/test.exs` connects to `localhost:5434` (the local dev port, since `206e761d`), but the CI Postgres service maps `5432:5432`. Latent: CI never got past compile before | Take (Jason: map 5434 in CI) | `ci.yml` service port `5434:5432` |
| 2 | Major | 37 test files | Run 46290562102 (75957ec3): DB and migrations pass; Run tests passes every test (admin 1,502 run, 0 failures; tenant 0 failures) then aborts on ~106 compile warnings in ~37 test files: past the stop's 5 files | Take (Jason: fix them all here) | Unused vars/imports/aliases and unused defaults fixed; tenant route warnings → plain paths; processing_log_test → Info API; 3 dead files deleted (breaches_deduplication, hse_notices, notice_scraping_integration: tested removed code) |
| 3 | Nit | `no_live_children.ex:55` | 50 Ash runtime warnings "Comparing values with nil" when the record's id is nil; logged, not compile warnings, and a nil id has no children, so the result is right | Parked | With 4c, which reworks this file's `authorize?: false` anyway |
| 4 | Nit | local (1.20) | Locally `mix test --warnings-as-errors` still aborts: 1.20-only "unused require" in ~24 test files, a type-check in `client_test.exs:167`, and #19's lib warnings. 1.18 (CI) raises none of these | Parked | #19 |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
