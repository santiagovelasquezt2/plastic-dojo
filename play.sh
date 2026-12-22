#!/usr/bin/env bash
set -euo pipefail
GAME_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/game"
GODOT_BIN="${GODOT_BIN:-$(command -v godot || command -v godot4 || echo /Applications/Godot.app/Contents/MacOS/Godot)}"
if [[ ! -x "$GODOT_BIN" ]]; then
  echo "Install Godot 4.8 or set GODOT_BIN to the executable path." >&2
  exit 1
fi
if [[ ! -f "$GAME_DIR/.godot/global_script_class_cache.cfg" && " $* " != *" --import "* ]]; then
  "$GODOT_BIN" --headless --path "$GAME_DIR" --import
fi
exec "$GODOT_BIN" --path "$GAME_DIR" "$@"
