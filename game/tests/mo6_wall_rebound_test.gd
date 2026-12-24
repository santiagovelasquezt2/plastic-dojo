extends "res://tools/record_gameplay_sbs.gd"
## Use the reel's real input edges, observations and Glade spawn. Compare
## fresh Jolt worlds at the same simulation rate, including every half frame.

var hz: int
var step: int
var checks := 0
var failures := 0
var cases := 0
var events: Dictionary
var slams := 0
var spawn_offset: Vector2
var aim_y: float


func _initialize() -> void:
	root.size = Vector2i(640, 360)
	_run.call_deferred()


func _check(ok: bool, label: String, detail = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 20:
			printerr("[MO6_REBOUND] [FAIL] ", hz, " Hz ", spawn_offset, " aim=", aim_y, " ", label, " ", detail)


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	var jolt := root.world_3d.direct_space_state.get_class() == "JoltPhysicsDirectSpaceState3D"
	_check(hz in [60, 120] and jolt, "requires Jolt at 60 or 120 Hz")
	if failures:
		quit(1)
		return
	step = hz / 60
	Engine.physics_ticks_per_second = hz
	await physics_frame
	shot = "wall_slam"
	await _pair(Vector2.ZERO, 0.)
	shot = "wall_rebound"
	await _pair(Vector2.ZERO, .38)
	# Includes both forearms braking the trunk before the ray reaches the
	# wall at 120 Hz (offset -0.12, 0.03 and aim 1, 0.6).
	for x in [-.12, .12, .36, .60]:
		for y in [0., .03, .06, .09]:
			for pitch in [.25, .42, .5, .6]:
				await _pair(Vector2(x, y), pitch)
	_check(cases == 66, "scenario count")
	print("[MO6_REBOUND] %s %d Hz cases=%d assertions=%d failures=%d" % [
		"PASS" if failures == 0 else "[FAIL]", hz, cases, checks, failures])
	quit(0 if failures == 0 else 1)


func _pair(offset: Vector2, pitch: float) -> void:
	spawn_offset = offset
	aim_y = pitch
	var first := await _play()
	var replay := await _play()
	_check(var_to_bytes(first.events) == var_to_bytes(replay.events),
			"event order and ticks", [first.events, replay.events])
	_check(first.digest == replay.digest, "trajectory SHA-256")
	cases += 1


func _mark(event: String) -> void:
	if not events.has(event):
		events[event] = tick


func _cue(kind: StringName, point: Vector3) -> void:
	if kind == &"wall_slam":
		slams += 1
		_mark("impact")
	super(kind, point)


func _play() -> Dictionary:
	seed(42)
	events = {}
	observed.clear()
	quiet_ticks = 0
	slams = 0
	tick = 0
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.size = root.size
	root.add_child(viewport)
	arena = MATCH.instantiate()
	_stage_move()
	for spawn in ["Glade/SpawnP1", "Glade/SpawnP2"]:
		arena.get_node(spawn).position += Vector3(spawn_offset.x, spawn_offset.y, 0)
	# As in the recorder, let Jolt integrate the spawn before input tick zero.
	viewport.add_child.call_deferred(arena)
	await arena.ready
	arena.camera.set_physics_process(false)
	p1 = arena.fighters[0]
	p2 = arena.fighters[1]
	for part: RigidBody3D in p2.bodies.values():
		part.max_contacts_reported = 4
		part.contact_monitor = true
	for fighter in [p1, p2]:
		fighter.combat_cue.connect(_cue)
	var quick := shot == "wall_slam"
	var full_reel := not quick and spawn_offset == Vector2.ZERO
	var trace := HashingContext.new()
	trace.start(HashingContext.HASH_SHA256)
	var recovered := false
	var outgoing := Vector3.ZERO
	var incoming := Vector3.ZERO
	var frames := 300 if full_reel else 105
	for i in frames * step:
		await physics_frame
		# tick counts half-frames in the recorder, regardless of Jolt rate.
		if quick:
			_drive_move(tick >> 1, tick % 2 == 0)
			if p2._wall_slammed and p2._velocity().x < -2 and p2._velocity().y > 1:
				_once("rebound")
		elif not full_reel and tick == 94:
			p1.press(&"throw", Vector2(1, aim_y))
		else:
			_drive_fighter(tick >> 1, tick % 2 == 0)
		if not p2._wall_slammed:
			incoming = p2._velocity()
		elif events.get("wall_slam") == tick:
			outgoing = p2._velocity()
			_check(incoming.x > 4.5, "incoming wall speed", incoming)
		recovered = recovered or p2.air_control_state() == &"recovering"
		for part in p2._parts:
			trace.update(var_to_bytes([part.global_transform, part.linear_velocity, part.angular_velocity]))
		tick += 2 / step
	var order := ["grab", "latch", "hold", "carry", "throw", "impact", "wall_slam", "rebound", "hit"]
	if quick:
		order = ["grab", "hold", "throw", "impact", "wall_slam", "rebound", "hit"]
	elif full_reel:
		# A throw that is still aloft at the ring rights itself on its own and
		# lands on the feet (H 10359–10407), so it has no floor slide.
		# After the merge with the breakage/fall physics the toe catch of a righted
		# landing can carry the doll past the 0.4 m "slide" mark (0.46 m at 60 Hz,
		# H wall rebound aim 0.38), so a recovered landing may log a short skid.
		var skid: bool = recovered and not events.has("slide")
		order.append_array(["descent", "floor", "settle"] if skid else ["descent", "floor", "slide", "settle"])
	_check(events.keys() == order, "event order", events)
	_check(slams == 1 and p2.health == 76, "single slam and damage", [slams, p2.health])
	_check(events.get("hit", -1) == events.get("impact", -10) + 4, "two-frame flash delay", events)
	_check(events.get("rebound", -1) == events.get("wall_slam", -2) and outgoing.x < -2 and outgoing.y > 1,
			"first post-slam velocity", outgoing)
	if quick:
		_check(outgoing.x < -4.5 and outgoing.y > 4, "R quick roll", outgoing)
	if full_reel:
		_check(absf(outgoing.x + 2.64) <= .85, "H lateral return", outgoing)
		print("[MO6_REBOUND] exact ", events, " outgoing=", outgoing)
	viewport.free()
	return {"events": events, "digest": trace.finish()}
