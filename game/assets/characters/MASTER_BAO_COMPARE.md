# Master Bao comparison guide

The [Bao study](../../../research/spec/characters_tang_custom.md) identifies the cream selector outfit by the bare crown, temple fringe, olive panels and bare shins. The black Gunslinger Hat appears separately in the rewards ledger. The cream figure uses the exposed dome in all five supplied Bao crops.

## Asset and rig

Run from the worktree root with Blender 4.3, NumPy, Pillow and Godot 4.8.

```bash
blender --background --python-exit-code 1 --python game/tools/blender/build_master_bao.py
./play.sh --headless --import
for rate in 60 120; do
  ./play.sh --headless --fixed-fps "$rate" --script res://tests/master_bao_test.gd
done
```

The generator writes `master_bao.glb` and the two procedural maps `textures/tang_face.png` and `textures/tang_beard.png`. Longitude and latitude locate the painted recesses on the face. The beard's grooves share their angular profile with the painted strands. The GLB embeds both maps. Keep its Godot import sidecar to avoid extracting extra copies. All surfaces use the imported StandardMaterial3D finish.

Instance `res://scenes/characters/master_bao.tscn` facing +Z. The soles rest at Y = 0. The 334 px selector span maps to 1.70 m. Depth, cup clearance and camera distances are estimates. The model follows the P1 hierarchy with 15 rigid segments, 14 balls on the moving children and 14 cups on the parents. The L side is the figure's left. Drive the segment transforms in parent-first order. The model contains no running animation or independent physics simulation.

The test checks the crown, sole, beard tip, two embedded maps, materials, joint hierarchy and pivot alignment. It rotates each joint independently and checks an arm swing across physics ticks at both rates.

## Godot captures

The showcase opens on the standing figure. It includes five cameras and warm directional lighting on a plain field. Use the same camera overrides for both renderers. The selector reference has a brighter yellow surround and the U footage shows raised arms during the turn. This scene keeps a single standing pose for silhouette checks.

| Camera | Reference | Check |
| --- | --- | --- |
| FrontCamera | [G 40.75, right panel](../../../research/spec/frames/characters/fighter_wraps.jpg) | Crown y 83, beard end 189, belt 223, cord 250, knees 315, ankles 383, toes 417 |
| FaceCamera | [U 18.85](../../../research/spec/frames/characters/tang_face.jpg) | Dome, two forehead ridges, brow furrows, arched closed lids, nose, separated incisors and moustache tips |
| TurnCamera | [U 19.033](../../../research/spec/frames/characters/tang_turn.jpg) | Ear, sideburn, grin depth, beard taper and two exposed closures |
| SideCamera | [U 19.165](../../../research/spec/frames/characters/tang_side.jpg) | Jaw projection, vertical strands, neck clearance, fringe and sleeve |
| BackCamera | [U 19.35](../../../research/spec/frames/characters/tang_back.jpg) | Scalloped rear hair, collar, shoulder cuts, back folds and belt |

The [meditation frame](../../../research/spec/frames/characters/tang_joints.jpg) supplies evidence for the wrist and knee balls. The selector's closed hands and leg positions differ from the meditation pose.

```bash
set -eu
out=/workspace/plastic-dojo-rebuild/compare/master_bao
refs=research/spec/frames/characters
scene=res://scenes/characters/master_bao_showcase.tscn
renderer=(xvfb-run -a ./play.sh --rendering-driver opengl3)
dest="$out/compatibility"
# For a Forward+ desktop pass, replace the previous two assignments with
# renderer=(./play.sh --rendering-method forward_plus)
# dest="$out/forward_plus"
mkdir -p "$dest"
capture_tang_view() {
  local name="$1" width="$2" height="$3" pos="$4" target="$5" fov="$6"
  local ref="$refs/tang_$name.jpg" crop=640:720:320:0
  "${renderer[@]}" --audio-driver Dummy --fixed-fps 60 --script res://tools/render_shot.gd -- \
    --scene "$scene" --out "$dest/$name.png" --frames 15 --width "$width" --height "$height" \
    --camera-pos "$pos" --camera-target "$target" --fov "$fov"
  if [ "$name" = front ]; then
    ref="$dest/selector.png"
    ffmpeg -loglevel error -y -i "$refs/fighter_wraps.jpg" -vf crop=320:450:320:0 -frames:v 1 "$ref"
    crop=320:450:240:0
  fi
  ffmpeg -loglevel error -y -i "$dest/$name.png" -vf "crop=$crop" -frames:v 1 "$dest/$name-crop.png"
  python3 game/tools/make_compare.py --ref "$ref" --ours "$dest/$name-crop.png" \
    --out "$dest/$name-pair.png" --title "Master Bao / $name"
}
capture_tang_view front 800 450 0,1.5,6 0,0.965,0 22.1
capture_tang_view face 1280 720 -0.014,1.436,2.55 -0.014,1.436,0 12
capture_tang_view turn 1280 720 1.336,1.388,2.094 -0.041,1.388,0.028 14.85
capture_tang_view side 1280 720 2.4,1.34,0.09 0,1.34,0.09 18.1
capture_tang_view back 1280 720 0,1.283,-2.55 0,1.283,0 22.3
```

## Review status

Five preliminary pairs under `/workspace/plastic-dojo-rebuild/compare/master_bao/blender/` show Blender CPU renders of the reimported GLB. The full-body crop matches the vertical landmarks closely. The selector head appears wider across the tufts. In the trailer close-up, the shoulders sit higher and the forehead, teeth and hair are more irregular. Compare the plastic highlights and socket shadows again in Godot.

The orchestrator's Godot captures and independent Phase C review remain pending. Record critique, author verdicts, changes and scores in [the review log](../../../research/review/master_bao.md).
