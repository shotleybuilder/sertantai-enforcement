---
session: Tenant layout
type: feature
status: closed
opened: 2026-12-28
closed: 2026-12-28
version: "0.4"
plan: .claude/plans/tenant-layout.md   # approved 2026-12-28
issue: "#52"
outcome: success
summary: >
  #52 part 1: all 14 tenant pages in the design kit's PageShell (tables full, contact narrow, landing flush)
  with PageHeader; the header's Apps menu links back to the hub; the colour check runs from the local
  copy, in the hook and in CI. Frontend checks pass, DESIGN PASS. Jason's look raised UX work beyond the
  layout, now two pending sessions. Part 2 (admin) is with the admin phone-width stub.
decisions:
  - what: split #52 by site; the tenant site first
    why: admin's pages go with the pending admin phone-width work
    result: part 2 in `2026-12-07-admin-phone-width`
  - what: the Apps menu shows Hub only
    why: /api/session doesn't return the token's apps claim, and the env has no other app origins
    result: parked in the #52 row's part 2
  - what: the header stays at max-w-page (no wide)
    why: half the pages are default width; the kit's default
    result: the table pages are full width under a page-width header
lessons:
  - "Svelte snippets work inside legacy-mode components, so a kit component's `actions` snippet needs no runes migration of the page."
artifacts:
  - .claude/sessions/2026-12-28-tenant-layout.md
  - .claude/plans/tenant-layout.md
  - .claude/sessions/2026-12-28-tenant-dashboard-agencies.md
  - .claude/sessions/2026-12-28-gridlite-cases-notices.md
---

# Session: Tenant layout (CLOSED)

## Problem

#52 (hub brief, 2026-12-08) asks every app to lay out its pages with the design kit's `PageShell` and `PageHeader`, and to give the header an Apps menu back to the hub. The kit copies are done (`4f0c1383`; DESIGN PASS). The tenant site still passes `apps={[]}`, has no page wrapper, mixes `container mx-auto` with `max-w-7xl`/`max-w-5xl` across 14 pages, and has three title styles. This is part 1, the tenant site. Part 2, the admin site, goes with `2026-12-07-admin-phone-width`.
Plan: `~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md`, approved 2026-12-28.

## Todo

- ✅ Build: the colour check on the local copy (`package.json`, pre-commit, CI)
- ✅ Build: the Apps menu in the root layout (`appSwitcher`, Hub)
- ✅ Build: the 6 table pages: `PageShell full` + `PageHeader`
- ✅ Build: the 6 default pages and contact: `PageShell` + `PageHeader` (the dashboard's select in `actions`; `back` links)
- ✅ Build: the landing page in `PageShell flush`; the layout grep at 0
- ✅ Verify: the frontend checks; `drift.sh` DESIGN; your browser check (desktop and 390 px, light and dark)
- ✅ Close: changelog (end users: consistent page titles and widths, a link back to the hub); `/sertantai:session-close`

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

- Part 2: the admin site's 18 pages → added to the pending `2026-12-07-admin-phone-width` (its Problem and a new todo).
- The Apps menu's gated apps: `/api/session` would need the token's `apps` claim (an additive field in `JwtAuth`'s `@session_fields`), and the env the other apps' origins → stays under #52 (its issue and roadmap row stay open), for part 2 or a hub decision.
- Jason's UI review (2026-12-28): the dashboard is busy (6 columns, misaligned buttons, zero cards); Agencies should be promoted; `/agencies`' View cases / View notices links don't filter (`?agency=` isn't read) → pending `2026-12-28-tenant-dashboard-agencies`.
- Cases and notices not on Jason's gridlite libraries (not yet a dependency; the other tables use svelte-table-kit) → pending `2026-12-28-gridlite-cases-notices`.
- Both new stubs have a v0.4 Should row.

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

## Outcome

**Success.** #52 part 1 is done: the tenant site is on the design kit layout. It ships with the next batched deploy. Part 2, the admin site, is in `2026-12-07-admin-phone-width`, so #52 stays open.

Pass rule:
1. PASS: the layout grep finds nothing outside `/+page.svelte`. Three inner text widths were changed to `max-w-prose` to get there.
2. PASS: the only `<h1` in `src/routes` is the landing page's; every other page's title is its `PageHeader`.
3. PASS by test: signed in, the Apps menu shows Hub, linking to `…/dashboard` (`layout.test.ts`); signed out, there is no menu. Not confirmed in the browser.
4. PASS: `format:check`, `lint` (0 errors), `check`, `check:admin`, `check:colours` (the local copy), `test:run` (558 passed), `build`, `build:admin`, and the pre-commit hook on each commit.
5. PASS: `drift.sh --repo enforcement`, DESIGN PASS.
6. Checked by Jason in the laptop browser (2026-12-28). He reported no layout fault. His points go beyond the layout (the dashboard, Agencies, the agency links, gridlite) and are parked in two pending sessions.

- **Findings:** none.
- **Docs:** none needed. The kit's rules live in the hub's skill; no `/api` route, contract or public-page path changed.
- **Changelog:** Added (the Apps menu) and Changed (page titles and widths) under Unreleased, for end users.
- **Roadmap:** the #52 row stays open (part 2). Two Should rows were added for the new stubs.
