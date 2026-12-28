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

**With #52 part 2** (from `2026-12-28-tenant-layout`): the admin site's 18 pages move onto the kit's `PageShell` and `PageHeader` too (the issue's step 3 and 4, and the admin Overview link back now that `homeHref` matches only exactly). Wide tables in `overflow-x-auto` boxes are part of that standard, so the two go together.

## Todo (draft)

- ⬜ Build: each admin page in `PageShell` (admin tables `full`) with `PageHeader`; the layout grep on `src/routes-admin` clean (#52 part 2)
- ⬜ Build: wrap each wide table in an `overflow-x-auto` container and let tab rows scroll (or wrap), page by page; no colour changes (the colour check guards those)
- ⬜ Verify: a 390 px screenshot of each page is 390 px wide (the scratchpad approach from the tokens session: the PNG width), in light and dark
- ⬜ Close: changelog (Operators), `/sertantai:session-close`

## Dependencies

- ✅ `2026-12-07-admin-design-tokens`
