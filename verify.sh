#!/usr/bin/env bash
# Read-only verification for global-maximise-window-shortcut.
set -uo pipefail

LABEL="com.lukehaines.global-maximise-window-shortcut"
APP_PATH="$HOME/Applications/Global Maximise Window Shortcut.app"
EXECUTABLE_PATH="$APP_PATH/Contents/MacOS/GlobalMaximiseWindowShortcut"
PLIST_PATH="$HOME/Library/LaunchAgents/$LABEL.plist"
LOG_PATH="$HOME/Library/Logs/GlobalMaximiseWindowShortcut.log"
USER_ID="$(id -u)"
FAILURES=0

pass() { printf 'PASS  %s\n' "$*"; }
fail() { printf 'FAIL  %s\n' "$*"; FAILURES=$((FAILURES + 1)); }

if [[ -x "$EXECUTABLE_PATH" ]]; then
  pass "native app is installed"
else
  fail "native app is missing or not executable"
fi

if [[ -d "$APP_PATH" ]] \
  && codesign --verify --deep --strict "$APP_PATH" >/dev/null 2>&1; then
  pass "app signature is valid"
else
  fail "app signature is invalid"
fi

if [[ -f "$PLIST_PATH" ]] && plutil -lint "$PLIST_PATH" >/dev/null 2>&1; then
  pass "LaunchAgent plist is valid"
else
  fail "LaunchAgent plist is missing or invalid"
fi

if launchctl print "gui/$USER_ID/$LABEL" >/dev/null 2>&1; then
  pass "login LaunchAgent is loaded"
else
  fail "login LaunchAgent is not loaded"
fi

if pgrep -x GlobalMaximiseWindowShortcut >/dev/null 2>&1; then
  pass "native app process is running"
else
  fail "native app process is not running"
fi

if [[ -f "$LOG_PATH" ]] \
  && grep -Eq \
    "Accessibility permission is enabled|Maximised focused window|Restored focused window" \
    "$LOG_PATH"; then
  pass "Accessibility permission is enabled"
else
  fail "Accessibility permission is not enabled"
fi

if [[ -f "$LOG_PATH" ]] \
  && grep -q "Registered global shortcut Command + Section" "$LOG_PATH"; then
  pass "Command + Section global shortcut is registered"
else
  fail "global shortcut registration was not confirmed"
fi

if [[ -x "$EXECUTABLE_PATH" ]] \
  && "$EXECUTABLE_PATH" --geometry-tests >/dev/null 2>&1; then
  pass "geometry and display-selection tests pass"
else
  fail "geometry or display-selection tests fail"
fi

if [[ "$FAILURES" -eq 0 ]]; then
  printf '\nAll checks passed.\n'
  exit 0
fi

printf '\n%s check(s) failed.\n' "$FAILURES"
printf 'Re-run ./install.sh, approve Accessibility if requested, then verify again.\n'
exit 1
