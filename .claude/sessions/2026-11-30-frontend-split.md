---
session: Frontend split
type: feature
status: active
opened: 2026-11-30
plan: ~/.claude/plans/greedy-wobbling-yao.md   # approved 2026-11-30
issue: "#18 (step 5), #13"
depends_on: 2026-11-29-admin-split-actor-sweep
topics: []
---

# Session: Frontend split (ACTIVE)

## Problem

Admin split step 5 (#18, `admin-production-split.md` §4.7): the frontend is one SvelteKit tree. `src/routes/admin/` and admin-only lib code are mixed in with the tenant app, and the tenant bundle pulls admin code in through `src/lib/electric/sync.ts`. `/admin/scrape-sessions` syncs `scrape_sessions` through Electric, which can't read `workbench`, so it gets a 503. Also in this session:
- #13: `fetchAdminStats` doesn't unwrap the `{data: …}` envelope, so `/admin` crashes;
- the lint and format plugins aren't installed, so `npm run lint` and `format:check` crash. This is Finding 3 of the pending `2026-11-28-svelte-version-reports`.

Plan: `~/.claude/plans/greedy-wobbling-yao.md`, approved 2026-11-30.

**Baselines (2026-11-30):**
- vitest: 59 failed and 344 passed, in 13 files. All 59 failures are in `routes/page.test.ts` and `routes/data/page.test.ts`.
- svelte-check: 362 errors and 28 warnings.

## Todo

- ⬜ Build: Svelte lint/format plugins; prettier-only commit; lint baseline
- ⬜ Build: #13 envelope test (fails on HEAD), then the fix
- ⬜ Build: `APP_ROLE` in `svelte.config.js`; admin build/dev/check scripts
- ⬜ Build: move `routes/admin` → `routes-admin/admin` and admin lib → `lib/admin`; drop `syncScrapeSessions`
- ⬜ Build: `$lib/admin` import guard; dev start/stop scripts
- ⬜ Verify: both builds, prerender check, tenant-bundle grep, vitest/check/lint vs baseline, `/admin` and scrape-sessions in the browser
- ⬜ Docs: §4.7, #18 step 5, CLAUDE.md, scripts/README; push (Jason's go), CI
- ⬜ Close (#13 and #18 comments — Jason's go)

## Pass rule (fixed)

1. `npm run build` and `npm run build:admin` both succeed, and `npm run check:prerender` passes.
2. The tenant `build/` contains no admin code: a grep for `/api/admin/`, `match-reviews`, `scraping/sessions`, `scrape_sessions` and `routes-admin` finds nothing.
3. `admin.test.ts` fails on HEAD with the real envelope and passes after. `/admin` renders its stats cards in the dev admin server, with no console TypeError.
4. vitest has no new failures: 59 or fewer, in the same 2 files, with all moved admin tests passing.
5. Both `check` and `check:admin` run. Their combined errors are 362 or fewer.
6. `npm run format:check` is clean. `npm run lint` runs, with no more errors than the baseline taken after step 1, and the `$lib/admin` rule has 0 hits.
7. `/admin/scrape-sessions` loads in dev with no Electric request and no 503.
8. The backend has no changes (`git diff --stat -- lib test`).
9. CI's frontend job gets past "Check formatting" (Jason's go to push).

**The stop:** go back to Jason if:
- no plugin version supports Svelte 4 without a Svelte upgrade;
- the prettier run changes anything other than formatting;
- a lib module is needed by both apps and can't be split cleanly;
- the move needs a backend change;
- the work runs past the time box (2.5–3 hours).

## Scope

- **In:**
  - `frontend/`: `svelte.config.js`, `package.json` and its lockfile, `eslint.config.js`, `tsconfig.admin.json`, `.gitignore`, `src/routes-admin/**`, `src/lib/admin/**`, `src/lib/electric/sync.ts`, and the imports the moves touch;
  - the dev start and stop scripts;
  - §4.7, CLAUDE.md and `scripts/README.md`.
- **Out:**
  - serving `build-admin` from the admin Phoenix (step 8);
  - admin pages that read the published copy through Electric (a Finding for step 6);
  - fixing the existing lint errors, svelte-check errors and failing tenant tests;
  - the `/reports` runes;
  - any backend change.
- **Image role:** both, the frontend only.
- **Cross-service:** none. The stack nginx serves the tenant `build/` unchanged.

## Dependencies

- ✅ Split steps 1–4 (`2026-11-29-admin-split-actor-sweep`)

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
