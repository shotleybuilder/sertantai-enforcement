---
session: FRA records total
type: bugfix
status: active
opened: 2026-12-30
version: "0.4"
glitchtip: ENFORCEMENT-BACKEND-F
plan: ~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md
---

# Session: FRA records total (ACTIVE)

Stub raised 2026-12-30 at Jason's request, from GlitchTip ENFORCEMENT-BACKEND-F. Resumed and plan approved by Jason 2026-12-30 (`~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md`).

## Problem

GlitchTip ENFORCEMENT-BACKEND-F (issue 106): `Ash.Error.Unknown` in `Notice.scrape_fra_notices`, 3 events, prod 0.3.8, 2026-12-30 06:00:03–06:00:43 UTC. That's the weekly FRA cron, at `0 6 * * 3`, with its retries.

The stack: `ArgumentError` from `:erlang.binary_to_integer(0)` at `lib/ehs_enforcement/scraping/fra/fra_notice_scraper.ex:206`, in `fetch_all_pages/4`. The FRA register's first page answered `recordsTotal` (and probably `recordsFiltered`) as the **integer** `0`, but the code expects a string (`String.to_integer(total_str)`). That's most likely an empty result: the window since the last run (`since_date`, #32, `e9504fbb`) found no notices, so the week's run crashes instead of reporting nothing new.

## Aim

A weekly FRA run with nothing new completes with zero, and doesn't raise.

## Scope

- **In:** `scraping/fra/fra_notice_scraper.ex` (`fetch_all_pages/4`, `get_total_count/0`, a new `to_count/1`); `fra_notice_scraper_test.exs`; CHANGELOG; the v0.4 row.
- **Out:** the FRA processor and resource; a `Req.Test` stub; the live register; resolving the GlitchTip issue (Jason, after the deploy).
- **Image role:** admin. **Cross-service:** none.

## Pass rule

1. `to_count/1`: "7723" → 7723; 0, "0" and nil → 0; a value that isn't a number → an error tuple, not a raise (tests).
2. No `String.to_integer` on a count in the FRA scraper (grep).
3. An empty first page with integer counts gives 0 pages (test).
4. All the profile's backend checks pass, in both roles.

**The stop:** the shape needs the live register to confirm; half the time box (45 min).

## Todo

- ⬜ Build: `to_count/1`; use it in `fetch_all_pages/4` and `get_total_count/0`
- ⬜ Build: tests for both count shapes, nil, a bad value, and the empty first page
- ⬜ Build: CHANGELOG Fixed; the v0.4 row
- ⬜ Verify: all checks, both roles
- ⬜ Close: `/sertantai:session-close`; on Jason's go, the push. You resolve ENFORCEMENT-BACKEND-F after the next deploy

## Runs that write

Commits by path. Jason's go: the push. No DB writes, no live scrapes.

## Findings

| # | Finding | Triage | Fix |
|---|---|---|---|
| 1 | No other scraper reads `recordsTotal`/`recordsFiltered`; only FRA (grep of `lib/` and `test/`). | Info | — |

## Parking

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|

## Notes

- Until it's fixed, each weekly FRA run with nothing new fails after its retries, and from the next deploy it logs `[scheduled] job=enforcement.fra status=failed`. It writes no data, so there's no harm to data.
