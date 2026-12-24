---
session: HSE Temporary Register
type: feature
status: pending
opened: 2026-12-01
version: "0.4"
---

# Session: HSE Temporary Register (PENDING)

## Problem

HSE publishes a temporary register of notices that are *not* on its main notices register: `https://www.hse.gov.uk/enforce/assets/docs/temporary-register-notices.xlsx`, 1,096 notices served 2024–2026, with 4 sheets (Summary, Recipients, Notice Details, Location) and a new ID scheme (`ENF-005106-22072026`). None of them are scraped. Found in session `2026-11-28-hse-host` (#23, Finding 4).

## Todo (draft, to plan)

- ⬜ Diagnose: the sheets' columns against the `Notice` fields; whether `ENF-…` notices later move to the main register with a `3…` number (duplicates); how often the file changes
- ⬜ Fix: a reader for the spreadsheet (an xlsx dependency, or a CSV route); notices go through `NoticeProcessor` with `regulator_id` = the `ENF-…` ID
- ⬜ Verify: a one-off import into the dev DB (Jason's go); a re-run creates no duplicates
- ⬜ Close

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
