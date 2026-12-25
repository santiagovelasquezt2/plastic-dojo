extends SceneTree
## The King of the Hill edge against 4FBm7_KmQbI 1207-1209 s: one colour turn
## takes 52 frames at 60 fps, white for most of it and green for about 11
## frames, the same whoever holds the hill.
##
## The emblem (audit O11) is a crown. gYKXwta95RE 3 s shows it 42 px high and
## 44 px wide: two upright inner prongs, two shorter splayed outer prongs, a
## body that narrows to a waist, and a foot band, with lighter light between and
## round them. gYKXwta95RE 633 s and 1ueveCIqD-Q 83 s show the same glyph. It
## has the hue of the edge at that instant: body 7cfcfd in white light d0ffff
## with the white edge (1ueveCIqD-Q 83 s), body 49fffe in light 87ffff with the
## cyan edge (gYKXwta95RE 3 s), body 1aff63 in darker light 31c14f with the
## green edge (gYKXwta95RE 633 s). Its base is on the deck, in front of the
## fighters and behind the strip (1ueveCIqD-Q 73 s).
##
## The crowns (audit O12) are the same glyph at half the size, lemon yellow
## f4f538 with paler prongs and outline, each at its own tilt, three at once at
## the pose rate between the head and 0.3 H above the seat marker (gYKXwta95RE
## 633 s, ui_hud [20]).

const HILL := preload("res://scenes/modes/hill_zone.tscn")
const MODE := preload("res://scripts/modes/king_of_the_hill_mode.gd")
const TEMPLE := preload("res://scenes/stages/lion_temple.tscn")
const H := 1.7
var failures := 0
var _images := {}
var _deep := 0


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
			var thick := 0.0
			for i in steps + 1:
				zone._physics_process(1.0 / rate)
				var color: Color = zone.stripe.material_override.albedo_color
				turn.append(color)
				_emblem_follows(zone, color, seat)
				if i == steps:
					break
				white += int(minf(color.r, minf(color.g, color.b)) > .8)
				green += int(color.g > color.r + .1 and color.g > color.b + .1)
				thick = maxf(thick, _thickness(zone.stripe))
			_check(white > steps * .4, "the edge is mostly white", [seat, white, steps])
			_check(_deep > 0, "the turn reaches the deep green of gYKXwta95RE 633 s", seat)
			_deep = 0
			_check(green > 0 and green < steps * .25, "the green is short", [seat, green, steps])
			_check(thick > .14 and thick < .18, "the light is as thick as filmed", [seat, thick])
			_check(turn[0].is_equal_approx(turn[steps]) or absf(turn[0].g - turn[steps].g) < .02,
					"the turn repeats after 52 frames", [turn[0], turn[steps]])
			turns.append(turn)
			zone.free()
		for turn: Array in turns:
			_check(turn == turns[0], "no seat colours the edge")
		_emblem_is_a_crown()
		_emblem_stands()
		_crowns_rise(rate)
	_lens()
	print("[HILL_EDGE] %s" % ("FAIL" if failures else "PASS"))
	quit(int(failures > 0))


func _shown(crown: Node3D, layer: String) -> Color:
	return (crown.get_node(layer) as MeshInstance3D).material_override.albedo_color


## The emblem shows the colour of the edge: green with the green edge, cyan in
## white light with the white edge. No part keeps a fixed colour.
func _emblem_follows(zone: Node3D, edge: Color, seat: int) -> void:
	var block := _shown(zone.emblem, "Block")
	var prongs := _shown(zone.emblem, "Prongs")
	var outline := _shown(zone.emblem, "Outline")
	var edge_green := edge.g > edge.r + .1 and edge.g > edge.b + .1
	# The white hold of the turn (fcfbfd), not the tinted ramps beside it.
	var edge_white := minf(edge.r, minf(edge.g, edge.b)) > .95
	for shown: Color in [block, prongs, outline]:
		if edge_green:
			# Mint edge, mint emblem (1ueveCIqD-Q 43 s: 42fdd7 in light 6bfee3).
			_check(shown.g > shown.r + .2 and shown.g >= shown.b, "green or mint emblem on the green edge", [seat, shown])
		_check(absf(shown.h - block.h) < .03 or shown.s < .08, "one hue for the whole emblem", [seat, shown, block])
		_check(shown.a > .99, "the emblem does not fade", [seat, shown])
	if edge.g > edge.r + .3 and edge.g > edge.b + .25:
		# The deepest green of the turn. gYKXwta95RE 633 s: body 1aff63 to 2df466,
		# prongs 3ddd6f, light between them 31c14f to 40b857.
		_check(block.g > block.r + .45 and block.g > block.b + .3, "deep green body on the deep green edge", [seat, block])
		_check(outline.g > outline.r + .4, "the light is green on the deep green edge", [seat, outline])
		if block.b < .45:
			# As deep as the reference frame (blue .39 to .40): the light is darker.
			_deep += 1
			_check(outline.v < block.v - .1 and outline.v > .65, "the light is a darker green than the body", [seat, outline, block])
	if edge_white:
		# 1ueveCIqD-Q 83 s: body and foot 7cfcfd, light d0ffff, prongs almost the light.
		_check(block.s > .4 and block.s < .6 and absf(block.h - .5) < .03 and block.v > .97,
				"cyan body on the white edge", [seat, block])
		_check(minf(outline.r, minf(outline.g, outline.b)) > .75 and outline.b >= outline.r and outline.s < .25,
				"near-white light on the white edge", [seat, outline])
		_check(prongs.s < (block.s + outline.s) * .5, "the prongs are nearer to the light than to the body on the white edge",
				[seat, prongs])
	# No reference frame shows a blue emblem: cyan (180 degrees) is the limit.
	_check(block.h <= .505 and block.h > .3, "the body is green to cyan, never blue", [seat, block, edge])
	_check(block.s >= .49 and block.v > .97, "the body is always a deep bright colour", [seat, block])
	_check(prongs.s <= block.s + .01 and prongs.s >= minf(outline.s, block.s) - .01, "the prongs are between the light and the body",
			[seat, prongs, outline, block])
	_check(_shown(zone.emblem, "Light").is_equal_approx(block), "the soft light has the body colour", seat)


## The mask of `layer` (one quad of a crown) at `at`, metres from the middle of
## the foot of the crown.
func _lit(crown: Node3D, layer: String, at: Vector2) -> float:
	var piece: MeshInstance3D = crown.get_node(layer)
	var texture: Texture2D = piece.material_override.albedo_texture
	if not _images.has(texture):
		_images[texture] = texture.get_image()
	var image: Image = _images[texture]
	var size: Vector2 = (piece.mesh as QuadMesh).size
	var uv := Vector2((at.x - piece.position.x) / size.x + .5, .5 - (at.y - piece.position.y) / size.y)
	if uv.x < 0 or uv.x >= 1 or uv.y < 0 or uv.y >= 1:
		return 0.0
	return image.get_pixelv(Vector2i(uv * Vector2(image.get_size()))).a


## The lit runs of `layer` along the level `height`: [left, right] in metres.
## `level` is the least opacity that counts. The soft light is faint.
func _runs(crown: Node3D, layer: String, height: float, level := .5) -> Array:
	var runs := []
	var open := false
	for step in 601:
		var x := (step - 300) * .002
		var lit := _lit(crown, layer, Vector2(x, height)) > level
		if lit and not open:
			runs.append([x, x])
		if lit:
			runs[-1][1] = x
		open = lit
	return runs


## The lowest and the highest lit level of `layer`, metres from the deck.
func _levels(crown: Node3D, layer: String, level := .5) -> Array:
	var low := INF
	var high := -INF
	for step in 501:
		var y := (step - 100) * .002
		if not _runs(crown, layer, y, level).is_empty():
			low = minf(low, y)
			high = maxf(high, y)
	return [low, high]


## gYKXwta95RE 3 s, pixel rows 240 to 281 (42 px), axis x = 344.5.
func _emblem_is_a_crown() -> void:
	var zone: Node3D = HILL.instantiate()
	root.add_child(zone)
	var crown: Node3D = zone.emblem
	var levels := _levels(crown, "Outline")
	var tall: float = levels[1] - levels[0]
	_check(tall > .28 * H and tall < .35 * H, "the lit outline is 0.28 to 0.35 H high", tall)
	var widest := 0.0
	var widest_at := 0.0
	for step in 50:
		var y: float = levels[0] + tall * (step + .5) / 50
		var runs := _runs(crown, "Outline", y)
		if runs.is_empty():
			continue
		var span: float = runs[-1][1] - runs[0][0]
		_check(absf(runs[0][0] + runs[-1][1]) < .012, "the crown is the same on both sides", [y, runs])
		if span > widest:
			widest = span
			widest_at = (y - levels[0]) / tall
	# 44 px wide for 42 px high, widest at the tips of the outer prongs (rows 249-253).
	_check(widest > .95 * tall and widest < 1.15 * tall, "the crown is as wide as it is high", [widest, tall])
	_check(widest_at > .6 and widest_at < .85, "the crown is widest at the outer prongs", widest_at)
	# Rows 244-256: four prong cores at -17, -5, +5.5 and +17.5 px.
	var four := _runs(crown, "Prongs", levels[0] + .70 * tall)
	_check(four.size() == 4, "four prongs", four)
	if four.size() == 4:
		var inner: float = (four[2][0] + four[2][1]) * .5
		var outer: float = (four[3][0] + four[3][1]) * .5
		_check(inner > .08 * tall and inner < .18 * tall, "the inner prongs are 0.13 crown heights from the axis", inner / tall)
		_check(outer > .34 * tall and outer < .46 * tall, "the outer prongs are 0.4 crown heights from the axis", outer / tall)
		var low := _runs(crown, "Prongs", levels[0] + .60 * tall)
		_check(low.size() == 4 and (low[3][0] + low[3][1]) * .5 < outer - .02 * tall, "the outer prongs splay out", [low, four])
		_check(low.size() == 4 and absf((low[2][0] + low[2][1]) * .5 - inner) < .01 * tall, "the inner prongs are upright", [low, four])
	# Rows 240-243 hold the inner pair alone. The outer pair ends at rows 245-247.
	_check(_runs(crown, "Prongs", levels[0] + .92 * tall).size() == 2, "the inner prongs are the taller pair",
			_runs(crown, "Prongs", levels[0] + .92 * tall))
	_check(_runs(crown, "Outline", levels[0] + .92 * tall).size() == 1
			and _runs(crown, "Outline", levels[0] + .985 * tall).size() == 2, "a shallow notch between the inner prongs")
	# Rows 257-268: the body, 29 px wide at the top and 24 px at the waist.
	var top := _runs(crown, "Block", levels[0] + .56 * tall)
	var waist := _runs(crown, "Block", levels[0] + .35 * tall)
	_check(top.size() == 1 and waist.size() == 1, "one body under the prongs", [top, waist])
	if top.size() == 1 and waist.size() == 1:
		var top_width: float = top[0][1] - top[0][0]
		var waist_width: float = waist[0][1] - waist[0][0]
		_check(top_width > .62 * tall and top_width < .78 * tall, "the body is 0.7 crown heights wide at the top", top_width / tall)
		_check(waist_width > .52 * tall and waist_width < top_width - .06 * tall, "the body narrows to the waist", [waist_width / tall, top_width / tall])
	# Rows 269-272: light, no stroke. Rows 273-279: the foot band, 27 px wide.
	_check(_runs(crown, "Block", levels[0] + .26 * tall).is_empty() and _runs(crown, "Outline", levels[0] + .26 * tall).size() == 1,
			"light without a stroke between the body and the foot")
	var foot := _runs(crown, "Block", levels[0] + .12 * tall)
	_check(foot.size() == 1 and foot[0][1] - foot[0][0] > .56 * tall and foot[0][1] - foot[0][0] < .72 * tall,
			"a foot band 0.64 crown heights wide", foot)
	_check(_runs(crown, "Prongs", levels[0] + .40 * tall).is_empty(), "no prong below the body")
	# The light covers each stroke with a margin (rows 280-281 under the foot band).
	for layer: String in ["Prongs", "Block"]:
		for step in 50:
			var y: float = levels[0] + tall * (step + .5) / 50
			var outline := _runs(crown, "Outline", y)
			for run: Array in _runs(crown, layer, y):
				_check(not outline.is_empty() and outline[0][0] < run[0] - .01 and outline[-1][1] > run[1] + .01,
						"light round each stroke", [layer, y, run])
	zone.free()


func _emblem_stands() -> void:
	var zone: Node3D = HILL.instantiate()
	zone.width = 6.0
	root.add_child(zone)
	var crown: Node3D = zone.emblem
	var levels := _levels(crown, "Outline")
	# The deck surface is the zone's local y = 0. Fighters stand at z = 0.
	_check(crown.position.y + levels[0] > -.012 and crown.position.y + levels[0] < .03, "the emblem base is on the deck",
			crown.position.y + levels[0])
	_check(crown.position.z > .12 and crown.position.z < zone.stripe.position.z - .1,
			"the emblem is in front of the fighters and behind the strip", crown.position.z)
	_check(absf(crown.position.x) < .01 and is_zero_approx(crown.rotation.z), "the emblem is upright at the middle of the hill", crown.position)
	# The soft light ends about 0.1 H outside the outline (gYKXwta95RE 3 s: 6 px).
	var glow := _levels(crown, "Light", .04)
	_check(glow[0] < levels[0] - .01 and glow[1] > levels[1] + .01, "the soft light shows outside the outline", [glow, levels])
	_check(glow[0] > levels[0] - .14 * H and glow[1] < levels[1] + .14 * H, "the soft light ends near the outline", [glow, levels])
	var wide := _runs(crown, "Light", (levels[0] + levels[1]) * .5, .04)
	_check(wide.size() == 1 and wide[0][1] - wide[0][0] < levels[1] - levels[0] + .2 * H, "the soft light is narrow", wide)
	# Each reference frame shows the whole crown, foot band included, clear of the
	# strip light (gYKXwta95RE 3 s rows 273-281).
	for piece: MeshInstance3D in crown.get_children():
		_check(piece.material_override.render_priority > zone.stripe.material_override.render_priority
				and piece.material_override.render_priority > zone.halo.material_override.render_priority,
				"the strip light does not cover the emblem", piece.name)
	zone.free()


func _crowns_rise(rate: int) -> void:
	var zone: Node3D = HILL.instantiate()
	root.add_child(zone)
	zone.set_physics_process(false)
	_check(zone.crowns().is_empty(), "no crown before a point")
	var start := Vector3(.4, 2.1, 0)
	zone.spawn_crown(start)
	_check(zone.crowns().size() == 1, "one crown for one point")
	var crown: Node3D = zone.crowns()[0]
	var from := crown.global_position
	_check(absf(from.x - start.x) < .3 and absf(from.y - start.y) < .01, "the crown starts at the head", from)
	# gYKXwta95RE 633 s: 12 px against the 24 px emblem. ui_hud [20]: 19 against 38 px.
	for layer: String in ["Outline", "Prongs", "Block"]:
		var small: MeshInstance3D = crown.get_node(layer)
		var large: MeshInstance3D = zone.emblem.get_node(layer)
		_check(small.material_override.albedo_texture == large.material_override.albedo_texture, "the crown is the glyph of the emblem", layer)
		var ratio: float = (small.mesh as QuadMesh).size.y / (large.mesh as QuadMesh).size.y
		_check(ratio > .42 and ratio < .58, "the crown is half the size of the emblem", ratio)
	var levels := _levels(crown, "Outline")
	_check(levels[1] - levels[0] > .13 * H and levels[1] - levels[0] < .2 * H, "the crown is about 0.17 H high and wide", levels)
	# ui_hud [20]: body f4f538 to fcfb49, prongs and outline paler (fffcab).
	var gold := _shown(crown, "Block")
	var pale := _shown(crown, "Outline")
	var tips := _shown(crown, "Prongs")
	_check(gold.h > .145 and gold.h < .172 and gold.s > .6 and gold.v > .9, "the crown is lemon yellow", gold)
	_check(absf(pale.h - gold.h) < .02 and pale.s < gold.s - .2 and pale.v > .97, "the outline is a paler yellow", pale)
	_check(tips.s < gold.s and tips.s > pale.s and absf(tips.h - gold.h) < .02, "the prongs are between the two", tips)
	for i in roundi(.5 * rate):
		zone._physics_process(1.0 / rate)
	_check(zone.crowns().size() == 1 and crown.global_position.y - from.y > .6
			and crown.global_position.y - from.y < 1.0 and is_equal_approx(crown.global_position.x, from.x),
			"the crown rises 0.35 to 0.6 H in half a second", crown.global_position.y - from.y)
	_check(_shown(crown, "Block").a > .5 and _shown(crown, "Block").a < 1.0, "the crown fades at the end of its rise", _shown(crown, "Block").a)
	# A point each 0.2 s at the pose rate: three or four crowns at once.
	var most := 0
	var tilts := {}
	for i in roundi(2.0 * rate):
		if i % roundi(.2 * rate) == 0:
			zone.spawn_crown(start)
			var tilt: float = zone.crowns()[-1].rotation.z
			_check(absf(tilt) < .36, "a crown tilts 20 degrees at most", tilt)
			tilts[snappedf(tilt, .01)] = true
		zone._physics_process(1.0 / rate)
		most = maxi(most, zone.crowns().size())
	_check(most >= 3 and most <= 4, "three or four crowns at once at the pose rate", most)
	_check(tilts.size() >= 4, "each crown has its own tilt", tilts.keys())
	for i in roundi(.75 * rate):
		zone._physics_process(1.0 / rate)
	_check(zone.crowns().is_empty(), "crowns are gone 0.75 s after the last point", zone.crowns().size())
	zone.free()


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
