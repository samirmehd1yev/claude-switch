#!/bin/bash
# Installs claude-switch: the CLI into ~/.local/bin, the menu-bar app into ~/Applications,
# and a LaunchAgent so the menu-bar app starts at login.   ./install.sh --uninstall removes all three.
set -euo pipefail
cd "$(dirname "$0")"
BIN="$HOME/.local/bin/claude-switch"
APP="$HOME/Applications/Claude Switch.app"
AGENT="$HOME/Library/LaunchAgents/com.github.claude-switch.plist"

launchctl bootout "gui/$(id -u)" "$AGENT" 2>/dev/null || true

if [ "${1:-}" = "--uninstall" ]; then
  rm -rf "$BIN" "$APP" "$AGENT"
  echo "Removed. Your saved accounts are still in ~/.claude-switch (delete it to forget them)."; exit 0
fi

[ "$(uname)" = Darwin ] || { echo "macOS only"; exit 1; }
command -v swiftc >/dev/null || { echo "Needs the Swift compiler: run  xcode-select --install"; exit 1; }

rm -rf "${APP:?}"   # rebuild the bundle from scratch
mkdir -p "$(dirname "$BIN")" "$APP/Contents/MacOS" "$(dirname "$AGENT")"
install -m 755 claude-switch "$BIN"

swiftc -O menubar/ClaudeSwitch.swift -o "$APP/Contents/MacOS/ClaudeSwitch"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>com.github.claude-switch</string>
  <key>CFBundleName</key><string>Claude Switch</string>
  <key>CFBundleExecutable</key><string>ClaudeSwitch</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force -s - "$APP" 2>/dev/null

cat > "$AGENT" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>com.github.claude-switch</string>
  <key>ProgramArguments</key><array><string>$APP/Contents/MacOS/ClaudeSwitch</string></array>
  <key>RunAtLoad</key><true/>
</dict></plist>
PLIST
launchctl bootstrap "gui/$(id -u)" "$AGENT"

echo "Installed. Look for ✳︎ in the menu bar; ⌃⌥⌘S switches accounts."
[ -n "$(cat "$HOME/.claude-switch/current" 2>/dev/null)" ] || echo "First time? Run:  claude-switch save main"
