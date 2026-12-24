extends SceneTree
## Loose prop free fall, fast arrivals on thick and one-sided floors, crate
## contents and crate fracture. Runs at 60 and 120 Hz.
const Prop := preload("res://scripts/props/weapon_prop.gd")
const SCENES := {
	&"clay_pot": preload("res://scenes/props/clay_pot.tscn"),
	&"crate": preload("res://scenes/props/crate.tscn"),
	&"fish": preload("res://scenes/props/fish.tscn"),
	&"staff": preload("res://scenes/props/staff.tscn"),
	&"shuriken": preload("res://scenes/props/shuriken.tscn"),
	&"noodles": preload("res://scenes/props/noodles.tscn"),
}
const Nunchaku := preload("res://scenes/props/nunchaku.tscn")
const BREAKABLE: Array[StringName] = [&"clay_pot", &"crate"]
const WORLD := 1
const PLATFORM := 2
var hz: int
var step: int
var checks := 0
var failures := 0
var _keep: Array[Node] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, value = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[PFP] [FAIL] ", hz, " Hz ", label, " ", value)


func _wait(frames: int) -> void:
	for i in frames * step:
		await physics_frame


func _block(at: Vector3, size: Vector3, layer := WORLD) -> StaticBody3D:
	var block := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	block.add_child(shape)
	block.position = at
	block.collision_layer = layer
	block.collision_mask = 0
	root.add_child(block)
	return block


## A stage deck: top face at y = 0, same winding as the authored stages.
func _deck() -> StaticBody3D:
	var deck := StaticBody3D.new()
	deck.collision_layer = PLATFORM
	deck.collision_mask = 0
	var a := Vector3(-30, 0, -2)
	var b := Vector3(30, 0, -2)
	var across := Vector3(0, 0, 4)
	var top := ConcavePolygonShape3D.new()
	top.set_faces(PackedVector3Array([a, b, b + across, a + across, a, b + across]))
	top.backface_collision = false
	var shape := CollisionShape3D.new()
	shape.shape = top
	deck.add_child(shape)
	root.add_child(deck)
	return deck


## Surface at y = 0 either way.
func _surface(one_sided: bool) -> void:
	if one_sided:
		_deck()
	else:
		_block(Vector3.DOWN * .5, Vector3(60, 1, 4))


func _prop(kind: StringName, at: Vector3, angle := 0.0) -> Prop:
	var p := SCENES[kind].instantiate() as Prop
	p.position = at
	p.rotation.z = angle
	root.add_child(p)
	return p


func _clear() -> void:
	for node in root.get_children():
		if not _keep.has(node):
			node.free()
	await physics_frame


## Half height of the hull in the fighting plane at this roll.
func _half_height(kind: StringName, angle: float) -> float:
	var c := absf(cos(angle))
	var s := absf(sin(angle))
	match kind:
		&"clay_pot":
			return .2176 * s + .20875 * c
		&"crate":
			return .35 * (s + c)
		&"fish":
			return (.44 - .14) * s + .14
		&"staff":
			return (1.36 - .042) * s + .042
		&"shuriken":
			return .157
		_:
			return .1575 * s + .15 * c


func _free_fall(kind: StringName) -> void:
	await physics_frame
	var p := _prop(kind, Vector3.ZERO)
	var g: float = Prop.GRAVITY.get(kind, 20.0)
	var damp := .1 if kind == &"noodles" else 0.0
	var dt := 1.0 / hz
	var ticks := hz / 2
	var last := 0.0
	var first := 0.0
	var mean := 0.0
	var st := 0.0
	var sv := 0.0
	var stt := 0.0
	var stv := 0.0
	for i in ticks:
		await physics_frame
		var down := -p.linear_velocity.y
		var t := (i + 1) * dt
		if i == 0:
			first = down
		last = down
		mean += down / ticks
		st += t
		sv += down
		stt += t * t
		stv += t * down
	var slope := (ticks * stv - st * sv) / (ticks * stt - st * st)
	var fitted := slope + damp * mean
	var fallen := -p.global_position.y
	var time := ticks * dt
	var ideal := .5 * g * time * time
	if damp > 0:
		ideal = g / damp * (time - (1.0 - exp(-damp * time)) / damp)
	var bound := g * time * dt * .5 + .002
	print("[PFP] fall %s g=%.4f target=%.2f v_first=%.4f v_end=%.4f drop=%.5f ideal=%.5f err=%.5f bound=%.5f"
			% [kind, fitted, g, first, last, fallen, ideal, fallen - ideal, bound])
	_check(absf(fitted - g) <= .02 * g, "%s acceleration" % kind, [fitted, g])
	_check(absf(fallen - ideal) <= bound, "%s drop after .5 s" % kind, [fallen, ideal, bound])
	await _clear()


func _impact(kind: StringName, one_sided: bool, degrees: int) -> void:
	_surface(one_sided)
	await physics_frame
	var angle := deg_to_rad(degrees)
	var g: float = Prop.GRAVITY.get(kind, 20.0)
	var gap := 1.0
	var p := _prop(kind, Vector3.UP * (_half_height(kind, angle) + gap), angle)
	p.linear_velocity = Vector3.DOWN * sqrt(625.0 - 2.0 * g * gap)
	var lowest := p.position.y
	var start_y := lowest
	var highest := lowest
	var fastest := 0.0
	var gone := false
	var broke := false
	var end := 0.0
	for i in 2 * hz:
		await physics_frame
		if not is_instance_valid(p) or p.is_queued_for_deletion():
			gone = true
			break
		broke = p.shattered_already
		end = p.global_position.y
		lowest = minf(lowest, end)
		highest = maxf(highest, end)
		fastest = maxf(fastest, -p.linear_velocity.y)
	var where := "deck" if one_sided else "floor"
	var label := "%s on %s at %d deg" % [kind, where, degrees]
	print("[PFP] impact %s gone=%s end=%.4f lowest=%.4f peak_down=%.2f" % [label, gone or broke, end, lowest, fastest])
	if gone or broke:
		_check(BREAKABLE.has(kind) and lowest > 0, label + " breaks above the surface", [end, lowest])
	else:
		_check(end >= -.05, label + " ends below the surface", [end, lowest])
		# The tip catch must not add energy. Other props bounce on their own.
		_check(kind != &"staff" or highest <= start_y + .1, label + " is not flung up", [highest, start_y])
	await _clear()


func _contents(one_sided: bool, degrees: int) -> void:
	_surface(one_sided)
	await physics_frame
	var angle := deg_to_rad(degrees)
	var crate := _prop(&"crate", Vector3.UP * _half_height(&"crate", angle), angle)
	crate.contents = Nunchaku
	var where := "deck" if one_sided else "floor"
	var label := "contents on %s at %d deg" % [where, degrees]
	_check(crate.shatter(100.0), label + " shatters")
	var item: Prop = null
	for node in root.get_children():
		if node is Prop and node.kind == &"nunchaku":
			item = node
	_check(item != null, label + " spawns nunchaku")
	if item == null:
		await _clear()
		return
	var parts: Array[RigidBody3D] = [item, item.get_node("Chain"), item.get_node("FreeHandle")]
	var spawn: Array[float] = []
	for part in parts:
		spawn.append(snappedf(part.global_position.y, .001))
	await _wait(120)
	var ends: Array[float] = []
	var above := true
	for part in parts:
		ends.append(snappedf(part.global_position.y, .001))
		above = above and part.global_position.y >= -.05
	print("[PFP] %s spawn_y=%s end_y=%s (handle, chain, free)" % [label, spawn, ends])
	_check(above, label + " stays above the surface", ends)
	await _clear()


## Crates broken beside one wall and inside a 1.6 m gap keep every link clear.
func _contents_walls(gap: float) -> void:
	_surface(false)
	_block(Vector3(-.5 - .4, 2, 0), Vector3(1, 4, 4))
	if gap > 0:
		_block(Vector3(-.4 + gap + .5, 2, 0), Vector3(1, 4, 4))
	await physics_frame
	var crate := _prop(&"crate", Vector3.UP * .35)
	crate.contents = Nunchaku
	crate.shatter(100.0)
	var right := -.4 + gap if gap > 0 else INF
	var clear := false
	for node in root.get_children():
		if node is Prop and node.kind == &"nunchaku":
			clear = true
			for part: Node3D in [node, node.get_node("FreeHandle")]:
				var x := part.global_position.x
				clear = clear and x - .295 >= -.401 and x + .295 <= right + .001
	_check(clear, "contents clear walls, gap %.1f" % gap)
	await _clear()


## A staff straddling a one-way deck with its centre below must drop free.
func _straddle(degrees: int) -> void:
	_surface(true)
	await physics_frame
	var p := _prop(&"staff", Vector3.DOWN * .6, deg_to_rad(degrees))
	await _wait(60)
	print("[PFP] straddle %d deg end=%.3f" % [degrees, p.global_position.y])
	_check(p.global_position.y < -3.0, "straddling staff at %d deg falls free" % degrees, p.global_position.y)
	await _clear()


func _drop_breaks(height: float) -> bool:
	_surface(false)
	await physics_frame
	var p := _prop(&"crate", Vector3.UP * (.35 + height))
	var broke := false
	var frames := int((sqrt(2.0 * height / 19.55) + .5) * hz)
	for i in frames:
		await physics_frame
		if not is_instance_valid(p) or p.shattered_already:
			broke = true
			break
	await _clear()
	return broke


func _break_height() -> void:
	var lowest := -1.0
	var pattern := ""
	for i in range(3, 41):
		var height := i * .1
		var broke: bool = await _drop_breaks(height)
		pattern += "1" if broke else "0"
		if broke and lowest < 0:
			lowest = height
	print("[PFP] crate_break_height=%.2f hz=%d pattern_0.3_to_4.0=%s" % [lowest, hz, pattern])
	# Momentum alone gives 7.2 / .85 = 8.47 m/s, a 1.83 m fall. Half to double.
	_check(absf(lowest - 1.83) <= .25, "crate break height", lowest)


func _crush() -> void:
	_surface(false)
	await physics_frame
	var p := _prop(&"crate", Vector3.UP * .35)
	await _wait(30)
	_check(is_instance_valid(p) and not p.shattered_already, "resting crate stays whole")
	var broke := not is_instance_valid(p)
	if not broke:
		p.sleeping = false
		p.add_constant_central_force(Vector3.DOWN * 300)
		for i in hz:
			await physics_frame
			if not is_instance_valid(p) or p.shattered_already:
				broke = true
				break
	_check(not broke, "a steady 300 N load is not a hit")
	print("[PFP] crush_broke=%s hz=%d" % [broke, hz])
	await _clear()


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120] or root.world_3d.direct_space_state.get_class() != "JoltPhysicsDirectSpaceState3D":
		printerr("[PFP] [FAIL] requires Jolt at 60 or 120 Hz")
		quit(1)
		return
	step = hz / 60
	Engine.physics_ticks_per_second = hz
	_keep = root.get_children()
	for kind: StringName in SCENES:
		await _free_fall(kind)
	for one_sided: bool in [false, true]:
		for kind: StringName in SCENES:
			for degrees: int in [0, 45, 90]:
				await _impact(kind, one_sided, degrees)
	for one_sided: bool in [false, true]:
		for degrees: int in [0, 45, 90, 135, 180, 270]:
			await _contents(one_sided, degrees)
	for gap: float in [0.0, 1.6]:
		await _contents_walls(gap)
	for degrees: int in [90, 75, 60]:
		await _straddle(degrees)
	await _break_height()
	await _crush()
	print("[PFP] %s %d Hz checks=%d failures=%d" % ["PASS" if failures == 0 else "[FAIL]", hz, checks, failures])
	quit(int(failures > 0))
