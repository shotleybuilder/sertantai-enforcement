# Git Hooks

This directory contains git hooks that enforce code quality and prevent common issues before commits and pushes.

## Installation

Run the setup script to enable hooks:

```bash
./.githooks/setup.sh
```

This configures git to use `.githooks/` as the hooks directory.

## Available Hooks

**Every check blocks** (session `2026-11-30-blocking-hooks`). The first check that fails stops the hook with exit 1 and `BLOCKED by: <check>`, the last 40 lines of its output, and the full log in `.git/hook-logs/`. The commands are CI's (`.github/workflows/ci.yml`), so a change that passes here passes there. The shared helpers are in `checks.sh`.

Each hook first runs the shared light check, then the docs-only skip, then:

1. **The toolchain guard:** Elixir, OTP and Node must be exactly `.tool-versions`' versions (CI and the Dockerfiles read the same file). After a `brew upgrade`, either pin back or move `.tool-versions` in its own commit, with `_build` and the PLT rebuilt.
2. **The backend checks**, when the change touches anything outside `frontend/`.
3. **The frontend checks**, when it touches `frontend/`. They need `frontend/.env` (`cp frontend/.env.example frontend/.env`): `src/env.ts` declares the `PUBLIC_*` names (`$app/env/public`, SvelteKit 3), and the build needs them set.

### pre-commit (~30 s backend, ~1 min frontend)

| Side | Check |
|---|---|
| backend | `mix format --check-formatted` |
| backend | `MIX_ENV=dev mix compile --warnings-as-errors` |
| backend | `mix credo --strict` |
| backend | `mix ash.codegen --check` |
| frontend | `npm run format:check`, `npm run lint`, `npm run check`, `npm run check:admin` |
| frontend | the design kit's ratchet (#50): `../sertantai-hub/devkit/design/raw-colours.sh` over the staged `src/` pages, components and stylesheets (not tests or the kit's copies). A raw Tailwind palette class blocks; the hub checkout must sit beside this repo. Until the admin pages are migrated, touching one means migrating it |

### pre-push (several minutes)

The files are those the pushed commits touch.

| Side | Check |
|---|---|
| backend | `MIX_ENV=test mix dialyzer` (CI's env: `.dialyzer_ignore.exs` differs by env) |
| backend | `mix sobelow --exit` |
| backend | `.githooks/deps-audit.sh`: `mix deps.audit`, ignoring only the IDs in `.deps-audit-ignore` |
| backend | `mix test --warnings-as-errors`, admin then tenant (`ENFORCEMENT_ROLE=tenant MIX_BUILD_PATH=_build/test_tenant`); the test DB on :5434 must be up |
| backend | `mix deps.unlock --check-unused`: **reports only**, as in CI |
| frontend | `npm run test:run`, `npm run build`, `npm run build:admin` |

### commit-msg

Runs `sertantai-light.sh commit-msg`: no tenant names in the commit message.

### `.deps-audit-ignore`

One advisory ID per line; `#` starts a comment. Every entry needs a comment above it: the package, why no fixed version can be used yet, and the issue that tracks it. It is empty since #12 cleared every advisory (2026-12-01). CI runs the same `deps-audit.sh`.

## The shared light check

`sertantai-light.sh` is a **copy** of `sertantai-hub/devkit/githooks/sertantai-light.sh`. **Never edit it here**: change the master in the hub, then copy it again. The hub's `devkit/drift.sh --repo enforcement` reports a copy that differs (LIGHT), a hook that doesn't call it (CALLS), and hooks that aren't switched on (HOOKS).

Tenant names are read from `~/.config/sertantai/tenant-names` (mode 600; override with `SERTANTAI_TENANT_NAMES`), never from this repo.

### Docs-only changes skip the long checks

Both `pre-commit` and `pre-push` run the light check first, then ask `sertantai-light.sh docs-only <files>`. When every file is a doc (`*.md`, `docs/**`, `.claude/sessions/**`, `.claude/plans/**`, `.claude/reviews/**`; the rule is the hub's), the hook stops there: no format, compile, credo, codegen, Dialyzer, Sobelow or tests. Every staged path counts, deletions too, so deleting code is never "docs only". For a push the files are those the pushed commits touch. An empty list never skips.

## No advisory checks, no bypass

There are no advisory checks: the old `advisory` wrapper went when #19, #36 and #12 were cleared. A check that is wrong is fixed in the hook, by a decision recorded in a session. `--no-verify` is banned by the session rules (CLAUDE.md).

## Shift-Left CI/CD Strategy

These hooks implement a "shift-left" approach to CI/CD:

1. **Pre-commit** (Phase 1): Fast feedback on code quality
2. **Pre-push** (Phase 2): Comprehensive validation before code reaches CI
3. **GitHub Actions** (Phase 3): Final verification and deployment

This catches issues locally before they waste CI/CD resources and time.

## Hook Execution Flow

```
┌─────────────────┐
│  git commit     │
└────────┬────────┘
         │
         ▼
┌─────────────────────────────────┐
│  Pre-Commit Hook (Fast)         │
│  - Toolchain guard              │
│  - Format, compile, credo       │
│  - Ash codegen check            │
│  - Frontend format/lint/check   │
└────────┬────────────────────────┘
         │ ✓ Pass
         ▼
┌─────────────────┐
│  Commit Created │
└────────┬────────┘
         │
         ▼
┌─────────────────┐
│  git push       │
└────────┬────────┘
         │
         ▼
┌─────────────────────────────────┐
│  Pre-Push Hook (Thorough)       │
│  - Toolchain guard              │
│  - Dialyzer, Sobelow, deps.audit│
│  - Tests, admin and tenant      │
│  - Frontend tests and builds    │
└────────┬────────────────────────┘
         │ ✓ Pass
         ▼
┌─────────────────┐
│  Pushed to      │
│  Remote         │
└────────┬────────┘
         │
         ▼
┌─────────────────┐
│  GitHub Actions │
│  CI Pipeline    │
└─────────────────┘
```

## Troubleshooting

### Hooks not running

If hooks aren't executing:

```bash
# Check current hooks path
git config core.hooksPath

# Should output: .githooks
# If not, run setup again
./.githooks/setup.sh
```

### Hooks fail with "command not found"

Ensure you have the required tools installed:

- **Elixir, OTP and Node**: exactly `.tool-versions` (the toolchain guard says which differs)
- **Mix**: `mix --version`

### First Dialyzer run is slow

First time running Dialyzer will build PLT (Persistent Lookup Table) which takes 2-5 minutes. Subsequent runs use the cached PLT and are much faster (~30 seconds).

### Format check fails

Run formatter before committing:

```bash
mix format
```

### Tests fail

Run tests locally to fix issues:

```bash
mix test
# Or run specific test
mix test path/to/test_file.exs
```

## Customization

To modify hook behavior:

1. Edit the hook files in `.githooks/`
2. Adjust checks to match your needs
3. Keep them matching CI (`.github/workflows/ci.yml`) and this README
4. Commit changes

## Don't disable the hooks

Unsetting `core.hooksPath` is a bypass like `--no-verify`, and it also turns off the tenant-name check. If the hooks are off (`git config core.hooksPath` prints nothing), run `./.githooks/setup.sh`.

## CI/CD Integration

These hooks complement the GitHub Actions workflow in `.github/workflows/ci.yml`:

- **Local hooks**: Fast feedback during development
- **GitHub Actions**: Comprehensive checks on push/PR
- **Both use same tools**: Ensures consistency

This eliminates surprises where local passes but CI fails.
