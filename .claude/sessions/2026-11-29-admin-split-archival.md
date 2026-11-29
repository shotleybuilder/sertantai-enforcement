---
session: Admin Split, Step 3b (Archival and Legacy Drops)
type: feature
status: active
opened: 2026-11-29
plan: ~/.claude/plans/greedy-wobbling-yao.md   # approved 2026-11-29; copied to .claude/plans/ at close
issue: "#18"
---

# Session: Admin Split, Step 3b (Archival and Legacy Drops) (ACTIVE)

## Problem

Decision doc §4.4 makes deletions tombstones: the shared tables get `ash_archival`, so `destroy` sets `archived_at` and reads hide archived rows; the Publish job (step 6) later deletes them from `public`. Step 3b also drops the 8 empty legacy tables and removes 12 stale resource snapshots. Jason added hub brief #24 (recopy the shared light hook script).
Plan: `~/.claude/plans/greedy-wobbling-yao.md`, approved 2026-11-29, after a Fable plan review Jason asked for.

## Todo

- ⬜ Build: `ash_archival` 2.0.4; the archival shape on the six resources; the two validations; the Offender and Legislation identity `where`s
- ⬜ Build: raw SQL archive filters (metrics, breaches summaries, aggregates task)
- ⬜ Build: the codegen archival migration (prefixes stripped), `drop_legacy_tables` with its row guard, the 12 stale snapshots removed
- ⬜ Test: the named tests; both roles green on a fresh test DB
- ⬜ Build: brief #24 (light script recopy, docs-only skip in both hooks) and its proof
- ⬜ Verify in dev: dev DB backup; both passes on `sertantai_enforcement_dev`; columns, indexes and counts; an archive and unarchive round trip
- ⬜ Report: decision doc v1.7; findings; close brief #24
- ⬜ Close

## Pass rule (fixed)

1. The `archival_test.exs` cases pass for all six resources.
2. Decision 1 holds: `archival_children_test.exs` passes.
3. Decision 2 holds: `archival_identity_test.exs` passes.
4. The raw SQL excludes archived rows where it should: `archival_sql_test.exs` passes.
5. On the dev DB, both passes:
   - add `archived_at` and the new partial indexes in `workbench` and `public`;
   - drop the 8 legacy tables from both schemas;
   - leave the row counts of every other table unchanged.

   Afterwards `mix ash.codegen --check` is clean and the 12 snapshot dirs are gone.
6. `mix test` in both roles: 0 failures (admin ≥ 1,087 passed, tenant ≥ 31).
7. Brief #24:
   - the hub's `devkit/drift.sh --repo enforcement` passes;
   - a test commit naming a fake tenant (`SERTANTAI_TENANT_NAMES=<throwaway file>`) is refused;
   - a docs-only commit skips the long checks.
8. Checks: no new warning in a changed file, `mix format --check-formatted`, and credo on the changed files (advisory until #19).

**The stop:** go back to Jason if:
- `ash_archival` 2.0.4 doesn't compile with Ash 3.7.6, or **doesn't filter relationship loads or aggregates**;
- a decision needs a frontend or `/api` response change;
- the scope grows past the files named here (for example, editing the 21 duplicate paths);
- a dev DB step changes a row count it shouldn't.

## Scope

**In:**
- **Deps:** `mix.exs`/`mix.lock`: `{:ash_archival, "== 2.0.4"}`.
- **The six resources:** the archival shape; the two validations in `lib/ehs_enforcement/enforcement/validations/`; the Offender and Legislation identity `where`s.
- **Raw SQL** gets `archived_at IS NULL` on every archived table it reads:
  - `metrics.ex`;
  - the `computed_breaches_summary` fragments (`case.ex`, `notice.ex`);
  - `populate_legislation_aggregates`.

  **Not** the merge's `update_all` (`offender.ex:324,331`): it must move archived children too.
- **Migrations:**
  - the codegen archival migration: `archived_at` on the six tables, plus the recreated partial unique indexes, with literal prefixes stripped;
  - a hand-written `drop_legacy_tables`. Its `up` **raises if any of the 8 tables has rows** (`SELECT EXISTS`), then drops them children first with `drop_if_exists`. That guard protects prod at step 8.
- **Snapshots:** remove the 12 stale snapshot dirs.
- **Brief #24:**
  - copy the master `sertantai-light.sh` (keeping `chmod +x`);
  - in `pre-commit` and `pre-push`, move the light call to the start of the checks and follow it with `if "$ROOT/.githooks/sertantai-light.sh" docs-only "${FILES[@]}"; then exit $EXIT_CODE; fi`, where `FILES` is the staged files (pre-commit) or the files in the push range (pre-push).
- **Docs:**
  - decision doc v1.7: §4.4 (six resources, both decisions) and §6 row 3 (3b done);
  - CLAUDE.md: `:purge` and `:read_archived` for tests.

**Out:**
- releases and the Publish job (step 6, which must delete archived rows from `public`);
- the frontend (Electric's `public` copy holds no archived rows until step 6; the admin API reads through Ash);
- admin policies (step 4);
- the Ash upgrade (#12).

**Image roles:** both. The column exists in both schemas, and only the admin image writes it.
**Cross-service impact:** none. Hub brief #24 closes with this session's commit.

**Runs that write, each Jason's go:**
1. `mix deps.get` for `ash_archival`, which fetches from Hex.
2. `mix ash.codegen` writing the archival migration and snapshots.
3. Dropping and rebuilding the test DB.
4. On `sertantai_enforcement_dev`: a dev DB backup, then `mix ash.migrate` (both passes), which adds the archival columns and indexes and drops the legacy tables.
5. Removing the 12 stale snapshot dirs.
6. The brief #24 proof: a test commit that the hook should refuse.
7. Commenting on and closing brief #24.
8. Pushing to GitHub at close, together with step 3a's close commit `39d188dc`.

## Decision 1: archiving a parent with live children (Jason asked for Fable's view, 2026-11-29)

Fable agreed with (a), on four grounds:
- an offence has three parents, so a legislation cascade would strip offences from live cases;
- enrichments and match reviews can't be archived;
- an agency cascade would trip §4.4's 5% deletion blocker;
- the controllers already report a refused delete, so no response changes.

**How:**
- `EhsEnforcement.Enforcement.Validations.NoLiveChildren` runs on `destroy`, with `children:` per resource (as in Facts). It counts the non-archived children through Ash reads, plus all `Enrichment` and `OffenderMatchReview` rows by FK.
- When it refuses, it returns `Ash.Error.Invalid` with the message "cannot delete: N live <child> still reference it; delete or move them first".
- A parent whose children are all archived can be archived.
- **`:unarchive` refuses while any parent is archived**, through `EhsEnforcement.Enforcement.Validations.NoArchivedParents`. On `Case` and `Notice` it checks agency and offender; on `Offence` it checks case, notice and legislation.

## Decision 2: a re-scrape meets an archived record (Jason asked for Fable's view, 2026-11-29)

- **Case, Notice, Offence: stays archived, with no scraper change.** The create hits the unique index, the existing duplicate path doesn't find the row and logs it, and the session counts it as `:error` (today's code, e.g. `hse.ex:427`). A deliberate delete isn't undone, and a `last_synced_at` update can't re-draft the tombstone. This is the same idea as §4.4's hold rule, though that rule is about holds, not archival. A test pins it. Parked: a quieter "skip archived" helper across the 21 duplicate paths, if the log noise matters.
- **Offender, Legislation: archived rows leave the unique identities.**
  - Each identity gets `where: … and is_nil(archived_at)`, with matching `identity_wheres_to_sql`: offender's 2 identities, legislation's 4.
  - Codegen recreates the partial unique indexes, so find-or-create makes a fresh row, as a hard delete allowed before.
  - **`:unarchive` on a collision** (a live row now holds the identity) fails on the unique index, reported as "a live record with the same identity exists".

## The archival shape

- `extensions: [AshArchival.Resource]`;
- `archive do attribute :archived_at; exclude_read_actions [:read_archived]; exclude_destroy_actions [:purge] end`, keeping the default `base_filter? false`;
- `read :read_archived`: sees archived rows, for `:unarchive` and tests;
- `update :unarchive`: sets `archived_at` to nil, and runs `NoArchivedParents`;
- `destroy :purge`: a real delete for test fixtures. **It's unguarded until step 4's policies, like `destroy` today.** Only the domain's test-support code calls it.

## Tests (named)

- **`test/ehs_enforcement/enforcement/archival_test.exs`:** one `describe` per resource:
  - `destroy archives the row` (still in `workbench`, `archived_at` set);
  - `reads, get, loads and aggregates hide it` (including `agency.ex:78-82`'s aggregates);
  - `unarchive restores it`;
  - `purge deletes it`.
- **`test/ehs_enforcement/enforcement/archival_children_test.exs`:**
  - `destroy refuses a parent with live children` (each parent, each child kind);
  - `destroy allows a parent whose children are all archived`;
  - `unarchive refuses while a parent is archived`;
  - `unarchive fails when a live row holds the identity` (Offender, Legislation).
- **`test/ehs_enforcement/enforcement/archival_identity_test.exs`:**
  - `a re-scrape of an archived case stays archived` (the create errors, the row is still archived);
  - `find-or-create makes a fresh offender after the old one is archived`;
  - `the same for legislation` (through `TieredMatcher`).
- **`test/ehs_enforcement/enforcement/archival_sql_test.exs`:**
  - `metrics counts exclude archived cases and notices`;
  - `computed_breaches_summary skips archived offences`;
  - `the offender merge moves archived children too`.
- **The existing controller tests** (duplicates, DELETE agency) keep passing, and get a "refused while children exist" case each.
- **`ReleaseTest`:** no literal prefix in the new migrations (already there).

## Dependencies

- ✅ `2026-11-28-admin-split-schema-move` (step 3a, closed, success)

## Parking list

- A quieter "skip archived" helper across the 21 `duplicate_error?` paths, if the log noise of re-scraped archived cases matters (Decision 2).

## Plan review (Fable, 2026-11-29)

| # | Sev | Finding | Triage | Where it went |
|---|---|---|---|---|
| 1 | Blocker | Decision 2 misses find-or-create: an archived offender or legislation would block later saves | Take | Decision 2 per resource; identity `where`s |
| 2 | Blocker | Decision 2's change set was a builder's choice (21 `duplicate_error?` files) | Take | No scraper change for Case/Notice/Offence (`:error`, today's log); the helper is parked; the stop covers scope growth |
| 3 | Blocker | Archival actions underspecified; `:purge` "admin only" has no mechanism | Take | The archival shape; `:purge` unguarded until step 4 |
| 4 | Major | `:unarchive` under an archived parent; filtering the merge's `update_all` would strand children | Take | `NoArchivedParents`; `update_all` left unfiltered, with a test |
| 5 | Major | Raw SQL list missing `computed_breaches_summary` | Take | Scope, test |
| 6 | Major | Tests not named | Take | Tests (named) |
| 7 | Major | The legacy drop is checked only against dev; irreversible, runs in prod at step 8 | Take | The migration raises if any table has rows |
| 8 | Major | Unrecorded claims: ash_archival's requirement, aggregate filtering, the hook edit | Take | `mix hex.info` output in Facts; "aggregates" in the stop; the exact hook edit |
| 9 | Nit | `rescrape_does_not_clear_hold` is a step 6 test, not archival | Take | Cited as an analogy |

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| 2026-11-29 | plan-reviewer | Fable | Review the step 3b plan, with a view on Decisions 1 and 2 (Jason asked) | 68,447 | 3 Blockers, 5 Majors, 1 Nit; all taken into the plan before approval |
