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

- ✅ Build: Release, ReleaseItem, ReleaseHold resources + policies; codegen (Jason's go), strip prefix; migrate dev (Jason's go)
- ✅ Build: `Releases.Draft` (watermark, holds, frozen rows, hashes); tests `edit_after_draft_not_published`, `cleared_hold_redrafted_below_watermark`
- ✅ Build: `Releases.Published` helper and the 7 checks (check set v1), with unit tests
- ✅ Build: `:run_checks`, `:approve`, `:reject` with re-hash; tests block / warn / auto / rehash; policy tests
- ✅ Verify: both roles' `mix test`, compile, format, credo; `ash.codegen --check`; grants on the new public tables
- ✅ Verify: dev dry run, draft + checks on dev `workbench` (Jason's go); record results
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

- 6b: give `:transition` lifecycle guards (today it takes any status; only tests and 6b's jobs use it) — Finding 3.
- 6b/6c: make "one open release" a database guarantee (a partial unique index, or a unique Oban job for the draft) — Finding 2.
- 6c: the duplicates check inherits `find_duplicate_offenders`' 500-row cap — Finding 5.

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Nit | `release.ex`, `release_hold.ex` | Elixir 1.20 type-warns on Ash's generated `input/1` ("right-hand side of \|\| will always execute: key in []"). Agency, Metrics, ScrapeRequest, ScrapeSession and ConsentSettings get the same warning; it's Ash 3.7 under Elixir 1.20, not this code | Parked | #19 |
| 2 | Nit | `Draft.refuse_if_open/1` | The one-open-release rule is a read, then an insert: two drafts at the same moment could both open | Parked | 6b/6c (the draft runs as a job there) |
| 3 | Nit | `Release :transition` | Takes any status, with no lifecycle guard. Only tests use it in 6a | Parked | 6b's Publish and rollback actions |
| 4 | Fact | `tiered_matcher_test.exs` (async) | The first full admin run hit the known `40P01` deadlock; the rerun was clean (1,260 passed) | Fact: not this change | #35 |
| 6 | Major | dev workbench data | The dev dry run's validity check blocks on 327 rows: 267 cases with no `offence_action_date` (NRW 136, ORR 72, MCA 39, CAA 20) and 60 notices with neither `notice_date` nor `offence_action_date`. The first real release can't pass until they're fixed or the rule is relaxed (check set v2) | Parked | 6c decides: fix the data or v2 |
| 7 | Minor | `Draft.write/3` | The full draft outran Ecto's 15 s transaction default and rolled back cleanly (0 rows left) | Take | 632e0a03 (2-minute timeout); rerun finished in 33 s |
| 8 | Nit | `Checks.Counts` | `published_total` was counted only when something was deleted, so it showed 0 | Take | 632e0a03 |
| 9 | Nit | the full draft | 92,287 items take 227 MB in `release_items`, and the run peaked at about 1.1 GB of VM memory: a whole-table read per table | Parked | 6c/8: stream the reads if the VPS needs it |
| 5 | Nit | `DuplicateDetector.find_duplicate_offenders/1` | Reads only 500 offenders, so the duplicates check can miss offender duplicates in a larger batch | Parked | 6c, against dev data |

## Build (todos 1–4)

- **Resources** (`lib/ehs_enforcement/enforcement/releases/`): `Release`, `ReleaseItem` (no update action: items are written once) and `ReleaseHold`, in the `Enforcement` domain with the admin-only policies. `:approve`, `:reject` and the hold's `:clear` are admin-only. Status preconditions use `Validations.StatusWas` (the stored status), because `attribute_equals` sees the changed value.
- **Migration** `20261130133733_add_releases` (Jason's go): only the 3 new tables; 3 `prefix: "public"` stripped. Migrated into dev `workbench` and `public`. `ash.codegen --check` is clean.
- **Grants** (read-only): `enforcement_tenant` and `enforcement_electric` have 0 of 24 privileges on the 3 new public tables. The control: the tenant reads `public.cases` but not `public.offender_match_reviews`.
- **The draft** (`Draft`), the hashes (`Frozen`: sorted-key JSON, sha256), the published reads (`Published.with_published/1`, which puts the previous `search_path` back), the 7 checks (`Checks.*`, v1) and approval (`Releases`).
- **Tests:** 40 in `test/ehs_enforcement/enforcement/releases/` (draft 9, checks 22, approval 9), including the 6 named ones. Admin 1,260 passed (+40); tenant 38 passed (+1, the policy test).
- **Commit:** ecf6d53f.
- **Static checks:** `mix format --check-formatted` is clean, and `mix credo --strict` on the changed files is clean. The only compile warning in a changed file is Finding 1.

## Dev dry run (todo 6, Jason's go)

`Releases.draft/1` then `run_checks/2` as `system("mix:release-dry-run")`, script `scratchpad/dry_run.exs`, release `e9211278`:
- **The first run** rolled back at Ecto's 15 s transaction timeout (Finding 7). The second run, after the 2-minute timeout fix, drafted 92,287 items (agencies 16, offenders 33,610, legislation 2,452, cases 7,208, notices 48,045, offences 956, all upserts) in about 33 s. The checks took about 34 s.
- **Results:**
  - **validity: block**, on 327 rows (Finding 6);
  - **ai, counts, duplicates, integrity, regressions, review_queues: pass**;
  - regressions found 0 watched-field changes against the 7,194 published cases;
  - counts: cases 7,194 changed and 14 new; notices 41,678 changed and 6,367 new.
- **The status is `checks_failed`.** That's already a closed state, so it doesn't block the next draft. I left it there rather than relabelling it `rejected`, which would hide why it stopped.
- **Public row counts are unchanged** (cases 7,194, notices 41,678, offenders 30,787, offences 956, legislation 2,452, agencies 16, metrics 0, releases 0), before and after.

## Docs (todo 7)

- `admin-production-split.md` v1.12: the header; §4.4 "As built (v1.12, step 6a)"; §6 row 6 split into 6a/6b/6c, with the six 6a tests marked passing.
- CLAUDE.md: a Releases line under the schemas: `public` is read from the admin image only through `Published.with_published/1`.

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
