# Git Hooks

This directory contains git hooks that enforce code quality and prevent common issues before commits and pushes.

## Installation

Run the setup script to enable hooks:

```bash
./.githooks/setup.sh
```

This configures git to use `.githooks/` as the hooks directory.

## Available Hooks

### pre-commit (Fast Checks)

Runs on every `git commit` to catch basic issues early:

**Checks:**
- Code formatting of staged `.ex`/`.exs` files (`mix format --check-formatted`)
- Compilation (`mix compile`: errors block, warnings are reported)
- Static analysis (`mix credo --only design,consistency`): **advisory** until #19 (see below)
- Ash resource migrations check (`mix ash.codegen --check`)
- **Shared light checks** (`sertantai-light.sh pre-commit`): no `.env` files, secrets or tenant names in staged files

**Execution time:** ~10-30 seconds

### pre-push (Thorough Checks)

Runs on every `git push` for comprehensive validation:

**Checks:**
- **Shared light checks** (`sertantai-light.sh pre-push`) on the pushed commits
- Type checking (`mix dialyzer`): **advisory** until #19
- Security analysis (`mix sobelow`)
- Dependency security audit (`mix deps.audit`): **advisory** until #12
- Unused dependencies check (`mix deps.unlock --check-unused`): reports only
- Usage rules validation (`mix usage_rules.check`): skipped, because this `usage_rules` version has no `check` task
- Test suite (`mix test`)

**Execution time:** ~1-8 minutes (depending on PLT cache and test count)

### commit-msg

Runs `sertantai-light.sh commit-msg`: no tenant names in the commit message.

## The shared light check

`sertantai-light.sh` is a **copy** of `sertantai-hub/devkit/githooks/sertantai-light.sh`. **Never edit it here**: change the master in the hub, then copy it again. The hub's `devkit/drift.sh --repo enforcement` reports a copy that differs (LIGHT), a hook that doesn't call it (CALLS), and hooks that aren't switched on (HOOKS).

Tenant names are read from `~/.config/sertantai/tenant-names` (mode 600; override with `SERTANTAI_TENANT_NAMES`), never from this repo.

### Docs-only changes skip the long checks

Both `pre-commit` and `pre-push` run the light check first, then ask `sertantai-light.sh docs-only <files>`. When every file is a doc (`*.md`, `docs/**`, `.claude/sessions/**`, `.claude/plans/**`, `.claude/reviews/**`; the rule is the hub's), the hook stops there: no format, compile, credo, codegen, Dialyzer, Sobelow or tests. Every staged path counts, deletions too, so deleting code is never "docs only". For a push the files are those the pushed commits touch. An empty list never skips.

## Advisory checks

Checks that are known to fail today report a warning but don't block. Each names the issue that will fix it (session `2026-11-27-git-hooks`, Decision 1, Jason 2026-11-28):

| Check | Hook | Until |
|---|---|---|
| `mix credo --only design,consistency` | pre-commit | #19: Credo 1.7.13 crashes under Elixir 1.20 |
| `mix dialyzer` | pre-push | #19: Dialyzer fails in CI |
| `mix deps.audit` | pre-push | #12: vulnerable dependencies |

When that issue closes, change `advisory "<issue>" check_x` back to `check_x || EXIT_CODE=1` in the hook.

**There is no bypass.** `--no-verify` is banned by the session rules (CLAUDE.md). A check that blocks is fixed, or is made advisory by a decision recorded in a session.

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
│  - Format check                 │
│  - Compilation                  │
│  - Static analysis (Credo)      │
│  - Ash migrations check         │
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
│  - Type checking (Dialyzer)     │
│  - Security (Sobelow)           │
│  - Dependency audit             │
│  - Usage rules                  │
│  - Tests                        │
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

- **Elixir**: `elixir --version` (1.18+)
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
3. Update timing estimates in this README
4. Commit changes

## Don't disable the hooks

Unsetting `core.hooksPath` is a bypass like `--no-verify`, and it also turns off the tenant-name check. If the hooks are off (`git config core.hooksPath` prints nothing), run `./.githooks/setup.sh`.

## CI/CD Integration

These hooks complement the GitHub Actions workflow in `.github/workflows/ci.yml`:

- **Local hooks**: Fast feedback during development
- **GitHub Actions**: Comprehensive checks on push/PR
- **Both use same tools**: Ensures consistency

This eliminates surprises where local passes but CI fails.
