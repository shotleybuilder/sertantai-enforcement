---
session: Admin split step 6b (releases, Publish, rollback and holds)
type: feature
status: pending
opened: 2026-11-30
issue: "#18"
depends_on: 2026-11-30-admin-split-releases-draft
---

# Session: Admin split step 6b, releases: Publish, rollback and holds (PENDING)

## Problem

6a (`2026-11-30-admin-split-releases-draft`) drafts, checks and approves a release, but nothing reaches `public` yet. 6b applies an approved release to `public`: in one transaction, with before-images, and the metrics recomputed. Rollback of the newest release creates active holds (`admin-production-split.md` §4.4, steps 4–5).

## Draft todo

- ⬜ `:publish` upsert-on-id actions on the six shared resources (the spike's Finding 11: a `row` argument, `force_change_attribute`, parents first); real deletes for tombstones
- ⬜ A `PublishRelease` job: before-images on items, one transaction through `Published.with_published/1`, the metrics recompute with `search_path = public`; `released_in_id` set on cleared holds
- ⬜ A `RollbackRelease` job: newest published release only; restores before-images; writes an active hold per row
- ⬜ Lifecycle guards on `Release :transition`, replacing the free status setter (6a Finding 3)
- ⬜ One open release as a database guarantee (a partial unique index, or a unique Oban job) (6a Finding 2)
- ⬜ Tests: `publish_is_one_transaction`, `publish_recomputes_metrics`, `rollback_newest_restores_before_images`, `rollback_older_refused`, `rollback_creates_active_holds`, `rescrape_does_not_clear_hold`
- ⬜ Runs that write: any migration; a publish in dev (Jason's go each)
