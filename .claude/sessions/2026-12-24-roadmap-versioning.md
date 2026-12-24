---
session: Roadmap and versioning
type: ops
status: active
opened: 2026-12-24
version: "0.4"
plan: ~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md   # approved 2026-12-24; copied to .claude/plans/ at close
issue: "#43"
---

# Session: Roadmap and versioning (ACTIVE)

## Problem

Enforcement has no roadmap (#43, the hub's devkit brief of 2026-12-01). The only one, `docs-dev/ROADMAP.md`, dates from January 2025. Meanwhile 37 issues and 12 session docs are open, prod 0.3.0 is 11 packages below the fleet's security floors, and GlitchTip has 7 open errors. `.gitignore`'s `.claude/*` also hides `.claude/versions/`, so drift shows ROADMAP MISSING.

Aim: a roadmap per version line, with v0.4 active ("safe and correct", Jason 2026-12-24), so the backlog is ordered. Pruning is hard (Jason, 2026-12-24).

Plan: `~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md`, approved 2026-12-24.

## Todo

- ✅ Design: read the 8 pending/suspended docs and #10's state; draft the rows
- ✅ Build: un-ignore `.claude/versions/`; write v0.2, v0.3 (from CHANGELOG) and v0.4
- ✅ Build: close the superseded session docs; tag the rest with `version:` where they fit a row
- ⬜ Verify: Jason reorders v0.4 (the stop); pass rules 1–5
- ⬜ Close: the GitHub closes (#43, #1, #7, #10 if done) on Jason's go; session close

## Pass rule (fixed)

1. `git check-ignore .claude/versions/v0.4.md` prints nothing, and the 3 roadmap files are committed.
2. `session_index.py --check` passes, and `--versions` lists v0.4 as active with this session.
3. `drift.sh --repo enforcement` (in the hub) shows ROADMAP PASS and INDEX PASS.
4. Every open issue number from `gh issue list --state open` appears in `v0.4.md` (scripted grep: 0 missing).
5. Every pending or suspended session doc is on a row or closed.
6. Jason has approved v0.4's Must order.

**The stop:** after drafting `v0.4.md`, before any commit, show Jason the Must and Should order to reorder. Also stop if a session doc's state is unclear from reading it.

## Scope

- **In:** `.gitignore` (`!.claude/versions/`); `.claude/versions/v0.2.md`, `v0.3.md`, `v0.4.md`; the frontmatter and status of the stale session docs; this doc.
- **Out:** any code, dependency, CI or devkit copy (each is a v0.4 row for its own session); CHANGELOG (`Changelog: none — planning only`); the other repos.
- **Cross-service:** none. `drift.sh` in the hub is only read. Image roles: none.

## Dependencies

- ✅ `2026-12-07-deploy-0-3-0` (0.3.0 in prod: the last release)

## Runs that write (each Jason's go)

- The push to GitHub.
- Closing #43, #1 and #7 (and #10 if it's done), with a closing comment each.

## Parking list

- The hub: its fleet pin is behind this PC (Finding 6), and enforcement is crawlable in prod for its web-filter row (Finding 2). A message at close.
- Pre-push will rebuild the Dialyzer PLT on the new OTP (the guard's hint); expect a slow first push.

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Note | #10 | Done in fact: the legacy data reached prod at the cutover (`2026-12-04-legacy-notice-merge`, `2026-12-01-admin-split-cutover`); a final dump is in the stack's restic repo; `ehs_enforcement_app` is stopped. Dropping the legacy DB is stack's | Take | v0.4 "Not this version"; close #10 (Jason's go) |
| 2 | Note | `2026-11-27-crawlable-public-site` | Delivered at the cutover: `check-crawlable.sh` passed in prod on 2026-12-06; its open todos (branch commit, prod step 3) were overtaken | Take | Close the doc; tell the hub (its web-filter row) |
| 3 | Major | offenders | The offender totals are still unmaintained: 6 of 33,057 published offenders have `total_cases` > 0 (dev `public`, 2026-12-24) | Take | v0.4 Must row |
| 4 | Note | #41 | 0.2.0's CHANGELOG says re-scraping a known HSE case now updates it (`46ec655d`), yet #41 is open | Take | The #41 row checks it first |
| 5 | Note | `.gitignore:141` | `.claude/*` hid `.claude/versions/` (#43's comment) | Take | `!.claude/versions/` (`882fae11`) |
| 6 | Major | the toolchain guard | The roadmap commit was refused: this PC's Homebrew has Erlang 29.2.1 and Node 26.15.1, the fleet pin (hub master and ours) 29.1.3 and 26.14.0 | Take (Jason, 2026-12-24: move enforcement's pin) | `d22ffe94`: `.tool-versions`, both Dockerfiles (hexpm has 1.20.5 on 29.2.1 only for Debian `bookworm-20261218`), CLAUDE.md. Ahead of the hub until it follows; the hub is told |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| 2026-12-24 | — | — | None planned | — | — |
