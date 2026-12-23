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
# Godot consumes --windowed before scripts can see it. Forward both couch
# switches as user arguments and keep engine options before the separator.
engine=()
game=()
separator=false
for option in "$@"; do
  if $separator; then
    game+=("$option")
  else
    case "$option" in
      --) separator=true ;;
      --couch|--windowed) game+=("$option") ;;
      *) engine+=("$option") ;;
    esac
  fi
done
# Empty-array expansion also works on the Bash 3.2 shipped with macOS.
exec "$GODOT_BIN" --path game ${engine[@]+"${engine[@]}"} -- ${game[@]+"${game[@]}"}
