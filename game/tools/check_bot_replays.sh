#!/usr/bin/env bash
# Compare separate processes without writing shared fixtures or pinning a
# platform-specific Jolt hash. Both runs include the full match matrix.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."
logs="$(mktemp -d "${TMPDIR:-/tmp}/dojo-bots.XXXXXXXX")"
for rate in 60 120; do
  ./play.sh --headless --fixed-fps "$rate" --script res://tests/bot_ai_match_test.gd 2>&1 | tee "$logs/$rate"
  if grep -Eq 'ERROR:|\] FAIL' "$logs/$rate" || ! grep -q '^\[BOT\] PASS' "$logs/$rate"; then
    exit 1
  fi
  grep -E '^\[BOT\] replay 120Hz Jolt [0-9a-f]{64}$' "$logs/$rate" > "$logs/$rate.sha"
  grep -E '^\[BOT\] Expert/Bao replay 120Hz Jolt [0-9a-f]{64}$' "$logs/$rate" >> "$logs/$rate.sha"
  ./play.sh --headless --fixed-fps "$rate" --script res://tests/bot_equipment_test.gd 2>&1 | tee "$logs/$rate.gear"
  if grep -Eq 'ERROR:|\] FAIL' "$logs/$rate.gear" || ! grep -q '^\[BOTEQ\] PASS' "$logs/$rate.gear"; then
    exit 1
  fi
  grep -E '^\[BOTEQ\] replay 120Hz Jolt [0-9a-f]{64}$' "$logs/$rate.gear" >> "$logs/$rate.sha"
  ./play.sh --headless --fixed-fps "$rate" --script res://tests/bot_fish_test.gd 2>&1 | tee "$logs/$rate.fish"
  if grep -Eq 'ERROR:|\] FAIL' "$logs/$rate.fish" || ! grep -q '^\[BOTFISH\] PASS' "$logs/$rate.fish"; then
    exit 1
  fi
  grep -E '^\[BOTFISH\] replay 120Hz Jolt [0-9a-f]{64}$' "$logs/$rate.fish" >> "$logs/$rate.sha"
done
if ! cmp "$logs/60.sha" "$logs/120.sha"; then
  echo "[BOT] FAIL cross-rate replay in $logs" >&2
  exit 1
fi
echo "[BOT] PASS 4 cross-rate replays in $logs"
