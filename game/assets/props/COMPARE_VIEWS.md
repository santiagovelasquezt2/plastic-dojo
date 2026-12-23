# Weapons, pots and pickups

The [motion sheet](../../../research/spec/physics_vfx_audio.md#weapons-and-loose-objects) defines the video keys and zero-based presentation frames. The [item survey](../../../research/03-characters-arenas-items.md) covers throwing, the noodle carton, the green fish and the crate. The scale here is 1.70 metres per standing fighter.

| Scene | Supplied view | What to compare |
| --- | --- | --- |
| staff | T 4820, [Glade 17](../../../research/spec/frames/glade/17-staff-pot.jpg) | Slim red shaft, pale end sleeves, horizontal span around 1.6 fighter heights |
| nunchaku | P 2130, 2136, 2144 | Blue handles with silver collars and short links. Check the free handle through the turn and disarm |
| shuriken | M 19024 | Four straight ground points, countersunk bore and bright bevels. The detached star is left of the fighter |
| clay_pot | [Glade 17](../../../research/spec/frames/glade/17-staff-pot.jpg), T 3794, 3803, 3813 | Pale belly, dark opening and foot, small side loops, pale fracture edges |
| gold_pot | [Glade 22](../../../research/spec/frames/glade/22-gold-pot.jpg), P 1951 | Wide bright lip, dark throat, gold body on the right deck |
| fish | [Whale W1](../../../research/spec/frames/stages/whale_restaurant_1.jpg), [UI 19](../../../research/spec/frames/ui/19-fish.jpg) | Low green silhouette and narrow tail wrist. [UI 14](../../../research/spec/frames/ui/14-tutorial.jpg) gives a larger secondary view |
| noodles | T 7200, 7420 | White folded flaps and a small round seal. The pickup follows the floor view and omits the sticks seen earlier in the lesson. |
| crate | [Glade 21](../../../research/spec/frames/glade/21-pendulum-box.jpg) | Brown panels and narrow green strap |

## Build and exercise

Blender 4.3 with Pillow builds the geometry and packs its generated maps into the GLBs. Godot import writes the adjacent PNGs. Run from the worktree root.

```sh
slot=/workspace/plastic-dojo-rebuild/with_render_slot.sh
"$slot" blender -b -t 2 --python-exit-code 1 -P game/tools/blender/build_weapons_props.py
"$slot" ./play.sh --headless --rendering-driver opengl3 --import
for rate in 60 120; do
  for suite in weapons_props phase_d_props_physics game_modes; do
    "$slot" ./play.sh --headless --rendering-driver opengl3 --fixed-fps "$rate" --script "res://tests/${suite}_test.gd"
  done
done
```

Instantiate `res://scenes/props/<scene>.tscn` under the arena at Z = 0. Set the position before adding it, so the two nunchaku pivots start aligned. Modes supply spawns, replacement stars, scoring and optional container `contents`. The Glade controller passes right-stick motion through to held props. No fixed drops have been added to the match.

- `fighter.press(&"grab", aim)` searches near the reaching hand. A second grab drops the object. A lesson can call `prop.pickup(fighter)` for direct placement.
- `fighter.swing_prop(aim)` takes world XY with positive Y up. `fighter.press(&"punch", aim)` uses the fighter's throw wind-up. `prop.throw_prop(aim)` releases immediately. A mode can call `prop.consume()` on held noodles.
- Observe `picked_up`, `released`, `struck` and `shattered` for mode logic. Props forward cues through the current or last fighter to CombatVFX. For unowned impacts use `combat_cue`. Avoid wiring both routes to the same listener. The shared audio bank provides the clack. The shatter signal carries the contact impulse for a dedicated ceramic cue.

The recordings do not establish exact masses, break thresholds, damage, healing, projectile speeds, chain link count, debris lifetime or interior geometry. These values are estimates. Both pots break into three shoulder sections and three base sections. Their crack paths and lower section widths differ. The fish uses one rigid body. The small carton mark is an approximation of the visible strokes.

## Isolated capture for review

The QA scene fixes each model at a separate X coordinate under shared lights. The nunchaku use the P 2130 pose. Z sets the camera distance for an individual crop. These isolated views check proportions and finishes. Stage lighting and motion need additional in-context comparison.

```bash
slot=/workspace/plastic-dojo-rebuild/with_render_slot.sh
out=/tmp/weapons-props
while read -r item x z; do
  "$slot" xvfb-run -a ./play.sh --rendering-driver opengl3 --audio-driver Dummy --fixed-fps 60 \
    --script res://tools/render_shot.gd -- --scene res://tools/props_compare.tscn \
    --out "$out/$item.png" --camera-pos "$x,0,$z" --camera-target "$x,0,0" --fov 35
done <<'VIEWS'
staff 0 3
nunchaku 5 2.3
shuriken 10 0.8
clay_pot 15 1.4
gold_pot 20 1.4
fish 25 1.2
noodles 30 1.2
crate 35 1.9
VIEWS
```

## Close-up sheet

The [showcase](../../scenes/props/closeup.tscn) uses the imported GLBs with a fixed orthographic camera. The [review](../../../research/review/weapons_props.md) records the source rectangles and the limits of pose matching. Each model has an independent uniform magnification. The three visible pieces in each fracture view are posed for inspection. Use the gameplay scenes to check scatter and contact.

For v9 the five links span 342 mm between their outer edges. The two gameplay pins remain 300 mm apart. The showcase magnifies the chain by 314 px/m and the two grips by 284 and 280 px/m to match the visible span in P 2130. The carton is tipped toward the camera to expose its lining. The shared studio lights show the material response without the stage flash or pickup glow.

```bash
slot=/workspace/plastic-dojo-rebuild/with_render_slot.sh
out=/tmp/weapons-props
"$slot" xvfb-run -a ./play.sh --rendering-driver opengl3 --audio-driver Dummy --fixed-fps 60 \
  --script res://tools/render_shot.gd -- --scene res://scenes/props/closeup.tscn \
  --out "$out/godot.png" --width 1920 --height 1080
python3 game/tools/make_compare.py \
  --ref /workspace/plastic-dojo-rebuild/compare/weapons_props/reference.png \
  --ours "$out/godot.png" --out "$out/weapons_props_godot.png" \
  --title "Weapons & breakables  /  Godot OpenGL"
```
