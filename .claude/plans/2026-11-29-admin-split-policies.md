# Plan: Admin Split, Step 4a (Admin Actor and Policies)

**Type:** `feature` · **Issue:** #18 step 4 · **Depends on:** step 3b (`2026-11-29-admin-split-archival`, closed, success)
**Plan review:** Fable `plan-reviewer`, 2026-11-29, at Jason's request: 4 Blockers and 6 Majors, all taken (see the triage at the end). The report is saved to `.claude/reviews/2026-11-29-admin-split-step-4-plan.md` at session start.

## Context

Decision doc §4.6 ("The actor comes before the gate") gives step 4 four parts:
- an `EhsEnforcement.Admin.Actor`;
- policies on every admin resource, and `actor:` on every admin Ash call;
- a stand-in plug for dev and test (step 8 swaps in `admin_gate.ex` behind nginx and oauth2-proxy, and the policies don't change);
- retiring the local GitHub login and dropping `users`, `tokens` and `user_identities`.

§6 row 4's pass rule is met when 4b closes.

**Aim (4a):** every request into the admin image carries an `Admin.Actor`, every resource has policies that accept only admin or system actors (plus anonymous reads of published data in the tenant image), and background work runs as a named system actor.

## Facts (2026-11-29: three Explore passes and the Fable review)

**Nothing protects the admin API today.**
- `require_admin_user` (`plugs/auth_helpers.ex:54`) is used by no route.
- Admin scopes run on the plain `:api` pipeline (`router.ex:34-37`), and the SSE route has no pipeline (`:186-189`).
- Only `Accounts.User` has policies.

**Resources: 20 in `lib/`.**
- Enforcement (10): Case, Notice, Offender, Offence, Legislation, Agency, Metrics, OffenderMatchReview, Enrichment, EnrichmentValidation.
- Scraping (4): ScrapeSession, ProcessingLog, ScrapedCase, ScrapeRequest (no data layer).
- Configuration (1): ScrapingConfig.
- Events (1): Event.
- Consent (1): ConsentSettings.
- Accounts (3): User, Token, UserIdentity.

**4a covers 16: all but Accounts and ConsentSettings.** ConsentSettings is tenant-owned in `app` and served only by the admin `:browser` consent route. It's left for 4b. Breach and Violation don't exist, and the release resources are step 6.

**The size of "an actor on every call":**
- **lib:** 230 direct `Ash.*` calls in 74 files, plus 53 domain code-interface call sites, 6 of which pass an actor. Areas:
  - controllers: about 39 calls;
  - scrapers and agencies: about 100;
  - the Enforcement domain and resources: about 51;
  - mix tasks: 16;
  - the backfill worker: 9.
- **Tests:** 625 `Ash.*` or `Enforcement.*` calls in 46 files.
- **Ash 3.7.6 has no process-level actor.** `Ash.PlugHelpers.set_actor/get_actor` work on a conn only (`deps/ash/lib/ash/plug_helpers.ex:42,81`). So a "default actor" in `DataCase` isn't possible; each call must pass one.

**Oban:**
- 12 AshOban triggers (Case 8, Notice 3, Metrics 1), and one plain worker, `BackfillBreachData`.
- The behaviour is `AshOban.ActorPersister` (`deps/ash_oban/lib/actor_persister.ex:5`): `store/1` and `lookup/1`.
- Scheduler-inserted jobs store no actor (`deps/ash_oban/lib/ash_oban.ex:658`), so `lookup(nil)` decides the actor for every scheduled job, and it can't know which trigger it's serving.

**AshEvents writes its event row with `authorize?: false`** (`deps/ash_events/lib/events/action_wrapper_helpers.ex:159,172`). It's a library bypass that we can't remove.

**Domains** take `authorization do authorize :always | :by_default | :when_requested; require_actor? … end` (`deps/ash/lib/ash/domain/dsl.ex:58-79`). The default is `:by_default`.

**Match reviews:**
- `reviewed_by_id` is `allow_nil? false` on `approve_match`, `skip_match` and `flag_for_later` (`offender_match_review.ex:166,210,228`).
- The controller passes `current_user.id` (`match_reviews_controller.ex:92,131,169`) and loads `:reviewed_by`, a User (`:52`).

**Controllers** have no Forbidden clause. For example, `cases_controller.ex:22-35` falls through to "Failed to load case".

**`plug_init_mode` is `:runtime` in dev, test and prod** (`config/*.exs`). So a raise in a plug's `init` would fire on every request, not at boot.

## Decisions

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

## 4a design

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

## Todos (phases of `feature`)

- ⬜ Build: `Admin.Actor`, the checks, both fragments, domain authorisation by role, the stand-in and the `:admin_api` and `:admin_sse` pipelines
- ⬜ Build: the Forbidden 403 helper and the match-review `reviewed_by_login` (migration)
- ⬜ Build: actor in every controller (files above)
- ⬜ Build: background entry points (ScrapingController's task, the coordinators, the AshOban persister, metrics refresh, backfill)
- ⬜ Build: fragments on the 16 resources. These come **after** the plumbing, so each step stays green
- ⬜ Test: the named tests; both roles green
- ⬜ Verify in dev (pass rule 6); Report: decision doc v1.8 (§4.6, D1–D5, the 4b and 4c stubs), CLAUDE.md (the actor rule), the 4b and 4c pending session stubs
- ⬜ Close

## Agents

- `plan-reviewer` (Fable): run 2026-11-29 at Jason's request; triaged below.
- `summariser` (Haiku): long test output.

## Runs that write (each needs Jason's go)

1. `mix ash.codegen` for the match-review migration.
2. `mix ash.migrate` on the dev DB, after a backup.
3. Rebuilding the test DB.
4. The dev check (pass rule 6) starts a 1-page HSE scrape, which writes to the dev DB.
5. The push at close.

## Time box

One working day. If the controllers and entry points take most of it, suspend before todo 5.

## Plan review triage (Fable, 2026-11-29)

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
