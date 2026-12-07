# Plan: Adopt the fleet design kit (#50)

**Type:** feature · **Title:** Design kit · **Slug:** `2026-12-07-design-kit` · **Issue:** #50 (hub brief, `devkit-drift`)

## Context

The hub's fleet design kit (hub session `2026-12-06-fleet-design-kit`) gives every Sertantai app one look: the Moss brand, `--sx-*` tokens with light and dark themes, an accent per app (`data-app="enforcement"`), the shared `SertantaiHeader` / `SertantaiFooter` / `ThemeToggle` / `NoAccess`, and WCAG AA contrast tests. `drift.sh --repo enforcement` shows DESIGN **MISSING**. Enforcement is the **first app after the hub** to adopt it (sif, calibration, compliance, legal have none), so it is also the kit's first test outside the hub.

What enforcement has today:
- Two static builds from one tree: the tenant/public site (`src/routes`, prerendered, hub-session cookie) and the admin SPA (`src/routes-admin`, assets `static-admin/`, behind oauth2-proxy). Both share `src/app.html` and `src/app.css`.
- **No shared nav:** both root layouts are 14 lines (QueryClientProvider only). The home page and `lib/layouts/markdown.svelte` draw their own header/footer; the other pages have none.
- `raw-colours.sh`: **2,509** palette classes — tenant `src/routes` 802, `src/lib` 137, admin `src/routes-admin` 1,570.
- The session claims (`email`, `role`, `name`, `org_name`) come from `loadSession()` (`src/lib/stores/auth.ts`, `GET /api/session`), today called only by `/auth/callback`.
- `/reports` echarts use their own series palette (`lib/components/reports/charts/theme.ts`).

**Liaison with the hub (`sertantai-hub-d6`, answered 2026-12-07):**
1. **Sign Out** follows auth's contract C15, as calibration does (`sertantai-calibration/frontend/src/lib/auth/signout.ts`): `POST ${PUBLIC_HUB_API_URL}/api/auth/logout` with credentials in a try/catch, then `endSession()`, then `window.location.assign(PUBLIC_HUB_URL)` even on failure. Never a link to a hub `/logout`. Dev origins 5174–5180 are allowed; **stack must confirm `https://enforcement.sertantai.com` is in prod `SERVICE_ORIGINS` before this ships** (a peer message to stack, then the deploy's check).
2. **`apps` = `[]`.** No fleet list exists; one would be a hub master change (parked at the hub, your call).
3. **Admin SPA:** the kit applies to both builds, same `data-app`; header with `user={null}` and `onSignOut` → oauth2-proxy's `/oauth2/sign_out`. Whether its page migration is in this session is your call (asked below).
4. **DESIGN PASS** = copies + wiring only; raw-colours is separate: pre-commit on staged files while migrating, then over all of `src/` when done (the hub's `npm run check:colours` over `git ls-files`). Run Prettier from `frontend/`; keep `src/lib/sertantai` in `.prettierignore`. The kit already has the `:where()` input rule for `@tailwindcss/forms`.
5. **Charts:** no kit mapping. Read `--sx-*` at runtime (`getComputedStyle`), axes `ink-soft`/`muted`/`line`, main series `accent`; rebuild the echarts theme on theme change (a MutationObserver on `<html>`). Kept in enforcement's `theme.ts`; a kit master later only on your go.

## Version

None: enforcement has no `.claude/versions/` yet (#43, open, not taken). This is fleet devkit work (#50).

## Scope

- **In (frontend only, both image roles' SPAs):**
  - Kit copies, byte for byte: 17 files into `frontend/src/lib/sertantai/`, `favicon.svg` and `theme-init.js` into `static/`, **and** the same two into `static-admin/` (the admin build's assets dir, which drift doesn't check; a Vitest test keeps them equal to `static/`).
  - `@fontsource-variable/public-sans@5.3.0` (exact pin); `.prettierignore`.
  - `src/app.css` (import the kit, drop the gray body and font stack), `src/app.html` (`data-app="enforcement"`, `/theme-init.js`, `/favicon.svg`; drop `favicon.png` and its prerender exception in `vite.config.ts`).
  - **Tenant frame:** `src/routes/+layout.svelte` gets `SertantaiHeader` (app name "Enforcement", links: Dashboard, Cases, Notices, Offenders, Offences, Legislation, Reports, the rest grouped), `apps={[]}`, the user from `loadSession()` on mount, Sign Out from a new `src/lib/auth/signout.ts` (C15, as calibration's, with a Vitest test), signed-out actions (About, Sign In → `redirectToLogin`); `SertantaiFooter`. The home page's and `markdown.svelte`'s own header/footer go.
  - **Admin frame:** `src/routes-admin/+layout.svelte` gets the header (name "Enforcement admin", the admin nav, `user={null}`, `onSignOut` → `/oauth2/sign_out`) and footer.
  - **Tenant migration to tokens:** every file in `src/routes/` and the tenant-side `src/lib/` (components, layouts, reports), by the skill's class map; the echarts theme reads `--sx-*` at runtime (axes and text from the tokens, the main series `accent`, the other series kept) and rebuilds on theme change.
  - **The ratchet:** `.githooks/pre-commit` runs `../sertantai-hub/devkit/design/raw-colours.sh` over staged `frontend/src` `.svelte/.ts` files (blocks; a missing hub checkout is a block too, no advisory checks).
- **Out:** the admin pages' migration (`src/routes-admin/`, `src/lib/admin/`, ~1,600 classes) → a pending follow-up session stub (your call, 2026-12-07), written at close; the backend, `/api`, auth, stack nginx; any edit to the kit's copies (changes go to the hub master); an echarts series-palette redesign.
- **Cross-service:** none on routes or auth. Sign Out calls the hub's `/api/auth/logout` cross-origin: a peer message asks stack to confirm the prod origin is in `SERVICE_ORIGINS` (a prerequisite of the next deploy, not of this session). The hub learns from enforcement's adoption (any kit friction goes to the hub session as a message, never as an edit there).

## Pass rule

1. `devkit/drift.sh --repo enforcement` (in the hub) shows DESIGN **PASS**.
2. All the frontend checks pass: `format:check`, `lint`, `check`, `check:admin`, `test:run` (with the kit's tests, contrast included), `build`, `build:admin`, `check:prerender`.
3. `raw-colours.sh` is clean over `src/routes/`, the tenant-side `src/lib/`, both root layouts and the markdown layout; the pre-commit ratchet blocks a staged file with a raw class.
4. Both apps sit under `SertantaiHeader`/`SertantaiFooter`; every tenant page looked at in light and dark at 390 px and desktop (dev servers 5174/5179), and Jason's look in dev.
5. No backend, `/api` or auth change in the diff.
6. #50: commented with what's done and what's deferred; closed on your go (the brief's "done when" is met by 1–3).

**The stop:** back to Jason if a kit copy would need editing to work here (that's a hub change); the hub's answers change scope (e.g. admin migration required now); a contrast test fails on enforcement's accent; the prerender check or a public page's SEO output changes beyond the header/footer; two honest attempts fail on one error; the time box runs out with the tenant pages unfinished (stop at a clean commit, list the rest).

## Todos (feature: Build · Test · Verify · Close)

1. ⬜ Build: copy the kit (and `static-admin/`), pin the font, wire `app.css`, `app.html`, `.prettierignore`, `vite.config.ts`; drift DESIGN PASS
2. ⬜ Build: tenant frame — root layout with `SertantaiHeader` (session, Sign Out, signed-out actions) and `SertantaiFooter`; remove the home page's and markdown layout's own header/footer
3. ⬜ Build: admin frame — admin root layout with header and footer
4. ⬜ Build: migrate the tenant pages and tenant `src/lib/` to tokens (batches by area: home and docs; data tables; reports and charts; dashboard and the rest), raw-colours clean per batch
5. ⬜ Build: the pre-commit raw-colours ratchet in `.githooks/pre-commit` (+ README line)
6. ⬜ Test: all the frontend checks, both builds, `check:prerender`; layout tests for the header wiring (as the hub's `7732c79`)
7. ⬜ Verify: each tenant page and the admin shell in light/dark at 390 px and desktop on the dev servers; Jason's look; liaise any kit friction to the hub
8. ⬜ Close: changelog (End users: the new look, dark mode), the admin-migration stub, #50 comment/close, `/sertantai:session-close`

## Agents

`sertantai:summariser` (Haiku) for long check/build output. No Fable agents.

## Runs that write (each Jason's go, not given by approving this)

- Pushes to GitHub (commits stay local until you say).
- #50 comment and close.
- `npm install` of the pinned font changes `package.json`/lockfile locally only (no go needed; listed for clarity).
- No dev DB, Docker, migrations or prod. Shipping to prod is a later `/sertantai:deploy`.

## Time box

~4 h. If the tenant migration runs over, stop at a clean commit and put the rest into the follow-up stub.

## Verification

- `cd frontend && npm run format:check && npm run lint && npm run check && npm run check:admin && npm run test:run && npm run build && npm run build:admin && npm run check:prerender`
- In the hub: `devkit/drift.sh --repo enforcement` → DESIGN PASS; `devkit/design/raw-colours.sh <tenant files>` → no hits.
- Dev servers (`npm run dev`, `npm run dev:admin`): toggle the theme on each page, phone and desktop width; signed in and signed out on the public pages.
