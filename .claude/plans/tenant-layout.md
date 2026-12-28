# Plan: the layout standard on the tenant site (#52, part 1)

**Type:** `feature` · **Slug:** `2026-12-28-tenant-layout` · **Version:** `"0.4"`, Should row "#52 the layout standard …" (it stays open: part 2 is admin)
**Aim:** every tenant page uses `PageShell` and `PageHeader` at its page type's width, and the header's Apps menu leads back to the hub.

## Context

- #52 (hub brief, 2026-12-08, re-copy comment 2026-12-12) has four steps.
- **Step 1 is already done.** The kit was re-copied in `4f0c1383`: DESIGN is PASS in `drift.sh`, and `PageShell`, `PageHeader`, `apps.ts`, `SertantaiHeader`, `NoAccess`, `sertantai.css` and `scripts/raw-colours.sh` are byte-identical to the hub's. Two loose ends remain:
  - `check:colours` still runs the hub's copy (`../../sertantai-hub/devkit/design/raw-colours.sh`), and so does the pre-commit hook;
  - CI doesn't run it.
- **Left:** the Apps menu (step 2), the pages (step 3) and the checks (step 4).
- **The tenant site today:**
  - `src/routes/+layout.svelte` passes `apps={[]}`, so a signed-in user has no way back to the hub;
  - there's no page wrapper, and 14 pages mix `container mx-auto px-4 py-8` with `max-w-7xl` and `max-w-5xl` (19 hits in the layout grep);
  - there are three title styles, including "← Back to Dashboard" on the right and the dashboard's emoji title with its period select.
- **Split by site:**
  - this session does the tenant app;
  - admin's 18 pages go to part 2, merged with the pending `2026-12-07-admin-phone-width` stub, because both touch the same admin pages.

  "#52 to begin" → part 1.
- **Testing:** the tenant vite dev server is already running on the desktop (5174), with the ssh tunnel to the laptop. You check the pages in your laptop browser.

## Approach

1. **The colour check uses the local copy.**
   - `frontend/package.json` `check:colours` → `scripts/raw-colours.sh`; the same in `.githooks/pre-commit` (the hub-checkout guard goes).
   - Add a `npm run check:colours` step to `.github/workflows/ci.yml`'s frontend job.
2. **The Apps menu.** In `src/routes/+layout.svelte`: `apps={appSwitcher({ current: 'enforcement', urls: { hub: PUBLIC_HUB_URL } })}` (`$lib/sertantai/apps.ts`).
   - That gives Hub only. The gated apps need the token's `apps` claim, which `GET /api/session` doesn't return (`JwtAuth`'s `@session_fields`), and this app has no other app's origin in its env.
   - Adding them later is an additive field and env keys; it goes to the parking list, not this session.
3. **The pages**, one pattern each. Remove the page's own `container mx-auto …` / `max-w-*` wrapper; put `<PageShell width=…>` around the page; replace the title block with `<PageHeader title subtitle back? count?>` and an `actions` snippet. Snippets work in legacy-mode components, so the pages stay in their current Svelte mode (no runes are added to legacy files).

   | Width | Pages |
   |---|---|
   | `full` (data tables) | cases, notices, offenders, offences, legislation, data |
   | `default` | dashboard, reports, reports/agencies, reports/offenders, agencies, legislation/[id] |
   | `narrow` | contact |
   | own layout (landing) | `/` keeps its own `h1` and bands, in `PageShell flush`; `auth/callback` is a redirect stub (no change) |

   - "← Back to Dashboard" links go: the header's nav already does that job. A real parent link becomes `back` (legislation/[id] → Legislation; reports/* → Reports).
   - The dashboard's period select goes in `actions`, and its emoji leaves the title.
   - The wide tables sit in an `overflow-x-auto` box where they don't already (checked at 390 px).
   - The header stays at `max-w-page` (no `wide`): half the pages are `default`, and the kit's default is the fleet's look. This is easy to change if you'd rather have the frame full-width on the table pages.
4. **No colour or token changes**; no backend change; no `/api` change.

## Scope

- **In:**
  - `frontend/src/routes/+layout.svelte`;
  - the 14 tenant `+page.svelte` under `frontend/src/routes/`;
  - `frontend/package.json` (`check:colours`), `.githooks/pre-commit`, `.github/workflows/ci.yml`.
  - Tests: the existing page tests are updated where they assert the old title text or markup.
- **Out:**
  - `src/routes-admin` (part 2);
  - the kit files in `src/lib/sertantai/` (masters, never edited here);
  - the backend (`JwtAuth` and `/api/session`);
  - the hub, auth and the stack.
- **Image role:** the tenant static frontend only; the admin image is unchanged.
- **Cross-service:** none. The Apps menu links to the hub's existing `/dashboard`.

## Pass rule

1. The layout grep `grep -rnE '<main|max-w-(lg|xl|[2-7]xl)\b|container mx-auto' src/routes --include=*.svelte` finds nothing outside `/+page.svelte` (landing).
2. Every tenant page except `/` and `auth/callback` renders exactly one `PageHeader` `h1`. A grep finds no other `<h1` in `src/routes`, the landing page apart.
3. Signed in, the header's Apps menu shows Hub and links to `PUBLIC_HUB_URL/dashboard`.
4. The frontend checks pass: `format:check`, `lint` (0 errors), `check`, `check:admin`, `test:run`, `build`, `build:admin`, `check:colours` (local copy), and the pre-commit hook.
5. `drift.sh --repo enforcement` still shows DESIGN PASS.
6. Your look at the pages, in the laptop browser at desktop width and at about 390 px, in light and dark: no sideways page scroll, and titles consistent. Or recorded as not checked.

**The stop:**
- a page needs a kit change (a `PageHeader` or `PageShell` prop that doesn't exist): that's the hub's master, so it's parked for the hub;
- a page test that can't be updated without changing what the page does;
- more than 2 h.

## Todos

- Build: the colour check on the local copy (`package.json`, pre-commit, CI)
- Build: the Apps menu in the root layout (`appSwitcher`, Hub)
- Build: the 6 table pages: `PageShell full` + `PageHeader`
- Build: the 6 default pages and contact: `PageShell` + `PageHeader` (the dashboard's select in `actions`; `back` links)
- Build: the landing page in `PageShell flush`; the layout grep at 0
- Verify: the frontend checks; `drift.sh` DESIGN; your browser check (desktop and 390 px, light and dark)
- Close: changelog (end users: consistent page titles and widths, a link back to the hub); `/sertantai:session-close`

## Agents

`sertantai:summariser` for long check output, if needed. No review agents unless you ask (the issue names `sertantai:design-auditor` for after part 2).

## Runs that write

- Commits to `main` by path (no go needed).
- **Your go:** the push (it runs the pre-push checks and CI).
- No Docker, dev DB, prod or GitHub issue writes. Part 2 and the parked `apps` claim are recorded in the doc, not raised as issues.

## Time box

2 hours.

## Verification

- The vite server on 5174 reloads as each page changes; you watch through the tunnel.
- The greps for pass rules 1 and 2; the frontend checks; `drift.sh`.
- Nothing is deployed in this session: the tenant frontend ships with the next batched deploy.
