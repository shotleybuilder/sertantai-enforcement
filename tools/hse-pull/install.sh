#!/bin/bash
#
# install.sh - Build hse-pull, put it in ~/.local/bin, and link its systemd user units.
# The timer is NOT enabled: that's a separate step, with Jason's go:
#   systemctl --user enable --now hse-pull.timer
#
# Usage: ./install.sh              # build, install, link (timer left disabled)
#        ./install.sh --uninstall  # disable the timer, remove the units and the binary
#                                  # (the store and its NAS copy are left alone)
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
BIN="$HOME/.local/bin/hse-pull"
UNITS="$HOME/.config/systemd/user"

if [ "${1:-}" = "--uninstall" ]; then
    systemctl --user disable --now hse-pull.timer 2> /dev/null || true
    rm -f "$UNITS/hse-pull.service" "$UNITS/hse-pull.timer" "$BIN"
    systemctl --user daemon-reload
    echo "uninstalled (the store is untouched)"
    exit 0
fi
[ -z "${1:-}" ] || { echo "usage: $0 [--uninstall]" >&2; exit 1; }

cargo build --release --manifest-path "$HERE/Cargo.toml"
install -D -m 755 "$HERE/target/release/hse-pull" "$BIN"
mkdir -p "$UNITS"
ln -sf "$HERE/systemd/hse-pull.service" "$UNITS/hse-pull.service"
ln -sf "$HERE/systemd/hse-pull.timer" "$UNITS/hse-pull.timer"
systemctl --user daemon-reload
echo "installed $BIN; units linked; timer NOT enabled"
systemctl --user list-timers --all hse-pull.timer --no-pager || true
