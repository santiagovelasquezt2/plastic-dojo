#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
# Use the same Windows launcher from Git Bash and cmd. Keep res:// paths intact.
case "$(uname -s)" in
  MINGW*|MSYS*)
    if [[ -n ${GODOT_BIN:-} && -x $GODOT_BIN ]]; then
      export GODOT_BIN="$(cygpath -aw "$GODOT_BIN")"
    fi
    MSYS2_ARG_CONV_EXCL='*' exec powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File tools/godot.ps1 "$@" ;;
esac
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
  source tools/godot.sh
fi
# Godot consumes --windowed before scripts can see it. Forward both couch
# switches as user arguments and keep engine options before the separator.
engine=()
game=()
import_only=false
separator=false
for option in "$@"; do
  if $separator; then
    game+=("$option")
  else
    case "$option" in
      --import) import_only=true ;;
      --) separator=true ;;
      --couch|--windowed) game+=("$option") ;;
      *) engine+=("$option") ;;
    esac
  fi
done
# A fresh checkout needs both the imported resources and global class cache.
stamp=game/.godot/plastic-dojo-import
revision=$(git rev-parse --verify HEAD:game 2>/dev/null || echo unpacked)
if $import_only || [[ ! -d game/.godot/imported || ! -s game/.godot/global_script_class_cache.cfg ||
                     ! -f $stamp || $(cat "$stamp") != "$revision" ]]; then
  echo "Importing Plastic Dojo..." >&2
  rm -f "$stamp"
  log=$(mktemp "${TMPDIR:-/tmp}/dojo-import.XXXXXXXX")
  trap 'rm -f "$log"' EXIT
  import_args=(--headless --import)
  if $import_only; then
    import_args+=(${engine[@]+"${engine[@]}"})
  fi
  if ! "$GODOT_BIN" --path game "${import_args[@]}" >"$log" 2>&1 || grep -q 'ERROR:' "$log"; then
    cat "$log" >&2
    exit 1
  fi
  echo "$revision" > "$stamp"
  if $import_only; then cat "$log"; exit 0; fi
  rm -f "$log"
  trap - EXIT
fi

# Empty-array expansion also works on the Bash 3.2 shipped with macOS.
exec "$GODOT_BIN" --path game ${engine[@]+"${engine[@]}"} -- ${game[@]+"${game[@]}"}
