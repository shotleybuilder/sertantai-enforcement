---
session: Blocking hooks
type: ops
status: active
opened: 2026-11-30
plan: ~/.claude/plans/greedy-wobbling-yao.md   # approved 2026-11-30; copied to .claude/plans/blocking-hooks.md at close
issue: "#19, #36, #12"
---

# Session: Blocking hooks (ACTIVE)

## Problem

The git hooks don't stop bad commits or pushes, so CI is the first real check. Dialyzer and credo are advisory (#19), and so is `deps.audit` (#12). There are no frontend checks at all. And the local toolchain (Elixir 1.20.5 / OTP 29, unpinned) isn't CI's (1.18.4 / 27.2).

Step 7 showed the cost: it added 2 Dialyzer errors, and its unformatted `.svelte` pages reached CI unseen. CI itself is red on Dialyzer, frontend lint, the type check and the tests (#36).

Jason's choices (2026-11-30): move CI and Docker to Elixir 1.20.4 / OTP 29, as compliance does; every check blocks, and this session fixes every failure; `deps.audit` gets an ignore file, with the upgrades left to #12.

Plan: `~/.claude/plans/greedy-wobbling-yao.md`, approved 2026-11-30.

## Todo

- ⬜ Prepare: `.tool-versions` (erlang 29.1.1, elixir 1.20.4-otp-29, nodejs 26.10.0); `mise install` (Jason's go); clean deps/_build/PLT; CI env and Dockerfiles to 1.20.4 / 29.1.1 / Node 26; credo to 1.7.19
- ⬜ Fix: backend: 0 compile warnings (both roles, dev and test), `credo --strict` 0, Dialyzer 0, `.deps-audit-ignore` for #12's 36; both suites green
- ⬜ Fix: frontend lint to 0
- ⬜ Fix: frontend type check (`check` and `check:admin`) to 0; Vitest to 0 failures; both builds; `docs.yml`
- ⬜ Change: hooks block on everything (the toolchain guard, the backend and frontend gates, scoping, no `advisory`); CI's `deps.audit` `continue-on-error` removed; README
- ⬜ Verify: the block test for each check; a real commit; push (Jason's go); CI all green
- ⬜ Docs: `.githooks/README.md`, CLAUDE.md (toolchain and hooks); FYIs to the hub and stack; close #19 and #36 (Jason's go)
- ⬜ Close

## Pass rule (fixed)

1. `.tool-versions` exists. In a fresh shell in the repo, `elixir --version` prints 1.20.4 / OTP 29 and `node --version` 26.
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
  - **hub:** the profile's stale `format:check` note, and enforcement now on 1.20.4 (an FYI);
  - **stack:** step 8's image is built on 1.20.4 / OTP 29.

## Dependencies

- ✅ Step 7 closed (`2026-11-30-admin-split-tenant-auth`). Its local commits 90dc9f00 and 6cbda0b2 aren't pushed yet.

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Changed tests

| Test | Change | Reason |
|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| 2026-11-30 | Explore | (default) | Legal's and compliance's git hooks compared | 66k | Credo diff ratchet, frontend scoping, `.deps-audit-ignore`, compliance's 1.20.4 pin |
