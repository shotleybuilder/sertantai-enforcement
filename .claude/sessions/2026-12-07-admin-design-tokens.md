---
session: Admin pages on the design kit
type: feature
status: active
opened: 2026-12-07
plan: /var/home/jason/.claude/plans/wondrous-toasting-plum.md   # approved 2026-12-07
issue: "#50"   # the brief, closed by 2026-12-07-design-kit; this is its follow-up
---

# Session: Admin pages on the design kit (ACTIVE)

## Problem

`2026-12-07-design-kit` adopted the fleet design kit: both apps sit under the shared header and footer, and the tenant pages are on the `--sx-*` tokens. The admin SPA's pages still hold raw Tailwind palette classes: 1,647 hits over all of `src/`, every one in admin (18 pages in `src/routes-admin/admin/**`, `ScrapingProgress` and `FullResultsTable` in `src/lib/admin/components`). So in dark mode they stay light under the dark header (that session's F3), and the pre-commit ratchet blocks any admin page that is touched.

**Aim:** every admin page on the kit's tokens, so admin follows the theme; the raw-colours check over all of `src/`; the admin dev workflow written down.

**Version:** none. There is no `.claude/versions/` yet (#43). This is fleet devkit follow-up work (#50).

## Todo

1. ✅ Build: run the converter over `src/lib/admin/` and the admin pages in batches (overview and releases; scrape, scrape-sessions and the design page; config and config/scraping; data edits: cases, notices, offenders, agencies; reviews and duplicates). Hand-review each batch: on-solid, `bg-white`, gradients, overlays, focus rings. — `f625f3cd`: 0 left over all of `src/`; by hand: 2 gradients → flat soft fills, greyed icon boxes and the disabled button → sunken/muted (bg-muted is no kit pair for on-solid), a dot → `bg-ok`
2. ✅ Test: update the admin test selectors; all frontend checks pass — 21 selectors in 5 files; all 8 checks pass (503 tests, lint 0 errors / 79 warnings as before)
3. ✅ Build: `check:colours` script; pre-commit runs it over the whole tree; `.githooks/README.md`; dry-run block — `e6e8e53f`; dry run blocked by "frontend raw colours", then reverted
4. ✅ Docs: the admin dev workflow in `docs-dev/DEVELOPMENT_WORKFLOW.md` — `5ff11f47`, `e45f0ac8`
5. ⬜ Verify: screenshots of each admin page in light/dark at 390/1280 (reusing the scratchpad `e2e/shots.mjs`), then Jason's look — in progress: 68 shots (17 routes × light/dark × 390/1280; the review detail skipped, no reviews in dev); dark and light read cleanly, no white slabs
6. ⬜ Close: changelog (Operators: the admin pages follow the theme; the full-tree check), F-row for the CI gap, `/sertantai:session-close`

## Pass rule (fixed)

1. `npm run check:colours` reports **0** hits over all of `src/`.
2. All frontend checks pass:
   - `format:check`;
   - `lint` (0 errors);
   - `check` and `check:admin`;
   - `test:run`;
   - `build` and `build:admin`;
   - `check:prerender`.
3. Pre-commit runs the full-tree colour check, and a dry run with one raw class added to an admin page is blocked (then reverted).
4. Each admin page is screenshotted in light and dark at 390 px and 1280 px, with no light-on-light or dark-on-dark text and no white slabs in dark mode. Then Jason looks.
5. The diff has no backend, `/api` or auth changes, and no kit copy changes.
6. `DEVELOPMENT_WORKFLOW.md` has the admin dev section.

**The stop:** back to Jason if:
- a kit copy would need editing;
- a contrast test fails;
- a page needs a structural change, not just colours, to read in dark mode;
- two honest attempts on one error fail;
- the time box (~3 h) runs out. Then stop at a clean commit, list the pages left, and keep the ratchet on staged files.

## Scope

- **In (frontend, the admin image's SPA only):**
  - the 37 non-test files under `src/routes-admin/` and `src/lib/admin/`, by the kit class map (the scratchpad converter, then a hand review of on-solid, `bg-white`, gradients, overlays and focus rings);
  - the raw-class selectors in 5 admin `page.test.ts` files;
  - a `check:colours` script, with pre-commit running it over the whole tree;
  - `.githooks/README.md`;
  - `docs-dev/DEVELOPMENT_WORKFLOW.md`.
- **Out:**
  - CI. The hub repo is private, so Actions can't reach `raw-colours.sh` (a finding);
  - the backend, `/api`, auth, nginx;
  - kit copies;
  - tenant pages;
  - admin layout redesign.
- **Image role:** admin. **Cross-service:** none.

## Runs that write (each Jason's go)

- **Verify:**
  1. stop the `sertantai-enforcement-tenant` container;
  2. run `mix phx.server` from source on :4002, whose Oban cron writes to the dev DB;
  3. then restart the container.
- Pushes to GitHub.

## Dependencies

- ✅ `2026-12-07-design-kit` (the kit, the frames, the ratchet)

## Findings

| # | Finding | Triage | Fix |
|---|---|---|---|
| F1 | The colour check can't run in CI: `raw-colours.sh` lives only in the hub, which is private | parked: a hub question (ship `raw-colours.sh` as a kit copy?) | pre-commit only for now; `.githooks/README.md` says so |
| F2 | The full-tree check reads the working tree, not the index, so an unstaged raw class blocks an unrelated commit (and a staged one hidden by an unstaged fix passes) | accepted: same as the hub's `check:colours`; the tree is clean, so either way it shows up | none |
| F3 | The kit's header marks a link active on every path under its href, so "Overview" (`/admin`) was lit on every admin page | fixed here; the kit rule is a hub question (treat `homeHref` as exact?) | `1b0da1bb`: Overview dropped, the app name links to it |
| F4 | 8 admin pages are wider than a 390 px phone (tables and tab rows: agencies, config/scraping, duplicates, release, reviews, scrape, scrape-sessions, scrape-sessions-design; 429–587 px). Not new: layout, not colour | Jason's call (structural, so the stop rule) | — |

## Agent use

| Agent | Model | Task | Result |
|---|---|---|---|
