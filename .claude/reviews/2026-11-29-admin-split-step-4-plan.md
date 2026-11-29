# Plan review: admin split step 4 (draft plan)

- **Reviewer:** `plan-reviewer` (Fable), fresh context, given only the plan path and the four open decisions.
- **Standard:** `.claude/review-standards/plan.md`.
- **Date:** 2026-11-29. **Target:** the draft of `~/.claude/plans/greedy-wobbling-yao.md` (repo copy at close: `.claude/plans/2026-11-29-admin-split-policies.md`).
- **Triage:** in the plan's "Plan review triage" and the session doc. All findings taken.
- **Verified by the main session:**
  - Ash 3.7.6 has no process-level actor (`deps/ash/lib/ash/plug_helpers.ex` only);
  - 230 `Ash.*` calls in 74 lib files, and 625 calls in 46 test files (grep). This led to the new D5.

### 1. Published-resource policy shape contradicts itself — Blocker
- **Where:** "4a design", Policies.
- **Finding:** the plan shows a separate `policy action_type(:read)` block, then says it isn't a separate block. The `policy always()` block lives in the fragment, so a resource can't add a check to it.
- **Fix:** pick one: a second fragment for the seven published resources, or `TenantPublicRead` inside the single policy, testing the action type and role itself. Write the exact DSL.

### 2. Oban actor mechanism undecided and misnamed — Blocker
- **Where:** D2; Plumbing.
- **Finding:**
  - `AshOban.PersistActor` doesn't exist; the behaviour is `AshOban.ActorPersister` (`deps/ash_oban/lib/actor_persister.ex:5`).
  - "Persister, or `AshObanInteraction`" is left as a choice.
  - Scheduler jobs store no actor (`deps/ash_oban/lib/ash_oban.ex:658`), so `lookup(nil)` decides everything and can't know the trigger. `source: "oban:scheduled_scrape_hse"` is unreachable.
- **Fix:** state what `lookup(nil)` returns, the `config :ash_oban, actor_persister:` line and its file, and whether the bypass stays.

### 3. Match-review writes break in 4a — Blocker
- **Where:** Plumbing, "4a writes nil there".
- **Finding:**
  - `reviewed_by_id` is `allow_nil?(false)` on all three actions (`offender_match_review.ex:166,210,228`).
  - The controller passes `current_user.id` (`match_reviews_controller.ex:92,131,169`) and loads `:reviewed_by` (`:52`), a User read under an `Admin.Actor`.
- **Fix:** either make the arguments nilable in 4a and name the resource edit, or move D4's `reviewed_by_login` into 4a. Say what happens to the `:reviewed_by` load.

### 4. Existing-test strategy left to the reviewer — Blocker
- **Where:** "4a tests", Existing tests.
- **Finding:** the choice is unmade, and about 49 test files call Ash directly.
- **Fix:** choose the `admin_actor/0` default in `DataCase` and `ConnCase`. `authorize?: false` in fixtures would hide the missing-actor failures D2 wants surfaced.

### 5. Steps go red mid-way and name no files — Major
- **Where:** Todos 2–4.
- **Finding:** policies land in todo 2 and plumbing in todos 3–4, so about 200 actor-less calls fail in between. The plumbing todos list no files.
- **Fix:** reorder plumbing before policies, or accept one red span explicitly. List the files per todo.

### 6. Forbidden response and "stand-in disabled" undefined — Major
- **Where:** Pass rule 6.
- **Finding:** "403 or `Forbidden`" is a choice. Controllers have no Forbidden clause: `cases_controller.ex:22-35` falls through to "Failed to load case". Nothing says how the stand-in is disabled.
- **Fix:** fix the status and body, the files that gain the clause, and the disable switch.

### 7. Stand-in outside dev and test — Major
- **Where:** Stand-in plug.
- **Finding:** `plug_init_mode` is `:runtime` in prod (`config/prod.exs:31`), so an init raise fires on every request, not at boot. The plan doesn't say whether the router plugs it in a prod build, or what the admin image does until step 8.
- **Fix:** state both. `:env` and `:admin_stand_in_login` are new keys; say so.

### 8. Resource counts wrong — Major
- **Where:** "Resources (22)"; "the 18 non-Accounts resources".
- **Finding:** the plan's own list sums to 20, matching `lib/`. Minus Accounts (3) and ConsentSettings leaves 16.
- **Fix:** list the resources by name in pass rule 1.

### 9. AshEvents check left to the builder — Major
- **Where:** Policies, "Check `deps/ash_events`".
- **Finding:** it's already answerable: the event write uses `authorize?: false` (`deps/ash_events/lib/events/action_wrapper_helpers.ex:159,172`). No stop is needed, but it's a bypass of the kind D2 rejects.
- **Fix:** put Event on the fragment, and add this to pass rule 4's exceptions.

### 10. Struct cannot refuse `role: :tenant` — Major
- **Where:** Actor.
- **Finding:** a `defstruct` literal doesn't validate values, so `%Admin.Actor{role: :tenant}` builds.
- **Fix:** name the constructor that raises, or drop the case.

## Views on D1–D4
- **D1:** agree with two sessions, provided 4a owns the match-review change above.
- **D2:** agree with the system actor. "No invisible bypass" isn't fully achievable: AshEvents and `AshObanInteraction` both bypass, so list them.
- **D3:** agree. Tenant loads stay inside the seven (`cases_controller.ex:14`, `offences_controller.ex:40,78`, `unified_data_controller.ex:152,165`). Decide now whether it allows only a nil actor: step 7's hub-JWT actor would otherwise be forbidden.
- **D4:** agree with login strings. `github_login` is nullable (`user.ex:25`) while `enrichment_validations.user_id` is `allow_nil? false`, so the back-fill needs a stated fallback. Keeping `consent_settings.user_id` matches the decision doc (`admin-production-split.md:287`).
