# Plan: Drop Electric — progressive loading for notices, whole tables for the rest

**Type:** `feature` · **Slug:** `2026-12-04-drop-electric` · **Issue:** none (from the 2026-12-04 architecture thread; touches #7 and 8d)
**Aim:** the tenant SPA loads its data over plain HTTP, cached by release:
- **notices** progressively: a pre-filtered first view, with a count check and a cap on every filter change;
- the **other tables** whole.

Electric leaves enforcement entirely before 8d sets it up in prod. No PGlite.

**Version:** none. The repo has no `.claude/versions/` (brief #43). This is an addition, ahead of 8d.
**Open briefs:** #42 and #43; not taken. **GlitchTip:** no enforcement project.

**Read the "v2 decisions" section at the end first:** it overrides the body where they differ.

**Re-plan (2026-12-04, v2).** v1 (whole-table snapshots for every table) was approved and reviewed, then hit its speed stop in Design:
- Electric serves notices (74 MB) in 0.3 s from its own disk cache;
- a per-request read of the whole table can't come within 2× of that.

Jason chose progressive loading without PGlite. v1's review triage (row format, caching tag, removal list, edge cases) carries over below. This v2 goes back to the reviewer.

## Context

- **Why drop Electric.** Users only read, and the published copy (`public`) changes only when a release publishes. Electric's live sync buys nothing here. It costs:
  - a container, a role, a publication, `REPLICA IDENTITY FULL` on 7 tables;
  - a replication slot, which holds WAL if Electric stops;
  - the shape proxy and its secret;
  - about 2,500 lines in `frontend/src/lib/electric/`.
- **Timing.** 8d is about to create Electric in prod: stack's `2026-12-04-enforcement-pg-role` and our `03-publish.sql`.
- **The pattern (Jason, 2026-12-04):**
  - The first view is pre-filtered.
  - A filter that defines the set goes to the server, which counts first and refuses over a cap, so no one can ask for everything.
  - Refining a loaded result (sorting, the table's own column filters) stays local.
  - The local store is a cache, never the source of truth: a set-defining filter is never answered from local data.
- **Sizes and the default view** (dev `public`, 2026-12-04):

  | Table | Rows | Raw JSON | Loaded as |
  |---|---|---|---|
  | notices | 48,045 (2,265 in the last 12 months) | 68 MB | **progressive** (default: notice date in the last 12 months) |
  | offenders | 33,057 | 21 MB | whole (see below) |
  | cases | 7,185 | 5.3 MB | whole |
  | legislation | 2,452 | 1.4 MB | whole |
  | offences | 956 | 0.4 MB | whole |
  | agencies | ~15 | tiny | whole |

- **Why offenders loads whole** (a decision, open to Jason):
  - It has no activity date to pre-filter on (`last_seen_date` is null on all 33,057 rows).
  - Its page is driven by the generic table-views filters (`svelte-table-views`: saved views and column filters over every column), and `reports/offenders` computes industry stats, top offenders and the repeat rate over every offender.
  - Making it progressive would need a server-side report and set-defining filters it doesn't have, so it's **parked** as a follow-up (finding) once offenders gets an activity date.
- **Archived rows:** there are 0 in any published table (Publish purges them), so the Ash read (which hides them) and Electric's shapes give the same rows.

### Row format (measured 2026-12-04) — decided, carried from v1

The endpoints send Ash's standard JSON, and the loader converts nothing:

| Postgres type | Pages get today (Electric client) | From the endpoints | Effect |
|---|---|---|---|
| `uuid`, `text`, `citext`, `varchar`, `date` | string | the same | none |
| `bool` | boolean | boolean | none |
| `numeric` | string | string (Decimal) | none |
| `_text` | array | array | none |
| `int8` | BigInt | number | matches `schema.ts`; no page handles BigInt |
| `timestamp` | `"2026-11-30 19:08:26.011324"` | `"2026-11-30T19:08:26.011324Z"` | `new Date()` reads it as UTC, which is correct |

### Caching — decided, carried from v1

- **The tenant image:**
  - The `ETag` is `"<v>"`, where `v` is the newest `updated_at` of the published `metrics` rows, in microseconds. Publish runs `Apply.refresh_metrics!()` (`releases/publish.ex:74`). The URL, including the notice filters, is the cache key, so each filter has its own entry.
  - Every response carries `Cache-Control: private, no-cache` and `Vary: cookie, authorization`.
  - `If-None-Match` uses weak comparison (`W/` stripped), so nginx gzip still gets a 304. The 304 is sent before any read.
- **The admin image:** `Cache-Control: no-store`, no `ETag` (`workbench` changes with every scrape).

## Approach

### A. Backend (both images, `@read_pipeline`; they replace `/api/electric`)

**1. `GET /api/tables/:table`**, the whole table, for `cases offenders offences legislation agencies` (not notices):
- `TablesController`, with an allow-list mapped to the Ash resources; anything else, notices included, is 404.
- The body is a JSON array streamed with `send_chunked` from `Releases.Chunks.stream/3` (keyset on `id`, 1,000 a chunk, the image's read action and actor). Each row is every attribute (`Ash.Resource.Info.attributes/1`) encoded with Jason.
- **Failures:**
  - a raise mid-stream is caught and logged, and the body ends without `]`, so the loader sees invalid JSON;
  - `v` is read again after the last chunk, and if a publish happened during the stream, the body ends the same way.

**2. `GET /api/notices`**, the progressive endpoint, `NoticesController.index`, next to the existing `:show`.

- **Params, all validated** (a bad value is 400):

  | Param | Rule |
  |---|---|
  | `from`, `to` | ISO dates on `notice_date`, `from` ≤ `to`. **Both default to the last 12 months** when no other filter is given |
  | `agency` | a uuid |
  | `type` | `offence_action_type`, ≤ 100 chars |
  | `q` | ≤ 200 chars, trimmed |

- **`q` matches** `regulator_id`, `notice_body` or `offence_breaches`, case-insensitive, with Ash's `ilike/2` and `%` and `_` escaped. These are the same fields as today's `ILIKE` (`sync-notices.ts:91-96`), and `notices_notice_body_gin_trgm` and `notices_regulator_id_gin_trgm` index them.
- **Built with `Ash.Query.filter`** and pinned values, so there's no SQL text.
- **The cap is 5,000 rows,** `@cap`. One request, two steps:
  1. `Ash.count` with the same filter.
  2. If the count is ≤ the cap, the rows are read in chunks, by keyset on `id` with the filter, and streamed.

  The body is `{"count": n, "capped": false, "rows": [...]}`. Over the cap it is `{"count": n, "capped": true, "rows": []}`, with no rows read. A request with no filter at all gets the default window, so there's no "everything" request.
- **Sort:** `notice_date` desc in the client. The server's order is `id`, for the keyset.
- **Caching and failures** are the same as endpoint 1, under the tag rules above.

### B. Frontend

**1. `$lib/data/http.ts`:** `getJson<T>(path, { fresh? })` uses `authFetch(apiUrl(path))`. It dedupes in-flight requests, keeps an in-memory LRU of 10 responses keyed by URL (`fresh` skips it), and retries once on a network or JSON parse error. Between visits it relies on the HTTP cache and the `ETag`.

**2. Whole tables:** `loadTable(table)` in `$lib/data/tables.ts`. `load-*.ts` modules replace `sync-cases`, `sync-offenders`, `sync-offences`, `sync-legislation` and `sync-agencies`, and fill the same stores (`$lib/stores/cases`, `cachedOffenders`, `cachedOffences`, `cachedLegislation`, `cachedAgencies` and `agenciesStore`), each with a loading or error state.
- Their pages change imports and status text only: no "Offline-capable", no "syncing historical".
- `searchOffenders` goes. The offenders page already filters locally through its table views over the whole set, so search parity holds without it.

**3. Notices, progressive** (`$lib/data/notices.ts` plus `routes/notices/+page.svelte`):
- `searchNotices(params)` calls `/api/notices`, using the page's existing params (`searchTerm`, `agencyId`, `noticeType`, `dateFrom` and `dateTo`), and sets the current result.
- The page opens on the default window, with "Showing N notices from the last 12 months".
- **Applying filters** (the existing search button, `handleSearch`) sends them to the server.
  - A capped answer shows "N notices match; narrow the filters (the limit is 5,000)" and keeps the previous result on screen.
  - **Clear** goes back to the default window.
- The page's existing client-side filtering (`filteredData`) stays, and only refines the loaded result. The agency, type and date controls stop filtering locally, because they define the set; the free-text box refines locally as you type, and goes to the server when you press search.
- This is a real rewrite of the page's data flow (planned, not a stop).

**4. Agencies (tenant and admin):**
- `fetchAllAgencies` (`$lib/query/agencies.ts`) uses `loadTable('agencies', { fresh: true })`.
- The admin mutations already invalidate `agenciesKeys.all`, which now refetches; their "ElectricSQL will sync" comments go.
- The admin agencies page drops `startSync` and `checkElectricHealth`.
- `routes-admin/admin/agencies/page.test.ts` gets a test that a delete refetches the list.

**5. Removed:**
- `src/lib/electric/` and `@electric-sql/client`;
- `$lib/query/notices.ts` (it read the old store; it's replaced by `$lib/data/notices.ts`);
- the TanStack DB collections for cases, agencies and offenders, if a grep shows nothing reads them;
- the Electric notes in `src/lib/db/schema.ts`, `src/lib/db/README.md` and `src/lib/TANSTACK_ARCHITECTURE.md`.

The saved-views collection and `@tanstack/db` stay (#7 is out). The admin notice and offender edit pages use their own queries and are unaffected.

### C. Remove Electric from the repo (unchanged from v1)

- **Backend:**
  - delete `electric_proxy_controller.ex`, its route and its tests;
  - `test/support/role_routes.ex:20`: the new routes `/api/tables/:table` and `/api/notices`;
  - `endpoint.ex:83-86`: the `electric-*` CORS expose headers go;
  - `config/{runtime,dev,test}.exs`: `:electric_url`, `:electric_secret` and `runtime.exs`'s raise go.
- **Compose and dev:** the `electric` service goes from both compose files; `sert-enf-start:66` and `sert-enf-restart:179` run `up -d postgres redis`; `scripts/development/README.md`.
- **Deploy:**
  - `deploy-prod.local.sh`: `--electric-restart` and the Electric health check go;
  - `deploy-prod.conf`: the Electric container goes from `PROD_DEP_CTRS` and `PROD_SHOW_HEALTH`;
  - `deploy-dev.sh:14,116,123`, `test-container.sh` and `build-frontend.sh`: the Electric mentions go.
- **Schema move:**
  - `01-roles.sql`: admin and tenant roles only;
  - `02-move.sql:35`: the electric grant goes (with the comments at lines 3 and 45);
  - `03-publish.sql`: tenant grants only, with a comment that prod's empty `electric_publication_default` is stack's;
  - the README.
- **The dev DB** (Jason's go, one step): stop and remove the dev Electric container; drop the slot `electric_slot_default`, the publication `electric_publication_default` and the role `enforcement_electric`. `REPLICA IDENTITY` is out.

## Scope

**In:**
- the files in A to C;
- the pages `cases`, `notices`, `offenders`, `offences`, `legislation`, `legislation/[id]`, `agencies`, `reports/offenders` and `routes-admin/admin/agencies`;
- `package.json`, the tests and the docs.

**Out:**
- schema and migrations;
- progressive offenders (parked);
- column trimming;
- PGlite;
- #7;
- the admin scrape-sessions and edit pages;
- stack's repo (messages only).

**Image roles:** both.

**Cross-service** (messages to stack):
- the pg-role session drops `enforcement_electric`;
- the Electric container goes from the prod and dev stack compose;
- prod's empty publication is dropped;
- nginx gzips `application/json` on enforcement's `/api`;
- `ROUTING_ARCHITECTURE.md` loses `/api/electric` and gains `/api/tables/:table` and `/api/notices`.

There is no auth or hub impact.

## Pass rule (fixed)

1. **Electric is gone.**
   `grep -rniE "electric-sql|electricsql|electric_|/electric|ELECTRIC|electric\b" lib config test frontend/src frontend/package.json scripts docker-compose.yml docker-compose.dev.yml`
   finds only:
   - the comment in `03-publish.sql`;
   - "Electrical" or "Electricity" in `scraping/agencies/opss.ex`, `legislation/{models,lookup_table}.ex`, `frontend/src/lib/seo.test.ts` and `frontend/src/lib/types/scraping.ts`.
2. **`/api/tables` tests (ExUnit):**
   - each allowed table returns all its rows across a chunk boundary (size 2), with keys equal to the resource's attributes;
   - `notices` and an unknown table are 404;
   - the tenant image without a token is 401;
   - tenant: 304 for a strong or `W/` tag, and the tag changes after `refresh_metrics`;
   - admin: `no-store`, no tag, and it reads `workbench`;
   - a raise mid-stream leaves the body without `]`.
3. **`/api/notices` tests (ExUnit):**
   - with no params, the default window: a notice dated 13 months ago is excluded, and one from last month is included;
   - each filter on its own, and combined;
   - `q` is case-insensitive across the three fields, and `%` and `_` in `q` are literal;
   - the cap: with `@cap` set to 2 in the test, 3 matches give `capped: true`, `rows: []` and the count, and 2 matches give the rows;
   - bad params (a bad date, `from > to`, a non-uuid agency, an over-long `q`) are 400;
   - the tag and 304 rules as in 2;
   - the tenant image without a token is 401.
4. **Vitest:**
   - `getJson`: in-flight dedupe, the LRU, `fresh`, and a truncated body retried once and then an error;
   - the notices page: the default window on mount; a capped answer shows the message and keeps the previous rows; Clear returns to the default;
   - fixture rows give `schema.ts`'s types;
   - the admin agencies delete refetches.
5. **Search parity (read-only dev check):** `/api/notices?q=` with `asbestos`, `scaffold` and `A10` (with a date range wide enough to stay under the cap, or the cap's count) gives the same counts as SQL `ILIKE` on the same three fields in `public`.
6. **Speed (dev, `curl`, 3 runs, recorded):**
   - `/api/notices` default view ≤ 1 s;
   - a filtered search ≤ 1 s;
   - `/api/tables/cases` ≤ 1.5 s;
   - `/api/tables/offenders` ≤ 3 s;
   - a 304 ≤ 100 ms.

   (v1's 2× of Electric's disk-cached transfer doesn't apply: notices no longer transfers whole.)
7. **In dev, with Electric stopped:** the 8 tenant pages and the admin agencies page show their data; a capped notices search shows the message; a reload gets a 304. Checked with Playwright if Jason says the dev servers are running; otherwise Jason checks by hand.
8. **The profile's Checks pass:** both roles' tests, compile, format, credo, `ash.codegen --check`, dialyzer, sobelow, deps-audit; and frontend `format:check`, `lint`, `check`, `check:admin`, `test:run`, `build`, `build:admin`.
9. **The close:** the hooks pass, `session_index.py --check` is clean, and `git status` is clean.

**The stop.** Back to Jason if:
- a page other than notices needs more than an import and status-text change;
- rule 6 fails;
- a migration is needed (for example an index the `q` filter turns out to need);
- 6 hours pass.

## Todos (feature phases)

- ✅ Design: the speed baseline (recorded; it triggered this re-plan)
- ⬜ Build: `GET /api/tables/:table` and `GET /api/notices` (count, cap, filters, `ETag`/304, edge cases), with tests in both roles
- ⬜ Build: the frontend `getJson` and loaders; the whole-table pages and both agencies pages moved onto them
- ⬜ Build: the notices page made progressive (the default window, the cap message, server filters, local refining)
- ⬜ Build: remove Electric (every file in C, `@electric-sql/client`, the TanStack DB data collections)
- ⬜ Verify: the profile's Checks; search parity; speed; the dev run with Electric stopped and its slot, publication and role dropped (Jason's go)
- ⬜ Docs: CLAUDE.md (Tenant auth, Schemas), `admin-production-split.md` (§4.3, §4.11), the deployment, schema-move and development READMEs, `.claude/session-profile.md`, CHANGELOG
- ⬜ Close: tell stack (the pg-role session, compose, the prod publication, gzip, ROUTING_ARCHITECTURE)

## Review triage

**v1 (reviewer, 2026-12-04):** 1 blocker, 6 major, 2 nits, all fixed in v1 (row format, admin tag, removal list, grep pattern, admin agencies refresh, edge cases, measurable checks, the dev DB writes, the line count). They carry into v2.

**v2 (reviewer, 2026-12-04):** 1 blocker, 4 major, 2 nits. All are fixed in the **v2 decisions** section below, which overrides anything above it.

| # | Finding | Severity | Triage |
|---|---|---|---|
| 1 | Deleting `lib/electric/` breaks unnamed files; the grep matches unlisted files | Blocker | **Fixed:** D1 (every file named) and D2 (a case-sensitive grep) |
| 2 | A truncated body may be cached under a valid ETag | Major | **Fixed:** D3 (abort the connection; the retry uses `cache: 'reload'`) |
| 3 | The ETag source is underspecified | Major | **Fixed:** D4 |
| 4 | The notices page's names and behaviour don't match the file | Major | **Fixed:** D5 |
| 5 | The existing `GET /api/agencies` isn't addressed | Major | **Fixed:** D6 (reuse it; agencies leaves `/api/tables`) |
| 6 | The default-window cases aren't stated | Nit | **Fixed:** D7 |
| 7 | Electric mentions outside the grep's paths | Nit | **Fixed:** D1 |

## v2 decisions (these override the sections above)

**D1. Every Electric file, by what happens to it** (in scope):
- **Deleted:** `src/lib/electric/`.
- **Edited to drop the import or the mock:**
  - `routes-admin/admin/scrape-sessions/page.test.ts` (the `$lib/electric/sync` mock; the page itself is unchanged);
  - `lib/auth/client.test.ts` (its shape-proxy test becomes a test that `getJson` sends `authFetch`'s credentials to `/api/tables/cases`);
  - `lib/query/offenders.ts` (reads `cachedOffenders` from `$lib/data/load-offenders`).
- **Comment or wording only:**
  - `lib/admin/query/scrapeSessions.ts`, `lib/admin/stores/scrapeSessions.ts`;
  - `lib/stores/{cases,agencies}.ts`, `lib/query/cases.ts`, `lib/reports/{aggregations,offender-analytics}.ts`;
  - `lib/auth/client.ts:14`, `routes-admin/admin/scrape/+page.svelte:948`;
  - `test/support/role_routes.ex:121`;
  - `frontend/.env.example:4-5`, `docs-dev/PORT_ALLOCATION.md`.
- **Regenerated:** `frontend/package-lock.json`, by `npm uninstall @electric-sql/client`.

**D2. Pass rule 1, replaced.** The grep is case-sensitive, so "Electrical" or "ELECTRICAL" don't match:

`grep -rnE "electric-sql|ElectricSQL|Electric\b|electric\b|electric_|/electric|ELECTRIC_" lib config test frontend/src frontend/package.json frontend/.env.example scripts docker-compose.yml docker-compose.dev.yml docs-dev/PORT_ALLOCATION.md --exclude-dir=fixtures`

It finds only the comment in `03-publish.sql`. `test/fixtures/` is excluded because it's regulator data, not code.

**D3. A failure mid-stream aborts the response.**
- After logging, the stream re-raises. The chunked response is never terminated and the connection drops, so the browser gets a network error and stores nothing.
- The "`v` changed during the stream" case raises the same way.
- `getJson`'s one retry uses `fetch(…, { cache: 'reload' })`, so it can never be served a cached copy.
- **Tests:** ExUnit asserts a raise in a chunk propagates (with no body ending); Vitest asserts the retry passes `cache: 'reload'`.

**D4. The tag's source** is `EhsEnforcementWeb.Api.ReleaseTag.current(actor)`:
- `Ash.read_one` of `Enforcement.Metrics`, action `:read`, the request's actor, sorted by `updated_at` desc, limit 1;
- the tag is `"r<µs>"`. With no metrics rows (no publish yet, or a test that doesn't refresh), it's `"r0"`;
- **tests:** `r0` with no rows, and a new tag after `refresh_metrics`.

**D5. The notices page** (`routes/notices/+page.svelte`):
- `handleSearchInput` keeps its 500 ms debounce, which calls the server (`searchNotices`, each request counted and capped).
- `triggerSearch` with no filters loads the default window, instead of doing nothing.
- `clearFilters` resets the filters and loads the default window.
- The agency, type and date controls call `triggerSearch` on change.
- The server's `q` matches **four** fields, `regulator_id`, `regulator_ref_number`, `notice_body` and `offence_breaches`, the same as the local `filteredData` (`:170-175`).
- `filteredData` stays as the local refine only.

**D6. Agencies use the existing `GET /api/agencies`** (`router.ex:100`, both images, already in `role_routes.ex:14`):
- `fetchAllAgencies` reads its `data`. If a field the store uses is missing from its 7, the field is added to the response, which is additive and doesn't break anything.
- `/api/tables` allows only `cases offenders offences legislation`, and its tests drop agencies.

**D7. The default window:**
- It applies only when none of `from`, `to`, `agency`, `type` or `q` is given. It is `notice_date >= today − 365 days`, inclusive, where today is the UTC date, with no upper bound.
- With only `from`, there is no upper bound; with only `to`, there is no lower bound.
- The cap applies either way. **Tests:** a lone `from`, and a lone `to` over the cap.

## Agents

- the local `reviewer` (Fable, standard `plan`) on v1 (done) and v2, at Jason's request;
- `sertantai:summariser` for long check output.

## Runs that write (each Jason's go)

- stopping and removing the dev Electric container, and dropping the dev slot, publication and role (dev DB writes);
- the push;
- any comment on #7.

There's no migration and no prod. Peer messages to stack are routine.

## Time box

6 hours of session time, from 2026-12-04.
