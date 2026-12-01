#!/bin/bash
# Setup script to install git hooks

# Colors for output
GREEN='\033[0;32m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}Installing git hooks...${NC}"

# Get the root directory of the git repository
GIT_DIR=$(git rev-parse --git-dir)

if [ $? -ne 0 ]; then
    echo "Error: Not in a git repository"
    exit 1
fi

# Configure git to use our hooks directory
git config core.hooksPath .githooks

echo -e "${GREEN}✓ Git hooks installed successfully!${NC}"
echo -e "${BLUE}Hooks are now active:${NC}"
echo "  - pre-commit: toolchain guard, format, compile, credo, ash.codegen, frontend format/lint/check (all blocking), shared light checks"
echo "  - commit-msg: shared light check (no tenant names in the message)"
echo "  - pre-push: shared light checks, toolchain guard, dialyzer, sobelow, deps.audit, both test roles, frontend tests and builds (all blocking)"
echo ""
echo "There is no bypass: --no-verify is banned. See .githooks/README.md."
