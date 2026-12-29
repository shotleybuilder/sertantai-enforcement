---
session: HSE raw null cases
type: bugfix
status: active
opened: 2026-12-28
version: "0.4"
plan: ~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md
---

# Session: HSE raw null cases (ACTIVE)

Plan approved by Jason 2026-12-29 (`~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md`).

## Problem

Some case files in the HSE raw store are `null`: HSE answered `GetCaseById` with `null`, most likely because the case was withdrawn from its register (for example `cases/4837287/case.json.gz`, 2026-12-03). `EhsEnforcement.Scraping.Hse.RawLoader` reports each one as an error ("HSE raw load: cases/<id> failed: {:ok, nil}"; GlitchTip ENFORCEMENT-BACKEND-D and -E, 2026-12-16). Found in `2026-12-28-tenant-dashboard-agencies`.

**On resume (2026-12-29):** the error side was already fixed by `c86d83cc` (2026-12-24, v0.3.2): a null body is counted `withdrawn` with a warning, with a test. What's left is the held record, which stays live. Jason chose to archive it.

## Aim

When HSE withdraws a case or notice we already hold, the raw loader archives the held record (so the next release unpublishes it), and restores it if HSE republishes it.

## Scope

- **In:** `Scraping.Hse.RawLoader` (reads `Case`/`Notice` incl. `:read_archived`; `Ash.destroy` on `Offence`, `Case`, `Notice`; `:unarchive`); `raw_loader_test.exs` and `test/support` `HseRawStore`; `lib/ehs_enforcement/scraping/CLAUDE.md`; CHANGELOG; the v0.4 row (already there).
- **Out:** offenders (the existing clean-up), enrichments (never deleted), the live HSE scrapers, `tools/hse-pull`, other agencies, policies, `/api` routes.
- **Image role:** admin only. **Cross-service:** none.

## Pass rule

1. The new loader tests pass: a withdrawal archives the held case and its offences; a held notice; nothing held is withdrawn only with no error; a record with an enrichment is kept with a warning; a return restores the case and its offences and the update lands.
2. The existing "a withdrawn record" test still passes with `errors: 0`.
3. All the profile's checks pass (both roles, compile, format, credo, codegen with no migration, Dialyzer, Sobelow, audit).

**The stop:** archiving needs a schema change; the release draft doesn't turn archived rows into deletes; `Ash.destroy` on a case refuses for a reason other than an enrichment; half the time box (1 hour).

## Todo

- ⬜ Build: withdrawal archives the held case or notice (offences first, one transaction; enrichment kept with a warning); `archived` count
- ⬜ Build: a return restores an archived record and its offences before processing
- ⬜ Build: the 5 loader tests (archive case, archive notice, nothing held, enrichment kept, return restores)
- ⬜ Verify: all checks, both roles
- ⬜ Build: moduledoc, scraping CLAUDE.md, CHANGELOG, v0.4 row
- ⬜ Close: `/sertantai:session-close`; note that GlitchTip D/E (and 8, 9, A, B, C from `c86d83cc`) can be resolved by Jason

## Runs that write

Commits by path. Jason's go: the push. No dev DB writes (the 2 dev cases archive when `:load_hse_raw` next re-reads them, after a deploy or `mix hse.raw_load --from-start` on Jason's go). No deploy.

## Findings

| # | Finding | Triage | Fix |
|---|---|---|---|
| 1 | The stub's error was already fixed by `c86d83cc` (v0.3.2); GlitchTip D/E last seen 2026-12-16. Local store: 2 null bodies (cases 4831449, 4837287), held live in dev `workbench` with 2 and 1 offences, no enrichments, not in `public`. | Scope moved to archiving the held record (Jason, 2026-12-29) | This session |

## Parking

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
