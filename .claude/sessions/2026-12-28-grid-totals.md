---
session: Grid totals
type: feature
status: pending
opened: 2026-12-28
version: "0.4"
plan: none yet
---

# Session: Grid totals (PENDING)

## Problem

The cases page used to show total cases, fines and costs over the filtered rows. GridLite pages on the server (`2026-12-28-gridlite-cases-notices`, Finding 3), so the browser can't add them up, and the cards went. The grid shows the count, and grouping with sum aggregations gives per-group sums. The kit's protocol has no ungrouped aggregate.

## Todo (draft)

- ⬜ Explore: a groupSummary over a constant computed column, an extra kind upstream in the kit (a svelte-gridlite-kit issue, Jason's go), or a small `/api/grid/cases/totals`; the grid's current filters via `onStateChange`
- ⬜ Build: a totals strip above the cases grid (count, fines, costs) that follows its filters; tests
- ⬜ Verify: the checks; Jason's look
- ⬜ Close: changelog; `/sertantai:session-close`

## Dependencies

- `2026-12-28-gridlite-cases-notices`
