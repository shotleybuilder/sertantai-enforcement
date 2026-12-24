---
session: Admin pages at phone width
type: bugfix
status: pending
opened: 2026-12-07
version: "0.4"
plan: none yet
---

# Session: Admin pages at phone width (PENDING)

## Problem

`2026-12-07-admin-design-tokens` (F4) found 8 admin pages wider than a 390 px phone, so the whole page scrolls sideways: agencies, config/scraping, duplicates, `releases/[id]`, offenders/reviews, scrape, scrape-sessions and scrape-sessions-design (429–587 px wide). Their tables and tab rows were built for desktop. This was already so before the token migration. Admin is an operator desktop tool, so it is low priority (Jason, 2026-12-07).

## Todo (draft)

- ⬜ Build: wrap each wide table in an `overflow-x-auto` container and let tab rows scroll (or wrap), page by page; no colour changes (the colour check guards those)
- ⬜ Verify: a 390 px screenshot of each page is 390 px wide (the scratchpad approach from the tokens session: the PNG width), in light and dark
- ⬜ Close: changelog (Operators), `/sertantai:session-close`

## Dependencies

- ✅ `2026-12-07-admin-design-tokens`
