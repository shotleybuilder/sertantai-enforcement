# Plan: Admin split step 4c — actor sweep and strict authorisation

**Type:** `feature` · **Issue:** #18 (step 4) · **Session:** `.claude/sessions/2026-11-29-admin-split-actor-sweep.md` (pending stub → active)
**Depends on:** `2026-11-29-admin-split-policies` (4a), `2026-11-29-admin-split-retire-login` (4b), `2026-11-29-ci-test-jobs` (CI now runs the tests): all closed.

## Context

4a left the admin image on `authorize :when_requested` (`config/config.exs:50-52`, D5 b): requests and entry points pass an actor, but deep code passes `Admin.Actor.opts(actor)` (`[]` for nil) or no actor at all, so it runs unchecked. 4c threads a real actor to every Ash call and flips the admin image to `:by_default`, so a call without an actor is refused. Measured now:
- `Actor.opts/1`: 45 sites in 21 lib files (the processors, `tiered_matcher.ex`, `unified_case_processor.ex`, `scraping_config.ex`, `enforcement.ex:816`, `case.ex:414`, `agencies/hse.ex`).
- Actorless Ash calls (grep, some false positives from multi-line opts): ~40 lib files, led by `enforcement.ex` (17), `agencies/*.ex`, the AI case processors, 2 mix tasks, `consent/storage.ex`, the API coordinators. The web layer has none.
- Tests: ~40 of 52 Ash-calling test files pass no actor (~600 calls).
- `authorize?: false`: only `no_live_children.ex:56` and `no_archived_parents.ex:49`; none in tests.

**Aim:** every admin-image Ash call carries a real actor, `Actor.opts/1` is gone, and the admin image runs `:by_default` with both roles green.

## Approach (Jason's picks: explicit test helper; one session, staged commits)

1. **The worklist, measured.** Flip the admin image to `:by_default` locally (uncommitted) and run the admin suite. The Forbidden failures, split by top lib frame versus test file, are the list. Add what tests don't reach by grep: the mix tasks, the API coordinators, the AI processors, the backfills. Revert the flip.
2. **Lib (commit 1, green on `:when_requested`).**
   - Entry points own the actor:
     - mix tasks: `Actor.system("mix:<task>")`;
     - scrape coordinators and agencies: `Actor.or_system(actor, "scrape:<agency>")`;
     - Oban already carries it through `ActorPersister`.
   - Deep functions take the actor as a required argument: no nil default. `Actor.opts(actor)` becomes `actor: actor`.
   - Ash changes and validations use `context.actor`.
   - `no_live_children` / `no_archived_parents` keep `authorize?: false`. They're integrity checks that must see every child whoever asks; they get a comment saying so. Finding 3 from the CI session is fixed here: return early on a nil id, so there are no "Comparing values with nil" warnings.
3. **Tests (commit 2).**
   - `test/support/test_actor.ex` gives `test_actor/0` (`Actor.system("test")`), imported by `DataCase` and `ConnCase`.
   - Every actorless call gets `actor: test_actor()`. Tests that check a person's path keep `Actor.admin("tester")`.
   - Mechanical edits by file; never `authorize?: false`.
4. **The flip (commit 3).**
   - `config.exs` sets both roles to `:by_default`, and the comment is updated.
   - `Actor.opts/1` and its doc lines are deleted.
   - `unthreaded_actor_test.exs` is rewritten to assert that an actorless call is now refused, and that the rate limiter or `get_active_config` gets a system actor from its entry point.
   - Docs: CLAUDE.md "Actors and policies" (drop the `:when_requested` / `Actor.opts` bullets), `admin-production-split.md` D5, §4.6 and line 458.
5. **Push and verify.** CI runs the tests after each push. In dev, one scrape per reachable regulator and the Oban triggers, with no Forbidden.

## Scope

- **In:** the resources of every domain the admin image compiles (Enforcement, Scraping, Configuration, Events), with their code interfaces, changes and validations; the scrapers, processors, coordinators, AI processors, backfills, `tiered_matcher`; the mix tasks in `lib/mix/tasks/`; `Admin.Actor`; `config/config.exs`; the test files and `test/support`; the two archival validations.
- **Out:**
  - policy changes: if a policy refuses a legitimate system actor, that's a stop;
  - the tenant image's behaviour, which is already `:by_default`;
  - `consent/storage.ex` unless the admin image calls it;
  - #19's 1.20 warnings;
  - hub brief #25 (error tracking);
  - the frontend.
- **Image roles:** admin; tenant only to stay green.
- **Cross-service:** none. Auth claims, the hub tile and nginx are untouched.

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

## Todos (phases of `feature`)

- ⬜ Plan: measure the worklist (local `:by_default` flip, admin suite, plus a grep of untested entry points); record it in the doc
- ⬜ Build: thread the actor through lib (entry points, processors, `Actor.opts` → `actor:`); archival validations commented and nil-safe; green on `:when_requested`
- ⬜ Build: `test_actor/0` helper; the tests pass actors; both roles green
- ⬜ Build: flip the admin image to `:by_default`, delete `Actor.opts/1`, rewrite `unthreaded_actor_test`; both roles green
- ⬜ Build: docs (CLAUDE.md, `admin-production-split.md`)
- ⬜ Verify: push (Jason's go), both CI test jobs green
- ⬜ Verify in dev: a scrape per reachable regulator, the Oban triggers (Jason's go)
- ⬜ Close

## Agents

`summariser` (Haiku) for the long test and CI logs. No Fable agents.

## Runs that write (each needs Jason's go)

1. Pushes to GitHub (after each commit stage or at the end; each is a separate go).
2. Dev scrapes and Oban triggers: these write to the dev DB `sertantai_enforcement_dev` on :5434.
3. #18: a comment ticking step 4 at close.

No migrations: the change is to authorisation only.

## Time box

About a day. If step 1's list breaks the stop, I come back with the list before building.
