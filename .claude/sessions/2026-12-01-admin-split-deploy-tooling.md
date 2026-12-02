---
session: Admin Split Deploy Tooling
type: ops
status: active
opened: 2026-12-01
plan: ~/.claude/plans/greedy-wobbling-yao.md   # approved 2026-12-02
issue: "#18"
topics: [deploy]
depends_on: [2026-12-01-admin-split-gate]
enables: [2026-12-01-admin-split-cutover]
---

# Session: Admin Split Deploy Tooling (ACTIVE)

## Problem

Split step 8b (#18, `admin-production-split.md` §6 row 8, item (j)). Today's `scripts/deployment/deploy-prod.sh` deploys the pre-split single container. The cutover (8d) needs:
- the fleet's shared `deploy-prod.sh`, with a `deploy-prod.conf` for two containers (tenant and admin);
- dev containers, with `deploy-dev.sh`;
- a `frontend/.env.production`;
- a source-map upload for the static tenant build.

Since 8a the admin SPA is in the admin image, so the frontend scripts handle only the tenant build.

**Aim:** enforcement's side of the post-split deploy is written and checked locally. The hub and stack changes it waits on are briefed with exact names, so 8d only has to run it.

Plan: `~/.claude/plans/greedy-wobbling-yao.md`, approved 2026-12-02. Jason's choices:
- the master script gets a second backend, through a hub brief;
- the dev containers go in the stack's dev compose, through a stack brief;
- #38 gets its own session.

**Version:** none. The repo has no `.claude/versions/`; that's hub brief #43, not taken here.

## Todo

- ⬜ Prepare: the names; the hub and stack briefs (filed with Jason's go)
- ⬜ Run: the master `deploy-prod.sh`, `deploy-prod.conf` and `deploy-prod.local.sh`; retire the old script
- ⬜ Run: `deploy-dev.sh` and `DEV_BACKEND_CTR`
- ⬜ Run: `frontend/.env.production`, source maps in `build-frontend.sh`, tenant-only `deploy-frontend.sh`
- ⬜ Verify: the pass-rule checks
- ⬜ Docs: the deployment README, design doc §6, profile Deploy, the 8d stub; the #38 stub
- ⬜ Close

## Pass rule (fixed)

1. `deploy-prod.sh` and `lib.sh` are byte-identical to the hub's masters (`cmp`). `deploy-prod.sh --help` runs, and the conf passes its key validation.
2. Every changed script passes `bash -n`, and `shellcheck` if it can run without installing anything; otherwise the doc says so.
3. `deploy-dev.sh --check` is read-only and reports the services as absent without failing. `deploy-dev.sh <tag>` refuses clearly while they're missing.
4. `build-frontend.sh --no-sourcemaps` builds `frontend/build` with the prod values and no `build-admin`. `sentry-cli sourcemaps inject` stamps the files and moves the maps out, checked locally with no upload.
5. `deploy-frontend.sh --dry-run` shows only the tenant build. It runs over ssh only with Jason's go; otherwise it's checked by reading.
6. Both briefs are written: filed with Jason's go, or kept as text here.
7. The frontend hooks pass on the `package.json` change, and the session index check is clean.

**The stop:** back to Jason if:
- the master rejects a two-backend conf outright;
- the source-map step needs a Vite change beyond `build.sourcemap`;
- any step needs a prod or dev DB write;
- it reaches 3 hours.

## Scope

- **In:**
  - `scripts/deployment/`: `deploy-prod.sh` (the master copy), `deploy-prod.conf`, `deploy-prod.local.sh`, `deploy-dev.sh`, `deploy.conf`, `build-frontend.sh`, `deploy-frontend.sh` and `README.md`;
  - `frontend/.env.production`, `frontend/package.json` and its lock;
  - the docs, and the #38 stub.
- **Out:**
  - edits to the hub, the stack or auth;
  - prod writes;
  - running `deploy-dev.sh <tag>`;
  - the Dockerfile and the admin SPA's maps;
  - #38 code; #42 and #43.
- **Image role:** neither image changes.
- **Cross-service:** the hub (master scripts) and the stack (dev compose), through the briefs.

## Runs that write (each Jason's go)

- Filing the hub and stack issues.
- `deploy-frontend.sh --dry-run` and `deploy-prod.sh --check-only` over ssh (read-only, but they touch prod).
- The push to GitHub.

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
