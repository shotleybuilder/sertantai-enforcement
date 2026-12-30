---
session: Docs standard
type: ops
status: closed
opened: 2026-12-30
closed: 2026-12-30
version: "0.4"
issue: "#59"
plan: .claude/plans/docs-standard.md
outcome: success
summary: >
  drift DOCS PASS (was DRIFT:9). docs/README.md index written from the hub's template; six stale 2025 root
  docs and three loose docs/ files archived; the prod env checklist is a runbook and the DB setup a
  reference doc (a50426da).
decisions:
  - what: Archive the stale docs rather than delete or rewrite them
    why: The standard keeps superseded docs frozen in docs/archive/, and old session docs name them
    result: Names kept, so a search still finds them
artifacts:
  - docs/README.md
  - docs/runbooks/production-env-checklist.md
  - docs/database-setup.md
  - docs/archive/
  - CLAUDE.md
enables:
  - "#60 end-user help (the next devkit brief)"
---

# Session: Docs standard (CLOSED)

Plan approved by Jason 2026-12-30 (`~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md`).

## Problem

#59 (the hub, 2026-12-14): the fleet docs standard (`sertantai-hub/devkit/docs/README.md`). drift DOCS is `DRIFT:9`: 8 loose root docs, and no `docs/README.md` index.

## Aim

drift DOCS reads PASS for enforcement: the root holds only README, CLAUDE and CHANGELOG, and `docs/README.md` names every `docs/` entry by kind.

## Scope

- **In:** the 8 root `.md` files and three loose `docs/` files (moves only); `docs/README.md` (new); `README.md:206`; the annex's index note; one CLAUDE.md line.
- **Out:** the moved docs' content; `docs-dev/`; old session links; #60.
- **Image role:** none (docs). **Cross-service:** none.

## Pass rule

1. drift DOCS PASS.
2. The root has no `.md` but README, CLAUDE, CHANGELOG (and `usage-rules.md`).
3. No link outside `.claude/sessions/` and `docs/archive/` names an old path.
4. No Dockerfile or script names a moved file.
5. The light check passes.

**The stop:** a moved file is read by a script, a build or another repo; a doc to archive turns out current.

## Todo

- ✅ Build: `git mv` the 9 stale docs to `docs/archive/`, the checklist to `docs/runbooks/`, README_DATABASE to `docs/database-setup.md`
- ✅ Build: `docs/README.md` from the template; fix `README.md:206` and the annex note; CLAUDE.md line
- ✅ Verify: drift DOCS PASS; the greps for old paths; light check
- ✅ Close: `/sertantai:session-close`; on Jason's go, push and the #59 comment and close

## Runs that write

Commits by path. Jason's go: the push, the #59 comment and close.

## Findings

| # | Finding | Triage | Fix |
|---|---|---|---|
| 1 | `docs/admin_guides/` is from 2025, and some of it predates the HSE API move and the admin split. | Out of scope (no rewriting); the index says so | — |

## Parking

- On Jason's go: push; the #59 comment and close.

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|

## Outcome

The docs follow the fleet standard (`a50426da`).

Pass rule:
1. **PASS.** `drift.sh --repo enforcement`: DOCS PASS (it was DRIFT:9).
2. **PASS.** The root `.md` files are `README.md`, `CLAUDE.md`, `CHANGELOG.md` and `usage-rules.md`.
3. **PASS.** The old names now appear only in `.claude/sessions/` (dated history) and `docs/archive/`.
4. **PASS.** No Dockerfile or script names a moved file.
5. **PASS.** The light check passed on each commit.

Docs: `docs/README.md` (new), CLAUDE.md (where docs go), README.md (one link), and `docs/ai-processing.md` (one note). Changelog: none, since nothing changed that the four audiences see; it was a docs move. Cross-service: none.
