---
session: Grid totals
type: feature
status: closed
opened: 2026-12-28
closed: 2026-12-28
version: "0.4"
plan: .claude/plans/grid-totals.md   # approved 2026-12-28
outcome: success
summary: >
  The cases page has a totals strip again (cases, fines, costs) that follows the grid's filters and
  search. The kit's protocol has no ungrouped aggregate, so enforcement adds its own totals kind,
  GET /api/grid/:grid/totals, summing the spec's totals columns over the descriptor's rows. All checks
  pass; Jason's look waits for a deploy.
decisions:
  - what: a totals kind of enforcement's own, not a groupSummary over a constant column
    why: a constant column would join the allowlist, and global search would match it in every row
    result: ed074f06; a kit issue for an ungrouped aggregate is parked (Finding 1)
  - what: the strip sends the grid's raw filters, logic and search, from onStateChange
    why: GridLite sends the same, and no searchColumns, so the totals cover exactly the grid's rows
    result: 6fd3991e
lessons:
  - "To total a server-paged grid, copy the grid's own descriptor (filters, logic, search) from onStateChange; then the totals can't drift from the rows."
  - "Answers to debounced requests can still land out of order: keep a sequence number and drop all but the newest. A mutation check showed the test catches it."
artifacts:
  - .claude/sessions/2026-12-28-grid-totals.md
  - .claude/plans/grid-totals.md
---

# Session: Grid totals (CLOSED)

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

- ✅ Build: `Spec.totals`, cases' totals, `Compiler` `totals` kind, `Query.kind?`; tests both roles (`ed074f06`)
- ✅ Build: `RegulatorGrid` totals strip (debounced, stale answers dropped); fake server `totals` (`6fd3991e`)
- ✅ Build: cases page passes totals; page tests (`6fd3991e`)
- ✅ Build: CLAUDE.md grid paragraph; moduledocs (`294da853`, `ed074f06`)
- ✅ Verify: all checks; your look (or recorded): checks pass; the look is not checked (it waits for a deploy)
- ✅ Close: changelog (end users: the totals strip is back); `/sertantai:session-close`

## Findings

| # | Finding | Triage | Fix |
|---|---|---|---|
| 1 | The kit's protocol has no ungrouped aggregate; enforcement's `totals` kind stands in for one | Parked | A svelte-gridlite-kit issue, on Jason's go (owner: Jason). Until then, compliance would need the same addition for totals |

## Agent use

| Agent | Model | Task | Result |
|---|---|---|---|

## Outcome

**Success.**

**Pass rule:**
1. **PASS:** the conformance cases, unchanged, in both roles (admin 136 grid tests, tenant 126).
2. **PASS:** the `totals` tests in both roles:
   - sums over live rows only;
   - they follow a filter, OR logic, a global search and an empty match;
   - the count alone for notices;
   - an allowlist 400;
   - the tenant ETag and 304.
3. **PASS:** the cases page tests:
   - the strip shows the server's figures;
   - `?agency=` sends its filter and Show all sends none;
   - a late older answer is dropped (a mutation check: without the guard, that test fails).
4. **PASS:**
   - backend: format, credo, codegen; admin 1,659 (238 skipped, 50 excluded) and tenant 225; Dialyzer, Sobelow, the audit;
   - frontend: format, lint (0 errors), check, check:admin, check:colours; test:run 553 passed, 33 skipped; both builds.
5. **Not checked:** Jason's look waits for the next batched deploy.

**Timing:** a totals query with a global search over all cases took 19 ms in dev.

**Docs:**
- CLAUDE.md's grid paragraph;
- the moduledocs of `Compiler`, `Query`, `Spec`, `Registry` and `GridController`.

**Cross-repo:** none new. The stack follow-up (`ROUTING_ARCHITECTURE.md` should list `/api/grid`) stands.

**Changelog:** Added, for end users and for other apps. The Changed line saying the totals had gone is removed. The roadmap row is ✅.

## Dependencies

- `2026-12-28-gridlite-cases-notices` (closed)
