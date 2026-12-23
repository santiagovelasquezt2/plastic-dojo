# Lion Temple comparison views

The [Lion Temple survey](../../../../research/spec/stages_all.md#lion-temple) supplies the four 640 × 360 views. Use the full image. L1 is the default camera. L4 supplies the clearest view of the platform endpoints.

## Rebuild and verify

Run from the worktree root with Blender 4.3, NumPy, Pillow and Godot 4.8. The generator constructs the mesh, vertex lighting and four seeded textures without reading any image files. Keep the import settings alongside the generated files.

```bash
slot=/workspace/plastic-dojo-rebuild/with_render_slot.sh
"$slot" blender -b -t 4 --python-exit-code 1 -P game/tools/blender/build_stage_lion.py
"$slot" ./play.sh --headless --import
for rate in 60 120; do
  "$slot" ./play.sh --headless --fixed-fps "$rate" --script res://tests/stage_lion_test.gd
done
```

Each test run exercises Jolt at both physics rates. The asset checks cover the 5,800,000-byte limit, the silhouettes of both brows, helmet height and boot placement. The Jolt checks cover the projected contacts and edges, single-sided traversal, drop-through, uninterrupted floor, side walls, four spawns, weight travel and overlap with a fighter-layer probe.

## Capture

Run on a host with X11 socket access. The frame counts below assume 60 fixed frames per second. V13 samples L1 at frame 2 with the gong close to its opening angle. The L4 comparison uses a 34.1° vertical lens. The camera pans slightly left and pitches down to keep the bridge near row 130 and bring the foreground pier across the left edge. These estimates apply to the capture tool only.

```bash
renderer=compatibility
run=(/workspace/plastic-dojo-rebuild/with_render_slot.sh xvfb-run -a ./play.sh --rendering-driver opengl3 --rendering-method gl_compatibility)
out="/tmp/lion_temple/$renderer"
mkdir -p "$out"
capture_lion() {
  local i="$1" frames="$2"
  shift 2
  "${run[@]}" --audio-driver Dummy --fixed-fps 60 --script res://tools/render_shot.gd -- \
    --scene res://scenes/stages/lion_temple.tscn --out "$out/lion_temple_$i.png" \
    --width 1280 --height 720 --frames "$frames" "$@" || return 1
  python3 game/tools/make_compare.py --panel-width 640 \
    --ref "research/spec/frames/stages/lion_temple_$i.jpg" \
    --ours "$out/lion_temple_$i.png" \
    --out "/workspace/plastic-dojo-rebuild/compare/lion_temple/$renderer/lion_temple_$i.png" \
    --title "Lion Temple L$i · $renderer"
}
capture_lion 1 2
capture_lion 2 49 --camera-pos 0.162,3.12,13.20
capture_lion 3 49 --camera-pos 3.333,2.875,11.89
capture_lion 4 74 --camera-pos -0.80,2.98,11.06 --camera-target -1.00,2.415,0 --fov 34.1
```

| View | Check in reference space |
| --- | --- |
| [L1](../../../../research/spec/frames/stages/lion_temple_1.jpg) | Large inward-facing lions, dark standing figures, amber gap behind pagoda, bridge top near row 174, pivot (301,188), weight (378,284), pink flower (179,313). |
| [L2](../../../../research/spec/frames/stages/lion_temple_2.jpg) | Wider lane, low weight and right shelf near row 240. |
| [L3](../../../../research/spec/frames/stages/lion_temple_3.jpg) | Camera tracks right, moving bridge centre to x160. |
| [L4](../../../../research/spec/frames/stages/lion_temple_4.jpg) | Lane row 309, shelves near row 211, bridge near row 129 and weight at left. Check opening, stair foreshortening and pillar overlap. |

## Measurements and integration

One projected fighter height is one stage unit. At Z = 0 the L1 mapping is X = (u − 313) / 46.25 and Y = (329 − v) / 46.25. L1 uses a level 35° vertical lens. Projecting the same contact edges into the estimated L4 camera gives the following positions, rounded to pixels.

| Surface | L1 model X @ Y | L4 model X @ Y | L4 survey X @ Y |
| --- | --- | --- | --- |
| Left shelf | 86–214 @ 245 | 115–260 @ 211–212 | 110–259 @ 211 |
| Bridge | 225–401 @ 174 | 272–475 @ 130 | 273–480 @ 129 |
| Right shelf | 412–540 @ 245 | 487–635 @ 212 | 484–634 @ 210 |

The table projects collision spans at Z = 0. The visible edges include the projecting stone lips and vary with depth. The cantilevered ledges have asymmetric stonework over symmetric collision spans. Floor and wall bodies use layer 1. The three elevated surfaces use layer 2 and the Glade one-way convention. The stairs, piers and statues sit behind the fighting lane. The camera focal length, shelf depth, walls at ±6.119, spawn contacts and one-way rules are estimates. No opening frame establishes the spawn order.

The drum follows a 123 px arm. The unscaled scene opens at 0.676 radians. The [stage script](../../../scripts/stages/lion_temple_stage.gd) controls the scaled swing, period, contact and damage. Baskets, the illuminated hill strip, pickups, fighters and HUD belong to the respective modes.

## Native Compatibility capture without an X11 listener

V14 uses the V13 camera commands and frame counts with the repository's [private Wayland sink](../../../tools/offscreen_wayland.py). Godot opens a software OpenGL 3 context and saves its own viewport. Run this from the worktree root to reproduce the comparisons.

```bash
/workspace/plastic-dojo-rebuild/with_render_slot.sh xvfb-run -a python3 -B - <<'CAPTURE'
from pathlib import Path
import sys
sys.path.insert(0, "game/tools")
from make_compare import compare
from offscreen_wayland import run

out = Path("../compare/lion_temple/v14")
out.mkdir(parents=True, exist_ok=True)
temp = Path("/tmp/lion_temple/v14")
temp.mkdir(parents=True, exist_ok=True)
close = ["--camera-pos", "-0.80,2.98,11.06",
         "--camera-target", "-1.00,2.415,0", "--fov", "34.1"]
for view, frames, camera in [(1, 2, []), (4, 74, close)]:
    shot = temp / f"lion_temple_{view}.png"
    log = shot.with_suffix(".log")
    command = ["./play.sh", "--display-driver", "wayland", "--rendering-driver",
               "opengl3", "--rendering-method", "gl_compatibility", "--audio-driver",
               "Dummy", "--fixed-fps", "60", "--script", "res://tools/render_shot.gd",
               "--", "--scene", "res://scenes/stages/lion_temple.tscn",
               "--out", str(shot), "--width", "1280", "--height", "720",
               "--frames", str(frames), *camera]
    with log.open("w") as output:
        code = run(command, ".", output, temp / "data")
    print(f"L{view} Godot exit {code}", log.read_text())
    if code or "[SHOT] Saved" not in log.read_text() or "ERROR" in log.read_text():
        raise SystemExit(1)
    ref = Path(f"research/spec/frames/stages/lion_temple_{view}.jpg")
    compare(ref, shot, f"Lion Temple L{view} · v14", 640).save(
        out / f"lion_temple_{view}_v14.png")
CAPTURE
```

In this sandbox Xvfb fails to bind its socket. The outer wrapper can return 1 after both Godot processes exit 0. Check the individual exit codes and save messages.

## V12 geometry

The consecutive trailer frames near 64.4 seconds in `UMZvqgxK3S8` show the bowed left head and the right profile against the sky. The hill footage in `Q6nyGszGClM` gives close views of the gong and stonework near 282.5 seconds, both heads near 286.5 and 298.5 seconds, and the helmet, chest and skirt near 306.5 and 314.5 seconds. The generator models two distinct continuous stone surfaces in a single mesh. It bakes short-range occlusion before simplifying the carvings. The two armored guardians share one instanced mesh. All four maps remain external at 512 × 512.

## V12 footage checks

At 640 × 360, trailer frame 1933 and hill frame 9434 (zero-based) match the survey cameras. The trailer cuts through both crowns. The broad forehead on the west side and the eastern profile have different brow, cheek and jaw shapes. The tips of the carved teeth are an estimate in the shadow. The hill close-up at 282.5 s shows the pale upper handrail interrupted by darker returns, two different floral patterns in the pier and a bright metal reflection near the top of the weight. Sampling the outer petals in a circle about the centre of the large bloom gives 18 peaks. The trailer centre at (179,313) averages RGB (176,135,72) over a 7 × 7 source-pixel patch.

The L4 bridge and shelf contact spans above already agree within five pixels. Keep the L4 camera unchanged. The difference in the foreground column extent is sensitive to depth. The stage script controls the depth range by scaling the focus quad along its local Z axis.

## V13 footage checks

- In `UMZvqgxK3S8` at 52 s the open west jaw has teeth in shadow. At 64.3–64.7 s its forehead faces the camera more directly than the eastern profile. The footage does not support closing both mouths or pitching both heads by the same angle.
- The same 52 s shot shows narrow shoulder plates separate from the face and a broad cuirass with a thin horizontal lip. At 42–43 s the weight has cracks and a bright moving reflection. A central set of rivets is not visible. The large pink flower by the pier fills about 22 pixels in the L1 survey, close to its previous size.
- In `Q6nyGszGClM` near 312 s the four exposed rear blocks are partly screened on the left by flowers. They are separate from the projecting paving along the front. At 314 s there are still dark, spaced recesses behind the horizontal wall bands. The front edges of the ledges turn up in short segmented curbs.
- In the L1 panels, counting pixels with R > 192 and G > 138 within x 264–383, y 0–131 gives 2,702 on console, 3,388 in V12 and 2,535 in V13. In the lower part of that opening (rows 84–131), the counts are 1,671, 2,217 and 1,752 respectively. This measures bright sky and glare together. V13 still has slightly too little sky above the eastern brow. The L4 opening at row 164 starts within six pixels of the original, and the gong centres coincide to within a few pixels. V13 uses the same cameras.

The V13 export is 5,691,456 bytes with 173,424 triangles across ten meshes. The lion mesh has two closed components with 30,256 and 22,924 triangles. The L1 and L4 captures retain the V12 layout of two 640 × 360 panels under a 64-pixel header.

## V14 footage checks

The three new sculpts are the bowed west lion, the east lion in profile and the armor casting shared by the two guardians. The heads use independent solid fields with swept chisels for brows, lip returns, teeth and coiled locks. The casting uses fluted cross sections, overlapping plate edges and curved finger joints. The red and green channels of `carving.png` encode relief slopes. Blue controls cavity darkening, patina and roughness. All three channels come from procedural noise and cuts.

### Corrections to the V13 critique

- `UMZvqgxK3S8` at 52 and 64.3–64.7 s and `Q6nyGszGClM` at 286.5, 298.5 and 311.5 s show shadowed eye openings and teeth. They do not resolve a row of bright teeth or fully exposed round eyes. The west forehead rolls toward the viewer. The east brow overhangs a short muzzle, with a separate chin behind the lip. The V13 inner brow was already near x 356. Moving the entire head left would close the opening too far. V14 changes the profile and removes excess bulk above the east pier.
- The close view of the west warrior at 312.5 s shows a short crest on a tapered helmet, a broad breastplate, a central strap and a narrow edge across the chest. The footage gives little support for a much taller finial or dense horizontal ribs across the entire torso. The molded apron has long, curved borders.
- Both bridge blossoms are visible at 311–313 s, with partial occlusion as the camera moves. V13 already had the flower by the east footing near (416,290). Its prominence changes with the gong's position. The white L4 bridge stripe changes with hill ownership around 312–315 s. It belongs to the mode.
- The west pier close-up at 282.5 s shows alternating diagonal and paired motifs. V13 already alternated them. V14 changes their wear and the lower branch geometry. The wall has real dark recesses. The bright patch in V13 came from the generator's baked falloff. The scene uses a depth-sampling focus quad for blur. There is no local wall light or practical camera blur resource to tune.

### Native comparisons

The GLB contains 175,210 triangles across ten unique meshes and occupies 5,689,532 bytes. The lion mesh has two connected shells with 20,018 and 14,806 vertices. All 104,580 edges have two adjacent triangles. The stage test checks the east mane, upper lip and chin positions and both shoulder spans in addition to the previous tests.

| Measurement at 640 × 360 | console | V13 | V14 |
| --- | ---: | ---: | ---: |
| L1 fifth percentile of display luma | 12.78 | 8.13 | 10.92 |
| L4 fifth percentile of display luma | 10.50 | 7.92 | 10.27 |
| L1 upper east sky pixels | 1,638 | 976 | 1,764 |
| L1 central sky and glare, V13 measurement above | 2,702 | 2,535 | 3,081 |

Display luma uses RGB weights 0.2126, 0.7152 and 0.0722 on each complete panel. The upper east sky count uses G > 138 at x 460–579 and y 0–44. The central sky count includes glare and is sensitive to roof shape. L1 still has extra light under the lower eaves. L4 still has a darker stair opening than the hill footage, which also contains the glowing objective strip. Both original panels match the decoded survey images pixel for pixel.

## V21 footage checks

Use the same L1 and L4 cameras, frame counts, 1280 × 720 viewport and 640 × 360 comparison panels as V14. In the native capture command above change the output directory, title and suffix from `v14` to `v21`. The footage supplied the visual measurements only. The generator still builds all geometry and maps procedurally.

### Corrections to the V14 critique

- Three consecutive frames from `UMZvqgxK3S8` at 64.40 s and two frames from `Q6nyGszGClM` at 286.43 s show warm brown carved planes and large overlapping mane lobes. The west forehead rolls forward. The east profile has a break between the brow and the lip. There is a rising stone return behind the jaw. The heavy, bright collar in V14 overstated it.
- The east brow already reached about x355 in L1. Above row 45 the central opening had **less** glare in V14 than in the footage, 598 pixels against 839. Rows 84–131 had 2,271 against 1,671. The excess was concentrated under the eaves. Enlarging both heads would have narrowed the top further.
- In L4 at row 9, the bright strip at the left edge occupied x62–77 on console and x52–57 in V14, counting G > 102. The gateway and jamb both contribute to the gap. The foreground was already filtered by the depth shader on `Focus`. Its previous Z scale kept the near blur weak. The piers use baked lighting, so changing SSAO would miss their main shadow.
- The close views at 282.40–282.60 s show worn diagonal and paired marks on some courses. V14 cut those into the geometry. V21 leaves plain faces and horizontal trim as directed. The east cap shows the two faces of a corner in the hill footage near 314.33 s. V21 carries both faces down to the slab.
- Two bridge blossoms are visible in the trailer and in the hill pan through 314.33 s. The main floor flower spans about 21 pixels on the central L1 scanline against 23 in V14. A 25–35% reduction would undersize it. The projecting western shelf also has a short raised curb.
- At 52 s in the trailer and 312.22 s in the hill footage the guard has a short crest, central strap and a raised clasp. V14 already had a small buckle. The large fracture and moving glint on the drum are visible in trailer frame `f_00043.jpg`. A pattern of face rivets could not be verified.

The additional stage checks measure the near corners of the east post and cap and the L4 gap between the foreground jamb and rear gateway. Gameplay contacts and camera parameters are unchanged.

### Native comparison measurements

The export occupies 5,696,920 bytes across ten meshes with 173,362 triangles. Each of the 104,052 edges in the two lion carvings has two adjacent triangles. The left panels match the decoded survey frames. The right panels match the 1280 × 720 Godot OpenGL3 captures downsampled with the repo comparison tool.

| Region in the 640 × 360 panels | console | V14 | V21 |
| --- | ---: | ---: | ---: |
| L1 central sky and glare using the V13 threshold | 2,702 | 3,081 | 2,664 |
| L1 sky and glare in rows 84–131 | 1,671 | 2,271 | 1,682 |
| L1 upper west pier mean RGB (220,190,35,45) | 33.7, 25.1, 18.7 | 30.0, 20.6, 14.9 | 34.3, 25.1, 18.7 |
| L1 bridge mean RGB (225,176,168,10) | 105.1, 87.9, 61.0 | 110.8, 92.6, 62.5 | 104.9, 88.3, 60.0 |
| L4 west sky at row 9, G > 102 | x62–77 | x52–57 | x62–74 |

The east carving still has a more distinct cheek fold. The L4 opening lacks the bright hill objective and its light spill. The captures exclude mode elements, actors and HUD. The measurements do not establish a strict review score.

## Review status

Wave 3 used Godot Compatibility captures of L1 and L4. The V7 comparisons use offline OpenGL with the imported meshes. V8 through V14 use native Godot Compatibility frames from the Wayland sink. The [stage review](../../../../research/review/stage_lion_temple.md) records the independent scores, differences between renderers and measured colors. L2–L4 cameras remain estimates.
