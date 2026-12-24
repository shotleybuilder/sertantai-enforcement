---
session: Svelte Version and the Reports Page
type: bugfix
status: pending
opened: 2026-11-28
version: "0.4"
---

# Session: Svelte Version and the Reports Page (PENDING)

## Problem

The frontend runs **Svelte 4.2.20**: `frontend/package.json` has `svelte: ^4.2.0`, and so does the lockfile. CLAUDE.md says "Svelte 5", which is wrong.

38 of the 42 `.svelte` files are Svelte 4. Only 4 use Svelte 5 runes (`$state`, `$derived`), which Svelte 4 reads as stores, so `/reports` is probably broken at runtime:
- `src/routes/reports/+page.svelte`;
- `src/lib/components/reports/charts/{Bar,Line,Pie}Chart.svelte`.

`/reports` also has 54 of the 362 `svelte-check` errors, and it links to `/reports/sectors` and `/reports/agencies`, neither of which exists. Found in `2026-11-28-retire-legacy-liveviews` (Findings 1–2). That session's `/reports/offenders` port is written in Svelte 4.

Related tooling, from the same session's Finding 3: `eslint-plugin-svelte` and `prettier-plugin-svelte` aren't installed, so `npm run lint` and `format:check` can't run.

## Draft todo

- ⬜ Confirm `/reports` in the browser: does it render, and what's in the console?
- ✅ Decide with Jason: convert `/reports` and its 3 charts to Svelte 4, or upgrade the app to Svelte 5 — **Svelte 5** (Jason, 2026-12-01). Done in `2026-11-30-blocking-hooks` (38bdb017): svelte 5.59, the other components in legacy mode, so `/reports`' runes now compile. Left: migrating the legacy components is optional, per file
- ⬜ `/reports`' offender and agency charts group by `offender_name` / `agency_name`, which the cases rows don't carry (one bucket each): join the names in, or drop the charts
- ⬜ The `/reports/sectors` and `/reports/agencies` cards: build the pages or remove the cards
- ✅ Install the missing eslint and prettier Svelte plugins so `lint` and `format:check` run (CI "Check formatting"). Done in `2026-11-30-frontend-split` (d796fdd3, 47b99761, the lockfile in 5a248f5e). `prettier-plugin-svelte` is pinned to 3.x for Svelte 4, so a Svelte 5 upgrade must move it to 4.x. The lint errors that remain are #36
- ✅ Correct CLAUDE.md's Svelte version (it says Svelte 5, which is now true; the session profile was corrected 2026-12-01)
