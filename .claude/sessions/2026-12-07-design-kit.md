---
session: Design kit
type: feature
status: active
opened: 2026-12-07
plan: ~/.claude/plans/wondrous-toasting-plum.md   # approved 2026-12-07; copied to .claude/plans/ at close
issue: "#50"
---

# Session: Design kit (ACTIVE)

## Problem

Hub brief #50: adopt the fleet design kit (Moss brand, `--sx-*` tokens with light and dark themes, `data-app="enforcement"`, the shared `SertantaiHeader`/`SertantaiFooter`/`ThemeToggle`/`NoAccess`, WCAG AA contrast tests). `drift.sh` shows DESIGN MISSING. Enforcement is the first app after the hub to adopt it. Today neither build has a shared nav, and `raw-colours.sh` finds 2,509 palette classes (tenant 939, admin 1,570).
Plan: `~/.claude/plans/wondrous-toasting-plum.md`, approved 2026-12-07. The hub's answers (sign-out per C15, `apps=[]`, the admin SPA on the kit with `/oauth2/sign_out`, DESIGN PASS = copies and wiring, charts reading `--sx-*` at runtime) are in the plan. Jason: the admin pages' migration goes to a later session (a stub at close).

## Todo

- ⬜ Build: copy the kit (and `static-admin/`), pin the font, wire `app.css`, `app.html`, `.prettierignore`, `vite.config.ts`; drift DESIGN PASS
- ⬜ Build: tenant frame — root layout with `SertantaiHeader` (session, Sign Out, signed-out actions) and `SertantaiFooter`; remove the home page's and markdown layout's own header/footer
- ⬜ Build: admin frame — admin root layout with header and footer
- ⬜ Build: migrate the tenant pages and tenant `src/lib/` to tokens (batches by area: home and docs; data tables; reports and charts; dashboard and the rest), raw-colours clean per batch
- ⬜ Build: the pre-commit raw-colours ratchet in `.githooks/pre-commit` (+ README line)
- ⬜ Test: all the frontend checks, both builds, `check:prerender`; layout tests for the header wiring (as the hub's `7732c79`)
- ⬜ Verify: each tenant page and the admin shell in light/dark at 390 px and desktop on the dev servers; Jason's look; liaise any kit friction to the hub
- ⬜ Close: changelog (End users: the new look, dark mode), the admin-migration stub, #50 comment/close, `/sertantai:session-close`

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

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
