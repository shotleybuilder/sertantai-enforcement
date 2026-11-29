---
session: Admin Split, Step 4a (Admin Actor and Policies)
type: feature
status: closed
opened: 2026-11-29
closed: 2026-11-29
plan: .claude/plans/2026-11-29-admin-split-policies.md
issue: "#18"
outcome: success
summary: >
  Every admin-image request now carries an Admin.Actor (the dev and test stand-in, then
  RequireAdminActor's 403); the 16 in-scope resources have policy fragments; background
  work runs as named system actors, and AshOban jobs as system("oban"). Both roles are
  green (admin 1,199, tenant 36). In dev, GET and PATCH work with the stand-in and return 403 without it;
  the HSE scrape's authorised path works, but resources.hse.gov.uk has no DNS (#23).
decisions:
  - what: "D1–D4 as written; D5 (b), staged: the tenant image :by_default, the admin image :when_requested until 4c"
    why: "Fable plan review; the actor-on-every-call sweep is about 855 calls in about 120 files"
    result: "4a built; 4b and 4c are pending sessions"
  - what: "RequireAdminActor plug instead of a per-controller Forbidden helper; no separate :admin_api pipeline"
    why: "About 80 controller error clauses fall through to a 500; §4.6 says any failure is a 403"
    result: "One 403 shape at the pipeline; policies remain the inner check, tested directly"
  - what: "Admin.Actor.opts/1 at every deep actor forward, the 20 inline guards included (Jason, after a second Fable review)"
    why: "Under :when_requested an explicit actor: nil is authorised and refused; the dev HSE scrape failed at ScrapingConfig.active"
    result: "One idiom at about 45 sites for 4c to grep; the scrape's authorised path works"
lessons:
  - "Ash :when_requested keys on Keyword.has_key?(opts, :actor): actor: nil turns authorisation on, and a soft destroy always sets the key."
  - "Changing tests from nil to a real actor can hide the very path production still takes; the processor tests went back to nil."
  - "pkill -f 'mix phx.server' also kills the shell whose command line contains it; stop the server by the PID on its port."
---


# Session: Admin Split, Step 4a (Admin Actor and Policies) (CLOSED)

## Problem

Decision doc §4.6: an `Admin.Actor`, policies on every admin resource, an actor on every admin call, and a dev and test stand-in. Step 8 then swaps in the real gate. Nothing protects the admin API today. Step 4 is split (D1): 4a is the actor and policies (this session); 4b retires the local GitHub login; 4c is the actor sweep and the strict flip (D5 b).
Plan: `~/.claude/plans/greedy-wobbling-yao.md`, approved 2026-11-29 after a Fable plan review that Jason asked for.

## Todo

- ✅ Build: `Admin.Actor`, the checks, both fragments, domain authorisation by role, the stand-in and the `:admin_api` and `:admin_sse` pipelines
- ✅ Build: the Forbidden 403 helper and the match-review `reviewed_by_login` (migration)
- ✅ Build: actor in every controller (files above)
- ✅ Build: background entry points (ScrapingController's task, the coordinators, the AshOban persister, metrics refresh, backfill)
- ✅ Build: fragments on the 16 resources. These come **after** the plumbing, so each step stays green
- ✅ Test: the named tests; both roles green
- ✅ Verify in dev (pass rule 6); Report: decision doc v1.8 (§4.6, D1–D5, the 4b and 4c stubs), CLAUDE.md (the actor rule), the 4b and 4c pending session stubs
- ✅ Close

## Pass rule (fixed)

1. `actor_test.exs` and `policies_test.exs` pass for all 16 named resources, in every case.
2. `tenant_read_test.exs` passes in the tenant run.
3. `admin_stand_in_test.exs`, `forbidden_test.exs`, `oban_actor_test.exs` and `match_reviews_controller_test.exs` pass.
4. **Every controller and background entry point passes an actor.** A grep over the controller files and the entry points named above finds no `Ash.*` or `Enforcement.*` call without `actor:`. The remaining bypasses are listed: AshEvents' event write, and the two archival validations' counts.
5. `mix test` in both roles has 0 failures (admin ≥ 1,137, tenant ≥ 31). `mix ash.codegen --check` is clean after the match-review migration.
6. **In dev with the stand-in:**
   - `GET /api/cases/:id`, `PATCH /api/agencies/:id` (a no-op name update) and `POST /api/scraping/start` (a 1-page HSE scrape) behave as before;
   - with `admin_stand_in_login` set to nil and the server restarted, the same `GET` returns 403.
7. Checks: no new warning in a changed file; the format check; credo on changed files.

**The stop:** go back to Jason if:
- AshOban's trigger reads or the scheduler fail with the persister's system actor;
- a policy needs a frontend or `/api` response change beyond the new 403;
- the 4a plumbing passes about 40 files;
- `:when_requested` turns out not to authorise calls that do pass an actor.

## Decisions (Jason, 2026-11-29)

The Fable reviewer agreed with D1–D4, subject to the conditions noted. D5 is new, from the call count; Jason decides it.

- **D1, the split: two sessions.** 4a: the actor, the policies, the stand-in and the plumbing. 4b: retiring the login. **4a owns the match-review change.**
- **D2, background callers: a system actor**, `Admin.Actor.system(source)`.
  - Scrapes started from the API and the coordinators pass `"scrape:<agency>"`; the mix tasks pass `"mix:<task>"`; the metrics refresh passes `"metrics:refresh"`; the backfill passes `"oban:backfill"`.
  - For AshOban, `EhsEnforcement.Admin.ActorPersister.lookup(nil)` returns `{:ok, Admin.Actor.system("oban")}`. A job that stored an actor gets it back. The persister is configured in `config/config.exs` (`config :ash_oban, :actor_persister, EhsEnforcement.Admin.ActorPersister`).
  - **No `AshObanInteraction` bypass.** The system actor passes the normal policy, so there's no need for one.
  - **The bypasses that remain** are AshEvents' event write, and in `NoLiveChildren` and `NoArchivedParents` the `authorize?: false` counts. Pass rule 4 lists them.
- **D3, tenant reads: allowed only in the tenant image, only for a nil actor, and only on the 7 published resources.** Step 7 adds the hub-JWT actor and its own rule, so a non-nil actor that isn't an `Admin.Actor` is forbidden for now.
- **D4 (4b): the foreign keys become GitHub-login strings.**
  - `validated_by_login` replaces `enrichment_validations.user_id`. **The back-fill fallback** is `github_login`, else `email`, else `"unknown"`, because `users.github_login` is nullable (`user.ex:25`) while `user_id` is `allow_nil? false`.
  - `offender_match_reviews` gets `reviewed_by_login` in **4a** (below).
  - `consent_settings.user_id` keeps its column and loses its foreign key, as `admin-production-split.md:287` says.
- **D5, how strict 4a is: (b), staged (Jason, 2026-11-29).** D1–D4 are taken as written (Jason, 2026-11-29). The two options were:
  - **(a) strict now:** every domain stays `authorize :by_default`. All 230 lib calls and 625 test calls pass an actor. That's about 120 files, 2–3 days, and most of it mechanical.
  - **(b) staged, recommended:**
    - The **tenant image's** domains are `:by_default`, so they're strict: anonymous published reads only.
    - The **admin image's** domains are `:when_requested`. Policies run whenever an actor is passed, and every request path and background entry point passes one, so every request the admin image serves is authorised. Deep internal calls that don't pass the actor down yet aren't checked.
    - A follow-up session (4c) pushes `opts[:actor]` through the 74 lib files and the 46 test files, then flips the admin image to `:by_default`.
    - The domain setting is chosen at compile time from `:role` (`config/config.exs`).

**The rest of this plan is D5 (b).** 4c, the sweep through the 74 lib files and 46 test files and the flip to `:by_default`, becomes a pending session at close.

## Design

**`EhsEnforcement.Admin.Actor`** (`lib/ehs_enforcement/admin/actor.ex`):
- `defstruct [:login, :role, :source]`, with `@enforce_keys [:login, :role]`.
- Build it only through `admin(login)` (a non-empty binary) and `system(source)` (`login: "system"`). `new/1` raises `ArgumentError` for any role but `:admin` or `:system`.
- The policy checks match `role: :admin | :system` exactly, so a hand-built `%Actor{role: :tenant}` is forbidden whatever it holds. A test covers that.

**Checks** (`lib/ehs_enforcement/admin/checks/*.ex`, `Ash.Policy.SimpleCheck`):
- `AdminActor`: `%Admin.Actor{role: :admin}`;
- `SystemActor`: `%Admin.Actor{role: :system}`;
- `TenantPublicRead`: `EhsEnforcement.Role.tenant?() and is_nil(actor) and action.type == :read`.

**Two fragments** (`lib/ehs_enforcement/admin/policies.ex`, `published_policies.ex`; `Spark.Dsl.Fragment, of: Ash.Resource`, each with `authorizers: [Ash.Policy.Authorizer]`):

```elixir
# EhsEnforcement.Admin.Policies — the 9 admin-only resources
policies do
  policy always() do
    authorize_if EhsEnforcement.Admin.Checks.AdminActor
    authorize_if EhsEnforcement.Admin.Checks.SystemActor
  end
end

# EhsEnforcement.Admin.PublishedPolicies — the 7 published resources
policies do
  policy always() do
    authorize_if EhsEnforcement.Admin.Checks.AdminActor
    authorize_if EhsEnforcement.Admin.Checks.SystemActor
    authorize_if EhsEnforcement.Admin.Checks.TenantPublicRead
  end
end
```

- `PublishedPolicies` goes on: Case, Notice, Offender, Offence, Legislation, Agency, Metrics.
- `Policies` goes on: OffenderMatchReview, Enrichment, EnrichmentValidation, ScrapeSession, ProcessingLog, ScrapedCase, ScrapeRequest, ScrapingConfig, Event.
- Each resource adds `fragments: [...]`.

**Domains** (Enforcement, Scraping, Configuration, Events) get:

```elixir
authorization do
  authorize(Application.compile_env(:ehs_enforcement, :ash_authorize))
end
```

`config.exs` sets `:ash_authorize` to `:by_default` for the tenant image and `:when_requested` for the admin image (D5 b). `:ash_authorize` is a new config key.

**Stand-in** (`lib/ehs_enforcement_web/plugs/admin_stand_in.ex`):
- `call/2` reads `Application.get_env(:ehs_enforcement, :admin_stand_in_login)`, a new key:
  - a binary: `Ash.PlugHelpers.set_actor(conn, Admin.Actor.admin(login))`;
  - nil: the conn passes with no actor. **That's the "disabled" switch.**
- The key is set in `config/dev.exs` and `config/test.exs` only, to `"dev-admin"` and `"test-admin"`. A prod build has no key, so the plug is inert there.
- **The router plugs it only when the role is admin** (`router.ex`, under `@admin_image?`):
  - in a new `:admin_api` pipeline (`:api` plus the stand-in), which every admin scope and the admin image's shared read scopes use;
  - in an `:admin_sse` pipeline for the SSE route.

  The tenant image never sees it.
- **Until step 8 the admin image in prod has no actor, so every admin request is Forbidden.** That's accepted: prod is intentionally down until step 8 (memory: prod-intentionally-down). Step 8 swaps `admin_gate.ex` into the same pipelines.

**Forbidden responses:** `EhsEnforcementWeb.Api.ForbiddenJSON`. Any `Ash.Error.Forbidden` becomes **HTTP 403** with `{"success": false, "error": "forbidden"}`. That clause goes into a shared `action_fallback` helper (`EhsEnforcementWeb.Api.AshErrorHandler.handle/2`), which the admin and shared API controllers call before their existing generic error clause.

Files: `api/{cases,notices,offenders,offences,agency,unified_data,dashboard}_controller.ex`, `api/admin/*_controller.ex`, `api/{admin,scraping,duplicates,match_reviews}_controller.ex`.

**The match-review change (4a):**
- **Migration:** add `reviewed_by_login :string`; make the `reviewed_by_id` arguments nilable.
- **Controller:** writes `reviewed_by_login: actor.login` and `reviewed_by_id: nil`.
- The `:reviewed_by` load is dropped from `match_reviews_controller.ex:52`. The response gets `reviewed_by_login` instead.
- 4b drops `reviewed_by_id` and the User relationship.

**Plumbing (D5 b):**
- **Controllers:** `Ash.PlugHelpers.get_actor(conn)` replaces `conn.assigns[:current_user]`, and `actor:` is added to every call in the files above.
- **Background entry points:**
  - `ScrapingController`'s `Task.start` passes the request actor into the coordinators' opts.
  - `ScrapeCoordinator` and `scraping/api/*_coordinator.ex` default `opts[:actor]` to `Admin.Actor.system("scrape:<agency>")`.
  - The 12 AshOban triggers get their actor from the persister.
  - `Metrics.refresh_all_metrics/1` uses a system actor for its own calls.
  - `BackfillBreachData.perform/1` builds `system("oban:backfill")`.
- Deep calls that don't take the actor yet are 4c's (D5 b).

**Out:** the login retirement (4b); the actor sweep and the flip to `:by_default` (4c, if D5 b); `admin_gate.ex`, nginx and oauth2-proxy (step 8); release resources (step 6); the hub-JWT tenant actor (step 7); `:agent` actors (phase 5); the frontend.

**Image roles:** both. **Cross-service:** none in 4a.

## Tests (named)

- **`test/ehs_enforcement/admin/actor_test.exs`:** `admin/1` and `system/1` build; `new/1` with `:tenant` raises.
- **`test/ehs_enforcement/admin/policies_test.exs`** (admin image): for each of the 16 resources (listed in the test's `@resources`), the primary read and one write:
  - allowed with `admin("tester")`;
  - allowed with `system("test")`;
  - forbidden with a hub-shaped map `%{org_id: _, role: :member}`;
  - forbidden with a hand-built `%Admin.Actor{login: "x", role: :tenant}`;
  - forbidden with `authorize?: true` and no actor.
- **`test/ehs_enforcement/admin/tenant_read_test.exs`** (`@moduletag :tenant_only`): in the tenant image, reads of the 7 with no actor are allowed; a write with no actor is forbidden; a read with a hub-shaped actor is forbidden; and `MatchReview` and `ScrapeSession` reads with no actor are forbidden.
- **`test/ehs_enforcement_web/plugs/admin_stand_in_test.exs`:** it sets `admin("test-admin")`; with the key nil it sets nothing.
- **`test/ehs_enforcement_web/controllers/api/forbidden_test.exs`** (admin): with the stand-in disabled (the key set to nil for the test), `GET /api/cases/:id` and `PATCH /api/agencies/:id` return 403 with `{"success": false, "error": "forbidden"}`.
- **`test/ehs_enforcement/admin/oban_actor_test.exs`:**
  - `lookup(nil)` gives `system("oban")`, and `store/lookup` round-trips an admin actor;
  - the Metrics `:scheduled_refresh` trigger runs (`Oban.Testing` `perform_job`);
  - `BackfillBreachData.perform/1` runs.
- **`test/ehs_enforcement_web/controllers/api/match_reviews_controller_test.exs`:** approve, skip and flag write `reviewed_by_login == "test-admin"`.
- **Existing tests:** under D5 (b) the 625 test calls pass no actor, so with `:when_requested` they aren't authorised and keep working. HTTP tests get the stand-in actor. There's **no `authorize?: false` in fixtures.**

## Runs that write (each Jason's go)

1. `mix ash.codegen` for the match-review migration.
2. `mix ash.migrate` on the dev DB, after a backup.
3. Rebuilding the test DB.
4. The dev check (pass rule 6) starts a 1-page HSE scrape, which writes to the dev DB.
5. The push at close.

## Dependencies

- ✅ `2026-11-29-admin-split-archival` (step 3b, closed, success)

## Parking list

- 4b: retire the local login (D4). Now pending session `2026-11-29-admin-split-retire-login`.
- 4c: the actor sweep through 74 lib and 46 test files, and the flip of the admin image to `:by_default` (D5 b). Now pending session `2026-11-29-admin-split-actor-sweep`.
- Finding 10 (the Metrics Oban trigger): already #22 and pending session `2026-11-28-metrics-refresh-trigger`.
- Finding 14 (no DNS for `resources.hse.gov.uk`): already #23 and pending session `2026-11-28-hse-host`.

## Plan review (Fable, 2026-11-29)

Report: `.claude/reviews/2026-11-29-admin-split-step-4-plan.md`.

| # | Sev | Finding | Triage | Where it went |
|---|---|---|---|---|
| 1 | Blocker | The published-resource policy shape contradicted itself | Take | Two fragments, exact DSL |
| 2 | Blocker | The Oban actor was undecided and misnamed (`AshOban.ActorPersister`; `lookup(nil)` for scheduled jobs) | Take | D2: `lookup(nil)` gives `system("oban")`, the config line, no `AshObanInteraction` bypass |
| 3 | Blocker | Match-review writes break (`reviewed_by_id` non-nil; `:reviewed_by` load) | Take | `reviewed_by_login` in 4a, nilable arguments, the load dropped, a test |
| 4 | Blocker | The existing-test strategy was left to the reviewer | Take | Ash 3.7 has no process actor (fact). D5 decides: (b) leaves the tests alone under `:when_requested`, (a) edits 46 files. Never `authorize?: false` in fixtures |
| 5 | Major | Steps went red mid-way; no files | Take | Plumbing before fragments (todo 5 last); files named |
| 6 | Major | Forbidden response and "stand-in disabled" undefined | Take | 403 JSON shape and helper; the nil-key switch; `forbidden_test.exs` |
| 7 | Major | Stand-in outside dev and test (`plug_init_mode :runtime`) | Take | No raise; the key is absent in prod; the router adds the plug only in the admin image; prod Forbidden until step 8 is accepted |
| 8 | Major | Resource counts were wrong | Take | 20 in lib, 16 in scope, named |
| 9 | Major | The AshEvents check was left to the builder | Take | Event gets `Policies`; AshEvents' `authorize?: false` is listed in pass rule 4 |
| 10 | Major | The struct can't refuse `role: :tenant` | Take | Constructors, `new/1` raises, policies match exact roles, a test |
| — | View | D1–D4 | Agreed, with conditions | 4a owns the match review; the remaining bypasses are listed; D3 is nil-only, step 7 extends it; D4 has a back-fill fallback |

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Info | Ash 3.7 | Under `:when_requested`, `Keyword.has_key?(opts, :actor)` decides (`deps/ash/lib/ash/actions/helpers.ex:390`). So an explicit `actor: nil` is still authorised, and refused. That's what makes the no-actor 403 and the policy tests possible in the admin image | Fact | none needed |
| 2 | Minor | router | Deviation: there's no new `:admin_api` pipeline. The stand-in is compiled into `:api` when the role is admin (`if @admin_image?`), because the shared read scopes use `:api` too. Same effect, less router churn; the tenant image's `:api` is unchanged | Fixed | `router.ex` |
| 3 | Minor | 403 | Deviation: about 80 controller error clauses fall through to a generic 500, so the 403 isn't a per-controller helper. `Plugs.RequireAdminActor` runs after the stand-in in `:api` (admin image) and `:admin_sse`, and refuses any request without an admin actor: 403 `{"success": false, "error": "forbidden"}`, logged without header values (§4.6 "Any failure is a 403"). Over HTTP only an `Admin.Actor` can be set, so policy refusals can't arise there; policies stay the inner check and are tested directly | Fixed | `plugs/require_admin_actor.ex` |
| 4 | Minor | match reviews | Deviation: the three `reviewed_by_id` arguments are removed, not made nilable. `Changes.SetReviewer` sets `reviewed_by_login` from the actor, and the code interfaces lose that argument. The response keeps `reviewed_by` as `{id, email}`: the login for new reviews, the User for old ones (its read policy is `always()`). `reviewed_by_login` is added, so the frontend isn't changed; 4b switches the page to the login | Fixed | `offender_match_review.ex`, `set_reviewer.ex`, migration `20261129105823_add_reviewed_by_login` (codegen, no prefix) |
| 5 | Info | SSE | `ScrapingSSEController` makes no Ash call (PubSub only); its pipeline only sets and requires the actor | Fact | none needed |
| 6 | Info | entry points | The six positional coordinators default a nil actor with `Admin.Actor.or_system(actor, "scrape:<agency>")`; the five opts coordinators and `ScrapeCoordinator.start_scraping_session/1` (which the 11 scrape triggers call) use `put_default/2`. The ScrapingController task passes the request's admin actor. `refresh_all_metrics` and `BackfillBreachData` run as `system("metrics:refresh")` and `system("oban:backfill")`. Mix tasks are left to 4c: under `:when_requested` they run unauthorised, as today | Fact | `admin/actor.ex`, `scraping/api/*_coordinator.ex`, `scrape_coordinator.ex`, `metrics.ex`, `backfill_breach_data.ex` |
| 7 | Major | Ash 3.7 | A soft destroy (ash_archival) is always authorised under `:when_requested`: `Destroy.run` calls `for_destroy(..., actor: opts[:actor])` (`deps/ash/lib/ash/actions/destroy/destroy.ex:24`), so the `:actor` key exists even when the caller passed none, and a nil actor is refused. An explicit `actor: nil` behaves the same. Hit: `Offender :sync_and_merge_duplicates` archived its duplicates with no actor | Fixed | `offender.ex`: the merge's inner get and destroy use its own actor, or `system("offender:merge")` |
| 8 | Minor | tests | 47 admin failures on the first run, all from finding 7 or from a test-made actor: the archival fixtures (`archive!`, one `Ash.destroy`); the EA notice and MCA processor tests passing `nil` (the coordinators now pass a system actor); a local `User` (prefiltering test) and `%{role: :admin}` (domain test) as the actor. Each now passes `Admin.Actor.system("test")` or `admin(..)`, never `authorize?: false`. 2nd run: 1,137 passed, 0 failures | Fixed | `test/support/archival_fixtures.ex` and 5 test files |
| 9 | Major | match reviews | Bugs from before this session, found by the new controller test; these endpoints had no test. (a) Approve's `after_action` set `company_registration_number` through `Offender :update`, which doesn't accept it (`NoSuchInput`), so approve never succeeded. (b) Approve, skip and flag serialised a review with `:offender` not loaded, so they crashed after the write (500). (c) The approve call passed a keyword list as the positional company number | Fixed | `offender_match_review.ex` (forced attribute, as the merge does); controller: `load: [:offender]`, positional number |
| 10 | Major | Oban | Bug from before this session: `Metrics :weekly_metrics_refresh` is a record trigger on a **create** action. The worker's authorised read (as `system("oban")`) works, then AshOban fails: "The first argument of `Ash.Changeset.for_create/2-4` must be a resource module". `:scheduled_refresh` also adds an error on success (`metrics.ex`). So the weekly refresh has never run from Oban. Not the actor, so not the stop. The Oban test checks the persister and `BackfillBreachData` instead | Parked: already #22 and pending session `2026-11-28-metrics-refresh-trigger` | none in 4a |
| 11 | Info | checks | Admin 1,193 passed (1,137 plus 56 new), 0 failures; tenant 36 passed (31 plus 5), 0 failures. `ash.codegen --check` clean; format clean. Compile warnings: 38 at HEAD and 38 in the tree, identical (a HEAD worktree compile, compared). Credo on the 77 changed files, without the `SpaceAroundOperators` check that crashes under 1.20: 1 issue in new code (`actor.ex`, a string sigil), fixed; 21 more in code from before this session | Fact | none needed |
| 12 | Blocker | dev check | **Stop rule hit.** Dev: backup `sertantai_enforcement_dev_20261129_112347_pre4a.dump` (44 table-data entries, sha256), `mix ash.migrate` (`reviewed_by_login` in workbench and public). GET case and no-op PATCH agency 200. The 1-page HSE scrape (session `9161f1cb…`) went to `failed` before page 1: `RateLimiter` → `ScrapingConfig.get_active_config/1` forwards `actor: Keyword.get(opts, :actor)`, an explicit nil, which `:when_requested` authorises and refuses (finding 1). The pattern is in 32 lib files, 64 sites. Fixing all of them exceeds the ~40-file stop. Options A, B and C are in the addendum; Jason directed a plan-reviewer second opinion | Fixed: option A, narrowed, with the 20 guards converted too (Jason, after the review) | `Admin.Actor.opts/1` (nil gives `[]`); see 13 |
| 13 | Info | actor | `Admin.Actor.opts/1` replaces the inline `if actor, do: [actor: actor], else: []` at 20 sites (`unified_case_processor`, `enforcement.ex:811`, `tiered_matcher`, the EA and HSE `case_processor`s) and the unguarded forwards at 27 more: `scraping_config.ex` (207, 211, 288, 307, 338), the 12 agency processors' `Ash.create`, the EA notice processor (2), MCA (2), `case.ex:414`, `hse/case_processor` duplicate read, `agencies/hse.ex` (2). Left alone: the agency param maps (not Ash calls), metrics and backfill (always a system actor), the LegislationMatcher keyword pass-through (guarded downstream), a notification struct. One idiom for 4c to grep. The EA notice and MCA processor tests go back to `nil` (HEAD), so 12 tests cover the unthreaded path; `unthreaded_actor_test.exs` and 2 `actor_test` cases are new. Admin 1,199 passed, tenant 36, 0 failures | Fixed | 25 lib files |
| 14 | Minor | dev check | The rerun (session `90c2565d…`) completed under the admin actor: config read, the session created, set running and completed. But `resources.hse.gov.uk` has **no DNS** (`nxdomain`; `www.hse.gov.uk` and github.com resolve), so 0 pages were fetched. An outside outage, not 4a: before 4a it would fail the same way. With the stand-in nil and Phoenix restarted, `GET /api/cases/:id` and `PATCH /api/agencies/:id` gave 403 `{"success": false, "error": "forbidden"}`, and the agency was unchanged. Config restored; Phoenix stopped (it wasn't running at start) | Parked: already #23 and pending session `2026-11-28-hse-host` (NXDOMAIN since 2026-11-28); 4a's scrape path is covered by the tests | none |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| 2026-11-29 | Explore ×3 | Opus | Map the current auth, the resources and actors, and the test auth helpers | 207,494 | Facts for the plan |
| 2026-11-29 | plan-reviewer | Fable | Review the step 4 draft plan, with views on D1–D4 (Jason asked) | 64,960 | 4 Blockers, 6 Majors; all taken; led to D5 |
| 2026-11-29 | plan-reviewer | Fable | Second opinion on the explicit-nil stop (addendum A, B or C), at Jason's direction | 62,305 | 3 Blockers, 4 Majors, 1 Nit; favours A, narrowed (about 25 sites, not 64); `.claude/reviews/2026-11-29-admin-split-step-4a-explicit-nil.md` |

## Outcome

**Success, with one caveat on pass rule 6** (an outside DNS outage, #23). The code, the docs and this doc are committed separately (see the git log). Decision doc v1.8; CLAUDE.md has the actor rule.

Pass rule:
1. **PASS:** `actor_test.exs` (8) and `policies_test.exs`: all 16 resources, admin and system allowed; hub-shaped, a hand-built `:tenant` and nil refused; a no-actor `authorize?: true` read forbidden.
2. **PASS:** `tenant_read_test.exs` (5) in the tenant run.
3. **PASS:** `admin_stand_in_test.exs`, `forbidden_test.exs`, `oban_actor_test.exs` and `match_reviews_controller_test.exs` (4), plus `unthreaded_actor_test.exs` (4, finding 12). Oban: the persister and `BackfillBreachData`; the Metrics trigger can't run at all (finding 10, parked).
4. **PASS:** every controller and entry point passes an actor (findings 2–6). Deep code passes `Admin.Actor.opts/1` (finding 13). Bypasses listed: AshEvents' event write, and the archival validations' counts.
5. **PASS:** admin 1,199 passed (≥ 1,137), 272 skipped, 29 excluded; tenant 36 passed (≥ 31); 0 failures. `ash.codegen --check` clean.
6. **PASS, with a caveat:** with the stand-in, GET case 200 and no-op PATCH agency 200; with it nil and Phoenix restarted, both gave 403 and the row was unchanged. The 1-page HSE scrape passed its authorised path (the session was created, set running and completed; the config read worked), but fetched 0 pages: `resources.hse.gov.uk` has no DNS (finding 14, #23). The first try failed on the explicit-nil read, which was the stop; option A was taken (finding 12).
7. **PASS:** format clean. No new compile warning: a HEAD worktree compile gives the same 38. Credo on the changed files found one issue in new code, fixed; the rest are in code from before this session (credo is advisory until #19).

Findings: 12 fixed or facts; 2 parked to pending sessions (10, 14). Dev DB: backup `~/Backups/sertantai-enforcement/sertantai_enforcement_dev_20261129_112347_pre4a.dump` (sha256), and the `reviewed_by_login` migration in both schemas. Two scrape sessions were written (`9161f1cb…` failed, `90c2565d…` completed with 0 pages).

Docs: `docs-dev/architecture/admin-production-split.md` v1.8 (header, §4.6, §6 row 4) and CLAUDE.md "Actors and policies". No `/api` route or response shape changed, except the new 403. The cross-repo follow-up is step 8 (the gate, nginx, oauth2-proxy), already planned.

What's next: 4b (retire the login) or 4c (the actor sweep); either can go first.
