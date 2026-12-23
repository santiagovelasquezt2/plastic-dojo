# Staring Forest comparison views

The [stage survey](../../../../research/spec/stages_all.md#staring-forest) identifies F1, F2 and F3. F1 is the default scene view. Run the following commands from the worktree root. The checked-in GLB and six texture maps can be used directly. The generator uses Blender 4.3, NumPy and Pillow and reads no source images.

## Rebuild and test

```bash
blender --background --python-exit-code 1 --python game/tools/blender/build_stage_forest.py
./play.sh --headless --import
./play.sh --headless --fixed-fps 60 --script res://tests/stage_forest_test.gd
./play.sh --headless --fixed-fps 120 --script res://tests/stage_forest_test.gd
```

Expect `[STAGE_FOREST] PASS` twice. Each run sets Jolt to both tick rates, probes the basin, risers and beam, then moves a body through the beam, lands on it and drops to the floor. It also checks the imported beam vertices, projected spawn positions, camera, key light and texture sizes.

## Orchestrator captures

Use Bash. The scene assigns the GLB materials and supplies the lighting and diffusion pass. The output retains the full 16:9 field of view at 640 pixels per comparison panel.

```bash
set -euo pipefail
renderer=compatibility
run=(xvfb-run -a ./play.sh --rendering-method gl_compatibility --rendering-driver opengl3)

capture_forest() {
  local plate="staring_forest_$1"
  local shot="/tmp/staring_forest/$renderer/$plate.png"
  shift
  "${run[@]}" --audio-driver Dummy --fixed-fps 60 --script res://tools/render_shot.gd -- \
    --scene res://scenes/stages/staring_forest.tscn --out "$shot" \
    --width 1280 --height 720 --frames 12 "$@"
  python3 game/tools/make_compare.py --panel-width 640 \
    --ref "research/spec/frames/stages/$plate.jpg" --ours "$shot" \
    --out "/workspace/plastic-dojo-rebuild/compare/staring_forest/$renderer/$plate.png" \
    --title "Staring Forest · $plate · $renderer"
}

forest_views() {
  capture_forest 1
  capture_forest 2 --camera-pos 0,5.742222,21.566845 --camera-target 0,5.742222,0
  capture_forest 3 --camera-pos 1.586667,0.868889,11.333333 --camera-target 1.586667,0.868889,0
}
forest_views
```

For Forward+ on a desktop with a supported graphics device, reuse the functions in the same Bash session.

```bash
renderer=forward_plus
run=(./play.sh --rendering-method forward_plus)
forest_views
```

| Plate | What to inspect |
| --- | --- |
| [F1](../../../../research/spec/frames/stages/staring_forest_1.jpg) | The beam spans x234–372 at y201 in the fighting plane. Check the slight sag of the high pole at y81, the gap in the stone crown, the narrowed left eyelid, the lit right eye and the dark canopy edges. |
| [F2](../../../../research/spec/frames/stages/staring_forest_2.jpg) | Check the exposed ear and patterned band, tilted second head, olive light at the cheek, green gap between trunks and the three curved stone courses. Use the survey swatches away from transient effects. |
| [F3](../../../../research/spec/frames/stages/staring_forest_3.jpg) | Check the cropped underside of the timber, open eye near (366, 56), nose and lip joints, broad fan ribs and the walking surface in front of them. The close camera is an estimate. |

## Evidence and limits

- The perspective camera uses a 35° vertical field of view. At Z = 0 the wide view maps 45 pixels to the project's 1.70 m fighter. The mesh and collision coordinates share an origin at (320, 330).
- The survey's y313 is a front stone proxy. In the supplied archive, `4FBm7_KmQbI/f_00725.jpg` shows the fighter's feet below the stone apron. Aligning the beam and apron across shots places the bottom of the moss lane near y330 in F1. Frame 00727 shows the rise on the left. F3 places four fighters across that lane. Their order and exact starting positions are inferred.
- In `cOZJkHw1MEw`, frames 00406, 00416 and 00477 show fighters on the high left rock, lower left step and right shelf respectively. The stage treats these as solid continuations of the floor on layer 1. The concealed edges, riser shapes and limits at x0 and x640 are estimates.
- The beam is static and one-way on layer 2. The upper pole, branches, carved blocks and steps behind the lane have no established collision or damage behavior. The supplied views do not establish beam motion or the original drop-through rule.
- Fighters, HUD, orange targets, fragments and the glowing ball belong to gameplay. They are excluded from the stage. The offline geometry previews are preliminary. Godot captures and independent visual scoring remain pending.
