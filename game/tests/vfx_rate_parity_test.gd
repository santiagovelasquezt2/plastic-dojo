extends SceneTree
## Tick-rate parity of the combat VFX. Ages are in 60 Hz frames, as in
## combat_vfx.gd. At the same age, each effect kind must show the same
## picture at 60 Hz and at 120 Hz. The weapon trails leave one smear per
## tick, so their pictures differ: their summed opacity must not.
##
## The test does not judge the look of an effect. It fails when an effect
## depends on the tick rate, stays after its specified length or leaves a
## node, and when the capture scene cannot show a kind.

const Scene := preload("res://scenes/vfx/combat_vfx.tscn")
const Showcase := preload("res://scenes/vfx/combat_vfx_showcase.tscn")
const ShowcaseScript := preload("res://scripts/vfx/combat_vfx_showcase.gd")
const FX := preload("res://scripts/vfx/combat_vfx.gd")
# Low enough for the floor light of a contact flash: that light is a node.
const POINT := Vector3(2.4, 0.24 * FX.H, 0)
# A tracked source moves at this velocity for HOLD frames and then stops.
const VELOCITY := Vector3(5.5, .4, 0)
const HOLD := 24
# Vertex colours are 8 bits per channel in the mesh.
const COLOUR_STEP := 1.5 / 255.0
# The two weapon trails exist only behind a tracked source.
const TRAILS := [&"staff_trail", &"whip_trail"]
# A VFX node that also keeps the opacity of each stamp, before the mesh
# cuts it to 8 bits.
const RECORDER := """extends "res://scripts/vfx/combat_vfx.gd"
var drawn_opacity := 0.0
var drawn_stamps := 0


func _stamp(mask: int, offset: Vector2, size: Vector2, tint: Color, opacity: float,
		angle := 0.0, depth := 0.14) -> void:
	if opacity > 0:
		drawn_opacity += clampf(opacity, 0, 1)
		drawn_stamps += 1
	super(mask, offset, size, tint, opacity, angle, depth)
"""

var failed := false
var vfx: FX


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		printerr("[VFX_PARITY] FAIL ", message)


func _run() -> void:
	_check_weight()
	var recorder := GDScript.new()
	recorder.source_code = RECORDER
	_check(recorder.reload() == OK, "the stamp recorder does not compile")
	var bursts := {}
	var sources := {}
	var trails := {}
	for hz in [60, 120]:
		Engine.physics_ticks_per_second = hz
		await physics_frame
		vfx = Scene.instantiate()
		root.add_child(vfx)
		# The test owns the clock: one advance() call is one physics tick.
		vfx.set_physics_process(false)
		_check_lists()
		for kind: StringName in FX.LENGTH:
			if kind not in TRAILS:
				bursts[[kind, hz]] = await _record_burst(kind, hz)
		for kind: StringName in FX.TRACKED:
			if kind not in TRAILS:
				sources[[kind, hz]] = await _record_source(kind, hz)
		vfx.free()
		vfx = Scene.instantiate()
		vfx.set_script(recorder)
		root.add_child(vfx)
		vfx.set_physics_process(false)
		for kind: StringName in TRAILS:
			trails[[kind, hz]] = await _record_trail(kind, hz)
		_check_zero_step(hz)
		vfx.free()
	for kind: StringName in FX.LENGTH:
		if kind not in TRAILS:
			_compare_burst(kind, bursts[[kind, 60]], bursts[[kind, 120]])
	for kind: StringName in FX.TRACKED:
		if kind not in TRAILS:
			_compare_source(kind, sources[[kind, 60]], sources[[kind, 120]])
	for kind: StringName in TRAILS:
		_compare_trail(kind, trails[[kind, 60]], trails[[kind, 120]])
	_check_showcase(trails)
	if failed:
		quit(1)
		return
	print("[VFX_PARITY] %d burst kinds, %d tracked kinds and %d weapon trails agree at 60 Hz and 120 Hz" % [
			FX.LENGTH.size() - TRAILS.size(), FX.TRACKED.size() - TRAILS.size(), TRAILS.size()])
	print("[VFX_PARITY] PASS")
	quit()


## The smears that track() leaves in one 60 Hz frame must have the summed
## opacity of the one 60 Hz smear, at each whole age of that smear.
func _check_weight() -> void:
	for length: float in [4.0, 3.0, 9.0]:
		for ticks: int in [1, 2, 3, 4]:
			for age in int(length):
				var fade := 1.0 - age / length
				var total := 0.0
				for j in ticks:
					total += FX.trail_weight(fade - j / (ticks * length), length, ticks)
				_check(absf(total - fade * fade) < 1e-12,
						"trail weight, length %d, %d ticks per frame, age %d: sum %.15f, not %.15f" % [
						length, ticks, age, total, fade * fade])
		for fade: float in [1.0, .75, .5, .25, .123456789]:
			_check(FX.trail_weight(fade, length, 1.0) == fade * fade, "trail weight at 60 Hz must be the fade squared")


## TRACKED is the list of kinds that track() follows. A kind in TWO_POINT
## needs two points, so trigger() must not draw it.
func _check_lists() -> void:
	for kind: StringName in TRAILS:
		_check(kind in FX.TRACKED and kind in FX.TWO_POINT, "%s must be tracked and two-point" % kind)
	for kind: StringName in FX.TWO_POINT:
		_check(FX.LENGTH.has(kind), "%s has no length" % kind)
		vfx.trigger(kind, POINT)
		_check(vfx._bursts.is_empty(), "trigger() made a %s with no end point" % kind)
	var source := RefCounted.new()
	for kind: StringName in FX.TRACKED:
		vfx.track(kind, POINT, source)
		_check(vfx._tracked.size() == 1 and vfx._tracked.values()[0].kind == kind, "track() refused %s" % kind)
	vfx.clear()
	for kind: StringName in FX.LENGTH:
		if kind not in FX.TRACKED:
			vfx.track(kind, POINT, source)
			_check(vfx._tracked.is_empty(), "track() follows %s, which is not in TRACKED" % kind)
	vfx.clear()


## The drawn picture: all vertices and colours of a mesh, in draw order.
func _picture(mesh: Mesh) -> Dictionary:
	var picture := {verts = PackedVector3Array(), colors = PackedColorArray(), opacity = 0.0}
	for surface in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(surface)
		picture.verts.append_array(arrays[Mesh.ARRAY_VERTEX])
		picture.colors.append_array(arrays[Mesh.ARRAY_COLOR])
	# Each stamp is two triangles with one colour.
	for i in range(0, picture.colors.size(), 6):
		picture.opacity += picture.colors[i].a
	return picture


func _box(picture: Dictionary) -> AABB:
	var box := AABB(picture.verts[0], Vector3.ZERO)
	for v: Vector3 in picture.verts:
		box = box.expand(v)
	return box


func _fire(kind: StringName) -> void:
	match kind:
		&"throw_trail":
			vfx.throw_trail(POINT, POINT + Vector3.RIGHT * .4)
		&"fire_trail":
			vfx.fire_trail(POINT, POINT + Vector3.RIGHT * .4)
		&"lightning_arc":
			vfx.lightning_arc(POINT, POINT + Vector3.RIGHT * FX.H)
		_:
			vfx.trigger(kind, POINT)


## One picture per tick, from the trigger until two frames after the
## specified length. Also the count of nodes that stay after the effect.
func _record_burst(kind: StringName, hz: int) -> Dictionary:
	var ticks: int = hz / 60
	var nodes := vfx.get_child_count()
	_fire(kind)
	var pictures := []
	for i in range((FX.LENGTH[kind] + 2) * ticks):
		vfx.advance(1.0 / hz)
		pictures.append(_picture(vfx.mesh))
	# A freed light leaves the tree at the end of the frame.
	await process_frame
	var left := vfx.get_child_count() - nodes
	vfx.clear()
	return {pictures = pictures, left = left}


## A source that moves at a constant velocity for HOLD frames and then stops
## its calls. The position is a function of the age, not of the tick count.
func _record_source(kind: StringName, hz: int) -> Dictionary:
	var ticks: int = hz / 60
	var nodes := vfx.get_child_count()
	var source := RefCounted.new()
	var pictures := []
	var tail: int = FX.LENGTH.values().max() + 2
	for i in range((HOLD + tail) * ticks):
		var age := float(i) / ticks
		if age < HOLD:
			vfx.track(kind, POINT + VELOCITY * age / 60.0, source)
		vfx.advance(1.0 / hz)
		pictures.append(_picture(vfx.mesh))
	await process_frame
	var left := vfx.get_child_count() - nodes
	vfx.clear()
	return {pictures = pictures, left = left}


## A weapon tip on the same path. Its last call is on a whole frame at the
## two rates, so each 60 Hz smear has its 120 Hz smears. One row per whole
## age: the opacity that the script gives to its stamps, their count and
## the mesh.
func _record_trail(kind: StringName, hz: int) -> Dictionary:
	var ticks: int = hz / 60
	var nodes: int = vfx.get_child_count()
	var source := RefCounted.new()
	var rows := []
	for i in range((HOLD + FX.LENGTH[kind] + 2) * ticks):
		var age := float(i) / ticks
		if age <= HOLD - 1:
			vfx.track(kind, POINT + VELOCITY * age / 60.0, source)
		vfx.drawn_opacity = 0.0
		vfx.drawn_stamps = 0
		vfx.advance(1.0 / hz)
		if i % ticks == 0:
			rows.append({opacity = vfx.drawn_opacity, stamps = vfx.drawn_stamps, picture = _picture(vfx.mesh)})
	await process_frame
	var left: int = vfx.get_child_count() - nodes
	vfx.clear()
	return {rows = rows, left = left}


## advance(0) draws the effects again and does not change their age. It must
## not change the trail opacity: tools/render_combo_hud.gd uses this call.
func _check_zero_step(hz: int) -> void:
	var source := RefCounted.new()
	for i in range(6 * hz / 60):
		vfx.track(TRAILS[0], POINT + VELOCITY * i / hz, source)
		vfx.advance(1.0 / hz)
	var sums := []
	for i in 2:
		vfx.drawn_opacity = 0.0
		vfx.advance(0.0)
		sums.append(vfx.drawn_opacity)
		_check(_finite(_picture(vfx.mesh)), "%d Hz: a zero step draws a vertex that is not finite" % hz)
	_check(is_finite(sums[0]) and sums[0] > 0.0 and sums[0] == sums[1],
			"%d Hz: a zero step changes the trail opacity: %s" % [hz, sums])
	vfx.clear()


## Empty text when the two pictures agree.
func _difference(a: Dictionary, b: Dictionary) -> String:
	if a.verts.size() != b.verts.size():
		return "%d and %d vertices" % [a.verts.size(), b.verts.size()]
	for i in a.verts.size():
		if a.verts[i].distance_squared_to(b.verts[i]) > 1e-8:
			return "vertex %d moved %.4f m" % [i, a.verts[i].distance_to(b.verts[i])]
		var p: Color = a.colors[i]
		var q: Color = b.colors[i]
		if maxf(maxf(absf(p.r - q.r), absf(p.g - q.g)), maxf(absf(p.b - q.b), absf(p.a - q.a))) > COLOUR_STEP:
			return "colour %d: %s and %s" % [i, p, q]
	return ""


func _finite(picture: Dictionary) -> bool:
	for v: Vector3 in picture.verts:
		if not v.is_finite():
			return false
	for c: Color in picture.colors:
		if not (is_finite(c.r) and is_finite(c.g) and is_finite(c.b) and is_finite(c.a)):
			return false
	return true


func _compare_burst(kind: StringName, at60: Dictionary, at120: Dictionary) -> void:
	var length: int = FX.LENGTH[kind]
	var visible := 0
	for age in length + 2:
		var a: Dictionary = at60.pictures[age]
		var b: Dictionary = at120.pictures[2 * age]
		var between: Dictionary = at120.pictures[2 * age + 1]
		_check(_finite(a) and _finite(b) and _finite(between), "%s age %d: vertex not finite" % [kind, age])
		var change := _difference(a, b)
		_check(change == "", "%s age %d: 120 Hz differs from 60 Hz, %s" % [kind, age, change])
		if a.verts.size() > 0:
			visible += 1
			# The half age between two visible frames must not flicker.
			if age + 1 < length and at60.pictures[age + 1].verts.size() > 0:
				_check(between.verts.size() > 0, "%s age %d.5: empty at 120 Hz" % [kind, age])
		if age >= length:
			_check(a.verts.is_empty() and b.verts.is_empty() and between.verts.is_empty(),
					"%s age %d: visible after its length of %d frames" % [kind, age, length])
	_check(visible > 0, "%s: no picture at any age" % kind)
	_check(at60.left == 0 and at120.left == 0,
			"%s: %d and %d nodes stay after the effect" % [kind, at60.left, at120.left])


func _compare_source(kind: StringName, at60: Dictionary, at120: Dictionary) -> void:
	var ages: int = at60.pictures.size()
	var end60 := -1
	var end120 := -1
	for age in ages:
		var a: Dictionary = at60.pictures[age]
		var b: Dictionary = at120.pictures[2 * age]
		_check(_finite(a) and _finite(b) and _finite(at120.pictures[2 * age + 1]),
				"%s age %d: vertex not finite" % [kind, age])
		if age < HOLD:
			_check(a.verts.size() > 0 or age == 0, "%s age %d: no picture at 60 Hz" % [kind, age])
			_check(b.verts.size() > 0 or age == 0, "%s age %d: no picture at 120 Hz" % [kind, age])
			var change := _difference(a, b)
			_check(change == "", "%s age %d: 120 Hz differs from 60 Hz, %s" % [kind, age, change])
		else:
			if end60 < 0 and a.verts.is_empty():
				end60 = age
			if end120 < 0 and b.verts.is_empty():
				end120 = age
	_check(end60 >= HOLD, "%s: picture stays after the source stops" % kind)
	_check(end60 == end120, "%s: stops at age %d at 60 Hz and %d at 120 Hz" % [kind, end60, end120])
	_check(at60.left == 0 and at120.left == 0,
			"%s: %d and %d nodes stay after the effect" % [kind, at60.left, at120.left])


## One smear per tick: the pictures differ, the summed opacity must not.
## This is true while the trail grows, in steady motion and while it fades.
func _compare_trail(kind: StringName, at60: Dictionary, at120: Dictionary) -> void:
	var length: int = FX.LENGTH[kind]
	# The path that the tip covers in one 60 Hz frame.
	var reach := VELOCITY.length() / 60.0
	var end60 := -1
	var end120 := -1
	var ages: int = at60.rows.size()
	for age in ages:
		var a: Dictionary = at60.rows[age]
		var b: Dictionary = at120.rows[age]
		_check(_finite(a.picture) and _finite(b.picture), "%s age %d: vertex or colour not finite" % [kind, age])
		# The first call gives no smear. The last smear starts at age HOLD - 1.
		var live := age >= 1 and age < HOLD + length - 1
		_check((a.stamps > 0) == live, "%s age %d: %d stamps at 60 Hz" % [kind, age, a.stamps])
		_check(b.stamps == 2 * a.stamps, "%s age %d: %d stamps at 120 Hz, not two times %d" % [kind, age, b.stamps, a.stamps])
		# Before the 8-bit cut the two sums are equal.
		_check(absf(b.opacity - a.opacity) <= 1e-9 * maxf(1.0, a.opacity),
				"%s age %d: summed opacity is %.9f at 60 Hz and %.9f at 120 Hz (ratio %.4f)" % [
				kind, age, a.opacity, b.opacity, b.opacity / maxf(a.opacity, 1e-9)])
		# The mesh cuts each stamp to 8 bits: less than one step per stamp.
		var steps: float = (b.picture.opacity - a.picture.opacity) * 255.0
		_check(absf(steps) < maxf(b.stamps, 1.0),
				"%s age %d: the mesh opacity differs by %.1f steps of 1/255 for %d stamps" % [kind, age, steps, b.stamps])
		if live:
			# The two trails cover the same path.
			var p := _box(a.picture)
			var q := _box(b.picture)
			_check(p.position.distance_to(q.position) < reach / 3 and p.end.distance_to(q.end) < reach / 3,
					"%s age %d: the trail covers %s at 60 Hz and %s at 120 Hz" % [kind, age, p, q])
		if age >= HOLD:
			if end60 < 0 and a.picture.verts.is_empty():
				end60 = age
			if end120 < 0 and b.picture.verts.is_empty():
				end120 = age
	_check(end60 == HOLD + length - 1 and end60 == end120,
			"%s: trail stops at age %d at 60 Hz and %d at 120 Hz" % [kind, end60, end120])
	_check(at60.left == 0 and at120.left == 0,
			"%s: %d and %d nodes stay after the effect" % [kind, at60.left, at120.left])


## The picture of the capture scene for one kind and one 60 Hz frame.
func _capture(kind: StringName, frame: int) -> Dictionary:
	OS.set_environment("VFX_CUE", kind)
	OS.set_environment("VFX_FRAME", str(frame))
	var stage := Showcase.instantiate()
	root.add_child(stage)
	var picture := _picture(stage.vfx.mesh)
	stage.free()
	return picture


## The capture scene must show each kind, with the picture of the 60 Hz
## game. It reads VFX_CUE and VFX_FRAME from the environment and steps in
## 60 Hz frames, so its picture must not depend on the engine tick rate.
func _check_showcase(trails: Dictionary) -> void:
	var before := {}
	for variable: String in ["VFX_CUE", "VFX_FRAME"]:
		if OS.has_environment(variable):
			before[variable] = OS.get_environment(variable)
	var kinds: Array = FX.TRACKED.duplicate()
	for kind: StringName in FX.LENGTH:
		if kind not in kinds:
			kinds.append(kind)
	var shown := {}
	for hz in [60, 120]:
		Engine.physics_ticks_per_second = hz
		for kind: StringName in kinds:
			# A frame at which the kind is in view.
			var frame := 6 if kind in FX.TRACKED else clampi(FX.LENGTH[kind] - 2, 0, 6)
			shown[[kind, hz]] = _capture(kind, frame)
	for kind: StringName in TRAILS:
		# A swing shows its first smear on frame 0.
		_check(_capture(kind, 0).verts.size() > 0, "showcase shows nothing for %s on frame 0" % kind)
	for variable: String in ["VFX_CUE", "VFX_FRAME"]:
		if before.has(variable):
			OS.set_environment(variable, before[variable])
		else:
			OS.unset_environment(variable)
	for kind: StringName in kinds:
		var picture: Dictionary = shown[[kind, 60]]
		_check(picture.verts.size() > 0, "showcase shows nothing for %s" % kind)
		if picture.verts.is_empty():
			continue
		_check(_finite(picture), "showcase geometry for %s" % kind)
		var other: Dictionary = shown[[kind, 120]]
		_check(picture.verts == other.verts and picture.colors == other.colors,
				"showcase picture of %s depends on the engine tick rate" % kind)
		var box := _box(picture)
		if kind in [&"throw_trail", &"fire_trail"]:
			# A chain along the horizontal travel, not a streak to the world origin.
			_check(box.size.x > 2.0 * box.size.y, "showcase %s does not lie along its travel: %s" % [kind, box.size])
		if kind in TRAILS:
			# The steady trail of the 60 Hz game, one per tracked point.
			var points := 2 if kind == &"staff_trail" else 1
			var steady: float = trails[[kind, 60]].rows[HOLD - 1].picture.opacity
			_check(absf(picture.opacity - points * steady) < .5 / 255.0,
					"showcase %s has an opacity of %.1f steps, the game has %.1f" % [
					kind, picture.opacity * 255.0, points * steady * 255.0])
		if kind == &"staff_trail":
			_check(box.size.x > 2.0 * ShowcaseScript.STAFF_CAP, "showcase staff_trail must show the two caps: %s" % box.size)
