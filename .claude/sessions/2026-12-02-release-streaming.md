---
session: Release Streaming
type: bugfix
status: active
opened: 2026-12-02
plan: ~/.claude/plans/greedy-wobbling-yao.md   # approved 2026-12-03
issue: "#38"
topics: [deploy]
depends_on: [2026-12-03-hse-raw-load]
enables: [2026-12-01-admin-split-cutover]
---

# Session: Release Streaming (ACTIVE)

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

- ⬜ Diagnose: the memory test, and today's baseline peaks per phase
- ⬜ Fix: `stream_items`, the incremental `items_hash`, and the streamed `verify_hash`
- ⬜ Fix: the draft per table per chunk
- ⬜ Fix: the checks (an id-level context, and chunked row-level checks)
- ⬜ Fix: Publish (and Rollback) per chunk
- ⬜ Fix: the raw store's path, inflate and line limits, with tests
- ⬜ Verify: the profile's Checks; the memory test after the change, with peaks recorded for 8d; the docs (design doc §4.4, scraping CLAUDE.md, CHANGELOG)
- ⬜ Close (closes #38; tell stack the hardening is done)

## Runs that write (each Jason's go)

- the optional dev release;
- the push to GitHub.

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
