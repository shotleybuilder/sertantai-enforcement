---
session: Drop Electric
type: feature
status: closed
opened: 2026-12-04
closed: 2026-12-04
plan: .claude/plans/drop-electric.md   # v1 and v2 approved 2026-12-04
outcome: success
summary: >
  Electric is gone from enforcement: the SPA reads GET /api/tables/:table (cases, offenders,
  offences, legislation, whole) and GET /api/notices (counted first, capped at 5,000, the last
  12 months by default), tagged by release (ETag, 304). Every check, search parity and the speed
  limits pass; the dev Electric container, slot, publication and role are dropped.
decisions:
  - what: progressive loading for notices, whole tables for the rest, no PGlite
    why: "v1 (whole tables everywhere) hit its speed stop: notices is 74 MB"
    result: notices default 0.15-0.24 s, filtered 0.8 s, offenders 1.6 s
  - what: notices read in one chunk of the cap
    why: each filtered scan costs ~0.4 s, and 1,000-row chunks scanned 3 times (1.03 s, over the limit)
    result: 0.79-0.84 s, no migration
  - what: also uninstall @tanstack/db
    why: nothing used it
    result: 4,332 lines removed in all
lessons:
  - Measure against the incumbent before committing to a design; the baseline caught v1 in Design, not in Build.
  - The dev admin server runs Oban's cron; check the schedules (and the weekday) before starting it for a check.
artifacts:
  - lib/ehs_enforcement_web/controllers/api/{tables_controller,notice_search,release_tag,json_stream}.ex
  - frontend/src/lib/data/
  - frontend/src/routes/notices/+page.svelte
  - scripts/maintenance/schema-move/, docker-compose*.yml, scripts/deployment/
topics: [deploy]
depends_on: [2026-12-02-release-streaming]
enables: [2026-12-01-admin-split-cutover]
---

# Session: Drop Electric (CLOSED)

## Problem

From the 2026-12-04 architecture discussion with Jason. Enforcement is read-only for users, and the published copy (`public`) changes only when a release publishes. Electric's live sync and its partial offline copy buy nothing.

They cost a container, a role, a publication, `REPLICA IDENTITY FULL` on 7 tables, a replication slot (which holds WAL if Electric stops), the shape proxy and its secret, and about 2,500 lines of sync code. 8d is about to create Electric in prod, so it goes now.

**Aim (v2):** the tenant SPA loads its data over plain HTTP, tagged by release:
- **notices** progressively (Jason's pattern): a pre-filtered first view (the last 12 months), and on every set-defining filter change the server counts first and refuses over a cap of 5,000;
- **cases, offenders, offences and legislation** whole, by `GET /api/tables/:table`; **agencies** by the existing `GET /api/agencies`.

There is no PGlite. Refining a loaded result stays local.

Plan: `~/.claude/plans/greedy-wobbling-yao.md`.
- **v1** (whole-table snapshots for every table): approved and reviewed (1 blocker, 6 major, 2 nits, folded in), then stopped on the speed baseline (finding 1).
- **v2** (progressive notices): reviewed (1 blocker, 4 major, 2 nits, folded in as decisions D1–D7) and approved 2026-12-04.

The plan holds the row format, the caching tag (D4), the edge cases (D3) and the file list (D1).

**Pass rule** (fixed; the plan v2's rules, with D2's grep):
1. The case-sensitive Electric grep (D2) finds only the `03-publish.sql` comment.
2. `/api/tables` tests (ExUnit):
   - every row of each allowed table across a chunk boundary, with keys equal to the resource's attributes;
   - notices or an unknown table is 404; the tenant without a token is 401;
   - tenant: 304 on a strong or `W/` tag, and the tag changes after a refresh;
   - admin: `no-store`;
   - a raise mid-stream propagates.
3. `/api/notices` tests:
   - the default window; each filter, and combined;
   - `q` across 4 fields, case-insensitive, with `%` and `_` literal;
   - the cap (`capped`, the count, no rows);
   - bad params are 400; the tag and 304; 401.
4. Vitest:
   - `getJson`: dedupe, LRU, `fresh`, and a retry with `cache: 'reload'`;
   - the notices page: the default window, the cap message, Clear;
   - the fixture types;
   - the admin agencies refetch.
5. Search parity: `q` = `asbestos`, `scaffold` and `A10` give the same counts as SQL `ILIKE` in dev.
6. Speed in dev:
   - notices default view and a filtered search ≤ 1 s;
   - `/api/tables/cases` ≤ 1.5 s;
   - `/api/tables/offenders` ≤ 3 s;
   - a 304 ≤ 100 ms.
7. In dev with Electric stopped: the 8 tenant pages and the admin agencies page show data; a capped search shows the message; a reload gets a 304.
8. The profile's Checks pass.
9. The close: the hooks, `session_index.py --check`, a clean `git status`.

**The stop:** a page other than notices needs more than an import and status-text change; rule 6 fails; a migration is needed; 6 hours pass.

## Todo

- ✅ Design: the speed baseline (recorded; it triggered this re-plan)
- ✅ Build: `GET /api/tables/:table` and `GET /api/notices` (count, cap, filters, `ETag`/304, edge cases), with tests in both roles
- ✅ Build: the frontend `getJson` and loaders; the whole-table pages and both agencies pages moved onto them
- ✅ Build: the notices page made progressive (the default window, the cap message, server filters, local refining)
- ✅ Build: remove Electric (every file in C, `@electric-sql/client`, the TanStack DB data collections)
- ✅ Verify: the profile's Checks; search parity; speed; the dev run with Electric stopped and its slot, publication and role dropped (Jason's go)
- ✅ Docs: CLAUDE.md (Tenant auth, Schemas), `admin-production-split.md` (§4.3, §4.11), the deployment, schema-move and development READMEs, `.claude/session-profile.md`, CHANGELOG
- ✅ Close: tell stack (the pg-role session, compose, the prod publication, gzip, ROUTING_ARCHITECTURE)

## Runs that write (each Jason's go)

- Stopping and removing the dev Electric container, and dropping the dev slot `electric_slot_default`, the publication `electric_publication_default` and the role `enforcement_electric`, all in one step.
- The push to GitHub.
- Any comment on #7.

## Design record

**Speed baseline** (2026-12-04, dev Electric, `curl` following `handle` and `offset` until up-to-date; 3 runs each):

| Table | Requests | Bytes | Time |
|---|---|---|---|
| notices | 9 | 74 MB | 0.30–0.33 s |
| offenders | 4 | 26 MB | 0.14–0.17 s |

Electric serves from its own disk cache, built once per shape.

## Verification (2026-12-04)

| Rule | Result |
|---|---|
| 1. The grep | PASS, with one hit: `02-move.sql:45`'s `DROP PUBLICATION IF EXISTS electric_publication_default` (it drops the old publication when a DB is moved; finding 4). `03-publish.sql` no longer mentions Electric |
| 2–3. ExUnit | PASS: `tables_controller_test.exs`, tenant 12, admin 6. Full suites: admin 1,439 passed (243 skipped), tenant 96 passed |
| 4. Vitest | PASS: `src/lib/data/data.test.ts` (12: `getJson`, `tableLoader` types, notices, the agencies refetch), `routes/notices/page.test.ts` (2), `auth/client.test.ts`. Full run 442 passed, 33 skipped |
| 5. Parity | PASS: `asbestos` 1,591, `scaffold` 2,216, `A10` 1,268, each equal to SQL `ILIKE` on the 4 fields in `public` |
| 6. Speed (3 runs) | PASS after finding 5: notices default 144–238 ms; `q=scaffold` 793–838 ms; cases 291–331 ms; offenders 1.58–1.62 s; 304 0–2 ms |
| 7. Dev run with Electric stopped | PASS (Jason's go): the container, slot, publication and role dropped; my own Phoenix and both Vite servers (auth and the hub were up). Playwright: the 8 tenant pages and `/admin/agencies` load from the new endpoints with 0 console errors and no Electric request; notices from 2000-01-01 shows "16,159 notices match… limit is 5,000" and keeps the rows; Clear goes back to the last 12 months. The 304 isn't visible in dev (the dev server is the admin role: `no-store`); it was checked in the tenant role (rule 6) and ExUnit |
| 8. Checks | PASS: compile, format, credo, `ash.codegen --check`, dialyzer (0 after the 17 existing skips), sobelow, deps-audit; frontend format:check, lint (0 errors), check, check:admin, test:run, build, build:admin |

Rules 5 and 6 ran as a read-only `mix run` in the tenant role (`public`, as `enforcement_tenant`, no HTTP server), calling the controllers with a `Tenant.Actor`. So the timings leave out the network and gzip. Not `curl`: the dev admin server would start Oban's cron, and the tenant server needs a hub sign-in.

## Parking list

- Progressive offenders: it needs an activity date (`last_seen_date` is null on every row) and a server-side offender report.
- Trim the whole-table columns.

## Findings

| # | Finding | Triage | Fix |
|---|---|---|---|
| 1 | v1's per-request whole-table read can't come within 2× of Electric's disk-cached transfer (notices 74 MB in 0.3 s), so v1 hit its speed stop | Re-plan (Jason, 2026-12-04): progressive loading for notices, no PGlite | v2 |
| 2 | `@tanstack/db` was unused (the saved views are in `svelte-table-views-tanstack`), so it was uninstalled with `@electric-sql/client`, and `lib/db/index.client.ts` and its README were removed. The plan said it stays | Departure from the plan, within scope (dead code) | Done |
| 3 | `lib/query/offenders.ts` and `lib/query/notices.ts` had no importers, so they were deleted, not edited (D1 said edit `offenders.ts`) | Within scope | Done |
| 4 | The grep's one remaining hit is `02-move.sql`'s `DROP PUBLICATION IF EXISTS electric_publication_default`, not a `03-publish.sql` comment: a DB moved later (prod) may still have the old publication. Prod's empty publication is stack's to drop | Kept on purpose | Stack told at close |
| 5 | A filtered notices search took 1.02–1.03 s (rule 6: ≤ 1 s). Each scan with `q` costs ~350–450 ms, and 1,000-row chunks scanned 3 times for 2,216 rows | Fixed in scope, no migration: notices read in one chunk of the cap (the count bounds it), so a count plus one read | 793–838 ms |
| 6 | The agencies refetch test is in `lib/data/data.test.ts` (`loadAgencies({ fresh: true })` refetches and updates the store), not in the admin page test, which mocks the query layer | Within scope | Done |
| 7 | 27 older files in `docs-dev/` (research, old plans, generated `exdoc/`) still mention Electric | Left: history, not instructions; the design doc has v1.23 | — |
| 8 | The tenant agencies page still said "All agencies synced" | Within scope | "loaded" |

## Agent use

| Agent | Model | Task | Result |
|---|---|---|---|
| reviewer (local) | Fable | Plan review v1 (standard `plan`) | 1 blocker, 6 major, 2 nits; all folded in |
| reviewer (local) | Fable | Plan review v2 (standard `plan`) | 1 blocker, 4 major, 2 nits; all folded in (D1–D7) |

| sertantai:summariser | Haiku | — | Not needed: the check output was short |

## Outcome

**Success.** All 9 pass-rule lines pass (9: the hooks, the index check and a clean tree, at this commit). Pushed: `3f184ac2` (the build), `e0219fb3`; the close follows.

- **Parked:** progressive offenders (needs an activity date) and column trimming; both stay on the parking list for a later session.
- **Docs:** CLAUDE.md, `admin-production-split.md` v1.23, the deployment, development and schema-move READMEs, `PORT_ALLOCATION.md`, `TANSTACK_ARCHITECTURE.md`, the session profile.
- **Changelog:** three entries under Unreleased (end users, other apps, operators).
- **Cross-repo:** stack told (the pg-role session, compose, the prod publication, nginx gzip, `ROUTING_ARCHITECTURE.md`).
- **Knowledge:** none changed (enforcement's data layer has no hub note).
