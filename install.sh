#!/usr/bin/env bash
# Idempotent installer for global-maximise-window-shortcut.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SOURCE_FILE="$REPO_DIR/src/GlobalMaximiseWindowShortcut.m"
INFO_PLIST="$REPO_DIR/app/Info.plist"
PLIST_TEMPLATE="$REPO_DIR/launchd/com.lukehaines.global-maximise-window-shortcut.plist.in"
LABEL="com.lukehaines.global-maximise-window-shortcut"
APP_NAME="Global Maximise Window Shortcut.app"
INSTALL_APP="$HOME/Applications/$APP_NAME"
EXECUTABLE_PATH="$INSTALL_APP/Contents/MacOS/GlobalMaximiseWindowShortcut"
PLIST_PATH="$HOME/Library/LaunchAgents/$LABEL.plist"
LOG_PATH="$HOME/Library/Logs/GlobalMaximiseWindowShortcut.log"
CHECK_ONLY=false

info() { printf '\n==> %s\n' "$*"; }
ok() { printf '    OK: %s\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

usage() {
  printf 'Usage: ./install.sh [--check]\n\n'
  printf '  --check  Build and test without installing or changing services.\n'
}

xml_escape() {
  local value="$1"
  value="${value//&/&amp;}"
  value="${value//</&lt;}"
  value="${value//>/&gt;}"
  value="${value//\"/&quot;}"
  value="${value//\'/&apos;}"
  printf '%s' "$value"
}

if [[ "${1:-}" == "--check" ]]; then
  CHECK_ONLY=true
elif [[ $# -gt 0 ]]; then
  usage
  exit 2
fi

[[ "$(uname -s)" == "Darwin" ]] || die "This installer supports macOS only."
[[ -f "$SOURCE_FILE" ]] || die "Missing $SOURCE_FILE"
[[ -f "$INFO_PLIST" ]] || die "Missing $INFO_PLIST"
[[ -f "$PLIST_TEMPLATE" ]] || die "Missing $PLIST_TEMPLATE"

CLANG_PATH="$(xcrun --find clang 2>/dev/null)" \
  || die "Apple Command Line Tools are missing. Run: xcode-select --install"
SDK_PATH="$(xcrun --sdk macosx --show-sdk-path 2>/dev/null)" \
  || die "The macOS SDK is missing. Run: xcode-select --install"

BUILD_DIR="$(mktemp -d "${TMPDIR:-/tmp}/global-maximise.XXXXXX")"
trap 'rm -rf "$BUILD_DIR"' EXIT
BUILD_APP="$BUILD_DIR/$APP_NAME"
BUILD_EXECUTABLE="$BUILD_APP/Contents/MacOS/GlobalMaximiseWindowShortcut"
GENERATED_PLIST="$BUILD_DIR/$LABEL.plist"

info "Compiling for $(uname -m)"
mkdir -p "$BUILD_APP/Contents/MacOS" "$BUILD_DIR/module-cache"
install -m 644 "$INFO_PLIST" "$BUILD_APP/Contents/Info.plist"
"$CLANG_PATH" \
  -isysroot "$SDK_PATH" \
  -fobjc-arc \
  -O2 \
  -Wall \
  -Wextra \
  -Werror \
  -framework AppKit \
  -framework ApplicationServices \
  -framework Carbon \
  -fmodules-cache-path="$BUILD_DIR/module-cache" \
  "$SOURCE_FILE" \
  -o "$BUILD_EXECUTABLE"
codesign --force --sign - "$BUILD_APP"
codesign --verify --deep --strict --verbose=2 "$BUILD_APP"
plutil -lint "$BUILD_APP/Contents/Info.plist"
"$BUILD_EXECUTABLE" --geometry-tests
ok "App compiled, signed, and passed geometry tests"

APP_XML="$(xml_escape "$INSTALL_APP")"
sed \
  -e "s|__APP_PATH__|$APP_XML|g" \
  "$PLIST_TEMPLATE" > "$GENERATED_PLIST"
plutil -lint "$GENERATED_PLIST"
ok "LaunchAgent configuration validated"

if [[ "$CHECK_ONLY" == true ]]; then
  ok "Check complete; no machine changes were made"
  exit 0
fi

info "Installing the per-user app and login service"
mkdir -p "$HOME/Applications" "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
USER_ID="$(id -u)"
launchctl bootout "gui/$USER_ID/$LABEL" >/dev/null 2>&1 || true
pkill -x GlobalMaximiseWindowShortcut >/dev/null 2>&1 || true
if [[ -x "$EXECUTABLE_PATH" ]] \
  && cmp -s "$BUILD_EXECUTABLE" "$EXECUTABLE_PATH" \
  && cmp -s "$BUILD_APP/Contents/Info.plist" "$INSTALL_APP/Contents/Info.plist"; then
  ok "Installed app is already current"
else
  if [[ -d "$INSTALL_APP" ]]; then
    rm -rf "$INSTALL_APP"
  fi
  cp -R "$BUILD_APP" "$INSTALL_APP"
fi
install -m 644 "$GENERATED_PLIST" "$PLIST_PATH"
: > "$LOG_PATH"
launchctl bootstrap "gui/$USER_ID" "$PLIST_PATH"
launchctl kickstart -k "gui/$USER_ID/$LABEL"
sleep 1
if pgrep -x GlobalMaximiseWindowShortcut >/dev/null 2>&1; then
  ok "Installed and started $LABEL"
else
  die "The app did not remain running. Inspect $LOG_PATH"
fi

info "Checking Accessibility permission"
if grep -q "Accessibility permission is enabled" "$LOG_PATH"; then
  ok "Accessibility is already enabled"
else
  printf '\nmacOS should now show an Accessibility prompt from the running app.\n'
  printf 'Enable "Global Maximise Window Shortcut" in:\n'
  printf 'System Settings > Privacy & Security > Accessibility\n'
  printf 'Then run ./verify.sh.\n'
fi

printf '\nInstallation complete. Verify with:\n  %s/verify.sh\n' "$REPO_DIR"
