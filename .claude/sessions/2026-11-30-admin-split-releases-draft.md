---
session: Admin split step 6a (releases, the draft, checks and approval)
type: feature
status: active          # active | pending | suspended | closed
opened: 2026-11-30
plan: ~/.claude/plans/greedy-wobbling-yao.md   # approved 2026-11-30; copied to .claude/plans/ at close
issue: "#18"
depends_on: 2026-11-30-frontend-split
---

# Session: Admin split step 6a, releases: the draft, checks and approval (ACTIVE)

## Problem

Data reaches `public` (the published copy) only as a release (`admin-production-split.md` §4.4). Jason split step 6 into three sessions on 2026-11-30:
- **6a (this one):** the resources, the draft that freezes a batch, the checks and approval;
- **6b:** Publish with the metrics recompute, rollback and holds;
- **6c:** the API, `/admin/releases` and the first full release in dev.

Nothing writes to `public` in 6a.

Plan: `~/.claude/plans/greedy-wobbling-yao.md`, approved 2026-11-30.

## Todo

- ⬜ Build: Release, ReleaseItem, ReleaseHold resources + policies; codegen (Jason's go), strip prefix; migrate dev (Jason's go)
- ⬜ Build: `Releases.Draft` (watermark, holds, frozen rows, hashes); tests `edit_after_draft_not_published`, `cleared_hold_redrafted_below_watermark`
- ⬜ Build: `Releases.Published` helper and the 7 checks (check set v1), with unit tests
- ⬜ Build: `:run_checks`, `:approve`, `:reject` with re-hash; tests block / warn / auto / rehash; policy tests
- ⬜ Verify: both roles' `mix test`, compile, format, credo; `ash.codegen --check`; grants on the new public tables
- ⬜ Verify: dev dry run, draft + checks on dev `workbench` (Jason's go); record results
- ⬜ Docs: §4.4 "as built" and §6 row 6 split into 6a/6b/6c (v1.12); push (Jason's go), CI
- ⬜ Close (#18 comment — Jason's go)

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
5. **Grants:** in dev, `enforcement_tenant` and `enforcement_electric` have no privilege on the 3 new `public` tables (`has_table_privilege`, read-only).
6. **Nothing is written to `public`:** `git grep` finds no write path from the releases code to `public`, and the dev dry run leaves public's row counts unchanged.
7. **The dev dry run** (Jason's go) drafts a full release from dev `workbench` and runs the checks. The results are recorded, whatever they are: a block from dev data is a Finding for 6c, not a FAIL.
8. **CI is green** for both test legs after the push (Jason's go).

**The stop:** go back to Jason if:
- codegen wants to change any existing table;
- a check can't be built without changing an existing resource's behaviour;
- the canonical hash isn't stable across a read and re-read;
- the tenant or Electric role gets privileges on the new tables by default;
- the full dev draft exceeds memory or takes more than 2 min;
- the work runs past the 4-hour time box.

## Scope

- **In:**
  - new: `lib/ehs_enforcement/enforcement/releases/**`;
  - `enforcement.ex` (registration);
  - one new migration and its snapshots;
  - new tests: `test/ehs_enforcement/enforcement/releases/**`;
  - read-only use of `DuplicateDetector`, `OffenderMatchReview` and `EnrichmentValidation` (a batch-scoped read action may be added);
  - docs.
- **Out:**
  - Publish, the `:publish` actions, the metrics recompute, rollback, creating holds, and Oban jobs (6b);
  - the API, routes, the Svelte page and the first full release (6c);
  - any write to `public`;
  - changes to existing resources' actions.
- **Image role:** admin. The resources compile into both images, and the policies refuse tenant and nil actors. No routes change.
- **Cross-service:** none.

## Dependencies

- ✅ Steps 3a/3b, 4a–4c and 5 (closed)
- ✅ The spike `2026-11-28-admin-split-schema-spike` (its Finding 11: the `:publish` design, for 6b)

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
