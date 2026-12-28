---
session: Tenant layout
type: feature
status: active
opened: 2026-12-28
version: "0.4"
plan: ~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md   # approved 2026-12-28
issue: "#52"
---

# Session: Tenant layout (ACTIVE)

## Problem

#52 (hub brief, 2026-12-08) asks every app to lay out its pages with the design kit's `PageShell` and `PageHeader`, and to give the header an Apps menu back to the hub. The kit copies are done (`4f0c1383`; DESIGN PASS). The tenant site still passes `apps={[]}`, has no page wrapper, mixes `container mx-auto` with `max-w-7xl`/`max-w-5xl` across 14 pages, and has three title styles. This is part 1, the tenant site. Part 2, the admin site, goes with `2026-12-07-admin-phone-width`.
Plan: `~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md`, approved 2026-12-28.

## Todo

- ✅ Build: the colour check on the local copy (`package.json`, pre-commit, CI)
- ✅ Build: the Apps menu in the root layout (`appSwitcher`, Hub)
- ✅ Build: the 6 table pages: `PageShell full` + `PageHeader`
- ✅ Build: the 6 default pages and contact: `PageShell` + `PageHeader` (the dashboard's select in `actions`; `back` links)
- ✅ Build: the landing page in `PageShell flush`; the layout grep at 0
- ⬜ Verify: the frontend checks; `drift.sh` DESIGN; your browser check (desktop and 390 px, light and dark)
- ⬜ Close: changelog (end users: consistent page titles and widths, a link back to the hub); `/sertantai:session-close`

## Pass rule (fixed)

1. The layout grep `grep -rnE '<main|max-w-(lg|xl|[2-7]xl)\b|container mx-auto' src/routes --include=*.svelte` finds nothing outside `/+page.svelte` (landing).
2. Every tenant page except `/` and `auth/callback` renders exactly one `PageHeader` `h1`. A grep finds no other `<h1` in `src/routes`, the landing page apart.
3. Signed in, the header's Apps menu shows Hub and links to `PUBLIC_HUB_URL/dashboard`.
4. The frontend checks pass: `format:check`, `lint` (0 errors), `check`, `check:admin`, `test:run`, `build`, `build:admin`, `check:colours` (local copy), and the pre-commit hook.
5. `drift.sh --repo enforcement` still shows DESIGN PASS.
6. Jason's look at the pages, in the laptop browser at desktop width and at about 390 px, in light and dark: no sideways page scroll, and titles consistent. Or recorded as not checked.

**The stop:**
- a page needs a kit change (a `PageHeader` or `PageShell` prop that doesn't exist): that's the hub's master, so it's parked for the hub;
- a page test that can't be updated without changing what the page does;
- more than 2 h.

## Scope

- **In:** `frontend/src/routes/+layout.svelte`; the 14 tenant `+page.svelte`; `frontend/package.json` (`check:colours`), `.githooks/pre-commit`, `.github/workflows/ci.yml`; page tests that assert the old titles.
- **Out:** `src/routes-admin` (part 2); the kit files in `src/lib/sertantai/`; the backend (`JwtAuth`, `/api/session`); the hub, auth and the stack.
- **Image role:** the tenant static frontend only.
- **Cross-service:** none. The Apps menu links to the hub's existing `/dashboard`.

## Dependencies

- ✅ `4f0c1383` the kit re-copy (#66)

## Parking list

- Part 2: the admin site's 18 pages, with `2026-12-07-admin-phone-width`.
- The Apps menu's gated apps: `/api/session` would need the token's `apps` claim (an additive field in `JwtAuth`'s `@session_fields`), and the env the other apps' origins.

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Build (2026-12-28)

- `5bd94bbb` the colour check runs `frontend/scripts/raw-colours.sh` (byte-identical to the hub's master), from `check:colours`, the pre-commit hook and a new CI step; the hook no longer needs the hub checkout.
- `5dddb898` the Apps menu: `appSwitcher({ current: 'enforcement', urls: { hub: PUBLIC_HUB_URL } })`, shown when signed in; 2 layout tests.
- `9a7d9871` cases, notices, offenders, offences, legislation and data in `PageShell width="full"` with `PageHeader` (title and subtitle); the "← Back to Dashboard" links and the 1400 px `.container` rule are gone. The data page's container test now checks `main[data-width="full"]`.
- `718900d5` dashboard, reports, reports/agencies, reports/offenders, agencies and legislation/[id] in `PageShell` (default); contact `narrow`; the landing page `flush` (its own `h1`).
  - The dashboard's period select (now with `aria-label`) and the reports' Export CSV are in `actions`; the dashboard title loses its emoji.
  - reports/* and legislation/[id] get `back` links; the legislation type badge moves to the title row, and its dead mobile `<style>` goes.
  - Three inner text widths (`max-w-2xl` on two paragraphs, `max-w-xl` on an empty-state card) became `max-w-prose`, so the layout grep is clean outside the landing page.
- The layout grep is clean outside `/+page.svelte`; the only `<h1` in `src/routes` is the landing page's.
- Checks: `format:check`, `lint` (0 errors, 79 warnings), `check`, `check:admin`, `check:colours`, `test:run` (558 passed, 33 skipped), `build`, `build:admin`: all exit 0. `drift.sh`: DESIGN PASS.

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
