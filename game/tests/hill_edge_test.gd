extends SceneTree
## The King of the Hill edge against 4FBm7_KmQbI 1207-1209 s: one colour turn
## takes 52 frames at 60 fps, white for most of it and green for about 11
## frames, the same whoever holds the hill.
##
## The emblem (audit O11): one colour, the colour of the edge at that instant.
## Green at gYKXwta95RE 633 s and n7a2gDxcmUo 1803 s, cyan at gYKXwta95RE 3 s,
## pale blue-white at 4FBm7_KmQbI 1263 s. Its base is on the deck, in front of
## the fighters and behind the strip (1ueveCIqD-Q 43 s). Its glow is small.
##
## The crowns (audit O12): gold, about 0.17 H wide, between the head and 0.3 H
## above the seat marker, three at once at the pose rate (gYKXwta95RE 633 s).

const HILL := preload("res://scenes/modes/hill_zone.tscn")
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
			for i in steps + 1:
				zone._physics_process(1.0 / rate)
				var color: Color = zone.stripe.material_override.albedo_color
				turn.append(color)
				_emblem_follows(zone, color, seat)
				if i == steps:
					break
				white += int(minf(color.r, minf(color.g, color.b)) > .8)
				green += int(color.g > color.r + .1 and color.g > color.b + .1)
			_check(white > steps * .4, "the edge is mostly white", [seat, white, steps])
			_check(green > 0 and green < steps * .25, "the green is short", [seat, green, steps])
			_check(turn[0].is_equal_approx(turn[steps]) or absf(turn[0].g - turn[steps].g) < .02,
					"the turn repeats after 52 frames", [turn[0], turn[steps]])
			turns.append(turn)
			zone.free()
		for turn: Array in turns:
			_check(turn == turns[0], "no seat colours the edge")
		_emblem_stands(rate)
		_crowns_rise(rate)
	print("[HILL_EDGE] %s" % ("FAIL" if failures else "PASS"))
	quit(int(failures > 0))


func _solids(zone: Node3D) -> Array[MeshInstance3D]:
	var solids: Array[MeshInstance3D] = []
	for piece: MeshInstance3D in zone.emblem.get_children():
		if not piece.mesh is QuadMesh:
			solids.append(piece)
	return solids


## Every solid part of the emblem shows the colour of the edge: green with the
## green edge, pale with the white edge. No part keeps a fixed cyan or white.
func _emblem_follows(zone: Node3D, edge: Color, seat: int) -> void:
	var solids := _solids(zone)
	_check(solids.size() >= 6, "the emblem has a palm, a base, knuckles and a thumb", solids.size())
	var palm: Color = solids[0].material_override.albedo_color
	var edge_green := edge.g > edge.r + .1 and edge.g > edge.b + .1
	# The white hold of the turn (fcfbfd), not the tinted ramps beside it.
	var edge_white := minf(edge.r, minf(edge.g, edge.b)) > .95
	for piece in solids:
		var shown: Color = piece.material_override.albedo_color
		if edge_green:
			# Mint edge, mint emblem (1ueveCIqD-Q research frame 0015: 5cfef4).
			_check(shown.g > shown.r + .2 and shown.g >= shown.b, "green or mint emblem on the green edge", [seat, shown])
		if edge.g > edge.r + .3 and edge.g > edge.b + .25:
			# The deepest green of the turn. gYKXwta95RE 633 s core: 34e166.
			# The lighter knuckles keep the same hue with less depth.
			var depth := 1.0 if piece == solids[0] else .65
			_check(shown.g > shown.r + .45 * depth and shown.g > shown.b + .3 * depth,
					"deep green emblem on the deep green edge", [seat, shown])
		if edge_white:
			_check(minf(shown.r, minf(shown.g, shown.b)) > .75 and shown.b >= shown.r,
					"pale blue-white emblem on the white edge", [seat, shown])
		_check(absf(shown.h - palm.h) < .03 or shown.s < .08 or palm.s < .08, "one hue for the whole emblem", [seat, shown, palm])
		_check(shown.v >= palm.v - .01, "knuckles are not darker than the palm", [seat, shown, palm])


func _emblem_stands(rate: int) -> void:
	var zone: Node3D = HILL.instantiate()
	zone.width = 6.0
	root.add_child(zone)
	var low := INF
	var high := -INF
	var left := INF
	var right := -INF
	var near := -INF
	var far := INF
	for piece in _solids(zone):
		var box: AABB = zone.emblem.transform * (piece.transform * piece.mesh.get_aabb())
		low = minf(low, box.position.y)
		high = maxf(high, box.end.y)
		left = minf(left, box.position.x)
		right = maxf(right, box.end.x)
		far = minf(far, box.position.z)
		near = maxf(near, box.end.z)
	# The deck surface is the zone's local y = 0. Fighters stand at z = 0.
	_check(low >= -.001 and low < .03, "the emblem base is on the deck", low)
	_check(high - low > .45 and high - low < .68 and right - left > .45 and right - left < .68,
			"the emblem is 0.27 to 0.40 H wide and tall", [right - left, high - low])
	_check(far > .12 and near < zone.stripe.position.z, "the emblem is in front of the fighters and behind the strip", [far, near])
	_check(absf((left + right) * .5) < .01, "the emblem is at the middle of the hill", [left, right])
	for piece: MeshInstance3D in zone.emblem.get_children():
		if piece.mesh is QuadMesh:
			var glow: Vector2 = (piece.mesh as QuadMesh).size
			# 0.1 H (0.17 m) of glow outside the silhouette, with tolerance.
			_check(glow.x <= right - left + .4 and glow.y <= high - low + .4, "the glow ends near the emblem edge", glow)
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
	for piece: MeshInstance3D in crown.get_children():
		if not piece.mesh is QuadMesh:
			var gold: Color = piece.material_override.albedo_color
			_check(gold.r > .9 and gold.g > .7 and gold.b < .4, "the crown is gold", gold)
			var size := piece.transform * piece.mesh.get_aabb()
			_check(size.size.x < .32, "the crown is about 0.17 H wide", size.size.x)
	for i in roundi(.5 * rate):
		zone._physics_process(1.0 / rate)
	_check(zone.crowns().size() == 1 and crown.global_position.y - from.y > .6
			and crown.global_position.y - from.y < 1.0 and is_equal_approx(crown.global_position.x, from.x),
			"the crown rises 0.35 to 0.6 H in half a second", crown.global_position.y - from.y)
	# A point each 0.2 s at the pose rate: three or four crowns at once.
	var most := 0
	for i in roundi(2.0 * rate):
		if i % roundi(.2 * rate) == 0:
			zone.spawn_crown(start)
		zone._physics_process(1.0 / rate)
		most = maxi(most, zone.crowns().size())
	_check(most >= 3 and most <= 4, "three or four crowns at once at the pose rate", most)
	for i in roundi(.75 * rate):
		zone._physics_process(1.0 / rate)
	_check(zone.crowns().is_empty(), "crowns are gone 0.75 s after the last point", zone.crowns().size())
	zone.free()
