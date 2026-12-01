---
session: Blocking hooks
type: ops
status: closed
opened: 2026-11-30
closed: 2026-12-01
plan: .claude/plans/blocking-hooks.md   # approved 2026-11-30
issue: "#19, #36, #12"
topics: [devkit]
outcome: success
summary: >
  The toolchain is pinned (.tool-versions, read by CI and Docker). The backend and
  frontend backlogs were cleared to 0: compile warnings, credo, Dialyzer, lint, type
  check, Vitest and builds, with the frontend moved to Svelte 5. The git hooks now
  block on every check with CI's own commands (block test 11/11), and CI on main is
  green (run 46641828139), with credo and deps.audit blocking there too.
decisions:
  - what: pin Homebrew's toolchain, no mise (Decision 1)
    why: mise had nothing installed; every repo runs Homebrew's 1.20.5 / 29.1.3 / 26.13.1
    result: .tool-versions, CI and Dockerfiles on those versions; the hooks guard them
  - what: run #12's dependency upgrades first (Decision 2)
    why: Ash's input/1 warnings and the advisories go only with the upgrades
    result: .deps-audit-ignore starts empty
  - what: upgrade the frontend to Svelte 5 (Decision 5)
    why: /reports used runes on Svelte 4; Jason chose the upgrade
    result: Svelte 5.59 in legacy mode; TanStack aliased to a Svelte 5 build
  - what: push early to get CI green, then the hooks (Decision 6)
    why: CI failure emails from every push
    result: CI green on 19a2f28c, before the hooks changed
lessons:
  - Tests that mock an API the same wrong way as the code hide the bug (Finding 7); mock the library's real shape.
  - dialyxir fails on unused ignore filters, and CI runs Dialyzer in MIX_ENV=test; .dialyzer_ignore.exs can branch on Mix.env().
  - $env/static/public needs the PUBLIC_* names at check and build time, so CI needs an env file.
  - Prove a hook blocks by running it directly on a staged bad change; no bad commit is ever made.
artifacts:
  - .tool-versions, .githooks/{pre-commit,pre-push,checks.sh,deps-audit.sh,setup.sh,README.md}, .deps-audit-ignore
  - .github/workflows/ci.yml (docs.yml removed), Dockerfile, Dockerfile.debug
  - .dialyzer_ignore.exs, .credo.exs, backend fixes across lib/ and test/
  - frontend/package.json, package-lock.json, eslint.config.js, vitest.config.ts, src/**
  - CLAUDE.md, .claude/session-profile.md
enables:
  - 2026-12-01-oban-2-24
  - 2026-11-28-svelte-version-reports
---

# Session: Blocking hooks (CLOSED)

## Resumed 2026-12-01, after #12

#12 closed (`2026-12-01-dependency-upgrades`, a5ce1276): `mix deps.audit` reports no vulnerabilities, so `.deps-audit-ignore` starts empty; the 6 Ash `input/1` warnings are gone (Ash 3.38); Dialyzer is 17 (plus the 7 stale filters). Oban is held at 2.20 (stub `2026-12-01-oban-2-24`).

## Suspended 2026-12-01, for #12

Jason chose to run the dependency upgrades (#12) first (Decision 2). Done here, in 993a7410:
- the toolchain pinned and read by CI and Docker;
- `docs.yml` removed;
- the app's compile warnings: 42 → 6, the 6 being Ash's `input/1`, which #12's Ash ≥ 3.20 clears;
- `credo --strict`: 0;
- LiveView's dead wiring and two unused dependencies removed;
- both suites green (admin 1,359 passed; tenant 93 passed) with no test-file warnings.

**On resume:**
1. Re-measure under the upgraded deps: the compile (both roles, dev and test), credo, Dialyzer, `deps.audit` (write `.deps-audit-ignore` for whatever #12 leaves).
2. Then the frontend todos, the hooks, and the block test, as planned.

The current hooks are unchanged, so #12's commits aren't blocked.

## Problem

The git hooks don't stop bad commits or pushes, so CI is the first real check. Dialyzer and credo are advisory (#19), and so is `deps.audit` (#12). There are no frontend checks at all. And the local toolchain (Elixir 1.20.5 / OTP 29, unpinned) isn't CI's (1.18.4 / 27.2).

Step 7 showed the cost: it added 2 Dialyzer errors, and its unformatted `.svelte` pages reached CI unseen. CI itself is red on Dialyzer, frontend lint, the type check and the tests (#36).

Jason's choices (2026-11-30): move CI and Docker to Elixir 1.20 / OTP 29, at Homebrew's versions with no mise (Decision 1); every check blocks, and this session fixes every failure; `deps.audit` gets an ignore file, with the upgrades left to #12.

Plan: `.claude/plans/blocking-hooks.md`, approved 2026-11-30.

## Todo

- ✅ Prepare: `.tool-versions` (erlang 29.1.3, elixir 1.20.5-otp-29, nodejs 26.13.1; Decision 1, no mise); clean deps/_build/PLT; CI and Dockerfiles read or match it; credo to 1.7.19
- ✅ Fix (993a7410: app warnings 42 → 6 Ash, credo 0; #12 cleared the 6; 25278701: Dialyzer 0, the 7 stale filters gone, 2 commented ignores for `role.ex`; `.deps-audit-ignore` is written with the hooks): backend: 0 compile warnings (both roles, dev and test), `credo --strict` 0, Dialyzer 0, `.deps-audit-ignore` (empty: #12 cleared every advisory); both suites green
- ✅ Fix: frontend lint to 0 — 230 → 0 errors (04cf41b5); 106 warnings remain (CI fails on errors only)
- ✅ Fix: frontend type check (`check` and `check:admin`) to 0; Vitest to 0 failures; both builds; `docs.yml` — Svelte 5 (Decision 5, 38bdb017); check 360 → 0 both; Vitest 419 passed; both builds pass; `docs.yml` removed (Decision 4). Pushed early for CI (Decision 6)
- ✅ Change (f11451a7): hooks block on everything (the toolchain guard, the backend and frontend gates, scoping, no `advisory`); CI's `deps.audit` `continue-on-error` removed (and credo's); README. Also CLAUDE.md's toolchain-and-hooks section and the profile's Checks
- ✅ Verify: the block test for each check ✅ (11/11); a real commit ✅ (f11451a7, through the new hook); push ✅ (Jason's go, 604e7f12, through the new pre-push); CI all green ✅ (run 46641828139: 5/5 jobs, with credo and deps.audit now blocking)
- ✅ Docs: `.githooks/README.md`, CLAUDE.md (toolchain and hooks) (f11451a7); FYIs to the hub and stack ✅ (sent 2026-12-01); close #19 and #36 ✅ (Jason's go, closed with comments)
- ✅ Close

## Pass rule (fixed)

1. `.tool-versions` exists. In a fresh shell in the repo, `elixir --version` prints 1.20.5 / OTP 29 and `node --version` 26 (Decision 1).
2. Every row of the plan's "Backlog to clear" meets its target, run locally under the pinned toolchain:
   - compile warnings 0 (both roles, dev and test);
   - `credo --strict` 0;
   - Dialyzer 0;
   - `deps.audit` 0 un-ignored;
   - `format:check` passes;
   - lint 0;
   - `check` and `check:admin` 0;
   - Vitest 0 failures;
   - both builds pass;
   - both `mix test` roles pass.
3. `.githooks/pre-commit` and `pre-push` contain no `advisory` call. `grep -n "continue-on-error: true" .github/workflows/ci.yml` shows only `deps.unlock`.
4. The block test passes for each of the 8 deliberate failures: exit 1, naming the check.
5. A real commit and a real push pass the hooks with no `--no-verify`. The push is Jason's go.
6. CI on `main` after the push: every job green, and `docs.yml` parses (or is removed).
7. No test changed in meaning: each deleted or rewritten test is listed here with its reason.

**The stop:** go back to Jason if:
- the pinned toolchain can't be installed, or the hooks can't run under it;
- a type or lint fix would change behaviour;
- Dialyzer under 1.20 needs more than about 10 new ignores;
- at hour 4, more than half the frontend errors (~610 at the start) remain. Then the rest splits into a follow-on session, with the frontend gate held.

## Scope

- **In:**
  - the hooks: `.githooks/{pre-commit,pre-push,README.md}`;
  - the toolchain and CI: `.tool-versions` (new); `.github/workflows/{ci.yml,docs.yml}`; `Dockerfile`, `Dockerfile.debug`;
  - backend config: `mix.exs` and `mix.lock` (credo only); `.credo.exs`; `.dialyzer_ignore.exs`; `.deps-audit-ignore` (new);
  - the backend files with warnings, Dialyzer or credo issues;
  - the frontend: `eslint.config.js` and `src/**` for lint and type fixes; `src/routes/page.test.ts`;
  - CLAUDE.md.
- **Out:**
  - the dependency upgrades (#12);
  - feature changes;
  - `sertantai-light.sh` (the hub's master copy);
  - the session profile (hub devkit; an FYI);
  - prod.
- **Image role:** both.
- **Cross-service:**
  - **hub:** the profile's stale `format:check` note, and enforcement now on 1.20.5 / 29.1.3, compliance's file says 1.20.4 / 29.1.1 (an FYI for the audit);
  - **stack:** step 8's image is built on 1.20.5 / OTP 29.1.3 (`bookworm-20261123-slim`).

## Dependencies

- ✅ Step 7 closed (`2026-11-30-admin-split-tenant-auth`); its commits pushed 2026-12-01.
- ✅ #12 closed (`2026-12-01-dependency-upgrades`).

## Decision 1: the toolchain, with or without mise

**Question:** the plan pinned 1.20.4 / 29.1.1 (compliance's file) and installed it with `mise`. But mise has nothing installed on this machine: every repo, compliance included, runs Homebrew's Elixir 1.20.5, OTP 29.1.3 and Node 26.13.1. Install mise's versions, or pin to Homebrew's?

**Options:** (a) no mise: `.tool-versions`, CI and Docker pinned to Homebrew's versions, with the hooks' toolchain guard catching a `brew upgrade`; (b) mise installs 1.20.4 / 29.1.1 / 26.10.0 for this repo only.

**Recommendation:** (a). Nothing to install, and every repo here keeps one Elixir.

**Jason (2026-12-01):** "W/o mise". So the pins are erlang 29.1.3, elixir 1.20.5-otp-29, nodejs 26.13.1.
- CI's `setup-beam` and `setup-node` read `.tool-versions` (`version-file`, `version-type: strict`), and the cache keys hash it.
- The Dockerfiles are pinned to `hexpm/elixir:1.20.5-erlang-29.1.3-debian-bookworm-20261123-slim` (the tag is checked to exist).

## Decision 2: the Ash warnings, and the order of work

**Question:** 13 of the 42 Elixir 1.20 compile warnings are in library code. 8 came from LiveView's HEEx engine in `core_components.ex`; 6 come from Ash's generated `input/1` on resources with no action arguments (fixed only from Ash 3.20.0; we're on 3.7.6). How should they be handled?

**Jason (2026-12-01):**
- "We don't use Liveview": the 8 were in unused Phoenix components, so `core_components.ex` is cut to the flash notices and icon (the only components the layouts and home page use). No dependency change.
- The 6 Ash warnings: "Do #12 first", i.e. the dependency upgrades get their own session before this one finishes.
- The pause point: "Fix backend first, then #12": fix the app's own compile warnings and `credo --strict` here, commit, then suspend for #12.

## Decision 2a: LiveView's dead wiring

**Jason (2026-12-01):** "We don't use liveview"; asked what to do, "Remove the dead wiring".
- **Removed:**
  - the `/live` socket and the LiveDashboard request logger (`endpoint.ex`);
  - `fetch_live_flash`, which became `fetch_flash`, and the `/dev/dashboard` route (`router.ex`; `/dev/mailbox` stays);
  - `import Phoenix.LiveView.Router` and the `live_view` / `live_component` helpers (`ehs_enforcement_web.ex`);
  - the LiveView mount telemetry handlers;
  - the LiveView-socket log filter (`config/dev.exs`) and the endpoint's `live_view` signing salt;
  - the deps `phoenix_live_dashboard` and `ash_admin` (used nowhere), and `phoenix_view` with them.
- **The `phoenix_live_view` package stays.** `ash_phoenix` and `ash_cookie_consent` depend on it, and the HEEx layouts, home page and error pages use `Phoenix.Component`.

## Decision 3: shadowed clauses

**Question:** `CompaniesHouse.search_companies("")` called the API with an empty query, and `TypeCode.type_code(nil)` returned `{:error, "No result for "}`. In both, the clause meant to handle that input was shadowed by an earlier one. Fix them to do what was intended, or keep today's behaviour?

**Jason (2026-12-01):** "Do what was intended". Each clause moved above the one that shadowed it, with a test.

## Decision 4: `docs.yml`

**Jason (2026-12-01):** removed. It hadn't parsed since Aug 2025, and it committed ExDoc to `docs_dev/exdoc`, a folder that doesn't exist. The real output (`docs-dev/exdoc`) was untracked on purpose on 2026-11-28. A CI bot pushing to main would also bypass the hooks.

## Decision 5: Svelte 5

**Question:** `/reports` and its 3 charts are written in Svelte 5 runes, but the app ran Svelte 4.2.20 (pending stub `2026-11-28-svelte-version-reports`). Convert them to Svelte 4, remove the page, or upgrade the app?

**Jason (2026-12-01):** "Upgrade the app to Svelte 5".
- svelte 5.59, `@sveltejs/vite-plugin-svelte` 4 (Vite stays on 5), `svelte-check` 4. The other components are unchanged and compile in legacy mode.
- `@tanstack/svelte-table` 8 imports Svelte 4 internals, and `svelte-table-kit` (even 0.15.1) needs that v8 API, so it is aliased and overridden to `tanstack-table-8-svelte-5` (the same store API).
- Vitest uses `@testing-library/svelte`'s Vite plugin; `svelte-echarts` (unused) removed.

## Decision 6: CI first

**Jason (2026-12-01):** "we can't keep pushing broken code, my inbox is overflowing with CI failure messages … move it". So the CI-facing fixes (Dialyzer, the frontend) were finished and pushed before the hooks; no push until every CI command passed locally.

## Block test (2026-12-01)

Each case staged (or, for pre-push, left in the working tree) one bad change, ran the hook directly, then undid it. No bad commit was made. Pre-push cases ran against a fake ref range (`origin/main~5..origin/main`) that touches both sides.

| # | Hook | Bad change | Result |
|---|---|---|---|
| 1 | pre-commit | `.tool-versions` nodejs 26.0.0 | exit 1, `BLOCKED by: toolchain` |
| 2 | pre-commit | an unformatted `.ex` | exit 1, `mix format --check-formatted` |
| 3 | pre-commit | an unused variable | exit 1, `mix compile --warnings-as-errors (dev)` |
| 4 | pre-commit | `IO.inspect` | exit 1, `mix credo --strict` |
| 5 | pre-commit | a new attribute on `ScrapedCase` | exit 1, `mix ash.codegen --check` |
| 6 | pre-commit | an unformatted `.ts` | exit 1, `frontend format:check` |
| 7 | pre-commit | `debugger;` | exit 1, `frontend lint` |
| 8 | pre-commit | `const n: number = 'x'` | exit 1, `frontend check` |
| 9 | pre-push | a spec its body contradicts | exit 1, `mix dialyzer (test env, as CI)` |
| 10 | pre-push | a failing ExUnit test | exit 1, `mix test --warnings-as-errors (admin)` |
| 11 | pre-push | a failing Vitest test | exit 1, `frontend test:run` |

A clean pre-push run passed every check (exit 0). `deps.unlock --check-unused` reports `libgraph` and `number` as unused in `mix.lock` (report only, as in CI).

## Parking list

All cleared at close: EA notice updates → Finding 5; `/reports` charts → Finding 11 and the `svelte-version-reports` stub; lint warnings → Finding 12; unused deps → Finding 13 and the Oban stub.

- EA notice updates: `EaNoticeCoordinator` never re-saves an existing notice (Finding 5). A feature session, if wanted.
- `/reports`' offender and agency charts group by fields the cases rows don't have (Finding 11): in the `svelte-version-reports` stub.
- 106 frontend lint warnings (mostly `no-explicit-any`): not CI-failing; a ratchet or a later pass.
- `mix.lock` holds two unused deps (`libgraph`, `number`): `mix deps.unlock --unused`, a one-line chore.

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Fact | toolchain | `mise` is installed and activated in `~/.bashrc` but has nothing installed; every repo here, compliance included, runs Homebrew's Elixir 1.20.5 / OTP 29.1.3 / Node 26.13.1. Compliance's `.tool-versions` (1.20.4 / 29.1.1) is never used | Decision 1 | `.tool-versions` pinned to Homebrew's versions |
| 2 | Major | `Integrations.CompaniesHouse.search_companies/2` | `""` reached the API: the refusing clause sat after the clause matching every string | Take (Decision 3) | clause moved; `companies_house_test.exs` |
| 3 | Nit | `Legislation.TypeCode.type_code/1` | `nil` hit the atom clause and returned an error; the `{:ok, [""]}` clause was unreachable | Take (Decision 3) | clause moved; `type_code_test.exs` |
| 4 | Nit | `mix.lock` | `mix deps.update credo` also moved credo's own dependencies: `jason` 1.4.4 → 1.4.5, `file_system` 1.1.0 → 1.1.1, `decimal` 2.3.0 → 2.4.1 (runtime; one of #12's advisories) | Take: the test suites prove it | this session's commit |
| 5 | Nit | `Scraping.Api.EaNoticeCoordinator` | `needs_update?/2` was a stub returning `false`, so existing EA notices are never re-saved (the "updated" list is always empty). The stub is inlined with its TODO; behaviour unchanged | Parked: the EA notice update logic is feature work | — |
| 6 | Major | `/notices`, `/offences` | XSS: `/notices` built cell HTML from scraped text and rendered it with `{@html}`; `/offences` rendered `severity_category` as HTML | Take | `escapeHtml` (tested) on every `/notices` cell value; `/offences` renders text (04cf41b5) |
| 7 | Major | admin pages | `.mutate` / `.refetch` called on the svelte-query store, not its value, so they threw `TypeError`: agency save/delete, scraping config create/delete, duplicates delete, review approve/skip/flag, three refresh buttons. Hidden by tests mocking them on the store | Take (as Decision 3) | `$store?.mutate` / `$store?.refetch`; the two test mocks corrected (04cf41b5) |
| 8 | Nit | `admin/query/agencies.ts` | After a create, the optimistic agency was never removed (`withoutOptimistic` computed, unused) | Take | `removeAgency` (04cf41b5) |
| 9 | Nit | `/agencies`, `/legislation/[id]`, `db/index.client.ts`, `sync-offences.ts` | Async `onMount` cleanups were ignored, so those syncs never stopped; `clearDB` called a missing `getAllKeys`; the offences sync called `unsubscribeAll` on `subscribe()`'s return | Take | sync `onMount`; `keys()`; keep the stream (04cf41b5) |
| 10 | Nit | Dialyzer | 17 errors under 1.20: unmatched returns, multi-alias in a body, over-wide specs, unreachable clauses; `role.ex` is a compile-time constant | Take | fixed in code; 2 commented ignores for `role.ex` (25278701) |
| 11 | Nit | `/reports` | The offender and agency charts group by `offender_name` / `agency_name`, which cases rows don't carry | Park | `svelte-version-reports` stub |
| 12 | Nit | frontend lint | 106 warnings (mostly `no-explicit-any`); CI and the hooks fail on errors only | Parked: a ratchet or a later pass, no owner yet | — |
| 13 | Nit | `mix.lock` | `libgraph` and `number` are unused (`deps.unlock --check-unused`, report only) | Parked: a todo in `2026-12-01-oban-2-24`, which changes `mix.lock` anyway | — |

## Changed tests

| Test | Change | Reason |
|---|---|---|
| `test/ehs_enforcement/legislation/type_code_test.exs` | new | Decision 3 |
| `test/ehs_enforcement/integrations/companies_house_test.exs` | new | Decision 3 |
| `test/ehs_enforcement/telemetry_test.exs` | 2 LiveView mount tests deleted; the events-list test now refutes the mount event | Decision 2a: the handlers are gone |
| `test/ehs_enforcement/ai/client_test.exs:167` | `Keyword.keyword?(config) or config == []` → `Keyword.keyword?(config)` | `Keyword.keyword?([])` is true; the `or` was a 1.20 type warning |
| `test/**` (24 files) | unused `require Ash.Query` / `require Logger` removed | compile warnings |
| `frontend/src/routes/page.test.ts` | rewritten (27 failing → 4 passing) | it tested a stats dashboard the homepage no longer has; now tests the static entry page |
| `frontend/src/routes-admin/**/page.test.ts`, `src/routes/data/page.test.ts` | mocks: `subscribe` returns a function, `globalThis`, `refetch` on the store's value, mock rows with `agency_code`/`agency_name`; unused imports | type check; the mocks now match svelte-query, no assertion changed |
| `test/**` (17 files) | credo only: number underscores, alias order, `x != []` (or `[_ | _] =`) for `length(x) > 0`, `map_join`, renamed private `is_enforcement_url?` and the renamed `is_prosecution?` / `is_notice?` calls | `credo --strict`; no assertion changed in meaning |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| 2026-11-30 | Explore | (default) | Legal's and compliance's git hooks compared | 66k | Credo diff ratchet, frontend scoping, `.deps-audit-ignore`, compliance's 1.20.4 pin |

## Outcome

**Success.** CI on `main` is green (604e7f12, run 46641828139), and the hooks now block anything that would turn it red.

**Pass rule:**
1. PASS: `.tool-versions` exists; a fresh shell prints Elixir 1.20.5 / OTP 29 and Node v26.13.1.
2. PASS, measured 2026-12-01:
   - compile warnings 0: dev and test, both roles (dev admin and test both via the hooks; tenant dev compile at close);
   - `credo --strict` 0; Dialyzer 0 (test env, and dev at 19a2f28c); `deps.audit` 0;
   - `format:check` passes; lint 0 errors (106 warnings, Finding 12); `check` and `check:admin` 0;
   - Vitest 419 passed; both builds pass; both `mix test` roles pass with `--warnings-as-errors`.
3. PASS: no `advisory` in either hook; `continue-on-error: true` is on `deps.unlock` only.
4. PASS: the block test, 11/11 (the plan's 8 plus toolchain, codegen and Vitest).
5. PASS: a real commit (f11451a7) and push (604e7f12) through the new hooks, no `--no-verify`.
6. PASS: CI 5/5 jobs green; `docs.yml` removed (Decision 4).
7. PASS: every changed test is listed in "Changed tests", none changed in meaning.

**Docs:** CLAUDE.md (toolchain and hooks; Svelte 5), `.githooks/README.md`, the session profile's Checks and Code lines. `ROUTING_ARCHITECTURE.md` needs no change (no route or env change). FYIs went to the hub (toolchain, profile note) and the stack (step 8's base image).

Knowledge: devkit — enforcement's hooks now block on every check with CI's commands, with a toolchain guard against `.tool-versions` and no advisory checks (`.githooks/checks.sh`); left to a hub session.
