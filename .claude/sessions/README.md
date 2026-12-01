# Sessions

One file per unit of work: `.claude/sessions/YYYY-MM-DD-<slug>.md`. The slug is a name, never a code. The date is the day the session opened.

**Every session starts in plan mode** (`/sertantai:session-start`). The doc is written only after Jason approves the plan at ExitPlanMode. The main session keeps it up to date and commits it. The `clerk` is used only for large rewrites from dictated content (see CLAUDE.md, Agent Orchestration). Close with `/sertantai:session-close`.

Copied from sertantai-hub's (2026-11-27), which was adapted from sertantai-auth's `.claude/sessions/README.md` (2026-11-21). Adopted here under #14.

## Index and validation

- `scripts/maintenance/session_index.py` builds `sessions.db` (gitignored) from every doc's frontmatter; `--check` validates. Since 2026-12-01 it is a byte-identical copy of the hub's fleet master (`devkit/sessions/session_index.py`; the hub's `drift.sh` INDEX column checks it). Never edit it here: change the master. A repo difference would go in `scripts/maintenance/session-index.conf`; enforcement has none.
- Run `--check` before committing a session doc: it fails one whose frontmatter doesn't parse or lacks `session`, `status` or `opened` (plus `closed` and `outcome` once closed). It also checks `type` (`review`, `bugfix`, `feature`, `ops`, `meta`), that `depends_on` and `enables` are lists of strings, and that `topics` are slugs from the hub's `devkit/knowledge/topics.conf`. Enforcement has no pre-commit hook for it yet.
- Quote YAML values that contain `: `, a leading backtick or a leading quote; hub and SIF docs have silently dropped out of the index on exactly these.
- `lessons` items may be plain strings or `{title, detail, tag}`.
- At close, the plan is copied into `.claude/plans/<name>.md` and `plan:` points at the copy.

## Legacy sessions

Before 2026-11-27, enforcement's session docs were gitignored and local only, tied to a GitHub issue, and tracked through a `.current-session` marker with the `session-start-desc` / `session-end-*` commands. The 41 that survived on one machine (2025-11-15 to 2026-02-22) were committed on 2026-11-28 with frontmatter added: status and outcome taken from each doc's own status line (`z`-prefixed docs, archived at the time, are `closed`), and `closed` set to the file's last-modified date. Their filenames and bodies are unchanged, apart from a redacted RunPod pod ID and one API-key placeholder rewritten as `<your-api-key>` for the secret check. The old commands and the marker were retired on 2026-11-27 (#14). Sessions from 2026-11-27 on follow this README.

## Session types

| Type | Use for | Phases (each todo sits under one) |
|---|---|---|
| `review` | Code review of one chunk or flow | Read · Review · Triage · Fix · Verify · Close |
| `bugfix` | One bug or one class of bug | Reproduce · Find · Fix · Verify · Close |
| `feature` | New behaviour or a refactor | Build · Test · Verify in dev · Close |
| `ops` | Dev/prod environment, build, deploy, smoke test | Prepare · Run · Smoke-test · Close |

**Verify** names the environment it reaches:

- `test`: `mix test` from the repo root, `npm run test:run` from `frontend/`.
- `dev`: the browser on `localhost:5174` (Vite) against Phoenix on `:4002`, Postgres on `:5434` (`sertantai_enforcement_dev`) and Electric on `:3001`. Sign-in goes through the hub (`:5173`) and auth (`:4000`).
- `prod`: reached only in an `ops` session, through `scripts/deployment/`, with Jason's go.

## The doc at creation (from the approved plan)

```markdown
---
session: <Title>
type: review | bugfix | feature | ops
status: active          # active | pending | suspended | closed
opened: YYYY-MM-DD
plan: ~/.claude/plans/<name>.md   # approved YYYY-MM-DD; copied to .claude/plans/ at close
issue: <#N, if the work tracks a GitHub issue>   # optional
---

# Session: <Title> (ACTIVE)

## Problem

1–3 sentences: what's broken or needed, and why now. A concrete example if there is one.
Plan: `~/.claude/plans/<name>.md`, approved YYYY-MM-DD.

## Todo

- ⬜ <Phase>: <item, as approved>
- ⬜ ...                                   (at most 8)

## Pass rule (fixed)

1. <checkable condition, e.g. `mix test` and `npm run test:run` 0 failures; every Blocker fixed with a test>
2. ...

**The stop:** <when to go back to Jason before carrying on, e.g. a fix changes an `/api` route or response shape the frontend relies on, the auth contract with sertantai-auth, needs a migration, touches the dev DB volume, or touches more than N files>

## Scope

- **In:** <routes, controllers, plugs, Svelte routes and stores, files>
- **Out:** <what this session won't touch>
- **Cross-service:** <auth's claims or JWKS, the hub (tile, sign-in), infrastructure (stack nginx, env vars, `~/Desktop/sertantai-stack/docs/ROUTING_ARCHITECTURE.md`) — or "none">

## Dependencies

- ✅ / ⬜ <prerequisite>

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
```

- **Findings** is for review findings and bugs found along the way. `Sev` is Blocker, Major or Nit. `Triage` is Take, Contest (with its evidence) or Parked. `Fix` is the commit hash and the test name, or the reason it was left. Log each finding when it's found, not at close, so it survives context compaction. Non-review sessions use the same table for bugs.
- **Parking list** gets one line per item: new work found mid-session, with where it belongs (another session, a GitHub issue). It never goes onto the Todo.
- **Decisions** are added as a `## Decision N: <question>` section when one comes up. Each gives the question, the options and a recommendation, and Jason's answer is added with its date. The terminal question points to the section.
- **Detail sections** are added below in todo order as the work goes. Long output (review reports, test traces, curl transcripts) goes to `.claude/reviews/` or the scratchpad, and the doc links to it. Keep the doc under about 300 lines.
- **Changing the pass rule, the scope or the todos** means a new plan, approved again, and its path is added to `plan:`.
- **GitHub issues** stay the public record for bugs and features. When a session closes an issue, its Outcome says so and the issue gets a short comment linking the commit — posting it is Jason's go.

## On close (`/sertantai:session-close`)

The skeleton frontmatter is replaced with:

```yaml
---
session: <Title>
type: <type>
status: closed
opened: YYYY-MM-DD
closed: YYYY-MM-DD
plan: ~/.claude/plans/<name>.md
issue: <#N>             # if any
outcome: success | partial | failed | deferred
summary: >
  2–3 sentences: what was done and the key result.
decisions:
  - what: <decided>
    why: <evidence or constraint>
    result: <outcome>
lessons:
  - <what surprised, failed, or Jason corrected — useful to the next session>
artifacts:
  - <files created or changed>
enables:
  - <next session this unblocks>
---
```

Then: the heading becomes `(CLOSED)`; open todos become `⏸️ (deferred — reason)`; every Findings row has a Triage and a Fix or a reason; each parking-list item becomes a pending session, a Findings row, a GitHub issue or is dropped with a reason; a short `## Outcome` gives the pass rule line by line (PASS/FAIL), and says which doc changed (CLAUDE.md, `docs-dev/`, a review standard, `ROUTING_ARCHITECTURE.md`) or why none did.
