---
session: End-user help at /help
type: feature
status: closed
opened: 2026-12-30
closed: 2026-12-30
version: "0.4"
plan: .claude/plans/help-pages.md   # approved 2026-12-30
issue: "#60"
outcome: success
topics: [devkit]
summary: >
  The fleet help kit adopted: mdsvex pinned at 0.12.8, the help layout, HelpPage and the contract test, and eight
  help pages (index, getting started, the table tools, cases, notices, offenders, agencies/offences/legislation,
  reports), every bold label checked against the source. Help in the header and footer; /docs redirects to /help.
  drift HELP PASS.
decisions:
  - what: /docs becomes a prerendered redirect to /help
    why: The old page was generic and partly wrong; the redirect keeps old links working
    result: "docs/+page.ts redirect(308); the footer, contact page, seo and sitemap point at /help"
  - what: One shared page for the table tools
    why: Cases, notices, offenders, offences and legislation share GridLite's toolbar; the task pages link to it
    result: help/tables, linked from each task page
  - what: No help page for /data
    why: /data is a redirect to /cases since 2026-12-28
    result: The plan's provisional data page dropped (F2)
lessons:
  - "The shell's grep is a function (ugrep): use /usr/bin/grep in scripted checks, or every label reads as missing"
  - "A git rm stages the deletion, and a later bare git commit takes it along: commit by path, or check the staged set first"
artifacts:
  - frontend/src/routes/help/
  - frontend/src/lib/sertantai/help/
  - frontend/src/routes/docs/+page.ts
---

# Session: End-user help at /help (CLOSED)

## Problem

The hub's brief #60 (2026-12-14): give enforcement the fleet's end-user help at `/help`, following `sertantai-hub/devkit/help/README.md`. drift HELP reads MISSING. Enforcement already renders Markdown pages with mdsvex. Its old user help, `/docs`, is generic and partly wrong: it promises CSV/Excel export, and says API access is planned.

**Aim:** enforcement gets the fleet's help pages at `/help`, built from the hub's help kit, and drift HELP goes from MISSING to PASS. That closes #60.

## Todo

- ✅ Build: pin mdsvex 0.12.8, wire the `help` layout, copy `HelpPage` and its test, add the contract test
- ✅ Build: read each tenant route and write the help index and task pages, labels checked against the source
- ✅ Build: the Help header link, the footer and `/docs` → `/help` redirect, contact and seo links, the layout test
- ✅ Build: help routes in the screens spec; the profile's Docs line for `covers`
- ✅ Verify: drift HELP PASS; `cmp` of the copies; the label grep; raw-colours; the 390/1280 light/dark width check (screenshots)
- ✅ Verify: all frontend checks
- ✅ Close: changelog (End users), roadmap ✅, `/sertantai:session-close`; on your go, push and close #60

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

- ENFORCEMENT-BACKEND-F was seen ×3 on 2026-12-30. Its fix shipped in 0.3.9 the same day. → F3, parked, owner Jason (resolve it in GlitchTip once quiet).

## Findings

| # | Severity | Finding | Triage | Fix |
|---|---|---|---|---|
| F1 | Low | `legislation/[id]`'s **View Related Cases** and **View Related Notices** link to `/cases?legislation=<id>` and `/notices?legislation=<id>`, but the grid reads only `?agency=`, so each opens the whole unfiltered table. Found while writing the help. | Parked: a behaviour change, out of scope. The help page doesn't mention the two links. | — |
| F2 | Note | `/data` is a redirect to `/cases` (retired 2026-12-28), so it got no help page; the plan's provisional `data` page was dropped. Where the records come from is covered in getting-started. | Accepted | — |
| F3 | Note | ENFORCEMENT-BACKEND-F seen ×3 on 2026-12-30, the day its fix shipped in 0.3.9. | Parked: Jason resolves it in GlitchTip once it stays quiet | — |

## Agent use

| Agent | Model | Task | Result |
|---|---|---|---|
| — | — | none | — |

## Outcome

**Success.** drift HELP is PASS, with every other column unchanged. Commits: `ec63a54f` (the kit and the pages), `d54dafef` (header, footer, `/docs`).

Pass rule:
1. PASS: drift `--repo enforcement`, HELP PASS, DESIGN and DOCS PASS.
2. PASS: `cmp` of `HelpPage.svelte` and `HelpPage.test.ts` against the hub masters.
3. PASS: `help.test.ts` (and `HelpPage.test.ts`): 14 tests.
4. PASS: every bold label is found in `src/routes`, `src/lib` or the GridLite kits. Three situation lines ("If you can't find a company"…) were unbolded, as they aren't on-screen text.
5. PASS: `raw-colours.sh` on the new and changed files, no hits.
6. PASS: 36 of 36 runs (9 routes × 390/1280 × light/dark) had no sideways scroll, one `h1`, one `main`, the Help link and "Last checked", and `/docs` landed on `/help`. The screenshots were checked by eye (tenant Vite, the API stubbed; the server was stopped afterwards).
7. PASS: `format:check`, `lint` (0 errors, 65 warnings), `check`, `check:admin`, `check:colours`, `test:run` (571 passed, 33 skipped), `build`, `build:admin`. The build has `docs.html` as the redirect, and no help page is prerendered.
8. NOT DONE: Jason hasn't read the pages yet.

Findings: F1 (legislation detail links don't filter) is parked, low, as a behaviour change; F2 is accepted; F3 is parked with Jason.

Docs: `.claude/session-profile.md`'s Docs line gains the help `covers` rule. There's no cross-repo follow-up: the pages link to the hub's existing `/help`. The hub may want to note that enforcement has adopted, but drift already shows it.

Changelog: Added (end users), help pages at `/help`. Roadmap: the #60 half of the docs row ✅.
