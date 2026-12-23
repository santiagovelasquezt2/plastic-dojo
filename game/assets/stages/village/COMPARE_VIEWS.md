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

## V11 footage checks

I decoded the local gameplay videos before changing the model. The closest frame to V1 in `XWpCd-M4ljI` was at 35.469 s. The camera tracks the fighters from 34 to 38 s. The blue streak crosses the statue and leaves, revealing a thin highlight along the rolled cuff. The comparisons below use the exact V10 left panel. Luma uses the OpenCV 8-bit grayscale conversion. Rectangles give x, y, width and height. Coordinates start at the top left of its 640 × 360 active picture.

| Measurement | console | V10 | V11 |
| --- | ---: | ---: | ---: |
| Torii post troughs, rows 172–199 | x355, 399 | x353, 398 | x355, 398 |
| Torii top and lower beam, right half | y154, 165 | y153, 165 | y153, 165 |
| Pagoda span below luma 142, row 79 | x433–457 | x431–458 | x433–460 |
| Trunk left edge at half contrast, rows 3–7 | x34 | x29 | x31 |
| Guardian head edge, 75% to 25% intensity, rows 43–62 | x524–527 | x524–527 | x524–528 |
| Guardian neck mean RGB (557,92,50,44) | 14,14,12 | 11,11,9 | 15,16,14 |
| Guardian rocks 99th percentile luma (475,193,64,49) | 57 | 51 | 60 |
| Forehead peak luma (256,105,26,21) | 164 | 192 | 169 |
| Ground luma deviation (328,299,200,20) | 9.2 | 10.7 | 12.5 |
| Right clearing peak luma (500,279,86,37) | 77 | 89 | 87 |

The wider light falloff around the guardian and the variation across the rocks were more useful than the width of the steepest part of the edge. The sky already had faint variation in V10. The ground figures depend on whether the timer is included. The local strip above excludes it.

- `bYCJoRnUvY8` at 267.16, 307.38 and 308–317 s shows a ribbed, capped lantern between two pink daisies, a rolled robe edge, separated fingers, overlapping hems and curved decoration at the foot. The close view has a different exposure.
- `VrqiVEV3JlU` at 37.54, 37.94 and 39.04 s shows the second lantern on a tilted outcrop, an angled cut in the guardian's face, and a mossy rock below its torso. The lower edge of the torso is partly obscured.
- `6sVX6rUR6i0` from 11–18 s shows two distant towers. Three projecting roof tiers and a finial are visible on the larger one. The path to the temple shows broken horizontal bands. The precise number of risers, recessed timber and hidden sides of the carvings are estimates.

The scene retains its existing camera and canvas order. The stage installs the depth pass from `aperture.gdshader` and the light scatter pass from `diffusion.gdshader` on each instance. The material parameters follow the stage transform in a scaled match. The GLB and surface maps are generated entirely in Blender from geometry, vertex lighting and procedural fields. No footage is read during the build.

### V11 native output

[console and Godot OpenGL3 comparison](/workspace/plastic-dojo-rebuild/compare/village/v11/village_1_v11.png). V11 uses the V10 capture command above with the version changed in the output path and title. Godot 4.8 captured the default camera at 1280 × 720 on frame 15. The console panel matches the V10 reference pixel for pixel. The model is 4,996,572 bytes. The import cache checksums match the GLB and five maps.

Mean absolute RGB error on the same 640 × 360 panels, in 8-bit levels, is a registration check. Strict Neon scores the visible result separately.

| Region | V10 | V11 |
| --- | ---: | ---: |
| Full panel | 10.66 | 9.83 |
| Scenery using the V10 exclusions | 8.96 | 8.17 |
| Bronze (220,90,100,207) | 11.36 | 11.66 |
| Guardian (511,2,103,187) | 7.81 | 6.19 |
| Flowers (169,244,55,47) | 13.94 | 11.58 |
| Temple (91,42,170,77) | 12.96 | 10.09 |

All local regions use the same exclusions. The V3 camera check exposed a gap under the folded hem and too little parallax at the raised hand. The final model closes the underside of the robe and brings the wrist forward. The cast lotus still catches more regular glints than in the footage. The forehead peak has dropped but the face is a little dark, and the grass below the gate still has stronger local contrast.

All 20 direct test scripts passed at each of 60 and 120 Hz in a temporary copy of the project with its research fixtures. These covered all eight stages, hazards batch 2, physics gameplay, bot matches, fighter model and roster, Master Bao, character editor, HUD, camera, four-player matches, modes and solo challenges. Jolt reported job capacity warnings in hazards and Whale at 60 Hz. The full `./check.sh` gate stopped on the sandbox's local socket restriction during editor import.

## V12 footage review

I checked the supplied gameplay sequences before editing. The review below separates visual differences in the wide view from details resolved by camera movement.

* `XWpCd-M4ljI` at 33–39 s shows the blue trail passing over the chest. The exposed cuff has a fine bright return. V11 already has an open hand with four fingers and a thumb. In V1 the highlight merges into a spot centred around y145, about five pixels above the brightest part of the console palm. The closer `bYCJoRnUvY8` views at 307–311 s show separated fingertips and a bright thumb pad, plus a narrow fillet below the hair. I kept the fillet and reshaped the hand, cheek, lids and robes.
* `VrqiVEV3JlU` at 37.8 and 39.04 s shows the angled face cut and an olive boulder under the large stone torso. There is no clear view through to a bright background there. The two ledges on the nearby trunk are real. The pan in `bYCJoRnUvY8` at 310 s also shows shelf growths on the left. I kept the rock and ledges, softened the brow shadow and broke up the regular ledge spacing.
* `6sVX6rUR6i0` at 12–19 s shows a high ridge with flared corners, two wings, a banded approach and two pagodas. V11 already has curled tips. The footage supports deeper returns and shadow beneath them. A full second storey on the central building is uncertain.
* The close shots show distinct daisy rays, warm centres, a dark right bloom and a ribbed lantern cap. The V1 right bloom is still visible. Mean luma in (340,268,17,15) is about 46 on console and 60 in V11, so reducing the whole bloom by 50–60% would overshoot. The new lens treats the low flower bed separately from the raised hand at a similar depth.
* The sky already has procedural wisps. The directional glow and the softness vary by region. For example, at 640 × 360, the standard deviation of luma minus a 1.5 px Gaussian is 1.9 on console versus 3.7 in V11 at the rock lantern (473,157,23,32) and 3.0 versus 2.6 at the gate (344,149,70,60). Compression, transient highlights and different silhouettes all affect edge tests. I used the footage to choose separate blur falloffs for each depth range.

### V12 native output

[V1 comparison](/workspace/plastic-dojo-rebuild/compare/village/v12/village_1_v12.png). The capture follows the V10 Wayland command with V12 in the title and path. Godot 4.8 OpenGL3 Compatibility rendered frame 15 at 1280 × 720. Both 640 × 360 panels were verified against their sources. The left panel matches V11 exactly. The 5,051,492-byte GLB and all five texture maps match the import cache. The default camera, combat plane and collision survey are unchanged.

| Measurement in 8-bit levels | console | V11 | V12 |
| --- | ---: | ---: | ---: |
| Palm mean luma (231,132,20,26) | 44.4 | 37.5 | 44.3 |
| Chest mean luma (249,139,38,24) | 86.5 | 80.3 | 86.5 |
| Lotus high-frequency deviation (220,236,103,26) | 5.2 | 7.2 | 5.0 |
| Right flower mean luma (340,268,17,15) | 46.1 | 59.7 | 46.3 |
| Horizon 95th percentile luma (319,131,53,18) | 248 | 239 | 248 |
| Rock lantern high-frequency deviation (473,157,23,32) | 1.9 | 3.7 | 2.9 |

The deviation rows use the same 1.5 px Gaussian as the gate check. Mean absolute RGB error fell from 9.83 to 9.12 over the whole panel, from 8.17 to 7.53 with the V10 scenery mask, and from 11.66 to 10.11 in the masked bronze region. The lotus still has more regular reflections and the lantern cap remains more distinct than in the wide shot. An independent V12 strict score is pending.

The 22 direct scripts passed at both 60 and 120 Hz in a temporary project copy with the research fixtures. They covered all eight stages, both hazard batches, gameplay physics, bot matches, fighters, character editor, Master Bao, four-player and seat checks, camera, HUD, solo challenges and modes. Jolt reported job-capacity warnings during Village, Hideout and Lion at 60 Hz. The full `./check.sh` gate stopped at editor import when the sandbox blocked local sockets.

## V13 footage validation

I reviewed moving sequences from the supplied recordings before editing. Positions below are measured in the 640 × 360 active V1 picture. I used the comparison crop for registration and the moving views to distinguish scenery from gameplay.

| Claim about V12 | What the footage shows |
| --- | --- |
| The raised fingers form a closed thumb–index loop | `VrqiVEV3JlU` at 37.6 s and `bYCJoRnUvY8` at 307.4 and 310.5 s show an open palm, a separate thumb and several distinct fingertips. I kept them separate and brought the tips closer together. |
| A circular mouth and an open gap between legs are missing | `VrqiVEV3JlU` around 38.9–39.1 s shows an oblique chisel cut and a rounded mossy stone under the torso. V12 already had both. I deepened the cut and relit its lower lip. The carving behind the stone is obscured. |
| The gate and both pagodas are 6–10 px too far right | At 35.2–35.9 s in `XWpCd-M4ljI`, the camera pans rapidly. At V1 the two post shadows average x355 and x399 on console versus x355 and x398 in V12 over rows 172–199. At y79 the large tower spans x433–457 versus x430–460 below luma 142. At y122 the small one spans x383–398 versus x384–397 below luma 168. Their centres already agree. |
| The guardian and trunk need large translations | At y48 the guardian begins at x526 versus x525 in V12. At y9 the trunk spans x35–82 versus x34–86, both at luma 100. The shelf growths are visible during the pan. I kept them and broke up their highlights. |
| The floor has half the detail and the sky lacks any bloom or wisps | The timer affects the ground statistic. In a clear patch at (173,303) of size 131 × 52, the average absolute luma change between neighbours along both axes is 0.54 on console and 0.79 in V12. The large bands of light still differ. V12 already had procedural clouds and two bloom scales. I adjusted their intensity and the amount of daylight reaching dark edges. |

`6sVX6rUR6i0` from 11–19 s shows the separate roof wings and the hill behind the gate. The higher view exposed sky below the large tower in the rebuild. V13 extends both foundations behind the moving crest. The new test projects the imported stage from the V2 camera position. The V3 recording has a darker exposure. All three checks use the same stage materials, lighting and optics.

### V13 native capture

The [V1 comparison](/workspace/plastic-dojo-rebuild/compare/village/v13/village_1_v13.png) uses the V10 Wayland command with the new filename and title. Godot 4.8 OpenGL3 Compatibility rendered 15 frames at fixed 60 fps, 1280 × 720. The left panel matches the V12 reference exactly. The right panel matches the native frame scaled to 640 × 360. No reference imagery enters the model or shaders.

The GLB contains 108,693 vertices and 172,266 triangles in five meshes. It occupies 5,386,296 of 5,800,000 bytes. The import cache matches the model and all five maps. The default lens angle, spawns, floor profile and gameplay remain unchanged.

| Mean absolute RGB error, 8-bit levels | V12 | V13 |
| --- | ---: | ---: |
| Whole panel including gameplay | 9.12 | 8.80 |
| Scenery with the V10 exclusions | 7.53 | 7.27 |
| Bronze with exclusions (220,90,100,207) | 10.11 | 10.05 |
| Guardian with exclusions (511,2,103,187) | 5.88 | 5.38 |
| Gate with exclusions (344,149,70,60) | 7.48 | 6.68 |
| Temple with exclusions (91,42,170,77) | 9.38 | 10.06 |

These values check registration. The temple wings now have shorter inboard corners and more clearance under the upper eaves. Their precise overlap and the returns of the carved stone remain estimates. The lotus highlights still repeat more evenly than the moving reference. No independent V13 score was available.

All 24 affected scripts passed directly at 60 and 120 Hz, including all eight stages, both hazard batches, gameplay physics, bot matches, character checks, multiplayer, camera, HUD, solo challenges, game modes, audio music and quick match. Lion logged a Jolt job capacity warning at 60 Hz. The temporary validation copy used the one-line fighter fix from `a5810bc`, now on main, because this checkout has an undeclared `origin` in `_air_jump`. No fighter files in the worktree changed. The full `./check.sh` gate stopped at editor import on blocked local sockets. Automatic approval rejected the outside-sandbox retry.
