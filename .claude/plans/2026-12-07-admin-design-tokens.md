# Plan: Admin pages on the design kit (resume of the pending stub)

**Type:** feature · **Title:** Admin design tokens · **Slug:** `2026-12-07-admin-design-tokens` (resumed, `pending` → `active`) · **Issue:** #50 follow-up (closed brief)

## Context

`2026-12-07-design-kit` put both apps under the kit's header and footer and moved the tenant pages onto the `--sx-*` tokens. Jason parked the admin pages in this stub. Today `raw-colours.sh` over all of `frontend/src` finds **1,647 hits, every one in admin**: 18 pages in `src/routes-admin/admin/**` (from 173 on the overview down to 55), plus `ScrapingProgress` (44) and `FullResultsTable` (33) in `src/lib/admin/components`. So in dark mode the admin bodies stay light under a dark header (F3), and the pre-commit ratchet blocks any admin page that is touched. Once admin is clean, the ratchet can check the whole tree instead of only staged files.

**Aim:** every admin page on the kit's tokens, so admin follows the theme. The raw-colours check then runs over all of `src/`, and the admin dev workflow is written down.

## Version

None. There is no `.claude/versions/` yet (#43, open, the only open devkit-drift brief, not taken here). This is fleet devkit follow-up work (#50).

GlitchTip: enforcement-backend has 5 open, all from today (2026-12-07): one Postgrex `57P03` "database system is starting up" and four "disconnected" on the prod DB, each x1. They look like a DB restart around the 0.2.2 deploy. Not taken here; your call.

## Scope

- **In (frontend, admin image's SPA only):**
  - all 37 non-test `.svelte`/`.ts` files under `src/routes-admin/` and `src/lib/admin/`, by the kit class map, using the tenant session's converter (scratchpad `tokenise.py`: neutrals → surface/raised/sunken/ink/line, indigo/blue → brand, green → ok, amber/yellow → warn, red → danger, purple → info, text at 700+ → `-strong`);
  - then a hand review of what the converter leaves or can't judge: `bg-white` (118 hits → `raised`/`surface`), `text-white` on solid buttons (37 hits → `on-solid`), the 8 gradient stops (→ soft tokens, or a flat soft background), overlays/modals, and focus rings;
  - the 21 raw-class selectors in 5 admin `page.test.ts` files move to the token classes, as `data/page.test.ts` did;
  - `scrape-sessions-design` is migrated like the others; it is still linked from scrape and scrape-sessions.
- **Ratchet over the whole tree:**
  - a `check:colours` script in `frontend/package.json` (the hub's form: `git ls-files` over `src/`, minus tests and `src/lib/sertantai`, path `../../sertantai-hub/devkit/design/raw-colours.sh`);
  - `.githooks/pre-commit` runs it on every frontend commit, instead of only on staged files;
  - the `.githooks/README.md` row is updated to match.
- **CI: out.** The hub repo is **private**, so Actions can't run `raw-colours.sh` without a token or deploy key (secrets setup). I'll log it as a finding, offered as a hub question: should the kit ship `raw-colours.sh` as a copy, like the other kit files?
- **Docs:** `docs-dev/DEVELOPMENT_WORKFLOW.md` gets an "Admin SPA in dev" section, as the stub's draft says (the source backend on :4002, `AdminStandIn`, why :4002 in the container and :4012 don't work, stop the tenant container first, and Oban cron runs against the dev DB).
- **Out:**
  - the backend, `/api`, auth, nginx;
  - any kit copy edit (those go to the hub);
  - tenant pages (already done);
  - a layout redesign of admin pages: colours only, with the structure unchanged.
- **Image role:** admin only. **Cross-service:** none.

## Pass rule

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

**The stop:** I come back to you if:
- a kit copy would need editing;
- a contrast test fails;
- a page needs a structural change, not just colours, to read in dark mode;
- two honest attempts on one error fail;
- the time box runs out. In that case I stop at a clean commit, list the pages left, and the ratchet stays on staged files.

## Todos (feature: Build · Test · Verify · Close)

1. ⬜ Build: run the converter over `src/lib/admin/` and the admin pages in batches (overview and releases; scrape, scrape-sessions and the design page; config and config/scraping; data edits: cases, notices, offenders, agencies; reviews and duplicates). Hand-review each batch: on-solid, `bg-white`, gradients, overlays, focus rings.
2. ⬜ Test: update the admin test selectors; all frontend checks pass
3. ⬜ Build: `check:colours` script; pre-commit runs it over the whole tree; `.githooks/README.md`; dry-run block
4. ⬜ Docs: the admin dev workflow in `docs-dev/DEVELOPMENT_WORKFLOW.md`
5. ⬜ Verify: screenshots of each admin page in light/dark at 390/1280 (reusing the scratchpad `e2e/shots.mjs`), then Jason's look
6. ⬜ Close: changelog (Operators: the admin pages follow the theme; the full-tree check), F-row for the CI gap, `/sertantai:session-close`

## Agents

`sertantai:summariser` (Haiku) for long check output. No Fable agents.

## Runs that write (each Jason's go, not given by approving this)

- **Verify (todo 5)** needs the admin app on a backend:
  - stop the stack's `sertantai-enforcement-tenant` container (it holds :4002);
  - run `mix phx.server` from source;
  - while it runs, its **Oban cron writes to the dev DB**;
  - afterwards, stop it and `docker start` the container.

  I'll ask before starting this, as I did last session. No volumes are touched.
- Pushes to GitHub (the unpushed `fbc0edfd` plus this session's commits).
- No migrations, Docker builds or pushes, or prod.

## Time box

~3 h. The converter does most of it; the hand review of 20 dense forms is the long part.

## Verification

- `cd frontend && npm run check:colours && npm run format:check && npm run lint && npm run check && npm run check:admin && npm run test:run && npm run build && npm run build:admin && npm run check:prerender`
- Pre-commit dry run: add `text-gray-500` to one admin page, stage it, commit → blocked by "raw colours"; revert.
- With the source backend running (on your go): `npm run dev:admin` (:5179). Toggle the theme on every admin route; screenshots from `shots.mjs`, with the admin route list.
