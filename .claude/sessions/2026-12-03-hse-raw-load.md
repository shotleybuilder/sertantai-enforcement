---
session: HSE Raw Load
type: feature
status: pending
opened: 2026-12-03
issue: "#18"
topics: [deploy]
depends_on: [2026-12-02-hse-raw-pull, 2026-12-02-hse-from-prod]
enables: [2026-12-01-admin-split-cutover]
---

# Session: HSE Raw Load (PENDING)

## Problem

`tools/hse-pull` stores HSE's raw JSON on the PC (`/var/mnt/ssd/sertantai-enforcement/hse-raw/`) and pushes it to the VPS. The admin container mounts it read-only as `HSE_RAW_STORE` (session `2026-12-02-hse-from-prod`). The app doesn't read it yet.

The contract is `tools/hse-pull/README.md`: follow `index.jsonl` from a saved byte offset, and gunzip the file at each `path`.

## What's known (from the planning map, 2026-12-02)

**Cases** plug in with no HTTP:
- build a `%ScrapedCase{}` from the search row, plus `Hse.CaseScraper.details_from(detail, breaches, related)`;
- the `related` string is built by the private `related_cases/2` from GetLinkedCasesByCaseId; copy it or make it public;
- then call `Hse.CaseProcessor.process_and_create_case/2` with `Actor.system("hse:raw")`.

**Notices** need a refactor:
- `NoticeProcessor.process_notice/2` calls `NoticeScraper.get_notice_details/1` and `get_notice_breaches/1` itself, so it fetches each notice twice and can't take stored data;
- the HTTP-free seam is `create_notice_from_processed/2`;
- `NoticeScraper.notice_details_from/1` is public; the breach mapping is inline in `get_notice_breaches/2`.

**Elsewhere in the code:**
- Oban starts only in the admin image (`Role.admin?()`).
- The HSE case scrapes are AshOban schedules on `Case` (`:scheduled_scrape_hse` at 02:00, `:weekly_scrape_deep`).
- There is no HSE notice schedule.

## Todo (draft, to plan)

- ⬜ Build: `Scraping.Hse.RawStore`. It reads `index.jsonl` from a saved offset, gunzips, and groups lines by record. Where the offset lives is a design choice for the plan.
- ⬜ Build: the case load through `CaseProcessor`, and the notice refactor so `NoticeProcessor` takes stored details and breaches.
- ⬜ Build: an Oban job (admin only) that loads new lines on a schedule. Decide what happens to the live HSE scrape schedules, which can't work in prod.
- ⬜ Test: a fixture store under `test/fixtures/hse/raw/`, the offset kept, an idempotent re-load, a changed file.
- ⬜ Run: a dev load of the catch-up — Jason's go (dev DB write)
- ⬜ Prepare: the note to HSE asking to allow the VPS (drafted in `.claude/reviews/2026-12-02-hse-vps-review.md`) — Jason sends it
- ⬜ Close

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
