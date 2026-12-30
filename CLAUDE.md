# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## DEVELOPER DOCUMENTATION

**📚 Comprehensive developer guides are available in `docs-dev/`:**

- **[docs-dev/GETTING_STARTED.md](docs-dev/GETTING_STARTED.md)** - Initial setup and prerequisites
- **[docs-dev/DEVELOPMENT_WORKFLOW.md](docs-dev/DEVELOPMENT_WORKFLOW.md)** - Day-to-day development process
- **[docs-dev/TESTING_GUIDE.md](docs-dev/TESTING_GUIDE.md)** - Testing patterns and best practices
- **[docs-dev/TROUBLESHOOTING.md](docs-dev/TROUBLESHOOTING.md)** - Common issues and solutions
- **[scripts/README.md](scripts/README.md)** - Complete reference for all helper scripts

**For a complete overview, see [docs-dev/README.md](docs-dev/README.md)**

**Where docs go** (the fleet docs standard, #59): the root holds only `README.md`, `CLAUDE.md`, `CHANGELOG.md` and `usage-rules.md`. Operator and reference docs go under `docs/`, by kind (`runbooks/`, `archive/`…), and each one gets a line in `docs/README.md`. Developer docs go under `docs-dev/`. drift's DOCS column checks this.

## 🚀 QUICK START: DEVELOPMENT ENVIRONMENT

**⚠️ IMPORTANT: Always use these scripts to start/stop the development environment!**

### Start the Complete Development Environment

```bash
# Start all services (PostgreSQL, Phoenix, Frontend)
./scripts/development/sert-enf-start
```

This script will:
- Start Docker services (PostgreSQL on port 5434)
- Start Phoenix backend (port 4002)
- Start Frontend dev servers: the tenant app on port 5174 (5173 is the hub's) and the admin app on port 5179 (`npm run dev:admin`, `src/routes-admin`; `admin-production-split.md` §4.7)
- Ensure all services are healthy before proceeding

### Stop the Development Environment

```bash
# Stop all services gracefully
./scripts/development/sert-enf-stop
```

This script will:
- Stop frontend dev server
- Stop Phoenix backend
- Stop Docker services (PostgreSQL)
- Clean up processes

### Alternative Development Scripts

If you need more control, see additional scripts in `scripts/development/`:
- `ehs-dev.sh` - Start dev with Docker
- `ehs-dev-no-docker.sh` - Start dev without Docker
- `start-dev.sh` - Quick Phoenix server start
- `docker-manual.sh` - Manual Docker management

**See [scripts/README.md](scripts/README.md) for complete script documentation**

### Toolchain and git hooks (since 2026-12-01)

- **The toolchain** is pinned in `.tool-versions`: Erlang 29.2.1, Elixir 1.20.5-otp-29, Node 26.15.1 (Homebrew's; no mise; ahead of the hub's fleet pin, 29.1.3 and 26.14.0, since 2026-12-24, until the hub moves it). CI and the Dockerfiles read the same versions. Move them only in their own commit.
- **The hooks block on every check** (`.githooks/README.md`), with the same commands as CI:
  - pre-commit: the toolchain guard; `mix format --check-formatted`, `compile --warnings-as-errors`, `credo --strict`, `ash.codegen --check`; and for `frontend/`, `format:check`, `lint`, `check`, `check:admin`;
  - pre-push: Dialyzer (test env), Sobelow, `deps.audit` (`.deps-audit-ignore`), `mix test --warnings-as-errors` in both roles; and for `frontend/`, `test:run` and both builds.
- A docs-only change runs only the shared light check. A failing check is fixed, never skipped: no `--no-verify`, and no advisory checks.
- The frontend checks need `frontend/.env` (`cp frontend/.env.example frontend/.env`).

---

## 🚨 CRITICAL: DATABASE CONFIGURATION

**⚠️ DATA LOSS HAS OCCURRED FROM DATABASE CONFUSION - READ THIS CAREFULLY!**

### The Correct Database

| Setting | Value |
|---------|-------|
| **Database Name** | `sertantai_enforcement_dev` |
| **Host** | `localhost` |
| **Port** | `5434` |
| **User** | `postgres` |
| **Password** | `postgres` |

### Correct psql Command

```bash
PGPASSWORD=postgres psql -h localhost -p 5434 -U postgres -d sertantai_enforcement_dev
```

### Schemas and roles (admin split, since 2026-11-29)

The data is in **`workbench`**, not `public` (`docs-dev/architecture/admin-production-split.md` §4.3):

| Schema | Holds | Who reads it |
|---|---|---|
| `workbench` | the working copy: every table, Oban, `schema_migrations` | the admin image, as `enforcement_admin` |
| `public` | the published copy, written only by releases (the first full release went into dev on 2026-11-30) | the tenant image (`enforcement_tenant`) |
| `app` | tenant-owned writes (`consent_settings`) | the tenant image |
| `extensions` | citext, pg_trgm, uuid-ossp, pg_stat_statements | everyone |

- The app connects with its image's role (`config/dev.exs`); each role's `search_path` picks its schema, so code never names one. psql as `postgres` sees `public` first: write `workbench.cases` for the working copy.
- **Migrations run twice**, into `workbench` then `public`: `mix ash.migrate` (aliased to `mix ehs.migrate`). After `mix ash.codegen`, **strip `prefix: "public"`** from the new migration's references, or `EhsEnforcement.ReleaseTest` fails.
- The move scripts and their order: `scripts/maintenance/schema-move/README.md`.
- **Releases** (`EhsEnforcement.Enforcement.Releases`, step 6; §4.4) are the only path from `workbench` to `public`. 6a built the draft, the checks and approval; 6b Publish (an approval enqueues `Workers.PublishRelease`) and Rollback. 6c: run them from `/admin/releases` (API `/api/admin/releases`). Code that reads or writes `public` from the admin image goes through `Releases.Published.with_published/1`, never a schema-qualified query; only `Releases.Apply` writes there.

### Deletes archive (since 2026-11-29)

`Case`, `Notice`, `Offender`, `Offence`, `Legislation` and `Agency` use `ash_archival` (`admin-production-split.md` §4.4):
- `destroy` sets `archived_at`; reads, loads and aggregates hide the row. A parent with live children can't be destroyed.
- Use `:read_archived` to see archived rows, `:unarchive` to restore one, and `:purge` for a real delete (test fixtures only).
- **Raw SQL doesn't get the filter**: any new `FROM cases` (etc.) must add `archived_at IS NULL` itself.

### Actors and policies (since 2026-11-29)

All the Enforcement, Scraping, Configuration and Events resources have policies (`admin-production-split.md` §4.6). They accept only an `EhsEnforcement.Admin.Actor`:
- `Actor.admin(login)` for a person;
- `Actor.system("scrape:hse")`, `system("oban")` and so on for background work.

In the tenant image, the actor is an `EhsEnforcement.Tenant.Actor` (from the hub session), and it may only read the published resources. A nil actor reads nothing (step 7).

### Tenant auth (since 2026-11-30, step 7)

`admin-production-split.md` §4.11 has the decisions. The tenant image's reads pipe through `:tenant_api`: `LoadFromCookie`, then `JwtAuth`, then `RequireOrigin`.
- **The token:** the hub's `sertantai_token` cookie (or an `Authorization` header, which then decides alone), verified against auth's JWKS by `kid`. `JwtAuth` sets the `Tenant.Actor`. A failure is 401, logged with the reason only.
- **Data loads (since 2026-12-04; no Electric):** the SPA reads `GET /api/tables/:table` (cases, offenders, offences, legislation, whole) and `GET /api/notices` (progressive: counted first, capped at 5,000, the last 12 months when no filter is given), through `$lib/data` (`getJson`, the loaders, `searchNotices`). The tenant image tags them by release (`Api.ReleaseTag`: `ETag`, 304); the admin image sends `no-store`.
- **The SPA:** use `authFetch` (`frontend/src/lib/auth/client.ts`) for every tenant API call (`getJson` does). Never read or store the token in JS.
- **Tests:** `EhsEnforcement.TenantSession` (`test/support/tenant_session.ex`) signs test tokens and installs the key; `TenantSession.with_session(conn)` adds the cookie.

- **Requests:** the actor comes from the conn: `Ash.PlugHelpers.get_actor(conn)`, never `conn.assigns[:current_user]`. In dev and test, the stand-in sets `admin("dev-admin")` or `admin("test-admin")`; in prod, `Plugs.AdminGate` builds it from nginx's verified headers (`X-Admin-Proxy-Token`, `X-Auth-Request-User`; `ADMIN_PROXY_TOKEN`, `ADMIN_GITHUB_LOGINS`). The choice is compile-time (`:admin_actor_plug`, split step 8a).
- **Both images are `:by_default` (since step 4c):** every Ash call is authorised, so a call with no actor is refused.
  - Deep code takes the actor as an argument or an `:actor` opt and passes it on; Ash changes and validations use `context.actor`.
  - **A change that makes an Ash call or records a login** does it in a `before_action`/`after_action` hook, with `Actor.of(changeset, context)` on the hook's own changeset (#29). A change's `context` is bound when the changeset is built, so a caller that passes `actor:` only to `Ash.create`/`Ash.update` leaves `context.actor` nil, and a change body runs before any run-time actor. Generic-action `run` functions get their context at run time and are safe.
  - Entry points with no person behind them default a missing actor with `Actor.or_system/2` or `Actor.put_default/2`; mix tasks and backfills use their own `Actor.system("mix:<task>")`.
- **Tests:**
  - pass `actor: test_actor()` (`Actor.system("test")`, imported by DataCase and ConnCase), or `Actor.admin("tester")` for a person's path; never `authorize?: false` and never a `User`;
  - a soft destroy (`Ash.destroy`) always needs an actor;
  - the tenant run is strict (`:by_default`).

### ❌ WRONG Database Names (DO NOT USE)

These database names are **INCORRECT** and will cause data loss or confusion:

- ❌ `ehs_enforcement_dev` - OLD name, wrong database
- ❌ `sertantai_enforcement_prod` - Production, not for development
- ❌ `postgres` - Default database, not our app

### Docker Volume Warning

**Multiple Docker volumes have existed with fragmented data:**

| Volume Name | Status |
|-------------|--------|
| `sertantai-enforcement_postgres_data` | ✅ CURRENT - Use this one |
| `sertantai-enforcement_postgres_dev_data` | ❌ OLD - Do not use |
| `ehs_enforcement_ehs_postgres_data` | ❌ LEGACY - Do not use |

**Before any database operations:**
1. Verify you're connected to `sertantai_enforcement_dev`
2. Verify Docker is using `sertantai-enforcement_postgres_data` volume
3. Use the development scripts (`./scripts/development/sert-enf-start`) which handle this correctly

### Checking Current Database

```bash
# Verify database name in current connection
PGPASSWORD=postgres psql -h localhost -p 5434 -U postgres -d sertantai_enforcement_dev -c "SELECT current_database();"

# Expected output:
#     current_database
# -------------------------
#  sertantai_enforcement_dev
```

### Historical Context (2025-12-17)

Data loss occurred due to:
1. Multiple Docker volumes with same postgres image but different data
2. Confusion between `ehs_enforcement_dev` and `sertantai_enforcement_dev` database names
3. Scraping sessions writing to wrong database/volume
4. Recovery required manual data migration between volumes

**Always double-check the database name before running imports, migrations, or data modifications.**

---

## SESSIONS AND AGENTS

Adopted from sertantai-auth / sertantai-hub on 2026-11-27 (#14).

### Sessions

- **Every session starts in plan mode** (`/sertantai:session-start`). The session doc is written only after Jason approves the plan at ExitPlanMode.
- Docs live in `.claude/sessions/YYYY-MM-DD-<slug>.md`. The format, the types and the close are in `.claude/sessions/README.md`.
- The main session keeps the doc up to date: tick todos as they're done, and log findings as they're found.
- Close with `/sertantai:session-close`. `/housekeeping` (stale files, images, unpushed commits, open issues and sessions) is optional: run it when Jason asks or when it's been a while.
- **Session docs and plans are committed** (GitHub is their only off-machine copy). At close, the plan is copied into `.claude/plans/`.
- **The index:** `scripts/maintenance/session_index.py` (a byte-identical copy of the hub's master `devkit/sessions/session_index.py`; never edit it here) rebuilds the gitignored `.claude/sessions/sessions.db` from the docs' frontmatter. `--check` validates the frontmatter: run it before committing a session doc, and quote YAML values that contain `: `.

**⚠️ Git rules**
- **NEVER** use `git add -f` to force-add files in `.gitignore`. `.claude/settings.local.json`, `sessions.db` and env files stay ignored.
- Stage by path only: never `git add -A`, `git add .` or a whole directory, and never `--no-verify`.
- Commit session docs on their own: `session: <topic> — <what>`.

### Agent Orchestration (models per part)

The main session (Opus 5.5) does the coding by default. It plans, writes and fixes code, puts decisions to Jason, and gives the pass/fail verdict on every hand-back. Named subagents do the other parts, each with its model fixed in its frontmatter. Since 2026-12-01 they are the devkit plugin's shared agents (`sertantai:*`, master in `sertantai-hub/devkit/plugins/sertantai/agents/`), which read this repo's facts and limits from `.claude/session-profile.md` (`## Stack`, `## Secrets`, `## Agent limits`). Only `reviewer` is local (`.claude/agents/reviewer.md`, listed under the profile's `## Local agents`).

| Agent | Model | When | Job |
|---|---|---|---|
| `sertantai:summariser` | Haiku | Automatically | Reads one long output (`mix test --trace`, credo/dialyzer/sobelow, vitest, svelte-check, playwright, logs) and answers a specific question with the figures. Never judges. |
| `sertantai:clerk` | Sonnet | Automatically, for **large** paperwork only | Writes or restructures a long session doc or report from dictated content. Never decides, commits or pushes. **Not for commits or small edits**: the main session does those by path. |
| `sertantai:code-reviewer` | Fable | **Only when Jason directs** | A fresh-context review of one diff against `.claude/review-standards/code.md`. |
| `sertantai:plan-reviewer` | Fable | **Only when Jason directs** | A fresh-context review of one plan against `.claude/review-standards/plan.md`. |
| `reviewer` (local) | Fable | **Only when Jason directs** | sertantai-legal's reviewer (adopted 2026-11-30): a fresh-context review of one document against named standards (`plan`, `design`). Use it when a plan carries design decisions. |
| `sertantai:debugger` | Fable | **Only when Jason directs** | Takes one intractable bug: reproduces it with a failing test (ExUnit or Vitest), finds the cause, fixes it, and reports the reach. |

Rules:
- **Never call a Fable agent unprompted.** When a bug resists two honest attempts, or a diff or plan looks risky, *suggest* one to Jason and wait for his go.
- **Lean briefs.** Each call gets one task, with:
  - its evidence: file paths, the failing test, a log, the repro steps;
  - the modules involved;
  - a stop rule;
  - what's out of bounds;
  - where to put the output.

  Reviewers get only the target, with no background.
- **Verify every hand-back.** Before accepting a `debugger` fix:
  - re-run the tests (`mix test`, `npm run test:run`);
  - check the compile and `npm run check`;
  - read the diff.

  A report is a claim, not a fact.
- **Only the main session** takes Jason's decisions, writes to the dev DB (migrations, restores, scrapes), builds or pushes images, touches prod, or pushes to GitHub.
- **Record cost:** one row in the session doc's "Agent use" table per call.
- Review reports are saved to `.claude/reviews/` (see `.claude/review-standards/README.md`).

## ⚠️ CRITICAL ASH FRAMEWORK RULES

**🚫 NEVER USE STANDARD ECTO/PHOENIX PATTERNS - ALWAYS USE ASH PATTERNS**

### Database Operations
- **NEVER**: `Ecto.Changeset.cast/3`, `Repo.insert/1`, `Repo.update/1`, `Repo.get/2`
- **ALWAYS**: `Ash.create/2`, `Ash.update/2`, `Ash.read/2`, `Ash.get/2`, `Ash.destroy/2`

### Forms and Changesets
- **NEVER**: `Ecto.Changeset.change/2`, `Phoenix.HTML.Form` with Ecto changesets
- **ALWAYS**: `AshPhoenix.Form.for_create/3`, `AshPhoenix.Form.for_update/3`, `AshPhoenix.Form.validate/2`, `AshPhoenix.Form.submit/2`

### Data Queries
- **NEVER**: `from(u in User, where: u.role == :admin) |> Repo.all()`
- **ALWAYS**: `Ash.read(User, actor: current_user)` with Ash queries and filters
- **The one exception: the grids** (`EhsEnforcement.Grid`, `GET /api/grid/:grid/:kind`, since 2026-12-28). They compile GridLite descriptors to raw SQL, ported from sertantai-compliance (svelte-gridlite-kit#70), and the kit's vendored conformance cases (`test/fixtures/gridlite_conformance/`) check them. The rules:
  - identifiers come only from the spec's allowlist (`Grid.Registry`), quoted;
  - every value is bound;
  - LIMIT and OFFSET are checked;
  - each query runs under a statement timeout;
  - `base_where` (`archived_at IS NULL`) and computed columns are fixed SQL in the spec, never input.

  No Ash policy runs, so `GridController` checks the image's actor itself. A new grid is a `Grid.Registry` entry, never a hand-written query.
  - `totals` is enforcement's own kind, not the kit's: the count and the sums of the spec's `totals` columns over the rows a descriptor selects (the cases totals strip). The kit's conformance cases don't cover it; `grid_controller_test.exs` does.

### Resource Actions
- **NEVER**: Define custom functions that bypass Ash actions
- **ALWAYS**: Use defined Ash actions like `:register_with_password`, `:update_role`, etc.

### Authentication Integration
- **NEVER**: Custom authentication logic bypassing Ash policies
- **ALWAYS**: Use `actor: current_user` parameter in all Ash calls for policy enforcement

### Error Handling
- **NEVER**: `{:error, %Ecto.Changeset{}}` pattern matching
- **ALWAYS**: `{:error, %Ash.Error{}}` and `AshPhoenix.Form` error handling

### Pre-Development Checklist
**Before writing ANY code that interacts with data:**
1. ✅ Check existing Ash resource definitions in `lib/sertantai/`
2. ✅ Identify available Ash actions (`:create`, `:read`, `:update`, `:destroy`, custom actions)
3. ✅ Use `AshPhoenix.Form` for all form handling
4. ✅ Use `Ash.*` functions for all database operations
5. ✅ Include `actor: current_user` in all calls for authorization
6. ✅ Test with Ash policies and authorization in mind

### Common Ash Patterns
```elixir
# Forms
form = AshPhoenix.Form.for_create(User, :register_with_password, forms: [auto?: false])
form = AshPhoenix.Form.for_update(user, :update, forms: [auto?: false])
form = AshPhoenix.Form.validate(form, params)
{:ok, user} = AshPhoenix.Form.submit(form, params: params)

# Database Operations
{:ok, users} = Ash.read(User, actor: current_user)
{:ok, user} = Ash.get(User, id, actor: current_user)
{:ok, user} = Ash.create(User, params, action: :register_with_password, actor: current_user)
{:ok, user} = Ash.update(user, params, action: :update, actor: current_user)
:ok = Ash.destroy(user, actor: current_user)
```

**⚠️ GOLDEN RULE**: After any code changes involving Ash resources, ALWAYS run:
1. `mix ash.codegen --check` (generate any needed migrations)
2. `mix ash.migrate` (apply pending Ash migrations)
3. THEN start the server with `mix phx.server`

**⚠️ CRITICAL**: Use `mix ash.migrate` NOT `mix ecto.migrate` for Ash-generated migrations!

**Never let the app run ahead of the database schema!**

**⚠️ ASH QUERY COMPILATION REQUIREMENTS:**
- **ALWAYS add `require Ash.Query` and `import Ash.Expr`** at the top of test files using Ash queries
- **Required for filter expressions**: `Ash.Query.filter(active == true)` won't compile without these imports
- **Enables query building**: Without these, variables like `active` in filters cause "undefined variable" errors
- **Add BEFORE any Ash.Query operations**: Place after other aliases but before describe blocks

**⚠️ MIGRATION SAFETY RULES:**
- **ALWAYS check existing schema** before creating migrations with `mix ecto.migrations`
- **NEVER assume table structure** - use `\d table_name` in psql or check existing migrations
- **VERIFY resource snapshots** in `priv/resource_snapshots/` before running `mix ash.codegen`
- **TEST migrations safely** by checking generated SQL in migration files before applying
- **REMOVE EXISTING TABLES** from generated migrations if they already exist in the database

## Development Commands

### Essential Commands
- `mix setup` - Install dependencies and set up the database
- `mix phx.server` - Start Phoenix server (http://localhost:4000)
- `iex -S mix phx.server` - Start server with interactive Elixir shell
- `mix test` - Run all tests
- `mix ecto.reset` - Drop, create, migrate, and seed database

### Assets
Phoenix builds no CSS or JS of its own (the asset pipeline, hex `tailwind`/`esbuild`, went on 2026-12-28, `2026-12-28-retire-phoenix-assets`). The UI is the SvelteKit frontend in `frontend/`, which gets Tailwind from npm; Phoenix's only HTML is the plain-text error pages and redirects.

### Database Operations
- `mix ecto.create` - Create database
- `mix ash.migrate` - Run Ash-generated migrations (preferred for Ash resources)
- `mix ecto.migrate` - Run standard Ecto migrations (use only for non-Ash tables)
- `mix ecto.drop` - Drop database

## Architecture Overview

This is a Phoenix LiveView application for collecting and managing UK environmental, health, and safety enforcement data. The app is currently in Phase 2 of development, transitioning from legacy `Legl.*` modules to new `EhsEnforcement.*` structure.

### Core Components

**Legacy Structure (removed)**:
- `Legl.Countries.Uk.LeglEnforcement.*` - HSE enforcement processing modules (removed)
- `Legl.Services.Hse.*` - HSE website scraping clients (removed)
- `Legl.Services.Airtable.*` - Airtable API integration (removed Nov 2025)

**Current Structure**:
- `EhsEnforcement.Agencies.*` - Agency-specific data collection and processing
- `EhsEnforcement.Integrations.*` - External service integrations
- `EhsEnforcement.Enforcement.*` - Core enforcement data models (Ash resources)

### Key Dependencies

- **Database**: PostgreSQL (via Ecto and Ash)
- **HTTP Client**: Req (0.7: decompression and non-JSON decoding are opt-in) for external API calls
- **Phoenix 1.7+** - Web framework
- **Ash 3.43** (at least 3.43.1, the fleet advisory floor; #47, #55, #69) - Data modeling and business logic framework (Oban 2.24 and ash_oban 0.10.3 since 2026-12-29, with Oban's v14 migration; its cron and pruner are top-level `cron:`/`pruner:` keys in `config/config.exs`). Cron jobs log the fleet's `[scheduled] job=enforcement.<name> status=…` line (`Sertantai.ScheduledLog`, a fleet copy in `lib/sertantai/`; stack's digest reads it, #56). The name is the AshOban worker's last segment (`worker_module_name`), and never changes once stack knows it
- **Ash Phoenix** - Phoenix integration for Ash
- **LiveView 1.2** - only `Phoenix.Component`, for the error pages (no LiveViews, layouts or CoreComponents since 2026-12-28)
- **Ecto/PostgreSQL** - Database layer
- **Tailwind CSS** - Styling framework, in the SvelteKit frontend only (npm)

### Data Flow

1. **Web Scraping**: Agency-specific scrapers fetch data from regulator websites (HSE, EA, SEPA, NRW)
2. **Processing**: Scrapers parse and structure enforcement data
3. **Storage**: Data stored in PostgreSQL via Ash resources
4. **UI**: Svelte 5 frontend with Phoenix backend API

### Current Development Phase

**Phase 2: Service Integration** - Module refactoring from `Legl.*` to `EhsEnforcement.*` namespace is in progress. See `docs/MODULE_REFACTORING.md` for detailed mapping.

### Configuration

- Database configuration in `config/` directory
- Agency-specific settings in `config/runtime.exs`
- Environment variables for external services. There is no local login since 2026-11-29 (split step 4b): admin access is the stand-in actor in dev and test, and in prod `Plugs.AdminGate` behind nginx and oauth2-proxy (step 8a; live in prod since 8d, 2026-12-06)

### Testing

- Test files follow same structure as `lib/` directory
- HSE enforcement logic has existing test coverage in `test/ehs_enforcement/countries/uk/legl_enforcement/`
- Use `mix test path/to/specific_test.exs` for single test files

**⚠️ CRITICAL TESTING RULES:**
- **NEVER create scripts in `/scripts` for testing** - Always use proper ExUnit tests in `/test` folder
- **ALWAYS use ExUnit framework** with `describe` blocks, proper `setup` callbacks, and `test` macros
- **FOLLOW Phoenix LiveView testing patterns** using `Phoenix.LiveViewTest` for LiveView components
- **USE proper test assertions** like `assert`, `refute`, `assert_receive`, etc.
- **CREATE integration tests** in `/test` folder that mirror real application usage
- **INCLUDE proper test setup and teardown** with database transactions

**E2E (since 2026-12-30, #53):** Playwright 1.65.2 on Firefox, from `frontend/e2e/`, the fleet standard (`sertantai-hub/devkit/e2e/`). It runs locally only, against auth from source on :4010, the tenant backend on :4022 and Vite on :5174; the recipe is in `frontend/e2e/README.md`. Test users go under `enforcement-e2e-`, and are reset by prefix only. Never edit `frontend/e2e/sertantai/`: those are fleet copies.

### ExUnit Testing Patterns
```elixir
defmodule MyAppWeb.MyLiveTest do
  use MyAppWeb.ConnCase
  import Phoenix.LiveViewTest

  describe "LiveView functionality" do
    setup do
      # Setup test data using Ash patterns
      {:ok, user} = MyApp.Accounts.create_user(%{...})
      %{user: user}
    end

    test "displays data correctly", %{conn: conn, user: user} do
      {:ok, view, html} = live(conn, "/path")
      assert html =~ "expected content"
      assert has_element?(view, "[data-testid='element']")
    end
  end
end
```

**MANUAL TESTING APPROACH (Secondary):**
1. **Use Tidewave MCP** to examine test results and outputs instead of running tests directly
2. **Access via**: Project-specific `mcpServers.json` configuration (port 4002)
3. **Query test files** and examine expected vs actual behavior through MCP interface
4. **Validate functionality** by examining code paths and test assertions manually

**⚠️ PORT CONFIGURATION**:
- **EHS Enforcement runs on port 4002** (configured in `config/dev.exs`)
- **Tidewave MCP is available at** `http://localhost:4002/tidewave/mcp` when the app is running
- **MCP configuration** is in project-specific `mcpServers.json` file
- **Other Phoenix projects** use different ports (Sertantai: 4000, etc.) to avoid conflicts

## ⚠️ AI DEVELOPMENT RULES

**Before working on ANY AI-related features, read the AI skill:**
- **[.claude/skills/runpod-ai/SKILLS.md](.claude/skills/runpod-ai/SKILLS.md)** - RunPod AI integration patterns

### AI Architecture Overview

**The AI processing annex** (`docs/ai-processing.md`, #68) lists five AI features, all on one client and one provider setting: enrichment (no caller), and the CAA, MCA, NRW and ORR parsers. All are off in prod (`AI_ENRICHMENT_PROVIDER` blank). They all see defendants' names. None goes on until its annex section is complete, its provider is in stack's `subprocessors.md` (with a TRA if it is outside the UK), and Jason has signed it off. A new AI call gets an annex section first.

One AI service exists in this application (NL Query, the Ollama natural-language filter, was retired in split step 7, 2026-11-30):

| Service | Purpose | Provider | Module |
|---------|---------|----------|--------|
| Enrichment | Case/Notice contextual enrichment | RunPod/OpenAI | `AI.EnrichmentService` |

### AI Development Checklist

**Before implementing ANY AI feature:**
1. ✅ Read `.claude/skills/runpod-ai/SKILLS.md` for patterns and conventions
2. ✅ Use `AI.Client` behaviour for new AI services (not direct HTTP calls)
3. ✅ Add configuration to `config/runtime.exs` following existing patterns
4. ✅ Create tests using the Mock adapter (default in test environment)
5. ✅ Update documentation in `docs-dev/ai/` when adding new AI features

### AI Documentation Requirements

**When modifying AI features, keep these files in sync:**
- `docs-dev/ai/README.md` - Architecture overview and service comparison
- `docs-dev/ai/nl-query.md` - NL Query (retired 2026-11-30; kept for history)
- `docs-dev/ai/enrichment.md` - Enrichment service details
- `docs-dev/ai/prompts.md` - System prompts and prompt engineering
- `.claude/skills/runpod-ai/SKILLS.md` - Development patterns and troubleshooting

### AI Client Pattern

**ALWAYS use the AI.Client behaviour for new AI services:**

```elixir
# Get configured client (respects AI_ENRICHMENT_PROVIDER env var)
client = EhsEnforcement.AI.Client.get_client()

# Make completion request
{:ok, response} = client.complete([
  %{role: "system", content: "System prompt here"},
  %{role: "user", content: "User input here"}
], model: "meta-llama/llama-3.3-70b-instruct")
```

**NEVER make direct HTTP calls to AI endpoints** - always use the client abstraction.

### Environment Variables

```bash
# Enrichment Service
AI_ENRICHMENT_PROVIDER=runpod    # or: openai, mock
RUNPOD_API_KEY=your-api-key
RUNPOD_ENDPOINT=https://api.runpod.ai/v2/your-endpoint/openai/v1
```

<!-- usage-rules-start -->
<!-- usage-rules-header -->
# Usage Rules

**IMPORTANT**: Consult these usage rules early and often when working with the packages listed below. 
Before attempting to use any of these packages or to discover if you should use them, review their 
usage rules to understand the correct patterns, conventions, and best practices.
<!-- usage-rules-header-end -->

<!-- ash-start -->
## ash usage
_A declarative, extensible framework for building Elixir applications._

[ash usage rules](deps/ash/usage-rules.md)
<!-- ash-end -->
<!-- ash_postgres-start -->
## ash_postgres usage
_The PostgreSQL data layer for Ash Framework_

[ash_postgres usage rules](deps/ash_postgres/usage-rules.md)
<!-- ash_postgres-end -->
<!-- igniter-start -->
## igniter usage
_A code generation and project patching framework_

[igniter usage rules](deps/igniter/usage-rules.md)
<!-- igniter-end -->
<!-- usage_rules-start -->
## usage_rules usage
_A dev tool for Elixir projects to gather LLM usage rules from dependencies_

## Using Usage Rules

Many packages have usage rules, which you should *thoroughly* consult before taking any
action. These usage rules contain guidelines and rules *directly from the package authors*.
They are your best source of knowledge for making decisions.

## Modules & functions in the current app and dependencies

When looking for docs for modules & functions that are dependencies of the current project,
or for Elixir itself, use `mix usage_rules.docs`

```
# Search a whole module
mix usage_rules.docs Enum

# Search a specific function
mix usage_rules.docs Enum.zip

# Search a specific function & arity
mix usage_rules.docs Enum.zip/1
```


## Searching Documentation

You should also consult the documentation of any tools you are using, early and often. The best 
way to accomplish this is to use the `usage_rules.search_docs` mix task. Once you have
found what you are looking for, use the links in the search results to get more detail. For example:

```
# Search docs for all packages in the current application, including Elixir
mix usage_rules.search_docs Enum.zip

# Search docs for specific packages
mix usage_rules.search_docs Req.get -p req

# Search docs for multi-word queries
mix usage_rules.search_docs "making requests" -p req

# Search only in titles (useful for finding specific functions/modules)
mix usage_rules.search_docs "Enum.zip" --query-by title
```


<!-- usage_rules-end -->
<!-- usage_rules:elixir-start -->
## usage_rules:elixir usage
# Elixir Core Usage Rules

## Pattern Matching
- Use pattern matching over conditional logic when possible
- Prefer to match on function heads instead of using `if`/`else` or `case` in function bodies

## Error Handling
- Use `{:ok, result}` and `{:error, reason}` tuples for operations that can fail
- Avoid raising exceptions for control flow
- Use `with` for chaining operations that return `{:ok, _}` or `{:error, _}`

## Common Mistakes to Avoid
- Elixir has no `return` statement, nor early returns. The last expression in a block is always returned.
- Don't use `Enum` functions on large collections when `Stream` is more appropriate
- Avoid nested `case` statements - refactor to a single `case`, `with` or separate functions
- Don't use `String.to_atom/1` on user input (memory leak risk)
- Lists and enumerables cannot be indexed with brackets. Use pattern matching or `Enum` functions
- Prefer `Enum` functions like `Enum.reduce` over recursion
- When recursion is necessary, prefer to use pattern matching in function heads for base case detection
- Using the process dictionary is typically a sign of unidiomatic code
- Only use macros if explicitly requested
- There are many useful standard library functions, prefer to use them where possible

## Function Design
- Use guard clauses: `when is_binary(name) and byte_size(name) > 0`
- Prefer multiple function clauses over complex conditional logic
- Name functions descriptively: `calculate_total_price/2` not `calc/2`
- Predicate function names should not start with `is` and should end in a question mark. 
- Names like `is_thing` should be reserved for guards

## Data Structures
- Use structs over maps when the shape is known: `defstruct [:name, :age]`
- Prefer keyword lists for options: `[timeout: 5000, retries: 3]`
- Use maps for dynamic key-value data
- Prefer to prepend to lists `[new | list]` not `list ++ [new]`

## Mix Tasks

- Use `mix help` to list available mix tasks
- Use `mix help task_name` to get docs for an individual task
- Read the docs and options fully before using tasks

## Testing
- Run tests in a specific file with `mix test test/my_test.exs` and a specific test with the line number `mix test path/to/test.exs:123`
- Limit the number of failed tests with `mix test --max-failures n`
- Use `@tag` to tag specific tests, and `mix test --only tag` to run only those tests
- Use `assert_raise` for testing expected exceptions: `assert_raise ArgumentError, fn -> invalid_function() end`
- Use `mix help test` to for full documentation on running tests

## Debugging

- Use `dbg/1` to print values while debugging. This will display the formatted value and other relevant information in the console.

<!-- usage_rules:elixir-end -->
<!-- usage_rules:otp-start -->
## usage_rules:otp usage
# OTP Usage Rules

## GenServer Best Practices
- Keep state simple and serializable
- Handle all expected messages explicitly
- Use `handle_continue/2` for post-init work
- Implement proper cleanup in `terminate/2` when necessary

## Process Communication
- Use `GenServer.call/3` for synchronous requests expecting replies
- Use `GenServer.cast/2` for fire-and-forget messages.
- When in doubt, us `call` over `cast`, to ensure back-pressure
- Set appropriate timeouts for `call/3` operations

## Fault Tolerance
- Set up processes such that they can handle crashing and being restarted by supervisors
- Use `:max_restarts` and `:max_seconds` to prevent restart loops

## Task and Async
- Use `Task.Supervisor` for better fault tolerance
- Handle task failures with `Task.yield/2` or `Task.shutdown/2`
- Set appropriate task timeouts
- Use `Task.async_stream/3` for concurrent enumeration with back-pressure

<!-- usage_rules:otp-end -->
<!-- ash_phoenix-start -->
## ash_phoenix usage
_Utilities for integrating Ash and Phoenix_

[ash_phoenix usage rules](deps/ash_phoenix/usage-rules.md)
<!-- ash_phoenix-end -->
<!-- ash_json_api-start -->
## ash_json_api usage
_The JSON:API extension for the Ash Framework._

[ash_json_api usage rules](deps/ash_json_api/usage-rules.md)
<!-- ash_json_api-end -->
<!-- usage-rules-end -->
