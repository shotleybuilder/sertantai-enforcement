# Plan: grid totals (resumes the pending stub `2026-12-28-grid-totals`)

**Type:** `feature` · **Version:** `"0.4"`, the Should row "Grid totals" (already on the roadmap)
**Aim:** a totals strip above the cases grid (cases, fines, costs) that follows the grid's filters and search, summed on the server.

## Context

The cases page used to show total cases, fines and costs over the filtered rows. GridLite pages on the server, so the browser can't sum them, and the cards went (`2026-12-28-gridlite-cases-notices`, Finding 3; you parked it).

**What exploring turned up:**
- **The kit's protocol has no ungrouped aggregate.** `groupSummary` needs at least one group (`Compiler.grouping!` rejects `[]`, as the protocol says).
- **A constant computed column to group on would leak.** It would join the allowlist, so global search, which searches every allowed column when no `searchColumns` is sent, would match it: searching "all" would match every row.
- **GridLite sends no `searchColumns`** (`GridLite.svelte`: only `globalSearch`), so the server searches its allowlist. A totals request with the same `filters`, `filterLogic` and `globalSearch` gets exactly the grid's rows.
- **`GridState`** (`onStateChange`, already wired in `RegulatorGrid`) carries `filters`, `filterLogic` and `globalSearch`.

## Approach

### 1. Backend: a `totals` kind, enforcement's own

`GET /api/grid/:grid/totals?d=<descriptor>` is a new kind on the existing route, not a protocol kind.
- **`Spec`** gains `totals: []`, the columns that may be summed. For cases: `offence_fine` and `offence_costs`. Notices and the others get none: a totals request there returns the count alone. They can be added later with one line each.
- **`Compiler.build("totals", d, ctx)`:**
  - the SQL is `SELECT COUNT(*) AS "count", COALESCE(SUM("offence_fine"), 0) AS "offence_fine", … FROM … WHERE <the same where_clause(d)>`;
  - the summed columns come from the spec only, never from the request;
  - the descriptor takes `filters`, `filterLogic`, `globalSearch` and `searchColumns`, as `count` does;
  - the answer is `{"count": n, "sums": {"offence_fine": x, "offence_costs": y}}`, with money as numbers, as `Encode` sends it.
- **`Query.kind?`** adds `totals`. The tenant ETag and 304 and the admin `no-store` apply as they do to every kind.
- **The conformance cases are unchanged.** `totals` isn't in the kit, so its tests are enforcement's own.
- **Upstream:** an ungrouped-aggregate kind in svelte-gridlite-kit would replace this. That needs a kit issue, so it's your go; it's parked as a finding, not done here.
- **Tests,** in `grid_controller_test.exs`:
  - admin: the sums over live rows only, after a filter, after a global search, and with OR logic; a grid with no totals returns the count alone; introspect is unchanged;
  - tenant: the ETag and 304 on `totals`.

### 2. Frontend: a totals strip in `RegulatorGrid`

- **A new optional prop** `totals?: { label: string; column?: string; format?: (v: unknown) => string }[]`. An entry with no `column` is the count.
- **On `onStateChange`:**
  - when `filters`, `filterLogic` or `globalSearch` change (compared as JSON), debounced by about 250 ms, it fetches `totals` through `authFetch` with `encodeDescriptor` from `@shotleybuilder/gridlite-adapter-http`;
  - an older answer that arrives late is dropped (a sequence number);
  - a failure hides the strip and leaves the grid alone.
- **The strip** sits under the page header, as `<dl data-testid="totals">`: Cases 7,412 · Fines £… · Costs £…, through `formatMoney`. It stacks on a phone, and it shows "…" while a request is out.
- **Only the cases page passes `totals`.**
- **The fake server** (`fake-server.ts`) answers `totals` and records its descriptors.
- **Tests (cases page):**
  - the strip shows the server's totals;
  - `?agency=` sends the agency filter in the totals request;
  - Show all sends a totals request with no filters;
  - a stale answer doesn't overwrite a newer one.
- **The component stays in runes mode.**

## Scope

- **In:**
  - `Grid.Spec` (`totals`), `Grid.Registry` (cases' totals), `Grid.Compiler` (`totals`), `Grid.Query.kind?`, and the moduledocs of `GridController` and `Query`;
  - `grid_controller_test.exs`;
  - `$lib/grid/RegulatorGrid.svelte` and `fake-server.ts`;
  - the cases page and its test;
  - CLAUDE.md's grid paragraph, a line on `totals`.
- **Out:**
  - totals for notices, offenders and the others;
  - the kit issue upstream;
  - the dashboard's totals.
- **Image role:** both (the shared route).
- **Cross-service:** none. It's a new kind on `/api/grid/:grid/:kind`, and no existing response changes. The stack follow-up (`ROUTING_ARCHITECTURE.md` listing `/api/grid`) stands, as before.

## Pass rule

1. The conformance cases still pass in both roles, unchanged.
2. The `totals` tests pass in both roles:
   - sums over live rows only;
   - they follow filters, OR logic and global search;
   - the count alone where a grid has no totals;
   - the tenant's ETag and 304.
3. The cases page tests: the strip shows the server's figures, follows `?agency=` and Show all, and ignores a stale answer.
4. All the backend and frontend checks pass: both roles, Dialyzer, Sobelow, the hooks.
5. Your look at the strip as you filter and search, on desktop and phone. Or recorded as not checked (it waits for a deploy).

**The stop:**
- the totals can't reuse the compiler's `where_clause` without changing what the protocol kinds compile;
- the grid's `onStateChange` doesn't fire on a filter or search change;
- the time box at half.

## Todos

- Build: `Spec.totals`, cases' totals, `Compiler` `totals` kind, `Query.kind?`; tests both roles
- Build: `RegulatorGrid` totals strip (debounced, stale answers dropped); fake server `totals`
- Build: cases page passes totals; page tests
- Build: CLAUDE.md grid paragraph; moduledocs
- Verify: all checks; your look (or recorded)
- Close: changelog (end users: the totals strip is back); `/sertantai:session-close`

## Agents

`sertantai:summariser` for long output. No review agents unless you ask.

## Runs that write

- Commits by path.
- **Your go:** the push, and any kit issue.
- No DB writes, migrations or Docker.

## Time box

2.5 hours.

## Verification

- `mix test` of the grid tests in both roles.
- `npm run test:run` for the cases page, then the full checks.
- A read-only timing in dev of the totals SQL over all 7.4k cases, with a search, which should come in well under 1 s.
- A live look waits for the next deploy.
