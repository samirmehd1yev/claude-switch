#!/bin/bash
# Installs claude-switch into ~/.local (CLI in bin/, menu-bar source in share/claude-switch/),
# then builds the menu-bar app and starts it at login.   ./install.sh --uninstall removes it all.
set -euo pipefail
cd "$(dirname "$0")"
BIN="$HOME/.local/bin/claude-switch"
SHARE="$HOME/.local/share/claude-switch"
[ "$(uname)" = Darwin ] || { echo "macOS only"; exit 1; }

if [ "${1:-}" = "--uninstall" ]; then
  [ -x "$BIN" ] && "$BIN" menubar remove
  rm -rf "$BIN" "${SHARE:?}"
  echo "Removed. Your saved accounts are still in ~/.claude-switch (delete it to forget them)."; exit 0
fi

mkdir -p "$(dirname "$BIN")" "$SHARE"
install -m 755 claude-switch "$BIN"
install -m 644 menubar/ClaudeSwitch.swift "$SHARE/"
"$BIN" menubar
case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) echo "Add ~/.local/bin to your PATH to run claude-switch from a terminal." ;; esac
[ -n "$(cat "$HOME/.claude-switch/current" 2>/dev/null)" ] || echo "First time? Run:  claude-switch save main"
