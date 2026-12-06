---
session: SvelteKit 3 and Vite 8
type: feature
status: active
opened: 2026-12-01
plan: ~/.claude/plans/wondrous-toasting-plum.md   # approved 2026-12-06; copied to .claude/plans/ at close
issue: "#48"
---

# Session: SvelteKit 3 and Vite 8 (ACTIVE)

## Problem

The hub's `devkit/drift.sh` (VERSIONS, 2026-12-01) puts the frontend under the fleet's floors: `@sveltejs/kit` 2.x (floor 3.1.1), `vite` 5.4.21 (floor 8.3.3), `echarts` 5.6.0 (floor 6.1.0). Resumed 2026-12-06 with Dependabot issue #48 as its driver: 25 open alerts, 3 high — source-map-js in the stray root `package-lock.json` (alert 25), @sveltejs/kit 2.70.4 (alert 17; range `>=2.42 <=3.1.0`, no 2.x fix) and vite 5.4.21 / launch-editor (alert 8). Kit 3.1.1 peers on vite ^8, typescript ^6, vite-plugin-svelte ^7 and svelte ^5.57.1, so clearing the Kit high is this upgrade.
Plan: `~/.claude/plans/wondrous-toasting-plum.md`, approved 2026-12-06.

## Todo

- ✅ Build: delete the stray root `package.json`/`package-lock.json`; confirm alerts 19–25 are the root manifest's only.
- ✅ Build: read the SvelteKit 3, Vite 6→8, vite-plugin-svelte 7, adapter-static 4 and TS 6 migration notes; list what breaks here (in Findings).
- ✅ Build: upgrade Kit 3 + Vite 8 + plugin 7 + adapter 4 + TS 6 together; fix config and code until `check`, `check:admin` and both builds pass.
- ✅ Build: echarts 6 on its own commit; fix `/reports` charts.
- ✅ Build: lock refresh / non-breaking `npm audit fix`; `npm audit` shows no high or critical.
- ✅ Test: all frontend checks + the `check:prerender` / crawlable check; backend checks untouched but the pre-push hook runs them.
- ✅ Verify in dev: tenant (5174) and admin (5179) apps, `/reports` charts, a tenant table load and the hub sign-in. (Playwright/Firefox against auth :4010, 6/6; the hub login and refresh round-trip left to `2026-11-30-tenant-auth-e2e`: Finding 17.)
- ⬜ Close: comment on #48 with what cleared; Dependabot re-scan after push.

## Pass rule (fixed)

1. `npm audit` in `frontend/` reports 0 high and 0 critical; no root manifest remains.
2. After the push (Jason's go), Dependabot shows 0 open high/critical alerts for this repo.
3. All profile frontend checks pass: `format:check`, `lint` (0 errors), `check`, `check:admin`, `test:run`, `build`, `build:admin`; plus `check:prerender`.
4. Dev smoke: both apps load, `/reports` renders its charts, one tenant table loads through `authFetch`.

**The stop:** back to Jason if (a) a dependency we rely on (svelte-table-kit, tanstack-table-8-svelte-5, mdsvex, Sentry) has no Kit 3 / Vite 8 compatible release; (b) Kit 3 breaks the two-role build or prerendering beyond a config fix; (c) two honest attempts fail on the same error (offer the debugger); (d) the ~3 h time box runs out. At a stop, the Kit high is parked with a note on #48 (no 2.x fix exists).

## Scope

- **In:** delete root `package.json`/`package-lock.json`; `frontend/package.json` + lock (Kit 3.1.1, adapter-static 4, vite-plugin-svelte 7, vite 8.3.3, TypeScript 6, svelte ≥5.57.1, echarts 6.1.0, peers as needed); `frontend/svelte.config.js`, `frontend/vite.config.ts`, `$app/*` imports, `/reports` echarts usage, test setup; non-breaking `npm audit fix`.
- **Out:** backend deps (#47), Svelte 4→runes migration, any `/api` route or response change, Dockerfile node version.
- **Image roles:** both (tenant static build; admin SPA built inside the admin image).
- **Cross-service:** none expected; hub sign-in and `authFetch` verified in dev.
- **Runs that write (each Jason's go):** `git push`; comment/close on #48. No migrations, DB writes, image builds or deploys.

## Dependencies

- ✅ `2026-11-28-svelte-version-reports` (Svelte 5.59, legacy-mode components)

## Parking list

- #47 Ash advisory round 2 (backend; not taken here).
- svelte-table-kit: move off `$app/environment` (Finding 12; its own repo).
- `/reports` empty when opened directly (Finding 16): an issue, on Jason's go.
- Commit the Playwright setup and specs: the `2026-11-30-tenant-auth-e2e` session (Finding 17 has the recipe).

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Major | root `package.json`, `package-lock.json`, `node_modules/` | A stray from the Airtable removal (c9a6de7f): the manifest, the lock **and 1,248 files of `node_modules/` were committed**. Nothing builds from the root. | Fix | `a52e49da`: removed; `/node_modules/` ignored |
| 2 | Info | `frontend/svelte.config.js` | Kit 3 reads no `svelte.config.js`; the config goes flat into `sveltekit({...})` in `vite.config.ts` (no `kit:` key). Every option we use survives: `files.routes`/`assets`, `outDir`, `extensions`, `preprocess`, `prerender.handleHttpError`, the adapter. The APP_ROLE switch moves with it. | Fix | `7fd479b4` |
| 3 | Info | `tsconfig.json`, `tsconfig.admin.json` | Kit 3 writes no `.svelte-kit/tsconfig.json`: extend `$app/tsconfig` (hub `97cc298`). The admin one extends `.svelte-kit-admin/…`: check how it resolves with `outDir`. | Fix || `7fd479b4` |
| 4 | Info | 12 files | `$app/stores` is gone in Kit 3 → `$app/state` (incl. 3 admin edit-page tests that mock it). | Fix || `7fd479b4` |
| 5 | Info | 34 files | `$app/environment` → `$app/env`; `$lib` → `#lib` (keep `$lib` by alias, as the hub does); `HandleClientError` from `@sveltejs/kit/hooks`. | Fix || `7fd479b4` |
| 6 | Info | `postcss.config.js` | Vite 8 + Tailwind 4: the hub moved to `@tailwindcss/vite` and dropped postcss/autoprefixer. | Fix || `7fd479b4` |
| 7 | Info | peers | No blockers: svelte-table-kit, tanstack-table-8-svelte-5, svelte-table-views-tanstack, mdsvex (vite ≥6), @sentry/svelte 11, testing-library accept Svelte 5.57 / Vite 8. svelte-query 5 stays (6 not needed). | — | |
| 8 | Major | `$env/static/public` | Kit 3 removed `$env/*`: public vars are declared in `src/env.ts` (`defineEnvVars`, `public`+`static`) and imported from `$app/env/public`. Verified: `.env.production` inlined in the tenant build; process env wins in the admin build (the image's build args). | Fix | `7fd479b4` |
| 9 | Minor | `$app/state` in legacy `$:` | Legacy `$:` doesn't track `$app/state`; the 7 `[id]` pages read params through a `toStore` helper. First version made the store at module level → **500 on `/legislation/:id` in SSR** (`state_read_outside_render`); now `routeParams()` per component. Missed by check/test/build; caught by the dev smoke. | Fix | `bc25f33c` |
| 10 | Major | Vite 8 command lock | Vite 8 refuses a second dev server on the same `cacheDir`: `dev:admin` (5179) would not start beside `dev` (5174), breaking `sert-enf-start`. Per-role `cacheDir`. | Fix | `bc25f33c` |
| 11 | Minor | tests | msw 2.15 (lock refresh) throws on a second `listen()` (`admin.test.ts` → `beforeAll`); `seo.test` read `svelte.config.js`; `$app/environment` still mocked for svelte-table-kit; vitest 4's ignored `poolOptions` dropped. | Fix | `7fd479b4` |
| 12 | Minor | `@shotleybuilder/svelte-table-kit` 0.6.0 | Imports the deprecated `$app/environment` (Kit 3 keeps a shim with a dev warning). Fix belongs in that package's repo. | Park | |
| 13 | Minor | echarts 6 | New default palette and `grid.containLabel` layout; `/reports` keeps 5's look via `charts/theme.ts` (5's nine colours + `LegacyGridContainLabel`). | Fix | `cf283e16` |
| 14 | Minor | `@tailwindcss/typography` 0.5.20 | Pins postcss-selector-parser 6.0.10 (moderate); scoped `overrides` to 6.1.6, `.prose` selectors unchanged. `npm audit`: 0. | Fix | `6a94bb85` |
| 15 | Info | prettier-plugin-svelte 4 | Rewraps inline tags in 10 pages (whitespace). Lint 79 warnings, 0 errors. | — | `7fd479b4` |
| 16 | Major | `/reports` (pre-existing) | Opened directly, `/reports` shows 0 everywhere and makes **no API call**: `useCasesQuery` reads `casesStore`, which only the `/cases` loader fills (since the Electric removal, `3f184ac2`, 2026-12-04). Not caused by the upgrade; the charts draw on echarts 6 with no errors. | Issue (Jason's go) | |
| 17 | Info | e2e | Browser check, SIF-style (Playwright 1.59 from SIF's node_modules, Firefox 1543), scratchpad only: auth from source on :4010 (the auth session's window; prefix `enforcement-e2e-`, one reset at the end, orgs `[]` after); a tenant-role dev backend on :4022 (`ENFORCEMENT_ROLE=tenant MIX_BUILD_PATH=_build/dev_tenant SERTANTAI_AUTH_URL=http://localhost:4010`), since :4002 is the stack's 0.2.1 container; the tenant Vite with `PUBLIC_API_URL=http://localhost:4022`. 6/6: public pages; `/auth/callback` → `/cases` with 20 rows (`/api/tables/cases` 200); `/reports` 4 canvases; `/legislation/:id` renders (Finding 9's fix); signed out → `http://localhost:4006/api/auth/refresh` (`$app/env/public`); admin SPA routes on :5179, no page errors. Not covered: the hub login and the refresh round-trip (the hub was on Docker auth). | — | |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
