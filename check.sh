#!/usr/bin/env bash
# Run from any directory. Godot may exit successfully after a script error.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
logs="$(mktemp -d "${TMPDIR:-/tmp}/plastic-dojo.XXXXXXXX")"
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
  grep -E '^\[[A-Z]+\]|^Input and menu' "$log" | tail -1 || true
}
if [[ $# -gt 1 || ( $# -eq 1 && "$1" != "--long" ) ]]; then
  echo "Usage: ./check.sh [--long]" >&2
  exit 2
fi
run_check import --import
run_check main --quit-after 8
for test in audio_mix music_mix voice_audio_test prop_models_test custom_parts_models_test blender_weapons_test; do
  run_check "$test" --script "res://tests/$test.gd"
done
for rate in 60 120; do
  for test in physics_soak_test ragdoll_flop_test movement_probe fighter_regression reaction_matrix hit_variance_test \
              joint_load edge_cases contact_matrix \
              grip_regression grab_direction input_regression pad_playtest chi_contacts \
              match_regression bot_duels tv_framing party_ball_test party_menu party_scoring \
              stage_variants_test extra_stages_test solo_drills_test club_menu_test round_results fidelity_audit_test; do
    run_check "$test-$rate" --fixed-fps "$rate" --script "res://tests/$test.gd"
  done
  run_check "team_bot_matrix_test-$rate" --fixed-fps "$rate" --script res://tests/team_bot_matrix_test.gd -- "$@"
done
run_check party --fixed-fps 60 --script res://tests/party_rounds.gd -- "$@"
run_check matches --fixed-fps 60 --script res://tests/match_series.gd -- "$@"
