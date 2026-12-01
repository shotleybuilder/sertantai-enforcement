---
session: SvelteKit 3 and Vite 8
type: feature
status: pending
opened: 2026-12-01
---

# Session: SvelteKit 3 and Vite 8 (PENDING)

## Problem

The hub's `devkit/drift.sh` (VERSIONS, 2026-12-01) puts the frontend under the fleet's floors: `@sveltejs/kit` 2.48.5 (floor 3.1.1), `vite` 5.4.21 (floor 8.3.3), `echarts` 5.6.0 (floor 6.1.0). These are major upgrades: SvelteKit 3, three Vite majors, and echarts 6 (the `/reports` charts). The two builds (tenant and admin, `svelte.config.js`), prerendering (`check:prerender`, `check-crawlable.sh`) and the Electric shape client all ride on them. Svelte itself is already 5.59 (most components in legacy mode, `2026-11-28-svelte-version-reports`).

## Todo (draft, to plan)

- ⬜ Build: read the SvelteKit 3, Vite 6/7/8 and echarts 6 migration guides; list what breaks here
- ⬜ Build: the upgrades, one at a time (Vite with SvelteKit; echarts on its own)
- ⬜ Test: `npm run check`, `check:admin`, `lint`, `test:run`, both builds, `check:prerender`
- ⬜ Verify in dev: the tenant and admin apps, `/reports` charts, Electric shapes, the hub sign-in
- ⬜ Close

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
