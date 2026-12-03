#!/usr/bin/env bash
# First-run setup: checks prerequisites, builds the app, and launches it.
# The app imports the flashed layout from Oryx itself on first launch and after
# firmware updates, so neither Keymapp nor a bundled import step is required.
#
# Usage:
#   ./scripts/setup.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

fail() { echo "error: $*" >&2; exit 1; }

echo "==> Checking prerequisites"
command -v swift >/dev/null || fail "Swift not found (install Xcode command-line tools)"
command -v cargo >/dev/null || fail "Cargo not found (install Rust)"

echo "==> Building"
"$ROOT/scripts/build-app.sh"

APP_BIN="$ROOT/build/Moonlander Overlay.app/Contents/MacOS/MoonlanderOverlay"
[ -x "$APP_BIN" ] || fail "build did not produce $APP_BIN"

echo "==> Reading board identity"
IDENTITY="$("$APP_BIN" --print-identity 2>/dev/null || true)"
if [ -n "$IDENTITY" ]; then
  echo "    board reports: $IDENTITY"
else
  echo "    warning: board identity not readable (unplugged, or Keymapp owns it)"
fi

echo "==> Launching"
open "$ROOT/build/Moonlander Overlay.app"
echo "If the overlay cannot reach the board, quit Keymapp or disconnect the board there first."
