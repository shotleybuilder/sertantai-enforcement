# Data and TanStack in the SPA

Since 2026-12-04 (the HTTP-loads session in `.claude/sessions/`), the SPA reads everything over plain HTTP from enforcement's API. There is no sync service and no browser database.

## The data layer (`$lib/data/`)

| Module                    | Reads                    | Notes                                                                                                                                        |
| ------------------------- | ------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------- |
| `http.ts`                 | any `/api/…` JSON        | `getJson`: the session cookie (`authFetch`), shared in-flight requests, the last 10 answers kept in memory, one retry with `cache: 'reload'` |
| `tables.ts`, `loaders.ts` | `GET /api/tables/:table` | cases, offenders, offences and legislation, loaded whole into Svelte stores                                                                  |
| `notices.ts`              | `GET /api/notices`       | progressive: the last 12 months first; every search is the server's, counted and capped at 5,000                                             |
| `agencies.ts`             | `GET /api/agencies`      | into `agenciesStore`                                                                                                                         |

The API tags each answer with the release it was read from (`ETag`), so the browser's HTTP cache keeps it until the next publish and a revisit costs a 304.

## The rule

Loaded rows are a cache of one answer. Sorting and refining them is local (TanStack Table); a filter that defines the set (dates, agency, type, search text) goes to the server.

## TanStack

- **TanStack Table** (`@tanstack/svelte-table`, `svelte-table-kit`, `svelte-table-views-tanstack`): the tables, their filters, sorting, paging and saved views.
- **TanStack Query** (`@tanstack/svelte-query`): the admin pages' reads and writes, and the cases and agencies queries.
