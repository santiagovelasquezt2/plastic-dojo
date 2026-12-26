#!/usr/bin/env bash
# Rebuild one costume file, import it and capture it beside reference.
# usage: costume_preview.sh <hats|masks|tops|legs|feet|hands|none> <tabs, e.g. hair,eyes> <output directory> [name=h,t,ha,l,f,e,hr ...]
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."
part=${1:?Specify part: hats|masks|tops|legs|feet|hands|none}
tabs=${2:?Specify comma-separated tabs}
out=${3:?Specify output directory}
shift 3
case "$part" in
  hats|masks|tops|legs|feet|hands|none) ;;
  *)
    echo "ERROR: invalid costume part: $part (expected hats|masks|tops|legs|feet|hands|none)" >&2
    exit 2
    ;;
esac
ref_frames="${REF_FRAMES:-compare/fp1224/g-custom/ref/frames}"
mkdir -p "$out"

# One preview at a time per user: the import cache is shared.
lock_dir="${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}"
lock_file="${lock_dir}/plastic-dojo-costume-preview-$(id -u).lock"
(umask 077 && : >>"$lock_file")
exec 9<>"$lock_file"
flock 9

run_in_slot() {
  if [ -n "${RENDER_SLOT_CMD:-}" ]; then
    "$RENDER_SLOT_CMD" "$@"
  else
    "$@"
  fi
}

if [ "$part" != none ]; then
  run_in_slot timeout 150 blender -b --factory-startup --python-exit-code 1 \
    -P "game/tools/blender/costume/${part}.py" >"$out/build.log" 2>&1 || { tail -20 "$out/build.log"; exit 1; }
  run_in_slot timeout 200 ./play.sh --headless --import >"$out/import.log" 2>&1 || { tail -20 "$out/import.log"; exit 1; }
fi
run_in_slot timeout 300 ./play.sh --audio-driver Dummy --rendering-driver opengl3 --fixed-fps 60 --resolution 1280x720 \
  -s res://tools/render_editor_catalog.gd -- "$out" "$tabs" "$@" >"$out/capture.log" 2>&1 || { tail -20 "$out/capture.log"; exit 1; }
grep -E "SCRIPT ERROR|ERROR: .*(costume|Parse|Invalid|Capture)|at:.*res://" "$out/capture.log" || true
grep -q "CATALOG. Done" "$out/capture.log" || { echo "Capture did not finish"; exit 1; }
python3 game/tools/editor_catalog_sbs.py "$ref_frames" "$out" "$out/sbs"
ls "$out/sbs"
