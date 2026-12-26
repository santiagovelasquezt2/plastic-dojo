# Fighter comparison views

Use the repository root as the working directory. The black jacket in [the selector](../../../research/spec/frames/characters/fighter_jackets.jpg) and the left fighter in [the tutorial](../../../research/spec/frames/characters/fighter_play.jpg) establish this combination. The selector does not identify a factory default by name. The sculpt follows its upright split collar, fastenings, dark waist band, flared legs and shoes. No hanging knot or headband is visible on this outfit.

## Rebuild and test

Blender 4.3 needs NumPy and Pillow in its Python environment. The script builds each outfit in an empty scene. Each GLB embeds its own 512 × 512 painted face. The exporter samples nearby surfaces in 48 directions to store local visibility in vertex colors. Godot reads the grain separately for roughness and selector reflections.

```sh
slot=/workspace/plastic-dojo-rebuild/with_render_slot.sh
"$slot" /usr/bin/blender --background --threads 2 --python-exit-code 1 --python game/tools/blender/build_fighter.py
/workspace/plastic-dojo-rebuild/with_render_slot.sh ./play.sh --headless --import
/workspace/plastic-dojo-rebuild/with_render_slot.sh ./play.sh --headless --fixed-fps 60 --script res://tests/fighter_model_test.gd
/workspace/plastic-dojo-rebuild/with_render_slot.sh ./play.sh --headless --fixed-fps 120 --script res://tests/fighter_model_test.gd
```

The upright model faces +Z with soles at Y = 0. The scale is 1.70 m over 335 selector pixels and the hair extends above the 72 px head. The 15 named segments form a rigid hierarchy rooted at Pelvis. L and R follow the fighter's anatomy. Each ball belongs to the moving segment and its cup belongs to the parent. Depth, cup clearance and material parameters are estimates from [the fighter study](../../../research/spec/characters_fighters.md).

Set `combat_stance` before adding an instance to the scene tree. The stance is applied once at startup. For ragdoll control leave it off and set global transforms from parent to child.

## Roster capture

Use the four equal 320 × 450 panels in this order. These are project slot assignments. Glade [05](../../../research/spec/frames/glade/05-two-player-spawn.jpg) shows the conical hat with mixed gear. The red set also appears in [07](../../../research/spec/frames/glade/07-four-player-go.jpg).

| Slot | Selector reference | Triangles before import |
| --- | --- | ---: |
| P1 | [Black jacket, left](../../../research/spec/frames/characters/fighter_jackets.jpg) | 38,704 |
| P2 | [Red mask and conical hat, left](../../../research/spec/frames/characters/fighter_masks.jpg) | 25,572 |
| P3 | [Master Mei, right](../../../research/spec/frames/characters/fighter_jackets.jpg) | 40,668 |
| P4 | [Master Ren, left](../../../research/spec/frames/characters/fighter_wraps.jpg) | 37,902 |

The lineup uses one orthographic camera with 7° of downward pitch and a 2.26656 m vertical span. This projects the upright 335-unit ruler onto 335 pixels. Each 320 px slot is 1.611776 m wide. The pitch is estimated from the visible shoe tops and brim. The showcase expands the viewport to fit the capture aspect. A shared selector shader calculates vinyl reflections in view space and a separate shader draws the yellow panel behind the figures. The live match adds a warm fill on the fighters only. Check contact patches there, where the floor and decks supply collision surfaces.

```sh
for fps in 60 120; do
  /workspace/plastic-dojo-rebuild/with_render_slot.sh ./play.sh --headless --fixed-fps "$fps" --script res://tests/fighter_roster_test.gd
done
/workspace/plastic-dojo-rebuild/with_render_slot.sh xvfb-run -a ./play.sh --rendering-driver opengl3 --audio-driver Dummy --fixed-fps 60 \
  --script res://tools/render_shot.gd -- --width 1280 --height 450 --frames 15 \
  --scene res://scenes/characters/fighter_roster_showcase.tscn --out /tmp/fighter-roster.png
```

## P1 capture

Extract the first 320 × 450 pixels of the lineup above to preserve the same camera and pose for both comparisons. Each selector reference contains two consecutive 320 × 450 panels at native resolution.

```bash
refs=research/spec/frames/characters
out=/tmp/fighter-compat
mkdir -p "$out"
ffmpeg -loglevel error -y -i /tmp/fighter-roster.png -vf crop=320:450:0:0 -frames:v 1 "$out/front.png"
ffmpeg -loglevel error -y -i "$refs/fighter_jackets.jpg" -i "$refs/fighter_masks.jpg" -i "$refs/fighter_wraps.jpg" \
  -filter_complex '[0:v]split[j][k];[j]crop=320:450:0:0[p1];[1:v]crop=320:450:0:0[p2];[k]crop=320:450:320:0[p3];[2:v]crop=320:450:0:0[p4];[p1][p2][p3][p4]hstack=inputs=4,format=rgb24' \
  -frames:v 1 "$out/roster-ref.png"
python3 game/tools/make_compare.py --ref "$out/roster-ref.png" --ours /tmp/fighter-roster.png \
  --out "$out/roster-pair.png" --title "Fighters / P1 – P4"
```

The individual showcase opens on a guard at the origin against dark brown. Its upright figure at X = 6 uses the selector finish. Use the turn override for the latter and the close and guard overrides for the former.

Run this Bash block on Linux with Xvfb, xauth and OpenGL 3.

```bash
renderer=(/workspace/plastic-dojo-rebuild/with_render_slot.sh xvfb-run -a ./play.sh --rendering-driver opengl3)
out=/tmp/fighter-compat
mkdir -p "$out"
capture_fighter_view() {
  "${renderer[@]}" --audio-driver Dummy --fixed-fps 60 --script res://tools/render_shot.gd -- \
    --scene res://scenes/characters/fighter_showcase.tscn --frames 15 \
    --out "$out/$1.png" --width "$2" --height "$3" \
    --camera-pos "$4" --camera-target "$5" --fov "$6"
}
capture_fighter_view turn 800 450 2.44,1.28,4.83 6,0.99,0 21.8
capture_fighter_view close 1280 720 0.048,1.26,2.55 0.048,1.26,0 35
capture_fighter_view guard 1280 720 0,1.12,3.65 0,0.81,0 29
```

| Shot | Panel in research/spec/frames/characters | Inspect |
| --- | --- | --- |
| front | [fighter_jackets.jpg](../../../research/spec/frames/characters/fighter_jackets.jpg), left, G 36 | Hair tip near row 70, pale cuffs near 252, coat tails near 243, shoes down to 424. Check the split collar, lapel mark and fist pockets. |
| turn | [editor_turns.jpg](../../../research/spec/frames/characters/editor_turns.jpg), left, C 563.8 | Compare shoulder foreshortening, hand overlap and heel-to-toe projection. This is a custom outfit. Use it for angle and body proportions only. |
| close | [fighter_play.jpg](../../../research/spec/frames/characters/fighter_play.jpg), upper left, F 79 | Compare fringe, compressed lips, cheek shadow, near fist and cream cuff. The tutorial panel is half resolution. |
| guard | [fighter_guard.jpg](../../../research/spec/frames/characters/fighter_guard.jpg), U 24.9 | Inspect articulation at the shoulders, wrists and knees. The trailer has an open hand and bare feet. The showcase retains the selector shoes and tutorial fists. |

## Make paired PNGs

Run in the same shell. The following crops are for review only and stay outside the game. Each PNG puts the reference panel on the left.

```bash
refs=research/spec/frames/characters
compare_fighter_panel() {
  ffmpeg -loglevel error -y -i "$refs/$2.jpg" -vf "$3" -frames:v 1 "$out/$1-ref.png"
  ffmpeg -loglevel error -y -i "$out/$1.png" -vf "$4" -frames:v 1 "$out/$1-crop.png"
  python3 game/tools/make_compare.py --ref "$out/$1-ref.png" --ours "$out/$1-crop.png" \
    --title "P1 fighter / $1" --out "$out/$1-pair.png"
}
compare_fighter_panel front fighter_jackets crop=320:450:0:0 null
compare_fighter_panel turn editor_turns crop=320:440:0:0 crop=320:440:240:10
compare_fighter_panel close fighter_play crop=190:300:0:60 crop=380:600:426:120
compare_fighter_panel guard fighter_guard null crop=640:720:320:0
```

The standard comparison utility fits its inputs to a landscape cell. For the native P1 pair, pad each 320 × 450 input to 960 × 540 at (320,44) before pairing, then extract the two 320 × 450 rectangles at (320,140) and (1280,140) under the resized header. Only the header is resampled.

Godot headless tests use the dummy renderer. Compare real captures from both rendering methods before approving the finish.

## Face review v5

The [five-face review](../../../research/review/fighter_faces_v5.md) includes the selector times, gameplay checks and scorecards. For the high-resolution comparison, use the roster command above at 3840 × 1350 and the [Master Bao front scene](master_bao/COMPARE_VIEWS.md) at 2400 × 1350. Allow eight frames for each capture.

Each fighter occupies a 960 × 1350 panel. Extract the middle 960 × 1350 of Master Bao’s capture at x = 720. For the main grid, resample each panel to 320 × 450 with Lanczos. Crop 186 × 120 from x = 67 and y = 51 for P1–P4 or y = 77 for Master Bao. Use identical crop coordinates in the reference panels and enlarge both sides threefold with bicubic sampling. To inspect the underlying render detail, multiply the crop coordinates and dimensions by three and crop the original rendered panels directly.


## Face review v6

The [v6 record](../../../research/review/fighter_faces_v6.md) identifies the preview renderer, the limits on independent review and the rig checks. Use the same panel sizes, reference times and crop rectangles as v5. On the shared box, capture both scenes with the slot wrapper and OpenGL 3.

```bash
slot=/workspace/plastic-dojo-rebuild/with_render_slot.sh
out=/workspace/plastic-dojo-rebuild/compare/fighter/v6
mkdir -p "$out"
for shot in fighter_roster master_bao; do
  width=3840
  if [ "$shot" = master_bao ]; then width=2400; fi
  "$slot" xvfb-run -a ./play.sh --rendering-driver opengl3 --audio-driver Dummy \
    --fixed-fps 60 --script res://tools/render_shot.gd -- --frames 8 \
    --width "$width" --height 1350 --out "$out/$shot.png" \
    --scene "res://scenes/characters/${shot}_showcase.tscn"
done
```

## Face review v7

The [v7 validation notes](../../../research/review/fighter_faces_v7.md) cover the preserved P2 panel, Master Mei’s pins and the preview lighting. To rebuild the three updated roster slots, append `-- --slots 1 3 4` to the Blender command above. The default still builds all four. Build Master Bao separately with `build_master_bao.py`. For an engine capture use the v6 commands with the output directory changed to `v7`.

## Face review v9

The [v9 record](../../../research/review/fighter_faces_v9.md) covers the targeted fixes from the v8 critique. Xvfb was available, so the v9 PNGs come from the v6 Godot capture commands (output directory `v9`). Use the same panel sizes, reference times and crop rectangles as v5. Rebuild one slot with `-- --slots N` while iterating. A slot takes about eight seconds.

## Face review v10

The [v10 record](../../../research/review/fighter_faces_v10.md) covers the targeted fixes from the strict v9 critique. The v10 PNGs come from the v6 Godot capture commands (output directory `v10`), with the same panel sizes, reference times and crop rectangles as v5. The Master Bao showcase key light casts a hard brow shadow in the Compatibility renderer. Changing `shadow_opacity` or `shadow_normal_bias` has no visible effect there, so judge the eye area with that in mind.
