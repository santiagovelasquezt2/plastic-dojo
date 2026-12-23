# Multiplayer and combat HUD comparisons

Run from the worktree root with Godot 4.8. The PNGs are generated assets. To rebuild them after changing a path or gradient, run `python3 game/scripts/ui/draw_ui.py` with Pillow and NumPy installed. The generator reads no images. Run `./play.sh --headless --import` once in a fresh worktree or after regeneration.

## Level and round start

The first capture corresponds to [03](../../../research/spec/frames/ui/03-level.jpg). The second catches the “Go!” burst in [17](../../../research/spec/frames/ui/17-go.jpg) at full size. The HUD is a transparent Control and the standalone capture has the project's clear color behind it. Compare the overlay against the original gameplay, excluding the background. Keep the default 16:9 framing and omit camera overrides.

```sh
out=/tmp/dojo-ui
mkdir -p "$out"
xvfb-run -a ./play.sh --rendering-driver opengl3 --audio-driver Dummy \
  --fixed-fps 60 --script res://tools/render_shot.gd -- \
  --scene res://scenes/ui/mode_level_select.tscn --width 1280 --height 720 \
  --frames 15 --out "$out/03-level.png"
xvfb-run -a ./play.sh --rendering-driver opengl3 --audio-driver Dummy \
  --fixed-fps 60 --script res://tools/render_shot.gd -- \
  --scene res://scenes/ui/combat_hud.tscn --width 1280 --height 720 \
  --frames 15 --out "$out/17-go.png"
```

For Forward+ on a Mac desktop replace `xvfb-run -a ./play.sh --rendering-driver opengl3` with `./play.sh --rendering-method forward_plus`. Use a separate output directory. At 120 FPS double the frame counts to keep elapsed times the same.

## Game Mode, Settings and live scores

Run in the same shell. This temporary scene sets up the photographed states through the public controls, leaving the game scenes unchanged. Allow the preview to settle before capture. The four health fractions and partial Chi levels in 18 are visual estimates. The snapshot omits the brief trailing damage on P2 and P4.

```sh
cat > "$out/view.tscn" <<'SCENE'
[gd_scene format=3]

[sub_resource type="GDScript" id="view"]
script/source = "extends Control
func _ready():
	var frame = OS.get_environment('UI_FRAME')
	if frame == '18':
		var hud = preload('res://scenes/ui/combat_hud.tscn').instantiate()
		hud.show_start = false
		add_child(hud)
		hud.set_timer(103)
		for i in 4:
			hud.set_health(i+1,[.514,.85,.72,.88][i])
			hud.set_chi(i+1,[1,1.14,.85,1.09][i])
			hud.set_score(i+1,[3,1,0,2][i])
			hud.set_marker(i+1,[Vector2(1181,385),Vector2(405,387),Vector2(123,342),Vector2(1163,215)][i]*size/Vector2(1280,720))
	else:
		var menu = preload('res://scenes/ui/mode_level_select.tscn').instantiate()
		add_child(menu)
		menu.move_cursor(6)
		menu.accept()
		if frame == '05':
			menu.accept()
"

[node name="View" type="Control"]
anchors_preset = 15
anchor_right = 1.0
anchor_bottom = 1.0
script = SubResource("view")
SCENE
for shot in 04-mode 05-settings 18-deathmatch-hud; do
  UI_FRAME="${shot%%-*}" xvfb-run -a ./play.sh --rendering-driver opengl3 --audio-driver Dummy \
    --fixed-fps 60 --script res://tools/render_shot.gd -- \
    --scene "$out/view.tscn" --width 1280 --height 720 \
    --frames 45 --out "$out/$shot.png"
done
```

## Pair the captures

```sh
for shot in 03-level 04-mode 05-settings 17-go 18-deathmatch-hud; do
  python3 game/tools/make_compare.py --ref "research/spec/frames/ui/$shot.jpg" \
    --ours "$out/$shot.png" --panel-width 640 --title "$shot" \
    --out "/workspace/plastic-dojo-rebuild/compare/ui-hud/$shot.png"
done
```

Check the pink bar, inward alignment, preview step and button order in 03–05. Check the four player pointers, five Chi centers per slot, bottom-center clock and crown in 17–18. At 1280 × 720 the upper left health trough begins at (104,44) and the bright timer digits begin at approximately (594,665).

## Integration notes

- Use the D-pad or arrow keys to move, Circle or Enter to select, and Cross or Escape to back out. Set `circle_selects` to false for the reversed legend and gamepad bindings. The mode column follows the [stage compatibility table](../../../research/reference/stages.md#12-multiplayer-mode-compatibility). Settings uses Team = No for free-for-all. The host connects `confirmed` and `back_requested` for transitions.
- The recorded settings establish 03:00 and scores up to 5. Only 03:00 is included in `time_limits` by default. The time arrows cycle if the host supplies more values. Team and Damage Scoring use Yes as the counterpart to the observed No.
- Player IDs are 1–4. Pass health in [0,1] and fractional Chi in [0,5]. Use `set_marker` with local Control coordinates. Set `show_start` to false before adding the HUD if the host triggers `show_banner("Go!")` separately. Use `set_timer` with match seconds or set `countdown` to true for a local clock.
- [Section 8](../../../research/spec/ui_hud.md#8-in-game-hud) shows a bottom timer and “Go!” lettering. The requested `timer_at_top`, `show_banner("KO")` and `show_banner("FIGHT!")` are optional and lack verified reference frames. The previews are procedural illustrations, the display glyphs are hand drawn, and the wider captions use Godot's synthesized bold fallback. Exact font identity, health color thresholds and blink timing remain unverified.
