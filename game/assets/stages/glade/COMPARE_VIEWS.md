# Glade camera comparisons

Run from the worktree root with Godot 4.8. The GLB and nine maps are already generated. To rebuild, use Blender 4.3 with NumPy and Pillow available to its Python interpreter.

```sh
slot=/workspace/plastic-dojo-rebuild/with_render_slot.sh
"$slot" /usr/bin/blender --background --threads 2 --python-exit-code 1 --python game/tools/blender/build_stage_glade.py
"$slot" ./play.sh --headless --import
for hz in 60 120; do
  for suite in stage_glade glade_match glade_bindings; do
    "$slot" ./play.sh --headless --fixed-fps "$hz" --script "res://tests/${suite}_test.gd" || exit 1
  done
done
```

## Capture

These Bash commands use Compatibility with an X display supplied by Xvfb. For Forward+ on a desktop, replace the first line with `run=("$slot" ./play.sh --rendering-method forward_plus)` and the second with `renderer=forward_plus`. Run the rest unchanged. Use a graphical renderer for capture.

```bash
run=("$slot" xvfb-run -a ./play.sh --rendering-driver opengl3 --rendering-method gl_compatibility)
renderer=compatibility
out="/tmp/glade/$renderer"
capture_glade() {
  local plate="$1"
  shift
  "${run[@]}" --audio-driver Dummy --fixed-fps 60 --script res://tools/render_shot.gd -- \
    --scene res://scenes/stages/glade.tscn --out "$out/$plate.png" \
    --width 1280 --height 720 --frames 15 "$@" || return 1
  python3 game/tools/make_compare.py --panel-width 640 \
    --ref "research/spec/frames/glade/$plate.jpg" --ours "$out/$plate.png" \
    --out "/workspace/plastic-dojo-rebuild/compare/glade/$renderer/$plate.png" \
    --title "Glade · $plate · $renderer"
}

# Exercise the default Camera3D without overwriting its transform.
capture_glade 05-two-player-spawn
capture_glade 02-basin-survey --camera-pos 0.17,2.12,9.52 --camera-target 0.17,2.12,0 --fov 35
capture_glade 03-wide-left-trunks --camera-pos -1.3,2.29,13.72 --camera-target -1.3,2.29,0 --fov 35
capture_glade 04-wide-right-trunks --camera-pos 1.52,2.29,13.72 --camera-target 1.52,2.29,0 --fov 35
capture_glade 08-ground-to-upper --camera-pos 0.89,2.03,7.82 --camera-target 0.89,2.03,0 --fov 35
capture_glade 11-lower-deck --camera-pos -1.084,2.083,3.65 --camera-target -1.084,2.083,0 --fov 35
capture_glade 12-upper-deck --camera-pos 1.571,2.88,3.67 --camera-target 1.571,2.88,0 --fov 35
```

## Live opening guard

With the Compatibility command above, capture the match at frame 15 with the normal player controls, opening camera and HUD active. This view uses the roster meshes and face prints instantiated by the match. The Glade wardrobe fits the hats, hair, jacket and guard to these sockets. The trouser shader takes the bend from the moving thigh and shin throughout play. Both knee silhouettes turn right in the low opening, while the lead wrist and torso still satisfy the combat-facing constraints.

```bash
"${run[@]}" --audio-driver Dummy --fixed-fps 60 --script res://tools/render_shot.gd -- \
  --scene res://scenes/matches/glade_match.tscn --out /tmp/glade-live.png \
  --width 1280 --height 720 --frames 15
python3 game/tools/make_compare.py --panel-width 640 \
  --ref research/spec/frames/glade/05-two-player-spawn.jpg --ours /tmp/glade-live.png \
  --out /workspace/plastic-dojo-rebuild/compare/glade_match/v11/glade_live_match_v11.png \
  --title "Glade · Live two-player spawn · v11"
```

## Interpreting the comparisons

Use the complete 640 × 360 study frame. All views use a level 35° vertical lens with vertical aspect lock. The [measurement sheet](../../../../research/spec/stage_glade.md) establishes projected sizes. Lens, depth, hidden collisions and lighting are estimates. The key source is 10° right of −Z and 10° above horizontal. The second light approximates front bounce. The generator paints occlusion in vertex channels and grain in separate maps. The stage shader converts these display values for the linear renderer. The canvas pass diffuses highlights and softens the edges.

| Plate | Check |
| --- | --- |
| 05 | Camera at (−0.96, 0.73, 5.24). Low point near row 260, plaque near column 403, two windows of light. |
| 02 | Low point near (310, 307), two staggered treads, both dummy rims and root fan. |
| 03, 04 | Outer trunk overlap, flower occlusion and slower apparent movement of the cliffs. |
| 08 | Low point near row 328, upper tip against the opening. |
| 11, 12 | Middle tread near row 270 or 254, staggered ends, dark undersides and small fasteners. |

For a luma check, resize each capture to 640 × 360 and crop to (10, 45, 630, 320). Use the gamma-encoded RGB coefficients in the sheet. The reference at spawn has median luma 42.5 and 7% of pixels at or above 220. These statistics include actors and overlays. The scene contains fixed stage elements only. Tutorial targets, fighters, HUD, loose pickups and transient effects belong to separate game states. The two hanging dummies are shown at rest.

In v2 the lower branch keeps the survey collision span. Its underside uses a view-dependent horizontal offset in the stage shader. The GLB stores that offset as one minus vertex alpha. Check the rendered tip against column 202 in [05] and 163 in [02]. Inspect contact and shadow alignment while the camera rises from Y=0.73 to 1.48, particularly with a fighter near the left end. The left dummy is fixed at the [05] alignment and sits slightly right and low in [02]. See the [author review](../../../../research/review/stage_glade.md) for projected measurements and limitations.

## Gameplay integration

One fighter height is one metre. Keep fighter centres at Z = 0 and include layers 1 and 2 in their collision mask. The supporting strips have finite depth for contacts. No additional travel lane, ceiling or kill plane is assumed. Use `set_drop_through(fighter, deck, true)` on the supporting deck, then pass `false` after the body clears it.

The default markers use the two-player opening for P1 and P2. Set `four_player_opening` before adding the scene to the tree to use the outer red and blue starts instead. P3 and P4 use the green and yellow markers in the bordered plate 07. The four-player estimates use the tree axis near u = 320 and approximately 59 pixels per metre. Their Y coordinates follow the floor or upper tread. Camera overrides stay independent of marker selection.
