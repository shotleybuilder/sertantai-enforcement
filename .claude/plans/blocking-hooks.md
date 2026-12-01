# Plan: Blocking git hooks, and a clean tree to pass them

**Type:** `ops` · **Session:** new, `.claude/sessions/2026-11-30-blocking-hooks.md` · **Issues:** #19, #36 (closed by this work; Jason's go), #12 (stays open, gets the ignore file)
**References:** legal `.githooks/{pre-commit,pre-push}` (credo diff ratchet :173-204, frontend scoping :94-140 and :290-336, `.deps-audit-ignore`); compliance `.githooks/pre-push` (Dialyzer exit 2 blocks, `sertantai-light.sh` calls), compliance `.tool-versions` and `ci.yml` (Elixir 1.20.4 / OTP 29.1.1); enforcement `.githooks/README.md`; step 7's Findings 12–15 and 6c's Finding 21.

> Restored into the repo on 2026-12-01: the `~/.claude/plans/greedy-wobbling-yao.md` copy was overwritten when #12's session was planned. Later decisions (Decision 1: Homebrew's 1.20.5 / OTP 29.1.3 / Node 26.13.1, no mise; Decision 4: `docs.yml` removed) are in the session doc and supersede the versions below.

## Context

Enforcement's hooks don't stop bad commits or pushes, so CI is the first real check:
- Dialyzer and credo are **advisory** in the hooks (#19), and so is `deps.audit` (#12). Step 7 added 2 Dialyzer errors (29 → 31) and nothing local noticed.
- The hooks run **no frontend checks**. Step 7's unformatted `.svelte` pages reached CI.
- **The toolchain differs:** this machine runs Elixir 1.20.5 / OTP 29 (Homebrew, unpinned), while CI runs 1.18.4 / 27.2 and the Dockerfile 1.18.2 / 27.2. So local warnings, credo (which crashes under 1.20) and Dialyzer don't match CI's.
- CI itself is red on Dialyzer, frontend lint, the type check and the tests (#36), and `docs.yml` doesn't parse.

**Jason's choices (2026-11-30):**
- Move CI and Docker to **Elixir 1.20.4 / OTP 29**, as compliance does.
- **Every check blocks, and this session fixes every failure.**
- `deps.audit` gets a committed ignore file for today's advisories; the upgrades stay in #12's own session.

**Aim:** local commits and pushes run the same checks as CI, every check blocks, and the tree passes them all, so `main`'s CI is green.

## Backlog to clear (measured 2026-11-30)

| Check | Now | Target |
|---|---|---|
| `mix compile --warnings-as-errors` (1.20, test env) | 42 warnings | 0, in both roles, dev and test |
| `mix credo --strict` | crashes (credo 1.7.13 under 1.20) | credo 1.7.19, 0 issues |
| `mix dialyzer` | 31 errors in CI (1.18) | 0 under 1.20; narrow, commented ignores only for false positives |
| `mix deps.audit` | 36 advisories, 14 packages | 0 un-ignored; `.deps-audit-ignore` lists the 36, each tied to #12 |
| `npm run format:check` | passes (with 90dc9f00) | passes |
| `npm run lint` | ~250 errors | 0 |
| `npm run check` / `check:admin` | 360 errors | 0 / 0 |
| `npm run test:run` | 27 failures (stale `src/routes/page.test.ts`) | 0 |
| `npm run build` / `build:admin` | pass | pass |
| `mix test` admin / tenant | pass | pass |

## Approach

**1. Toolchain** (the base for everything else):
- `.tool-versions`, as compliance: `erlang 29.1.1`, `elixir 1.20.4-otp-29`, `nodejs 26.10.0`. Node 26 / npm 11 matches the lockfile this machine writes (#36 item 3).
- `mise install` (Jason's go). Then check that `mise exec` / the shims win over Homebrew's 1.20.5 in the shell that git hooks run in.
- CI `env`: `ELIXIR_VERSION: '1.20.4'`, `OTP_VERSION: '29.1.1'`, `NODE_VERSION: '26.x'`. The PLT cache key already includes the versions.
- `Dockerfile` and `Dockerfile.debug`: `ELIXIR_VERSION=1.20.4`, `OTP_VERSION=29.1.1`, and a `hexpm/elixir` Debian tag that exists for that pair (checked on Docker Hub before editing). The prod image changes only when step 8 builds it; a local `docker build` to prove it is Jason's go.
- A fresh `deps.get`, `_build` and PLT under the new versions.

**2. Backend to clean:**
- Bump credo to 1.7.19 (`mix deps.update credo`; mix.lock changes).
- Fix the 42 warnings: unused requires and aliases, unreachable clauses, `||` always executing, type-checker warnings. Then check the dev build and the tenant build too.
- `mix credo --strict` to 0, by fixing the code, not by disabling checks. If a check is wrong for this codebase, disable it in `.credo.exs` with a comment, and list each one in the session doc.
- Dialyzer to 0. Prune the 7 unused filters in `.dialyzer_ignore.exs`. A new ignore needs a one-line reason and the narrowest match.
- `.deps-audit-ignore` (legal's format): the 36 IDs, grouped by package, each pointing at #12.
- Both test suites stay green.

**3. Frontend to clean** (Svelte 4.2.20, no runes):
- **Lint:** fix by rule. Where a rule doesn't fit the code (e.g. `no-explicit-any` in test mocks), turn it off for those files in `eslint.config.js`, with a comment.
- **Type check:** fix the 360 errors, in both builds.
- **Tests:** rewrite or delete the stale landing-page test (`src/routes/page.test.ts`), which tests a dashboard the homepage doesn't have.
- **`docs.yml`:** fix the YAML, or remove the workflow if it's no longer wanted (Jason's call when we get there).

**4. Hooks that block** (mirroring CI's commands; the shared light check stays first in each):
- **pre-commit:**
  - first, a **toolchain guard**: `elixir --version` and `node --version` must match `.tool-versions`, or the hook stops with how to fix it;
  - then, blocking in order: `mix format --check-formatted` (staged Elixir files); `MIX_ENV=dev mix compile --warnings-as-errors`; `mix credo --strict`; `mix ash.codegen --check`;
  - when `frontend/` files are staged: `npm run format:check`, `npm run lint`, `npm run check` and `check:admin`.
- **pre-push**, blocking:
  - `mix dialyzer` (exit 2 blocks; a stale PLT blocks with the rebuild command), `mix sobelow --exit`, and `mix deps.audit --ignore-advisory-ids=<.deps-audit-ignore>`;
  - `mix test --warnings-as-errors` in both roles (`ENFORCEMENT_ROLE=tenant MIX_BUILD_PATH=_build/test_tenant`);
  - when the pushed range touches `frontend/`: `npm run test:run`, `npm run build` and `build:admin`;
  - `deps.unlock --check-unused` reports only, as in CI.
- **Mechanics:**
  - the `advisory()` wrapper is deleted;
  - the docs-only skip stays (the hub's rule);
  - the dead `usage_rules.check` step is removed;
  - **CI's `continue-on-error`** on `deps.audit` goes, now that the ignore file exists, so CI matches the hooks. `deps.unlock` stays report-only.

**5. Prove the hooks block.** For each check, run the hook script directly against a staged, deliberately bad change: a warning, a credo issue, a Dialyzer error, an unformatted `.svelte` file, a lint error, a type error, a failing test. Each must exit 1 and name the check. Then reset the change. No bad commit is ever made, and there's no `--no-verify`.

## Scope

- **In:** `.githooks/{pre-commit,pre-push,README.md}`; `.tool-versions` (new); `.github/workflows/{ci.yml,docs.yml}`; `Dockerfile`, `Dockerfile.debug`; `mix.exs` and `mix.lock` (credo only); `.credo.exs`; `.dialyzer_ignore.exs`; `.deps-audit-ignore` (new); the backend files with warnings or Dialyzer or credo issues; `frontend/{eslint.config.js,src/**}` for lint and type fixes; `frontend/src/routes/page.test.ts`; CLAUDE.md (the toolchain, the hooks).
- **Out:**
  - the dependency upgrades (#12's session);
  - feature changes; any behaviour change to fix a type error goes back to Jason first;
  - `sertantai-light.sh` (the hub's master copy);
  - the session profile's stale `format:check` note (hub devkit; an FYI);
  - prod.
- **Image role:** both. The code fixes span both images; the Dockerfile base changes for both builds.
- **Cross-service:**
  - **hub:** an FYI on the profile note, and on enforcement now being on 1.20.4 like compliance (for the audit 6c was waiting on);
  - **stack:** step 8's image is built on 1.20.4 / OTP 29.

## Pass rule (fixed)

1. `.tool-versions` exists. In a fresh shell in the repo, `elixir --version` prints 1.20.4 / OTP 29 and `node --version` 26.
2. Every row of "Backlog to clear" meets its target, run locally under the pinned toolchain.
3. `.githooks/pre-commit` and `pre-push` contain no `advisory` call. `grep -n "continue-on-error: true" .github/workflows/ci.yml` shows only `deps.unlock`.
4. The block test (Approach 5) passes for each of the 8 deliberate failures: exit 1, naming the check.
5. A real commit and a real push pass the hooks with no `--no-verify`. The push is Jason's go.
6. CI on `main` after the push: every job green, and `docs.yml` parses (or is removed).
7. No test changed in meaning: each deleted or rewritten test is listed in the session doc with its reason.

**The stop.** Go back to Jason if:
- the pinned toolchain can't be installed, or the hooks can't be made to run under it;
- a type or lint fix would change behaviour;
- Dialyzer under 1.20 needs more than about 10 new ignores;
- at **hour 4**, more than half the frontend errors (lint + check, ~610 at the start) remain. Then split the rest into a follow-on session, with the hooks' frontend gate held until it's done.

## Todos (phases of `ops`)

- ⬜ Prepare: `.tool-versions` (erlang 29.1.1, elixir 1.20.4-otp-29, nodejs 26.10.0); `mise install` (Jason's go); clean deps/_build/PLT; CI env and Dockerfiles to 1.20.4 / 29.1.1 / Node 26; credo to 1.7.19
- ⬜ Fix: backend: 0 compile warnings (both roles, dev and test), `credo --strict` 0, Dialyzer 0, `.deps-audit-ignore` for #12's 36; both suites green
- ⬜ Fix: frontend lint to 0
- ⬜ Fix: frontend type check (`check` and `check:admin`) to 0; Vitest to 0 failures; both builds; `docs.yml`
- ⬜ Change: hooks block on everything (the toolchain guard, the backend and frontend gates, scoping, no `advisory`); CI's `deps.audit` `continue-on-error` removed; README
- ⬜ Verify: the block test for each check; a real commit; push (Jason's go); CI all green
- ⬜ Docs: `.githooks/README.md`, CLAUDE.md (toolchain and hooks); FYIs to the hub and stack; close #19 and #36 (Jason's go)
- ⬜ Close

## Agents

- `summariser` (Haiku): long output (Dialyzer, lint, svelte-check, test runs).
- No Fable agents unless Jason asks.

## Runs that write (each Jason's go)

1. `mise install` of the pinned toolchain (local installs under `~/.local/share/mise`).
2. Optional: a local `docker build` with the new base image.
3. Pushes to GitHub, including the unpushed 90dc9f00 and 6cbda0b2, which the new pre-push hook will check.
4. Closing #19 and #36.

There are no dev DB writes or migrations.

## Time box

8 hours, with the hour-4 frontend check in the stop.
