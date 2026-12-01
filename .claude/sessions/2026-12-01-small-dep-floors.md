---
session: Small Dependency Floors
type: ops
status: closed
opened: 2026-12-01
closed: 2026-12-01
plan: .claude/plans/small-dep-floors.md   # approved 2026-12-01
issue: "#42"
outcome: success
topics: [versions, deps]
summary: >
  jose and devalue reached the fleet's floors, and every high or critical npm
  advisory that a non-major upgrade fixes is gone (npm audit fix, plus vitest
  4.1.12). The hub's drift shows VERSIONS BEHIND:3 (Kit, vite, echarts), and
  its audit lists only Kit's and vite's advisories, both of which need majors:
  the sveltekit-3-vite-8 session.
decisions:
  - what: Raise vitest and @vitest/ui to ^4.1.12
    why: npm audit fix didn't move them off the critical 4.0.10; the range change hit the stop
    result: Jason's go; checks green
---

# Session: Small Dependency Floors (CLOSED)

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

- ✅ Prepare: jose's changelog from 1.11.10 to 1.11.13; the `npm audit fix` dry-run diff of direct dependencies
- ✅ Run: `mix deps.update jose`; `npm audit fix` (no `--force`); `devalue` at 5.9.3 or later
- ✅ Smoke-test: the profile's Checks in both roles; both builds; `drift.sh` and `audit.sh` from the hub
- ✅ Docs: the #42 comment (Jason's go)
- ✅ Close

**Runs that write (each Jason's go):** the push to GitHub; the #42 comment. No migrations, dev DB writes, Docker builds or prod.

**Time box:** 1.5 hours.

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Med | `frontend/package.json` | `npm audit fix` left vitest and `@vitest/ui` at 4.0.10 (critical), though audit says it fixes them; `npm update` didn't move them either. An explicit `npm install -D vitest@^4.1.12 @vitest/ui@^4.1.12` works, inside 4.x, but raises the ranges (the stop). | Jason: raise them (2026-12-01) | `92b91830` |
| 2 | Low | Pass rule 2 | The rule said "except vite's", but Kit 2.x's high advisory (GHSA-3r8g, every 2.x from 2.42) also needs a major (Kit 3); #42's notes say so. Both are the `sveltekit-3-vite-8` session's. | Wording miss; no work | — |
| 3 | Low | npm 11 | `npm install` held back the postinstall scripts of esbuild 0.28.2 and msw 2.12.2 (`npm install-scripts approve`). The builds and tests pass without them (esbuild's binary comes from `@esbuild/linux-x64`). | Noted | — |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|

## Outcome

**Success.** Commits: `87d8ce47` (the doc), `92b91830` (`mix.lock`, `frontend/package.json`, `frontend/package-lock.json`); pushed, #42 commented and left open.

**Pass rule:**
1. **PASS:** jose 1.11.13 in `mix.lock`; `npm ls devalue` shows 5.9.4 (via Kit) and 6.0.4 (via Svelte).
2. **PASS, with a wording miss (Finding 2):** `audit.sh` shows mix clean. npm has 2 high left, `@sveltejs/kit` (needs Kit 3) and `vite` (needs 8).
3. **PASS:** `drift.sh` VERSIONS BEHIND:3: `@sveltejs/kit`, `vite`, `echarts`.
4. **PASS:** 1386 admin and 96 tenant tests; compile, format, credo, codegen, sobelow, deps audit and Dialyzer; the frontend's format, lint (0 errors), both checks, 429 tests, both builds and the prerender check. The hooks passed on every commit.

**Findings:** 1 decided by Jason and fixed; 2 and 3 noted, no work.

**Docs:** none changed. A lock-only bump plus two test-tool ranges changes no route, contract or procedure.

**Next:** `2026-12-01-devkit-index-agents` (INDEX and AGENTS drift); then split step 8; `2026-12-01-sveltekit-3-vite-8` closes #42.

