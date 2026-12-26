---
session: Change actor
type: bugfix
status: closed
opened: 2026-12-26
closed: 2026-12-26
version: "0.4"
plan: .claude/plans/change-actor.md   # approved 2026-12-26
issue: "#29"
outcome: success
summary: >
  Admin.Actor.of/2 reads the run-time actor. Case/Notice :create (agency_code), the offender merge and
  ScrapingConfig :activate moved their Ash calls into before_action hooks; the review and release changes set
  their logins at run time. 19 of the 31 context.actor uses fixed, 12 shown safe (generic actions). Found and
  fixed: :activate failed whenever another profile existed. Checks pass, pushed, CI green; #29 closed.
decisions:
  - what: move build-time Ash calls into before_action, not only add a helper
    why: a change body runs at build time, before any run-time actor exists
    result: 5 resources and 2 change modules
  - what: fix ScrapingConfig :activate's non-atomic deactivation here
    why: same function, found by its test
    result: uses :deactivate
lessons:
  - "A change body runs when the changeset is built; only its hooks see an actor given to Ash.create/update. Read it with Actor.of/2 on the hook's changeset."
  - "Dialyzer narrows a map typespec with only optional keys and then rejects an Ash.Changeset struct: spec helpers that take one as map()."
artifacts:
  - .claude/sessions/2026-12-26-change-actor.md
  - .claude/plans/change-actor.md
---

# Session: Change actor (CLOSED)

## Problem

A change's `context` is bound when the changeset is built. `Ash.create(changeset, actor: a)` puts the run-time actor only in `changeset.context.private.actor`. So a changeset built without an actor gives its changes a nil `context.actor`. A change body's Ash call is then Forbidden, and a recorded login is nil (#29, from `2026-11-29-offender-agencies-pool` Finding 2). Every case is latent today: all callers pass the actor at build time.
Plan: `~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md`, approved 2026-12-26.

## Todo

- ✅ Fix: `Actor.of/2` and the failing tests (tests first)
- ✅ Fix: Case and Notice `:create` lookups into `before_action`
- ✅ Fix: Offender merge, ScrapingConfig `:activate`, the match review, SetReviewer and the release changes
- ✅ Verify: the profile's backend Checks; the pass-rule grep and the 31-use list
- ✅ Verify: push (your go), CI green (`73c2310a..bea79736`, run 51999532662: backend ✓, frontend skipped)
- ✅ Close: CHANGELOG, the v0.4 row, comment on and close #29 (your go), session close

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
| 1 | Minor | `configuration/resources/scraping_config.ex` `:activate` | Activation deactivated the other profiles through the primary `:update`, which can't run atomically (a URL match validation), so it raised whenever another profile existed, whoever the actor | Take (same function) | `330c9f71`: uses `:deactivate` (`require_atomic? false`) |

## Build (2026-12-26)

- **`330c9f71`:**
  - `Admin.Actor.of/2` reads `changeset.context.private.actor`, then `context.actor`; `OffenderAgencies.add/3` uses it.
  - These do their Ash calls in a `before_action` hook, with the hook changeset's actor:
    - Case and Notice `:create`'s `agency_code` branch (the agency lookup, the offender find-or-create and the review record), so the offender is now made in the record's transaction;
    - the offender merge, whose Companies House lookup also moved from build time into the hook;
    - ScrapingConfig `:activate`.
  - SetReviewer and the release `Decide`, `SetClearedBy` and `SetRolledBackBy` set the login in a `before_action`, through `Decide.set_login_at_run_time/3`.
  - `VerifyItemsHash` and the match review's `after_action` read the hook changeset's actor.
  - The CLAUDE.md "Actors and policies" note explains the rule.
- **Tests:** `test/ehs_enforcement/admin/change_actor_test.exs` (9): `Actor.of/2` ×3, Case, Notice, match review, release approve, offender merge, config activate.
  - Before the fix: the first 8 failed 8/8 (Forbidden, a nil login, the others not deactivated, `of/2` undefined).
  - The merge test was added after the fix. With `offender.ex` reverted it failed (Forbidden, nil actor); it passes with the fix.
- **Checks:** PASS for all of them:
  - admin: 1,520 passed (238 skipped); tenant: 99 passed;
  - format, compile, credo (no issues), codegen;
  - dialyzer 0 (16 skipped), after loosening `of/2`'s spec to `map()`;
  - sobelow, deps-audit.

### The issue's 31 `context.actor` uses

- **Fixed (19):**
  - `case.ex` `:create` ×3 and `notice.ex` `:create` ×3 (in the hook now);
  - `offender.ex` merge ×2;
  - `offender_match_review.ex` ×3;
  - `set_reviewer.ex` ×1;
  - `releases/changes.ex` ×4 (VerifyItemsHash, Decide, SetClearedBy, SetRolledBackBy);
  - `scraping_config.ex` ×2;
  - `offender_agencies.ex` ×1 (now `Actor.of/2`).
- **Safe (12):** the generic actions' `run fn input, context`: `case.ex` ×9 (hse, hse_raw, hse_deep, ea, nrw, caa ×2 lines, opss, orr, mca) and `notice.ex` ×3 (sepa, caa undertakings, fra).
  - `Ash.Actions.Action.run_with_lifecycle` builds their context at run time from `opts[:actor]`.
  - The issue's count of 31 predates #34, `releases/` and `offender_agencies.ex`. The grep now lists only these, plus a false match in `releases/checks.ex` (`context(actor)`) and `Actor.of/2`'s doc.

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|

## Outcome

**Success.** #29 is fixed and closed. It reaches prod with the next batched deploy, with no data step.

Pass rule:
1. PASS: the 9 new tests failed before their fixes (8/8 before any fix; the merge test against the reverted `offender.ex`) and pass after.
2. PASS: the backend Checks (admin 1,520, tenant 99, compile, format, credo, codegen, dialyzer 0, sobelow, deps-audit).
3. PASS: `context.actor` in `lib` is left only in the 12 generic-action `run` uses, plus a false match in `releases/checks.ex` and `Actor.of/2`'s doc. The list of all 31 is above.
4. PASS: pushed `bea79736`, CI 51999532662 green.

- **Findings:** 1, fixed (`ScrapingConfig :activate`).
- **Docs:** CLAUDE.md, "Actors and policies": a change that makes an Ash call or records a login does it in a hook, with `Actor.of/2`.
- **Changelog:** two Fixed entries under Unreleased. The v0.4 #29 row is ✅.
