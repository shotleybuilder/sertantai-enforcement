---
session: Grid totals
type: feature
status: active
opened: 2026-12-28
version: "0.4"
plan: /var/home/jason/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md   # approved 2026-12-28
---

# Session: Grid totals (ACTIVE)

## Problem

The cases page used to show total cases, fines and costs over the filtered rows. GridLite pages on the server, so the browser can't add them up, and the cards went (`2026-12-28-gridlite-cases-notices`, Finding 3).

**Aim:** a totals strip above the cases grid (cases, fines, costs) that follows the grid's filters and search, summed on the server.

## Explore (2026-12-28)

- **The kit's protocol has no ungrouped aggregate.** `groupSummary` needs at least one group.
- **A constant computed column to group on would leak** into global search, which searches every allowed column.
- **GridLite sends no `searchColumns`.** So a totals request with the grid's `filters`, `filterLogic` and `globalSearch` gets exactly its rows.

So the backend gets a `totals` kind of its own.

## Pass rule

1. The conformance cases still pass in both roles, unchanged.
2. The `totals` tests pass in both roles:
   - sums over live rows only;
   - they follow filters, OR logic and global search;
   - the count alone where a grid has no totals;
   - the tenant's ETag and 304.
3. The cases page tests: the strip shows the server's figures, follows `?agency=` and Show all, and ignores a stale answer.
4. All the backend and frontend checks pass: both roles, Dialyzer, Sobelow, the hooks.
5. Jason's look at the strip as he filters and searches, on desktop and phone. Or recorded as not checked.

**The stop:**
- the totals can't reuse the compiler's `where_clause` without changing the protocol kinds;
- `onStateChange` doesn't fire on a filter or search change;
- the time box (2.5 h) is half spent.

## Scope

- **In:**
  - `Grid.Spec`, `Grid.Registry`, `Grid.Compiler` and `Grid.Query`, and the moduledocs;
  - `grid_controller_test.exs`;
  - `RegulatorGrid.svelte` and `fake-server.ts`;
  - the cases page and its test;
  - CLAUDE.md's grid paragraph.
- **Out:**
  - totals for the other grids;
  - the upstream kit issue;
  - the dashboard's totals.
- **Image role:** both.
- **Cross-service:** none. This is a new kind on the existing route.

## Todo

- ⬜ Build: `Spec.totals`, cases' totals, `Compiler` `totals` kind, `Query.kind?`; tests both roles
- ⬜ Build: `RegulatorGrid` totals strip (debounced, stale answers dropped); fake server `totals`
- ⬜ Build: cases page passes totals; page tests
- ⬜ Build: CLAUDE.md grid paragraph; moduledocs
- ⬜ Verify: all checks; your look (or recorded)
- ⬜ Close: changelog (end users: the totals strip is back); `/sertantai:session-close`

## Findings

| # | Finding | Triage | Fix |
|---|---|---|---|
| 1 | The kit's protocol has no ungrouped aggregate; enforcement's `totals` kind stands in for one | Parked | A svelte-gridlite-kit issue, on Jason's go |

## Agent use

| Agent | Model | Task | Result |
|---|---|---|---|

## Dependencies

- `2026-12-28-gridlite-cases-notices` (closed)
