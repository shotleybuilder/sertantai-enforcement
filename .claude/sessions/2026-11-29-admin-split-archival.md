---
session: Admin Split, Step 3b (Archival and Legacy Drops)
type: feature
status: closed
opened: 2026-11-29
closed: 2026-11-29
plan: .claude/plans/2026-11-29-admin-split-archival.md
issue: "#18"
outcome: success
summary: >
  Destroy on the six shared resources (Case, Notice, Offender, Offence, Legislation,
  Agency) now archives via ash_archival 2.0.4, hidden from reads, loads and aggregates;
  the 8 empty legacy tables and 12 stale snapshot dirs are gone, verified on the dev DB
  in both schemas with every other row count unchanged. Hub brief #24 (light script
  recopy, docs-only skip) is closed.
decisions:
  - what: "Decision 1 — refuse to archive a parent with live children; refuse to unarchive under an archived parent"
    why: "Fable plan review agreed: an offence has three parents, enrichments and match reviews can't be archived, and the controllers already report a refused delete"
    result: "NoLiveChildren and NoArchivedParents validations; both delete endpoints keep their response shapes"
  - what: "Decision 2 — per resource: Case, Notice and Offence stay archived when re-scraped; Offender and Legislation leave their unique indexes"
    why: "Fable plan review: both are find-or-create, so an archived row would block every later save that names them"
    result: "Partial unique indexes with archived_at IS NULL; no scraper change; a skip-archived helper parked"
  - what: "Prove brief #24's hook behaviour on a throwaway GIT_INDEX_FILE instead of test commits"
    why: "Same proof without writing to the repo, so no test commit or revert was needed"
    result: "Tenant refusal, docs-only skip and the mixed case all proved; real index and HEAD untouched"
lessons:
  - "A plan's 'existing tests' claim needs checking: neither delete endpoint had a controller test."
  - "Async tests that insert the same unique key (agency code) can deadlock (40P01); the archival tests run async: false."
  - "mix run --no-start skips PubSub, and Ash.Notifier.PubSub raises after the insert has committed; start Phoenix.PubSub for one-off dev scripts."
  - "All 16 agency codes are used in dev, so a throwaway agency can't be created; use an offender."
artifacts:
  - mix.exs, mix.lock (ash_archival == 2.0.4)
  - lib/ehs_enforcement/enforcement/resources/{agency,case,legislation,metrics,notice,offence,offender}.ex
  - lib/ehs_enforcement/enforcement/validations/{no_live_children,no_archived_parents}.ex
  - lib/mix/tasks/populate_legislation_aggregates.ex
  - priv/repo/migrations/20261129094344_add_archival.exs, 20261129094400_drop_legacy_tables.exs
  - priv/resource_snapshots (6 new, 12 stale dirs removed)
  - test/support/archival_fixtures.ex; test/ehs_enforcement/enforcement/archival_{,children_,identity_,sql_}test.exs; test/ehs_enforcement_web/controllers/api/archival_delete_test.exs
  - .githooks/{sertantai-light.sh,pre-commit,pre-push,README.md}
  - docs-dev/architecture/admin-production-split.md (v1.7), CLAUDE.md
enables:
  - "#18 step 4 (admin policies, which guard :purge)"
  - "#18 step 6 (Publish job: real deletes of archived rows in public)"
---

# Session: Admin Split, Step 3b (Archival and Legacy Drops) (CLOSED)

## Problem

Decision doc §4.4 makes deletions tombstones: the shared tables get `ash_archival`, so `destroy` sets `archived_at` and reads hide archived rows; the Publish job (step 6) later deletes them from `public`. Step 3b also drops the 8 empty legacy tables and removes 12 stale resource snapshots. Jason added hub brief #24 (recopy the shared light hook script).
Plan: `~/.claude/plans/greedy-wobbling-yao.md`, approved 2026-11-29, after a Fable plan review Jason asked for.

## Todo

- ✅ Build: `ash_archival` 2.0.4; the archival shape on the six resources; the two validations; the Offender and Legislation identity `where`s
- ✅ Build: raw SQL archive filters (metrics, breaches summaries, aggregates task)
- ✅ Build: the codegen archival migration (prefixes stripped), `drop_legacy_tables` with its row guard, the 12 stale snapshots removed
- ✅ Test: the named tests; both roles green on a fresh test DB
- ✅ Build: brief #24 (light script recopy, docs-only skip in both hooks) and its proof
- ✅ Verify in dev: dev DB backup; both passes on `sertantai_enforcement_dev`; columns, indexes and counts; an archive and unarchive round trip
- ✅ Report: decision doc v1.7; findings; close brief #24
- ✅ Close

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

- ~~A quieter "skip archived" helper across the 21 `duplicate_error?` paths~~ → Findings row 13 (Parked).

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
| 1 | Info | `mix.exs` | ash_archival 2.0.4 compiles with Ash 3.7.6 and filters reads, `get`, relationship loads and aggregates (`archival_test.exs` "loads and aggregates"), so the stop's first condition didn't apply | Fact | none needed |
| 2 | Minor | `enrichment_test.exs:459` | "database enforces foreign key constraints" expected the FK's `Ash.Error.Unknown`; with archival the FK no longer fires and `NoLiveChildren` refuses instead | Fixed | Renamed "a case with an enrichment can't be deleted"; asserts the `Invalid` message |
| 3 | Minor | plan, Tests | The plan named "existing controller tests" for the duplicates and agency deletes; there were none | Fixed | New `test/ehs_enforcement_web/controllers/api/archival_delete_test.exs` (archive and refusal for each) |
| 4 | Minor | archival tests | Async tests creating the same agency code deadlocked on its unique index (40P01) | Fixed | The archival test modules run `async: false` |
| 5 | Info | codegen | The archival migration names no other table, so it had no `prefix: "public"` to strip; codegen also dropped and recreated legislation's two custom unique indexes (now `AND archived_at IS NULL`) | Fact | none needed |
| 6 | Info | test run | Admin 1,131 passed (was 1,087; 44 new), 272 skipped, 24 excluded; tenant 31 passed. Format clean; no new warning or credo issue in a changed file (one of each found in the new validations, fixed) | Fact | none needed |
| 7 | Info | brief #24 | `sertantai-light.sh` recopied from the hub (identical, `+x`); light check moved first in `pre-commit`; docs-only skip in both hooks (`pre-push` gets a `pushed_files` helper over git's ref lines); `.githooks/README.md` says so. Proof on a throwaway `GIT_INDEX_FILE` (real index and HEAD untouched, so no test commit was needed): a doc naming a fake tenant refused (exit 1); a clean doc skipped the long checks (exit 0); a doc plus `mix.exs` ran them. `drift.sh --repo enforcement`: LIGHT, CALLS, HOOKS PASS | Fixed | this session |
| 8 | Minor | hub drift | `drift.sh` reports AGENTS `DRIFT:local+pr`: the plugin now ships shared agents, which `.claude/agents/*.md` shadow, and the profile lacks `## Stack`/`## Secrets`. A separate hub change, not brief #24 | Parked | a later session (likely its own hub brief) |
| 9 | Nit | hub rule | The shared docs-only rule counts `docs/**` but not `docs-dev/**`; enforcement's docs-dev files are `*.md`, so they're covered anyway | Parked | hub, if a non-`.md` file in `docs-dev/` ever matters |
| 10 | Info | dev DB | Backup `~/Backups/sertantai-enforcement/sertantai_enforcement_dev-2026-11-29-pre-archival.dump` (34.8 MB, 60 table-data entries). Both passes ran 2 migrations each (`schema_migrations` 68 → 70 in both). `archived_at` on the six tables and 8 partial unique indexes `… archived_at IS NULL` in both `workbench` and `public`; the 8 legacy tables (0 rows) gone from both; every other table's row count unchanged (workbench 148,210 rows before). `mix ash.codegen --check` clean | Fact | none needed |
| 11 | Minor | dev round trip | All 16 agency codes are taken, so the throwaway was an offender ("ZZ Archival Roundtrip Probe 2026-11-29"), not an agency. destroy kept the row with `archived_at` set and hid it from reads; unarchive restored it; purge removed it. The first try (`mix run --no-start` without PubSub) committed the create, then raised in the PubSub notifier, leaving the probe live for a minute; the re-run reused and purged it. Counts back to after-migrate in all three schemas | Fixed | in-session |
| 12 | Info | `archival_test.exs` | §4.4 said "an archive sets `updated_at` as well as `archived_at`" without a check; a new test ("destroy bumps updated_at") proves it for all six (step 6's draft rule reads it) | Fixed | test added |
| 13 | Minor | scrapers | A re-scraped archived case, notice or offence logs as a session error (Decision 2, by design). A quieter "skip archived" helper across the 21 `duplicate_error?` paths would cut the noise | Parked | a later scraper session, if the noise matters |

## Outcome

**Success.** Commits `cb72da9f` (code), `86079a7f` (docs v1.7 and the `updated_at` test). Brief #24 is closed with evidence.

Pass rule:
1. **PASS:** `archival_test.exs`, all six resources (31 tests, including loads, aggregates and `updated_at`).
2. **PASS:** Decision 1, `archival_children_test.exs` (9).
3. **PASS:** Decision 2, `archival_identity_test.exs` (3).
4. **PASS:** raw SQL, `archival_sql_test.exs` (3).
5. **PASS:** dev DB (finding 10). Both passes added `archived_at` and the 8 partial indexes in `workbench` and `public`, and dropped the 8 legacy tables. Every other row count was unchanged. `ash.codegen --check` is clean, and the 12 snapshot dirs are gone. The round trip also passed (finding 11).
6. **PASS:** admin 1,137 passed (≥ 1,087), 272 skipped, 24 excluded; tenant 31 passed.
7. **PASS, with a caveat:** brief #24. `drift.sh` LIGHT, CALLS and HOOKS pass; the script's exit 1 comes from AGENTS (finding 8, parked). The fake-tenant refusal and the docs-only skip were proved on a throwaway index.
8. **PASS:** format clean. There's no new warning or credo issue in a changed file (one of each was found and fixed); credo is advisory until #19.

Docs: `docs-dev/architecture/admin-production-split.md` v1.7 (§4.3, §4.4, §6 row 3); CLAUDE.md ("Deletes archive"); `.githooks/README.md` (the docs-only skip). No `/api` route or auth change, so there's no hub, auth or infrastructure follow-up.

Parked:
- 8, the AGENTS drift: a later hub brief.
- 9, the `docs-dev/**` docs rule: hub, if ever needed.
- 13, the skip-archived helper.

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| 2026-11-29 | plan-reviewer | Fable | Review the step 3b plan, with a view on Decisions 1 and 2 (Jason asked) | 68,447 | 3 Blockers, 5 Majors, 1 Nit; all taken into the plan before approval |
