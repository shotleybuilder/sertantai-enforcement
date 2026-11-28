---
session: Admin/Production Architecture
type: review
status: active
opened: 2026-11-28
plan: ~/.claude/plans/sharded-noodling-fox.md   # approved 2026-11-28; copied to .claude/plans/ at close
---

# Session: Admin/Production Architecture (ACTIVE)

## Problem

Legal was split into a local admin workbench (legal) and a production SaaS (compliance), sharing one Postgres in dev, with the prod DB updated from the workbench. Enforcement likely needs the same split, which takes all admin paths out of prod. Two problems remain with legal's split: a local app can't easily be shared with more than one user, and it can't be used away from the PC it runs on. #15 (auth alignment) is on hold until this is decided.
Plan: `~/.claude/plans/sharded-noodling-fox.md`, approved 2026-11-28.

## Todo

- ⬜ Read: legal's split plan and its 6 session docs. Ask the legal and compliance sessions what friction remains (the shared dev DB, prod DB updates, deploys, remote use).
- ⬜ Read: inventory enforcement's admin versus tenant split (routes, scrapers, jobs, tables, frontend pages).
- ⬜ Review: web research on patterns A–D against the criteria, with sources.
- ⬜ Review: draft `docs-dev/architecture/admin-production-split.md` (problem, options scored against the criteria, recommendation, migration outline, effects on #13, #15, #16 and #17 and on the other apps).
- ⬜ Triage: a Fable `plan-reviewer` reviews the decision doc. Triage each finding in the session doc.
- ⬜ Fix: revise the doc, then put the recommendation to Jason as `## Decision 1`.
- ⬜ Close: `/session-close`. Commit the doc, the session doc, the plan and the review report by path (Jason's go). Write the new #15 scope. Draft notes to the peers, which are sent on Jason's go.

## Pass rule (fixed)

1. The doc exists and covers every pattern A–D, plus any the research adds, scored against all 9 criteria, with at least one source per pattern.
2. It makes one recommendation and gives the reason, a migration outline in at most 8 steps, and its effect on #13, #15, #16 and #17 and on legal, compliance, the hub, auth and the stack.
3. The friction answers from legal and compliance are recorded in this doc. If a peer can't answer, the doc says so.
4. The plan-reviewer report is saved in `.claude/reviews/`, and every finding has a triage of Take, Contest (with evidence) or Parked.
5. `git diff --stat` shows only docs: the decision doc, this session doc, the plan copy and the review report.

**The stop:** go back to Jason before carrying on if the research points to changing legal or compliance as well; if the recommendation needs a change to auth's model (an app-owner or admin role); if the peers' friction contradicts the legal split's recorded outcome; or if the plan-reviewer finds a Blocker.

## Scope

- **In (read-only):** legal's split plan, sessions, deploy and sync setup; compliance's data access; enforcement's routes, controllers, scrapers, Mix tasks, jobs, tables and frontend admin routes; the stack compose and nginx for enforcement, legal and compliance; web sources.
- **Written:** `docs-dev/architecture/admin-production-split.md`, this doc, the review report in `.claude/reviews/`.
- **Out:** app code, config, migrations, the dev DB, other repos (questions to peers only), prod.
- **Cross-service:** may affect legal, compliance, the hub (tile, admin sign-in), auth (an admin or app-owner role) and the stack (nginx, a private network or tunnel). Recorded here only; changes are later sessions.

**Criteria:** (1) more than one admin user; (2) use away from the PC; (3) data safety and a clear source of truth; (4) prod attack surface; (5) cost and ops load; (6) scraper fit; (7) admin identity and #15; (8) fit with legal and compliance; (9) migration effort.

**Patterns:** A local workbench reached remotely (private network or gated tunnel); B admin as a separate hosted service; C control and data planes split; D staging DB then publish.

## Dependencies

- ✅ Session model alignment (closed 2026-11-27)
- ⬜ Answers from the legal and compliance sessions

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
