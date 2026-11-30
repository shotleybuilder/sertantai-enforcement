# Plan: Releases 6a, the draft, checks and approval (admin split step 6a, #18)

**Type:** `feature` · **Issue:** #18 (step 6, part a of 3) · **Session:** new, `.claude/sessions/2026-11-30-admin-split-releases-draft.md`
**Depends on:**
- steps 3a/3b (schemas, archival), 4a–4c (actor, policies) and 5 (frontend split), all closed;
- the spike `2026-11-28-admin-split-schema-spike` (its Finding 11: the `:publish` upsert action).

## Context

- §4.4 of `admin-production-split.md` defines releases, the only path for data from `workbench` to `public`. The lifecycle is draft, then checks, then approval, Publish and rollback.
- Jason split step 6 into 3 sessions (2026-11-30):
  - **6a (this session):** resources, draft, checks and approval;
  - **6b:** Publish with the metrics recompute, rollback and holds;
  - **6c:** the admin API, `/admin/releases`, and the first full release in dev.
- **Nothing writes to `public` in 6a.**
- **What I found:**
  - All seven published resources live in the `EhsEnforcement.Enforcement` domain (`enforcement.ex`), which is `:by_default`.
  - The six shared resources have `updated_at` and `archived_at`. Their FKs are:
    - Case and Notice point to agency and offender;
    - Offence points to case, notice and legislation;
    - nothing else links them (no join tables).
  - **No resource has an upsert.** The Publish `:publish` action belongs to 6b.
  - The admin-only policy fragment is `lib/ehs_enforcement/admin/policies.ex`.
  - `DuplicateDetector.find_duplicate_*` (`duplicate_detector.ex`) scans whole tables; offenders are capped at 500.
  - `OffenderMatchReview` has `status` and a `:pending_reviews` read.
  - `EnrichmentValidation` has no status, only `rating` 1–5.
  - Reading `public` from the admin image goes through the Publish pattern: `SET LOCAL search_path = public, extensions` in a `Repo.transaction`, then Ash reads with no loads or aggregates (§4.3).
  - The dev DB's `workbench` and `public` already differ: cases 7,208 vs 7,194, notices 48,028 vs 41,678.
  - `public.metrics` is empty.

**Aim:** a release can be drafted from `workbench`, checked, and approved (automatically or by a person) against a frozen, hashed batch.

## Approach

1. **Resources.** These go in `lib/ehs_enforcement/enforcement/releases/`, registered in the `Enforcement` domain, with the admin-only `policies.ex` fragment (admin and system actors; tenant and nil refused).
   - **`Release`** (`releases`):
     - `status`: draft | checking | checks_failed | awaiting_approval | approved | rejected | publishing | published | failed | rolled_back. The whole enum is built now; 6b uses the later states.
     - `watermark` (usec datetime) and `items_hash`.
     - `counts` and `check_results` (maps), plus `check_set_version`.
     - `sample_seed`, `approved_by_login` (`"auto"` or the admin's login), `approved_at`, `drafted_by_login`, and timestamps.
   - **`ReleaseItem`** (`release_items`):
     - `release_id`, `table`, `row_id`, `op` (upsert | delete);
     - `row` (the frozen JSONB copy) and its `sha256`;
     - `before_image` (nullable, filled in by 6b).
     - Unique on `[release_id, table, row_id]`.
   - **`ReleaseHold`** (`release_holds`):
     - `table`, `row_id`, `status` (active | cleared), `release_id` (the release that created the hold);
     - `cleared_by_login` and `cleared_at`;
     - `released_in_id` (nullable; 6b sets it at publish);
     - a `:clear` action that records the actor.
   - **Codegen:** `mix ash.codegen add_releases` (Jason's go). Then strip `prefix: "public"` from the new migration, and check it touches only the 3 new tables.
2. **The draft** (`Releases.Draft`; a `:draft` create action on `Release` calls it):
   - It refuses if a release is open (any status from draft to publishing).
   - **The watermark** is the newest `published` release's (nil means everything).
   - **For each of the 6 tables:**
     - read through `:read_archived` the rows where `updated_at > watermark`, plus the rows of holds that are cleared but not yet released;
     - minus the rows of active holds;
     - `op` is delete if `archived_at` is set, upsert otherwise.
   - **The frozen copy** is every attribute. Its sha256 is taken over a canonical encoding (sorted keys).
   - `items_hash` is the sha256 over the item hashes in `(table, row_id)` order.
   - **Items are written** in chunks with `Ash.bulk_create`.
   - **The release's watermark** is the newest `updated_at` among its items. Metrics aren't drafted.
3. **`Releases.Published`:** `with_published(fun)` runs `fun` inside a transaction after `SET LOCAL search_path = public, extensions`. The checks read `public` through Ash with it.
4. **The checks** (`Releases.Checks.*`, check set v1). Each takes the frozen items and returns `{:pass | :warn | :block, detail}`:
   - **Counts:** new, changed and deleted rows per table. Deletes above 5% of the published table block; above 1% warn.
   - **Validity:** each frozen field casts to its Ash type, and `allow_nil?` holds. The required fields are present: agency, offender and the dates. Failing this blocks.
   - **Integrity:** every FK of an upsert resolves to an upsert in the batch or a live published row. No delete leaves a live child behind. Failing this blocks.
   - **Duplicates:** `DuplicateDetector`'s groups that intersect the batch block.
   - **Review queues:** a pending or needs_review `OffenderMatchReview` on an offender in the batch, or named by a case or notice in the batch, blocks.
   - **AI:** a case or notice in the batch whose enrichment has no `EnrichmentValidation` warns.
   - **Regressions:** each changed upsert is diffed against its published row. A changed field from the v1 list warns: reference, regulator id, agency, offender, dates, fine or costs, notice type or outcome, and a legislation link removed. The list is a module attribute versioned with the check set.
5. **Approval** (actions on `Release`):
   - **`:run_checks`:** the status goes to `checking`, then:
     - any block: `checks_failed`;
     - any warn: `awaiting_approval`;
     - all pass: re-hash, then `approved` with `approved_by_login: "auto"`.
   - **`:approve`** (admin actor only) re-hashes every item from its frozen row and recomputes `items_hash`. Any mismatch refuses. It records the actor's login.
   - **`:reject`** records the actor's login.
   - The sample of 50 rows per table, chosen with `sample_seed`, is computed by 6c's page; 6a only stores the seed.

## Scope

- **In:**
  - new: `lib/ehs_enforcement/enforcement/releases/**`;
  - `enforcement.ex` (registration);
  - one new migration and its snapshots;
  - new tests: `test/ehs_enforcement/enforcement/releases/**`;
  - read-only calls to `DuplicateDetector`, `OffenderMatchReview` and `EnrichmentValidation`. Their behaviour doesn't change; a batch-scoped read action may be added if the check needs one;
  - docs.
- **Out:**
  - Publish, the `:publish` actions, the metrics recompute, rollback, creating holds, and Oban jobs: all 6b;
  - the API, the routes, the Svelte page, and the first full release: 6c;
  - any write to `public`;
  - changing any existing resource's actions;
  - the duplicates found in dev data: logged for 6c.
- **Image role:** admin. The resources compile into both images, like `OffenderMatchReview`, and the policies refuse tenant and nil actors. No routes change.
- **Cross-service:** none. The hub, auth and the stack nginx are unaffected.

## Pass rule (fixed)

1. **The named tests pass:**
   - `block_check_stops_release`
   - `warn_check_holds_for_human`
   - `all_pass_auto_approves`
   - `edit_after_draft_not_published`
   - `rehash_mismatch_refuses_approval`
   - `cleared_hold_redrafted_below_watermark`

   Each check also has a pass/warn/block unit test, plus policy tests: admin and system allowed, nil refused, a tenant-image read refused.
2. **The suites stay green:** `mix test` passes for the admin role and the tenant role. `ReleaseTest` passes, so the new migration has no `prefix: "public"`.
3. **The migration:** `mix ash.codegen --check` is clean after it, and the migration touches only `releases`, `release_items` and `release_holds`.
4. **Static checks:**
   - no new compile warning in a changed file;
   - `mix format --check-formatted` is clean;
   - `mix credo --strict` is clean on the changed files.
5. **Grants:** in dev, `enforcement_tenant` and `enforcement_electric` have no privilege on `public.releases`, `public.release_items` or `public.release_holds` (checked with `has_table_privilege`, read-only).
6. **Nothing is written to `public`:** `git grep` finds no write path from the releases code to `public`, and the dev dry run leaves public's row counts unchanged.
7. **The dev dry run** (Jason's go) drafts a full release from dev `workbench` and runs the checks. The results are recorded, whatever they are: a block from dev data is a Finding for 6c, not a FAIL.
8. **CI is green** for both test legs after the push (Jason's go).

**The stop:** go back to Jason if:
- codegen wants to change any existing table;
- a check can't be built without changing an existing resource's behaviour;
- the canonical hash can't be made stable across a read and re-read;
- the tenant or Electric role gets privileges on the new tables by default;
- the draft of the full dev data exceeds memory or takes more than 2 min;
- the work runs past the time box.

## Todos (phases of `feature`)

- ⬜ Build: Release, ReleaseItem, ReleaseHold resources + policies; codegen (Jason's go), strip prefix; migrate dev (Jason's go)
- ⬜ Build: `Releases.Draft` (watermark, holds, frozen rows, hashes); tests `edit_after_draft_not_published`, `cleared_hold_redrafted_below_watermark`
- ⬜ Build: `Releases.Published` helper and the 7 checks (check set v1), with unit tests
- ⬜ Build: `:run_checks`, `:approve`, `:reject` with re-hash; tests block / warn / auto / rehash; policy tests
- ⬜ Verify: both roles' `mix test`, compile, format, credo; `ash.codegen --check`; grants on the new public tables
- ⬜ Verify: dev dry run, draft + checks on dev `workbench` (Jason's go); record results
- ⬜ Docs: §4.4 "as built" and §6 row 6 split into 6a/6b/6c (v1.12); push (Jason's go), CI
- ⬜ Close (#18 comment — Jason's go)

## Agents

`summariser` (Haiku) for long `mix test` or credo output. No Fable agents.

## Runs that write (each needs Jason's go)

1. `mix ash.codegen add_releases`, which writes the migration and snapshots.
2. `mix ash.migrate` on the dev DB, which creates the 3 tables in `workbench` and `public`.
3. The dev dry run, which writes `releases`, `release_items` and `release_holds` rows in dev `workbench` only.
4. Pushes to GitHub.
5. The #18 comment.

## Time box

4 hours.
