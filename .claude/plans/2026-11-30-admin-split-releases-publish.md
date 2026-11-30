# Plan: Releases 6b, Publish, rollback and holds (admin split step 6b, #18)

**Type:** `feature` · **Issue:** #18 (step 6, part b of 3) · **Session:** resumes the pending stub `.claude/sessions/2026-11-30-admin-split-releases-publish.md`
**Depends on:** 6a, `2026-11-30-admin-split-releases-draft` (closed, success). The stub's draft todos are folded in below; they include 6a Findings 2 and 3.

## Context

- **What 6a does:** it drafts, checks and approves a release against a frozen, hashed batch. Nothing reaches `public` yet.
- **6b applies an approved release to `public`** (`admin-production-split.md` §4.4, steps 4–5):
  - in one transaction;
  - storing each row's before-image;
  - recomputing the published metrics;
  - then rollback of the newest release, which writes active holds.
- **What I found:**
  - **The spike's Publish pattern** (branch `spike/schema-search-path`, `Spike.Publish`): a `:publish` create action with a `row` map argument, `upsert?`, `upsert_fields(:replace_all)`, and a change that `force_change_attributes` every attribute. Then `Ash.bulk_create` inside `SET LOCAL search_path = public`, parents first. A deliberate FK error rolled all 1,000 rows back.
  - **AshEvents** logs only the listed actions (Case: `:create`, `:update_from_scraping`, …; Offence: `:create`, `:update`, `:bulk_create`), so a new `:publish` writes no events.
  - **`:purge`** (a real destroy, outside the archival filter) exists on all six shared resources. Publish uses it for tombstones.
  - **`Metrics.refresh_all_metrics/1`** (`metrics.ex:299`) destroys and rebuilds through unqualified Ash calls and raw SQL, with no loads or aggregates. Inside `Published.with_published/1` it therefore rebuilds `public.metrics` from `public` data. It also broadcasts `"metrics:refreshed"`.
  - **Writes to `workbench`** (before-images, release status, holds) inside the same transaction need the path switched back. `with_published/1` already sets the old path back after its function, so one outer `Repo.transaction` can switch in and out.
- **No real publish in dev this session.** The only dev draft (6a) is `checks_failed`: validity blocks 327 undated rows. The first real publish is 6c's, after that decision. 6b is verified in the test sandbox, which has both schemas.

**Aim:** an approved release publishes into `public` in one transaction, with its before-images and the published metrics, and the newest published release can be rolled back, leaving its rows held.

## Approach

1. **`:publish` on the six shared resources** (Agency, Offender, Legislation, Case, Notice, Offence). Each is a create action:
   - a `row` (map) argument, with `upsert?(true)` on the primary key and `upsert_fields(:replace_all)`;
   - `change(Releases.Changes.ApplyFrozenRow)`, which force-sets every attribute from the frozen JSON. Ash casts it, and `id`, `inserted_at`/`created_at` and `updated_at` are kept exactly.

   No other changes or validations. The resources' existing actions don't change.
2. **The `Release` lifecycle, guarded** (6a Finding 3). `:transition` is replaced by named actions, each checked with `StatusWas`:
   - `:start_publishing`: approved → publishing;
   - `:mark_published`: publishing → published, setting `published_at`;
   - `:mark_failed`: publishing → failed, setting `error`;
   - `:mark_rolled_back`: published → rolled_back, setting `rolled_back_at` and `rolled_back_by_login` (admin only).

   New attributes: `published_at`, `error`, `rolled_back_at` and `rolled_back_by_login`. `:latest_published` sorts by `published_at`.
3. **One open release, enforced by the database** (6a Finding 2):
   - a `custom_statements` partial unique index, `CREATE UNIQUE INDEX releases_one_open ON releases ((true)) WHERE status IN (…open…)`;
   - the draft turns that violation into `{:error, {:release_open, …}}`.
4. **Publish** (`Releases.Publish`, run through `Releases.publish/2`). One `Repo.transaction`, with a 10-minute timeout:
   1. read the published copy of every item's row with `Published.rows_by_id`; it's the before-image, or nil for a new row;
   2. back on `workbench`, write `before_image` on each item through a new `ReleaseItem :set_before_image`, in bulk;
   3. in `with_published`:
      - bulk `:publish` upserts, parents first (agencies → offenders → legislation → cases → notices → offences);
      - then `:purge` for delete items, children first;
      - then `Metrics.refresh_all_metrics(:release)`;
   4. back on `workbench`:
      - set `released_in_id` on the cleared holds whose rows the release carries (`ReleaseHold :mark_released`);
      - then `:mark_published`.

   Any error rolls everything back, and the release is then marked `failed` with the error, outside the transaction.
5. **Rollback** (`Releases.Rollback`, run through `Releases.rollback/2`, admin only):
   - It refuses unless the release is `published` and has the newest `published_at`. An older one is refused, as the design says.
   - One transaction:
     - in `with_published`: upsert every non-nil before-image, parents first (this reverts changed rows and restores deleted ones). Then purge every row whose before-image is nil, children first (the release created them). Then recompute the metrics;
     - back on `workbench`: an `active` `ReleaseHold` for every item's row, then `:mark_rolled_back`.
   - Because the watermark falls back to the previous published release, the next draft picks those rows up again. The holds keep them out until a person clears them.
6. **Jobs** (admin image; Oban is admin-only):
   - `Releases.Workers.PublishRelease` and `RollbackRelease`, `use Oban.Worker, queue: :releases, max_attempts: 1, unique: [period: :infinity, states: [...]]`;
   - a `releases: 1` queue in the Oban config;
   - approval enqueues Publish, whether automatic (`run_checks`) or by a person (`approve`). Rollback is enqueued by `Releases.rollback/2`;
   - jobs run as `Actor.system("oban:release")`; the requesting login goes in the job args and is recorded.
7. **Migration** (one, through `mix ash.codegen add_release_publish`): the four new `releases` columns and the partial unique index. Then strip `prefix: "public"`.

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

## Todos (phases of `feature`)

- ⬜ Build: `:publish` upsert on the six resources + `ApplyFrozenRow`; test the published row matches its frozen copy
- ⬜ Build: guarded lifecycle actions (replace `:transition`), new release columns, the one-open partial index; codegen (Jason's go), strip prefix; migrate dev (Jason's go)
- ⬜ Build: `Releases.Publish`, before-images, purge of tombstones, the metrics recompute, holds marked released; tests `publish_is_one_transaction`, `publish_recomputes_metrics`
- ⬜ Build: `Releases.Rollback` and holds; tests `rollback_newest_restores_before_images`, `rollback_older_refused`, `rollback_creates_active_holds`, `rescrape_does_not_clear_hold`
- ⬜ Build: `PublishRelease` and `RollbackRelease` Oban workers, the `releases` queue; approval enqueues Publish
- ⬜ Verify: both roles' `mix test`, compile, format, credo; `ash.codegen --check`; grants
- ⬜ Docs: §4.4 "as built" for 6b (v1.13), §6 row 6, CLAUDE.md; push (Jason's go), CI
- ⬜ Close (#18 comment — Jason's go)

## Agents

`summariser` (Haiku) for long `mix test` or credo output. No Fable agents.

## Runs that write (each needs Jason's go)

1. `mix ash.codegen add_release_publish`, which writes the migration and snapshots.
2. `mix ash.migrate` on the dev DB: the 4 columns and the index, in `workbench` and `public`. The 6a dry-run release is `checks_failed`, so it doesn't trip the index.
3. Pushes to GitHub.
4. The #18 comment.

There's no publish or rollback against dev data in 6b.

## Time box

4 hours.
