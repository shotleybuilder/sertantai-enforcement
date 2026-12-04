---
session: Drop Electric
type: feature
status: active
opened: 2026-12-04
plan: ~/.claude/plans/greedy-wobbling-yao.md   # v1 approved 2026-12-04; v2 (re-plan) approved 2026-12-04
topics: [deploy]
depends_on: [2026-12-02-release-streaming]
enables: [2026-12-01-admin-split-cutover]
---

# Session: Drop Electric (ACTIVE)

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
- ⬜ Build: `GET /api/tables/:table` and `GET /api/notices` (count, cap, filters, `ETag`/304, edge cases), with tests in both roles
- ⬜ Build: the frontend `getJson` and loaders; the whole-table pages and both agencies pages moved onto them
- ⬜ Build: the notices page made progressive (the default window, the cap message, server filters, local refining)
- ⬜ Build: remove Electric (every file in C, `@electric-sql/client`, the TanStack DB data collections)
- ⬜ Verify: the profile's Checks; search parity; speed; the dev run with Electric stopped and its slot, publication and role dropped (Jason's go)
- ⬜ Docs: CLAUDE.md (Tenant auth, Schemas), `admin-production-split.md` (§4.3, §4.11), the deployment, schema-move and development READMEs, `.claude/session-profile.md`, CHANGELOG
- ⬜ Close: tell stack (the pg-role session, compose, the prod publication, gzip, ROUTING_ARCHITECTURE)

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

## Parking list

- Progressive offenders: it needs an activity date (`last_seen_date` is null on every row) and a server-side offender report.
- Trim the whole-table columns.

## Findings

| # | Finding | Triage | Fix |
|---|---|---|---|
| 1 | v1's per-request whole-table read can't come within 2× of Electric's disk-cached transfer (notices 74 MB in 0.3 s), so v1 hit its speed stop | Re-plan (Jason, 2026-12-04): progressive loading for notices, no PGlite | v2 |

## Agent use

| Agent | Model | Task | Result |
|---|---|---|---|
| reviewer (local) | Fable | Plan review v1 (standard `plan`) | 1 blocker, 6 major, 2 nits; all folded in |
| reviewer (local) | Fable | Plan review v2 (standard `plan`) | 1 blocker, 4 major, 2 nits; all folded in (D1–D7) |
