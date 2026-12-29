---
session: AI processing annex
type: ops
status: active
opened: 2026-12-29
version: "0.4"
issue: "#68"
plan: ~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md
---

# Session: AI processing annex (ACTIVE)

Plan approved by Jason 2026-12-29 (`~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md`).

## Problem

#68 (the hub's brief): each fleet app lists its AI features in `docs/ai-processing.md` from `sertantai-hub/devkit/ai/templates/ai-annex.md`, and none that uses personal data goes on before its section, the subprocessor row, a TRA and Jason's sign-off. Enforcement has five features on one AI client, not one: enrichment (unwired) and the CAA, MCA, NRW and ORR parsers. Prod's provider is believed blank, but no one has read it.

## Aim

All of enforcement's AI features are listed in `docs/ai-processing.md`, and the prod provider is confirmed off, by a read.

## Scope

- **In:** `docs/ai-processing.md` (new); `docs-dev/ai/README.md`; CLAUDE.md; CHANGELOG; possibly `test/ehs_enforcement/ai/client_test.exs`.
- **Out:** switching anything on; the notice; removing enrichment; the TRA, DPA and subprocessor rows; the `docs/README.md` index (#59).
- **Image role:** admin (no behaviour change). **Cross-service:** the hub's "Adopted by" table (a note).

## Pass rule

1. Prod read: the provider is blank or `none` in both containers and no AI key is set; `workbench.enrichments` is 0. Or the stop.
2. The annex follows the template, has all five features with personal data and status, and invents nothing ("to do" where unknown).
3. Every data field it names is checked against the code.
4. A test shows a blank or unset provider gives `Client.Disabled`.
5. The profile's checks pass if code changed.

**The stop:** prod has a provider or key set; a template field needs a decision only Jason or the solicitor can make; half the time box (1.5 h).

## Todo

- ⬜ Review: prod read of the AI env names and the enrichments count (Jason's go)
- ✅ Build: `docs/ai-processing.md`, the features table and the five sections, from the code
- ✅ Build: the off-by-default client test (if missing)
- ✅ Build: `docs-dev/ai/README.md`, CLAUDE.md line, CHANGELOG
- ✅ Verify: fields checked against the prompt builders; checks pass
- ⬜ Close: `/sertantai:session-close`; on Jason's go, the #68 comment and close and the hub note

## Runs that write

Commits by path. Jason's go: the prod read (names only), the push, the #68 comment and close, the hub message. No DB writes.

## Findings

| # | Finding | Triage | Fix |
|---|---|---|---|
| 1 | There are five AI features, not one. Enrichment and the ORR parser have no caller. MCA's parser runs by hand (2010–19). CAA's runs by hand for the legacy PDFs. NRW's is in the weekly scrape, with a regex fallback while AI is off. | Take | Annex (`3fd475b3`) |
| 2 | The off-by-default test already exists (`client_test.exs:20`: nil, "", "  ", none give `Disabled`). | No change | — |
| 3 | An enrichment isn't archived with its case, and the HSE loader keeps a withdrawn record that has one. So erasure doesn't reach it yet. | Open question, in the annex | Annex, to do before switching on |

## Parking

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
