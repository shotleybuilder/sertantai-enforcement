# Plan: End-user help at `/help` (#60)

**Type:** `feature`. **Slug:** `2026-12-30-help-pages`. **Version:** `"0.4"`, the Should row "#59 the docs standard …, then #60 end-user help at `/help`". #59 is ✅; this session delivers the #60 half, and the row gets its ✅ at close.

**Aim:** enforcement gets the fleet's help pages at `/help`, built from the hub's help kit, and drift HELP goes from MISSING to PASS. That closes #60.

## Context

- **The brief, #60 (hub, 2026-12-14):** adopt `sertantai-hub/devkit/help/README.md`. The hub's `/help` is the working example: an index and 8 task pages.
- **What drift HELP checks:**
  - `mdsvex` pinned exactly at 0.12.8. Today the range is `^0.12.6`, and 0.12.8 is already installed, so only `package.json` changes;
  - `HelpPage.svelte` and `HelpPage.test.ts` are byte copies in `src/lib/sertantai/help/`;
  - the `help` layout is wired in `vite.config.ts`;
  - `src/routes/help/+page.md` and `help.test.ts` exist.
- **Enforcement already has mdsvex,** with a `markdown` layout used by the public pages (`/docs`, `/about`, `/support`, `/terms`, `/privacy`). All of these are prerendered.
- **`/docs` is the old user help:**
  - it's generic, and partly wrong ("Data Export … CSV and Excel", "API access is planned");
  - it has a raw-colour box (`bg-yellow-50`);
  - it's linked from the footer ("Docs"), `contact/+page.svelte:223` and `lib/seo.ts`.
- **The signed-in routes have no guard of their own.** The layout never redirects; the data APIs return 401, and `authFetch` sends people to sign-in. The help pages call no API, so they're readable by anyone with the URL, like the hub's. They aren't prerendered or in the sitemap, and they hold nothing private.
- **Other checks at start:**
  - open sessions: two pending stubs (date provenance, HSE temporary register), neither related;
  - drift briefs: only #60;
  - advisories: mix clean; npm 0 high/critical (1 moderate/low);
  - GlitchTip: 8 open on the backend, 0 on the frontend. One was seen in the last 7 days: ENFORCEMENT-BACKEND-F, last 2026-12-30, ×3. Its fix shipped in 0.3.9 today, so those events are probably from before the deploy. It's worth checking it stays quiet. Not taken.

## Approach

1. **The kit:**
   - pin `"mdsvex": "0.12.8"` in `frontend/package.json` (`npm install -E -D mdsvex@0.12.8`, a lock no-op);
   - add `help: …/src/lib/sertantai/help/HelpPage.svelte` beside `markdown` in `vite.config.ts`'s mdsvex `layout`;
   - copy `HelpPage.svelte` and `HelpPage.test.ts` byte for byte from the hub;
   - copy the hub's `src/routes/help/help.test.ts` to `frontend/src/routes/help/` unchanged, if it doesn't name hub paths; otherwise only its comment changes.
2. **The pages,** from `devkit/help/templates/`, in the README §4 voice:
   - each bold label is checked against the Svelte source, and each page's `covers` lists its routes;
   - the provisional set is below. The final set comes from reading each route, and the index links all of them;
   - accounts, the team, app access and API keys link to `https://sertantai.com/help` and aren't repeated here.

   | Page | Covers |
   |---|---|
   | `/help` (index) | `/help` |
   | `getting-started`: open Enforcement and find your way round | `/dashboard` |
   | `cases`: find enforcement cases (filters, sorting, columns, totals) | `/cases` |
   | `notices`: find enforcement notices | `/notices` |
   | `offenders`: look up a company or person | `/offenders` |
   | `reports`: see trends and the reports | `/reports`, `/reports/agencies`, `/reports/offenders` |
   | `reference`: agencies, offences and legislation | `/agencies`, `/offences`, `/legislation`, `/legislation/[id]` |
   | `data`: where the data comes from and how current it is | `/data` (if the route fits that) |
3. **Ways in, and `/docs`:**
   - add a `{ href: '/help', label: 'Help' }` header link at the end of the signed-in `links`. Enforcement's header has no Settings, so it goes last;
   - the footer's "Docs" becomes "Help" → `/help`;
   - `/docs` becomes a prerendered redirect to `/help` (a `+page.ts` `redirect(308, '/help')`), so old links keep working. Its `seo.ts` entry is dropped and the contact page's link moves to `/help`;
   - the other public pages stay as they are. You can override the `/docs` choice at approval.
4. **Tests and screens:**
   - `layout.test.ts` checks that Help is in the signed-in links;
   - the help routes go in `e2e/screens.spec.ts`'s `ROUTES`, and `/docs` comes out;
   - the profile's Docs line gains README §5's rule: a change to a route in a page's `covers` updates that page and its `verified` date.

## Scope

- **In:**
  - `frontend/package.json` (+ lock) and `frontend/vite.config.ts`;
  - `frontend/src/lib/sertantai/help/` (the copies);
  - `frontend/src/routes/help/**` (new);
  - `frontend/src/routes/docs/`;
  - `frontend/src/routes/+layout.svelte` and its `layout.test.ts`;
  - `frontend/src/routes/contact/+page.svelte` (one link) and `frontend/src/lib/seo.ts`;
  - `frontend/e2e/screens.spec.ts`;
  - `.claude/session-profile.md` (the Docs line);
  - `CHANGELOG.md` and `.claude/versions/v0.4.md`.
- **Out:**
  - the admin site (its operators have no help pattern);
  - any page's behaviour, the API, the backend;
  - the other public pages;
  - the hub's help, and edits to hub masters;
  - the GlitchTip issues.
- **Image role:** the tenant static build only. The admin image is untouched.
- **Cross-service:** none. The pages link to the hub's `/help`, which already exists; no `/api`, auth or nginx change.

## Pass rule

1. `drift.sh --repo enforcement`: HELP PASS, and every other column unchanged (DESIGN, DOCS still PASS).
2. `cmp` shows `HelpPage.svelte` and `HelpPage.test.ts` match the hub's masters.
3. The contract test `help.test.ts` passes: frontmatter on every page, and the index links all of them and only them.
4. Every bold label in the help pages appears in the route's Svelte source. I check this with a scratch grep and list any that don't.
5. `raw-colours.sh` on the new and changed files: no hits.
6. **The width check:** a scratch Playwright script (Firefox, the API stubbed as in #52, not committed) opens every help route and `/docs`:
   - at 390 px and 1280 px, in light and dark;
   - no sideways scroll;
   - `/docs` lands on `/help`;
   - I check the screenshots by eye.
7. All frontend checks pass: `format:check`, `lint` (0 errors), `check`, `check:admin`, `check:colours`, `test:run`, `build`, `build:admin`. The build output has `docs.html` as the redirect, and no `help` pages prerendered.
8. You read the pages, or it's recorded as not done.

**The stop:**
- a page can't be written truthfully without a feature the app doesn't have (it's said, not invented);
- the `/docs` redirect breaks the prerender (strict mode);
- the time box at halfway.

## Todos

- ⬜ Build: pin mdsvex 0.12.8, wire the `help` layout, copy `HelpPage` and its test, add the contract test
- ⬜ Build: read each tenant route and write the help index and task pages, labels checked against the source
- ⬜ Build: the Help header link, the footer and `/docs` → `/help` redirect, contact and seo links, the layout test
- ⬜ Build: help routes in the screens spec; the profile's Docs line for `covers`
- ⬜ Verify: drift HELP PASS; `cmp` of the copies; the label grep; raw-colours; the 390/1280 light/dark width check (screenshots)
- ⬜ Verify: all frontend checks
- ⬜ Close: changelog (End users), roadmap ✅, `/sertantai:session-close`; on your go, push and close #60

## Agents

`sertantai:summariser` for long check output, if needed. No Fable agents.

## Runs that write

- Commits by path.
- `npm install -E -D mdsvex@0.12.8`, which only changes the lock and `package.json`.
- **Your go:**
  - starting tenant Vite (:5174) for the width check. The API is stubbed in the browser, so no backend or DB is needed;
  - the push;
  - the #60 comment and close.
- No dev DB writes, no Docker, no prod.

## Time box

2.5 hours.

## Verification

- drift HELP;
- the contract and HelpPage tests;
- the scratch label grep and the width script's report, with the screenshots checked by eye;
- the frontend checks.
