# Plan: Run-time actor in changes (#29)

**Type:** `bugfix` · **Slug:** `2026-12-26-change-actor`
**Aim:** every Ash change that makes an Ash call, or records who acted, uses the actor the action actually runs with, even when the changeset was built without one.
**Version:** `"0.4"`, the Should row "#29 changes see a nil `context.actor`".

## Context

- **The cause** (checked in `deps/ash`, 3.42.1): a change's `context` is built when the changeset is built (`Ash.Changeset.for_action` → `Ash.Resource.Change.Context`). `Ash.create(changeset, actor: a)` puts the run-time actor only in `changeset.context.private.actor`.
- **The consequence:** a change **body** runs at build time, so with no build-time actor, an Ash call it makes is Forbidden (`:by_default`), and a login it records is nil. A hook (`before_action`/`after_action`) runs at run time, and its own `changeset` argument has `private.actor`, but the outer `context.actor` is still the build-time value.
- **Generic actions are safe:** `Ash.Actions.Action.run_with_lifecycle` builds their context at run time from `opts[:actor]`. This covers the scheduled-job `run fn input, context` in `case.ex` (465–586) and `notice.ex` (369–402).
- **Today's callers** all pass `actor:` to `for_create`, so every case below is latent. `OffenderAgencies.add/3` already reads `changeset.context[:private][:actor] || context.actor` (2a6c25c4).

## Approach (tests first)

1. **A helper,** `EhsEnforcement.Admin.Actor.of(changeset, context)`:
   - it returns `changeset.context[:private][:actor] || context.actor`;
   - its doc says to call it from a hook, with the hook's own changeset;
   - `OffenderAgencies.add/3` uses it.
2. **Move build-time Ash calls into `before_action`,** reading the actor with `Actor.of/2` on the hook's changeset:
   - `Case :create` and `Notice :create`: the `agency_code`/`offender_attrs` branch (the agency lookup, the offender find-or-create and the `force_change` of `agency_id`/`offender_id`);
   - `Offender`'s merge (`offender.ex:316`): the duplicate loads. Its `after_action` (`:445`) takes the hook changeset's actor;
   - `ScrapingConfig :activate`: the read and deactivation of the other profiles.
3. **Logins recorded at run time:** these become a `before_action` that sets the login from `Actor.of/2`. Status and timestamps stay where they are.
   - `Changes.SetReviewer` (`reviewed_by_login`);
   - `Releases.Changes.Decide`, `SetClearedBy` and `SetRolledBackBy`.
4. **Hooks already at run time** switch to `Actor.of/2` on their own changeset:
   - `Releases.Changes.VerifyItemsHash`;
   - `OffenderMatchReview`'s approve `after_action`.
5. **Tests,** each one building the changeset with **no** actor and running it with `actor:`. Each fails before its fix.
   - A `Case` and a `Notice` `:create` with `agency_code` + `offender_attrs` succeed (the issue's done-when).
   - `SetReviewer` records the admin's login.
   - `ScrapingConfig :activate` deactivates the others.
   - A release `Decide` records the approver's login.
   - `Actor.of/2` unit cases.

   If a required-attribute check fails the Case/Notice build because `agency_id` is only set in the hook, that's the stop (see below).

## Scope

- **In:**
  - `admin/actor.ex`, `enforcement/offender_agencies.ex`;
  - `enforcement/resources/{case,notice,offender,offender_match_review}.ex`;
  - `enforcement/changes/set_reviewer.ex`, `enforcement/releases/changes.ex`;
  - `configuration/resources/scraping_config.ex`;
  - tests; the CLAUDE.md "Actors and policies" note (one line on `Actor.of/2`); CHANGELOG; the roadmap.
- **Out:**
  - the generic-action `run` uses (safe, as shown above);
  - the callers, which already pass the actor;
  - policies (never weakened);
  - prod (with the next batched deploy, no data step).
- **Image role:** admin, mostly (scrapers, releases, the match review, scraping config). The tenant image compiles the same resources but only reads, so it is unaffected.
- **Cross-service:** none.

## Pass rule (fixed)

1. Each new test fails before its fix and passes after.
2. The profile's backend Checks pass (both roles, compile, format, credo, codegen, dialyzer, sobelow, deps-audit).
3. `grep -rn "context.actor" lib` lists only the generic-action `run` uses in `case.ex`/`notice.ex` and `Actor.of/2` itself. Each of the issue's 31 uses is fixed or listed as safe in the session doc.
4. Pushed, with CI green (Jason's go).

**The stop:**
- moving the Case/Notice lookup into `before_action` breaks a required-attribute check, or changes how a scraper sees errors (back to Jason, with the options);
- a policy would need changing;
- a migration is needed;
- 3 hours pass.

## Todos

- Fix: `Actor.of/2` and the failing tests (tests first)
- Fix: Case and Notice `:create` lookups into `before_action`
- Fix: Offender merge, ScrapingConfig `:activate`, the match review, SetReviewer and the release changes
- Verify: the profile's backend Checks; the pass-rule grep and the 31-use list
- Verify: push (your go), CI green
- Close: CHANGELOG, the v0.4 row, comment on and close #29 (your go), session close

## Agents

- `sertantai:summariser` for long output.

## Runs that write (each Jason's go)

- the push;
- the #29 comment and close.

No dev DB writes.

## Time box

3 hours.

## Verification

- The new tests, then `test/ehs_enforcement/enforcement`, `…/scraping`, `…/configuration` and the release tests, then both full roles.
- The grep in pass rule 3.
