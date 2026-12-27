extends SceneTree
## Solo-arena bounds/collision sweep. Run with --fixed-fps 60 or 120 (the
## physics rate follows it). Env narrows a run:
##   PROBE_STAGES=a,b  PROBE_PARTS=xform,visual,spawn,pit,decks,walk,slam,power,drop,knock,flow
##   PROBE_SPOTS=0,1,2,3,4  PROBE_SPEEDS=10,20,35,50  PROBE_ROWS=0,1,..8 (flow)
## Deterministic: no random inputs.

const ARENA := preload("res://scenes/challenges/solo_arena.tscn")
const SOLO := preload("res://scenes/challenges/solo_challenges.tscn")
const MATCH := preload("res://scenes/matches/glade_match.tscn")
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const STAGES := ["glade", "staring_forest", "village", "whale_restaurant",
		"lion_temple", "ninja_hideout", "city_park"]
const SPEEDS := [10.0, 20.0, 35.0, 50.0]
const CORE := [&"Pelvis", &"Torso", &"Head"]

var rate := 60
var arena
var stage: Node3D
var floor_scan := {} # x index -> y
var tally := {}
var trials := 0
var sid := ""


func _initialize() -> void:
	_run.call_deferred()


func _wants(part: String) -> bool:
	var env := OS.get_environment("PROBE_PARTS")
	return env == "" or part in env.split(",")


func _list(name: String, fallback: Array) -> Array:
	var env := OS.get_environment(name)
	return fallback if env == "" else Array(env.split(",")).map(func(v): return v.to_float())


## Stages with is_out_of_bounds compare raw world offsets. The others run the
## StageContacts KO, which compares stage-local (scaled) coordinates.
func _oob(p: Vector3) -> bool:
	if stage.has_method("is_out_of_bounds"):
		return stage.is_out_of_bounds(p)
	var local := stage.to_local(p)
	return local.y < stage.kill_y or absf(local.x) > stage.kill_x


func _half() -> float:
	return stage.kill_x * (1.0 if stage.has_method("is_out_of_bounds") else stage.scale.x)


func _kill_line() -> float:
	return stage.global_position.y + stage.kill_y * (1.0 if stage.has_method("is_out_of_bounds") else stage.scale.y)


func _ticks(seconds: float) -> void:
	for i in ceili(rate * seconds):
		await physics_frame


func _space() -> PhysicsDirectSpaceState3D:
	return root.world_3d.direct_space_state


func _ray(a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, Fighter.WORLD)
	q.hit_back_faces = false
	return _space().intersect_ray(q)


func _floor_at(x: float, from_y := 5.0) -> float:
	var hit := _ray(Vector3(x, from_y, 0), Vector3(x, -20, 0))
	return hit.position.y if not hit.is_empty() else -INF


func _inside(p: Vector3) -> String:
	var q := PhysicsPointQueryParameters3D.new()
	q.position = p
	q.collision_mask = Fighter.WORLD
	for hit in _space().intersect_point(q, 4):
		if hit.collider is StaticBody3D:
			return str(hit.collider.name)
	return ""


func _v(p: Vector3) -> String:
	return "(%.2f,%.2f)" % [p.x, p.y]


func _defect(kind: String, detail: String) -> void:
	tally[kind] = tally.get(kind, 0) + 1
	print("[D] %s %dHz %s %s" % [sid, rate, kind, detail])


func _load(id: String) -> void:
	sid = id
	arena = ARENA.instantiate()
	root.add_child(arena)
	arena.setup(id)
	stage = arena.stage
	await _ticks(.1)


func _unload() -> void:
	arena.free()
	await physics_frame
	await physics_frame


func _place(x: float, y: float, facing := 1) -> Fighter:
	while not arena.fighters.is_empty():
		arena.fighters.pop_back().free()
		arena._stances.pop_back()
	arena.player = arena._spawn(arena.outfits[0], Vector3(x, y, 0), facing)
	return arena.player


## Drive one trial and watch every link for surface crossings.
func _watch(f: Fighter, seconds: float, label: String, drive: Callable = Callable(),
		early := true) -> Dictionary:
	trials += 1
	var prev := {}
	for key in f.bodies:
		prev[key] = f.bodies[key].global_position
	var start: Vector3 = f.pelvis.global_position
	var crossed := {}
	var rescued := false
	var still := 0
	var low := start.y
	var max_x := start.x
	var min_x := start.x
	var ko_at = null
	for i in ceili(rate * seconds):
		if drive.is_valid():
			drive.call(i)
		await physics_frame
		for key in f.bodies:
			var now: Vector3 = f.bodies[key].global_position
			var was: Vector3 = prev[key]
			prev[key] = now
			if now.distance_to(was) > 2.5:
				rescued = true
				continue
			if ko_at == null:
				var hit := _ray(was, now)
				if not hit.is_empty() and hit.collider is StaticBody3D and not crossed.has(key):
					crossed[key] = [str(hit.collider.name), was, now]
		var p: Vector3 = f.pelvis.global_position
		if ko_at == null:
			low = minf(low, p.y)
			max_x = maxf(max_x, p.x)
			min_x = minf(min_x, p.x)
		if f.health <= 0:
			ko_at = p
			break
		still = still + 1 if f.pelvis.linear_velocity.length() < .25 else 0
		if early and i > rate and still > rate / 2:
			break
	var end: Vector3 = f.pelvis.global_position
	var where := "%s start=%s end=%s" % [label, _v(start), _v(end)]
	if rescued:
		_defect("RESCUE_TELEPORT", where + " low=%.2f" % low)
	for key in crossed:
		var c: Array = crossed[key]
		var buried := _inside(f.bodies[key].global_position) != ""
		var kind := "CROSS_CORE" if key in CORE else "CROSS_LIMB"
		if kind == "CROSS_CORE" or buried:
			_defect(kind, where + " part=%s body=%s %s->%s buried_at_end=%s" % [key, c[0], _v(c[1]), _v(c[2]), buried])
		else:
			tally["limb_cross_recovered"] = tally.get("limb_cross_recovered", 0) + 1
	if ko_at != null:
		tally["ko"] = tally.get("ko", 0) + 1
		var under := _floor_at(ko_at.x)
		# Died while standing over a floor: inside the walkable picture.
		if under > -INF and ko_at.y > under:
			tally["ko_over_floor"] = tally.get("ko_over_floor", 0) + 1
			print("[KO-OVER-FLOOR] %s %dHz %s ko_at=%s floor_y=%.2f" % [sid, rate, label + " start=" + _v(start), _v(ko_at), under])
		elif not _oob(ko_at):
			_defect("KO_INSIDE_BOUNDS", where + " ko_at=%s" % _v(ko_at))
	else:
		for key in CORE:
			var part: Vector3 = f.bodies[key].global_position
			var body := _inside(part)
			if body != "":
				_defect("STUCK_INSIDE", where + " part=%s body=%s at=%s" % [key, body, _v(part)])
				break
		# Below the lowest ground of this column means under the world floor.
		var ground := _floor_at(end.x, end.y)
		if ground == -INF and _floor_at(end.x) > end.y + .2:
			_defect("BELOW_FLOOR", where + " floor_above=%.2f" % _floor_at(end.x))
		if _oob(end) or end.y < arena.fall_line:
			_defect("OUT_NOT_KO", where + " health=%d" % f.health)
	return {end = end, ko = ko_at != null, crossed = crossed, low = low, min_x = min_x, max_x = max_x}


# ---------------------------------------------------------------- transforms

func _collect(level: Node3D) -> Dictionary:
	var out := {}
	for node in level.find_children("*", "CollisionObject3D", true, false):
		var key := str(level.get_path_to(node))
		if "@" in key:
			key = "%s#%d" % [node.get_class(), node.get_index()]
		var area := node is Area3D
		var rid: RID = node.get_rid()
		var xf: Transform3D = PhysicsServer3D.area_get_transform(rid) if area else PhysicsServer3D.body_get_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM)
		var count := PhysicsServer3D.area_get_shape_count(rid) if area else PhysicsServer3D.body_get_shape_count(rid)
		var shapes := []
		for i in count:
			var local: Transform3D = PhysicsServer3D.area_get_shape_transform(rid, i) if area else PhysicsServer3D.body_get_shape_transform(rid, i)
			var shape: RID = PhysicsServer3D.area_get_shape(rid, i) if area else PhysicsServer3D.body_get_shape(rid, i)
			shapes.append([xf * local, PhysicsServer3D.shape_get_data(shape)])
		out[key] = shapes
	for mark in level.find_children("Spawn*", "Marker3D", true, false):
		out["marker:" + mark.name] = [[mark.global_transform, null]]
	return out


func _transforms(id: String) -> void:
	await _load(id)
	await _ticks(.2)
	var solo := _collect(stage)
	var solo_spawn: Vector3 = arena.player.pelvis.global_position
	await _unload()
	var game = MATCH.instantiate()
	game.select_stage(load("res://scenes/stages/%s.tscn" % id))
	root.add_child(game)
	game.set_physics_process(false)
	await _ticks(.3)
	var multi := _collect(game.stage)
	var diffs := 0
	var shapes := 0
	for key in multi:
		if not solo.has(key):
			print("[XF] %s only-multi %s" % [id, key])
			diffs += 1
			continue
		if solo[key].size() != multi[key].size():
			print("[XF] %s %s shape count solo=%d multi=%d" % [id, key, solo[key].size(), multi[key].size()])
			diffs += 1
		for i in mini(solo[key].size(), multi[key].size()):
			shapes += 1
			var a: Transform3D = solo[key][i][0]
			var b: Transform3D = multi[key][i][0]
			var data: bool = solo[key][i][1] != multi[key][i][1]
			if a.origin.distance_to(b.origin) > .002 or a.basis.get_scale().distance_to(b.basis.get_scale()) > .002 or data:
				diffs += 1
				if diffs <= 12:
					print("[XF] %s %s[%d] solo=%s scale=%.4f multi=%s scale=%.4f data_differs=%s" % [id, key, i, a.origin, a.basis.get_scale().x, b.origin, b.basis.get_scale().x, data])
	for key in solo:
		if not multi.has(key):
			print("[XF] %s only-solo %s" % [id, key])
			diffs += 1
	var points := []
	for i in 2:
		points.append(_v(game.fighters[i].pelvis.global_position))
	print("[XF] %s %dHz compared=%d diffs=%d solo_P1_pelvis=%s multi_pelvis=%s" % [id, rate, shapes, diffs, _v(solo_spawn), points])
	game.free()
	await physics_frame
	await physics_frame


## Jolt's copy of every static shape must equal the node transform the meshes
## share, and the drawn surface must sit on the collision top.
func _visual() -> void:
	var checked := 0
	var bad := 0
	for shape: CollisionShape3D in stage.find_children("*", "CollisionShape3D", true, false):
		var body := shape.get_parent() as StaticBody3D
		if not body or not shape.shape:
			continue
		var rid := body.get_rid()
		var xf: Transform3D = PhysicsServer3D.body_get_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM)
		for i in PhysicsServer3D.body_get_shape_count(rid):
			if PhysicsServer3D.body_get_shape(rid, i) != shape.shape.get_rid():
				continue
			var got: Transform3D = xf * PhysicsServer3D.body_get_shape_transform(rid, i)
			checked += 1
			if got.origin.distance_to(shape.global_position) > .005 or got.basis.get_scale().distance_to(shape.global_basis.get_scale()) > .005:
				bad += 1
				print("[VIS] %s %s/%s server=%s node=%s" % [sid, body.name, shape.name, got, shape.global_transform])
	var meshes := []
	for mesh: MeshInstance3D in stage.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh and not stage.get_node("Camera3D").is_ancestor_of(mesh):
			var tri := mesh.mesh.generate_triangle_mesh()
			if tri:
				meshes.append([mesh, tri])
	var errors := {}
	var worst := {}
	for i in range(-80, 81):
		var x := i * .25
		for mask in [Fighter.WORLD, Fighter.PLATFORM]:
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, 8, 0), Vector3(x, -10, 0), mask)
			var hit := _space().intersect_ray(q)
			if hit.is_empty() or hit.normal.y < .55:
				continue
			var top: Vector3 = hit.position
			var best := INF
			var owner_name := ""
			for pair in meshes:
				var inv: Transform3D = pair[0].global_transform.affine_inverse()
				# Nearest drawn surface above or below the collision top.
				for dir in [Vector3.DOWN, Vector3.UP]:
					var from: Vector3 = top - dir * .001
					var h: Dictionary = pair[1].intersect_ray(inv * from, (inv.basis * dir).normalized())
					if not h.is_empty():
						var d: float = (pair[0].global_transform * h.position).distance_to(top)
						if d < best:
							best = d
							owner_name = pair[0].name
			var label := str(hit.collider.name)
			if not errors.has(label):
				errors[label] = []
				worst[label] = [0.0, 0.0, ""]
			var err := minf(best, 9.0)
			errors[label].append(err)
			if err > worst[label][0]:
				worst[label] = [err, x, owner_name]
	print("[VIS] %s shapes_server_vs_node=%d mismatched=%d visual_meshes=%d" % [sid, checked, bad, meshes.size()])
	for label in errors:
		var list: Array = errors[label]
		list.sort()
		print("[VIS] %s surface=%s samples=%d median_gap=%.3f p90=%.3f max=%.2f at_x=%.2f over_0.25=%d" % [sid, label, list.size(), list[list.size() / 2], list[list.size() * 9 / 10], worst[label][0], worst[label][1], list.filter(func(e): return e > .25).size()])


# ---------------------------------------------------------------- stage tests

func _spawn_check() -> void:
	var p: Fighter = arena.player
	var at: Vector3 = p.position
	await _ticks(2.0)
	_report_stand("player_spawn", p, at)
	for pass_name in ["enemy_spawn", "enemy_spawn_alt"]:
		if pass_name == "enemy_spawn_alt":
			var mark: Vector3 = stage.get_node("SpawnP2").global_position
			_place(mark.x, mark.y)
			await _ticks(.5)
		arena.replace_enemy()
		var e: Fighter = arena.fighters[1]
		var from: Vector3 = e.pelvis.global_position
		await _ticks(2.0)
		_report_stand(pass_name, e, from)


func _report_stand(label: String, f: Fighter, from: Vector3) -> void:
	var p: Vector3 = f.pelvis.global_position
	var local := stage.to_local(p)
	print("[SPAWN] %s %dHz %s from=%s end=%s ground_y=%.2f grounded=%s health=%d" % [sid, rate, label, _v(from), _v(p), f._ground_y, f.grounded, f.health])
	if f.health <= 0 or not f.grounded or p.y - f._ground_y > 1.6 or p.y - f._ground_y < .2 or local.y < stage.kill_y:
		_defect("BAD_SPAWN", "%s from=%s end=%s grounded=%s health=%d" % [label, _v(from), _v(p), f.grounded, f.health])


func _scan() -> Array:
	floor_scan.clear()
	var xs := []
	var line := []
	for i in range(-120, 121):
		var x := i * .25
		var y := _floor_at(x)
		if y > -INF:
			floor_scan[i] = y
			xs.append(x)
			if i % 4 == 0:
				line.append("%.0f:%.2f" % [x, y])
	var lowest := INF
	for i in floor_scan:
		lowest = minf(lowest, floor_scan[i])
	print("[SCAN] %s scale=%.2f floor x=[%.2f,%.2f] lowest_floor=%.2f kill_half_width=%.2f kill_y=%.2f fall_line=%.2f %s" % [sid, stage.scale.x, xs.front(), xs.back(), lowest, _half(), _kill_line(), arena.fall_line, " ".join(line)])
	var gaps := []
	for i in range(int(xs.front() * 4), int(xs.back() * 4)):
		if not floor_scan.has(i):
			gaps.append(i * .25)
	if not gaps.is_empty():
		print("[SCAN] %s floor gaps at %s" % [sid, gaps])
	return xs


func _positions(xs: Array) -> Array:
	var half := _half()
	var usable := xs.filter(func(x): return absf(x) < half - .8 and _floor_at(x) < 3.5)
	var out := []
	for t in [0.04, .25, .5, .75, .96]:
		var x: float = usable[roundi(t * (usable.size() - 1))]
		out.append(Vector3(x, _floor_at(x) + .03, 0))
	return out


func _walk(spots: Array) -> void:
	for at: Vector3 in spots:
		for dir in [-1, 1]:
			for run in [false, true]:
				for jumping in [false, true]:
					var f := _place(at.x, at.y, dir)
					await _ticks(.5)
					var drive := func(i: int) -> void:
						f.set_move(dir, run)
						if jumping and i % roundi(rate * .9) == 0:
							f.press(&"jump", Vector2(dir, 1))
						if jumping and i % roundi(rate * .9) == roundi(rate * .3):
							f.press(&"jump", Vector2(dir, 1))
					await _watch(f, 8.0, "%s%s dir=%d from_x=%.2f" % ["sprint" if run else "walk", "+jumps" if jumping else "", dir, at.x], drive)


func _slam(spots: Array) -> void:
	for at: Vector3 in spots:
		for dir in [-1, 0, 1]:
			# Ground slam, then the air version (dive) from a double jump.
			for air in [false, true]:
				var f := _place(at.x, at.y, dir if dir else 1)
				await _ticks(.5)
				var drive := func(i: int) -> void:
					f.set_move(dir, true)
					if air and i == 0:
						f.press(&"jump", Vector2(dir, 1))
					if air and i == roundi(rate * .3):
						f.press(&"jump", Vector2(dir, 1))
					if i == (roundi(rate * .6) if air else 2):
						f.chi = 8
						f.press(&"punch" if air else &"slam", Vector2(dir * .5, -1))
				await _watch(f, 4.0, "%s dir=%d from_x=%.2f" % ["air_dive" if air else "slam", dir, at.x], drive)


## Firefly (both launch heights) and air-dive kick at floors and walls.
func _power(spots: Array) -> void:
	for at: Vector3 in spots:
		for d in 8:
			var aim := Vector2.from_angle(d * PI / 4)
			for air in [false, true]:
				var f := _place(at.x, at.y, -1 if aim.x < -.1 else 1)
				await _ticks(.5)
				var drive := func(i: int) -> void:
					if air and i == 0:
						f.press(&"jump", Vector2(0, 1))
					if air and i == roundi(rate * .3):
						f.press(&"jump", Vector2(0, 1))
					if i == (roundi(rate * .55) if air else 2):
						f.chi = 8
						f.press(&"firefly", aim)
				await _watch(f, 4.0, "firefly%s aim=%ddeg x=%.2f" % ["_air" if air else "", d * 45, at.x], drive)
		for side in [-1, 0, 1]:
			var f := _place(at.x, at.y, side if side else 1)
			await _ticks(.5)
			var drive := func(i: int) -> void:
				f.set_move(side, true)
				if i == 0 or i == roundi(rate * .3):
					f.press(&"jump", Vector2(side, 1))
				if i == roundi(rate * .55):
					f.press(&"kick", Vector2(side * .5, -1))
			await _watch(f, 4.0, "dive_kick dir=%d x=%.2f" % [side, at.x], drive)


# High drops test tunnelling without any controller help.
func _drop(spots: Array) -> void:
	for at: Vector3 in spots:
		for speed: float in _list("PROBE_SPEEDS", SPEEDS):
			var f := _place(at.x, at.y + 6.0)
			await physics_frame
			for part: RigidBody3D in f.bodies.values():
				part.linear_velocity = Vector3(0, -speed, 0)
			await _watch(f, 3.0, "drop_from=+6m v=(0,-%.0f) x=%.2f" % [speed, at.x])


func _knock(spots: Array) -> void:
	for at: Vector3 in spots:
		for speed: float in _list("PROBE_SPEEDS", SPEEDS):
			for d in 8:
				for kind in ["hit", "throw"]:
					if kind == "throw" and speed > 20.0:
						continue
					var f := _place(at.x, at.y)
					await _ticks(.5)
					var v := Vector3(cos(d * PI / 4), sin(d * PI / 4), 0) * speed
					if absf(v.x) < .001:
						v.x = 0
					if absf(v.y) < .001:
						v.y = 0
					if kind == "hit":
						f.receive_hit(f, 1, v, false)
						for part: RigidBody3D in f.bodies.values():
							part.linear_velocity = v
					else:
						f._take_throw(f, v)
					await _watch(f, 5.0, "%s v=%.0fm/s@%ddeg x=%.2f" % [kind, speed, d * 45, at.x])


func _decks() -> void:
	for deck in stage.find_children("*", "StaticBody3D", false, false):
		if not deck.is_in_group(&"one_way_platform"):
			continue
		var faces: PackedVector3Array
		var shape: CollisionShape3D = deck.get_child(0)
		faces = shape.shape.get_faces()
		var lo := INF
		var hi := -INF
		for point in faces:
			var g := shape.to_global(point)
			lo = minf(lo, g.x)
			hi = maxf(hi, g.x)
		var x := (lo + hi) * .5
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, 30, 0), Vector3(x, -10, 0), Fighter.PLATFORM)
		q.hit_from_inside = false
		var top := -INF
		for attempt in 6:
			var hit := _space().intersect_ray(q)
			if hit.is_empty():
				break
			if hit.collider == deck:
				top = hit.position.y
				break
			var ex := q.exclude
			ex.append(hit.rid)
			q.exclude = ex
		if top == -INF:
			print("[DECK] %s %s not found by ray" % [sid, deck.name])
			continue
		var f := _place(x, top + .05)
		var result: Dictionary = await _watch(f, 2.0, "stand_on_deck %s" % deck.name, Callable(), false)
		print("[DECK] %s %dHz %s x=[%.2f,%.2f] top=%.2f stood=%s end=%s" % [sid, rate, deck.name, lo, hi, top, result.end.y > top + .3 and f.grounded, _v(result.end)])
		f = _place(x, top + 2.5)
		await physics_frame
		for part: RigidBody3D in f.bodies.values():
			part.linear_velocity = Vector3(0, -20, 0)
		result = await _watch(f, 3.0, "drop20_on_deck %s" % deck.name)
		print("[DECK] %s %dHz %s drop20 end=%s above=%s" % [sid, rate, deck.name, _v(result.end), result.end.y > top - .05])
		for edge in [[lo + .1, -1], [hi - .1, 1]]:
			var ray := PhysicsRayQueryParameters3D.create(Vector3(edge[0], top + 2, 0), Vector3(edge[0], -10, 0), Fighter.PLATFORM)
			var at := _space().intersect_ray(ray)
			var y: float = at.position.y if not at.is_empty() else top
			for speed in [0.0, 35.0]:
				f = _place(edge[0], y + (.05 if speed == 0 else 2.5), edge[1])
				await physics_frame
				for part: RigidBody3D in f.bodies.values():
					part.linear_velocity = Vector3(0, -speed, 0)
				var dir: int = edge[1]
				var walk := func(i: int) -> void:
					if speed == 0 and i > roundi(rate * .5):
						f.set_move(dir, false)
				await _watch(f, 4.0, "edge %s x=%.2f drop=%.0f" % [deck.name, edge[0], speed], walk)
		# Jump up through the deck from whatever is below, then down-jump off it.
		if _floor_at(x, top - .1) > -INF:
			f = _place(x, _floor_at(x, top - .1) + .03)
			await _ticks(.5)
			var up := func(i: int) -> void:
				if i == 0 or i == roundi(rate * .3):
					f.press(&"jump", Vector2(0, 1))
			result = await _watch(f, 3.0, "jump_up_through %s" % deck.name, up, false)
			print("[DECK] %s %dHz %s jump_up end=%s on_top=%s" % [sid, rate, deck.name, _v(result.end), result.end.y > top + .3])
		f = _place(x, top + .05)
		await _ticks(.5)
		var down := func(i: int) -> void:
			if i == 0:
				f.press(&"jump", Vector2(0, -1))
		result = await _watch(f, 3.0, "drop_through %s" % deck.name, down, false)
		print("[DECK] %s %dHz %s drop_through end=%s left_deck=%s" % [sid, rate, deck.name, _v(result.end), result.end.y < top + .2])


func _pits(xs: Array) -> void:
	var half := _half()
	var bottom := _kill_line()
	print("[PIT] %s floor_reaches_past_kill_x left=%s right=%s water=%s" % [sid, xs.front() < -half, xs.back() > half, stage.has_node("WaterHazard")])
	for spot in [Vector3(0, -500, 0), Vector3(half + 3, 1, 0), Vector3(-half - 3, 1, 0), Vector3(0, bottom - 1, 0),
			Vector3(half - 1, bottom - 1, 0), Vector3(-half + 1, bottom - 1, 0)]:
		var f := _place(0, _floor_at(0) + .03)
		await _ticks(.5)
		_fling(f, spot)
		await _ticks(.5)
		print("[PIT] %s %dHz teleport_to=%s health=%d end=%s" % [sid, rate, _v(spot), f.health, _v(f.pelvis.global_position)])
	# Each open side: step past the last floor sample and wait for the KO.
	for side in [-1, 1]:
		var edge: float = xs.back() if side > 0 else xs.front()
		var f := _place(edge - side * .5, _floor_at(edge - side * .5) + .03, side)
		await _ticks(.5)
		var t := 0.0
		while f.health > 0 and t < 8.0:
			f.set_move(side, true)
			await physics_frame
			t += 1.0 / rate
		print("[PIT] %s %dHz run_off_side=%d edge_x=%.2f health=%d seconds=%.2f end=%s" % [sid, rate, side, edge, f.health, t, _v(f.pelvis.global_position)])
	if stage.has_node("WaterHazard"):
		for x in [-half + 1.0, half - 1.0]:
			var f := _place(x, 2.0)
			await _ticks(3.0)
			print("[PIT] %s %dHz water_drop x=%.2f health=%d end=%s water_y=%.2f" % [sid, rate, x, f.health, _v(f.pelvis.global_position), stage._water_y()])


# ---------------------------------------------------------------- real flow

func _fling(f: Fighter, to: Vector3) -> void:
	var shift: Vector3 = to - f.pelvis.global_position
	for part: RigidBody3D in f.bodies.values():
		part.global_position += shift
		part.linear_velocity = Vector3.ZERO


func _flow() -> void:
	sid = "flow"
	var solo = SOLO.instantiate()
	var save_dir := OS.get_temp_dir().path_join("plastic-dojo-bounds-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(save_dir)
	solo.save_path = save_dir.path_join("progress.cfg")
	root.add_child(solo)
	for row_f: float in _list("PROBE_ROWS", [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0]):
		var row := int(row_f)
		if row == 0:
			await _tutorial_flow(solo)
			continue
		for victim in ["player", "enemy"]:
			for where in ["below", "left", "right", "run_left", "run_right"]:
				solo.start_challenge(row)
				await _ticks(1.0)
				var arena_now = solo.arena
				if victim == "enemy" and arena_now.fighters.size() < 2:
					continue
				stage = arena_now.stage
				var f: Fighter = arena_now.fighters[1] if victim == "enemy" else arena_now.player
				if where.begins_with("run"):
					var side := -1.0 if where == "run_left" else 1.0
					var t := 0.0
					while t < 10.0 and is_instance_valid(f) and f.health > 0:
						f.set_move(side, true)
						if victim == "player":
							for part: RigidBody3D in f.bodies.values():
								part.linear_velocity.x = side * 7.0
						await physics_frame
						t += 1.0 / rate
				else:
					_fling(f, {below = Vector3(0, arena_now.fall_line - 2, 0), left = Vector3(-40, 2, 0), right = Vector3(40, 2, 0)}[where])
					await _ticks(.5)
				var mid := "active=%s health=%d defeats=%d" % [solo.active, f.health if is_instance_valid(f) else -1, solo.defeats]
				await _ticks(3.0)
				var p: Fighter = arena_now.player
				var extra := "results=%s player_health=%d player_at=%s grounded=%s" % [arena_now.hud.results, p.health, _v(p.pelvis.global_position), p.grounded]
				if victim == "enemy":
					var e: Fighter = arena_now.fighters[1]
					extra += " enemy_health=%d enemy_at=%s" % [e.health, _v(e.pelvis.global_position)]
				print("[FLOW] %dHz row=%d %s %s %s after_0.5s[%s] after_3.5s[%s]" % [rate, row, solo.STAGES[row], victim, where, mid, extra])
	solo.free()
	await physics_frame


func _tutorial_flow(solo) -> void:
	for victim in ["player", "bao"]:
		for where in ["below", "left", "right"]:
			solo.start_challenge(0)
			await _ticks(.5)
			var lesson = solo.tutorial
			lesson._resume()
			await _ticks(.5)
			var f: Fighter = lesson.player if victim == "player" else lesson.bao
			stage = lesson.arena.stage
			_fling(f, {below = Vector3(0, -30, 0), left = Vector3(-40, 2, 0), right = Vector3(40, 2, 0)}[where])
			await _ticks(5.0)
			print("[FLOW] %dHz row=0 glade %s %s health=%d at=%s step=%d frozen=%s results=%s" % [rate, victim, where, f.health, _v(f.pelvis.global_position), lesson.step, lesson.arena.frozen, lesson.arena.hud.results])


func _run() -> void:
	await process_frame
	await process_frame
	rate = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = rate
	await physics_frame
	await physics_frame
	print("[PROBE] rate=%d H=%.4f" % [rate, Fighter.H])
	var picked := OS.get_environment("PROBE_STAGES")
	for id in (STAGES if picked == "" else Array(picked.split(","))):
		if id == "none":
			continue
		tally = {}
		trials = 0
		if _wants("xform"):
			await _transforms(id)
		await _load(id)
		if _wants("spawn"):
			await _spawn_check()
		var xs := _scan()
		var spots := _positions(xs)
		print("[SPOTS] %s %s" % [id, spots.map(func(p): return _v(p))])
		var picked_spots := _list("PROBE_SPOTS", [0.0, 1.0, 2.0, 3.0, 4.0]).map(func(i): return spots[int(i)])
		for part in ["visual", "pit", "decks", "walk", "slam", "power", "drop", "knock"]:
			if not _wants(part):
				continue
			var began := Time.get_ticks_msec()
			match part:
				"visual": _visual()
				"pit": await _pits(xs)
				"decks": await _decks()
				"walk": await _walk(picked_spots)
				"slam": await _slam(picked_spots)
				"power": await _power(picked_spots)
				"drop": await _drop(picked_spots)
				"knock": await _knock(picked_spots)
			print("[PART] %s %s done trials=%d wall=%.1fs" % [id, part, trials, (Time.get_ticks_msec() - began) / 1000.0])
		print("[SUMMARY] %s %dHz trials=%d %s" % [id, rate, trials, tally])
		await _unload()
	if _wants("flow"):
		await _flow()
	print("[PROBE] done rate=%d" % rate)
	quit()
