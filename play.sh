#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
source tools/engine.sh

stamp=game/.godot/dojo-import
revision="$version $(git rev-parse HEAD:game 2>/dev/null || echo local)"
# Godot consumes --windowed before scripts can see it. Forward both couch
# switches as user arguments and keep engine options before the separator.
engine=()
game=()
separator=false
prepare=true
import=false
for option in "$@"; do
  if $separator; then
    game+=("$option")
  else
    case "$option" in
      --import) import=true; prepare=false; engine+=("$option") ;;
      --version|--help|-h) prepare=false; engine+=("$option") ;;
      --) separator=true ;;
      --couch|--windowed) game+=("$option") ;;
      *) engine+=("$option") ;;
    esac
  fi
done
if $prepare && [[ ! -s game/.godot/global_script_class_cache.cfg || ! -f $stamp || $(cat "$stamp") != "$revision" ]]; then
  echo "Importing Plastic Dojo assets..." >&2
  "$GODOT_BIN" --path game --headless --import
  printf '%s\n' "$revision" > "$stamp"
fi
# Empty-array expansion also works on the Bash 3.2 shipped with macOS.
set -- --path game ${engine[@]+"${engine[@]}"} -- ${game[@]+"${game[@]}"}
if $import; then
  "$GODOT_BIN" "$@"
  printf '%s\n' "$revision" > "$stamp"
else
  exec "$GODOT_BIN" "$@"
fi
