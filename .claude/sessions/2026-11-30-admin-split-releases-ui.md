---
session: Admin split step 6c (releases, the admin page and the first full release)
type: feature
status: pending
opened: 2026-11-30
issue: "#18"
depends_on: 2026-11-30-admin-split-releases-publish
---

# Session: Admin split step 6c, releases: the admin page and the first full release (PENDING)

## Problem

Releases need a person's view: the counts, the check results, and a 50-row sample diff per table (seeded by `sample_seed`), with approve, reject and clear-hold. The first full release in dev also has to pass the checks. The 6a dry run blocked on validity (`admin-production-split.md` §4.4; 6a Findings 5, 6 and 9).

## Draft todo

- ⬜ Decide with Jason: fix the 327 undated rows (267 cases: NRW 136, ORR 72, MCA 39, CAA 20; 60 notices), or relax validity's date rule (check set v2)
- ⬜ Admin API (`Api.Admin.ReleasesController`): list, show with sample, draft, run checks, approve, reject, clear hold
- ⬜ `/admin/releases` in `src/routes-admin` (Svelte 4, TanStack query in `src/lib/admin/query/releases.ts`)
- ⬜ The duplicates check inherits `find_duplicate_offenders`' 500-row cap: widen it or batch-scope it (6a Finding 5)
- ⬜ The full draft's memory (about 1.1 GB peak, 227 MB of items): stream the reads if the VPS needs it (6a Finding 9)
- ⬜ Time the first full Publish: before-images are written one item at a time (6b Finding 1); batch them if it's slow
- ⬜ The metrics refresh inside Publish logs Ash "missed notifications" warnings (6b Finding 2): quiet them in `metrics.ex` or accept them
- ⬜ The first full release in dev, end to end, with Electric seeing the change (Jason's go)
