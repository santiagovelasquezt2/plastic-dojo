#!/usr/bin/env bash
# Rebuild one costume file, import it and capture it beside reference.
# usage: costume_preview.sh <hats|masks|tops|legs|feet|hands|none> <tabs, e.g. hair,eyes> <output directory> [name=h,t,ha,l,f,e,hr ...]
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."
part=$1 tabs=$2 out=$3; shift 3
mkdir -p "$out"
export part tabs out
# One preview at a time in this worktree: the import cache is shared.
exec flock /tmp/gcustom_preview.lock /workspace/plastic-dojo-rebuild/with_render_slot.sh bash -c '
  set -e
  if [ "$part" != none ]; then
    timeout 150 blender -b --factory-startup --python-exit-code 1 -P game/tools/blender/costume/$part.py 2>&1 | grep -E "COSTUME|Error|error|line |assert" || true
    timeout 200 ./play.sh --headless --import >"$out/import.log" 2>&1 || true
  fi
  timeout 110 ./play.sh --audio-driver Dummy --rendering-driver opengl3 --fixed-fps 60 --resolution 1280x720 \
    -s res://tools/render_editor_catalog.gd -- "$out" "$tabs" "$@" 2>&1 | grep -E "CATALOG|SCRIPT ERROR|ERROR: .*(costume|Parse|Invalid|Capture)|at:.*res://" || true
  python3 game/tools/editor_catalog_sbs.py /workspace/plastic-dojo-rebuild/compare/fp1224/g-custom/ref/frames "$out" "$out/sbs"
  ls "$out/sbs"' _ "$@"
