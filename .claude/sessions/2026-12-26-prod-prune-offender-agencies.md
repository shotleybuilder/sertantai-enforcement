---
session: Prod prune of offender agencies
type: ops
status: pending
opened: 2026-12-26
version: "0.4"
issue: "#34"
---

# Session: Prod prune of offender agencies (PENDING)

## Problem

`2026-12-26-offender-stale-agencies` (#34, `b7eed019`) stopped the scrapers adding an agency before the record is saved, and cleaned dev's working copy with `mix prune_offender_agencies`: 2,658 offenders lost stale agencies, and the 884 with no records were archived. Prod's working copy still has its stale agencies, and `public` (what tenants see) had 5,886 in dev's copy. Release images have no mix tasks, so prod needs `OffenderAgencies.prune/1` through the admin release's `eval`, after a deploy carrying `b7eed019`.

## Todo (draft)

- ⬜ Prepare: a deploy that carries `b7eed019` (with or after the next release)
- ⬜ Prepare: count the stale pairs and the no-record offenders in prod `workbench` (read-only SQL, as in the parent session)
- ⬜ Run: `--backup-db`, then `prune(actor: Actor.system("ops:prune_offender_agencies"), dry_run: true)` through the admin container's `bin/… eval`; compare the counts
- ⬜ Run: the real prune (Jason's go); the check SQL at 0
- ⬜ Run: with the same deploy (#32, `2026-12-26-scrape-bugs`): find FRA notices with a notice or compliance year before 2000 in prod `workbench` (read-only SQL), and archive them with `Ash.destroy` through `bin/… eval` (Jason's go)
- ⬜ Run: a release from `/admin/releases`, so `public` gets the result
- ⬜ Close: comment on and close #34 (Jason's go)

## Dependencies

- ✅ `2026-12-26-offender-stale-agencies`
