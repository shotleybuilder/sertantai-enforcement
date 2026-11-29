# Plan: CI Test Jobs (a slice of #19), plus hub brief #24

**Type:** `bugfix` · **Issues:** #19 (part), #24 · **Session:** `.claude/sessions/2026-11-29-ci-test-jobs.md`
**Before:** 4c (`2026-11-29-admin-split-actor-sweep`, pending), so its ~120-file sweep has CI running the tests.

## Context

None of the last 40 runs on main is green. Both test jobs (`Test admin`, `Test tenant`, Elixir 1.18.4 / OTP 27.2) stop at **Compile application** (`mix compile --warnings-as-errors`), so CI has not run a test in that time. Run 46282400527 (the 4b push) shows why:

- **The only app warnings under 1.18 are in `lib/mix/tasks/diagrams.generate.ex`** (7 call sites, lines 82–145): `AshDiagram` is `only: :dev` (`mix.exs:143`), so in `MIX_ENV=test` it's undefined.
- The other two files in the log (`ash_json_api/.../json_schema.ex`, `ash_events/.../action_wrapper_helpers.ex`) are **dependency** warnings from `mix deps.compile`; they don't fail the app compile.
- #19's ~110 warnings are Elixir 1.20's (local). CI runs 1.18, which sees far fewer.

Behind the compile step, not yet reached in CI: `mix format --check-formatted`, `mix ehs.migrate`, `mix test --warnings-as-errors`. Those may show more (test-file warnings, or tests that pass on 1.20 and fail on 1.18).

**Hub brief #24 is already done:** `.githooks/sertantai-light.sh` is byte-identical to the hub master (`cmp`), the docs-only call is in `pre-commit:226` and `pre-push:285` (since `cb72da9f`), and `devkit/drift.sh --repo enforcement` gives LIGHT PASS, CALLS PASS. What's left is the issue's proof (a refused fake-tenant commit) and closing it. Drift's other columns (INDEX DRIFT, AGENTS DRIFT:local+pr, DEPLOY MISSING) aren't #24's; they're reported only.

**Aim:** both CI test jobs run the tests and pass on main; #24 is proven and closed.

## Fix

1. `diagrams.generate.ex`: wrap the module in `if Code.ensure_loaded?(AshDiagram) do … end`, so it's compiled only where the dependency is (dev). The task stays usable in dev (`mix diagrams.generate`). I'm not adding `:test` to the dependency, because that pulls a dev tool into the test build.
2. Whatever the next CI steps show under 1.18: test-file warnings, format, or test failures, fixed in place if they're small (see the stop).

## Scope

- **In:** `lib/mix/tasks/diagrams.generate.ex`; warnings and failures that only CI's 1.18 test jobs report; #24's proof and close.
- **Out:**
  - Dialyzer: 5 unused filters, plus the diagram filter in `.dialyzer_ignore.exs:12`, which may become unused too;
  - the frontend format check (`prettier-plugin-svelte` isn't installed; the Svelte session);
  - credo under 1.20;
  - the rest of #19's 1.20 warnings and the legacy LiveViews.

  All of these stay with #19.
- **Image roles:** both (the same compile).
- **Cross-service:** none. #24's close is reported to the hub (its `/fleet-check` re-runs drift).

## Pass rule (fixed)

1. `MIX_ENV=test mix compile --force --warnings-as-errors` gives no warning from `diagrams.generate.ex` locally (1.20), in both roles; `MIX_ENV=dev mix help diagrams.generate` still lists the task.
2. In CI on the pushed commit, `Test admin` and `Test tenant` both pass every step, including `Run tests`.
3. Locally, both roles have 0 failures (admin ≥ 1,200, tenant ≥ 37).
4. #24: a test commit with a fake tenant name (`SERTANTAI_TENANT_NAMES=<scratch file>`) is refused by the hook and leaves no commit; `drift.sh --repo enforcement` LIGHT and CALLS PASS.
5. Format clean; credo on changed files.

**The stop:** back to you if CI's 1.18 run shows more than about 5 files of new warnings or test failures; if a failure isn't reproducible locally and would need more than two push rounds; or if the fix needs a dependency or workflow change.

## Todos (phases of `bugfix`)

- ⬜ Reproduce: the CI compile failure, from run 46282400527 (done in planning) and locally (`MIX_ENV=test mix compile --force --warnings-as-errors`, filtered to the file)
- ⬜ Fix: guard `diagrams.generate.ex` on `AshDiagram`; both roles' local tests green
- ⬜ Verify: push (your go), then read both CI test jobs; fix what 1.18 shows next, within the stop
- ⬜ Verify: #24's refused fake-tenant commit; comment on and close #24 (your go); comment on #19 with what's left
- ⬜ Close

## Agents

`summariser` (Haiku) for long test and CI logs. No Fable agents.

## Runs that write (each needs your go)

1. Pushes to GitHub (one per CI round).
2. GitHub issue comments and closes: #24 closed; #19 commented on, left open.

## Time box

1–2 hours. If CI's 1.18 test run opens a larger problem, I'll stop at the stop rule and park it on #19.
