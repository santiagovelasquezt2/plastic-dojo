#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
. ./godot.sh

# Godot consumes --windowed before scripts can see it. Forward both couch
# switches as user arguments and keep engine options before the separator.
engine=()
game=()
import=true
separator=false
for option in "$@"; do
  if $separator; then
    game+=("$option")
  else
    case "$option" in
      --import|--editor|-e|--version|--help) import=false; engine+=("$option") ;;
      --) separator=true ;;
      --couch|--windowed) game+=("$option") ;;
      *) engine+=("$option") ;;
    esac
  fi
done
# The gate imports explicitly once before its headless invocations.
if $import && [[ ${DOJO_IMPORTED:-0} != 1 ]]; then
  echo "Checking Plastic Dojo assets ..." >&2
  "$GODOT_BIN" --path game --headless --import --quiet
fi
# Empty-array expansion also works on the Bash 3.2 shipped with macOS.
exec "$GODOT_BIN" --path game ${engine[@]+"${engine[@]}"} -- ${game[@]+"${game[@]}"}
