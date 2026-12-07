---
session: Admin pages on the design kit
type: feature
status: closed
opened: 2026-12-07
closed: 2026-12-07
plan: .claude/plans/2026-12-07-admin-design-tokens.md   # approved 2026-12-07
outcome: success
summary: >
  The admin SPA's pages and components moved onto the design kit's tokens (1,647 raw classes),
  so admin follows the light/dark theme; src/ now has no raw palette class, and pre-commit runs
  the hub's colour check over the whole tree. The admin dev workflow is in DEVELOPMENT_WORKFLOW.md.
  Jason passed admin in dev. Phone-width overflow on 8 admin pages is a pending stub.
decisions:
  - what: "the colour check runs over the whole tree in pre-commit, not in CI"
    why: "raw-colours.sh lives only in the private hub repo; asked the hub whether the kit should ship a copy"
    result: "npm run check:colours; .githooks/README.md says so"
  - what: "drop the admin 'Overview' nav link"
    why: "the kit's header lights a link on every path under it, and every admin page is under /admin"
    result: "the app name links to the overview; hub asked about an exact-match rule"
  - what: "the phone-width overflow of 8 admin pages goes to its own session"
    why: "layout, not colour, and older than this session; admin is an operator desktop tool (Jason)"
    result: "stub 2026-12-07-admin-phone-width"
lessons:
  - "the tenant session's converter took 1,647 classes to 13 leftovers; the hand review was gradients, a status dot and greyed boxes (bg-muted is no kit pair for on-solid)"
  - "a full-page screenshot's PNG width shows sideways overflow at phone width without opening each image"
  - "a pre-commit dry run must be prettier-clean, or format:check blocks before the check under test"
artifacts:
  - frontend/src/routes-admin/
  - frontend/src/lib/admin/components/
  - frontend/package.json
  - .githooks/pre-commit
  - docs-dev/DEVELOPMENT_WORKFLOW.md
issue: "#50"   # the brief, closed by 2026-12-07-design-kit; this is its follow-up
---

# Session: Admin pages on the design kit (CLOSED)

## Problem

`2026-12-07-design-kit` adopted the fleet design kit: both apps sit under the shared header and footer, and the tenant pages are on the `--sx-*` tokens. The admin SPA's pages still hold raw Tailwind palette classes: 1,647 hits over all of `src/`, every one in admin (18 pages in `src/routes-admin/admin/**`, `ScrapingProgress` and `FullResultsTable` in `src/lib/admin/components`). So in dark mode they stay light under the dark header (that session's F3), and the pre-commit ratchet blocks any admin page that is touched.

**Aim:** every admin page on the kit's tokens, so admin follows the theme; the raw-colours check over all of `src/`; the admin dev workflow written down.

**Version:** none. There is no `.claude/versions/` yet (#43). This is fleet devkit follow-up work (#50).

## Todo

1. ✅ Build: run the converter over `src/lib/admin/` and the admin pages in batches (overview and releases; scrape, scrape-sessions and the design page; config and config/scraping; data edits: cases, notices, offenders, agencies; reviews and duplicates). Hand-review each batch: on-solid, `bg-white`, gradients, overlays, focus rings. — `f625f3cd`: 0 left over all of `src/`; by hand: 2 gradients → flat soft fills, greyed icon boxes and the disabled button → sunken/muted (bg-muted is no kit pair for on-solid), a dot → `bg-ok`
2. ✅ Test: update the admin test selectors; all frontend checks pass — 21 selectors in 5 files; all 8 checks pass (503 tests, lint 0 errors / 79 warnings as before)
3. ✅ Build: `check:colours` script; pre-commit runs it over the whole tree; `.githooks/README.md`; dry-run block — `e6e8e53f`; dry run blocked by "frontend raw colours", then reverted
4. ✅ Docs: the admin dev workflow in `docs-dev/DEVELOPMENT_WORKFLOW.md` — `5ff11f47`, `e45f0ac8`
5. ✅ Verify: screenshots of each admin page in light/dark at 390/1280 (reusing the scratchpad `e2e/shots.mjs`), then Jason's look — 68 shots (17 routes; the review detail skipped, no reviews in dev), dark and light read cleanly; Jason: "Admin PASS"; dev restored (tenant container healthy)
6. ✅ Close: changelog (Operators: the admin pages follow the theme; the full-tree check), F-row for the CI gap, `/sertantai:session-close`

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
| F1 | The colour check can't run in CI: `raw-colours.sh` lives only in the hub, which is private | parked: asked the hub (`sertantai-hub-d6`, 2026-12-07): ship `raw-colours.sh` as a kit copy? | pre-commit only for now; `.githooks/README.md` says so |
| F2 | The full-tree check reads the working tree, not the index, so an unstaged raw class blocks an unrelated commit (and a staged one hidden by an unstaged fix passes) | accepted: same as the hub's `check:colours`; the tree is clean, so either way it shows up | none |
| F3 | The kit's header marks a link active on every path under its href, so "Overview" (`/admin`) was lit on every admin page | fixed here; the kit rule is a hub question (treat `homeHref` as exact?) | `1b0da1bb`: Overview dropped, the app name links to it |
| F4 | 8 admin pages are wider than a 390 px phone (tables and tab rows: agencies, config/scraping, duplicates, release, reviews, scrape, scrape-sessions, scrape-sessions-design; 429–587 px). Not new: layout, not colour | parked: stub `2026-12-07-admin-phone-width` (Jason) | — |

## Agent use

| Agent | Model | Task | Result |
|---|---|---|---|
| — | — | none (summariser not needed: the check logs were short) | — |

## Outcome

Success. The admin pages and components are on the kit's tokens and follow the theme. `src/` holds no raw palette class, and pre-commit checks the whole tree.

**Pass rule:**
1. PASS: `npm run check:colours` reports 0 over all of `src/`.
2. PASS: all 8 frontend checks pass (503 tests; lint 0 errors, 79 warnings as before).
3. PASS: pre-commit runs the full-tree check; the dry run was blocked by "frontend raw colours", then reverted.
4. PASS: 68 screenshots read cleanly with no white slabs; Jason passed admin in dev. Phone-width overflow (F4) is layout and was there before; it is stubbed.
5. PASS: frontend only (admin pages, admin layout, tests, `package.json`) plus the hook, its README and the dev doc. No backend, `/api`, auth or kit-copy change.
6. PASS: `DEVELOPMENT_WORKFLOW.md` has "The Admin SPA in Dev".

**Commits:** `f625f3cd` (tokens), `e6e8e53f` (hook), `5ff11f47` and `e45f0ac8` (docs), `1b0da1bb` (nav).
**Docs:** `docs-dev/DEVELOPMENT_WORKFLOW.md`, `.githooks/README.md`. Cross-repo: two questions to the hub (F1, F3), and nothing it has to do for enforcement.
**Changelog:** Operators: the admin pages follow the theme, the app name leads to the overview, the full-tree colour check, and the admin dev doc.
**Findings:** F1 parked (hub), F2 accepted, F3 fixed (hub asked), F4 stubbed.
**Next:** `2026-12-07-admin-phone-width`; a deploy to ship the new look (tenant and admin).
