---
session: HSE raw null cases
type: bugfix
status: closed
opened: 2026-12-28
closed: 2026-12-29
version: "0.4"
plan: .claude/plans/hse-raw-null-cases.md
outcome: success
summary: >
  The null-body error was already fixed by c86d83cc (v0.3.2). This session made an HSE withdrawal
  archive the held case or notice and its offences, so the next release unpublishes it.
  A body again for an archived record is counted returned and left archived (0529ddbd).
decisions:
  - what: Archive the held record on a withdrawal
    why: Leaving it live kept a withdrawn case in the published data
    result: Archived with its offences in one transaction; an enriched record is kept with a warning
  - what: "A return leaves the record archived, with a warning (no auto-restore)"
    why: Nothing records who archived a row, so a restore could undo a person's archive (a duplicate)
    result: Counted returned; restore by hand with :unarchive
lessons:
  - "A pending stub can be overtaken: c86d83cc had already fixed its error four days before the stub was written. Check git log -S for the error text first."
  - Ash.transact wraps the function's return in {:ok, _}; return a bare value, not {:ok, value}
artifacts:
  - lib/ehs_enforcement/scraping/hse/raw_loader.ex
  - test/ehs_enforcement/scraping/hse/raw_loader_test.exs
  - lib/ehs_enforcement/scraping/CLAUDE.md
  - CHANGELOG.md
  - .claude/versions/v0.4.md
enables:
  - The 2 withdrawn dev cases (4831449, 4837287) archive at the next raw load that re-reads them
---

# Session: HSE raw null cases (CLOSED)

Plan approved by Jason 2026-12-29 (`.claude/plans/hse-raw-null-cases.md`).

## Problem

Some case files in the HSE raw store are `null`: HSE answered `GetCaseById` with `null`, most likely because the case was withdrawn from its register (for example `cases/4837287/case.json.gz`, 2026-12-03). `EhsEnforcement.Scraping.Hse.RawLoader` reports each one as an error ("HSE raw load: cases/<id> failed: {:ok, nil}"; GlitchTip ENFORCEMENT-BACKEND-D and -E, 2026-12-16). Found in `2026-12-28-tenant-dashboard-agencies`.

**On resume (2026-12-29):** the error side was already fixed by `c86d83cc` (2026-12-24, v0.3.2): a null body is counted `withdrawn` with a warning, with a test. What's left is the held record, which stays live. Jason chose to archive it.

## Aim

When HSE withdraws a case or notice we already hold, the raw loader archives the held record (so the next release unpublishes it), and restores it if HSE republishes it. (The restore was changed during the build: Finding 2.)

## Scope

- **In:** `Scraping.Hse.RawLoader` (reads `Case`/`Notice` incl. `:read_archived`; `Ash.destroy` on `Offence`, `Case`, `Notice`); `raw_loader_test.exs`; `lib/ehs_enforcement/scraping/CLAUDE.md`; CHANGELOG; the v0.4 row (already there).
- **Out:** offenders (the existing clean-up), enrichments (never deleted), the live HSE scrapers, `tools/hse-pull`, other agencies, policies, `/api` routes.
- **Image role:** admin only. **Cross-service:** none.

## Pass rule

1. The new loader tests pass: a withdrawal archives the held case and its offences; a held notice; nothing held is withdrawn only with no error; a record with an enrichment is kept with a warning; a return restores the case and its offences and the update lands.
2. The existing "a withdrawn record" test still passes with `errors: 0`.
3. All the profile's checks pass (both roles, compile, format, credo, codegen with no migration, Dialyzer, Sobelow, audit).

**The stop:** archiving needs a schema change; the release draft doesn't turn archived rows into deletes; `Ash.destroy` on a case refuses for a reason other than an enrichment; half the time box (1 hour).

## Todo

- ✅ Build: withdrawal archives the held case or notice (offences first, one transaction; enrichment kept with a warning); `archived` count
- ✅ Build: a return restores an archived record and its offences before processing — changed on Jason's call (Finding 2): a return is counted `returned` and left archived, with a warning
- ✅ Build: the 5 loader tests (archive case, archive notice, nothing held, enrichment kept, return restores). The return test checks "left archived"; the #41 test now expects `returned: 1, errors: 0`
- ✅ Verify: all checks, both roles
- ✅ Build: moduledoc, scraping CLAUDE.md, CHANGELOG, v0.4 row
- ✅ Close: `/sertantai:session-close`; note that GlitchTip D/E (and 8, 9, A, B, C from `c86d83cc`) can be resolved by Jason

## Runs that write

Commits by path. Jason's go: the push. No dev DB writes (the 2 dev cases archive when `:load_hse_raw` next re-reads them, after a deploy or `mix hse.raw_load --from-start` on Jason's go). No deploy.

## Findings

| # | Finding | Triage | Fix |
|---|---|---|---|
| 1 | The stub's error was already fixed by `c86d83cc` (v0.3.2); GlitchTip D/E last seen 2026-12-16. Local store: 2 null bodies (cases 4831449, 4837287), held live in dev `workbench` with 2 and 1 offences, no enrichments, not in `public`. | Scope moved to archiving the held record (Jason, 2026-12-29) | `0529ddbd` |
| 2 | An auto-restore on a return can't tell a withdrawal's archive from a person's (Case's event log skips destroys; no marker without a schema change), so it could bring back an archived duplicate. | Jason, 2026-12-29: warn, don't restore | `0529ddbd`: counted `returned`, left archived, warning names `:unarchive`. Before, the same case logged an error (the #41 test). |
| 3 | The 2 withdrawn dev cases aren't archived yet: the cursor is already past their null lines. They archive only when the loader reads those lines again, either when the files change or after `mix hse.raw_load --from-start`, which writes to the dev DB on Jason's go. Prod is the same. | Parked: fold into the next batched deploy's data steps | — |

## Parking

- The 2 withdrawn cases in dev and prod (Finding 3): a `--from-start` raw load, or leave them until HSE changes the files. Fold into the next batched deploy.
- GlitchTip enforcement-backend 8, 9, A, B, C, D, E (all fixed by `c86d83cc`, none seen since 2026-12-16): Jason to resolve them in GlitchTip.

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| — | none | — | — | — | — |

## Outcome

Withdrawn HSE records are archived now, so they don't stay published (`0529ddbd`).

Pass rule:
1. **PASS, with the return test as changed.** The new tests cover: a held case archived with its offences; a held notice archived; an enrichment kept, with a warning; a return left archived. The "nothing held" case is the existing test. The return line changed from "restores" to "left archived, counted returned" (Finding 2).
2. **PASS.** The existing withdrawn test passes, with `errors: 0`.
3. **PASS.** Format, compile, credo, codegen (no migration), Sobelow, the audit and Dialyzer all exit 0. Admin role: 1,663 tests pass. Tenant role: 225 pass. The frontend wasn't touched.

Docs: `lib/ehs_enforcement/scraping/CLAUDE.md` (the withdrawals line) and the loader's moduledoc. No root CLAUDE.md or `docs-dev/` change, since no route, contract or schema changed. Changelog: Fixed, for end users and operators. The roadmap row is ✅.
