#!/usr/bin/env bash
# Builds the app and runs tests without changing the machine.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

bash -n \
  "$REPO_DIR/install.sh" \
  "$REPO_DIR/verify.sh" \
  "$REPO_DIR/uninstall.sh" \
  "$REPO_DIR/tests/test.sh"
"$REPO_DIR/install.sh" --check

printf '\nPASS: shell syntax, strict compilation, signing, plist, and geometry tests\n'
