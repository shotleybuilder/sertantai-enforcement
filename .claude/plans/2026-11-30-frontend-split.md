# Plan: Frontend split into two builds (admin split step 5, #18; with #13 and the Svelte lint plugins)

**Type:** `feature` · **Issues:** #18 (step 5), #13 · **Session:** new, `.claude/sessions/2026-11-30-frontend-split.md`
**Depends on:** split steps 1–4 (closed), the latest being `2026-11-29-admin-split-actor-sweep`.
**Takes from:** the pending `2026-11-28-svelte-version-reports`, its Finding 3 (the lint and format plugins). Its `/reports` runes work stays there.

## Context

- **One SvelteKit tree today.** Its 24 admin files sit in `src/routes/admin/`, and admin-only lib code is mixed into `src/lib`.
- **§4.7 of `admin-production-split.md`** asks for two builds from one tree. A tenant build from `src/routes` (adapter-static, prerendered, as today) and an admin build from `src/routes-admin`. Admin-only lib code goes in `src/lib/admin/`, and a lint rule stops tenant code importing it.
- **What I found:**
  - **The tenant bundle pulls in admin code today.** `src/lib/electric/sync.ts` imports the `scrapeSessions` store and query, and 6 tenant pages import `sync.ts`.
  - **`/admin/scrape-sessions` syncs `scrape_sessions` through Electric**, which can't read `workbench`, so it gets a 503. The page's query already has an API fallback (`/api/scraping/sessions`, polled every 5 s).
  - **#13:** `fetchAdminStats` (`src/lib/query/admin.ts:25`) returns the `{data: …}` envelope unwrapped, so `/admin` crashes.
  - **The lint and format plugins aren't installed.** `eslint.config.js` and `.prettierrc` already name `eslint-plugin-svelte`, `svelte-eslint-parser` and `prettier-plugin-svelte`, but none is installed, so `npm run lint` and `format:check` crash. This is why CI's frontend job fails at "Check formatting".
- **Baselines (measured today):**
  - vitest: 59 failed and 344 passed, in 13 files. All 59 failures are in two tenant files, `routes/page.test.ts` and `routes/data/page.test.ts`; the 8 admin test files pass.
  - svelte-check: 362 errors and 28 warnings.

**Aim:** the frontend builds as two apps, and the tenant build contains no admin code.

## Approach

1. **Plugins first.**
   - Install `eslint-plugin-svelte`, `svelte-eslint-parser` and `prettier-plugin-svelte`, in versions that support Svelte 4.
   - Run `prettier --write` over `frontend/` as a commit of its own, `style(frontend): …`, with formatting changes only. Doing it before the moves keeps them clean git renames.
   - Record the lint baseline: errors and warnings per rule.
2. **#13, test first.**
   - Change `src/lib/query/admin.test.ts` to mock the real `{data: {stats, agencies}}` envelope. It fails on HEAD.
   - Then unwrap `.data` in `fetchAdminStats`.
3. **The two builds.**
   - `svelte.config.js` reads `APP_ROLE` (default `tenant`):
     - **tenant:** as today, `src/routes` → `build/`, prerendered.
     - **admin:** `kit.files.routes: 'src/routes-admin'`, with `outDir: '.svelte-kit-admin'` and adapter-static `pages`/`assets: 'build-admin'` (SPA `fallback: '200.html'`, no prerender).
   - Scripts: `build:admin`, `dev:admin` (port 5175), and `check:admin`, which uses a `tsconfig.admin.json` extending `.svelte-kit-admin/tsconfig.json`.
   - `.gitignore` gets `build-admin` and `.svelte-kit-admin`.
4. **The move.**
   - `git mv src/routes/admin` → `src/routes-admin/admin`, so the URLs stay `/admin/...` and their links and `goto` calls don't change. Its tests move too, and vitest's `src/**` include still finds them.
   - `src/routes-admin/+layout.svelte` copies the root layout: `app.css` and the `QueryClientProvider`. `src/routes-admin/+page.ts` redirects `/` to `/admin`.
   - Admin-only lib code moves to `src/lib/admin/`, with its imports updated:
     - `query/{admin,cases-edit,notices-edit,offenders-edit,duplicates,match-reviews,scrapeSessions,scraping,scraping-configs}`;
     - `stores/{scrapeSessions,sse}`;
     - any component only admin uses, such as `ScrapingProgress.svelte`.

     I'll confirm each file's importers with grep before moving it.
5. **Cut the tenant-to-admin links.**
   - Remove `syncScrapeSessions` from `sync.ts` and `startSync`.
   - `/admin/scrape-sessions` (and `-design`) read through the existing API query and SSE instead of Electric.
6. **The guard.** An ESLint `no-restricted-imports` rule bans `$lib/admin/*` in `src/routes/**` and in `src/lib/**` outside `src/lib/admin/`.
7. **Dev.** `scripts/development/sert-enf-start` and `sert-enf-stop` also start and stop the admin dev server on :5175. :5174 stays the tenant app.
8. **Docs.**
   - `admin-production-split.md` §4.7: what was built. One change from the design: `PUBLIC_APP_ROLE` isn't needed, because the root layout has no admin chrome. Tick step 5 on #18.
   - CLAUDE.md and `scripts/README.md`: the admin dev port.

## Scope

- **In:**
  - `frontend/`: `svelte.config.js`, `package.json` and its lockfile, `eslint.config.js`, `tsconfig.admin.json`, `.gitignore`, `src/routes-admin/**` (moved), `src/lib/admin/**` (moved), `src/lib/electric/sync.ts`, and the imports touched by the moves;
  - the dev start and stop scripts;
  - the docs named in step 8.
- **Out:**
  - **Serving `build-admin` from the admin Phoenix** (`Plug.Static` from `priv/static/admin`, the Dockerfile): that's step 8's deploy.
  - **Admin pages that read the published copy through Electric**, such as `/admin/agencies` through the agencies store and the edit pages through the case and notice stores. Until step 6, `public` is a one-off copy of `workbench`. Logged as a Finding for step 6, where the two copies start to differ.
  - **Fixing the existing lint errors, the 362 svelte-check errors, or the 2 failing tenant test files.** These are recorded as baselines; CI's frontend job will still fail, but at a later step than today.
  - The `/reports` runes, which stay in the pending session.
  - Any backend change.
- **Image role:** both; the frontend only. The tenant build's routes and output (`build/`) stay as they are.
- **Cross-service:**
  - The stack nginx still serves the tenant `build/`, unchanged.
  - The admin hostname and serving are step 8.
  - The hub and auth are unaffected.

## Pass rule (fixed)

1. `npm run build` and `npm run build:admin` both succeed, and `npm run check:prerender` passes.
2. The tenant `build/` contains no admin code: a grep for `/api/admin/`, `match-reviews`, `scraping/sessions`, `scrape_sessions` and `routes-admin` finds nothing.
3. `admin.test.ts` fails on HEAD with the real envelope and passes after. `/admin` renders its stats cards in the dev admin server, checked in the browser with no console TypeError.
4. vitest has no new failures: 59 or fewer, in the same 2 files, with all moved admin tests passing.
5. Both `check` and `check:admin` run. Their combined errors are 362 or fewer.
6. `npm run format:check` is clean. `npm run lint` runs, with no more errors than the baseline taken after step 1, and the `$lib/admin` rule has 0 hits.
7. `/admin/scrape-sessions` loads in dev with no Electric request and no 503.
8. The backend has no changes, so `mix test` doesn't need to run. Confirmed with `git diff --stat -- lib test`.
9. CI's frontend job gets past "Check formatting" (Jason's go to push).

**The stop:** go back to Jason if:
- no plugin version supports Svelte 4 without a Svelte upgrade;
- the prettier run changes anything other than formatting;
- a lib module is needed by both apps and can't be split cleanly;
- the move needs a backend change;
- the work runs past the time box.

## Todos (phases of `feature`)

- ⬜ Build: Svelte lint/format plugins; prettier-only commit; lint baseline
- ⬜ Build: #13 envelope test (fails on HEAD), then the fix
- ⬜ Build: `APP_ROLE` in `svelte.config.js`; admin build/dev/check scripts
- ⬜ Build: move `routes/admin` → `routes-admin/admin` and admin lib → `lib/admin`; drop `syncScrapeSessions`
- ⬜ Build: `$lib/admin` import guard; dev start/stop scripts
- ⬜ Verify: both builds, prerender check, tenant-bundle grep, vitest/check/lint vs baseline, `/admin` and scrape-sessions in the browser
- ⬜ Docs: §4.7, #18 step 5, CLAUDE.md, scripts/README; push (Jason's go), CI
- ⬜ Close (#13 and #18 comments — Jason's go)

## Agents

`summariser` (Haiku) for long svelte-check or lint output. No Fable agents.

## Runs that write (each needs Jason's go)

1. Pushes to GitHub.
2. GitHub: closing #13, and comments on #18 and #13.

There are no dev DB writes. `npm install` writes only the lockfile.

## Time box

2.5–3 hours.
