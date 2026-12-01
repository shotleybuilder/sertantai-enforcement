---
session: Admin Split Prod Preflight
type: ops
status: pending
opened: 2026-12-01
issue: "#18"
topics: [deploy]
depends_on: [2026-12-01-admin-split-gate]
enables: [2026-12-01-admin-split-cutover]
---

# Session: Admin Split Prod Preflight (PENDING)

## Problem

Split step 8c (#18, `admin-production-split.md` §6 row 8, items (a)–(c)). Before the cutover, prod needs a way back and the scrapers need proof they work from the VPS. Every step here writes to prod or reaches a live regulator, so each is Jason's go.

## Todo (draft)

- ⬜ Run: (a) a full `pg_dump` of the prod DB, kept off the server too — Jason's go
- ⬜ Smoke-test: a restore of (a) into a scratch DB, row counts matched (the pass rule's "a restore test passes")
- ⬜ Run: (b) point-in-time recovery (WAL archiving) — Jason's go
- ⬜ Smoke-test: (c) a test scrape per regulator into a scratch DB, from the VPS at the normal rate: no 403s, 429s or captcha. HSE is `convictions.hse.gov.uk` and `notices.hse.gov.uk` behind Azure Front Door, which blocks spoofed browser user agents — Jason's go
- ⬜ Close

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
