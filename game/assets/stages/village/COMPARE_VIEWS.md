# Village comparison views

The [Village survey](../../../../research/spec/stages_all.md#village) and the selected preview V4 identify the daylight clearing. The two-player view V3 also has a blue sky. The small capped lantern beside the daisies is unlit. Moonlight, neon and traversable roofs appear in the adjacent City Park section. The Village roof clusters and the gate sit behind the combat plane.

## Rebuild and test

Run from the worktree root with Blender 4.3, NumPy, Pillow and Godot 4.8. The generator uses measured coordinates, seeded procedural maps and vertex lighting. It reads no reference images. Keep the five maps and their import settings alongside the GLB.

```bash
slot=/workspace/plastic-dojo-rebuild/with_render_slot.sh
run=("$slot" xvfb-run -a ./play.sh --rendering-driver opengl3 --rendering-method gl_compatibility)
"$slot" blender -b -t 4 --python-exit-code 1 -P game/tools/blender/build_stage_village.py
"${run[@]}" --headless --import
for rate in 60 120; do
  "${run[@]}" --headless --fixed-fps "$rate" --script res://tests/stage_village_test.gd
done
```

## Capture

These commands use the active picture for each comparison. Only temporary reference copies have recording bars removed. The default V1 camera renders the full viewport. Leave the scene camera untouched for that shot. The OpenGL capture needs a host where Xvfb can open a local display.

```bash
renderer=compatibility
slot=/workspace/plastic-dojo-rebuild/with_render_slot.sh
run=("$slot" xvfb-run -a ./play.sh --rendering-driver opengl3 --rendering-method gl_compatibility)
out="/tmp/village/$renderer"
mkdir -p "$out"
capture_village() {
  local i="$1"
  shift
  "${run[@]}" --audio-driver Dummy --fixed-fps 60 --script res://tools/render_shot.gd -- \
    --scene res://scenes/stages/village.tscn --out "$out/village_$i.png" \
    --width 1280 --height 720 --frames 15 "$@" || return 1
  python3 - "$i" "$out" <<'PY'
import sys
from PIL import Image
i, out = int(sys.argv[1]), sys.argv[2]
rect = {1: (32,22,608,346), 2: (6,7,634,360), 3: (32,16,608,340)}
with Image.open(f"research/spec/frames/stages/village_{i}.jpg") as source:
    source.crop(rect[i]).save(f"{out}/ref_{i}.png")
PY
  python3 game/tools/make_compare.py --panel-width 640 \
    --ref "$out/ref_$i.png" --ours "$out/village_$i.png" \
    --out "/workspace/plastic-dojo-rebuild/compare/village/$renderer/village_$i.png" \
    --title "Village V$i · $renderer"
}
capture_village 1
capture_village 2 --camera-pos -0.46,4.86,14.5 --camera-target -0.46,4.86,0 --fov 35
capture_village 3 --camera-pos -2.42,1.30,9.27 --camera-target -2.42,1.30,0 --fov 35
```

## Survey and integration

| View | Landmarks in the original uncropped JPG |
| --- | --- |
| V1 | Grass runs through (49,255), (154,292), (358,288) and (538,281). Check the statue crown near row 112, gold ring near row 282 and gate crosspiece near row 165. |
| V2 | Compare canopy coverage and the visible base at the lower edge. Targets, effects, actors and HUD belong to gameplay. |
| V3 | Check the cropped crown, raised palm, folded legs, petal rims, flowers and lantern. The source has a darker exposure. |
| V4 | Use the selected thumbnail to check stage identity and relative placement. Yellow rays belong to the menu. |

The Glade convention assigns one metre to a projected fighter height. At Z = 0, V1 gives X = (u − 320) / 40 and Y = (292 − v) / 40. The eye is at (0, 2.7, 12.845) with a level 35° vertical lens. The low point falls 83.33% down the active picture, or 79.35% down the 368 px recording. The tests project the four survey points back into the latter coordinate system.

Jolt uses a continuous single-sided floor and layer 1 walls at ±7.2 m. The outer bank extensions and walls use the visible picture limits. No frame establishes exact offscreen bounds. P1 and P2 use the horizontal positions of the two V1 actors projected onto the floor. P3 and P4 are spaced along the interior lane. All four markers are estimated ground contacts at Z = 0, not verified opening positions. The lens, depth, lighting, hidden geometry and alternate cameras are estimates.

## Review status

The [Wave 5 V1 comparison](/workspace/plastic-dojo-rebuild/compare/village/v6/village_1_v6.png) is a Mesa EGL preview using the imported stage and pickup meshes plus the depth and canvas passes. The [Wave 5 review](../../../../research/review/stage_village.md#v6--wave-5-astra-validation) records the test results, sample measurements and capture limits. The supplied v5 pair includes recording bars. Use the active V1 crop above to check placement.

To repeat v6 on a display-enabled host, run the V1 capture above and pair the native output with the same reference.

```bash
python3 game/tools/make_compare.py --panel-width 640 \
  --ref "$out/ref_1.png" --ours "$out/village_1.png" \
  --out "/workspace/plastic-dojo-rebuild/compare/village/v6/village_1_v6_native.png" \
  --title "Village V1 · v6 · Godot Compatibility"
```

The Wave 3 wide pairs use Godot OpenGL Compatibility and the V1 active picture above. They are in `/workspace/plastic-dojo-rebuild/compare/village/v2/`, `v3/` and `v4/` with filenames `village_1_v2.png` through `village_1_v4.png`. These suffixes identify revisions of V1. For the independent scores and remaining differences see the [Village review](../../../../research/review/stage_village.md). Forward+ was outside this pass.
