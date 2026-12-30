---
session: End-user help at /help
type: feature
status: active
opened: 2026-12-30
version: "0.4"
plan: /var/home/jason/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md   # approved 2026-12-30
issue: "#60"
---

# Session: End-user help at /help (ACTIVE)

## Problem

The hub's brief #60 (2026-12-14): give enforcement the fleet's end-user help at `/help`, following `sertantai-hub/devkit/help/README.md`. drift HELP reads MISSING. Enforcement already renders Markdown pages with mdsvex. Its old user help, `/docs`, is generic and partly wrong: it promises CSV/Excel export, and says API access is planned.

**Aim:** enforcement gets the fleet's help pages at `/help`, built from the hub's help kit, and drift HELP goes from MISSING to PASS. That closes #60.

## Todo

- ⬜ Build: pin mdsvex 0.12.8, wire the `help` layout, copy `HelpPage` and its test, add the contract test
- ⬜ Build: read each tenant route and write the help index and task pages, labels checked against the source
- ⬜ Build: the Help header link, the footer and `/docs` → `/help` redirect, contact and seo links, the layout test
- ⬜ Build: help routes in the screens spec; the profile's Docs line for `covers`
- ⬜ Verify: drift HELP PASS; `cmp` of the copies; the label grep; raw-colours; the 390/1280 light/dark width check (screenshots)
- ⬜ Verify: all frontend checks
- ⬜ Close: changelog (End users), roadmap ✅, `/sertantai:session-close`; on your go, push and close #60

## Pass rule (fixed)

1. `drift.sh --repo enforcement`: HELP PASS, and every other column unchanged (DESIGN and DOCS still PASS).
2. `cmp` shows `HelpPage.svelte` and `HelpPage.test.ts` match the hub's masters.
3. The contract test `help.test.ts` passes: every page has its frontmatter, and the index links all of them and only them.
4. Every bold label in the help pages appears in the route's Svelte source. A scratch grep checks this and lists any that don't.
5. `raw-colours.sh` on the new and changed files: no hits.
6. **The width check:** a scratch Playwright script (Firefox, the API stubbed as in #52, not committed) opens every help route and `/docs`:
   - at 390 px and 1280 px, in light and dark;
   - no sideways scroll;
   - `/docs` lands on `/help`;
   - the screenshots are checked by eye.
7. All frontend checks pass: `format:check`, `lint` (0 errors), `check`, `check:admin`, `check:colours`, `test:run`, `build`, `build:admin`. In the build output, `docs.html` is the redirect and no `help` page is prerendered.
8. Jason reads the pages, or the doc records that he hasn't.

**The stop:**
- a page can't be written truthfully without a feature the app doesn't have (it's said, not invented);
- the `/docs` redirect breaks the prerender (strict mode);
- the time box, at halfway.

## Scope

- **In:**
  - `frontend/package.json` (and the lock) and `frontend/vite.config.ts`;
  - `frontend/src/lib/sertantai/help/` (the copies);
  - `frontend/src/routes/help/**` (new);
  - `frontend/src/routes/docs/`;
  - `frontend/src/routes/+layout.svelte` and `layout.test.ts`;
  - the `/docs` links in `frontend/src/routes/contact/+page.svelte` and `frontend/src/lib/seo.ts`;
  - `frontend/e2e/screens.spec.ts`;
  - `.claude/session-profile.md` (the Docs line);
  - `CHANGELOG.md` and `.claude/versions/v0.4.md`.
- **Out:**
  - the admin site;
  - page behaviour, the API, the backend;
  - the other public pages;
  - the hub's masters;
  - the GlitchTip issues.
- **Image role:** the tenant static build only.
- **Cross-service:** none. The pages link to the hub's `/help`.

## Runs that write

- Commits by path.
- `npm install -E -D mdsvex@0.12.8`: only the lock and `package.json`.
- **Jason's go:**
  - tenant Vite on :5174 for the width check, with the API stubbed;
  - the push;
  - the #60 comment and close.
- No dev DB writes, no Docker, no prod.

## Dependencies

- `2026-12-28-tenant-layout` and `2026-12-07-admin-phone-width` (closed): the design kit is adopted and DESIGN passes, as HelpPage needs.
- `2026-12-30-docs-standard` (closed): #59.

## Parking list

- ENFORCEMENT-BACKEND-F was seen ×3 on 2026-12-30. The fix shipped in 0.3.9 the same day, so check it stays quiet. Not this session.

## Findings

| # | Severity | Finding | Triage | Fix |
|---|---|---|---|---|

## Agent use

| Agent | Model | Task | Result |
|---|---|---|---|
