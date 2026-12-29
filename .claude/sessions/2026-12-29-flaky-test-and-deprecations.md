---
session: Flaky test and CI deprecations
type: bugfix
status: closed
opened: 2026-12-29
closed: 2026-12-29
version: "0.4"
issue: "#11"
plan: .claude/plans/flaky-test-and-deprecations.md
outcome: success
summary: >
  #11 was already fixed by 2e384dcf; it is proved over 10 random seeds and two random full runs, and the last
  vacuous function_exported? refute is fixed (02e6a0ec). CI's own deprecation (Node 20 actions) is gone:
  checkout v7, cache v6, setup-node v7; CI green on 818e9e42 with no Node 20 annotation.
decisions:
  - what: Current majors for the actions (checkout v7, cache v6, setup-node v7), not the minimum node24 one
    why: Their breaking changes don't touch our usage (CI never pushes; npm caching is explicit)
    result: CI green, no deprecation annotation
lessons:
  - "Two roadmap rows were stale (an issue fixed but not closed; deprecations already gone): check git log -S and the latest CI log before planning work from a row"
artifacts:
  - test/ehs_enforcement/enforcement/dead_bulk_actions_test.exs
  - .github/workflows/ci.yml
  - .claude/versions/v0.4.md
---

# Session: Flaky test and CI deprecations (CLOSED)

Plan approved by Jason 2026-12-29 (`~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md`).

## Problem

Two v0.4 Should rows: #11 (the `OrrAiPdfParser` "module exports expected functions" test fails when the module isn't loaded yet) and the deprecations CI shows since the toolchain move. Exploring found #11 fixed by `2e384dcf` (2026-11-28) but never closed, with one vacuous `refute function_exported?` left in `dead_bulk_actions_test.exs`; and the deprecations row out of date (xref and yamerl gone), with CI now warning that `actions/checkout@v4` and `actions/cache@v4` target Node 20.

## Aim

Close #11 with proof, and leave CI with no deprecation warnings that come from this repo.

## Scope

- **In:** `test/ehs_enforcement/enforcement/dead_bulk_actions_test.exs`; `.github/workflows/ci.yml`; `.claude/versions/v0.4.md`; CHANGELOG only if something qualifies.
- **Out:** the deps' type warnings (upstream), `lib/`, the hub's workflows, the two-pass migrate's "redefining module" lines.
- **Image role:** none. **Cross-service:** none (a hub heads-up message, on Jason's go).

## Pass rule

1. `orr_ai_pdf_parser_test.exs` passes 10/10 random seeds; the full admin suite passes twice with random seeds.
2. `dead_bulk_actions_test.exs` loads its modules before its refutes, and passes.
3. CI on the pushed commit is green with no "Node.js 20 is deprecated" annotation.
4. The profile's backend checks pass (frontend untouched).

**The stop:** the flake reappears with the module loaded; an action's new major needs more than version pins; half the time box (45 minutes).

## Todo

- ✅ Build: `dead_bulk_actions_test` loads its modules before the refutes
- ✅ Verify: the ORR parser test ×10 random seeds; the full suite ×2 random seeds
- ✅ Build: `ci.yml` actions to current majors (release notes read; checkout, cache, setup-node)
- ✅ Verify (after Jason's push go): CI green with no Node 20 deprecation annotation
- ✅ Build: roadmap rows (deprecations row rewritten to what was found; both ticked)
- ✅ Close: `/sertantai:session-close`; #11's comment and close wait for Jason's go (Parking); comment on and close #11 with `2e384dcf` and this session's commit

## Runs that write

Commits by path. Jason's go: the push; the #11 comment and close; the hub heads-up. No DB writes, images or deploy.

## Findings

| # | Finding | Triage | Fix |
|---|---|---|---|
| 1 | #11 was fixed by `2e384dcf` (2026-11-28) and never closed. Proof: the ORR test passes 10/10 random seeds (4304, 1364, 18005, 7014, 9342, 29940, 16971, 595, 26837, 13557); the full admin suite passes with seeds 15919 and 8752 (1,663 each). `dead_bulk_actions_test` refuted `function_exported?` on unloaded modules (vacuous). | Fixed | `02e6a0ec` (loads first; a live-interface control) |
| 2 | The deprecations row was out of date: `xref: [exclude: …]` gone from `mix.exs`, yamerl's `catch` warning gone. CI's own deprecation was Node 20 for `actions/checkout@v4`/`cache@v4`. The remaining CI warnings are deps' type warnings (ash_cookie_consent `get_session/2`, `merge_consents/2`; ash_json_api `router.ex:39`; sentry `metrics.ex:120`), upstream. | Fixed the Node 20 part; deps upstream | `02e6a0ec` (checkout v7, cache v6, setup-node v7) |
| 4 | CI run 52595951918 on `818e9e42`: success. Annotations: no Node.js 20 warning. 10 × "Unexpected any" are frontend lint warnings (allowed by the profile; seen because the `ci.yml` change ran the frontend job). | Pass | — |
| 3 | The hub's `ci.yml` and `fleet-status.yml` pin `actions/checkout@v4`, with the same Node 20 deprecation fleet-wide. | Parked: a heads-up to the hub (Jason's go) | — |

## Parking

- #11: comment (`2e384dcf` fixed it; `02e6a0ec` proved it and fixed the vacuous refute) and close — Jason's go.
- The hub heads-up (Finding 3) — Jason's go.

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| — | none | — | — | — | — |

## Outcome

#11 is proved fixed, and CI's own deprecations are gone.

Pass rule:
1. **PASS.** The ORR parser test passes 10 of 10 random seeds, and the full admin suite passes twice with random seeds (1,663 each time).
2. **PASS.** `dead_bulk_actions_test` loads its modules first, has a live-interface control, and passes.
3. **PASS.** CI is green on `818e9e42`, with no "Node.js 20 is deprecated" annotation.
4. **PASS.** The pre-commit and pre-push hooks ran every backend check in both roles. The frontend wasn't touched.

Docs: none changed, since the work was tests and CI only. Changelog: none, since no audience sees a test or CI change.
