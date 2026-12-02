---
session: HSE From Prod
type: ops
status: pending
opened: 2026-12-02
issue: "#18"
topics: [deploy]
depends_on: [2026-12-01-admin-split-preflight]
enables: [2026-12-01-admin-split-cutover]
---

# Session: HSE From Prod (PENDING)

## Problem

Split step 8c's probes (`2026-12-01-admin-split-preflight`, Finding 4): HSE's `convictions.hse.gov.uk/api` and `notices.hse.gov.uk/api` answer **403** to the prod VPS (`sertantai-hz`, Hetzner). The body is Azure Front Door's "The request is blocked." with an error reference. That happens over IPv4 and IPv6, with the scraper's own user agent (`req/0.7.5`). The same request from a home connection gets 200. The other eight regulators answer the VPS. HSE is the main source, so prod can't scrape it, and 8d waits on this.

## Todo (draft)

- ⬜ Prepare: find the cause, read-only (is it Hetzner's whole range or this address; is it every HSE host or just the APIs; does it depend on the time of day or the rate)
- ⬜ Design: choose a route with Jason. The options:
  - ask HSE to allow the VPS address (a note, with the Front Door error reference);
  - scrape HSE from elsewhere and load it into prod's `workbench`;
  - an egress proxy.

  Record the choice in `admin-production-split.md`.
- ⬜ Run: the chosen route — Jason's go
- ⬜ Smoke-test: one HSE page of each API from the prod scraping path, 200 with `totalRows`
- ⬜ Close

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
