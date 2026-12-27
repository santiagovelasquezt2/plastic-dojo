#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
GODOT_BIN="${GODOT_BIN:-}"
if [ -n "$GODOT_BIN" ]; then
  if [ ! -x "$GODOT_BIN" ]; then
    if resolved="$(command -v "$GODOT_BIN" 2>/dev/null)"; then
      GODOT_BIN="$resolved"
    else
      echo "ERROR: GODOT_BIN is not executable: $GODOT_BIN" >&2
      exit 1
    fi
  fi
else
  if command -v godot >/dev/null 2>&1; then
    GODOT_BIN="$(command -v godot)"
  elif command -v godot4 >/dev/null 2>&1; then
    GODOT_BIN="$(command -v godot4)"
  elif [ -n "${HOME:-}" ] && [ -x "$HOME/.local/bin/godot" ]; then
    GODOT_BIN="$HOME/.local/bin/godot"
  elif [ -x /Applications/Godot.app/Contents/MacOS/Godot ]; then
    GODOT_BIN="/Applications/Godot.app/Contents/MacOS/Godot"
  else
    echo "ERROR: Godot 4.8 binary not found. Install Godot 4.8 on PATH or set GODOT_BIN." >&2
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
