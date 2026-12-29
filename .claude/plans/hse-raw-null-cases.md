# Plan: HSE raw null cases (resumes the pending stub `2026-12-28-hse-raw-null-cases`)

**Type:** `bugfix` · **Version:** `"0.4"`. No row on the roadmap yet; this adds a Should row, "HSE withdrawals archive the held record".
**Aim:** when HSE withdraws a case or notice we already hold, the raw loader archives the held record, so the next release unpublishes it. If HSE later republishes the record, the loader restores it.

## Context

- **The error side is already fixed.** `c86d83cc` (24 Dec, released in v0.3.2, live in 0.3.8) counts a null body as `withdrawn` and logs a warning. It has a test (`raw_loader_test.exs`, "a withdrawn record"). GlitchTip D and E were last seen on 16 Dec, so the stub's premise is out of date.
- **What's left.** The held record stays live:
  - the local store has 2 null bodies: cases 4831449 and 4837287, and no notices;
  - dev's `workbench` holds both, unarchived, with 2 and 1 live offences and no enrichments;
  - neither is in `public` yet.
- **You chose to archive** the held record (2026-12-29).
- **Releases already unpublish archived rows.** `Releases.Draft` turns an archived row into a `:delete` op (`draft.ex:186`).

## Approach

All of it is in `lib/ehs_enforcement/scraping/hse/raw_loader.ex`.

1. **On a withdrawal** (`read_detail` gives `{:withdrawn, dir}`):
   - Find the held record by agency `:hse` and `regulator_id`. The id is the folder name in `cases/<id>` or `notices/<id>`.
   - If there is a live one:
     - archive its live `Offence` children first, then the record, with `Ash.destroy(_, actor: actor)`;
     - do it in one transaction (`Ash.DataLayer.transaction` / `Ash.transact`), so a failure leaves nothing half-archived.
   - The `NoLiveChildren` guard also counts `Enrichment`, and an enrichment can't be archived (its destroy is a real delete). So a record with an enrichment isn't archived. Instead it's kept, with a warning: "withdrawn; held record kept: it has an enrichment".
   - Count the outcome in the summary: `withdrawn` stays, plus a new `archived` count. A record with nothing held is counted as withdrawn only, as today.
2. **On a return** (a non-null body for a record that's archived):
   - Before processing, look the record up with `:read_archived`. If it's archived, `:unarchive` it and the offences archived with it, then let the processor update it as usual.
   - Without this, `CaseProcessor`'s duplicate path can't see the archived row and logs `update_failed :not_found` as an error.
   - It restores only offences archived at or after the case's own `archived_at`, so an offence a person archived earlier stays archived.
3. **Moduledoc and the scraping CLAUDE.md** get one line each: "a withdrawal archives the held record; a return restores it."

## Scope

- **In:**
  - `Scraping.Hse.RawLoader`, which reads `Case` and `Notice` (`:read_archived`), destroys `Offence`, `Case` and `Notice` (the archive), and runs `:unarchive`;
  - `test/ehs_enforcement/scraping/hse/raw_loader_test.exs` and `test/support/` `HseRawStore`, if it needs a helper;
  - `lib/ehs_enforcement/scraping/CLAUDE.md`;
  - CHANGELOG (operators and end users: a case HSE withdraws leaves the published data at the next release);
  - `.claude/versions/v0.4.md`, for the new row.
- **Out:**
  - offenders: an offender left with no live case stays, and the existing offender clean-up handles it;
  - enrichments: never deleted;
  - the live HSE scrapers, which are switched off;
  - `tools/hse-pull`;
  - other agencies;
  - any policy or `/api` route.
- **Image role:** admin only (the loader runs in Oban there). **Cross-service:** none.

## Pass rule

1. These new loader tests pass:
   - a withdrawal archives the held case and its offences;
   - a withdrawal archives a held notice;
   - a withdrawal with nothing held counts as withdrawn only, with no error;
   - a record with an enrichment is kept, with a warning, and nothing is archived;
   - a return restores the case and its offences, and the update lands.
2. The existing "a withdrawn record" test still passes, with `errors: 0`.
3. All of the profile's checks pass: both roles, compile, format, credo, codegen (no migration), Dialyzer, Sobelow and the audit. The frontend is untouched, so the hook's light path applies.

**The stop:**
- archiving needs a schema change;
- the release draft doesn't turn the archived rows into deletes after all;
- `Ash.destroy` on a case refuses for a reason other than an enrichment;
- the time box reaches its halfway point.

## Todos

- Build: withdrawal archives the held case or notice (offences first, one transaction; enrichment kept with a warning); `archived` count
- Build: a return restores an archived record and its offences before processing
- Build: the 5 loader tests (archive case, archive notice, nothing held, enrichment kept, return restores)
- Verify: all checks, both roles
- Build: moduledoc, scraping CLAUDE.md, CHANGELOG, v0.4 row
- Close: `/sertantai:session-close`; note that GlitchTip D/E (and 8, 9, A, B, C from `c86d83cc`) can be resolved by Jason

## Agents

`sertantai:summariser` for long test or Dialyzer output. No review agents.

## Runs that write

- Commits by path.
- **Your go:** the push.
- No dev DB writes. The 2 dev cases are archived only when the admin's hourly `:load_hse_raw` re-reads them. That happens after a deploy, or with `mix hse.raw_load --from-start` on your go. It is not part of this session.
- No deploy here (batched).

## Time box

1 hour.

## Verification

- `mix test test/ehs_enforcement/scraping/hse/raw_loader_test.exs`, then the full checks in both roles.
- Read the diff, to confirm that the archive path uses only `Ash.destroy` / `:unarchive` with the actor, and that nothing in it is `authorize?: false`.

## Changed during the build (2026-12-29)

Approach step 2 (a return restores the record) was dropped on Jason's call. Nothing records who archived a row, so an auto-restore could undo a person's archive, such as a duplicate. Instead, a body again for an archived record is counted `returned` and left archived, with a warning (Finding 2).
