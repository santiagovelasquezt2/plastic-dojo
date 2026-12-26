# Whale Restaurant comparison views

The [Whale Restaurant survey](../../../../research/spec/stages_all.md#whale-restaurant) supplies the three views. The full-resolution capture `4FBm7_KmQbI/f_00950.jpg` also shows the tail and lower jaw. The Blender script generates the geometry and all five maps from parameters. It reads no images. The Godot scene pairs GLB vertex colors with the procedural maps and adds a warm key, fill and screen diffusion.

## Rebuild and verify

Run from the worktree root with Blender 4.3, NumPy, Pillow and Godot 4.8. Keep the import settings for mipmaps and the unsimplified mesh.

```bash
slot=/workspace/plastic-dojo-rebuild/with_render_slot.sh
"$slot" blender -b -t 3 --python-exit-code 1 -P game/tools/blender/build_stage_whale.py
"$slot" ./play.sh --headless --import
for rate in 60 120; do
  "$slot" ./play.sh --headless --fixed-fps "$rate" --script res://tests/stage_whale_test.gd
done
```

## Camera and collision survey

W1 uses the entire 640 × 360 picture. The level 35° vertical lens is at (0, 2.81578947, 15.0233438). One projected fighter height is 38 px. The Z = 0 lane has X = (u − 320) / 38 and Y = (287 − v) / 38. The tests project both ends of every surface back into W1, check for gaps and overhangs, and exercise ascent, landing, drop-through and water entry in Jolt.

| Node | W1 span in px | Standing row | Physics layer |
| --- | --- | --- | --- |
| Floor | 111–506 | 287 | World |
| LeftShelf | 10–87 | 151 | OneWayPlatform |
| Balcony | 259–383 | 187 | OneWayPlatform |
| RightLower | 463–532 | 215 | OneWayPlatform |
| RightUpper | 466–536 | 112 | OneWayPlatform |

The single-sided surfaces follow the Glade convention. Width and height match the measured projection. Surface depth, the one-way rule, four separated dock spawns and the alternate cameras are estimates. The two ends remain open. Water reaches row 311 at Z = 0, approximately 0.632 fighter heights below the planks. The stage emits `water_entered(body)` once per entering physics body on the fighter, weapon and pickup layers. Match code can group limbs by fighter and decide the outcome. The footage does not establish a penalty, wheel damage or traversal on the whale, rocks or lines. The basket is a visual mode prop controlled by `show_basket`. Actors, HUD, held objects, loose vessels and fish belong to gameplay.

## Serial captures

Use Bash from the worktree root. W2 has a 608 × 342 active picture. Only the temporary comparison copy is cropped. W3 uses a temporary scene with the basket hidden. Run once per renderer. On a Forward+ desktop replace the first two assignments with `renderer=forward_plus` and `run=(./play.sh --rendering-method forward_plus)`. If X11 is unavailable, use the [Wayland helper](../../../tools/offscreen_wayland.py) inside the render slot with `--display-driver wayland --rendering-driver opengl3`.

```bash
renderer=compatibility
run=(xvfb-run -a ./play.sh --rendering-driver opengl3 --rendering-method gl_compatibility)
slot=/workspace/plastic-dojo-rebuild/with_render_slot.sh
out="/tmp/whale_restaurant/$renderer"
mkdir -p "$out"
sed '/^script = ExtResource("1_stage")/a show_basket = false' \
  game/scenes/stages/whale_restaurant.tscn > "$out/whale_no_goal.tscn"
python3 - "$out" <<'PY'
from PIL import Image
import sys
with Image.open("research/spec/frames/stages/whale_restaurant_2.jpg") as ref:
    ref.crop((16, 13, 624, 355)).save(sys.argv[1] + "/ref_2.png")
PY
capture_whale() {
  local i="$1" scene="res://scenes/stages/whale_restaurant.tscn"
  local ref="research/spec/frames/stages/whale_restaurant_$1.jpg"
  shift
  if [[ $i == 2 ]]; then ref="$out/ref_2.png"; fi
  if [[ $i == 3 ]]; then scene="$out/whale_no_goal.tscn"; fi
  "$slot" "${run[@]}" --audio-driver Dummy --fixed-fps 60 --script res://tools/render_shot.gd -- \
    --scene "$scene" --out "$out/whale_restaurant_$i.png" \
    --width 1280 --height 720 --frames 15 "$@" || return 1
  python3 game/tools/make_compare.py --panel-width 640 \
    --ref "$ref" --ours "$out/whale_restaurant_$i.png" \
    --out "/workspace/plastic-dojo-rebuild/compare/whale_restaurant/$renderer/whale_restaurant_$i.png" \
    --title "Whale Restaurant W$i · $renderer"
}
capture_whale 1
capture_whale 2 --camera-pos -2.52,3.2,17.6 --camera-target -2.52,3.2,0 --fov 35
capture_whale 3 --camera-pos -0.88,0.55,7.15 --camera-target -0.88,0.55,0 --fov 35
```

## Review targets

- **W1** Check the clipped whale, horizon near row 195, shelf lips, basket rim near row 266, wheel occlusion and warm reflection left of the restaurant.
- **W2** Compare the whole whale from x245 to x470 in the original recording, the upward tail, jaw opening, rock at the lower edge and water below the pilings.
- **W3** Check the rim highlight, slant of the wheel brace, plank ends, thin transverse supports and water reflections. The view cuts off the upper building.

## v11 footage checks

- In `4FBm7_KmQbI` at 15m23.5s and 15m25.9s the whale has a dark arched recess with two bright horizontal rails. The lower fluke is also visible in the wide shot of `0q06WJR4-4k` at 3m36.5s. Keep both features. The 功夫 plaque spans about 22 pixels in W1, close to the v10 width. The lettering needed thinner strokes.
- In `5bfIZyc1oE0` at 3m48.5s the left porch has a slender post and shallow canopy. The lower rails overlap near the central piling. The wheel and sign have scattered edge highlights.
- The original v10 flowers already had 15 petals. The larger bloom in the 720p clip shows a finer fringe. The new count of 19 approximates that silhouette through the lens blur.

The v11 W1 comparison uses a native Godot 4.8 GL Compatibility capture via Wayland at 1280 × 720 and the same 640 × 360 reference panel as v10. The GLB is 5,090,556 bytes. All five maps remain 512 × 512. The largest geometry savings come from reducing subdivisions on the whale's rear arc, small and defocused stones, petal interiors and the far sides of the water plane.
