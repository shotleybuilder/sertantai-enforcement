---
session: Scrape errors and 0.3.2
type: bugfix
status: active
opened: 2026-12-24
version: "0.4"
plan: ~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md   # approved 2026-12-24; copied to .claude/plans/ at close
depends_on: [2026-12-24-security-floors]
---

# Session: Scrape errors and 0.3.2 (ACTIVE)

## Problem

GlitchTip has 7 open enforcement-backend errors from 0.3.0's scheduled scrapes (2026-12-08 to 2026-12-16):
- **NRW** (86, 87, 88): an empty `AI_ENRICHMENT_PROVIDER` becomes the provider `:""`, and prod has no AI;
- **CAA** (94): `pdftotext` isn't in the image;
- **MCA** (95, ×10): known cases are re-created and logged as errors;
- **HSE raw load** (97, 98): two cases HSE has withdrawn (`case.json.gz` is `null`) are logged as failures.

This is v0.4 Must row 3. Jason, 2026-12-24: NRW falls back to the regex parser when AI is off, and this session releases and deploys 0.3.2.

Plan: `~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md`, approved 2026-12-24.

## Todo

- ⬜ Reproduce: a failing test for each cause (AI config and Disabled, NRW without AI, MCA duplicate, HSE withdrawn)
- ⬜ Fix: AI off as a state (`runtime.exs` helper, `Client.Disabled`, `enabled?/0`)
- ⬜ Fix: NRW regex fallback; MCA duplicate as existing; HSE `:withdrawn`
- ⬜ Fix: `poppler-utils` in the image
- ⬜ Verify: the profile's Checks; push (your go); CI green
- ⬜ Verify: release 0.3.2, build, local check, dev (start gate)
- ⬜ Verify: prod (prod gate); `pdftotext` in prod; GlitchTip resolved (your go)
- ⬜ Close: Findings (withdrawn cases), stack told, session close

## Pass rule (fixed)

1. Each cause has a test that fails before its fix and passes after (5 tests or groups).
2. The profile's Checks all pass.
3. 0.3.2 runs healthy in dev, then in prod (the deploy process' checks, Jason's dev and prod checks); `pdftotext -v` runs in the prod admin container.
4. After the deploy, the 7 GlitchTip issues are resolved (marked in GlitchTip, on Jason's go). None returns on the next run of its job; the jobs that run within the session window are checked, and the rest are named for the next session.
5. v0.4 Must row 3 ✅; the withdrawn-case question is in the Findings, with Jason's answer or parked.

**The stop:**
- a fix needs a migration, or a change to a resource's identity or policy;
- the NRW regex parser fails its own fixtures (then it's skip-cleanly, back to Jason);
- `poppler-utils` adds more than 50 MB to the image;
- any deploy step fails;
- 4 hours pass.

## Scope

- **In:**
  - `config/runtime.exs`;
  - `lib/ehs_enforcement/ai/client.ex` and a new `ai/client/disabled.ex`;
  - `scraping/api/nrw_coordinator.ex`;
  - `scraping/mca/mca_prosecution_processor.ex`;
  - `scraping/hse/raw_loader.ex`;
  - `Dockerfile`, `Dockerfile.debug`;
  - their tests;
  - `docs-dev/ai/README.md`, CHANGELOG, this doc and v0.4's row.
- **Out:** turning AI on in prod; archiving withdrawn HSE cases (Jason's question); updating known cases (#41); MCA's 2020 404 (the rest of #28); any `/api` change.
- **Cross-service:** none. The admin image's behaviour changes (both images get `poppler-utils`). Stack's compose is unchanged; stack is told.

## Dependencies

- ✅ `2026-12-24-security-floors` (0.3.1 in prod)

## Runs that write (each Jason's go)

- The pushes to GitHub.
- `release.sh 0.3.2` and the tag.
- The Docker builds and `push.sh`.
- `deploy-dev.sh`.
- Every prod stage.
- Resolving the GlitchTip issues.
- The message to stack.

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
