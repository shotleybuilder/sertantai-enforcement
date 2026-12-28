# Data, grids and TanStack in the SPA

Since 2026-12-04 (the HTTP-loads session in `.claude/sessions/`), the SPA reads everything over plain HTTP from enforcement's API. There is no sync service and no browser database.

## The data layer (`$lib/data/`)

| Module                    | Reads                    | Notes                                                                                                                                        |
| ------------------------- | ------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------- |
| `http.ts`                 | any `/api/…` JSON        | `getJson`: the session cookie (`authFetch`), shared in-flight requests, the last 10 answers kept in memory, one retry with `cache: 'reload'` |
| `tables.ts`, `loaders.ts` | `GET /api/tables/:table` | cases, offenders, offences and legislation, loaded whole into Svelte stores                                                                  |
| `notices.ts`              | `GET /api/notices`       | progressive: the last 12 months first; every search is the server's, counted and capped at 5,000                                             |
| `agencies.ts`             | `GET /api/agencies`      | into `agenciesStore`                                                                                                                         |

The list pages don't load tables: since 2026-12-28 (the gridlite sessions in `.claude/sessions/`) cases, notices, offenders, offences and legislation are GridLite grids (`$lib/grid/`). They are served page by page over the kit's HTTP protocol by `GET /api/grid/:grid/:kind`, and the backend's `Grid.Registry` decides each grid's columns. `RegulatorGrid.svelte` is the shared page; `/api/tables` stays for the reports and the legislation detail page.

The API tags each answer with the release it was read from (`ETag`), so the browser's HTTP cache keeps it until the next publish and a revisit costs a 304.

## The rule

Loaded rows are a cache of one answer. A filter that defines the set (dates, agency, type, search text) goes to the server; on the grids, every filter, sort, group and page does.

## TanStack

- **GridLite** (`@shotleybuilder/svelte-gridlite-kit`, `gridlite-adapter-http`, `svelte-gridlite-views`) replaced the TanStack Table kits (removed 2026-12-28) for the list pages and their saved views.
- **TanStack Query** (`@tanstack/svelte-query`): the admin pages' reads and writes, and the cases and agencies queries.
