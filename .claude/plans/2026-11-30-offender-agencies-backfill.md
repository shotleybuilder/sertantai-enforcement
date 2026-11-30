# Plan: Backfill offender agencies (#30)

**Type:** `bugfix` · **Issue:** #30 · **Session:** new, `.claude/sessions/2026-11-30-offender-agencies-backfill.md`
**Depends on:** `2026-11-29-offender-agencies-pool` (#26, closed): Offender `:add_agency` and `EhsEnforcement.Enforcement.OffenderAgencies` exist.

## Context

The dev DB (`workbench`, live rows only, measured today):

| Offenders with records whose `agencies`… | Count |
|---|---|
| are empty | 2,991 |
| are missing at least one agency they have records for | 53 |
| list an agency they have **no** records for (HSE 3,055, EA 3,231, ORR 47) | 1,836 offenders; 3,375 have no records at all (inserted Aug–Nov 2025) |

The tool the issue names, `lib/mix/tasks/populate_offender_agencies.ex`, can't be used as it is:
- it does the per-offender table scan that #26 removed: for each of ~3,000 offenders, `Ash.read` every case and every notice (55k rows), then N+1 `Ash.load(:agency)`;
- it handles only empty arrays, so the 53 partial ones would be missed;
- it overwrites with `:update` rather than adding.

It is right on two counts: it writes agency names, and it runs as `Actor.system("mix:populate_offender_agencies")`.

**Aim:** every live offender's `agencies` contains the name of every agency it has a live case or notice from. Agencies are added, never removed.

## Approach

1. **Test first.** Add `test/ehs_enforcement/enforcement/offender_agencies_backfill_test.exs`. It builds offenders through Ash:
   - one with empty agencies but a case;
   - one with a notice from a second agency missing from its list;
   - one already complete;
   - one listing an agency it has no records for.

   It asserts:
   - a dry run reports 2 offenders and 2 (offender, agency) pairs, and writes nothing;
   - a real run fixes both, leaves the complete one unchanged and **keeps** the extra agency;
   - a second run finds 0;
   - an archived case's agency isn't added.

   The new test fails on HEAD because `backfill/1` doesn't exist yet.
2. **Code.** Add `OffenderAgencies.backfill(opts)` to `lib/ehs_enforcement/enforcement/offender_agencies.ex`. Its opts are `actor:` (required), `dry_run:` and `limit:`.
   - Reads, one per resource, using `Ash.Query.select`:
     - Agency `[:id, :name]`;
     - Case `[:offender_id, :agency_id]`;
     - Notice `[:offender_id, :agency_id]`;
     - Offender `[:id, :agencies]`.

     Archival hides archived rows.
   - It builds the wanted set per offender in memory (about 55k small tuples), then the missing (offender, name) pairs.
   - It writes each missing pair through Offender's atomic `:add_agency`. Because the action only adds, a scrape running at the same time can't lose an agency.
   - It returns `%{offenders: n, pairs: n, updated: n, errors: [...]}`.
3. **Mix task.** Rewrite `populate_offender_agencies.ex` as a thin wrapper around `backfill/1`. It keeps `--dry-run` and `--limit`, uses its existing system actor, and drops the per-record scan and `verify_results`. It logs the counts and up to 5 sample pairs.
4. **Dev (Jason's go).**
   - Take a fresh backup.
   - Do a dry run and record the counts (expected about 3,044 offenders).
   - Do the real run.
   - Re-run the SQL check, and spot-check 5 offenders against their cases and notices.

## Scope

- **In:** `OffenderAgencies.backfill/1`, the `populate_offender_agencies` mix task and the new test file.
- **Out:**
  - **Removing agencies an offender has no records for** (1,836 offenders): these may be offenders whose records were lost in the 2025 data loss, or offenders matched before a failed create. That's a Finding and an issue (Jason's go), not this session.
  - **Prod's run:** after step 8.
  - The scrapers.
  - Any new Offender action or migration.
- **Image role:** admin (a mix task on the working copy). The tenant run only compiles the module and must stay green.
- **Cross-service:** none.

## Pass rule (fixed)

1. The new test fails on HEAD (recorded) and passes after.
2. Both roles have 0 failures (admin ≥ 1,221 + new; tenant ≥ 37).
3. The mix task holds no `Ash.load` and no per-offender `Ash.read` (grep).
4. Format is clean, credo is clean on the changed files, there are no new compile warnings in a changed file, and `mix ash.codegen --check` shows no pending migration.
5. **Dev (Jason's go):**
   - the dry run reports a count and writes nothing (checked with the SQL check before and after);
   - after the real run, the SQL check shows 0 empty-with-records and 0 missing-some;
   - the extra-agency count is unchanged;
   - 5 spot-checked offenders match their records' agencies;
   - the run takes under 5 minutes.
6. CI's `Test admin` and `Test tenant` are green on the pushed code commit (Jason's go to push).

**The stop:** go back to Jason if:
- the in-memory read of cases and notices is too slow or too large (more than 2 minutes, or memory trouble), which would need a different approach such as an aggregate or batched reads;
- the real run's errors are more than 0;
- the counts move in a way the add-only logic can't explain.

## Todos (phases of `bugfix`)

- ⬜ Reproduce: backfill test (4 offender shapes, dry run, archived), fails on HEAD
- ⬜ Fix: `OffenderAgencies.backfill/1` (4 selects, `:add_agency` per missing pair); mix task wraps it
- ⬜ Verify: both roles green; format, credo, warnings, codegen check
- ⬜ Verify: push (Jason's go), both CI test jobs green
- ⬜ Verify in dev: backup, dry run, real run, SQL check + 5 spot checks (Jason's go)
- ⬜ Close (#30 comment; extra-agencies issue — Jason's go)

## Agents

`summariser` (Haiku) for long test output if needed. No Fable agents.

## Runs that write (each needs Jason's go)

1. Pushes to GitHub.
2. The dev backfill: a backup, then the real run against `sertantai_enforcement_dev`.
3. GitHub: a comment on #30, and a new issue for the extra agencies.

## Time box

1.5–2 hours.
