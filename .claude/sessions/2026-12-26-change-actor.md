---
session: Change actor
type: bugfix
status: active
opened: 2026-12-26
version: "0.4"
plan: ~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md   # approved 2026-12-26; copied to .claude/plans/ at close
issue: "#29"
---

# Session: Change actor (ACTIVE)

## Problem

A change's `context` is bound when the changeset is built. `Ash.create(changeset, actor: a)` puts the run-time actor only in `changeset.context.private.actor`. So a changeset built without an actor gives its changes a nil `context.actor`. A change body's Ash call is then Forbidden, and a recorded login is nil (#29, from `2026-11-29-offender-agencies-pool` Finding 2). Every case is latent today: all callers pass the actor at build time.
Plan: `~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md`, approved 2026-12-26.

## Todo

- ⬜ Fix: `Actor.of/2` and the failing tests (tests first)
- ⬜ Fix: Case and Notice `:create` lookups into `before_action`
- ⬜ Fix: Offender merge, ScrapingConfig `:activate`, the match review, SetReviewer and the release changes
- ⬜ Verify: the profile's backend Checks; the pass-rule grep and the 31-use list
- ⬜ Verify: push (your go), CI green
- ⬜ Close: CHANGELOG, the v0.4 row, comment on and close #29 (your go), session close

## Pass rule (fixed)

1. Each new test fails before its fix and passes after.
2. The profile's backend Checks pass (both roles, compile, format, credo, codegen, dialyzer, sobelow, deps-audit).
3. `grep -rn "context.actor" lib` lists only the generic-action `run` uses in `case.ex`/`notice.ex` and `Actor.of/2` itself. Each of the issue's 31 uses is fixed or listed as safe here.
4. Pushed, with CI green (Jason's go).

**The stop:** moving the Case/Notice lookup into `before_action` breaks a required-attribute check or changes how a scraper sees errors; a policy would need changing; a migration is needed; 3 hours pass.

## Scope

- **In:** `admin/actor.ex`, `enforcement/offender_agencies.ex`; `enforcement/resources/{case,notice,offender,offender_match_review}.ex`; `enforcement/changes/set_reviewer.ex`, `enforcement/releases/changes.ex`; `configuration/resources/scraping_config.ex`; tests; CLAUDE.md (one line); CHANGELOG; roadmap.
- **Out:** generic-action `run` uses (context built at run time); callers; policies; prod (next batched deploy, no data step).
- **Image role:** admin (the tenant image only reads).
- **Cross-service:** none.

## Dependencies

- ✅ `2026-11-29-offender-agencies-pool` (Finding 2)

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
