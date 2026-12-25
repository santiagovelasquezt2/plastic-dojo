extends SceneTree
## The King of the Hill edge against 4FBm7_KmQbI 1207-1209 s: one colour turn
## takes 52 frames at 60 fps, white for most of it and green for about 11
## frames, the same whoever holds the hill. The light is thick, the crown is
## shaded in every phase, and Lion Temple's lens leaves both alone.

const HILL := preload("res://scenes/modes/hill_zone.tscn")
const MODE := preload("res://scripts/modes/king_of_the_hill_mode.gd")
const TEMPLE := preload("res://scenes/stages/lion_temple.tscn")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String, value: Variant = "") -> void:
	if not ok:
		failures += 1
		printerr("[HILL_EDGE] FAIL %d Hz %s %s" % [Engine.physics_ticks_per_second, what, value])


func _run() -> void:
	for rate in [60, 120]:
		Engine.physics_ticks_per_second = rate
		var steps := roundi(52.0 / 60 * rate)
		var turns := []
		for seat in [-1, 0, 1, 2, 3]:
			var zone: Node3D = HILL.instantiate()
			root.add_child(zone)
			zone.set_physics_process(false)
			zone.set_holder(seat)
			var turn := []
			var white := 0
			var green := 0
			var flat := 0
			var thick := 0.0
			for i in steps + 1:
				zone._physics_process(1.0 / rate)
				var color: Color = zone.stripe.material_override.albedo_color
				turn.append(color)
				if i == steps:
					break
				white += int(minf(color.r, minf(color.g, color.b)) > .8)
				green += int(color.g > color.r + .1 and color.g > color.b + .1)
				var paints: Array = zone._emblem.map(func(part: MeshInstance3D) -> float: return part.material_override.albedo_color.r)
				flat += int(paints[2] + .1 > paints[3] or paints[3] + .1 > paints[1])
				thick = maxf(thick, _thickness(zone.stripe))
			_check(white > steps * .4, "the edge is mostly white", [seat, white, steps])
			_check(green > 0 and green < steps * .25, "the green is short", [seat, green, steps])
			_check(flat == 0, "the strokes are deeper than the heart, the heart than the rim", [seat, flat, steps])
			_check(thick > .14 and thick < .18, "the light is as thick as filmed", [seat, thick])
			_check(turn[0].is_equal_approx(turn[steps]) or absf(turn[0].g - turn[steps].g) < .02,
					"the turn repeats after 52 frames", [turn[0], turn[steps]])
			turns.append(turn)
			zone.free()
		for turn: Array in turns:
			_check(turn == turns[0], "no seat colours the edge")
	_lens()
	print("[HILL_EDGE] %s" % ("FAIL" if failures else "PASS"))
	quit(int(failures > 0))


## In units, where the light is at least half as bright as at its middle.
func _thickness(band: MeshInstance3D) -> float:
	var image: Image = band.material_override.albedo_texture.get_image()
	var rows := 0
	for y in image.get_height():
		rows += int(image.get_pixel(image.get_width() / 2, y).a > .5)
	return float(rows) / image.get_height() * band.mesh.size.y * band.scale.y


## The mode tells the temple's lens about the hill, and the next match starts without it.
func _lens() -> void:
	var hill: Node3D = TEMPLE.instantiate()
	root.add_child(hill)
	var mode: Node = MODE.new()
	mode.stage = hill
	root.add_child(mode)
	mode.build()
	var other: Node3D = TEMPLE.instantiate()
	var seen := [hill, other].map(func(stage: Node3D) -> Variant:
		return (stage.get_node(^"Lens/Diffusion") as ColorRect).material.get_shader_parameter(&"hill"))
	_check(seen[0] == 1.0 and not seen[1], "only the hill's own temple lets its light through", seen)
	mode.free()
	hill.free()
	other.free()
