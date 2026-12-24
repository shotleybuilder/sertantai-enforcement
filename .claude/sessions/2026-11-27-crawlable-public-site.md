---
session: Crawlable Public Site
type: feature
status: closed
opened: 2026-11-27
closed: 2026-12-24
outcome: success
---

> **Closed 2026-12-24** (`2026-12-24-roadmap-versioning`, #43): delivered at the cutover: `check-crawlable.sh` passed in prod on 2026-12-06 (`2026-12-01-admin-split-cutover`). The open todos below were overtaken by it; the hub's web-filter row can now include enforcement.

# Session: Crawlable Public Site (CLOSED)

Opened in the old session format. Converted to `.claude/sessions/README.md` on 2026-11-27 (#14). No plan file: it was started before plan mode was adopted.

## Problem

A corporate web filter blocks sertantai.com hosts as "Miscellaneous or Unknown". Categorisers crawl without JavaScript, and enforcement.sertantai.com serves an empty SPA shell, so it can't be categorised. The hub fixed this on 2026-11-24 and SIF copied the fix; enforcement is the last host. Requested by the hub session `web-filter-categorisation-ops`.

**Why suspended:** prod enforcement is intentionally down (Jason, 2026-11-27). The work is verified in dev. The prod frontend deploy is low priority and only on Jason's go. The hub is holding enforcement out of the vendor submissions until step 3.

## Todo

- ✅ Find: the cause, and the plan sent to the hub (one nginx line)
- ✅ Build: prerendering, seo.ts/PageMeta, the crawler files, the tests and the post-build check
- ✅ Verify in dev: local nginx with no JS, then JS hydration in headless Firefox
- ✅ Run: deploy steps 1–2 done by the stack session (746411e, live 11:18)
- ⏸️ (overtaken by the cutover) Verify in dev: sign-in through the hub (waits for the hub to be free; it owns the test accounts)
- ⏸️ (overtaken by the cutover) Close: commit on a branch (Jason's go)
- ⏸️ (overtaken by the cutover) Run: step 3, the prod frontend deploy (Jason's go; needs `frontend/.env.production`)
- ⏸️ (overtaken by the cutover) Smoke-test: `frontend/scripts/check-crawlable.sh` against prod, then report to the hub

## Pass rule (fixed)

1. `/` and every public page (/about, /contact, /docs, /privacy, /terms, /support) return HTML without JS, each with a `<title>`, a meta description and more than 300 chars of visible text.
2. robots.txt and `.well-known/security.txt` are served as `text/plain`, and sitemap.xml as XML.
3. App routes still load the SPA, and sign-in works.
4. A test guards against drift between seo.ts, the prerender flags and the sitemap.

**Copy rules:** the name is "Sertantai". Spongl Ltd is a not-for-profit; content is © Spongl Ltd. Contacts are jason@sertantai.com and security@sertantai.com. Never name customers or tenants.

## Scope

- **In:** `frontend/` (svelte.config.js, `src/lib/seo.ts`, `PageMeta.svelte`, the markdown layout, the home and contact pages, `static/` crawler files, `scripts/check-*.{mjs,sh}`), `scripts/deployment/build-frontend.sh`. Along the way: the dev-port fixes and the dev volume pin.
- **Out:** nginx and the stack (the hub/stack sessions own them), the hub, auth.
- **Cross-service:** stack nginx `try_files $uri $uri.html $uri/ /200.html;` (done by the stack, 746411e).

## Dependencies

- ✅ The stack nginx change and the 200.html copy on the server
- ⏸️ (overtaken by the cutover) The hub free to run the sign-in check

## Parking list

- `/admin` crash → raised as #13.
- An open API with no Ash policies → in #15.
- CLAUDE.md frontend port 5173 → 5174 → done in the session-model-alignment session.
- `sert-enf-start` still launches auth from the non-existent `~/Desktop/sertantai_auth` (auth now runs as a container) → a later fix.
- The markdown page bodies still say "EHS Enforcement" (only the titles, descriptions and chrome were rebranded) → Jason to decide.
- The home page example queries fetch `http://localhost:4002/api/nl-query` (broken in prod) → retired by #17 (MCP), or fixed first.
- MCP research → `docs-dev/ai/research-mcp-client-pattern.md`; the work is #17. The todo stubs #14–#17 were raised on 2026-11-27.

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Blocker | stack nginx | `try_files $uri $uri/ /index.html` has no `$uri.html`, so `/about` falls through to the shell; robots.txt is missing and gets the shell | Take | stack 746411e + `fallback: '200.html'` (uncommitted) |
| 2 | Major | `/admin` | `fetchAdminStats` doesn't unwrap `{data:...}`; the test mocks hide it | Parked | #13 |
| 3 | Blocker | `router.ex` `:api` | No auth required, and no Ash policies: PATCH /api/cases, DELETE /api/agencies, POST /api/scraping/start etc. are open (not live; prod is down) | Parked | #15 |
| 4 | Nit | `frontend/package-lock.json` | `npm ci` fails: the lockfile lacks optional platform deps (already the case before this session) | Parked | build-frontend.sh falls back to `npm install` |
| 5 | Nit | `src/routes/page.test.ts` | Fails 32/32 at HEAD as well; it tests an old dashboard landing page | Parked | none yet |

## Detail: findings (read-only)

- The prod frontend is rsync'd to `/var/www/enforcement-frontend` and served by the stack nginx (`sertantai-stack/nginx/conf.d/enforcement.sertantai.com.conf`).
- The prod build (Dec 2025) already has prerendered pages.
- `+layout.svelte` has no session gate. `/` is SSR-safe but wasn't prerendered.

## Detail: build (uncommitted)

- `svelte.config.js` uses `fallback: '200.html'`; `src/routes/+page.ts` prerenders.
- `src/lib/seo.ts` (PUBLIC_PAGES, SITE_URL, `PRERENDERED_PATHS`, `isPrerenderedPath`) and `PageMeta.svelte`.
- The markdown layout, home and contact pages use PageMeta, with the chrome rebranded "Sertantai Enforcement" and "© Spongl Ltd". The contact email is now jason@sertantai.com.
- `static/robots.txt`, `static/sitemap.xml`, `static/.well-known/security.txt` (Expires 2027-11-27).
- `src/lib/seo.test.ts`: 8 pass.
- `scripts/check-prerender.mjs` (`npm run check:prerender`) runs from `build-frontend.sh`.
- `scripts/check-crawlable.sh [BASE_URL]` runs the no-JS checks.
- **Dev fixes:**
  - Vite 5173 → 5174 (config/dev.exs, endpoint CORS, the auth_controller default, package.json, vite.config, both compose files, and the sert-enf scripts; stop and restart used to `kill -9` the hub's :5173);
  - Redis moved to 6380;
  - the compose volume pinned with `name: sertantai-enforcement_postgres_data`;
  - a local, gitignored `frontend/.env` (`PUBLIC_API_URL=http://localhost:4002`, `PUBLIC_ELECTRIC_URL=http://localhost:3001`). Without it, /dashboard and /data return 500.
- **Gotchas:**
  - `<svelte:head>` can't sit inside `{#if}`; put the condition inside the head.
  - A prod build needs the real `frontend/.env.production`.

## Detail: verification

- **Local nginx** (podman, the new try_files line): all 7 pages pass (1.3k–3.1k chars of text). robots and security.txt are text/plain; the sitemap is text/xml. /cases, /dashboard, /admin and /auth/login get the bare 200.html.
- **Prod after steps 1–2:** /about, /contact, /docs, /privacy, /terms and /support pass from the old build. `/` and the crawler files wait on step 3.
- **Dev DB** restored from the NAS dump `sertantai_enforcement_dev_20261127_114137.dump` (sha256 OK, PG 16.9, 30 tables).
  - Counts: cases 7194, notices 41678, offenders 30787, legislation 2452.
  - The orphan migration 20251219073619 was resolved by pulling c23695b7. `ash.codegen --check` is clean.
- **Headless Firefox:** the public pages hydrate; client nav works; /cases, /notices, /offenders, /dashboard, /data, /agencies and /legislation render data.

## Deploy steps (Jason)

1. ✅ `cp /var/www/enforcement-frontend/index.html …/200.html` on the server
2. ✅ The stack reloads nginx with the new try_files line
3. ⬜ `./scripts/deployment/deploy-frontend.sh --build` (needs `frontend/.env.production`)
4. ⬜ `frontend/scripts/check-crawlable.sh`, then report to the hub session

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| 2026-11-27 | none (web research subagents only, for the MCP side quest) | | | | |
