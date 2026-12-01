---
session: Admin split step 4c (actor sweep and strict authorisation)
type: feature
status: closed
opened: 2026-11-29
closed: 2026-11-29
plan: .claude/plans/2026-11-29-admin-split-actor-sweep.md   # approved 2026-11-29
issue: "#18"
depends_on: [2026-11-29-admin-split-policies]
outcome: success
summary: >
  Every admin-image Ash call now carries a real actor: threaded from the request,
  or defaulted at the entry point to a system actor. Both images authorise
  :by_default, Admin.Actor.opts/1 is gone, and both roles are green locally and in CI.
  The dev check found no Forbidden; it also found the Oban triggers have never
  worked (#22) and that scrapes exhaust the DB pool (#26), both pre-existing.
decisions:
  - what: test helper test_actor/0 (Actor.system("test")), imported by DataCase, ConnCase and the archival fixtures; explicit actor on every call
    why: Jason's pick at planning; keeps each call's authorisation visible
    result: "about 60 test files changed; no authorize?: false in tests"
  - what: scrape-session bookkeeping (ScrapeSession, ProcessingLog) runs as the agency's system actor, not the caller's
    why: the session belongs to the scrape, whoever started it; the agencies' internals had no actor to thread
    result: session_actor/0 in each of the 9 agency modules
  - what: deep functions require the actor (no nil default); opts-style domain helpers take it as an :actor opt
    why: removing the nil defaults made the compiler name every caller that skipped the actor
    result: 212 actorless sites in 54 lib files fixed, under the ~60-file stop
  - what: two code commits, not three (threading of lib and tests together, then the flip)
    why: the threading changes lib signatures, so lib alone can't be green
    result: 3f6fcbf8 (green on :when_requested), 4a097ddb (the flip)
  - what: the dev check ran each Oban trigger's action directly as system("oban") instead of firing the triggers
    why: every trigger fans out one crashing job per record (#22); firing them would enqueue ~180k discarded jobs
    result: no Forbidden; the trigger breakage parked to #22
lessons:
  - Ash.Changeset.for_* must get the actor too; an actor passed only to Ash.create/update leaves context.actor nil inside changes.
  - "@moduletag :skip files still compile, so CI's mix test --warnings-as-errors fails on undefined calls the local run doesn't flag: grep skipped files when changing an arity."
  - Sourceror rewrite scripts keyed on a bare function name (find) also patch Enum.find and Floki.find; key on the module.
  - Check oban_jobs history before firing AshOban triggers in dev; record triggers on create actions fan out per record.
artifacts:
  - config/config.exs
  - lib/ehs_enforcement/admin/actor.ex
  - lib/ (62 files threaded; see 3f6fcbf8)
  - test/support/test_actor.ex
  - test/ (about 60 files), test/ehs_enforcement/admin/unthreaded_actor_test.exs
  - CLAUDE.md
  - docs-dev/architecture/admin-production-split.md (v1.10)
  - .claude/plans/2026-11-29-admin-split-actor-sweep.md
enables:
  - admin split step 5
  - "#22 (Oban triggers), #26 (DB pool during scrapes)"
---

# Session: Admin split step 4c, actor sweep and strict authorisation (CLOSED)

## Problem

Step 4a (`2026-11-29-admin-split-policies`, D5 b) left the admin image's domains on `authorize :when_requested`. Requests and entry points pass an actor, but deep calls don't receive one, so they aren't checked:
- `Admin.Actor.opts(actor)`: 45 sites in 21 lib files;
- actorless Ash calls: about 40 lib files;
- about 40 test files.

4c threads a real actor through all of them and flips the admin image to `:by_default`, so a call without an actor is refused.

Plan: `~/.claude/plans/greedy-wobbling-yao.md`, approved 2026-11-29. Jason's picks: an explicit test helper (`test_actor/0`); one session with staged commits.

## Todo

- ✅ Plan: measure the worklist (local `:by_default` flip, admin suite, plus a grep of untested entry points); record it in the doc
- ✅ Build: thread the actor through lib (entry points, processors, `Actor.opts` → `actor:`); archival validations commented and nil-safe; green on `:when_requested`
- ✅ Build: `test_actor/0` helper; the tests pass actors; both roles green
- ✅ Build: flip the admin image to `:by_default`, delete `Actor.opts/1`, rewrite `unthreaded_actor_test`; both roles green
- ✅ Build: docs (CLAUDE.md, `admin-production-split.md`)
- ✅ Verify: push (Jason's go), both CI test jobs green (run 46306407876 on 822f4351, after Finding 4)
- ✅ Verify in dev: a scrape per reachable regulator, the Oban triggers (Jason's go): no Forbidden; the triggers themselves can't run (Finding 6, #22)
- ✅ Close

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

- Cleared at close: the one item became Finding 10.

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Medium | `enforcement.ex` `sync_and_merge_offenders`, `offender_match_review.ex`, 14 processors and controllers | Changesets were built with `Ash.Changeset.for_*` without the actor, and only `Ash.update/create` got it. So the change's `context.actor` was nil: under `:by_default` the offender merge failed to load its duplicates (Forbidden). | Fixed | Every changeset is built with `actor:` (3f6fcbf8) |
| 2 | Low | `legislation_matcher.ex` | A legacy clause of `find_or_create_legislation/4` turned a nil actor into `[]` and dropped it. `Enforcement.find_or_create_legislation` and the EA notice processor passed no actor at all, so the EA notice offences were never linked under `:by_default`. | Fixed | The clause was removed; the actor is threaded through `process_ea_legislation/2` and `find_or_create_ea_legislation/2`, and the domain helpers take `opts` (3f6fcbf8) |
| 4 | Low | CI, `enforcement_test.exs` | The first push's `Test admin` and `Test tenant` had 0 failures but exited 1: `--warnings-as-errors` caught 5 calls to the removed `check_existing_notice_regulator_ids/2` in a `@moduletag :skip` module, which the local run hides | Fixed | `test_actor()` added (aa005033) |
| 5 | Medium | `case.ex`/`notice.ex` `update_offender_agencies` after-action | Pre-existing. The after-action `spawn`s a process per record; a scrape of 60 notices exhausts the DB pool ("connection not available and request was dropped from queue", 29 in the dev run). Dev: 3 SEPA penalties not saved, the offender-agency updates dropped, and FRA's session left `running` (its final update failed). Not authorisation | Parked: #26 | none in 4c |
| 6 | Major | AshOban triggers (all 12) | Pre-existing, broader than 4a's Finding 10. Every trigger is a record trigger on a **create** action: the scheduler reads every record and enqueues one worker per record (dev history: 46,110 `ScheduledScrapeHse` workers, 6,585 each for Deep and NRW, 4,410 for FRA), and every worker is discarded with "first argument of `Ash.Changeset.for_create/2-4` must be a resource module". No scheduled scrape has ever run from Oban. So the dev check ran each trigger's action directly as `Actor.system("oban")`, as the worker would | Parked: #22 (commented 2026-11-29) | none in 4c |
| 7 | Medium | `case.ex` `:scrape_hse_cases`, `:scrape_hse_cases_deep` | Pre-existing (since 2025-08-13). The actions pass a map to `ScrapeCoordinator.start_scraping_session/1`, which calls `Keyword.get` on it: `FunctionClauseError` | Parked: #22 (commented) | none in 4c |
| 8 | Medium | `agencies/ea.ex` (scheduled path), `agencies/opss.ex` | Pre-existing. ScrapeSession's `agency` accepts `hse, ea, sepa, nrw, fra, mca, orr, caa`. The EA scheduled path writes `:environment_agency` and OPSS writes `:opss`, so both fail before scraping. The actor reached the create (`system("scrape:ea")`); validation refused it, not the policy | Parked: #22 (commented) | none in 4c |
| 9 | Info | 11 `@moduletag :skip` test files | They still make actorless calls (e.g. `case_test.exs` 26, `workflows_integration_test.exs` 25). Un-skipping any of them needs `test_actor()` | Fact | none |
| 10 | Info | `enforcement.ex` | `change_case_for_scraping/3` and `change_case_for_airtable_sync/3` have no lib callers, only `enforcement_domain_test.exs`; the Airtable sync they served was removed in Nov 2025 | Dropped: too small for a session or issue; remove when `enforcement.ex` is next cleaned up | none |
| 3 | Low | `no_live_children.ex` | (CI session's Finding 3) "Comparing values with nil" warnings for a record with no id | Fixed | Returns 0 for a nil id (3f6fcbf8) |

## Detail

- **Worklist (todo 1):**
  - Admin suite with the admin image flipped to `:by_default` locally: 339 of 1,200 failed, in 36 test files.
  - After `test_actor()` was added to those files' direct Ash and domain calls (a Sourceror script, `actor: test_actor()` appended), 182 still failed, mostly where tests call lib functions whose actor defaults to nil.
  - A Sourceror report on lib found 212 actorless Ash/domain call sites in 54 files, under the stop's ~60. Top: `enforcement.ex` 20, `offender.ex` 11, `agencies/hse.ex` 10, the ORR/MCA AI processors, and two mix tasks.
  - Deep `actor \\ nil` defaults were removed from the processors, so the compiler names callers that skip the actor. Coordinators keep `or_system`.
- **Strict runs:** 339 → 182 → 173 → 35 → 22 → 4 → 0 failures. Final: admin 1,200 passed, tenant 37 passed, both `:by_default`.
- **Decisions (mine, inside the plan):**
  - Scrape-session bookkeeping (ScrapeSession, ProcessingLog) runs as the agency's system actor (`session_actor/0` → `system("scrape:<code>")`), not the caller's: the session belongs to the scrape, whoever started it.
  - The domain helpers that already took `opts` (`search_legislation_fuzzy`, `get_legislation_stats`, `preview_offender_merge`, `sync_and_merge_offenders`, `find_or_create_legislation`, the EnrichmentValidation calculations, `generate_enrichment`) take the actor as an `:actor` opt; the processors and matchers take it positionally and require it.
  - **Commits:** two instead of the planned three. The threading changes lib signatures, so lib without the tests isn't green; lib and tests went in together (3f6fcbf8), green on `:when_requested` with an interim `unthreaded_actor_test` without the two strict-only tests. The flip followed (4a097ddb).
- **Checks:** `mix format --check-formatted` is clean. Compile warnings were compared with HEAD in a worktree: there are none new in a changed file. Credo on the 62 changed lib files gives the same 52 issues before and after; the pre-commit credo hook still crashes under 1.20 (#19, advisory).
- **Dev check (Jason's go, 2026-11-29 20:01–20:21):**
  - Backup first: `~/Backups/sertantai-enforcement/sertantai_enforcement_dev_20261129_200151_pre4c_dev_check.dump` (35 MB, 38 table-data entries, sha256 `e8bf0d3ee994390c…`). DB `sertantai_enforcement_dev`, volume `sertantai-enforcement_postgres_data`.
  - Phoenix was started for the check (`--sname enfdev`) and stopped by its port's PID afterwards (it wasn't running at start).
  - Through `POST /api/scraping/start`, as the stand-in `admin("dev-admin")`: SEPA completed (60 created; Finding 5 lost 3), EA cases for Nov 2026 completed with 0 records (EA publishes late), and EA cases for Oct–Nov 2023 completed (9 created, 1 duplicate `case_reference`).
  - The 12 trigger actions run directly as `system("oban")` (Finding 6):
    - completed: NRW (2 cases), CAA prosecutions (7 exist), ORR (none for 2026), MCA 2025 (1 exists; 2026 isn't a valid year), SEPA (3 created), CAA undertakings (none), FRA (71 notices; the session is stuck at `running`, Finding 5), Metrics `scheduled_refresh` (51 periods);
    - failed for pre-existing reasons: HSE and HSE deep (Finding 7; the host also has no DNS, #23), EA and OPSS (Finding 8).
  - **0 `Forbidden` lines in the dev log.**
  - Rows written: EA 9 cases, NRW 2 cases, SEPA 63 notices, FRA 71 notices.
- **Pass rule so far:** 1 ✅, 2 ✅, 3 ✅ (only the two commented validations), 4 ✅ (`unthreaded_actor_test`), 5 local ✅; CI's first push failed on Finding 4, fixed in aa005033 (not yet pushed), 7 ✅ for authorisation (no Forbidden; every regulator's path reached its validation or the site), with the triggers' own breakage parked (Findings 5–8), 6 ✅ (`populate_offender_agencies`, `evaluate.create_test_dataset` and `scrape_ea_notices` pass system actors and `mix help` lists them; `evaluate.ai_models` makes no Ash calls; `populate_legislation_aggregates` is raw SQL that already filters archived rows), 8 ✅.

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| — | none | — | No agents were called this session (logs were read directly) | — | — |

## Outcome

**Success.** Every admin-image Ash call carries a real actor, and both images authorise `:by_default`. Commits: 3f6fcbf8 (threading), 4a097ddb (the flip and docs), aa005033 (CI Finding 4), plus the session commits; all pushed.

Pass rule:
1. **PASS:** `unthreaded_actor_test` asserts Enforcement, Scraping, Configuration and Events are `:by_default`.
2. **PASS:** `grep -rn "Actor.opts" lib test` finds nothing; `opts/1` and its test are deleted.
3. **PASS:** no `authorize?: false` in `test/`; in `lib/` only `no_live_children.ex` and `no_archived_parents.ex`, each commented.
4. **PASS:** an actorless `Ash.read(Case)`, and one with `actor: nil`, give `Ash.Error.Forbidden`.
5. **PASS:** locally admin 1,200 passed and tenant 37 passed (re-run at close). CI run 46306407876 on 822f4351: `Test admin` and `Test tenant` green. The first push failed on Finding 4, fixed in one round. Frontend Quality and Code Quality fail as before (baseline, #19).
6. **PASS:** `populate_offender_agencies`, `evaluate.create_test_dataset` and `scrape_ea_notices` pass system actors, and `mix help` lists them. `evaluate.ai_models` makes no Ash calls; `populate_legislation_aggregates` is raw SQL that filters archived rows.
7. **PASS for authorisation, with the triggers parked.** The dev scrapes wrote rows (EA 9 cases, NRW 2, SEPA 63 notices, FRA 71) with 0 Forbidden in the log. The Oban triggers themselves can't run (Finding 6), so each trigger's action ran directly as `system("oban")`; the failures that remain predate this session (Findings 5, 7 and 8, on #22 and #26).
8. **PASS:** format clean; no new compile warning in a changed file (compared with HEAD); credo on the 62 changed lib files has the same 52 issues before and after. CLAUDE.md and `admin-production-split.md` (v1.10) are updated.

Findings: 5 fixed (1–4 and 3), 4 parked (5 to #26; 6–8 to #22, commented), 1 fact (9), 1 dropped (10). None contested.

Docs: CLAUDE.md ("Actors and policies": both images `:by_default`, how the actor is threaded, `test_actor()`) and `docs-dev/architecture/admin-production-split.md` (v1.10, D5, §4.6 and the §6 step 4 row). Cross-service: none; auth, the hub and nginx are untouched.

Knowledge: none. No hub knowledge topic covers enforcement's internal authorisation.

Dev DB: the backup `sertantai_enforcement_dev_20261129_200151_pre4c_dev_check.dump`; the scraped rows above. One FRA scrape session is left at `status: running` (Finding 5).
