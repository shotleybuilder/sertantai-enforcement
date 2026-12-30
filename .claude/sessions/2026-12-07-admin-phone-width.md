---
session: Admin pages at phone width
type: bugfix
status: closed
opened: 2026-12-07
closed: 2026-12-30
version: "0.4"
plan: .claude/plans/admin-phone-width.md   # approved 2026-12-30
issue: "#52"
outcome: success
summary: >
  #52 part 2: all 18 admin pages in PageShell with PageHeader, Overview back in the admin nav, the Apps menu
  (Hub), and every admin page fits 390 px (wide tables and tab rows scroll in their cards). The design kit's
  GridLite theme is copied and imported, so the tenant grids follow the brand and dark mode. drift DESIGN PASS.
decisions:
  - what: The admin Apps menu shows Hub, not apps={[]}
    why: "The frontend-design skill: don't pass apps={[]}; admin has no hub session, so nothing gated is granted"
    result: "appSwitcher({ current, urls: { hub } }) in the admin layout"
  - what: The width check runs on a stubbed API (Jason, 2026-12-30)
    why: A source admin backend starts Oban, which could run a live scrape and write the dev DB
    result: A scratch Playwright script with fixture JSON for every admin endpoint; not committed
  - what: Keep the pages' own titles (Agency Management, Edit Case…)
    why: Least churn in the page tests; only the layout changed
    result: Titles unchanged; the tests follow the back links and the h1
lessons:
  - "scrollWidth misses clipped tables: a table inside an overflow-hidden card fits the page but hides its columns. Check each table against its clipping ancestor."
  - "A dev backend from source in the admin role starts Oban; stub the API in the browser for UI checks"
artifacts:
  - frontend/src/routes-admin/
  - frontend/src/lib/sertantai/gridlite-theme.css
  - frontend/src/app.css
---

# Session: Admin pages at phone width (CLOSED)

## Problem

`2026-12-07-admin-design-tokens` (F4) found 8 admin pages wider than a 390 px phone, so the whole page scrolls sideways: agencies, config/scraping, duplicates, `releases/[id]`, offenders/reviews, scrape, scrape-sessions and scrape-sessions-design (429–587 px wide). Their tables and tab rows were built for desktop. This was already so before the token migration. Admin is an operator desktop tool, so it is low priority (Jason, 2026-12-07).

**With #52 part 2** (from `2026-12-28-tenant-layout`): the admin site's 18 pages move onto the kit's `PageShell` and `PageHeader` too (the issue's step 3 and 4, and the admin Overview link back now that `homeHref` matches only exactly). Wide tables in `overflow-x-auto` boxes are part of that standard, so the two go together.

**Resumed 2026-12-30** with #52 part 2. drift DESIGN also reads DRIFT for a newer reason: the GridLite kit (since 2026-12-28) wants the design kit's `gridlite-theme.css` copy and its import.

## Todo

- ✅ Build: the GridLite theme copy and import; check a tenant grid in light and dark
- ✅ Build: the admin layout (Overview back); the overview, releases and scraping pages in PageShell and PageHeader
- ✅ Build: the data pages (agencies, duplicates, offender reviews) and the forms (new and edit pages, config) in PageShell and PageHeader
- ✅ Build: wide tables in `overflow-x-auto` boxes and scrolling tab rows, page by page, until every page fits 390 px
- ✅ Verify: drift DESIGN PASS; the layout and `h1` greps; the 390 px and desktop width check in light and dark (screenshots)
- ✅ Verify: all frontend checks
- ✅ Close: changelog (Operators; End users for the grid theme), `/sertantai:session-close`; on Jason's go, push and close #52

## Pass rule (fixed)

1. `drift.sh --repo enforcement`: DESIGN PASS.
2. The layout grep, `grep -rnE '<main|max-w-(lg|xl|[2-7]xl)\b|container mx-auto' src/routes-admin --include=*.svelte`, finds nothing, other than inner text widths changed to `max-w-prose` or `max-w-md` on form fields, each listed.
3. The only `<h1` in each admin page comes from `PageHeader`: `grep -c '<h1' src/routes-admin` gives 0.
4. **The width check.** A scratch Playwright script (Firefox, not committed) opens every admin route at 390 px and 1280 px, in light and dark.
   - At 390 px, `document.documentElement.scrollWidth` is at most 390 on every page.
   - It saves the screenshots, which are checked by eye.
   - It also opens tenant `/cases` in light and dark for the grid theme.
5. All frontend checks pass: `format:check`, `lint` (0 errors), `check`, `check:admin`, `check:colours`, `test:run`, `build`, `build:admin`.
6. Jason's look at a few admin pages on a phone or a narrow window, or recorded as not done.

**The stop:**
- a page whose layout can't move without changing behaviour or a query;
- the theme makes a grid unreadable in light or dark;
- the admin dev server can't show a page with data without a dev DB write;
- the time box (3 hours) at halfway.

## Scope

- **In:**
  - `frontend/src/routes-admin/**` (the layout and 18 pages);
  - `frontend/src/lib/sertantai/gridlite-theme.css` (the copy) and `frontend/src/app.css` (the import);
  - the admin layout's tests;
  - `CHANGELOG.md` and the v0.4 roadmap.
- **Out:**
  - tenant pages, other than the theme's effect on the grids;
  - admin behaviour, the API, colours;
  - other kit copies;
  - #60.
- **Image role:** admin, plus the theme in the tenant static build.
- **Cross-service:** none.

## Runs that write

- Commits by path.
- **Jason's go:**
  - the servers: the backend on :4002 (reads only), admin Vite on :5179, tenant Vite on :5174;
  - the push;
  - the #52 comment and close.
- No dev DB writes.

## Dependencies

- ✅ `2026-12-07-admin-design-tokens`

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Low | `admin/releases/[id]`, the sample's value column | At 390 px the before and after values break mid-word (`break-all`), e.g. "Pen/din/g". This was there before; it's not layout. | Parked: a later admin UX pass (no stub; low, operator-only) | — |
| 2 | Info | Width check | `scrollWidth` alone passed duplicates, offender reviews and the agency form, whose tables were clipped by `overflow-hidden` cards. The check now also flags any table wider than its clipping ancestor. | Fixed (check and pages) | `93ffcdf4` |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|

## Outcome

**Success.** #52 is done: part 1 (tenant, `2026-12-28-tenant-layout`) and part 2 here (`996bfa40`, `e32a8858`, `de15dcf0`, `93ffcdf4`).

Pass rule:
1. **PASS.** `drift.sh --repo enforcement`: DESIGN PASS (it was DRIFT for the GridLite theme).
2. **PASS.** The layout grep finds nothing in `src/routes-admin`. The only inner width changed is the overview caption, from `max-w-2xl` to `max-w-prose`.
3. **PASS.** `<h1` count in `src/routes-admin` is 0: every title is a `PageHeader`. The overview gets its first h1 (Overview).
4. **PASS.** The width check: 18 routes × 390 and 1280 px × light and dark, 72 of 72 ok. No page is wider than 390 px, and no table is clipped. Screenshots were checked by eye. Tenant `/cases`: the `--gl-*` tokens resolve (`#ffffff`/`#18201a` light, `#19201a`/`#e9eee8` dark), and the grid is readable in both.
5. **PASS.** `format:check`, `lint` (0 errors), `check`, `check:admin`, `check:colours`, `test:run` (557 passed), `build`, `build:admin`.
6. **Not done.** Jason's own look at the admin pages at phone width hadn't happened at the close.

- **Servers:** admin Vite on :5179 and tenant Vite on :5174 were started and stopped by this session; no backend or DB was used.
- **Findings:** 1 parked (low, pre-existing), 1 fixed.
- **Docs:** none. The kit's rules are in the hub's skill, and no `/api` route or contract changed.
- **Changelog:** Changed and Fixed for operators (the admin layout, phone width), Fixed for end users (the grid colours).
- **Roadmap:** the #52 row is ✅.
- **Knowledge:** none.
