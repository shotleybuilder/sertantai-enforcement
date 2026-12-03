---
session: Release Streaming
type: bugfix
status: closed
closed: 2026-12-03
outcome: success
opened: 2026-12-02
plan: .claude/plans/release-streaming.md   # approved 2026-12-03; copied from ~/.claude/plans/greedy-wobbling-yao.md
issue: "#38"
topics: [deploy]
depends_on: [2026-12-03-hse-raw-load]
enables: [2026-12-01-admin-split-cutover]
---

# Session: Release Streaming (CLOSED)

## Problem

#38, moved out of 8b (`2026-12-01-admin-split-deploy-tooling`) by Jason's choice on 2026-12-02. The release draft, the checks and Publish hold whole tables in memory. On the first full release in dev (92,287 items), the peak `:erlang.memory(:total)` was:
- draft: 1.8 GB (31.6 s);
- checks: 2.6 GB (36.4 s);
- with the `PublishRelease` job in the same VM: 4.3 GB (Publish 121 s).

8d gives the admin container a memory limit; the prod compose allows 1g today.

**Added 2026-12-03 (Jason):** stack's ask on stack#13: the HSE raw loader treats the store's files as untrusted. Three gaps in `Scraping.Hse.RawStore`:
- the index line's `path` is used unchecked (`../` escapes the store);
- `:zlib.gunzip/1` has no cap (a gzip bomb);
- the index is read to its end in one go, with no line-length limit.

**Aim:** each release phase peaks at ≤ 512 MB at dev's size, with unchanged results, and the raw store rejects unsafe paths and oversized input.

Plan: `~/.claude/plans/greedy-wobbling-yao.md`, approved 2026-12-03 (copied to `.claude/plans/` at close).

**Pass rule** (fixed, from the plan):
1. The release tests are unchanged and green (release, checks, publish, rollback, API); the checks' results on the fixtures are identical.
2. The incremental `items_hash` equals `Frozen.items_hash/1` (0, 1 and many items); a release drafted before the change still verifies.
3. The memory test (`@tag :memory`, ~90k rows): each phase ≤ 512 MB, against a recorded baseline.
4. Raw-store tests: `../`, absolute, unknown-file and too-deep paths are skipped and logged; a gzip bomb is an error and the batch carries on; a line over 64 KB is an error; the loader tests stay green.
5. The profile's Checks pass.
6. Hooks pass, `session_index.py --check` clean, `git status` clean.

**The stop:** 512 MB unreachable without changing Publish's single transaction; a check's results would change; the incremental hash can't match; 6 hours.

**Scope:** admin image only. In: `enforcement/releases/` (draft, checks and the checks that use the context, publish, frozen, rollback if needed), `releases.ex`, `scraping/hse/raw_store.ex`, tests, docs. Out: schema (no migration), the releases UI/API, Publish's single transaction, the 8d compose. Cross-service: none (stack is told when the hardening is done).

## Todo

- ✅ Diagnose: the memory test, and today's baseline peaks per phase (`ed62ff12`; draft +1,419, checks +1,689, publish +2,042 MB at 87k rows)
- ✅ Fix: `stream_items`, the incremental `items_hash`, and the streamed `verify_hash` (`f18747eb`; Finding 2: keys, not an incremental hash)
- ✅ Fix: the draft per table per chunk (`f18747eb`)
- ✅ Fix: the checks (an id-level context, and chunked row-level checks) (`f18747eb`; Finding 3)
- ✅ Fix: Publish (and Rollback) per chunk (`f18747eb`)
- ✅ Fix: the raw store's path, inflate and line limits, with tests (`997854a7`)
- ✅ Verify: the profile's Checks; the memory test after the change, with peaks recorded for 8d; the docs (design doc §4.4, scraping CLAUDE.md, CHANGELOG) (admin 1,436 passed, tenant 96 passed, dialyzer, sobelow, deps-audit, codegen clean; memory test passes; design doc v1.22)
- ✅ Close (closes #38; tell stack the hardening is done)

## Runs that write (each Jason's go)

- the optional dev release;
- the push to GitHub.

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Major | `releases/` | **The baseline** (memory test, 87,000 rows: 33,060 offenders, 6,960 cases, 46,980 notices; peak over each phase's start): draft +1,419 MB, checks +1,689 MB, publish +2,042 MB. It matches the dev release's figures in #38 | Fix in session | `f18747eb`: draft +150, checks +341, publish +118 MB (pass rule 3) |
| 2 | Minor | `Frozen.items_hash` | The plan's incremental hash isn't needed: the draft and `verify_hash` keep only each item's key and hash (about 20 MB at 100k items) and call the existing `items_hash/1`, so the stored hashes match by construction | Plan changed | `f18747eb`; `chunks_test.exs` checks the stored hash and a tampered item in a later chunk |
| 3 | Major | `Checks.Duplicates`, `DuplicateDetector` | After chunking, the checks still peaked at +927 MB: the duplicates check called `find_duplicate_cases/1` and `find_duplicate_notices/1`, which load every case and notice with offender and agency (notices twice), then kept the groups touching the batch | Fix in session | `f18747eb`: `find_duplicate_cases_among/2` and `find_duplicate_notices_among/2` read only the batch's keys (notices one hop further, so overlap removal sees the same groups); `duplicate_detector_among_test.exs` compares them with the whole-table finders |
| 4 | Minor | `DuplicatesController` (admin duplicates page) | Still uses the whole-table finders, so opening that page loads every case or notice (notices twice) | Parked: not a release path; for a later admin session | — |
| 5 | Minor | raw store | Stack asked (stack#13) for the store to be treated as untrusted. Paths were used unchecked (`../`), gunzip had no cap, and the index was read to its end | Fix in session | `997854a7`: safe `cases/<id>/<file>` / `notices/<id>/<file>` paths only, 16 MB inflate cap, 64 KB lines, 4 MB index reads |
| 6 | Minor | `test/support/data_case.ex` | The memory test holds its sandbox connection for ~13 min; the sandbox's default is 2 min | Fix in session | `ownership_timeout` tag (`ed62ff12`) |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|

## Outcome

**Success.** A release never holds a whole table, and the HSE raw store is read as untrusted input.

**Pass rule:**
1. PASS: the 65 existing release tests pass unchanged (71 with the new chunk and duplicate-detector tests).
2. PASS: the stored `items_hash` equals `Frozen.items_hash/1` over the items, and `verify_hash` finds a tampered item in a later chunk (`chunks_test.exs`). Finding 2: keys instead of an incremental hash, so stored hashes match by construction.
3. PASS: at 87,000 rows, draft +150 MB, checks +341 MB, publish +118 MB (≤ 512; baseline +1,419, +1,689, +2,042).
4. PASS: the raw-store tests (bad paths, gzip bomb, long line, bounded reads) and the loader's batch-carries-on test; 33 + 5 new pass.
5. PASS: admin 1,436 passed, tenant 96 passed; compile, format, credo, `ash.codegen --check`, dialyzer, sobelow, deps-audit clean.
6. PASS: hooks, `session_index.py --check`, `git status` clean.

**Findings:** 1, 3, 5, 6 fixed; 2 a plan change; 4 parked (the admin duplicates page still reads whole tables; for a later admin session).

**Commits:** `997854a7` (raw store), `ed62ff12` (memory test), `f18747eb` and `e0ea5bdb` (release streaming), `0bdede78` (docs).

**Docs:** design doc v1.22 (§4.4's open memory item resolved), `lib/ehs_enforcement/scraping/CLAUDE.md` (the store's input limits). Cross-repo: stack#13 is told the hardening is done; 8d can give the admin container a 1g limit.

**Changelog:** two Operators entries under Unreleased (release memory, #38; the raw store's limits, stack#13).

**Knowledge:** deploy — enforcement's admin container runs a full release within 1g (peaks under 350 MB above start at 87k rows).

**Next:** 8d (`2026-12-01-admin-split-cutover`); stack#13's prod half rides with it.

