---
session: HSE raw null cases
type: bugfix
status: pending
opened: 2026-12-28
version: "0.4"
plan: none yet
---

# Session: HSE raw null cases (PENDING)

## Problem

Some case files in the HSE raw store are `null`: HSE answered `GetCaseById` with `null`, most likely because the case was withdrawn from its register (for example `cases/4837287/case.json.gz`, 2026-12-03). `EhsEnforcement.Scraping.Hse.RawLoader` reports each one as an error ("HSE raw load: cases/<id> failed: {:ok, nil}"; GlitchTip ENFORCEMENT-BACKEND-D and -E, 2026-12-16). Found in `2026-12-28-tenant-dashboard-agencies`.

## Todo (draft)

- ⬜ Explore: how many null case (and notice) files the store holds; whether a null means withdrawn (does the id drop out of HSE's search?); what the loader should do with a record it already holds (archive it, or leave it)
- ⬜ Build: the loader treats a null record as "withdrawn": skipped with a warning (or the held record archived, if Jason decides), not an error; a fixture test
- ⬜ Verify: the tests; GlitchTip D/E resolved after the next deploy
- ⬜ Close: changelog (operators); `/sertantai:session-close`
