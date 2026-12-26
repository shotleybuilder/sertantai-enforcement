---
session: Scrape session outcome
type: bugfix
status: active
opened: 2026-12-26
version: "0.4"
plan: ~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md   # approved 2026-12-26; copied to .claude/plans/ at close
issue: "#67"
---

# Session: Scrape session outcome (ACTIVE)

## Problem

Seven agencies' `finalize_session/1` mark a session `:failed` when `errors_count > 0 and cases_created == 0`, and EA's fails on any error. `ScheduledScrapes.summarise/2` turns `:failed` into a job error, so a quiet run with one bad row re-scrapes the source 3 times (#67; Finding 2 of `2026-12-26-scrape-bugs`).

Jason, 2026-12-26: fail only all-error runs; EA uses the same rule (its `:stopped` logic stays).
Plan: `~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md`, approved 2026-12-26.

## Todo

- ⬜ Fix: `SessionOutcome` with its tests (tests first)
- ⬜ Fix: the seven `finalize_session/1`s and EA's `determine_final_status/1` use it
- ⬜ Verify: the profile's backend Checks; the pass-rule grep
- ⬜ Verify: push (your go), CI green
- ⬜ Close: CHANGELOG (Fixed), the v0.4 row, comment on and close #67 (your go), session close

## Pass rule (fixed)

1. `SessionOutcomeTest`'s "one error, only known rows: completed" case fails against the old rule and passes after.
2. The profile's backend Checks pass (both roles, compile, format, credo, codegen, dialyzer, sobelow, deps-audit).
3. `grep -n "errors_count > 0" lib/ehs_enforcement/scraping/agencies/` finds nothing.
4. Pushed, with CI green (Jason's go).

**The stop:** an agency's tests show a failure the new rule hides (a source failure with good rows that should still fail); a migration is needed; 2 hours pass.

## Scope

- **In:** `scraping/agencies/{caa,fra,mca,nrw,opss,orr,sepa,ea}.ex` (the final-status rule only); new `scraping/session_outcome.ex`; tests; `scraping/CLAUDE.md`; CHANGELOG; roadmap.
- **Out:** HSE; `ScheduledScrapes.summarise/2`; per-row counting; admin UI; prod (next batched deploy, no data step).
- **Image role:** admin.
- **Cross-service:** none.

## Dependencies

- ✅ `2026-12-26-scrape-bugs` (Finding 2)

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
