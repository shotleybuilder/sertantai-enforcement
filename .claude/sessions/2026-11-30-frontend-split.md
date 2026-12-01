---
session: Frontend split
type: feature
status: closed
opened: 2026-11-30
closed: 2026-11-30
plan: .claude/plans/2026-11-30-frontend-split.md   # approved 2026-11-30
outcome: success
summary: >
  The frontend now builds as two apps from one SvelteKit tree. APP_ROLE=admin builds src/routes-admin
  into build-admin as an SPA on dev :5179, and the tenant build/ holds no admin code. Admin-only lib code
  is in src/lib/admin, and an ESLint rule keeps tenant code out of it. Scrape sessions poll the admin API
  instead of Electric. #13 is fixed. The Svelte lint and format plugins are installed, and CI's frontend
  job now gets past formatting.
decisions:
  - what: admin dev server on :5179, with one CORS origin added to endpoint.ex
    why: the planned :5175 is legal's in the hub's port table; Jason approved at the CORS stop
    result: the hub registered 5179 and allows it for its session routes (hub 0497520, stack a1bbb92)
  - what: scrape sessions read from GET /api/scraping/sessions on every poll
    why: Electric can't read workbench, and a store filled once went stale
    result: tested; 71 sessions shown in dev with no Electric request
  - what: regenerate the lockfile with npm 10
    why: CI's Node 20 npm ci rejected the npm 11 lockfile (yaml@2.9.1 missing)
    result: CI installs; the drift risk is in #36
lessons:
  - "Check the lockfile with the npm that CI uses (npx npm@10 ci --dry-run) after any npm install; local npm 11 differs."
  - Tests that call fetch directly don't test the fetcher; #13 hid behind them.
  - Check the hub's dev-stack.md before choosing a dev port.
artifacts:
  - frontend/svelte.config.js
  - frontend/src/routes-admin/
  - frontend/src/lib/admin/
  - frontend/eslint.config.js
  - frontend/package-lock.json
  - .claude/plans/2026-11-30-frontend-split.md
enables:
  - "admin split step 6 (releases), with Finding 4"
  - "step 8: serve build-admin from the admin Phoenix; give the hub the admin app's prod origin"
  - "#36 (frontend CI debt)"
issue: "#18 (step 5), #13"
depends_on: [2026-11-29-admin-split-actor-sweep]
topics: [dev-stack]
---

# Session: Frontend split (CLOSED)

## Problem

Admin split step 5 (#18, `admin-production-split.md` §4.7): the frontend is one SvelteKit tree. `src/routes/admin/` and admin-only lib code are mixed in with the tenant app, and the tenant bundle pulls admin code in through `src/lib/electric/sync.ts`. `/admin/scrape-sessions` syncs `scrape_sessions` through Electric, which can't read `workbench`, so it gets a 503. Also in this session:
- #13: `fetchAdminStats` doesn't unwrap the `{data: …}` envelope, so `/admin` crashes;
- the lint and format plugins aren't installed, so `npm run lint` and `format:check` crash. This is Finding 3 of the pending `2026-11-28-svelte-version-reports`.

Plan: `.claude/plans/2026-11-30-frontend-split.md` (from `~/.claude/plans/greedy-wobbling-yao.md`), approved 2026-11-30.

**Baselines (2026-11-30):**
- vitest: 59 failed and 344 passed, in 13 files. All 59 failures are in `routes/page.test.ts` and `routes/data/page.test.ts`.
- svelte-check: 362 errors and 28 warnings.

## Todo

- ✅ Build: Svelte lint/format plugins; prettier-only commit; lint baseline (d796fdd3, 47b99761; lint baseline 243 errors and 132 warnings)
- ✅ Build: #13 envelope test (fails on HEAD), then the fix (f77d6777)
- ✅ Build: `APP_ROLE` in `svelte.config.js`; admin build/dev/check scripts (e63d6ccd)
- ✅ Build: move `routes/admin` → `routes-admin/admin` and admin lib → `lib/admin`; drop `syncScrapeSessions` (e63d6ccd)
- ✅ Build: `$lib/admin` import guard; dev start/stop scripts (e63d6ccd, 13f943c8)
- ✅ Verify: both builds, prerender check, tenant-bundle grep, vitest/check/lint vs baseline, `/admin` and scrape-sessions in the browser
- ✅ Docs: §4.7, #18 step 5, CLAUDE.md, scripts/README; push (Jason's go), CI (b75e419f; pushed 1941765d and 36e51c8d; run 46412142085 gets past formatting, Finding 9 fixed)
- ✅ Close (#13 and #18 comments — Jason's go): comments posted, #13 closed, step 5 ticked on #18, #36 raised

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

- ✅ The hub's `dev-stack.md` port table needs "enforcement admin, frontend 5179". Done 2026-11-30 by the hub session (`dev-origin-5179-fix`):
  - hub 0497520 (pushed) adds the port to `dev-stack.md` and the README;
  - the hub on :4006 accepts Origin `http://localhost:5179` for `/api/auth/refresh` and logout (stack a1bbb92, `SERVICE_ORIGINS`; preflight 200);
  - the hub run from source accepts it too (hub 2ec67df, `config/dev.exs`; it goes up with the hub session's push).
- **For step 8:** the hub's prod `SERVICE_ORIGINS` doesn't include the admin app. Once the admin app's prod origin is known, tell the hub, and stack adds it to `SERTANTAI_HUB_SERVICE_ORIGINS`.

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Major | the backend's CORS (`endpoint.ex:66`) | The admin dev server can't call the backend: CORS allowed only :5174. This was the plan's stop ("needs a backend change"). The planned port, :5175, is legal's in the hub's `dev-stack.md`. | Jason, 2026-11-30: use :5179, add one CORS origin (like legal's and SIF's lists), and message the hub. | e63d6ccd; admin 1,220 and tenant 37 pass |
| 2 | Major | `scrapeSessions` query | Without Electric, the query's "API fallback" filled the store on the first call, and every later poll read the stale store, so the list would stop updating. | Fixed: in scope (the move off Electric) | e63d6ccd; `scrapeSessions.test.ts` 2/2 (both fail on the old code) |
| 3 | Major | the admin edit pages | Cases, notices and offenders return to `/cases`, `/notices` and `/offenders`, which are tenant pages and would 404 in the admin app. | Fixed: in scope (caused by the move) | e63d6ccd: they return to `/admin` ("Back to Admin") |
| 4 | Minor | `/admin/agencies`, the edit pages' stores | Admin pages that read Electric see the `public` copy, not `workbench`. | Out of scope: step 6, where the copies start to differ. Parked → step 6 (#18 comment) | — |
| 5 | Nit | `/admin` header | "← Main Dashboard" links to `/`, which in the admin app redirects back to `/admin`. A link to the tenant site needs the step 8 hostnames. | Parked → step 8 (#18 comment) | — |
| 6 | Nit | `svelte.config.js` | SvelteKit warns that `kit.files.routes` and `files.assets` are deprecated and will be removed in a future version. They work in the installed version. | Fact: revisit on the next SvelteKit upgrade. Parked → #18 comment | — |
| 7 | Nit | `check` / `check:admin` | Both configs check all of `src` (361 errors each, the same set), so the counts don't add up. | Fact: the distinct count is 361 (≤ 362) | — |
| 8 | Minor | CI's frontend job | The job now gets past formatting, but it fails at lint (242 errors, mostly `no-undef`), and after that svelte-check (361) and vitest (59, in 2 tenant files) are red too. None of it is this change's. | Out of scope. Parked → #36 (raised 2026-11-30, Jason's go) | — |
| 9 | Major | `frontend/package-lock.json` | CI (run 46395569987 on 1941765d) failed at `npm ci`: "Missing: yaml@2.9.1 from lock file". The plugin install (d796fdd3) wrote the lockfile with local npm 11, which leaves out vite's optional `yaml@^2` peer; CI's Node 20 ships npm 10, whose `npm ci` needs it. Reproduced with `npx npm@10 ci --dry-run`. | In scope (this change broke it) | Fixed: 5a248f5e, regenerated with `npx npm@10 install --package-lock-only`. No version changes; both npm 10 and 11 pass `npm ci --dry-run`. Locally, format, lint (242/130), both builds and vitest (59/346) are unchanged. The drift risk → #36 |
| 10 | Minor | `.github/workflows/docs.yml` | It's invalid YAML: a multi-line `git commit -m` message at column 1 (line 108) ends the `run: \|` block. GitHub fails the workflow in 0 s on every push. | Out of scope, pre-existing. Parked → #36 | — |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| — | none | — | No agents were used | — | — |

## Verify (2026-11-30)

| Pass-rule line | Result |
|---|---|
| 1 Both builds; prerender check | PASS: `build` and `build:admin` succeed; "7 public pages, 200.html fallback, crawler files" |
| 2 Tenant `build/` grep | PASS: 0 hits for `/api/admin/`, `match-reviews`, `scraping/sessions`, `scrape_sessions`, `routes-admin` (and `build-admin` has them) |
| 3 #13 | PASS: 3 tests fail calling `fetchAdminStats` without the unwrap, and pass with it. Headless Firefox on :5179 (`/admin`): "Data Quality 85%", 0 console errors. The Chrome extension wasn't connected, so Playwright from legal's `node_modules` stood in |
| 4 vitest | PASS: 59 failed and 346 passed, in 14 files; the failures are only in `routes/page.test.ts` and `routes/data/page.test.ts` |
| 5 `check`, `check:admin` | PASS: 361 errors each (the same set, Finding 7) |
| 6 format, lint | PASS: `format:check` is clean. Lint has 242 errors and 130 warnings (baseline 243 and 132), with 0 hits on the guard; a test import from `src/routes` does trip it |
| 7 `/admin/scrape-sessions` | PASS: 71 sessions shown, 0 Electric requests and no 503 (the only 4xx is the tenant site's existing `favicon.png` 404) |
| 8 Backend | One change, Finding 1 (`endpoint.ex`, the CORS origin): admin 1,220 passed and tenant 37 passed, 0 failures |
| 9 CI | PASS on the second push (36e51c8d, run 46412142085): Install dependencies and Check formatting pass, then Run ESLint fails (#36). First push (1941765d, run 46395569987): Test admin and Test tenant pass, but Frontend failed at `npm ci` (Finding 9) and Code Quality at Dialyzer (as before). Fixed in 5a248f5e; that push is to go (Jason's go) |

## Outcome (2026-11-30): success

| # | Pass-rule line | Result |
|---|---|---|
| 1 | Both builds; the prerender check | PASS |
| 2 | Tenant `build/` has no admin strings | PASS (0 hits) |
| 3 | #13: the test fails before the fix; `/admin` renders | PASS (3 tests fail, then pass; "Data Quality 85%", 0 console errors) |
| 4 | vitest no worse | PASS (59 failed and 346 passed, in the same 2 files) |
| 5 | `check` + `check:admin` ≤ 362 | PASS (361; Finding 7) |
| 6 | format clean; lint ≤ baseline; guard 0 hits | PASS (242 errors and 130 warnings, against 243 and 132) |
| 7 | `/admin/scrape-sessions`: no Electric request, no 503 | PASS |
| 8 | Backend | PASS, with one approved change (Finding 1, CORS): admin 1,220 and tenant 37 tests pass |
| 9 | CI gets past "Check formatting" | PASS (run 46412142085; Finding 9 fixed on the way) |

- **Fixed:** Findings 1 (CORS :5179), 2 (stale sessions store), 3 (the edit pages' links) and 9 (lockfile).
- **Parked:**
  - for step 6: Finding 4;
  - for step 8: Findings 5 and 6, and the hub's prod origin;
  - in #36: Findings 8 and 10.
- **Facts:** Finding 7.
- **Docs:**
  - `admin-production-split.md` (v1.11, §4.7 as built), CLAUDE.md and `docs-dev/PORT_ALLOCATION.md`;
  - the hub updated `dev-stack.md`.
  - The `/api` routes and the auth contract are unchanged. Cross-repo: the hub allows :5179 in dev; prod waits for step 8.
- **Knowledge:** `dev-stack` — enforcement admin frontend on 5179. The hub session already updated that note (hub 0497520).
- **Pending stub** `2026-11-28-svelte-version-reports`: its plugin todo is ticked.
- **Next:** the scraper bundle (#23, #27, #28, #31–#34), or split step 6.

