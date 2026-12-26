#!/usr/bin/env bash
# Render the three cO states using the public scene interfaces.
set -euo pipefail
cd "$(dirname "$0")/../../.."
version=${1:?Specify a version, for example v5}
[[ $version =~ ^v[0-9]+$ ]] || exit 2
slot="${RENDER_SLOT_CMD:-}"
refs="${REF_FRAMES:?Set REF_FRAMES to the directory containing reference frames (f_00XXX.jpg)}"
out="${OUT_DIR:-compare/ui/$version}"
shots="$(mktemp -d "${TMPDIR:-/tmp}/dojo-ui.XXXXXXXX")"
chmod 700 "$shots"
trap 'rm -rf "$shots"' EXIT
echo "Raw shots in $shots"

# Frame 11 is a specific save. Frame 17 has four active in-world pointers.
cat > "$shots/view.tscn" <<'SCENE'
[gd_scene format=3]

[sub_resource type="GDScript" id="view"]
script/source = "extends Control
func _ready():
	if OS.get_environment('UI_FRAME') == '520':
		var editor = preload('res://scenes/ui/character_editor.tscn').instantiate()
		editor.save_path = scene_file_path + '.cfg'
		editor.locked_heads = PackedInt32Array([6, 8, 9])
		add_child(editor)
	else:
		var hud = preload('res://scenes/ui/combat_hud.tscn').instantiate()
		add_child(hud)
		var points = [Vector2(83,465),Vector2(1193,404),Vector2(1152,133),Vector2(587,132)]
		for i in 4:
			hud.set_marker(i+1, points[i]*size/Vector2(1280,720))
"

[node name="View" type="Control"]
anchors_preset = 15
anchor_right = 1.0
anchor_bottom = 1.0
script = SubResource("view")
SCENE

capture_ui_frame() {
    local name=$1 frame=$2 title=$3 scene=${4:-"$shots/view.tscn"}
    local shot="$shots/$name.png"
    local cmd=(xvfb-run -a ./play.sh --rendering-driver opengl3 --audio-driver Dummy \
        --fixed-fps 60 --script res://tools/render_shot.gd -- --scene "$scene" \
        --width 1280 --height 720 --frames 15 --out "$shot")
    if [ -n "$slot" ]; then
        cmd=("$slot" "${cmd[@]}")
    fi
    UI_FRAME="$frame" "${cmd[@]}" || return 1
    python3 game/tools/make_compare.py --ref "$refs/f_00$frame.jpg" --ours "$shot" \
        --out "$out/${name}_$version.png" --title "$title"
}

status=0
capture_ui_frame level_select 019 'Multiplayer • Level' res://scenes/ui/mode_level_select.tscn || status=1
capture_ui_frame combat_hud 073 'Combat HUD • 4P overlay only' || status=1
capture_ui_frame character_editor 520 'Character Editor • Head' || status=1
exit "$status"
