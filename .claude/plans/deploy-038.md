# Plan: Deploy 0.3.8 (the grids, the dashboard, the Ash advisories)

**Type:** `ops` · **Version:** `"0.4"` (the shipped v0.4 rows get "live in 0.3.8"; #69 and #70 are devkit-drift briefs, added as a Must row "Ash advisories (#69) and the deploy guard (#70)")
**Aim:** ship everything since 0.3.7 (the dashboard, the five GridLite grids, the totals strip, the Data page retired) to dev and then prod, with the Hex advisories fixed first.

## Context

- Prod runs `2026-12-26-b9617be` (0.3.7). Since `v0.3.7`: 48 commits, **no migrations** (no change under `priv/repo/migrations` or `priv/resource_snapshots`). CI green on HEAD `826eb1e8`.
- The dev containers still run 0.3.7, so `/api/grid/*` is 404 there and Jason couldn't look at the grids.
- **The advisory preflight (rule 13) fails:** `devkit/versions/audit.sh --repo enforcement` finds 8 advisories. Six are in ash 3.42.1, one of them high (CVE-2026-133554, a nil actor slipping through `forbid_if`), one is in ash_json_api 1.8.0 and one in mint 1.12.1. npm is clean. The rule says the fixes come first, so this plan does #69 before the release.
- #70 adds the same guard to this repo's deploy scripts. It's small and the brief pairs it with #69, so it's in too.
- **Open sessions** (none active): the pending stubs `hse-raw-null-cases`, `enforcement-date-provenance`, `tenant-auth-e2e`, `hse-temporary-register`, `oban-2-24`, `admin-phone-width`. None is touched here.
- **Open devkit-drift:** #70 and #69 are in; #68, #60, #59, #53 and #52 are out.

## Release or not

Unreleased has Added, Changed, Removed and Fixed entries, and this plan adds a Security entry. **The proposal is `release.sh 0.3.8`, a patch.** The rules would give a minor for the features, but you decided on 2026-12-26 that 0.4.0 waits for #31 (a Must row, still open). If you'd rather cut 0.4.0 now, say so at approval.

## Todos

1. **Prepare (start gate): the advisories (#69, #70)**
   - raise the `ash` floor in `mix.exs` to `>= 3.43.1` (`~> 3.43`) and `ash_json_api` to `~> 1.9`;
   - `mix deps.unlock ash ash_json_api mint && mix deps.get`, then check that `mix.lock` moved only those three (and any dependency they pull);
   - `../sertantai-hub/devkit/sync.sh enforcement --apply --only deploy` (`lib.sh`, `release.sh`);
   - `build.sh`: `require_no_advisories` after `require_releasable`, and `require_no_advisories warn` in the `--force-unreleased` branch (the hub's `build.sh:71–75` is the model);
   - all the profile's checks, both roles; `audit.sh` clean; `(source scripts/deployment/lib.sh && require_no_advisories)` passes; `drift.sh` DEPLOY passes;
   - a CHANGELOG Security entry and the roadmap row;
   - commit by path, then push and CI green.
2. **Prepare (start gate): release.** `release.sh 0.3.8`, `git show --stat v0.3.8` (only the version files and `CHANGELOG.md`), push `main` and the tag, CI green on it.
3. **Prepare: build and local check.** `build.sh` (tag `2026-12-29-…` or `2026-12-28-…`, both images labelled 0.3.8), then `test-container.sh <tag>` (no FAIL).
4. **Prepare: deploy to dev.** `deploy-dev.sh <tag>` (it dumps the dev DB and runs the migrations, 0 expected), then `deploy-dev.sh --check`. Then your dev test over the tunnel (sshd needs starting on the desktop: `sudo systemctl start sshd`): the five grids, the totals strip, the dashboard and `/data` → `/cases`. Or recorded as not tested.
5. **Prepare (prod gate): push and the rollback line.** `push.sh <tag>`; `deploy-prod.sh --check-only` gives the rollback line (back to `2026-12-26-b9617be`).
6. **Run:** `--pull <tag>`, `--backup-db`, `--pin <tag>`. No `--migrate`, since none are pending. Then `--up`, `--up admin`, `build-frontend.sh`, `deploy-frontend.sh`.
7. **Smoke-test:** `--smoke`, the final `--check-only`, then your own prod check (`/cases` grid and totals).
8. **Close:** `/sertantai:session-close`; comment on and close #69 and #70 (your go).

## Pass rule

1. `audit.sh --repo enforcement` is clean before the release, and `release.sh` and `build.sh` run the guard.
2. All the profile's checks pass after the deps update: both roles, Dialyzer, Sobelow, the audit, and every frontend check.
3. `build.sh` gives a tag on clean, pushed, CI-green `main`, with both images labelled 0.3.8.
4. `test-container.sh` passes with no FAIL. (It ends "Smoke test passed"; it has no `LOCAL CHECK PASS` line.)
5. The tag runs healthy in dev (`deploy-dev.sh --check`, `/api/grid/cases/introspect` no longer 404), and you've tested it there, or that's recorded.
6. `push.sh` pushes both images.
7. The final `--check-only`: tenant and admin healthy on the tag at 0.3.8, and auth, the hub and Postgres untouched.
8. `--smoke` passes (no JWKS kid check, parked since 8d).
9. Your own prod check passes, or it's recorded as not checked.

**The stop:**
- the deps update needs more than the ash, ash_json_api and mint moves, or it breaks a test or changes a policy result;
- an advisory is left after the update;
- a refused gate;
- a local-check FAIL;
- dev unhealthy;
- a pending migration;
- a failed `--up` or an auto-rollback;
- a smoke FAIL after one retry;
- an unhealthy dependency;
- anything outside the stage gets recreated.

## Scope

- **In:**
  - `mix.exs`, `mix.lock`;
  - `scripts/deployment/{lib.sh,release.sh,build.sh}`;
  - `CHANGELOG.md`, `.claude/versions/v0.4.md`;
  - the release commit and tag;
  - both images, and the dev and prod deploys;
  - the tenant static frontend.
- **Out:**
  - any other code or deps;
  - auth, the hub and the stack;
  - env changes;
  - prod data steps (none are pending).
- **Image role:** both.
- **Cross-service:** none. The stack follow-up (`ROUTING_ARCHITECTURE.md` listing `/api/grid`) stays parked.

## Agents

`sertantai:summariser` for long output (test runs, the build, logs). No review agents.

## Runs that write

- **Start gate (your go):**
  - the deps commit and its push;
  - `release.sh`, then pushing `main` and `v0.3.8`;
  - `build.sh`, `test-container.sh`;
  - `deploy-dev.sh` (a dev DB dump and migrate).
- **Prod gate (your go):** `push.sh`, `--pull`, `--backup-db`, `--pin`, `--up`, `--up admin`, `build-frontend.sh`, `deploy-frontend.sh`, `--smoke`.
- **At close (your go):** closing #69 and #70 on GitHub.
- No dev DB writes beyond `deploy-dev.sh`.

## Time box

2.5 hours (the deps update and the full checks take about 40 minutes of it).

## Verification

- `audit.sh` clean, and the guard's dry run passes.
- Both roles' `mix test`, plus Dialyzer, Sobelow and the frontend checks.
- dev: `deploy-dev.sh --check`, and `curl` of `/api/grid/cases/introspect` gives 401 (not 404) without a cookie.
- prod: `--smoke` and `--check-only`.
