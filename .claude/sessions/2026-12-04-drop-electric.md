---
session: Drop Electric
type: feature
status: active
opened: 2026-12-04
plan: ~/.claude/plans/greedy-wobbling-yao.md   # approved 2026-12-04
topics: [deploy]
depends_on: [2026-12-02-release-streaming]
enables: [2026-12-01-admin-split-cutover]
---

# Session: Drop Electric (ACTIVE)

## Problem

From the 2026-12-04 architecture discussion with Jason. Enforcement is read-only for users, and the published copy (`public`) changes only when a release publishes. Electric's live sync and its partial offline copy (`localStorage` for cases only) buy nothing.

They cost a container, a role, a publication, `REPLICA IDENTITY FULL` on 7 tables, a replication slot (which holds WAL if Electric stops), the shape proxy and its secret, and about 2,500 lines of sync code. The fast filtering is TanStack Table over in-memory arrays, and it doesn't need Electric.

8d is about to create Electric in prod (stack's `2026-12-04-enforcement-pg-role`; our `03-publish.sql`), so it goes now.

**Aim:** the tenant SPA loads each published table with one cached HTTP request (`GET /api/tables/:table`, tagged by release), and Electric leaves enforcement entirely before 8d.

Plan: `~/.claude/plans/greedy-wobbling-yao.md`, approved 2026-12-04, after a review by the local `reviewer` (1 blocker, 6 major, 2 nits, all folded in). It holds the decided row format, the caching tag and the edge cases.

**Pass rule** (fixed, from the plan):
1. The Electric grep (the exact pattern in the plan) finds only the `03-publish.sql` comment and the "Electrical" or "Electricity" words in `opss.ex`, `legislation/{models,lookup_table}.ex`, `seo.test.ts` and `types/scraping.ts`.
2. Endpoint tests (ExUnit):
   - every row of each table, across a chunk boundary, with keys equal to the resource's attributes;
   - an unknown table is 404; the tenant without a token is 401;
   - tenant: 304 for a strong or `W/` tag, and the tag changes after `refresh_metrics`;
   - admin: `no-store`, no tag, reads `workbench`;
   - a raise mid-stream leaves the body without `]`.
3. Loader tests (Vitest): the fixture rows give `schema.ts`'s types; a truncated body is retried once, then gives an error state; the admin agencies delete refetches the list.
4. Search parity: unit tests, plus the dev counts for notices `asbestos`, `scaffold`, `A10` and offenders `ltd`, `construction`, `RH3`, equal to SQL `ILIKE`.
5. Speed: `/api/tables/notices` and `/api/tables/offenders` take at most 2× today's full Electric transfer (the baseline is recorded in Design).
6. In dev with Electric stopped: the 8 tenant pages and the admin agencies page show their data, and a reload gets a 304.
7. The profile's Checks pass.
8. The close: the hooks, `session_index.py --check`, and a clean `git status`.

**The stop:** a page needs more than an import and status-text change; rule 5 fails; a migration is needed; 6 hours pass.

## Todo

- ⬜ Design: record the speed baseline (rule 5) and the contract above in the session doc
- ⬜ Build: `GET /api/tables/:table` (streamed, allow-list, `ETag`/304, edge cases), with tests in both roles
- ⬜ Build: the frontend loader; the six syncs and both agencies pages moved onto it; client-side search for notices and offenders
- ⬜ Build: remove Electric (every file in C, `@electric-sql/client`, the TanStack DB data collections)
- ⬜ Verify: the profile's Checks; search parity; speed; the dev run with Electric stopped and the slot, publication and role dropped (Jason's go)
- ⬜ Docs: CLAUDE.md (Tenant auth, Schemas), `admin-production-split.md` (§4.3, §4.11), the deployment, schema-move and development READMEs, `.claude/session-profile.md` (Stack, Agent limits), CHANGELOG
- ⬜ Close: tell stack (the pg-role session, compose, the prod publication, gzip, ROUTING_ARCHITECTURE)

## Runs that write (each Jason's go)

- Stopping and removing the dev Electric container, and dropping the dev slot `electric_slot_default`, the publication `electric_publication_default` and the role `enforcement_electric`, all in one step.
- The push to GitHub.
- Any comment on #7.

## Design record

(the speed baseline goes here)

## Parking list

- Trim the snapshot columns (`notice_body` is 24 MB of notices' 68 MB). This is after parity.

## Findings

| # | Finding | Triage | Fix |
|---|---|---|---|

## Agent use

| Agent | Model | Task | Result |
|---|---|---|---|
| reviewer (local) | Fable | Plan review (standard `plan`) | 1 blocker, 6 major, 2 nits; all folded into the plan before approval |
