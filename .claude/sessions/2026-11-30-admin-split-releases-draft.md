---
session: Admin split step 6a (releases, the draft, checks and approval)
type: feature
status: closed
opened: 2026-11-30
closed: 2026-11-30
plan: .claude/plans/2026-11-30-admin-split-releases-draft.md   # approved 2026-11-30
issue: "#18"
depends_on: [2026-11-30-frontend-split]
outcome: success
summary: >
  Releases can now be drafted from workbench, checked by the v1 check set,
  and approved (automatically when every check passes, or by a person), all
  against a frozen, hashed batch. Nothing writes to public yet. The dev dry
  run drafted all 92,287 rows in about 33 s, and validity blocked on 327
  undated rows, which 6c decides on.
decisions:
  - what: split step 6 into 6a (draft, checks, approval), 6b (Publish, rollback, holds), 6c (API, page, first release)
    why: Jason's pick at planning; 12 named tests, 3 tables, jobs and a page are too much for one session
    result: 6a done; pending stubs 2026-11-30-admin-split-releases-publish and -ui
  - what: frozen rows are JSON, hashed over a sorted-key encoding; items have no update action
    why: the hash must survive the JSONB round trip, and an item must not change after the checks
    result: verify_hash holds after a re-read; tampering is caught on auto and human approval
  - what: status preconditions check the stored status (Validations.StatusWas), not attribute_equals
    why: attribute_equals sees the changed value, so :record_checks failed its own precondition
    result: every Release and ReleaseHold transition validates the stored status
  - what: the dry-run release stays at checks_failed, not relabelled rejected
    why: checks_failed is already closed (it doesn't block the next draft), and keeps why it stopped
    result: release e9211278 in dev workbench, as evidence
lessons:
  - A whole-workbench draft outruns Ecto's 15 s transaction default; long Repo.transaction calls need an explicit timeout.
  - Inside an enclosing transaction (the test sandbox), SET LOCAL outlives a nested Repo.transaction; put the old search_path back explicitly.
  - "Ash creates and updates inside Repo.transaction warn of missed notifications; use return_notifications?: true, or notify?: false for bulk."
  - The dev data's 327 undated cases and notices would block the first real release under validity v1.
artifacts:
  - lib/ehs_enforcement/enforcement/releases.ex
  - lib/ehs_enforcement/enforcement/releases/ (release, release_item, release_hold, changes, frozen, draft, published, checks and checks/*)
  - lib/ehs_enforcement/enforcement/enforcement.ex
  - priv/repo/migrations/20261130133733_add_releases.exs and its 3 snapshots
  - test/ehs_enforcement/enforcement/releases/ (draft, checks, approval), test/support/release_fixtures.ex
  - docs-dev/architecture/admin-production-split.md (v1.12)
  - CLAUDE.md
  - .claude/plans/2026-11-30-admin-split-releases-draft.md
enables:
  - admin split step 6b (2026-11-30-admin-split-releases-publish)
  - admin split step 6c (2026-11-30-admin-split-releases-ui)
---

# Session: Admin split step 6a, releases: the draft, checks and approval (CLOSED)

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
- ✅ Docs: §4.4 "as built" and §6 row 6 split into 6a/6b/6c (v1.12); push (Jason's go), CI
- ✅ Close (#18 comment — Jason's go)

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

- 6b: give `:transition` lifecycle guards (today it takes any status; only tests and 6b's jobs use it), Finding 3. → pending `2026-11-30-admin-split-releases-publish`
- 6b/6c: make "one open release" a database guarantee (a partial unique index, or a unique Oban job for the draft), Finding 2. → pending `2026-11-30-admin-split-releases-publish`
- 6c: the duplicates check inherits `find_duplicate_offenders`' 500-row cap, Finding 5. → pending `2026-11-30-admin-split-releases-ui`
- 6c: the 327 undated rows (Finding 6) and the draft's memory (Finding 9). → pending `2026-11-30-admin-split-releases-ui`

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Nit | `release.ex`, `release_hold.ex` | Elixir 1.20 type-warns on Ash's generated `input/1` ("right-hand side of \|\| will always execute: key in []"). Agency, Metrics, ScrapeRequest, ScrapeSession and ConsentSettings get the same warning; it's Ash 3.7 under Elixir 1.20, not this code | Parked | #19 |
| 2 | Nit | `Draft.refuse_if_open/1` | The one-open-release rule is a read, then an insert: two drafts at the same moment could both open | Parked | pending `…-releases-publish` |
| 3 | Nit | `Release :transition` | Takes any status, with no lifecycle guard. Only tests use it in 6a | Parked | pending `…-releases-publish` |
| 4 | Fact | `tiered_matcher_test.exs` (async) | The first full admin run hit the known `40P01` deadlock; the rerun was clean (1,260 passed) | Fact: not this change | #35 |
| 6 | Major | dev workbench data | The dev dry run's validity check blocks on 327 rows: 267 cases with no `offence_action_date` (NRW 136, ORR 72, MCA 39, CAA 20) and 60 notices with neither `notice_date` nor `offence_action_date`. The first real release can't pass until they're fixed or the rule is relaxed (check set v2) | Parked | pending `…-releases-ui` (decision: fix the data or v2) |
| 7 | Minor | `Draft.write/3` | The full draft outran Ecto's 15 s transaction default and rolled back cleanly (0 rows left) | Take | 632e0a03 (2-minute timeout); rerun finished in 33 s |
| 8 | Nit | `Checks.Counts` | `published_total` was counted only when something was deleted, so it showed 0 | Take | 632e0a03 |
| 9 | Nit | the full draft | 92,287 items take 227 MB in `release_items`, and the run peaked at about 1.1 GB of VM memory: a whole-table read per table | Parked | pending `…-releases-ui` |
| 5 | Nit | `DuplicateDetector.find_duplicate_offenders/1` | Reads only 500 offenders, so the duplicates check can miss offender duplicates in a larger batch | Parked | pending `…-releases-ui` |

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
| 2026-11-30 | Explore (built-in) | session model | Planning: map the domains, the six resources, policies, Oban, metrics, the detectors, the repo and the tests for step 6 | about 70k | Used for the plan; facts checked when building |

## Outcome

**Success.** The pass rule, line by line:

| # | Line | Result |
|---|---|---|
| 1 | The six named tests, plus per-check and policy tests | PASS: 40 tests in `test/ehs_enforcement/enforcement/releases/` |
| 2 | Both suites green, with `ReleaseTest` | PASS: admin 1,260 (the first run hit the known `40P01` flake, #35; the rerun was clean) and tenant 38 |
| 3 | The migration touches only the 3 tables; `ash.codegen --check` clean | PASS |
| 4 | No new warning in a changed file; format; credo | PASS: format and credo clean. The only warning is Ash's generated `input/1` (Finding 1, the Elixir 1.20 class, #19) |
| 5 | No tenant or Electric privilege on the new public tables | PASS: 0 of 24 |
| 6 | Nothing written to `public` | PASS: only reads go through `with_published`, and public's row counts were the same before and after the dry run |
| 7 | The dev dry run recorded | PASS: `checks_failed`, with validity blocking 327 rows (Finding 6, for 6c) |
| 8 | CI's test legs green | PASS: run 46435541522, Test admin and Test tenant succeeded. Code Quality (Dialyzer, #19) and the frontend job (ESLint, #36) failed as before |

- **Findings:**
  - fixed: 7 and 8 (632e0a03);
  - parked to the pending 6b stub: 2 and 3;
  - parked to the pending 6c stub: 5, 6 and 9;
  - parked to #19: 1;
  - fact: 4 (#35).
- **Docs:** `admin-production-split.md` v1.12 (§4.4 as built, §6 row 6 split) and CLAUDE.md (the Releases line). No `/api` route, auth contract or public page changed, so there's no hub, auth or infrastructure follow-up.
- **Knowledge:** none. Releases are internal to this app, and no fleet topic covers them.
- **#18:** a step 6a comment is drafted (`scratchpad/comment-18-6a.md`), to post on Jason's go.
