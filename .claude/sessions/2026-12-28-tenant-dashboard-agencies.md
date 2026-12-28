---
session: Tenant dashboard and agencies
type: feature
status: pending
opened: 2026-12-28
version: "0.4"
plan: none yet
---

# Session: Tenant dashboard and agencies (PENDING)

## Problem

Jason's look at the tenant site after `2026-12-28-tenant-layout` (2026-12-28):
- **The dashboard is busy:** 6 columns of cards, with their buttons at different heights, and several cards showing zeros. Why they show zeros hasn't been checked yet: it may be the stats query (`$lib/query/dashboard.ts`, `GET /api/public/dashboard/stats`) or the period it asks for.
- **Agencies is a useful coarse filter** but sits under "More" in the header nav. It should be promoted.
- **The agency links don't filter.** `/agencies` links to `/cases?agency=<code>` and `/notices?agency=<code>`, but neither page reads `?agency=` (cases has its own `agencyFilter`, never set from the URL), so the link lands on the unfiltered list.

## Todo (draft)

- ⬜ Explore: why the dashboard cards show zeros (the stats endpoint and the period); which cards earn their place
- ⬜ Build: cases and notices read `?agency=` and start filtered (a test for each)
- ⬜ Build: Agencies in the main nav (`src/routes/+layout.svelte` `links`), and the agency cards' links consistent
- ⬜ Build: the dashboard decluttered: fewer columns, actions aligned, no zero-only cards (or the zeros fixed)
- ⬜ Verify: the frontend checks; Jason's browser check (desktop and 390 px, light and dark)
- ⬜ Close: changelog (end users); `/sertantai:session-close`

## Dependencies

- ✅ `2026-12-28-tenant-layout` (#52 part 1: PageShell and PageHeader on every tenant page)
