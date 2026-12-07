---
session: Design kit
type: feature
status: closed
opened: 2026-12-07
closed: 2026-12-07
plan: .claude/plans/2026-12-07-design-kit.md
issue: "#50"
outcome: success
summary: >
  Adopted the fleet design kit (#50): the kit copied byte for byte (drift DESIGN PASS), both apps
  under SertantaiHeader/SertantaiFooter with C15 sign-out, and the tenant pages and charts on the
  --sx-* tokens with dark mode, raw-colours clean, guarded by a pre-commit ratchet. Jason passed
  the tenant and admin looks in dev. The admin pages' migration is a pending follow-up.
decisions:
  - what: "the admin pages' token migration goes to its own session"
    why: "about 1,600 raw classes, operator-only pages; Jason's scope call"
    result: "stub 2026-12-07-admin-design-tokens; the ratchet migrates any admin page that is touched"
  - what: "sign-out per auth's contract C15, as calibration's; apps=[]; admin sign-out via /oauth2/sign_out"
    why: "the hub's answers (liaison 2026-12-07); stack confirmed the prod origin is in SERVICE_ORIGINS"
    result: "src/lib/auth/signout.ts with tests; the layouts pass the props"
  - what: "charts read --sx-* at runtime and redraw on theme change, in enforcement's own theme.ts"
    why: "the kit has no chart mapping yet (hub)"
    result: "chartTheme and watchTheme, with tests"
lessons:
  - "Vitest 4 on Node 25+ hides jsdom's localStorage behind Node's own; execArgv --no-experimental-webstorage fixes it (now in the kit README)"
  - "the typography plugin's .prose is in the utilities layer, so a token override must be unlayered"
  - "admin in dev has no login: the SPA needs the source backend on :4002 (AdminStandIn), which the stack's tenant container holds; :4012 is a prod build behind AdminGate"
  - "screenshots in light and dark at 390/1280 (Playwright, the cached headless Chrome) caught the prose bug before Jason's look"
artifacts:
  - frontend/src/lib/sertantai/
  - frontend/static/
  - frontend/static-admin/
  - frontend/src/app.css
  - frontend/src/app.html
  - frontend/src/routes/+layout.svelte
  - frontend/src/routes-admin/+layout.svelte
  - frontend/src/lib/auth/signout.ts
  - frontend/src/lib/components/reports/charts/theme.ts
  - frontend/vitest.config.ts
  - .githooks/pre-commit
  - .githooks/README.md
  - CHANGELOG.md
enables:
  - "2026-12-07-admin-design-tokens (the admin pages on the tokens)"
  - "the next deploy ships the new look (prod SERVICE_ORIGINS already allows enforcement's sign-out)"
---

# Session: Design kit (CLOSED)

## Problem

Hub brief #50: adopt the fleet design kit (Moss brand, `--sx-*` tokens with light and dark themes, `data-app="enforcement"`, the shared `SertantaiHeader`/`SertantaiFooter`/`ThemeToggle`/`NoAccess`, WCAG AA contrast tests). `drift.sh` shows DESIGN MISSING. Enforcement is the first app after the hub to adopt it. Today neither build has a shared nav, and `raw-colours.sh` finds 2,509 palette classes (tenant 939, admin 1,570).
Plan: `.claude/plans/2026-12-07-design-kit.md` (from `~/.claude/plans/wondrous-toasting-plum.md`), approved 2026-12-07. The hub's answers (sign-out per C15, `apps=[]`, the admin SPA on the kit with `/oauth2/sign_out`, DESIGN PASS = copies and wiring, charts reading `--sx-*` at runtime) are in the plan. Jason: the admin pages' migration goes to a later session (a stub at close).

## Todo

- ✅ Build: copy the kit (and `static-admin/`), pin the font, wire `app.css`, `app.html`, `.prettierignore`, `vite.config.ts`; drift DESIGN PASS. `e5c4aa25`; DESIGN PASS; kit tests 47/47 (F1)
- ✅ Build: tenant frame — root layout with `SertantaiHeader` (session, Sign Out, signed-out actions) and `SertantaiFooter`; remove the home page's and markdown layout's own header/footer. `36503874`; home and markdown layout also on tokens (prose via `--tw-prose-*` → `--sx-*`); layout tests 5/5
- ✅ Build: admin frame — admin root layout with header and footer. `36503874`; nav from the existing routes only (no admin list pages for cases/notices/offenders)
- ✅ Build: migrate the tenant pages and tenant `src/lib/` to tokens (batches by area: home and docs; data tables; reports and charts; dashboard and the rest), raw-colours clean per batch. `79292224`; ~800 classes by the skill's map (indigo/blue → brand; 700 text → `-strong`), contact's own nav/footer and the `min-h-screen` wrappers gone; charts read `--sx-*` at runtime and redraw on theme change
- ✅ Build: the pre-commit raw-colours ratchet in `.githooks/pre-commit` (+ README line). `79292224`; checked: a staged admin page is BLOCKED (99 hits), then reverted
- ✅ Test: all the frontend checks, both builds, `check:prerender`; layout tests for the header wiring (as the hub's `7732c79`). All pass (lint 0 errors, 79 warnings as before); tests 503 + layout 5, sign-out 2, chart theme 3, static copies 2
- ✅ Verify: each tenant page and the admin shell in light/dark at 390 px and desktop on the dev servers; Jason's look; liaise any kit friction to the hub. Screenshots (F2 fixed, `6ae2a299`); Jason: tenant PASS, admin works (design parked); dev restored after (source backend and Vite stopped, the stack's tenant container restarted, healthy)
- ✅ Close: changelog (End users: the new look, dark mode), the admin-migration stub, #50 comment/close, `/sertantai:session-close`. #50 commented and closed (CI green on `99c7479a`)

## Pass rule (fixed)

1. `devkit/drift.sh --repo enforcement` (in the hub) shows DESIGN **PASS**.
2. All the frontend checks pass: `format:check`, `lint`, `check`, `check:admin`, `test:run` (with the kit's tests, contrast included), `build`, `build:admin`, `check:prerender`.
3. `raw-colours.sh` is clean over `src/routes/`, the tenant-side `src/lib/`, both root layouts and the markdown layout; the pre-commit ratchet blocks a staged file with a raw class.
4. Both apps sit under `SertantaiHeader`/`SertantaiFooter`; every tenant page looked at in light and dark at 390 px and desktop (dev servers 5174/5179), and Jason's look in dev.
5. No backend, `/api` or auth change in the diff.
6. #50: commented with what's done and what's deferred; closed on Jason's go (the brief's "done when" is met by 1–3).

**The stop:** back to Jason if a kit copy would need editing to work here (a hub change); the hub's answers change scope; a contrast test fails on enforcement's accent; the prerender check or a public page's SEO output changes beyond the header/footer; two honest attempts fail on one error; the ~4 h time box runs out with the tenant pages unfinished (stop at a clean commit, list the rest).

## Scope

- **In:** frontend only, both builds: the kit copies (`src/lib/sertantai/`, `static/` and `static-admin/`), the font pin, `app.css`, `app.html`, `.prettierignore`, `vite.config.ts`; both root layouts (header, footer; tenant Sign Out via a new `src/lib/auth/signout.ts`, C15); the tenant pages and tenant-side `src/lib/` on tokens, the echarts theme from `--sx-*`; the pre-commit raw-colours ratchet.
- **Out:** the admin pages' migration (`src/routes-admin/`, `src/lib/admin/`) → a pending stub; the backend, `/api`, auth, stack nginx; edits to the kit copies; an echarts series-palette redesign.
- **Cross-service:** none on routes or auth. Sign Out POSTs to the hub's `/api/auth/logout`: stack to confirm the prod origin is in `SERVICE_ORIGINS` before the next deploy.

## Dependencies

- ✅ Hub `2026-12-06-fleet-design-kit` (the masters, hub `6b558a1`)
- ✅ Prod `SERVICE_ORIGINS` includes `https://enforcement.sertantai.com` (stack, read-only check of the running hub container, 2026-12-07; compose default, not overridden), so C15 sign-out can POST the hub's logout from prod

## Parking list

- The admin pages' migration → pending stub `2026-12-07-admin-design-tokens` (with the admin dev workflow as a docs todo)

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Minor | `vitest.config.ts` | On Vitest 4 with Node 26 the kit's theme tests saw `localStorage` undefined: Node 25+'s own global hides jsdom's (the hub runs Vitest 5) | Take | `execArgv: ['--no-experimental-webstorage']`; told the hub; the hub adds the line to the kit README (2026-12-07) |
| 2 | Minor | `src/app.css` | Screenshots (light/dark, 390/1280): the docs pages kept dark headings in dark mode — the typography plugin's `.prose` is in the utilities layer and beat the `@layer components` token override | Take | Override unlayered (`fix(frontend): prose…`) |
| 3 | Minor | admin SPA | In dark mode the admin pages stay light under the dark kit header: their classes are still raw until the admin migration | Take | Expected; the admin-migration stub (Jason, 2026-12-07) |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|

## Outcome

**Success.** Enforcement is on the fleet design kit; the tenant site is fully on the tokens with dark mode, and the admin site has the frame.

Pass rule:
1. **PASS**: `drift.sh --repo enforcement` DESIGN PASS (rechecked at close).
2. **PASS**: `format:check`, `lint` (0 errors; the 79 warnings as before), `check`, `check:admin`, `test:run` (503 passed, the kit's contrast tests included), `build`, `build:admin`, `check:prerender` (7 pages).
3. **PASS**: `raw-colours.sh` clean over the tenant `src/` (all but `src/routes-admin/`, `src/lib/admin/`, the tests and the kit copies); the ratchet blocked a staged admin page (99 hits) in a dry run.
4. **PASS**: both apps under the header and footer; screenshots in light/dark at 390/1280; Jason passed the tenant pages, and the admin works under the new frame (its page colours parked, F3).
5. **PASS**: no backend, `/api` or auth change (`git diff` over `lib`, `config`, `priv`, `test` is empty).
6. **PASS**: #50 commented and closed on Jason's go, after CI went green on `99c7479a` (run 47876594379).

Findings: F1 fixed (Vitest config; the hub adds it to the kit README), F2 fixed (`6ae2a299`), F3 by design (the admin stub).
Docs: `.githooks/README.md` (the ratchet). The admin dev workflow isn't written down anywhere; it's a todo in the stub. No `/api`, auth contract or public route change; the public pages' header/footer changed only (prerender check passes).
Changelog: End users (the Sertantai look, Sign Out through the hub, dark theme) and Operators (the admin frame, the ratchet) under [Unreleased].
Cross-service: the hub (kit README line for F1); stack confirmed prod `SERVICE_ORIGINS` (read-only). No follow-up owed.
Knowledge: none; no fleet note changes (the kit README is the hub's).
