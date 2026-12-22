#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
GODOT_BIN="${GODOT_BIN:-}"
if [ -z "$GODOT_BIN" ]; then
  if command -v godot >/dev/null 2>&1; then
    GODOT_BIN="$(command -v godot)"
  elif [ -x /home/box/.local/bin/godot ]; then
    GODOT_BIN="/home/box/.local/bin/godot"
  elif [ -x /workspace/plastic-dojo-monitor/godot/Godot_v4.8-stable_linux.x86_64 ]; then
    GODOT_BIN="/workspace/plastic-dojo-monitor/godot/Godot_v4.8-stable_linux.x86_64"
  else
    echo "ERROR: Godot 4.8 binary not found" >&2
    exit 1
  fi
fi
exec "$GODOT_BIN" --path game "$@"
