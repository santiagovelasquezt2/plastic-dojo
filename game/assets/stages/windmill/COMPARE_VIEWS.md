# Windmill comparison views

Use the full 640 × 360 plates in the [Windmill survey](../../../../research/spec/stages_all.md#windmill). M1 is the opening view. The other views check the same geometry at different camera distances. No reference files are read by the Blender generator.

## Rebuild and verify

Run from the worktree root. Blender 4.3 needs NumPy and Pillow. The seven procedural PNGs and GLB are included. The scene supplies the surface materials, so use the stage scene for visual review.

```sh
slot=/workspace/plastic-dojo-rebuild/with_render_slot.sh
"$slot" blender --background --python-exit-code 1 --python game/tools/blender/build_stage_windmill.py
"$slot" ./play.sh --headless --import
"$slot" ./play.sh --headless --fixed-fps 60 --script res://tests/stage_windmill_test.gd
"$slot" ./play.sh --headless --fixed-fps 120 --script res://tests/stage_windmill_test.gd
```

Both runs should print `[STAGE_WINDMILL] PASS`. The test switches the Jolt tick rate inside each run. It checks the projected markers, hub and sail radius, then probes the floor, both boundaries, shelf edges, open gap and shed roof. It times a second of rotation and moves a body through each raised surface in both directions.

## Orchestrator captures

Run this Bash block on a display-enabled host. It writes the v5 Compatibility plates in a separate directory to preserve the offline previews. Use the first draw for M1. Keep the fixed frame rate and counts together for the other sail angles.

```bash
slot=/workspace/plastic-dojo-rebuild/with_render_slot.sh
renderer=v5-compatibility
run=("$slot" xvfb-run -a ./play.sh --rendering-method gl_compatibility --rendering-driver opengl3)
capture_windmill() {
  local plate="windmill_$1" frames="$2"
  local shot="/tmp/windmill/$renderer/$plate.png"
  shift 2
  "${run[@]}" --audio-driver Dummy --fixed-fps 60 --script res://tools/render_shot.gd -- \
    --scene res://scenes/stages/windmill.tscn --out "$shot" \
    --width 1280 --height 720 --frames "$frames" "$@" || return 1
  python3 game/tools/make_compare.py --panel-width 640 \
    --ref "research/spec/frames/stages/$plate.jpg" --ours "$shot" \
    --out "/workspace/plastic-dojo-rebuild/compare/windmill/$renderer/${plate}_v5.png" \
    --title "Windmill M${plate#windmill_} (v5 Compatibility)"
}
capture_windmill 1 1
capture_windmill 2 60 --camera-pos 0.32,4.29,18.9 --camera-target 0.32,4.29,0
capture_windmill 3 102 --camera-pos 2.55,2.05,11.64 --camera-target 2.55,2.05,0
capture_windmill 4 96 --camera-pos -2.37,4.16,6.0 --camera-target -2.37,4.16,0
```

| Plate | Inspect |
| --- | --- |
| M1 | Hub at (296, 65), lower left bar near (122, 150), left and right poles at x43 and x610. Check the shadow under the mill deck, the paired posts and narrow highlight below the right deck and the transition from path to soft wheat. |
| M2 | Hub near (290, 140), exposed gable, white plume, both guy ropes and the two smaller mills. |
| M3 | Hub near (165, 12). Check the timber courses, right deck ends, roof tiles, pink flowers and the low statue left of the door. |
| M4 | Close view of the pierced hub, lashings, bowed rails and panel seams. The basket is mode specific. |

## Interpretation

The camera is level with a 35° vertical field of view. One metre projects to 39 px at Z = 0 in M1. The default spawn order follows green P1 on the left, blue P2 on the right eave, yellow P3 on the right shelf and red P4 on the mill shelf. The individual introductions in `cOZJkHw1MEw` frames 00063, 00065, 00067 and 00069 clarify their positions. Frame 00117 resolves the figure on the plinth and the ornament above the door.

The pole limits, depth, floor between visible contacts, shed collision profile and one-way rules are estimates. The P2 close-up shows support at the right lip. The rest of that roof is inferred. Use collision layers 1 and 2 and call `set_drop_through` for the supporting deck until clear. Sails and the bent connection have no confirmed collision or damage response. The rotor runs counterclockwise at the observed 50°/s. It shares a pivot across the frame and cloth meshes. No fighters, HUD, loose vessels, transient effects or mode objectives are baked into the stage.

The shader combines painted occlusion with directional lighting. Compare the sky, amber cloth and dark doorway to the survey swatches in both renderers. Check that the depth pass softens the distant mills and near grass without obscuring the shelf edges. Offline geometry previews are preliminary. See the [Phase C review](../../../../research/review/stage_windmill.md) for the critique, pass history and v5 verification status.
