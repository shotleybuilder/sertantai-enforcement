---
session: Security floors and 0.3.1
type: ops
status: active
opened: 2026-12-24
version: "0.4"
plan: ~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md   # approved 2026-12-24; copied to .claude/plans/ at close
issue: "#54, #55, #58, #62"
depends_on: [2026-12-24-roadmap-versioning]
---

# Session: Security floors and 0.3.1 (ACTIVE)

## Problem

Prod runs 0.3.0, whose `mix.lock` has 34 open advisories across 11 packages: `audit.sh --repo enforcement` on 2026-12-24 lists ash (12, 4 of them high authorisation bypasses), ash_phoenix, phoenix (high), phoenix_live_view, plug, mint, hpax, postgrex, decimal, usage_rules and tidewave. CI can't go green either, because `ci.yml` pulls Postgres from Docker Hub, which refuses GitHub's runners (#62).

This is v0.4 Must row 2: the security floors, then a 0.3.x patch release in prod.

Plan: `~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md`, approved 2026-12-24.

## Todo

- ⬜ Prepare: CI's Postgres mirror and the docs-only paths-ignore (#62's lines)
- ⬜ Prepare: unlock and upgrade the 9 prod libraries; fix what the ash 3.42 changes break
- ⬜ Prepare: the dev tools (usage_rules 1.2.8, tidewave 0.9.2)
- ⬜ Prepare: the profile's Checks, the audit and drift
- ⬜ Run: push, CI green, `release.sh` patch (0.3.1) with the Security entries
- ⬜ Run: build, the local check, push the images, `deploy-dev.sh`
- ⬜ Run: prod (`deploy-prod.sh` stages)
- ⬜ Smoke-test: the prod checks and GlitchTip; close the issues; session close

## Pass rule (fixed)

1. `audit.sh --repo enforcement`: 0 mix advisories, npm clean; `mix deps.get` prints no `VULNERABLE!`.
2. `drift.sh --repo enforcement`: VERSIONS has no `BEHIND`.
3. The profile's Checks all pass (both test roles, dialyzer, sobelow, deps-audit; the frontend set).
4. CI green on the pushed HEAD (Postgres from the ECR mirror).
5. 0.3.1 healthy in dev, then in prod (tenant and admin):
   - the smoke passes;
   - the tenant gives 401 without a session, and 200 and 304 through the hub;
   - the admin gate redirects when signed out;
   - no new GlitchTip error within 30 minutes.
6. v0.4 Must row 2 is ✅, and #54, #55 and #58 are closed with a comment (Jason's go). #62 gets a comment that only its mirror and paths-ignore lines are done, if anything is left.

**The stop:**
- an ash upgrade forces a policy, an action or an `/api` change beyond a test fixture;
- LiveView 1.2 breaks a layout or error page that isn't a one-line fix;
- `usage_rules` 1.x needs more than a `mix.exs` line and the CLAUDE.md task names;
- a migration appears (`ash.codegen --check` not clean);
- any deploy step fails;
- 4 hours pass.

## Scope

- **In:**
  - `mix.exs`, `mix.lock`, `.github/workflows/ci.yml`;
  - test or code fixes forced by the upgrade (admin and tenant), within the Ash rules;
  - CHANGELOG, the release files, CLAUDE.md (the ash line, and the `usage_rules` tasks if they move);
  - this doc and v0.4's row.
- **Out:** Oban/ash_oban (#12); the frontend dependencies (npm is clean); the other devkit-drift items; any `/api` shape change.
- **Cross-service:** none expected. Both image roles change (the libraries and the base images). auth's JWKS and JWT checks are re-tested, not changed. Stack's health is only read.

## Dependencies

- ✅ `2026-12-24-roadmap-versioning`: its 5 unpushed commits, including the toolchain move, ride in 0.3.1.

## Runs that write (each Jason's go)

- The push to GitHub (with the 5 earlier commits).
- `release.sh` (the tag).
- The Docker builds and `push.sh`.
- `deploy-dev.sh` (it dumps the dev DB and migrates).
- Every prod stage.
- Closing and commenting on #54, #55, #58 and #62.

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
