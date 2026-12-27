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
  stamp=game/.godot/dojo-$version
  # Include directories to catch removals. Ignore Godot's own cache writes.
  if [[ ! -f $stamp || ! -d game/.godot/imported || ! -s game/.godot/global_script_class_cache.cfg ]] ||
     [[ -n $(find game -path game/.godot -prune -o -newer "$stamp" -print) ]]; then
    echo "Importing Plastic Dojo assets (the first run can take a few minutes) ..." >&2
    "$GODOT_BIN" --path game --headless --import --quiet
    touch "$stamp"
  fi
  echo "Starting Plastic Dojo ..." >&2
fi
# Empty-array expansion also works on the Bash 3.2 shipped with macOS.
exec "$GODOT_BIN" --path game ${engine[@]+"${engine[@]}"} -- ${game[@]+"${game[@]}"}
