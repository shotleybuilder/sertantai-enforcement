# Plan: Security floors and 0.3.1

**Type:** `ops` · **Slug:** `2026-12-24-security-floors` · **Issues:** #54, #55, #58, and #62's Postgres-mirror line
**Aim:** get enforcement's lock file past all 34 open advisories and every fleet floor, and put it in prod as 0.3.1.

**Version:** `"0.4"`, Must row 2 ("Security floors … then a 0.3.x patch release in prod").

## Context

- **Prod runs 0.3.0** (2026-12-07). The hub's `devkit/versions/audit.sh --repo enforcement` (2026-12-24) lists **34 mix advisories** (npm is clean):

  | Package | Locked | Fixed in / floor | Notes |
  |---|---|---|---|
  | ash | 3.39.2 | 3.42.1 | 12 advisories, 4 high: authorization bypasses |
  | ash_phoenix | 2.3.26 | 2.3.27 | FilterForm field policies |
  | phoenix | 1.8.17 | 1.8.18 | high: socket memory |
  | phoenix_live_view | 1.1.34 | floor 1.2.17 (1.1.36 fixes) | 4 advisories; `mix.exs` pins `~> 1.1.0`; we use only `Phoenix.Component` |
  | plug | 1.20.4 | 1.21.0 | 3 |
  | mint | 1.11.0 | 1.12.0 | 6 |
  | hpax | 1.1.0 | 1.1.1 | 3 |
  | postgrex | 0.23.0 | 0.23.1 | 2 |
  | decimal | 3.2.0 | 3.2.1 | 1 |
  | usage_rules | 0.1.23 | 1.2.8 | dev only; `mix.exs` `~> 0.1` (a major move) |
  | tidewave | 0.2.0 | floor 0.9.2 | dev only; `~> 0.1` |

- **CI is broken for any push:** `ci.yml:33` uses `image: postgres:16` from Docker Hub, which has refused GitHub's runners since 2026-12-16 (#62). `build.sh` builds only from a green HEAD, so the mirror line is needed before a release.
- **Unpushed:** 5 commits from `2026-12-24-roadmap-versioning`, including the toolchain move (Erlang 29.2.1, Node 26.15.1, Debian `bookworm-20261218`). 0.3.1 carries them, so the images change base too.
- **Holds:** Oban `~> 2.20.0` and ash_oban `~> 0.10.0` (#12). ash_oban 0.10.2 allows `ash >= 3.36.1 and < 4`, so ash 3.42.1 fits without touching Oban.

## Approach

1. **CI first** (its own commit): `ci.yml`'s Postgres image becomes `public.ecr.aws/docker/library/postgres:16`, and the docs-only `paths-ignore` set goes on `push` and `pull_request` (the rest of #62; `CI_DOCS_ONLY_GLOBS` in the hub's `devkit/deploy/lib.sh` is the list).
2. **The prod libraries** (one commit, `mix.lock` and `mix.exs`):
   - `mix.exs`: `phoenix_live_view` `~> 1.2.17`; `ash` `~> 3.42 and >= 3.42.1`; `ash_phoenix` `~> 2.3 and >= 2.3.27` (the floors stated, as the ash line does today).
   - `mix deps.unlock ash ash_phoenix phoenix phoenix_live_view plug mint hpax postgrex decimal && mix deps.get`. `deps.get` must print no `VULNERABLE!`. Keep any other movers to what these pull (the hub saw spark, yaml_elixir, bandit, cowboy, websock and sourceror move).
   - Read the ash 3.40–3.42 changelogs for behaviour changes that touch us: `authorize?: nil` now authorises, bulk and atomic paths now apply read policies, and `around_transaction` order. Fix any test that relied on the old bypasses. Never weaken a policy, and never use `authorize?: false`.
3. **The dev tools** (one commit): `usage_rules` `~> 1.2 and >= 1.2.8` and `tidewave` `~> 0.9 and >= 0.9.2`, both `only: :dev`. Check that the `usage_rules` tasks CLAUDE.md names (`usage_rules.docs`, `usage_rules.search_docs`) still exist; if they're renamed, CLAUDE.md follows.
4. **Verify:**
   - the profile's Checks;
   - the audit run again (0 mix advisories);
   - `drift.sh` VERSIONS shows no `BEHIND` (a toolchain DRIFT against the hub's older pin is expected).
5. **Release and deploy 0.3.1** with `/sertantai:deploy` (`skills/deploy/process.md`, the deployment README):
   - push (CI green);
   - `release.sh` patch, with CHANGELOG Security entries for each advisory group;
   - `build.sh`, then the local container check;
   - `push.sh`, then `deploy-dev.sh`;
   - then prod (`deploy-prod.sh`: pull, `--migrate` (expected 0), `--up`, `--up admin`, the smoke).

## Scope

- **In:**
  - `mix.exs`, `mix.lock`, `.github/workflows/ci.yml`;
  - test or code fixes forced by the upgrade (admin and tenant), within the Ash rules;
  - CHANGELOG, the release files (`mix.exs` and `frontend/package.json` version), CLAUDE.md (the ash line, and the `usage_rules` tasks if they move);
  - the session doc and v0.4's row.
- **Out:**
  - Oban/ash_oban (#12, its own row);
  - the frontend dependencies (npm is clean);
  - the other devkit-drift items (sync re-copies, design, e2e, jobs, docs);
  - any `/api` shape change.
- **Image roles:** both (the backend libraries and the base images). **Cross-service:** none expected. auth's JWKS and JWT checks (`JwtAuth`, `JwksClient`) are re-tested, not changed. Stack: the deploy only reads its health.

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

## Todos

- Prepare: CI's Postgres mirror and the docs-only paths-ignore (#62's lines)
- Prepare: unlock and upgrade the 9 prod libraries; fix what the ash 3.42 changes break
- Prepare: the dev tools (usage_rules 1.2.8, tidewave 0.9.2)
- Prepare: the profile's Checks, the audit and drift
- Run: push, CI green, `release.sh` patch (0.3.1) with the Security entries
- Run: build, the local check, push the images, `deploy-dev.sh`
- Run: prod (`deploy-prod.sh` stages)
- Smoke-test: the prod checks and GlitchTip; close the issues; session close

## Agents

`sertantai:summariser` (Haiku) for long test, dialyzer or log output, planned freely. No review agents.

## Runs that write (each Jason's go)

- The push to GitHub (with the 5 earlier commits).
- `release.sh` (the tag).
- The Docker builds and `push.sh`.
- `deploy-dev.sh` (it dumps the dev DB and migrates).
- Every prod stage.
- Closing and commenting on #54, #55, #58 and #62.

## Time box

4 hours, including the deploy.

## Verification

Pass rules 1–3 are commands run locally (the hub's `audit.sh` and `drift.sh`, the profile's Checks). Rule 4 is `gh run watch`. Rule 5 uses the deploy scripts' smoke stages plus `curl` for 401, 200 and 304 (through the hub, Jason in the browser), and `glitchtip.sh issues enforcement`.
