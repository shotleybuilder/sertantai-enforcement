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
echo "  - pre-commit: formatting, compilation, credo (advisory), ash.codegen, shared light checks"
echo "  - commit-msg: shared light check (no tenant names in the message)"
echo "  - pre-push: shared light checks, dialyzer and deps.audit (advisory), sobelow, tests"
echo ""
echo "There is no bypass: --no-verify is banned. See .githooks/README.md."
