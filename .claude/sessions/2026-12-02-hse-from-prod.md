---
session: HSE From Prod
type: ops
status: pending
opened: 2026-12-02
issue: "#18"
topics: [deploy]
depends_on: [2026-12-01-admin-split-preflight, 2026-12-02-hse-raw-pull]
enables: [2026-12-01-admin-split-cutover]
---

# Session: HSE From Prod (PENDING)

## Problem

Split step 8c's probes (`2026-12-01-admin-split-preflight`, Finding 4): HSE's `convictions.hse.gov.uk/api` and `notices.hse.gov.uk/api` answer **403** to the prod VPS (`sertantai-hz`, Hetzner). The body is Azure Front Door's "The request is blocked." with an error reference. That happens over IPv4 and IPv6, with the scraper's own user agent (`req/0.7.5`). The same request from a home connection gets 200. The other eight regulators answer the VPS. HSE is the main source, so prod can't scrape it, and 8d waits on this.

## Todo (draft)

The route is decided (design doc v1.19, session `2026-12-02-hse-raw-pull`): a raw pull on the PC, loaded by the app. The cause is in `.claude/reviews/2026-12-02-hse-vps-review.md`.

- ⬜ Check: the carried catch-up (from `hse-raw-pull`). Every register `done`, the counts by date, no skips or blocks, the NAS file count equals the store's; then Jason decides on the ~10,900 pending notice details, and on enabling the timer (a plain `update` fetches pending details)
- ⬜ Build: `Scraping.Hse.RawStore` reads the store's `index.jsonl` from the last offset and hands each file to the existing `HSE.CaseProcessor` and `NoticeProcessor`, into `workbench` (`HSE_RAW_STORE`)
- ⬜ Build: `hse-pull --push`. An rsync over SSH (`-rt`, never `--delete`) in two passes, record files first and `index.jsonl` last, to a VPS folder through a key restricted with `rrsync` to that folder; the stack mounts it read-only into the admin container only (a stack brief: the folder, the key, the compose mount)
- ⬜ Test: the loader against a fixture store; a dev load of the catch-up — Jason's go (dev DB write)
- ⬜ Prepare: the note to HSE asking to allow the VPS (drafted in the review) — Jason sends it
- ⬜ Close

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
