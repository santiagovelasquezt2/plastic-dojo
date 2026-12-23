# City Park comparison views

The [City Park survey](../../../../research/spec/stages_all.md#city-park) identifies the three gameplay views and the stage selector. Compare the full frame at 640 × 360. P1 is the scene's default camera. P2 exposes the left roof and moon. P3 checks the lower windows, parapet and paving at close range. P4 supplies the silhouette of the creature and hanging lights. Its yellow rays belong to the menu.

## Build and test

Run from the worktree root with Blender 4.3, NumPy, Pillow and Godot 4.8. The generator reads no footage or reference images. The GLB carries geometry, UVs and painted vertex colors. Load the stage scene to apply the six procedural maps, lighting and lens shader.

```bash
slot=/workspace/plastic-dojo-rebuild/with_render_slot.sh
"$slot" blender --background --factory-startup --python-exit-code 1 --python game/tools/blender/build_stage_park.py
"$slot" ./play.sh --headless --import
"$slot" ./play.sh --headless --fixed-fps 60 --script res://tests/stage_park_test.gd
"$slot" ./play.sh --headless --fixed-fps 120 --script res://tests/stage_park_test.gd
```

Each invocation should print `[STAGE_PARK] PASS`. The test explicitly switches Jolt between 60 and 120 physics ticks per second. It checks the projection, material assignments, spawns, lane, roof ends and wall limits. A character body passes upward, lands, drops through and walks both ways on each pitch.

## Orchestrator captures

Run this Bash block from the worktree root. For a Forward+ comparison on a graphics workstation, set `renderer=forward_plus` and `run=("$slot" ./play.sh --rendering-method forward_plus)`. This keeps the two sets of images separate.

```bash
slot=/workspace/plastic-dojo-rebuild/with_render_slot.sh
renderer=compatibility
run=("$slot" xvfb-run -a ./play.sh --rendering-method gl_compatibility --rendering-driver opengl3)
capture_city_park() {
  local plate="$1" ref="$2"
  local shot="/tmp/city_park/$renderer/$plate.png"
  shift 2
  "${run[@]}" --audio-driver Dummy --fixed-fps 60 --script res://tools/render_shot.gd -- \
    --scene res://scenes/stages/city_park.tscn --out "$shot" \
    --width 1280 --height 720 --frames 15 "$@" || return 1
  python3 game/tools/make_compare.py --panel-width 640 \
    --ref "$ref" --ours "$shot" \
    --out "/workspace/plastic-dojo-rebuild/compare/city_park/$renderer/$plate.png" \
    --title "City Park · $plate · $renderer"
}
frames=research/spec/frames/stages
capture_city_park city_park_1 "$frames/city_park_1.jpg"
capture_city_park city_park_2 "$frames/city_park_2.jpg" \
  --camera-pos -2.28125,2.546875,9.920112 --camera-target -2.28125,2.546875,0
capture_city_park city_park_3 "$frames/city_park_3.jpg" \
  --camera-pos -0.484375,1.046875,4.560737 --camera-target -0.484375,1.046875,0
capture_city_park wide /workspace/plastic-dojo-rebuild-ref/frames/4FBm7_KmQbI/f_00437.jpg \
  --camera-pos -0.640625,3.34375,11.654487 --camera-target -0.640625,3.34375,0
```

| View | Check |
| --- | --- |
| P1 | Left roof (0,157) to (102,204), right roof (475,207) to (640,147), standing line y325. Check tower axis x300, scalloped eaves near y188, partial left blind, cream panes and the lantern pair near (401,237) and (417,242). |
| P2 | Check moon against the curled ornament, tower axis near x398 and left roof against the tilted side building. |
| P3 | Check the stone lamps, shallow steps and cool light on the irregular paving. Ignore the crown and glowing hill boundary. |
| Wide | Check the end railings, canopy and full silhouette against the moon. The capture uses the same source recording as P1 and P2. |

## Surface checks

In the right-roof view, the brightest part of the dragon's outer rim passes through (367, 52) and (379, 69). The right trunk reaches about x511 at y89. The corner post of the far rail starts near (588, 90). These coordinates refer to the 640 × 360 panel, excluding the comparison header.

The paving texture stores the bevel height in alpha. The mesh uses the same height field at a lower resolution. Check the reflection and the thin slate chips from both P1 and P3. The loaded scene hides the seat boards but preserves the one-way platforms.

## Interpretation and integration

The level 35° camera projects one metre to 64 px at Z = 0. P1 supplies the visible slopes. The offscreen runs, depth, end stops and other camera positions are estimates. The outer rails in frame 00437 inform the roof limits. The two floor markers estimate the spacing in frame 00436. The other two use occupied roof areas from P1 and P2. The material colors and glow need review in both renderers.

Keep fighters on Z = 0 with collision mask 3. Layer 1 contains the floor, house foundations and outer stops. Layer 2 contains the two single-sided slopes. For intentional drops, call `set_drop_through(fighter, deck, true)` on the supporting roof, then pass `false` after the fighter clears it. The one-way behavior follows the project's platform convention. The footage does not establish a drop rule or access to the rear tower.

The hanging lights have small dark markings. No readable sign text is visible in the supplied frames. Fighters, HUD, weapons, loose vessels and mode effects are separate from this stage. Godot captures and independent fidelity scoring remain with the orchestrator and reviewer.
