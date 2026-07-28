#!/usr/bin/env bash
# Removes only files installed by global-maximise-window-shortcut.
set -euo pipefail

LABEL="com.lukehaines.global-maximise-window-shortcut"
APP_PATH="$HOME/Applications/Global Maximise Window Shortcut.app"
PLIST_PATH="$HOME/Library/LaunchAgents/$LABEL.plist"
LOG_PATH="$HOME/Library/Logs/GlobalMaximiseWindowShortcut.log"
USER_ID="$(id -u)"

printf 'Stopping %s\n' "$LABEL"
launchctl bootout "gui/$USER_ID/$LABEL" >/dev/null 2>&1 || true

if [[ -f "$PLIST_PATH" ]]; then
  rm "$PLIST_PATH"
fi
if [[ -d "$APP_PATH" ]]; then
  rm -rf "$APP_PATH"
fi
if [[ -f "$LOG_PATH" ]]; then
  rm "$LOG_PATH"
fi

cat <<'EOF'
Uninstall complete.

macOS may retain the app's disabled Accessibility entry. You can remove that
entry manually in System Settings > Privacy & Security > Accessibility.
EOF
