# Ninja Hideout comparison views

Run from the worktree root. The [Ninja Hideout survey](../../../../research/spec/stages_all.md#ninja-hideout) gives the N1–N4 landmarks and color samples. Use the stage scene for review. Its shader reads the GLB vertex colors and separate procedural maps.

## Rebuild and test

The GLB and PNGs are included. Rebuilding uses Blender 4.3 with NumPy and Pillow. The generator reads no reference images.

```bash
slot=/workspace/plastic-dojo-rebuild/with_render_slot.sh
"$slot" blender --background --python-exit-code 1 --python game/tools/blender/build_stage_hideout.py
"$slot" ./play.sh --headless --import
"$slot" ./play.sh --headless --fixed-fps 60 --script res://tests/stage_hideout_test.gd
"$slot" ./play.sh --headless --fixed-fps 120 --script res://tests/stage_hideout_test.gd
```

Both test runs should print `[STAGE_HIDEOUT] PASS`. Each checks both Jolt tick rates, including two-way travel across the bridge and ascent, landing and drop-through on each shelf.

## Orchestrator captures

Use Bash to capture all four Compatibility views under Xvfb on a host that allows local display sockets.

```bash
capture_hideout() {
  local renderer="$1"
  shift
  local -a run=("$@")
  local plate shot index
  local -a view
  for index in 1 2 3 4; do
    case "$index" in
      1) view=() ;;
      2) view=(--camera-pos 0.294118,4.882353,9.649883 --camera-target 0.294118,4.882353,0) ;;
      3) view=(--camera-pos -4.676471,2.705882,11.193864 --camera-target -4.676471,2.705882,0) ;;
      4) view=(--camera-pos -0.088235,5.647059,16.790796 --camera-target -0.088235,5.647059,0) ;;
    esac
    plate="ninja_hideout_$index"
    shot="/tmp/ninja_hideout/$renderer/$plate.png"
    "${run[@]}" --audio-driver Dummy --fixed-fps 60 --script res://tools/render_shot.gd -- \
      --scene res://scenes/stages/ninja_hideout.tscn --width 1280 --height 720 \
      --out "$shot" --frames 15 "${view[@]}" || return 1
    python3 game/tools/make_compare.py --panel-width 640 \
      --ref "research/spec/frames/stages/$plate.jpg" --ours "$shot" \
      --out "/workspace/plastic-dojo-rebuild/compare/ninja_hideout/$renderer/$plate.png" \
      --title "Ninja Hideout · N$index · $renderer" || return 1
  done
}
capture_hideout gl_compatibility /workspace/plastic-dojo-rebuild/with_render_slot.sh xvfb-run -a ./play.sh --rendering-method gl_compatibility --rendering-driver opengl3
```

| View | What to check |
| --- | --- |
| N1 | Default camera. Check the bridge from (282,316) to (359,311), left boards at y179–183 and y74–80, right decks at y224 and y134. Compare the charcoal wall at (210,138), warm moon at (336,135), white edge at (482,87) and cloud bank at (51,316). |
| N2 | Inspect the recessed panels, curving stair, right gallery posts, hanging paper lanterns and projection of the left lip. |
| N3 | Check the open fall to the left of the lamp, rounded cliff, leaning window bays, stone courses, bridge slats and stair foot. |
| N4 | Compare the right roof silhouette against the moon, the left tower inclination and the upper sagging line. |

## Interpretation and review status

The camera is level with a 35° vertical field of view. One metre at Z = 0 projects to 34 px in N1. The world origin projects to (320,314). N2–N4 are estimated camera positions. Depth, parallax, hidden surfaces and the extent of the roof above N1 are inferred. Frame 00128 of `4E_mzoBrWxg` shows the two roof outlines together.

Layer 1 joins the two low landings and the sloped crossing. Short bevels span the 1–2 px differences at the joints so a moving foot clears both ends. Layer 2 treats the outer rock shelf and four tower levels as one-way surfaces. Use `set_drop_through(body, deck, dropping)` for the supporting shelf. The stair and roof are visual only. Two straight grip surfaces follow the upper cable. The scene hides their brass meshes after setup so the curved rope stays visible. Both sides and the void below the bridge remain open. The stage sets no elimination height.

P1 and P2 follow the opening positions in `5bfIZyc1oE0` frames 00071–00072. P3 and P4 use estimated positions on the two right levels. The stage excludes fighters, HUD, loose pots, recording borders and the changing Acrobatics outlines. The scenery uses baked vertex lighting and a screen diffusion pass. The moon and fill lights illuminate dynamic actors.

Neon scored Wave 5 at 7.2/10. The [Wave 6 comparison](file:///workspace/plastic-dojo-rebuild/compare/ninja_hideout/v6/ninja_hideout_1_v6.png) uses a Mesa preview of the exported GLB and the scene diffusion shader. A Godot OpenGL capture and independent score remain pending. See the [stage review](../../../../research/review/stage_ninja_hideout.md) for measurements and validation details.
