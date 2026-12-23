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

These commands use the active picture for each comparison. Only temporary reference copies have recording bars removed. The default V1 camera renders the full viewport. Leave the scene camera untouched for that shot. The X11 commands below require a local display socket. On a restricted host the repository's Wayland helper can present the same Godot OpenGL3 framebuffer.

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

## V10 registration and native capture

The new scenery uses landmarks in the 640 × 360 active V1 panel. The generator back-projects vertices at the depth of each surface, including the relief of the bronze and guardian. This keeps the floor survey and the gameplay camera unchanged. The gate posts pass through x 355 and 398, the roof ridge spans roughly x 153–201 and the pagoda is centered at x 444. The trees frame the picture at x 25–90 and x 617–640. Moving the camera to shift all the scenery left would break those correspondences.

The neighboring frames in `XWpCd-M4ljI` around 35.4–35.7 s show the terrain behind the effects. The closer match frames `bYCJoRnUvY8/f_00310.jpg`, `f_00312.jpg` and `f_00316.jpg` resolve the raised palm, draped hems, three rows of petals, brass foot and dark recesses between the eaves. The footage is used only for measurement and review.

The OpenGL3 lens uses a 28-tap depth-weighted disk on the native scene, then a canvas layer adds wide diffusion below the HUD. The following fallback uses a private Wayland connection when the X11 socket is unavailable. Run from the worktree root after import. Check Godot's exit status in the output, since Xvfb cleanup can fail when the display socket is blocked.

```bash
slot=/workspace/plastic-dojo-rebuild/with_render_slot.sh
out=/tmp/village/compatibility
mkdir -p "$out"
"$slot" xvfb-run -a python3 - "$out" <<'PYTHON'
import os, sys
from pathlib import Path
from PIL import Image
from game.tools.offscreen_wayland import run
out = Path(sys.argv[1])
with Image.open("research/spec/frames/stages/village_1.jpg") as source:
    source.crop((32, 22, 608, 346)).save(out / "ref_1.png")
cmd = ["./play.sh", "--display-driver", "wayland", "--rendering-driver", "opengl3",
       "--rendering-method", "gl_compatibility", "--audio-driver", "Dummy",
       "--fixed-fps", "60", "--script", "res://tools/render_shot.gd", "--",
       "--scene", "res://scenes/stages/village.tscn", "--out", str(out / "village_1.png"),
       "--width", "1280", "--height", "720", "--frames", "15"]
status = run(cmd, os.getcwd(), sys.stdout, out / "data")
print("Godot exit", status)
sys.exit(status)
PYTHON
python3 game/tools/make_compare.py --panel-width 640 \
  --ref "$out/ref_1.png" --ours "$out/village_1.png" \
  --out /workspace/plastic-dojo-rebuild/compare/village/v10/village_1_v10.png \
  --title "Village V1 · v10 · Godot OpenGL3"
```

Earlier comparisons and independent scores are recorded in the [Village review](../../../../research/review/stage_village.md).

### V10 checks

The [native V1 pair](/workspace/plastic-dojo-rebuild/compare/village/v10/village_1_v10.png) uses the same console panel as v9, verified pixel for pixel. Both native controls used the default camera, 1280 × 720, 15 frames at fixed 60 fps, and Godot 4.8 OpenGL3 Compatibility through the Wayland helper. The table gives mean absolute RGB error in 8-bit levels at 640 × 360. The whole panel includes the HUD, fighters and effects.

| Region | Supplied v9 preview | Native v9 | Native v10 |
|---|---:|---:|---:|
| Whole panel | 13.26 | 12.90 | 10.66 |
| Scenery outside exclusion rectangles | 11.64 | 11.10 | 8.96 |
| Bronze region (220,90,100,207) outside exclusions | 20.19 | 18.82 | 11.36 |

The scenery calculation excludes rectangles (x, y, width, height) covering the HUD, fighters and transient effects at (26,8,122,48), (43,319,71,41), (305,316,71,30), (132,215,40,92), (213,148,165,71) and (489,86,34,57). These coarse exclusions also hide part of the robe. The values measure image differences only. No independent V10 Neon score was available. The lotus reflections remain more regular and the right clearing is a little brighter than in V1.

The Village, hazards batch 2, physics gameplay 1:1, fighter model, fighter roster, character editor and HUD scripts passed directly at fixed 60 and 120 fps. The repository gate stopped in the editor import because local sockets were blocked. Godot itself returned zero for import and capture. The GLB and all five maps matched the import cache checksums.
