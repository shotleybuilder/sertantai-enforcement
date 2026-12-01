# Plan: Small Dependency Floors (#42, part)

**Type:** `ops` · **Session:** resume the pending stub `.claude/sessions/2026-12-01-small-dep-floors.md` (this plan goes in its `plan:`) · **Issue:** #42 (hub brief "version baseline"; partly done here, the rest is `2026-12-01-sveltekit-3-vite-8`)

## Context

The hub's `drift.sh` shows VERSIONS BEHIND:5. Two of the five are small:
- **`jose` 1.11.10, floor 1.11.13.** `mix hex.info` lists 1.11.13, and `mix.exs` takes `~> 1.11`, so it's a lock-only bump. jose verifies the tenant sign-in tokens (`JwtAuth`).
- **`devalue` 5.5.0, floor 5.9.3.** It comes in through `@sveltejs/kit@2.48.5`, which asks for `^5.3.2`. 5.9.4 is out, so this is also lock-only, with no override. Svelte already has its own devalue 6.0.4.

#42 also lists the **high and critical npm advisories** from `audit.sh`. `npm audit fix --dry-run` without `--force` changes 35 packages, adds 1 and removes 2, and clears every high and critical listed except vite. Among them:
- Kit moves within 2.x (to 2.70.x, which is still under the 3.1.1 floor);
- vitest and `@vitest/ui` move within 4.x;
- the rest are transitive: cross-spawn, rollup, minimatch, picomatch, js-yaml, flatted, browserslist, brace-expansion and ws.

The fixes that need `--force` (echarts 6, esbuild via Vite, postcss-selector-parser) stay in the SvelteKit 3 session. So does vite, whose fix is a major upgrade to 8.

**Aim:** jose and devalue reach their floors, and the frontend lock has no high or critical advisory that can be fixed without a major upgrade.

## Approach

1. **Backend:** `mix deps.update jose`. Read jose's changelog from 1.11.10 to 1.11.13 for changes to `verify_strict`, `peek_protected` or EdDSA.
2. **Frontend:**
   - run `npm audit fix`, never `--force`;
   - then make sure `npm ls devalue` shows Kit's copy at 5.9.3 or later. If it doesn't, run `npm update devalue`;
   - check that `package.json`'s ranges didn't change. Only the lock should.
3. **Check:**
   - the profile's Checks, in full;
   - the tenant role's `JwtAuth` and session tests.
4. **Proof for #42:**
   - `drift.sh --repo enforcement` should show only Kit, vite and echarts under VERSIONS;
   - `audit.sh --repo enforcement` should list only vite's advisory as high or critical;
   - a comment on #42 with the commits. It stays open for the SvelteKit 3 session.

## Scope

- **In:** `mix.lock`, `frontend/package-lock.json` and, only if npm rewrites it, `frontend/package.json`.
- **Out:**
  - Kit 3, Vite 8, echarts 6 and any `--force` fix (the `sveltekit-3-vite-8` session);
  - moderate advisories that need a major;
  - `libgraph` and `number`, which are unused (Finding 5 of the last session; `/housekeeping`).
- **Image role:** both. jose is used by tenant auth; the npm changes are to both static builds and the dev tooling.
- **Cross-service:** none. Token verification behaves the same, and auth's JWKS and claims are unchanged.

## Pass rule (fixed)

1. `mix.lock` has jose 1.11.13. `npm ls devalue` shows no copy below 5.9.3.
2. `audit.sh --repo enforcement` lists no high or critical advisory except vite's, which needs a major.
3. `drift.sh --repo enforcement`: VERSIONS lists only `@sveltejs/kit`, `vite` and `echarts`.
4. The profile's Checks are all green in both roles, including the tenant `JwtAuth` tests and both frontend builds plus `check:prerender`. The hooks pass on every commit.

**The stop.** Back to Jason if:
- `npm audit fix` changes a direct dependency's major version or `package.json`'s ranges;
- a check fails and the cause isn't a one-line fix;
- jose 1.11.13 changes token verification in any way;
- it reaches 1.5 hours.

## Todos (ops phases)

- ⬜ Prepare: jose's changelog from 1.11.10 to 1.11.13; the `npm audit fix` dry-run diff of direct dependencies
- ⬜ Run: `mix deps.update jose`; `npm audit fix` (no `--force`); `devalue` at 5.9.3 or later
- ⬜ Smoke-test: the profile's Checks in both roles; both builds; `drift.sh` and `audit.sh` from the hub
- ⬜ Docs: the #42 comment (Jason's go)
- ⬜ Close

## Agents

`summariser` (Haiku) for long test or audit output. No Fable agents.

## Runs that write (each Jason's go)

- The push to GitHub.
- The #42 comment.

No migrations, no dev DB writes, no Docker builds, no prod.

## Time box

1.5 hours.
