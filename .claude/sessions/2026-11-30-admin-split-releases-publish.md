---
session: Admin split step 6b (releases, Publish, rollback and holds)
type: feature
status: closed
opened: 2026-11-30
closed: 2026-11-30
plan: .claude/plans/2026-11-30-admin-split-releases-publish.md   # approved 2026-11-30
issue: "#18"
depends_on: [2026-11-30-admin-split-releases-draft]
outcome: success
summary: >
  An approved release now publishes into public in one transaction (hashes
  re-verified, before-images stored, the published metrics rebuilt), and the
  newest published release can be rolled back by a person, leaving every row
  held. The lifecycle is guarded and the database allows one open release.
  Verified in the test sandbox; no dev data was published (6c).
decisions:
  - what: ":publish comes from one Spark fragment (Releases.PublishAction), an upsert on id that force-sets the frozen row"
    why: the same action on six resources; the published row must equal its frozen copy, timestamps included
    result: publish_action_test passes for all six resources
  - what: Publish re-verifies the hashes, not only approval
    why: an item could change between the approval and the job
    result: a changed batch fails the release; test "refuses a batch that changed after approval"
  - what: once the newest release is rolled back, the one before it can be rolled back
    why: the design allows rollback of the newest published release; after a rollback, that's the previous one
    result: tested in rollback_older_refused
  - what: the rollback job runs as the admin who asked, not a system actor
    why: rollback is a person's decision; mark_rolled_back is admin-only
    result: "request_rollback/2 stores the login; RollbackRelease uses Actor.admin(login)"
lessons:
  - Don't restore session settings in an after block of a transaction function; on a raise the transaction is aborted, the restore raises 25P02 and hides the real error. Rolling back the savepoint undoes SET LOCAL anyway.
  - The 6a fixture that set a status directly hid nothing, but replacing it with a real publish made the draft tests exercise Publish too.
artifacts:
  - lib/ehs_enforcement/enforcement/releases/ (publish_action, apply, publish, rollback, workers/*, changes; release, release_item, release_hold, draft, published edited)
  - lib/ehs_enforcement/enforcement/releases.ex
  - lib/ehs_enforcement/enforcement/resources/ (agency, offender, legislation, case, notice, offence; the fragment)
  - config/config.exs (the releases queue)
  - priv/repo/migrations/20261130144538_add_release_publish.exs and its snapshot
  - test/ehs_enforcement/enforcement/releases/ (publish_action, publish, rollback; draft updated), test/support/release_fixtures.ex
  - docs-dev/architecture/admin-production-split.md (v1.13)
  - CLAUDE.md
  - .claude/plans/2026-11-30-admin-split-releases-publish.md
enables:
  - admin split step 6c (2026-11-30-admin-split-releases-ui)
---

# Session: Admin split step 6b, releases: Publish, rollback and holds (CLOSED)

## Problem

6a (`2026-11-30-admin-split-releases-draft`) drafts, checks and approves a release, but nothing reaches `public` yet. 6b applies an approved release to `public` (`admin-production-split.md` §4.4, steps 4–5):
- in one transaction;
- storing each row's before-image;
- recomputing the published metrics.

Rolling back the newest release writes active holds. 6b has no publish against dev data: 6c does the first one, after deciding on the 327 undated rows.

Plan: `~/.claude/plans/greedy-wobbling-yao.md`, approved 2026-11-30. It was resumed from the pending stub, whose draft todos are folded into it.

## Todo

- ✅ Build: `:publish` upsert on the six resources + `ApplyFrozenRow`; test the published row matches its frozen copy
- ✅ Build: guarded lifecycle actions (replace `:transition`), new release columns, the one-open partial index; codegen (Jason's go), strip prefix; migrate dev (Jason's go)
- ✅ Build: `Releases.Publish`, before-images, purge of tombstones, the metrics recompute, holds marked released; tests `publish_is_one_transaction`, `publish_recomputes_metrics`
- ✅ Build: `Releases.Rollback` and holds; tests `rollback_newest_restores_before_images`, `rollback_older_refused`, `rollback_creates_active_holds`, `rescrape_does_not_clear_hold`
- ✅ Build: `PublishRelease` and `RollbackRelease` Oban workers, the `releases` queue; approval enqueues Publish
- ✅ Verify: both roles' `mix test`, compile, format, credo; `ash.codegen --check`; grants
- ✅ Docs: §4.4 "as built" for 6b (v1.13), §6 row 6, CLAUDE.md; push (Jason's go), CI
- ✅ Close (#18 comment — Jason's go)

## Pass rule (fixed)

1. **The named tests pass:**
   - `publish_is_one_transaction` (a deliberate FK error leaves `public` and the items untouched, and the release `failed`);
   - `publish_recomputes_metrics`;
   - `rollback_newest_restores_before_images` (a changed row is reverted, a deleted row restored, a new row removed);
   - `rollback_older_refused`;
   - `rollback_creates_active_holds`;
   - `rescrape_does_not_clear_hold`.

   Plus:
   - a published row matches its frozen copy, `id` and timestamps included;
   - `:transition` is gone, and an out-of-order step is refused;
   - the partial index refuses a second open release;
   - approval enqueues `PublishRelease`.
2. **The suites stay green:** `mix test` passes for the admin and tenant roles. The 6a release tests still pass.
3. **The migration:** `mix ash.codegen --check` is clean after it. The migration changes only `releases`: 4 columns and the index. No `prefix: "public"`.
4. **Static checks:** no new compile warning in a changed file, beyond 6a Finding 1's Ash `input/1` class. `mix format --check-formatted` is clean, and `mix credo --strict` is clean on the changed files.
5. **Grants:** the tenant and Electric roles still have no privilege on the release tables. The tenant still reads the six shared tables.
6. **CI is green** for both test legs after the push (Jason's go).

**The stop:** go back to Jason if:
- the `:publish` upsert can't keep the frozen timestamps or `id`;
- a shared resource's global changes or validations fire on `:publish` and alter the row;
- the metrics refresh can't run inside `with_published` without touching `metrics.ex`;
- codegen wants to change any table but `releases`;
- the work runs past the time box.

## Scope

- **In:**
  - `lib/ehs_enforcement/enforcement/releases/**` (new `publish.ex`, `rollback.ex`, `workers/*`, changes; edits to `release.ex`, `release_item.ex`, `release_hold.ex`, `draft.ex`, `releases.ex`);
  - a `:publish` action added to the six shared resources (`agency.ex`, `offender.ex`, `legislation.ex`, `case.ex`, `notice.ex`, `offence.ex`);
  - `config/config.exs` (the Oban `releases` queue);
  - one migration and its snapshots;
  - tests in `test/ehs_enforcement/enforcement/releases/`, plus updated 6a fixtures (`set_status!` walks the guarded actions);
  - docs.
- **Out:**
  - the API, the routes and the `/admin/releases` page (6c);
  - a real publish of dev data (6c);
  - the 327 undated rows (6c);
  - changing any existing action of the shared resources;
  - `metrics.ex` itself (it's only called);
  - Electric configuration.
- **Image role:** admin. Publish and rollback run only there. The tenant image sees the result as ordinary `public` writes. The tenant role's grants don't change.
- **Cross-service:** none. Electric streams the publish transaction like any other write; that's verified in 6c's dev release.

## Dependencies

- ✅ 6a, `2026-11-30-admin-split-releases-draft` (closed, success)
- ✅ The spike `2026-11-28-admin-split-schema-spike` (its Finding 11: the `:publish` pattern)

## Parking list

- 6c: before-images are written one item at a time; time it on the full dev release (Finding 1). → pending `2026-11-30-admin-split-releases-ui`
- 6c: `Metrics.refresh_all_metrics/1` inside Publish logs Ash "missed notifications" warnings (Finding 2). → pending `2026-11-30-admin-split-releases-ui`

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Minor | `Publish.store_before_image!/3` | Each before-image is a separate `Ash.update` on its item. The first full release replaces about 89k published rows, so it may be slow | Parked | pending `…-releases-ui`: time it on the dev release; batch it if needed |
| 2 | Nit | `Metrics.refresh_all_metrics/1` inside Publish and Rollback | Its per-row destroy and create run inside the release transaction, so Ash logs "missed notifications" warnings. They're noise only, and `metrics.ex` is out of scope | Parked | pending `…-releases-ui` |
| 3 | Minor | `Published.with_published/1` | When the function raised, the `after` that restores `search_path` ran on an aborted transaction and raised `25P02`, which hid the real error (a failed release's `error` said "transaction aborted") | Take | 3255c2ea: restore only on success; the rollback undoes `SET LOCAL` |
| 4 | Minor | `Releases.Publish` | Approval re-hashes, but an item could change between approval and the job. Publish didn't re-verify | Take | 3255c2ea: Publish re-verifies first; test "refuses a batch that changed after approval" |
| 5 | Fact | `offence.ex`, `offender.ex` | `credo --strict` reports 3 issues there (nesting depth, a number literal) in lines this session didn't touch; HEAD has the same 3 | Fact: not this change | — |

## Build (todos 1–6)

- **`:publish`** comes from a Spark fragment, `Releases.PublishAction`, added to the six shared resources; `ApplyFrozenRow` force-sets every attribute from the frozen JSON. The published row equals its frozen copy for all six (`publish_action_test.exs`). The shared resources' only global validations are `on: [:destroy]`, so nothing else fires.
- **The lifecycle:** `:transition` is replaced by `:start_publishing`, `:mark_published`, `:mark_failed` and `:mark_rolled_back` (admin only). `:record_checks` accepts only `checks_failed`, `awaiting_approval` or `approved`. New columns: `published_at`, `error`, `rolled_back_at` and `rolled_back_by_login`. `:latest_published` sorts by `published_at`.
- **The migration** `20261130144538_add_release_publish` (Jason's go) changes only `releases` (4 columns and `releases_one_open`, a partial unique index on `(true)` over the open statuses). Migrated into dev `workbench` and `public`; `ash.codegen --check` is clean.
- **Publish** (`Releases.Publish`) and **Rollback** (`Releases.Rollback`) write `public` through `Releases.Apply` (`upsert!`, `purge!`, `refresh_metrics!`). They're tested in the sandbox; no dev data was published.
- **The jobs:** `Workers.PublishRelease` and `Workers.RollbackRelease`, on the `releases: 1` queue, with `max_attempts: 1` and unique on `release_id`. Approval, automatic or by a person, enqueues Publish. `request_rollback/2` takes an admin and enqueues the rollback, which runs as that admin.
- **A rollback decision:** once the newest release is rolled back, the one before it becomes the newest published and can be rolled back in turn (tested).
- **Tests:** 61 release tests (6a's 40 plus 21), including the six named. Admin 1,281 passed (+21); tenant 38 passed.
- **Static checks:** `mix format --check-formatted` is clean. `credo --strict` on the changed files is clean, apart from Finding 5's 3 issues, which HEAD already has. The only compile warnings are 6a Finding 1's `input/1` class.
- **Grants:** 0 of 24 privileges for tenant or Electric on the release tables, and the tenant still reads the six shared tables.
- **Commit:** 3255c2ea.

## Docs (todo 7)

- `admin-production-split.md` v1.13: the header; §4.4 "As built (v1.13, step 6b)"; §6 row 6, with 6b done and its six tests marked passing.
- CLAUDE.md: the Releases line now covers Publish and Rollback, and says only `Releases.Apply` writes `public`.

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| — | none | — | — | — | — |

## Outcome

**Success.** The pass rule, line by line:

| # | Line | Result |
|---|---|---|
| 1 | The six named tests, plus: the published row equals its frozen copy; `:transition` gone and out-of-order steps refused; one open release; approval enqueues Publish | PASS: 61 release tests |
| 2 | Both suites green, the 6a tests included | PASS: admin 1,281 and tenant 38 |
| 3 | The migration changes only `releases`; `ash.codegen --check` clean; no prefix | PASS |
| 4 | Warnings, format, credo | PASS: only 6a Finding 1's `input/1` class. Format is clean; credo is clean on the new code (Finding 5's 3 issues predate this session) |
| 5 | Grants | PASS: 0 of 24 on the release tables, and the tenant reads the six shared tables |
| 6 | CI's test legs green | PASS: run 46445078402, Test admin and Test tenant succeeded. Dialyzer (#19) and ESLint (#36) failed as before |

- **Findings:**
  - fixed: 3 and 4 (3255c2ea);
  - parked to the pending 6c stub: 1 and 2;
  - fact: 5.
- **Docs:** `admin-production-split.md` v1.13 and CLAUDE.md. No `/api` route, auth contract or public page changed.
- **Knowledge:** none. Releases are internal to this app.
- **#18:** commented on 2026-11-30 (step 6b).
