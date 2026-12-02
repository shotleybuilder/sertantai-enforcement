---
session: Admin Split Deploy Tooling
type: ops
status: closed
opened: 2026-12-01
closed: 2026-12-02
outcome: success
summary: >
  Split step 8b: enforcement's side of the post-split deploy. deploy-prod.sh is the
  hub's master (deploy-prod.conf, and local stages for the admin container and
  --migrate), deploy-dev.sh for the stack's dev services, a tracked
  frontend/.env.production and tenant source maps. Briefs: hub#43, stack#9, hub#44;
  #38 moved to its own stub.
plan: .claude/plans/admin-split-deploy-tooling.md   # approved 2026-12-02
issue: "#18"
topics: [deploy]
depends_on: [2026-12-01-admin-split-gate]
enables: [2026-12-01-admin-split-cutover, 2026-12-02-release-streaming]
---

# Session: Admin Split Deploy Tooling (CLOSED)

## Problem

Split step 8b (#18, `admin-production-split.md` §6 row 8, item (j)). Today's `scripts/deployment/deploy-prod.sh` deploys the pre-split single container. The cutover (8d) needs:
- the fleet's shared `deploy-prod.sh`, with a `deploy-prod.conf` for two containers (tenant and admin);
- dev containers, with `deploy-dev.sh`;
- a `frontend/.env.production`;
- a source-map upload for the static tenant build.

Since 8a the admin SPA is in the admin image, so the frontend scripts handle only the tenant build.

**Aim:** enforcement's side of the post-split deploy is written and checked locally. The hub and stack changes it waits on are briefed with exact names, so 8d only has to run it.

Plan: `.claude/plans/admin-split-deploy-tooling.md`, approved 2026-12-02. Jason's choices:
- the master script gets a second backend, through a hub brief;
- the dev containers go in the stack's dev compose, through a stack brief;
- #38 gets its own session.

**Version:** none. The repo has no `.claude/versions/`; that's hub brief #43, not taken here.

## Todo

- ✅ Prepare: the names; the hub and stack briefs (filed with Jason's go)
- ✅ Run: the master `deploy-prod.sh`, `deploy-prod.conf` and `deploy-prod.local.sh`; retire the old script
- ✅ Run: `deploy-dev.sh` and `DEV_BACKEND_CTR`
- ✅ Run: `frontend/.env.production`, source maps in `build-frontend.sh`, tenant-only `deploy-frontend.sh`
- ✅ Verify: the pass-rule checks
- ✅ Docs: the deployment README, design doc §6, profile Deploy, the 8d stub; the #38 stub
- ✅ Close

## Pass rule (fixed)

1. `deploy-prod.sh` and `lib.sh` are byte-identical to the hub's masters (`cmp`). `deploy-prod.sh --help` runs, and the conf passes its key validation.
2. Every changed script passes `bash -n`. (Amended 2026-12-02: shellcheck was dropped. No hook, CI job or profile in the fleet runs it; the plan added it by mistake.)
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

## Outcome

**Success.** Commits:
- `cb4e253d`: the deploy tooling and the frontend;
- `4f8f4e8f`: the docs, and `build.sh` passing `--no-sourcemaps` through;
- `36417dbb`: the toolchain, Node 26.14.0, Finding 4;
- the session docs and the CHANGELOG.

**Pass rule:**
1. **PASS:** `deploy-prod.sh`, `lib.sh` and `release.sh` match the hub's masters byte for byte (`cmp`). `--help` runs, and the conf passes the master's key validation. The bad-argument refusals fire before ssh: `--pull-admin` with no tag, `latest` or a malformed tag; `--pin latest`; `--up admin`.
2. **PASS:** `bash -n` on every changed script. Shellcheck was dropped from the rule: no hook, CI job or profile in the fleet runs it.
3. **PASS:** `deploy-dev.sh --check` is read-only and reports both containers absent, with exit 0. `<tag>` refuses an empty, `latest`, `-unreleased` or malformed tag, and refuses while the services are missing (stack#9).
4. **PASS:** `build-frontend.sh --no-sourcemaps`: 70 maps stamped and moved out, 0 maps and 0 `sourceMappingURL` comments left in `build/`, the prod API URL in the bundle, debug IDs present, and no `build-admin`. With no token file, it refuses before building. `build.sh --frontend --force-unreleased` skips the upload by itself.
5. **PASS, by reading and a local test:** `deploy-frontend.sh` syncs only `frontend/build`, and it refused a build with a `.map` in it before any ssh. The `--dry-run` over ssh wasn't run (it touches prod).
6. **PASS:** filed with Jason's go: hub#43, stack#9, hub#44.
7. **PASS:** the pre-commit hooks passed on every commit, the frontend checks included. The index check is clean. Pre-push (both test runs, the builds) runs at push.

**Findings:**
- fixed: 2, 4 and 5;
- briefed: 1 (hub#43) and 3 (stack#9);
- for 8d: 6;
- parked: 7.

**Docs:**
- `scripts/deployment/README.md`, rewritten for the post-split deploy;
- `admin-production-split.md` v1.17 (§6 row 8);
- the session profile's Deploy section;
- the 8d stub's notes;
- CLAUDE.md (the toolchain line);
- CHANGELOG Unreleased (Operators).

**Cross-service:**
- the hub (hub#43, hub#44);
- the stack (stack#9; and for 8d, the prod compose names, `.env` keys and the env-name mismatch, Finding 6).

**Knowledge:** deploy: enforcement deploys with the shared `deploy-prod.sh` plus local admin and `--migrate` stages, because its two backend images don't migrate on start. Its dev containers are `enforcement-tenant` and `enforcement-admin` in the stack's dev compose (profile `enforcement`, pending stack#9).

## Parking list

Briefs filed (Jason's go, 2026-12-02): hub#43 (a second backend), stack#9 (the dev services), hub#44 (the Node baseline).

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Major | the master `deploy-prod.sh` | The master handles one backend and one optional frontend. Enforcement has two backends (tenant and admin) | Briefed (Jason's choice) | hub#43. Until then, `deploy-prod.local.sh` has `--pull-admin`, `--up-admin` and `--logs-admin` |
| 2 | Major | the master `deploy-prod.sh` | It assumes the image migrates on start ("no `--migrate`"). Enforcement's images don't: `/app/bin/migrate` runs both passes on its own | Fixed locally | `--migrate` in `deploy-prod.local.sh` (a one-off `compose run --rm --no-deps` of the admin service). `deploy-dev.sh` migrates after the pin, with the dev DB dumped first. Raised in hub#43 |
| 3 | Note | the stack's dev compose | No enforcement dev services. `DEV_BACKEND_CTR` is set, so a prod `--pin` refuses until they exist | Briefed (Jason's choice) | stack#9 |
| 4 | Minor | toolchain | Homebrew upgraded Node to 26.14.0 (the 26.13.1 keg is gone), so the pre-commit guard blocked the 8b commit | Fixed (Jason's choice: bump enforcement, ask the hub) | `36417dbb` (`.tool-versions`, Dockerfile, CLAUDE.md); hub#44 asks the fleet baseline to follow |
| 5 | Note | `frontend/.env.production` | The root `.gitignore` (`.env.*`) ignored it, while the hub, compliance and SIF track theirs. The hooks allow `.env.production` | Fixed | a `!frontend/.env.production` exception in `.gitignore` (not `git add -f`) |
| 6 | Note | the stack's prod compose (8d) | The enforcement service passes `SERTANTAI_AUTH_JWKS_URL`, but `runtime.exs` reads `SERTANTAI_AUTH_URL`. It also passes the old `GITHUB_*` and `TOKEN_SIGNING_SECRET`, and has a 1g memory limit | For 8d | the 8d stub's notes |
| 7 | Note | the admin SPA's source maps | Maps are built only for the tenant (`vite.config.ts`: `false` when `APP_ROLE=admin`), so the admin image ships none, and the admin's GlitchTip frames will be minified | Parked | 8d, or a later session, if admin frontend errors need frames |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
