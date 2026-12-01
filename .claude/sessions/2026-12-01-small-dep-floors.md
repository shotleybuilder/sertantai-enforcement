---
session: Small Dependency Floors
type: ops
status: active
opened: 2026-12-01
plan: ~/.claude/plans/greedy-wobbling-yao.md   # approved 2026-12-01; copied to .claude/plans/ at close
issue: "#42"
topics: [versions, deps]
---

# Session: Small Dependency Floors (ACTIVE)

## Problem

The hub's `devkit/drift.sh` (VERSIONS BEHIND:5, 2026-12-01) puts two small bumps under the fleet's floors (`devkit/versions/floors.conf`):
- mix `jose` 1.11.10 → at least 1.11.13 (`mix.lock`; JWT verification for tenant auth, step 7);
- npm `devalue` 5.5.0 → at least 5.9.3 (`frontend/package-lock.json`; via `@sveltejs/kit` 2.48.5, which takes `^5.3.2`, so lock-only).

#42 (the hub's version-baseline brief) also lists high and critical npm advisories; `npm audit fix` without `--force` clears all but vite's. The other three floors (SvelteKit, Vite, echarts) and every `--force` fix are the `2026-12-01-sveltekit-3-vite-8` session.

**Aim:** jose and devalue reach their floors, and the frontend lock has no high or critical advisory fixable without a major upgrade.

## Scope

- **In:** `mix.lock`, `frontend/package-lock.json` (and `frontend/package.json` only if npm rewrites it).
- **Out:** Kit 3, Vite 8, echarts 6 and any `--force` fix; moderate advisories needing a major; the unused `libgraph`/`number` (housekeeping).
- **Image role:** both. **Cross-service:** none (token verification unchanged; auth's JWKS and claims untouched).

## Pass rule (fixed)

1. `mix.lock` has jose 1.11.13; `npm ls devalue` shows no copy below 5.9.3.
2. `audit.sh --repo enforcement` lists no high or critical advisory except vite's (needs a major).
3. `drift.sh --repo enforcement`: VERSIONS lists only `@sveltejs/kit`, `vite` and `echarts`.
4. The profile's Checks green in both roles (incl. tenant `JwtAuth` tests, both builds and `check:prerender`); hooks pass on every commit.

**The stop:** `npm audit fix` changes a direct dependency's major or `package.json`'s ranges; a check fails with a non-one-line cause; jose 1.11.13 changes token verification; 1.5 hours.

## Todo

- ⬜ Prepare: jose's changelog from 1.11.10 to 1.11.13; the `npm audit fix` dry-run diff of direct dependencies
- ⬜ Run: `mix deps.update jose`; `npm audit fix` (no `--force`); `devalue` at 5.9.3 or later
- ⬜ Smoke-test: the profile's Checks in both roles; both builds; `drift.sh` and `audit.sh` from the hub
- ⬜ Docs: the #42 comment (Jason's go)
- ⬜ Close

**Runs that write (each Jason's go):** the push to GitHub; the #42 comment. No migrations, dev DB writes, Docker builds or prod.

**Time box:** 1.5 hours.

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
