# Plan: CI jobs and Postgres (#64)

**Type:** `ops` · **Slug:** `2026-12-25-ci-jobs` · **Issue:** #64 (devkit-drift brief)
**Aim:** CI bills fewer minutes per push and no longer fails on a Postgres image pull.
**Version:** `"0.4"`, Should row "CI: #64 the five short jobs".

## Context

- **#64 (the hub's brief, 2026-12-17):**
  - 5 short jobs each round up to a minute, so a push bills about 7 minutes for about 4.5 minutes of work;
  - the hub's answer (`2026-12-17-ci-optimisation`) is a `changes` job running `devkit/ci/changed-parts.sh`, so each part's job runs only if that part changed since the last green run.
- **Today's run** (`51841864074`) took Code Quality 51s, Test admin 79s, Test tenant 67s, Frontend 47s and Security 18s.
- **The pull failures:** the release commits `da1e8972` and `76cc9ea9` both failed in "Initialize containers". The cause was the `public.ecr.aws` Postgres pull, "Data limit exceeded" (an anonymous limit shared by GitHub's runners), and each needed a re-run.
- **Jason, 2026-12-25:**
  - use the runner's own Postgres (ubuntu-latest has it preinstalled, so there's no pull);
  - use the hub's layout: `changes`, one backend job, the frontend job.
- **What changed-parts.sh is:**
  - the hub's master; sif and compliance keep a copy at `scripts/ci/changed-parts.sh`;
  - a skipped job leaves the run `success`, so `build.sh`'s `require_ci_green` is unchanged;
  - it reads the docs-only set from `scripts/deployment/lib.sh` (`CI_DOCS_ONLY_GLOBS`).
- **`config/test.exs`** fixes the DB at `localhost:5434`, postgres/postgres. So the runner's Postgres is moved to 5434, and the config isn't touched (local dev uses 5434 too).

## Approach (`.github/workflows/ci.yml`)

1. **`scripts/ci/changed-parts.sh`:** a byte-identical copy of `~/Desktop/sertantai-hub/devkit/ci/changed-parts.sh` (copied, never edited).
2. **The `changes` job:**
   - `permissions: actions: read, contents: read`, `fetch-depth: 50`, `GH_TOKEN`;
   - it runs `scripts/ci/changed-parts.sh --workflow ci.yml`, with:
     - `backend='lib/** test/** config/** priv/** mix.exs mix.lock .tool-versions'`,
     - `frontend='frontend/** .tool-versions'`,
     - `all='.github/**'`;
   - any other changed path (`scripts/**`, `.githooks/**`, `.credo.exs` and so on) is in no part, so the script runs every part.
3. **`backend`** (`if: needs.changes.outputs.backend == 'true'`), one job, `MIX_ENV=test`:
   - **Postgres:** a step finds the installed version (`/etc/postgresql/<v>`), sets `port = 5434`, starts it, waits on `pg_isready`, and sets the postgres password. There's no `services:` block.
   - **The caches:** one key for `deps`, `_build` and `_build/test_tenant`; the PLT cache stays as it is.
   - **In order:**
     - `deps.get`, `compile --warnings-as-errors`, `format --check-formatted`, `credo --strict`, `ash.codegen --check`, `dialyzer --format github`;
     - `sobelow --exit`, `.githooks/deps-audit.sh`, `deps.unlock --check-unused` (continue-on-error, as now);
     - release versions match, deploy scripts parse;
     - `ecto.create`, `ehs.migrate`, `mix test --warnings-as-errors` (admin);
     - then `ENFORCEMENT_ROLE=tenant MIX_BUILD_PATH=_build/test_tenant`, `compile --warnings-as-errors` and `mix test --warnings-as-errors` (tenant).
   - Every check in today's `quality`, `security` and `test` jobs is kept; only the jobs merge.
4. **`frontend`** (`if: needs.changes.outputs.frontend == 'true'`): unchanged steps.
5. **Paperwork:**
   - the comment on `ci.yml`;
   - CHANGELOG: none (CI is for no audience);
   - the v0.4 row;
   - a #64 comment and close (your go). The comment tells the hub that enforcement uses the runner's Postgres instead of ECR, and why. The hub decides whether the fleet follows.

## Scope

- **In:** `.github/workflows/ci.yml`, `scripts/ci/changed-parts.sh` (new copy), the roadmap, the session doc.
- **Out:**
  - app code and tests;
  - `config/test.exs`;
  - the git hooks;
  - the hub's master (no edits there; the comment on #64 is the note);
  - adding checks CI doesn't run today (e.g. `check:admin`, `build:admin`).
- **Image role:** neither (CI only).
- **Cross-service:** none. The hub only gets the note.

## Pass rule (fixed)

1. `scripts/ci/changed-parts.sh` is byte-identical to the hub's master (`cmp`).
2. The new workflow parses: it runs on push, and has no "invalid workflow" error.
3. The first run (`.github/**` changed, so every part runs) is green. It has 3 jobs, `changes`, `backend` and `frontend`, and the backend job logs both test roles' results with the same test counts as the pre-push hook. No image is pulled.
4. Its billed minutes are at most 5 (each job's minutes rounded up), against 7 now.
5. #64 is commented on and closed (your go).

**The stop:**
- the runner has no Postgres, or its contrib extensions (`citext`, `pg_trgm`, `uuid-ossp`, `pg_stat_statements`) fail to create;
- the merged job runs over 6 minutes;
- 2 tries at a red CI that isn't a one-line fix;
- 2 hours pass.

## Todos

- Copy: `changed-parts.sh` into `scripts/ci/` (cmp with the hub's master)
- Write: `ci.yml`, with `changes`, `backend` (runner Postgres on 5434, quality, security, both roles) and `frontend`
- Verify: push (your go); the first run green with 3 jobs; the minutes and the test counts recorded
- Close: v0.4 row, #64 comment and close (your go), session close

## Agents

`sertantai:summariser` for the job logs, if they're long. No review or debug agents.

## Runs that write (each Jason's go)

- The push. CI is the only test of a workflow change, so a red run means a fix commit and another push, each needing your go.
- The #64 comment and close.

## Time box

2 hours.

## Verification

- `cmp` for the copy, and a YAML parse locally (`python3 -c 'import yaml…'`).
- The push and its run: the job list, each job's start and end times (`gh api …/jobs`), the backend log's two test summary lines, and the `changes` job's reason line ("every part runs: .github/workflows/ci.yml changed").
