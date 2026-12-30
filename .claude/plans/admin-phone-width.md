# Plan: Admin layout and phone width (resume `2026-12-07-admin-phone-width`, with #52 part 2)

**Type:** `bugfix` (the pending session's type). **Version:** `"0.4"`, Should row "#52 the layout standard (PageShell, PageHeader, the Apps menu), with `2026-12-07-admin-phone-width`".
**Aim:** the admin site moves onto the design kit's layout, with every admin page fitting a 390 px phone, and drift DESIGN goes back to PASS. That closes #52.

## Context

- **#52 part 1** (the tenant site) was done in `2026-12-28-tenant-layout`: PageShell, PageHeader, the Apps menu and the colour check. The admin site is left, and it's what this pending stub was for.
- **The admin survey (`src/routes-admin`):**
  - 18 pages, and none uses `PageShell` or `PageHeader`.
  - Each has the same old structure:
    - a white header band, with `max-w-7xl mx-auto px-4 sm:px-6 lg:px-8` and its own `h1` (`text-3xl`);
    - then a second `max-w-7xl` body container;
    - back links written by hand ("← Main Dashboard", "Back to Agencies").
  - The overview (`admin/+page.svelte`, 970 lines) has no `h1`.
  - `scrape` is the biggest page after it (951 lines).
- **F4 of `2026-12-07-admin-design-tokens`:** 8 pages are wider than 390 px (429–587 px): agencies, config/scraping, duplicates, `releases/[id]`, offenders/reviews, scrape, scrape-sessions and scrape-sessions-design.
- **The admin layout** (`src/routes-admin/+layout.svelte`):
  - It has `SertantaiHeader` with `homeHref="/admin"` and `apps={[]}`.
  - Its comment says the Overview link was dropped because `/admin` lit on every page. The kit now lights only the longest match, and `homeHref` matches only exactly, so the link can come back.
- **drift DESIGN reads DRIFT today,** for a newer reason: the GridLite theme.
  - Since the grids moved to `@shotleybuilder/svelte-gridlite-kit` (1.0.0-rc.1, 2026-12-28), the kit wants `devkit/design/gridlite-theme.css` copied to `src/lib/sertantai/`, and imported in `app.css` after `sertantai.css`.
  - The file maps every `--gl-*` colour to an `--sx-*` token. Today nothing sets those colours in enforcement, so the tenant grids use the kit's defaults and don't follow dark mode or the brand.
  - Every other design copy is byte-identical, and the favicon too.
- **Briefs and errors:**
  - Open `devkit-drift` issues: #52 (this session) and #60 (help, not taken).
  - Advisories: mix clean; npm 0 high/critical (1 moderate/low).
  - GlitchTip: 7 open on the backend, none seen in the last 7 days (the newest is 2026-12-16). All were fixed in earlier sessions, and are yours to resolve. Frontend: 0.

## Approach

0. **On approval:** set the stub `active`, give it `issue: "#52"`, this plan, the todos below (word for word) and the pass rule; commit it on its own.

Before writing any markup, load the skill `sertantai:frontend-design` and follow its Layout section.

1. **The GridLite theme** (clears the drift):
   - copy `devkit/design/gridlite-theme.css` byte for byte to `frontend/src/lib/sertantai/`;
   - add `@import './lib/sertantai/gridlite-theme.css';` to `src/app.css` after `sertantai.css`;
   - look at a tenant grid (`/cases`) in light and dark;
   - if a local style now fights a `--gl-*` token, note it as a Finding and don't restyle.
2. **The admin layout:**
   - bring back `{ href: '/admin', label: 'Overview' }`, and fix the stale comment;
   - keep `apps={[]}`: admin is signed in through GitHub at the edge, with no hub session, so an Apps menu has nothing to gate on. You can override this at approval.
   - `SertantaiHeader` gets nothing new: the kit's copy is current.
3. **Each admin page,** one commit per group, through the same pattern:
   - replace the header band and the body container with `<PageShell width=…>` and `<PageHeader title count subtitle back>`;
   - page tools (new, refresh, filters) go in `actions`, and tabs as `PageHeader` children;
   - hand-written back links become `back`;
   - no colour or behaviour changes.

   Widths, by the kit's page types:

   | Width | Pages |
   |---|---|
   | `full`, data tables | agencies, duplicates, offenders/reviews, scrape-sessions, scrape-sessions-design, config/scraping, releases |
   | `default`, overview and detail | the overview `admin/+page`, `releases/[id]`, `offenders/reviews/[id]`, scrape |
   | `narrow`, forms | agencies/new, `agencies/[id]/edit`, `cases/[id]/edit`, `notices/[id]/edit`, `offenders/[id]/edit`, config/scraping/new, config |

   The overview gets its first `h1` through `PageHeader` ("Overview"); "← Main Dashboard" becomes `back`, pointing at the tenant site's dashboard as it does today.
4. **Phone width,** on the 8 F4 pages and any other the check finds:
   - wrap each wide table in `<div class="overflow-x-auto">`;
   - tab rows scroll (`overflow-x-auto`, `whitespace-nowrap`) or wrap;
   - fixed `min-w-*` and `w-[…]` containers that force the width get the narrowest fix.
5. **Tests:**
   - the admin layout test (if there is one) checks that Overview lights only on `/admin`;
   - a Vitest test for one page type of each width, if the existing tests render pages; otherwise the width check below is the proof.

## Scope

- **In:**
  - `frontend/src/routes-admin/**` (the layout and 18 pages);
  - `frontend/src/lib/sertantai/gridlite-theme.css` (the copy) and `frontend/src/app.css` (the import);
  - the admin layout's tests;
  - `CHANGELOG.md`, and `.claude/versions/v0.4.md` (✅ at close).
- **Out:**
  - tenant pages (done in part 1), other than the theme's effect on the grids;
  - admin behaviour, the API, colours;
  - other kit copies;
  - #60.
- **Image role:** admin (the SPA is built into the admin image). The theme also touches the tenant static build.
- **Cross-service:** none; no `/api`, auth or hub change.

## Pass rule

1. `drift.sh --repo enforcement`: DESIGN PASS.
2. The layout grep, `grep -rnE '<main|max-w-(lg|xl|[2-7]xl)\b|container mx-auto' src/routes-admin --include=*.svelte`, finds nothing, other than inner text widths changed to `max-w-prose` or `max-w-md` on form fields, each listed.
3. The only `<h1` in each admin page comes from `PageHeader`: `grep -c '<h1' src/routes-admin` gives 0.
4. **The width check.** A scratch Playwright script (Firefox, not committed) opens every admin route at 390 px and 1280 px, in light and dark.
   - At 390 px, `document.documentElement.scrollWidth` is at most 390 on every page.
   - It saves the screenshots, and I check each by eye.
   - It also opens tenant `/cases` in light and dark for the grid theme.
   - Pages with a parameter use one real id from the admin API (read only).
5. All frontend checks pass: `format:check`, `lint` (0 errors), `check`, `check:admin`, `check:colours`, `test:run`, `build`, `build:admin`.
6. Your look at a few admin pages on a phone or a narrow window, or recorded as not done.

**The stop:**
- a page whose layout can't move without changing behaviour or a query;
- the theme makes a grid unreadable (contrast) in light or dark;
- the admin dev server can't show a page with data without a dev DB write;
- the time box at halfway.

## Todos

- ⬜ Build: the GridLite theme copy and import; check a tenant grid in light and dark
- ⬜ Build: the admin layout (Overview back); the overview, releases and scraping pages in PageShell and PageHeader
- ⬜ Build: the data pages (agencies, duplicates, offender reviews) and the forms (new and edit pages, config) in PageShell and PageHeader
- ⬜ Build: wide tables in `overflow-x-auto` boxes and scrolling tab rows, page by page, until every page fits 390 px
- ⬜ Verify: drift DESIGN PASS; the layout and `h1` greps; the 390 px and desktop width check in light and dark (screenshots)
- ⬜ Verify: all frontend checks
- ⬜ Close: changelog (Operators; End users for the grid theme), `/sertantai:session-close`; on Jason's go, push and close #52

## Agents

`sertantai:summariser` for long check output, if needed. No Fable agents. `sertantai:design-auditor` only if you ask.

## Runs that write

- Commits by path.
- **Your go:**
  - **the servers:** start the admin backend (`mix phx.server`, :4002, which only reads the dev DB) and admin Vite (`npm run dev:admin`, :5179), if they aren't already up. The tenant Vite on :5174 is down since the e2e session; I'd restart it, against :4002, for the `/cases` check;
  - the push;
  - the #52 comment and close.
- No dev DB writes. No Docker.

## Time box

3 hours.

## Verification

- drift DESIGN;
- the greps;
- the scratch width script's report (pages, widths, screenshots), with the screenshots checked by eye;
- the frontend checks.
