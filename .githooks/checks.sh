#!/usr/bin/env bash
# Shared helpers for pre-commit and pre-push (sourced, not run).
# Every check blocks: the first one that fails stops the hook with exit 1 and names
# itself (session 2026-11-30-blocking-hooks). The commands mirror CI's
# (.github/workflows/ci.yml), so a change that passes here passes there.

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

ROOT="$(git rev-parse --show-toplevel)"
LOG_DIR="$(git rev-parse --absolute-git-dir)/hook-logs"
mkdir -p "$LOG_DIR"

print_header() {
    echo -e "\n${CYAN}═══════════════════════════════════════════════════════${NC}"
    echo -e "${CYAN}  $1${NC}"
    echo -e "${CYAN}═══════════════════════════════════════════════════════${NC}\n"
}
print_status()  { echo -e "${BLUE}[Check]${NC} $1"; }
print_success() { echo -e "${GREEN}[✓]${NC} $1"; }
print_warning() { echo -e "${YELLOW}[!]${NC} $1"; }
print_error()   { echo -e "${RED}[✗]${NC} $1"; }
print_info()    { echo -e "${CYAN}[i]${NC} $1"; }

# blocked <check name> [hint]: report and stop the hook.
blocked() {
    print_error "BLOCKED by: $1"
    [ -n "${2:-}" ] && print_info "$2"
    print_info "--no-verify is never used: fix the cause, or fix the hook (.githooks/README.md)."
    exit 1
}

# run_check <name> <dir> <command...>: runs the command in <dir> (relative to the
# repo root), logs its output, and blocks on a non-zero exit with the log's tail.
run_check() {
    local name="$1" dir="$2"; shift 2
    local log="$LOG_DIR/$(echo "$name" | tr -c 'A-Za-z0-9._-' '_').log"
    print_status "$name"
    if (cd "$ROOT/$dir" && "$@") > "$log" 2>&1; then
        print_success "$name"
    else
        tail -n 40 "$log"
        echo ""
        blocked "$name" "Full output: $log"
    fi
}

# The toolchain guard: the local Elixir, OTP and Node must be .tool-versions',
# which CI and the Dockerfiles read too.
check_toolchain() {
    local want_erlang want_elixir want_node have_otp have_elixir have_node
    want_erlang=$(awk '$1 == "erlang" {print $2}' "$ROOT/.tool-versions")
    want_elixir=$(awk '$1 == "elixir" {sub(/-otp-.*/, "", $2); print $2}' "$ROOT/.tool-versions")
    want_node=$(awk '$1 == "nodejs" {print $2}' "$ROOT/.tool-versions")

    command -v elixir > /dev/null && command -v erl > /dev/null && command -v node > /dev/null ||
        blocked "toolchain" "elixir, erl and node must be on PATH (.tool-versions: erlang $want_erlang, elixir $want_elixir, nodejs $want_node)"

    have_elixir=$(elixir -e 'IO.write(System.version())' 2>/dev/null)
    have_otp=$(erl -noshell -eval '{ok, V} = file:read_file(filename:join([code:root_dir(), "releases", erlang:system_info(otp_release), "OTP_VERSION"])), io:format("~s", [string:trim(V)]), halt().' 2>/dev/null)
    have_node=$(node --version 2>/dev/null | sed 's/^v//')

    if [ "$have_elixir" != "$want_elixir" ] || [ "$have_otp" != "$want_erlang" ] || [ "$have_node" != "$want_node" ]; then
        print_error "Toolchain mismatch with .tool-versions"
        echo "  elixir: have $have_elixir, want $want_elixir"
        echo "  erlang: have $have_otp, want $want_erlang"
        echo "  nodejs: have $have_node, want $want_node"
        blocked "toolchain" "After a 'brew upgrade', either pin the old versions back or move .tool-versions (CI and the Dockerfiles read it) in its own commit, with the PLT and _build rebuilt."
    fi
    print_success "Toolchain matches .tool-versions (elixir $have_elixir, OTP $have_otp, node $have_node)"
}

# touches_backend / touches_frontend <files...>: which side of the repo a change
# reaches. Anything outside frontend/ counts as backend (mix.exs, config, CI, hooks).
touches_frontend() {
    local f
    for f in "$@"; do case "$f" in frontend/*) return 0 ;; esac; done
    return 1
}
touches_backend() {
    local f
    for f in "$@"; do case "$f" in frontend/*) ;; *) return 0 ;; esac; done
    return 1
}
