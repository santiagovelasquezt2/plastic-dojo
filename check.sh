#!/usr/bin/env bash
# Plastic Dojo 1:1 Rebuild Gate — runs headless checks at 60 Hz and 120 Hz physics.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

if [ ! -f game/project.godot ]; then
  echo "[CHECK] No game/project.godot yet (pre-bootstrap reference phase). OK."
  exit 0
fi

logs="$(mktemp -d "${TMPDIR:-/tmp}/plastic-dojo-check.XXXXXXXX")"
chmod 700 "$logs"
cleanup() {
  local rc=$?
  if [ "$rc" -eq 0 ] && [ "${KEEP_LOGS:-0}" != "1" ]; then
    rm -rf "$logs"
  else
    echo "QA logs kept in $logs" >&2
  fi
}
trap cleanup EXIT
echo "QA logs in $logs"

run_check() {
  local label="$1" log="$logs/$1.log"
  shift
  printf '%s  ' "$label"
  if ! ./play.sh --headless "$@" >"$log" 2>&1 || grep -Eq 'ERROR:|SCRIPT ERROR:|\] FAIL' "$log"; then
    cat "$log" >&2
    return 1
  fi
  grep -E 'WARNING:|^Godot Engine' "$log" || true
  grep -E '^\[[A-Z]+\]|PASS' "$log" | tail -1 || true
}

run_check import --import
run_check main --quit-after 8

if [ -d game/tests ]; then
  for rate in 60 120; do
    while IFS= read -r test_file; do
      name="$(basename "$test_file" .gd)"
      run_check "${name}-${rate}hz" --fixed-fps "$rate" --script "res://tests/${name}.gd"
    done < <(find game/tests -maxdepth 1 -name '*_test.gd' | LC_ALL=C sort)
  done
fi
echo "[CHECK] ALL PASSED"
