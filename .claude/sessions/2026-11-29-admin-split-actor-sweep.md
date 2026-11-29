---
session: Admin split step 4c (actor sweep and strict authorisation)
type: feature
status: active
opened: 2026-11-29
plan: ~/.claude/plans/greedy-wobbling-yao.md   # approved 2026-11-29; copied to .claude/plans/ at close
issue: "#18"
depends_on: 2026-11-29-admin-split-policies
---

# Session: Admin split step 4c, actor sweep and strict authorisation (ACTIVE)

## Problem

Step 4a (`2026-11-29-admin-split-policies`, D5 b) left the admin image's domains on `authorize :when_requested`. Requests and entry points pass an actor, but deep calls don't receive one, so they aren't checked:
- `Admin.Actor.opts(actor)`: 45 sites in 21 lib files;
- actorless Ash calls: about 40 lib files;
- about 40 test files.

4c threads a real actor through all of them and flips the admin image to `:by_default`, so a call without an actor is refused.

Plan: `~/.claude/plans/greedy-wobbling-yao.md`, approved 2026-11-29. Jason's picks: an explicit test helper (`test_actor/0`); one session with staged commits.

## Todo

- ⬜ Plan: measure the worklist (local `:by_default` flip, admin suite, plus a grep of untested entry points); record it in the doc
- ⬜ Build: thread the actor through lib (entry points, processors, `Actor.opts` → `actor:`); archival validations commented and nil-safe; green on `:when_requested`
- ⬜ Build: `test_actor/0` helper; the tests pass actors; both roles green
- ⬜ Build: flip the admin image to `:by_default`, delete `Actor.opts/1`, rewrite `unthreaded_actor_test`; both roles green
- ⬜ Build: docs (CLAUDE.md, `admin-production-split.md`)
- ⬜ Verify: push (Jason's go), both CI test jobs green
- ⬜ Verify in dev: a scrape per reachable regulator, the Oban triggers (Jason's go)
- ⬜ Close

## Pass rule (fixed)

1. The admin image's domains report `:by_default` (an assertion in the admin test run, next to `tenant_read_test.exs:25`).
2. `grep -rn "Actor.opts" lib test` finds nothing; `opts/1` is deleted.
3. There's no `authorize?: false` in `test/`. In `lib/`, only the two archival validations have it, each with a comment.
4. A test: in the admin image, an actorless `Ash.read(Case)` is refused with `Ash.Error.Forbidden`.
5. Locally, both roles have 0 failures (admin ≥ 1,200, tenant ≥ 37). CI's `Test admin` and `Test tenant` are green on the final pushed commit.
6. Every mix task that calls Ash passes a system actor, and `mix help` lists them.
7. In dev: one scrape per reachable regulator writes rows with no Forbidden in the log, and each Oban trigger runs (Jason's go).
8. Format clean; credo on changed lib files; no new compile warning in a changed file. CLAUDE.md and `admin-production-split.md` are updated.

**The stop:** back to Jason if:
- step 1's list shows failures with lib frames in more than ~60 lib files;
- any fix needs a policy change;
- a dev scrape or trigger is refused and threading doesn't fix it;
- CI fails in a way local tests don't reproduce, after two push rounds.

## Scope

- **In:**
  - the resources of the admin image's domains (Enforcement, Scraping, Configuration, Events): code interfaces, changes and validations;
  - the scrapers, processors, coordinators, AI processors, backfills and `tiered_matcher`;
  - `lib/mix/tasks/`;
  - `Admin.Actor`;
  - `config/config.exs`;
  - the tests and `test/support`;
  - the two archival validations.
- **Out:**
  - policy changes (a stop);
  - the tenant image's behaviour;
  - `consent/storage.ex`, unless the admin image calls it;
  - #19's 1.20 warnings;
  - hub brief #25;
  - the frontend.
- **Image roles:** admin; tenant only to stay green.
- **Cross-service:** none.

## Dependencies

- ✅ `2026-11-29-admin-split-policies` (4a)
- ✅ `2026-11-29-admin-split-retire-login` (4b)
- ✅ `2026-11-29-ci-test-jobs` (CI runs the tests; its Finding 3, `no_live_children` nil warnings, comes here)

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
