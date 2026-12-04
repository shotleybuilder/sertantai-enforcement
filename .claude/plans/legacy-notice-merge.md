# Plan: Legacy Notice Merge

**Type:** `ops` · **Session:** `2026-12-04-legacy-notice-merge` (pending, to be resumed as active) · **Issue:** #18 (feeds 8d)
**Aim:** add to dev's `workbench` the 7,181 notices that only the legacy prod DB has, so that 8d's restore from dev loses nothing.
**Version:** none (the repo has no `.claude/versions/`). It's a prerequisite of 8d.

## Context

Jason decided on 2026-12-04 that prod's data at the cutover is dev's `workbench` plus a legacy merge. A read-only check today parsed the legacy dump's notices with `pg_restore -a -t notices` into the scratchpad, and compared them with dev's `workbench`. It reproduces the diff report's figures exactly:

| Legacy notices | Count | Action |
|---|---|---|
| HSE, `(agency, regulator_id)` not in dev | **3,548** | create |
| EA, `(agency, regulator_id)` not in dev | **3,633** | create; none of them share a `regulator_id`, so the unique identity holds |
| HSE junk: type "Enforcement Notice", no URL | 3,333 | skip |
| HSE already in dev | 28,530 | skip |
| EA already in dev | 1,146 | skip; dev's version is kept. Those whose date, legal section or event reference differ (about 657) go to a report |
| The new notices' offenders that dev lacks | 6 HSE + 15 EA = **21** | resolve from the legacy `offenders` rows |

- The agency UUIDs are the same in dev and legacy: hse `e6bfd4d4…`, ea `8f144829…`.
- The legacy notice columns are a subset of `Notice`'s attributes, plus `airtable_id`, which is dropped.

## Approach

**1. `EhsEnforcement.Maintenance.LegacyNotices`** (`lib/ehs_enforcement/maintenance/legacy_notices.ex`), made of pure functions plus Ash calls:
- `read_copy(text)`: parses `pg_restore`'s COPY text (tabs, `\N` for null, the `\t \n \\` escapes) into maps, using the column list from the `COPY` line.
- `classify(legacy_notices, dev_keys)`: puts each notice into `:new`, `:junk`, `:in_dev` or `:conflict` with the rules above. `dev_keys` is a map from `{agency_id, regulator_id}` to the date, legal section and event reference; it is read with `Ash.read` (`:read`, the actor) and selects only those fields.
- `create(notice, offender_id, actor)`: `Ash.create(Notice, attrs, action: :create, actor:)`, passing `agency_id` and `offender_id` as arguments. These are the direct-ids branch of `notice.ex`'s `:create`: no lookup and no Companies House. New UUIDs are fine, because identity is `(regulator_id, agency_id)`.
- **Offenders:**
  - if the legacy `offender_id` exists in dev, it's used;
  - otherwise the legacy offender row goes to `Offender.find_or_create_offender/2` (`offender.ex:513`; name and postcode, then fuzzy, then create). That reuses dev's renamed or merged offender where there is one.

**2. `mix ehs.legacy_notices`** (`lib/mix/tasks/ehs.legacy_notices.ex`):
- `--dump PATH` runs `pg_restore -f - -a -t notices` (and `-t offenders`) itself, so there's no scratch Postgres and no restore.
- **Dry run by default:** it prints the counts per class. `--write` creates.
- `--report PATH` writes the conflicts as TSV: `regulator_id`, then each differing field's legacy and dev values.
- The actor is `Actor.system("mix:legacy_notices")`.
- **Idempotent:** a second run classes everything as `:in_dev`.

**3. Tests** (`test/ehs_enforcement/maintenance/legacy_notices_test.exs`, DataCase, `test_actor()`):
- the COPY parser: escapes and nulls;
- classify: each class, including the junk rule and a conflict;
- the create path: a new notice is created with the right agency and offender; a missing offender is resolved through `find_or_create_offender`; a second run creates 0.

## Scope

- **In:** the module, the mix task and the tests listed above, and the session doc.
- **Out:**
  - prod and the legacy DB;
  - cases (dev already has every legacy case);
  - the legacy-only tables (users, tokens, events, scrape sessions);
  - changing any resource or migration;
  - the offenders' stored totals (`total_notices`, `agencies`): logged as a finding for `2026-11-28-offender-totals`.
- **Image role:** admin only; it's a mix task in dev.
- **Cross-service:** none.

## Pass rule (fixed)

1. The dry run prints exactly: new HSE 3,548; new EA 3,633; junk 3,333; HSE in dev 28,530; EA in dev 1,146 (of them, the conflict count written to the report); 21 offenders to resolve.
2. **`--write` on dev** (Jason's go) leaves:
   - `workbench.notices` live rows going from 48,061 to **55,242**;
   - HSE notices with a 2025 action date going from 24 to at least 1,800;
   - 0 errors.
3. **A second dry run** shows 0 new.
4. The new tests pass, and the profile's Checks pass (both roles' suites, compile, format, credo, codegen check, dialyzer, sobelow; no frontend change).
5. The close: the index check is clean, `git status` is clean, and 8d's doc records the counts.

**The stop:** back to Jason if:
- a count in rule 1 differs;
- any create fails on a policy or a constraint;
- the merge needs a resource or migration change;
- 4 hours pass.

## Todos

- ⬜ Build: `LegacyNotices` (parse, classify, create and offenders) with tests
- ⬜ Build: `mix ehs.legacy_notices` (dry run, `--write`, `--report`)
- ⬜ Verify: the dry run against rule 1; the checks
- ⬜ Run: `--write` on dev (Jason's go); rule 2; the second dry run
- ⬜ Close: counts into 8d's doc; the offender-totals finding

## Agents

`sertantai:summariser` for long check output. No reviewers.

## Runs that write (each Jason's go)

- `--write` on the dev DB;
- the push.

The scratch files stay in the scratchpad.

## Time box

4 hours.
