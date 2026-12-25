extends SceneTree
## ArenaCamera regression suite (docs/fp1224/camera_static_audit.md).
## Scripted kinematic stubs on the eight real stage scenes, scaled as in
## glade_match.gd, plus real-match checks. No physics randomness in the stubs.
## Run with --fixed-fps 60 and --fixed-fps 120.

const CAMERA := preload("res://scripts/camera/arena_camera.gd")
const MATCH := preload("res://scenes/matches/glade_match.tscn")
const SOLO := preload("res://scenes/challenges/solo_challenges.tscn")
const Game := preload("res://scripts/challenges/solo_challenges.gd")
const H := 1.70
const STAGES: Array[String] = ["glade", "city_park", "lion_temple", "ninja_hideout",
		"staring_forest", "village", "whale_restaurant", "windmill"]
# Twice a ~15 m/s launch stays under 36 m/s; teleport snaps exceed 100 m/s.
const MAX_SPEED := 36.0
# Springs from rest move under 1% of their error per tick (<= 0.12 m for 12 m); audited pops were >= 0.6 m.
const OPEN_STEP := 0.15
# Spring peak speed D*omega/e for a 2-3 m reveal is under 12 m/s; a hard clamp is a one-tick jump.
const RELEASE_SPEED := 12.0
# Fastest zoom-in after a KO, in ln per second. Reference has no KO push-in
# (4RphqKqOZOE 36.2-36.8 s: scale 0.993-1.007) and reframes a survivor by 1.26
# in 2.2 s (5bfIZyc1oE0 114.8-117.0 s); its 4P push-in p99 in play is 0.94
# (docs/feel/camera_motion.md).
const CLOSE_RATE := 0.94
# Lowest floor top of each stage in world metres at the match scale: the
# stage colliders, read independently of the camera.
const FLOORS := {"glade": 0.0, "city_park": 0.0, "lion_temple": 0.0, "ninja_hideout": -0.2,
		"staring_forest": 0.0, "village": 0.0, "whale_restaurant": 0.0, "windmill": -0.348}
# How far under that floor the centre of the picture may go: ArenaCamera.PIT_VIEW
# plus 5 cm. Reference keeps the floor line of Ninja Hideout at 0.39-0.48 of the
# frame height when fighters fall out (5bfIZyc1oE0 113.0 s, 129.5-130.5 s).
const PIT_VIEW := 0.35 * H + 0.05
# About one pixel at 720p and 10 m depth (0.63 * 10 / 720).
const PIXEL := 0.009
# KO to refill: M 6282-6464 and B 4601-4781, Dodgeball B 17056-17140.
const RESPAWN_SECONDS := 180.0 / 60
const DODGEBALL_SECONDS := 84.0 / 60
const DROP := 0.6 * H
const BELT := 0.5 * H

class Fighter extends Node3D:
	signal impact(knockout: bool)
	signal combat_cue(kind: StringName, point: Vector3)
	var health := 100
	var grounded := true
	var knocked_down := false
	var pelvis: Node3D = self

	func place(p: Vector3) -> void:
		global_position = p

class Rig extends Fighter:
	var bodies := {}
	var _hit_state := 0

	func _init() -> void:
		for part: String in ["Head", "Foot"]:
			var body := RigidBody3D.new()
			body.freeze = true
			body.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
			bodies[part] = body
			add_child(body)

	func place(p: Vector3) -> void:
		global_position = p
		bodies.Head.global_position = p + Vector3(0, 0.55, 0)
		bodies.Foot.global_position = p - Vector3(0.1, 0.9, 0)

var hz := 60
var dt := 1.0 / 60.0
var checks := 0
var failures := 0
var tag := ""
var stage: Node3D
var cam: ArenaCamera
var fighters: Array[Fighter] = []
var opening := Vector3.ZERO
var origin := 0.0
var edge := 0.0
var pit := 0.0
var floor_y := 0.0
var ground := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, detail: String = "") -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[CAMERA_STRESS] FAIL %d Hz %s %s (%s)" % [hz, tag, label, detail])


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz != 60 and hz != 120:
		hz = 60
	dt = 1.0 / hz
	Engine.physics_ticks_per_second = hz
	await physics_frame
	await physics_frame
	for name: String in STAGES:
		tag = name
		_load_stage(name)
		_walls()
		for count: int in [2, 3, 4]:
			_ko(count, false)
			_ko(count, true)
			_respawn(count)
			_all_ko(count)
			_ring_out(count)
			_launch_ko(count)
			_late_ko(count)
			_refill(count)
			if count > 2:
				_double_ko(count)
			_winner(count)
			_end_shot(count)
			_reversals(count)
		_drops()
		_step_off()
		_pause()
		_rates()
		_no_shake()
		root.remove_child(stage)
		stage.free()
		fighters.clear()
	for name: String in STAGES:
		tag = name
		for count: int in [2, 3, 4]:
			await _opening(name, count, "Deathmatch")
		await _pit(name)
	tag = "glade"
	await _opening("glade", 2, "King of the Hill")
	await _double_opening()
	await _presentation()
	await _solo(Game.Mode.SURVIVAL, "survival")
	await _solo(Game.Mode.ACROBATICS, "acrobatics")
	if failures == 0:
		print("[CAMERA_STRESS] PASS %d Hz %d checks" % [hz, checks])
	else:
		printerr("[CAMERA_STRESS] FAILED %d Hz %d/%d checks" % [hz, failures, checks])
	quit(1 if failures > 0 else 0)


# ---- stub helpers ----------------------------------------------------------

func _load_stage(name: String) -> void:
	var scene := load("res://scenes/stages/%s.tscn" % name) as PackedScene
	stage = scene.instantiate()
	stage.scale = Vector3.ONE * H
	stage.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var node := stage.get_node("Camera3D")
	node.set_script(CAMERA)
	cam = node
	if name == "glade":
		# Authored in glade_match.tscn.
		cam.h_offset = 0.153
		cam.v_offset = -0.221
	root.add_child(stage)
	cam.set_physics_process(false)
	opening = cam.global_position - Vector3(cam.h_offset, cam.v_offset, 0)
	origin = stage.global_position.x
	# World-metre ring-out planes, derived independently of the camera.
	# StageContacts stages test stage-local units; Staring Forest resets its own scale to 1.
	var unit := 1.0 if stage.has_method("is_out_of_bounds") else stage.global_basis.x.length()
	var kx: float = stage.kill_x
	var ky: float = stage.kill_y
	edge = kx * unit
	pit = stage.global_position.y + ky * unit
	var spawn: Node3D = stage.get_node("SpawnP1")
	floor_y = spawn.global_position.y
	ground = stage.global_position.y + float(FLOORS[name])


func _home(x: float, up := 1.0) -> Vector3:
	return Vector3(origin + x, floor_y + up, 0)


func _make(count: int) -> void:
	for f: Fighter in fighters:
		f.free()
	fighters.clear()
	for i in count:
		var f := Rig.new()
		stage.add_child(f)
		f.place(_home((i - (count - 1) * 0.5) * 2.0))
		fighters.append(f)
	_reset()


func _reset() -> void:
	var list: Array = []
	list.append_array(fighters)
	cam.hold_opening = false
	cam.set_fighters(list)
	cam.reset_tracking(opening)
	cam.frame_opening()


func _tick(n := 1) -> void:
	for i in n:
		cam._physics_process(dt)


func _settle(seconds := 6.0) -> void:
	_tick(roundi(seconds * hz))


func _visible(world: Vector3) -> bool:
	if cam.is_position_behind(world):
		return false
	var uv := cam.unproject_position(world) / cam.get_viewport().get_visible_rect().size
	return uv.x >= 0.0 and uv.y >= 0.0 and uv.x <= 1.0 and uv.y <= 1.0


func _framed(f: Fighter) -> bool:
	var rig: Rig = f
	var head: RigidBody3D = rig.bodies.Head
	return _visible(f.global_position) and _visible(head.global_position)


func _where(f: Fighter) -> String:
	var size := cam.get_viewport().get_visible_rect().size
	var belt := cam.unproject_position(f.global_position) / size
	var head := cam.unproject_position(f.global_position + Vector3(0, 0.55, 0)) / size
	return "x=%.2f y=%.2f belt_uv=(%.3f,%.3f) head_uv=(%.3f,%.3f) cam=%s" % [
			f.global_position.x - origin, f.global_position.y, belt.x, belt.y, head.x, head.y,
			str(cam.global_position)]


# Fastest speed of a critically damped spring that starts from rest and
# travels this far: D * omega / e, with zoom 4.2 in and 8.4 out, pan and lift 10.8.
func _glide(travel: Vector3) -> float:
	var omega := 8.4 if travel.z > 0.0 else 4.2
	return Vector3(travel.x * 10.8, travel.y * 10.8, travel.z * omega).length() / exp(1.0)


# Two compositions of the same cast agree within the dead zones of the live
# framing (docs/feel/camera_motion.md): at most 0.112 m of pan, 0.043 m of
# lift and 5% of zoom, by which a shot that arrives from the other side stops
# short, and the soft visibility cushion on top of the zoom.
func _same_shot(a: Vector3, b: Vector3) -> bool:
	return absf(a.x - b.x) <= 0.12 and absf(a.y - b.y) <= 0.05 and absf(a.z - b.z) <= 0.07 * b.z


func _finite() -> bool:
	return cam.global_position.is_finite() and cam._center.is_finite() and cam._velocity.is_finite() \
			and cam.global_basis.is_finite()


# ---- 1. kill_x units (F1) --------------------------------------------------

func _walls() -> void:
	# 95% of the ring-out line is where the audited side walls stand.
	var wall := edge * 0.95
	for side: float in [-1.0, 1.0]:
		_make(1)
		fighters[0].place(_home(side * wall))
		_settle()
		_check(_framed(fighters[0]), "solo wall %+d framed" % int(side), _where(fighters[0]))
		_make(2)
		fighters[0].place(_home(side * wall))
		fighters[1].place(_home(side * (wall - 4.5 * H)))
		_settle()
		for i in 2:
			_check(_framed(fighters[i]), "pair 4.5H wall %+d P%d framed" % [int(side), i + 1], _where(fighters[i]))


# ---- 3. KO bodies (F5, F6) -------------------------------------------------

# A fighter leaves the arena by the side or by the pit and is KO'd at the
# plane. Reference (Ninja Hideout, 5bfIZyc1oE0): the camera stays on the survivor
# and an edge triangle shows the absent player (112.5-114.5 s); the faller
# leaves through the bottom edge at scale 1.00 while the floor line rises from
# 0.64 to 0.39 of the frame height (112.5-113.0 s); the survivor is reframed in
# about two seconds (114.8-117.0 s).
func _ko(count: int, sideways: bool) -> void:
	var label := "KO %dP %s" % [count, "sideways" if sideways else "fall"]
	# The picture of the fighters in play alone: the last seat is never in it.
	_make(count)
	var start := _home(edge - 3.0) if sideways else _home((count - 1) * 1.0)
	fighters[count - 1].health = 0
	fighters[count - 1].place(start)
	_reset()
	_settle()
	var alone := cam.global_position
	# The same fall stopped at the arena floor: the lens may open this far.
	var stopped := PackedVector3Array()
	if not sideways:
		stopped = _fall(count, start, true, [])
	var events := [-1, -1]
	var trace := _fall(count, start, false, events) if not sideways else PackedVector3Array()
	_make(count)
	var victim := fighters[count - 1]
	var p := start
	var v := Vector3(15.0, 4.0, 0) if sideways else Vector3.ZERO
	victim.place(p)
	_settle()
	for i in count - 1:
		_check(_framed(fighters[i]), label + " precondition survivor P%d framed" % (i + 1), _where(fighters[i]))
	var dead := false
	var dead_ticks := 0
	var worst := 0.0
	var worst_at := 0
	var half := -1
	var over_x := 0.0
	var under_y := 0.0
	var under_floor := 0.0
	var lost := 0
	var first_lost := ""
	var brawl_dropped := -1
	var finite := true
	var previous := cam.global_position
	var at_ko := Vector3.INF
	var later := Vector3.INF
	# 4 s covers the release of the KO'd fighter (1.5 s) and every respawn delay (<= 3.03 s).
	for i in 4 * hz:
		victim.grounded = false
		v.y -= 9.8 * dt
		p += v * dt
		victim.place(p)
		if not dead and (absf(p.x - origin) > edge or p.y < pit):
			dead = true
			victim.health = 0
			victim.impact.emit(true)
		_tick()
		finite = finite and _finite()
		var step := cam.global_position.distance_to(previous)
		previous = cam.global_position
		if step > worst:
			worst = step
			worst_at = dead_ticks if dead else -1
		over_x = maxf(over_x, absf(cam.global_position.x - origin) - edge)
		under_y = maxf(under_y, pit - cam.global_position.y)
		under_floor = maxf(under_floor, ground - cam.global_position.y - cam.v_offset)
		for k in count - 1:
			if not _framed(fighters[k]):
				lost += 1
				if first_lost.is_empty():
					first_lost = "tick %d after KO, P%d %s" % [dead_ticks if dead else -1, k + 1, _where(fighters[k])]
		if dead:
			if dead_ticks == 0:
				at_ko = cam.global_position
			elif half < 0 and cam.global_position.distance_to(alone) <= 0.5 * at_ko.distance_to(alone):
				half = dead_ticks
			if dead_ticks == hz:
				later = cam.global_position
			dead_ticks += 1
			if count >= 3 and brawl_dropped < 0 and not cam._brawl:
				brawl_dropped = dead_ticks
	_check(dead, label + " victim crossed the kill plane")
	_check(finite, label + " finite")
	_check(worst <= MAX_SPEED * dt, label + " camera step", "%.3f m > %.3f m at tick %d after KO" % [
			worst, MAX_SPEED * dt, worst_at])
	# 5 cm covers the soft cushion at the planes.
	_check(over_x <= 0.05, label + " camera inside kill_x", "%.2f m past" % over_x)
	_check(under_y <= 0.05, label + " camera above kill_y", "%.2f m under" % under_y)
	_check(under_floor <= PIT_VIEW, label + " picture stays on the arena", "centre %.2f m under the floor" % under_floor)
	_check(lost == 0, label + " survivors framed", "%d fighter-ticks lost; first %s" % [lost, first_lost])
	if count >= 3:
		_check(brawl_dropped < 0, label + " stays in brawl framing until respawn",
				"dropped %.2f s after KO" % (brawl_dropped * dt))
	# The body flies on for 3 s and more. The shot does not go with it: it
	# eases to the picture of the fighters in play and stays there. Reference
	# takes about two seconds (5bfIZyc1oE0 114.8-117.0 s), so the shot is half
	# of the way back 0.5 to 1.5 s after the KO. A cut is there at once, and
	# springs alone are half of the way in 0.4 s at most.
	if at_ko.distance_to(alone) > 0.3:
		_check(half * dt >= 0.5 and half * dt <= 1.5, label + " eased release",
				"half of the way after %.2f s, %.2f m to go at the KO" % [half * dt, at_ko.distance_to(alone)])
	_check(later.distance_to(alone) < at_ko.distance_to(alone) + 0.01, label + " shot returns from the KO",
			"%.2f m from the survivors at the KO, %.2f m a second later" % [
			at_ko.distance_to(alone), later.distance_to(alone)])
	_check(_same_shot(cam.global_position, alone), label + " ends on the fighters in play",
			"%s, alone %s, body at %s" % [str(cam.global_position), str(alone), str(victim.global_position)])
	if not sideways:
		# Under the arena floor the lens does not open for the faller, and the
		# picture goes down with him.
		var opened := 0.0
		for i in range(events[0], events[1]):
			opened = maxf(opened, trace[i].z - stopped[i].z)
		_check(events[0] >= 0 and events[1] > events[0], label + " faller passes the floor before the plane")
		_check(opened <= 0.02, label + " lens does not open under the floor", "%.3f m wider" % opened)
		var down := stopped[events[1]].y - trace[events[1]].y
		_check(down > 0.2, label + " picture goes down with the faller", "%.2f m lower at the plane" % down)


# The pit fall of _ko, picture by picture. `stop` ends the fall at the arena
# floor. `events` receives the ticks of the floor crossing and of the KO.
func _fall(count: int, start: Vector3, stop: bool, events: Array) -> PackedVector3Array:
	_make(count)
	var victim := fighters[count - 1]
	var p := start
	var v := Vector3.ZERO
	victim.place(p)
	_settle()
	var trace := PackedVector3Array()
	victim.grounded = false
	for i in 4 * hz:
		v.y -= 9.8 * dt
		p += v * dt
		if stop:
			p.y = maxf(p.y, ground)
		elif events[0] < 0 and p.y < ground:
			events[0] = i
		victim.place(p)
		if victim.health > 0 and p.y < pit:
			victim.health = 0
			events[1] = i
		_tick()
		trace.append(cam.global_position)
	return trace


# Only the KO'd fighter returns, 3.0 s after the KO, and the camera does not
# cut (reference 5bfIZyc1oE0: KO 76.68 s, back 79.68 s, no cut at 75-81 s; KO
# 124.16 s, back 127.16 s). glade_match.gd frees the old fighter, spawns a new
# one at the seat's spawn point and hands the new list to set_fighters.
func _respawn(count: int) -> void:
	for seat: int in [0, count - 1]:
		var label := "respawn %dP seat %d" % [count, seat + 1]
		# The picture of the whole cast once the fighter is back.
		_make(count)
		var spawn: Node3D = stage.get_node("SpawnP%d" % (seat + 1))
		var back_at := spawn.global_position + Vector3.UP
		fighters[seat].place(back_at)
		_reset()
		_settle()
		var together := cam.global_position
		_make(count)
		_settle(3.0)
		var victim := fighters[seat]
		victim.health = 0
		victim.impact.emit(true)
		var p := victim.global_position
		var v := Vector3(9.0, 6.0, 0)
		var lost := 0
		for i in 3 * hz:
			v.y -= 9.8 * dt
			p += v * dt
			victim.place(p)
			_tick()
			for k in count:
				lost += 0 if k == seat or _framed(fighters[k]) else 1
		var survivors: Array[Vector3] = []
		for f: Fighter in fighters:
			survivors.append(f.global_position)
		var back := Rig.new()
		stage.add_child(back)
		back.place(back_at)
		victim.free()
		fighters[seat] = back
		var list: Array = []
		list.append_array(fighters)
		cam.set_fighters(list)
		var previous := cam.global_position
		var start := previous
		var first := 0.0
		var worst := 0.0
		var seen := -1
		for i in 2 * hz:
			_tick()
			var step := cam.global_position.distance_to(previous)
			previous = cam.global_position
			if i == 0:
				first = step
			worst = maxf(worst, step)
			if seen < 0 and _framed(back):
				seen = i
			for k in count:
				lost += 0 if k == seat or _framed(fighters[k]) else 1
		for k in count:
			if k != seat:
				_check(fighters[k].global_position == survivors[k] and fighters[k].health > 0,
						label + " leaves P%d as he is" % (k + 1))
		# The springs take the shot to the returning fighter from rest: a first
		# step of about 1% of the way, and never faster than their glide.
		var limit := maxf(MAX_SPEED, _glide(cam.global_position - start) * 1.05) * dt
		_check(first <= OPEN_STEP, label + " is no cut", "%.3f m on the first tick" % first)
		_check(worst <= limit, label + " camera step", "%.3f m > %.3f m" % [worst, limit])
		_check(lost == 0, label + " survivors framed from KO to return", "%d fighter-ticks lost" % lost)
		_check(seen >= 0 and seen * dt <= 1.0, label + " frames the fighter within a second",
				"after %.2f s, %s" % [seen * dt, _where(back)])
		_check(_same_shot(cam.global_position, together), label + " ends on the whole cast",
				"%s, whole cast %s" % [str(cam.global_position), str(together)])


func _all_ko(count: int) -> void:
	_make(count)
	_settle(3.0)
	for f: Fighter in fighters:
		f.health = 0
		f.impact.emit(true)
	_settle(3.0)
	var held := cam.global_position
	var moved := 0.0
	for i in hz:
		for f: Fighter in fighters:
			f.place(f.global_position + Vector3(6.0 * dt, -20.0 * dt, 0))
		_tick()
		moved = maxf(moved, cam.global_position.distance_to(held))
	# A held picture is exact; 1 mm allows float rounding only.
	_check(moved < 0.001 and _finite(), "all KO %dP holds the picture" % count, "moved %.3f m" % moved)
	# The first fighter back takes the shot over without a cut.
	var back := Rig.new()
	stage.add_child(back)
	back.place((stage.get_node("SpawnP1") as Node3D).global_position + Vector3.UP)
	fighters[0].free()
	fighters[0] = back
	var list: Array = []
	list.append_array(fighters)
	cam.set_fighters(list)
	var previous := cam.global_position
	var first := 0.0
	var worst := 0.0
	for i in 2 * hz:
		_tick()
		var step := cam.global_position.distance_to(previous)
		previous = cam.global_position
		if i == 0:
			first = step
		worst = maxf(worst, step)
	var limit := maxf(MAX_SPEED, _glide(cam.global_position - held) * 1.05) * dt
	_check(first <= OPEN_STEP and worst <= limit, "all KO %dP first fighter back is no cut" % count,
			"%.3f m on the first tick, %.3f m at most, limit %.3f m" % [first, worst, limit])
	_check(_framed(back), "all KO %dP first fighter back is framed" % count, _where(back))


# KO'd by a launching hit in play: the body flies and lands, and is no target
# from the tick of the KO. The lens must neither jump nor slam shut behind it.
func _launch_ko(count: int) -> void:
	for v0: Vector2 in [Vector2(6, 3), Vector2(9, 9), Vector2(12, 6), Vector2(16, 4)]:
		for side: float in [-1.0, 1.0]:
			_make(count)
			_settle(3.0)
			var label := "launch KO %dP %s" % [count, str(v0 * Vector2(side, 1))]
			var victim: Rig = fighters[count - 1]
			var p := victim.global_position
			var v := Vector3(v0.x * side, v0.y, 0)
			victim.health = 0
			victim.knocked_down = true
			victim.grounded = false
			victim._hit_state = ActiveRagdollFighter.HitTier.LAUNCH
			victim.impact.emit(true)
			var worst := 0.0
			var closing := 0.0
			var at := 0
			var lost := 0
			for i in 2 * hz:
				v.y -= 9.8 * dt
				p += v * dt
				if p.y < floor_y + 0.3:
					p.y = floor_y + 0.3
					v = Vector3.ZERO
				victim.place(p)
				var previous := cam.global_position
				_tick()
				worst = maxf(worst, cam.global_position.distance_to(previous))
				var rate := log(previous.z / cam.global_position.z) / dt
				if rate > closing:
					closing = rate
					at = i
				for k in count - 1:
					lost += 0 if _framed(fighters[k]) else 1
			_check(worst <= MAX_SPEED * dt, label + " camera step", "%.3f m in one tick" % worst)
			_check(closing <= CLOSE_RATE, label + " zoom-in rate", "%.2f/s at %.2f s" % [closing, at * dt])
			_check(lost == 0, label + " survivors framed", "%d fighter-ticks lost" % lost)


# KO'd with sprawled limbs at a plane, or well past it (over the sea the water
# decides, not the plane). Turning into a KO'd body must not move the shot at once.
func _late_ko(count: int) -> void:
	# Every stage KOs at its plane; Whale's side limit is moving out to sea.
	var cases := [["side", 0.0], ["pit", 0.0]]
	if tag == "whale_restaurant":
		cases.append_array([["side", 1.5], ["side", 3.0], ["side", 12.0]])
	for row: Array in cases:
		for sprawl: float in [0.0, 1.0]:
			_make(count)
			var label := "late KO %dP %s +%.1f m, limb %.0f m out" % [count, row[0], row[1], sprawl]
			var victim: Rig = fighters[count - 1]
			var falling: bool = row[0] == "pit"
			var p := _home((count - 1) * 1.0) if falling else _home(edge - 3.0)
			var v := Vector3(0, -4, 0) if falling else Vector3(15, 0, 0)
			var limb := Vector3(0, -sprawl, 0) if falling else Vector3(sprawl, 0, 0)
			victim.place(p)
			_settle(3.0)
			victim.grounded = false
			var dead_for := 0.0
			var worst := 0.0
			var worst_at := 0.0
			# No cut hides the refill: reference returns one fighter into a live shot.
			while dead_for < RESPAWN_SECONDS:
				p += v * dt
				if falling or victim.health <= 0:
					v.y -= 9.8 * dt
				victim.place(p)
				for body: RigidBody3D in victim.bodies.values():
					body.global_position += limb
				if victim.health > 0 and (p.y < pit if falling else p.x - origin > edge + float(row[1])):
					victim.health = 0
					victim.impact.emit(true)
				var previous := cam.global_position
				_tick()
				if victim.health <= 0:
					dead_for += dt
					var step := cam.global_position.distance_to(previous)
					if step > worst:
						worst = step
						worst_at = dead_for
			_check(worst <= MAX_SPEED * dt, label + " camera step", "%.3f m, %.2f s after the KO" % [worst, worst_at])


# The mark a stage offers furthest from a point, as glade_match.gd picks it.
func _far_mark(from: Vector3) -> Vector3:
	var best := Vector3.INF
	for i in 4:
		var mark := stage.get_node_or_null("SpawnP%d" % (i + 1)) as Node3D
		if mark and (not best.is_finite() or mark.global_position.distance_to(from) > best.distance_to(from)):
			best = mark.global_position
	return best


# KO, wait, drop-in and landing in one take. The returning fighter is in the
# picture from the first tick (B 79.8 s, M 106.8-108.3 s) and the lens never jumps.
# "survivor" also beats the last fighter standing while the shot is opening.
func _refill(count: int) -> void:
	for wait: float in [RESPAWN_SECONDS, DODGEBALL_SECONDS]:
		for kind: String in ["side", "pit", "deck", "survivor"]:
			for right: bool in [false, true]:
				_make(count)
				var label := "%dP %s refill after %.1f s, survivor %s" % [count, kind, wait, "right" if right else "left"]
				var victim: Rig = fighters[count - 1]
				var stand := stage.get_node("SpawnP2" if right else "SpawnP1") as Node3D
				for k in count - 1:
					fighters[k].place(stand.global_position + Vector3(k * (-1.2 if right else 1.2), BELT, 0))
				var p := fighters[0].global_position
				var v := Vector3(3, 4, 0)
				if kind == "side":
					p = _home(edge - 3.0)
					v = Vector3(15, 0, 0)
				elif kind == "pit":
					p = _home((count - 1) * 1.0)
					v = Vector3(0, -4, 0)
				victim.place(p)
				_settle(3.0)
				victim.grounded = false
				# Ring-outs fly or fall to their plane first, as in _late_ko.
				for i in 10 * hz:
					if kind == "side" and p.x - origin > edge or kind == "pit" and p.y < pit or kind in ["deck", "survivor"]:
						break
					if kind == "pit":
						v.y -= 9.8 * dt
					p += v * dt
					victim.place(p)
					_tick()
				victim.health = 0
				victim.impact.emit(true)
				var mark := _far_mark(fighters[0].global_position)
				var total := roundi(wait * hz)
				var lead := roundi(cam.EXPECT_SECONDS * hz)
				var back: Rig
				var worst := 0.0
				var at := 0
				var lost := 0
				for i in total + 2 * hz:
					if i == total - lead:
						cam.expect(count - 1, mark, DROP)
					if kind == "survivor" and i == total - lead / 2:
						for k in count - 1:
							fighters[k].health = 0
							fighters[k].impact.emit(true)
					if i == total:
						back = Rig.new()
						stage.add_child(back)
						p = mark + Vector3.UP * (BELT + DROP)
						v = Vector3.ZERO
						back.grounded = false
						fighters[count - 1] = back
						victim.free()
						var list: Array = []
						list.append_array(fighters)
						cam.set_fighters(list)
						cam.arrived(count - 1)
					v.y -= 9.8 * dt
					p += v * dt
					if back:
						if p.y <= mark.y + BELT:
							p.y = mark.y + BELT
							v = Vector3.ZERO
							back.grounded = true
						back.place(p)
					else:
						if kind == "deck" or kind == "survivor":
							if p.y < stand.global_position.y + 0.3:
								p.y = stand.global_position.y + 0.3
								v = Vector3.ZERO
						victim.place(p)
					var previous := cam.global_position
					_tick()
					# The KO shot itself is covered by _ko, _ring_out and _late_ko.
					if i >= total - lead:
						var step := cam.global_position.distance_to(previous)
						if step > worst:
							worst = step
							at = i - total
					if back and not _framed(back):
						lost += 1
				_check(worst <= MAX_SPEED * dt, label + " camera step", "%.3f m, %.2f s from the refill" % [worst, at * dt])
				_check(lost == 0, label + " returning fighter framed", "%d ticks lost" % lost)


# 2P deck drops: straight, drifting apart past the duel range (4.1 H), and
# struck into a launch on the way down. Smooth, and nobody is lost from the shot.
func _drops() -> void:
	for kind: String in ["straight", "drift", "launch"]:
		for vy: float in [0.0, -6.0]:
			_make(2)
			var label := "2P %s drop, %.0f m/s down" % [kind, -vy]
			var mover: Rig = fighters[1]
			fighters[0].place(_home(-3.0))
			var p := _home(2.0, 8.0)
			mover.place(p)
			_settle(4.0)
			mover.grounded = false
			var v := Vector3(5.0 if kind == "drift" else 0.0, vy, 0)
			var worst := 0.0
			var at := 0.0
			var lost := [0, 0]
			for i in 3 * hz:
				if kind == "launch" and i == roundi(0.35 * hz):
					v = Vector3(5, 7, 0)
					mover.knocked_down = true
					mover._hit_state = ActiveRagdollFighter.HitTier.LAUNCH
					mover.impact.emit(false)
				v.y -= 9.8 * dt
				p += v * dt
				if p.y <= floor_y + 1.0:
					p.y = floor_y + 1.0
					v = Vector3.ZERO
					mover.grounded = true
					mover.knocked_down = false
				mover.place(p)
				var previous := cam.global_position
				_tick()
				var step := cam.global_position.distance_to(previous)
				if step > worst:
					worst = step
					at = i * dt
				for k in 2:
					lost[k] += 0 if _visible(fighters[k].global_position) else 1
			_check(worst <= MAX_SPEED * dt, label + " camera step", "%.3f m at %.2f s" % [worst, at])
			_check(lost[0] == 0, label + " survivor framed", "%d ticks lost" % lost[0])
			_check(lost[1] * dt <= 0.1, label + " faller framed", "%.2f s off screen" % (lost[1] * dt))


# A fighter walks down from his partner's deck, steps off 1.8 m under him and
# falls 3.2 m at the match gravity (20 m/s2), as the player does in Survival on
# City Park (camera_challenges_test at 120 Hz). The lens cannot open that fast,
# so the picture goes down with him: both stay in the picture, the faller from
# head to soles.
func _step_off() -> void:
	for side: float in [-1.0, 1.0]:
		_make(2)
		var label := "2P step off a deck under the partner, to the %s" % ("right" if side > 0.0 else "left")
		var mover: Rig = fighters[1]
		fighters[0].place(_home(-4.4 * side, 6.0))
		var p := _home(-3.3 * side, 5.75)
		mover.place(p)
		_settle(3.0)
		var walk := roundi(0.75 * hz)
		var v := Vector3(4.4 * side, -2.07, 0)
		var worst := 0.0
		var lost := [0, 0]
		for i in walk + 2 * hz:
			if i == walk:
				mover.grounded = false
				v = Vector3(4.0 * side, -2.8, 0)
			if not mover.grounded:
				v.y -= 20.0 * dt
			if i < walk or not mover.grounded:
				p += v * dt
				if p.y <= floor_y + 1.0:
					p.y = floor_y + 1.0
					mover.grounded = true
				mover.place(p)
			var previous := cam.global_position
			_tick()
			worst = maxf(worst, cam.global_position.distance_to(previous))
			lost[0] += 0 if _framed(fighters[0]) else 1
			lost[1] += 0 if _framed(mover) and _visible(mover.bodies.Foot.global_position) else 1
		_check(worst <= MAX_SPEED * dt, label + " camera step", "%.3f m in one tick" % worst)
		_check(lost[0] == 0, label + " partner framed", "%d ticks lost" % lost[0])
		_check(lost[1] == 0, label + " faller framed from head to soles", "%d ticks lost" % lost[1])


# Two KOs less than one release (1.5 s) apart, at every phase of the first.
func _double_ko(count: int) -> void:
	for gap: float in [0.1, 0.3, 0.6, 0.85, 1.2]:
		_make(count)
		_settle(3.0)
		var worst := 0.0
		for i in 3 * hz:
			for k in 2:
				if i == roundi(gap * hz) * k:
					fighters[k].health = 0
					fighters[k].impact.emit(true)
			var previous := cam.global_position
			_tick()
			worst = maxf(worst, cam.global_position.distance_to(previous))
		_check(worst <= MAX_SPEED * dt, "double KO %dP %.2f s apart" % [count, gap],
				"%.3f m in one tick" % worst)


# A live body past the ring-out planes (thrown out, not yet scored) must not
# drag the shot off the stage or lose the fighters still in play.
func _ring_out(count: int) -> void:
	for side: float in [-1.0, 1.0]:
		for dist: float in [3.0, 30.0, 1000.0]:
			_make(count)
			_settle(2.0)
			var label := "live ring-out %dP %+d %.0f m" % [count, int(side), dist]
			# Fly out at MAX_SPEED's 15 m/s launch, then on; the far cases finish by teleport.
			var worst := 0.0
			for i in 4 * hz:
				var x := minf(absf(fighters[0].global_position.x - origin) + 15.0 * dt, edge + dist)
				var jumped := x > edge + 20.0
				if jumped:
					x = edge + dist
				fighters[0].place(_home(side * x))
				var previous := cam.global_position
				_tick()
				if not jumped:
					worst = maxf(worst, cam.global_position.distance_to(previous))
			_check(worst <= MAX_SPEED * dt, label + " camera step", "%.3f m in one tick" % worst)
			_check(_finite() and cam.global_position.z <= cam.max_distance + 0.001, label + " bounded")
			_check(absf(cam.global_position.x - origin) <= edge + 0.05, label + " camera inside kill_x",
					"camera x %.2f, edge %.2f" % [cam.global_position.x - origin, edge])
			for i in range(1, count):
				_check(_framed(fighters[i]), label + " P%d framed" % (i + 1), _where(fighters[i]))
	_make(count)
	_settle(2.0)
	fighters[0].place(Vector3(origin, pit - 30.0, 0))
	_settle(3.0)
	_check(cam.global_position.y >= pit - 0.05, "live pit fall %dP camera above kill_y" % count,
			"camera y %.2f, pit %.2f" % [cam.global_position.y, pit])


# ---- 4. winner hold (F4) ---------------------------------------------------

func _winner(count: int) -> void:
	for pose: String in ["close", "wide", "jump", "launch"]:
		_make(count)
		var label := "winner %dP %s" % [count, pose]
		if pose == "wide":
			for i in count:
				fighters[i].place(_home(lerpf(-0.9, 0.9, float(i) / (count - 1)) * edge))
		_settle()
		if pose == "jump" or pose == "launch":
			var mover := fighters[count - 1]
			var rig: Rig = mover
			mover.grounded = false
			if pose == "launch":
				mover.knocked_down = true
				rig._hit_state = ActiveRagdollFighter.HitTier.LAUNCH
				mover.impact.emit(false)
			var p := mover.global_position
			var v := Vector3(9.0, 12.0, 0) if pose == "launch" else Vector3(0, 8.0, 0)
			for i in roundi(0.4 * hz):
				v.y -= 9.8 * dt
				p += v * dt
				mover.place(p)
				_tick()
		var before: Array[bool] = []
		for f: Fighter in fighters:
			before.append(_framed(f))
			if pose == "close" or pose == "wide":
				_check(before[-1], label + " precondition framed", _where(f))
		var depth := cam.global_position.z
		cam.hold_winner()
		# 1 mm: zoom-in may be refused but must never become a zoom-out.
		_check(cam.global_position.z <= depth + 0.001, label + " never zooms out",
				"%.3f -> %.3f m" % [depth, cam.global_position.z])
		for i in count:
			if before[i]:
				_check(_framed(fighters[i]), label + " P%d stays framed" % (i + 1), _where(fighters[i]))
		var held := cam.global_position
		_tick(hz / 2)
		_check(cam.global_position.is_equal_approx(held) and _finite(), label + " held")


# ---- 4b. end shot on the winner --------------------------------------------

# Reference closes on the winner when a match ends: no cut, no step in the zoom
# (4RphqKqOZOE 71.47-72.91 s; cOZJkHw1MEw 255.9-257.6 s; 5bfIZyc1oE0
# 346.9-348.4 s), then the picture stays (4RphqKqOZOE 72.907-73.374 s).
func _end_shot(count: int) -> void:
	var size := cam.get_viewport().get_visible_rect().size
	for pose: String in ["close", "wide", "jump", "launch", "ko"]:
		_make(count)
		var label := "end shot %dP %s" % [count, pose]
		if pose == "wide":
			for i in count:
				fighters[i].place(_home(lerpf(-0.9, 0.9, float(i) / (count - 1)) * edge))
		_settle()
		var winner := fighters[0]
		var mover := fighters[count - 1]
		var p := mover.global_position
		var v := Vector3.ZERO
		if pose == "jump" or pose == "launch" or pose == "ko":
			var rig: Rig = mover
			mover.grounded = false
			v = Vector3(0, 8.0, 0)
			if pose != "jump":
				mover.knocked_down = true
				rig._hit_state = ActiveRagdollFighter.HitTier.LAUNCH
				mover.impact.emit(false)
				v = Vector3(9.0, 12.0, 0)
			if pose == "ko":
				# The last KO ends the match.
				mover.health = 0
		var shown := _framed(winner)
		var start := cam.global_position
		cam.close_on([winner])
		var previous := start
		var worst := 0.0
		var first := 0.0
		# A last KO eases the shot as every KO does; give it its time.
		for i in roundi((2.6 if pose == "ko" else 1.5) * hz):
			if v != Vector3.ZERO:
				v.y -= 9.8 * dt
				p += v * dt
				mover.place(p)
			_tick()
			var step := cam.global_position.distance_to(previous)
			if i == 0:
				first = step
			worst = maxf(worst, step)
			previous = cam.global_position
			if shown:
				_check(_framed(winner), label + " winner stays framed", _where(winner))
			_check(_finite(), label + " finite")
		# A spring that starts from rest covers at most omega^2 dt^2 / 2 of its
		# way in the first tick: 1.6% at 60 Hz. The old punch-in was 16.7%.
		var travel := cam.global_position.distance_to(start)
		_check(first <= 0.02 * travel * pow(60.0 * dt, 2.0) + 0.002, label + " no step on the end tick",
				"%.3f m of %.2f m" % [first, travel])
		var limit := maxf(MAX_SPEED, _glide(cam.global_position - start) * 1.05) * dt
		_check(worst <= limit, label + " camera step", "%.3f m in one tick, limit %.3f m" % [worst, limit])
		var belt := cam.unproject_position(winner.global_position) / size
		_check(absf(belt.x - 0.5) < 0.03, label + " winner in the middle", _where(winner))
		_check(cam.global_position.z < cam.min_distance - 2.0 and cam.global_position.z > ArenaCamera.H / (0.43 * 0.6306) - 0.05,
				label + " close shot", "%.2f m" % cam.global_position.z)
		cam.hold_winner()
		var held := cam.global_position
		winner.place(winner.global_position + Vector3(1.0, 0, 0))
		_tick(hz / 2)
		_check(cam.global_position.is_equal_approx(held) and _finite(), label + " held")
		# The next round has the whole cast again.
		for f: Fighter in fighters:
			f.health = 100
		for i in count:
			fighters[i].place(_home((i - (count - 1) * 0.5) * 2.0))
			fighters[i].grounded = true
			fighters[i].knocked_down = false
		_reset()
		_settle(2.0)
		for i in count:
			_check(_framed(fighters[i]), label + " P%d framed in the next round" % (i + 1), _where(fighters[i]))


# ---- 5. pause --------------------------------------------------------------

func _pause() -> void:
	# [name, ticks of motion before the pause, in seconds]
	for row: Array in [["walk", 0.3], ["launch ramp", 0.04], ["landing ramp", 0.7], ["drop", 0.3], ["ko", 0.1]]:
		for count: int in [2, 4]:
			_make(count)
			var kind: String = row[0]
			var seconds: float = row[1]
			var label := "pause %dP %s" % [count, kind]
			var mover := fighters[count - 1]
			var rig: Rig = mover
			_settle(3.0)
			var p := mover.global_position
			var v := Vector3(8.0, 0, 0)
			if kind == "launch ramp" or kind == "landing ramp":
				mover.knocked_down = true
				mover.grounded = false
				rig._hit_state = ActiveRagdollFighter.HitTier.LAUNCH
				mover.impact.emit(false)
				v = Vector3(6.0, 12.0, 0)
			elif kind == "drop":
				mover.grounded = false
				v = Vector3(2.0, -6.0, 0)
			elif kind == "ko":
				mover.health = 0
				mover.impact.emit(true)
			for i in maxi(1, roundi(seconds * hz)):
				# The landing case stops the launch at 0.5 s, then pauses mid ramp-out.
				if kind == "landing ramp" and i == roundi(0.5 * hz):
					mover.knocked_down = false
					mover.grounded = true
					v = Vector3.ZERO
				if kind == "launch ramp" or (kind == "landing ramp" and mover.knocked_down):
					v.y -= 9.8 * dt
				p += v * dt
				mover.place(p)
				_tick()
			var held := cam.global_position
			var moved := 0.0
			for i in 10:
				cam._physics_process(0.0)
				moved = maxf(moved, cam.global_position.distance_to(held))
			_check(moved <= PIXEL and _finite(), label + " dt=0 holds still", "moved %.3f m" % moved)
			held = cam.global_position
			_tick()
			var step := cam.global_position.distance_to(held)
			_check(step <= MAX_SPEED * dt, label + " resumes without a jump", "%.3f m" % step)


# ---- 6. rate independence (F3) ---------------------------------------------

func _rates() -> void:
	for scene_name: String in ["2P blend band", "2P launch", "3P KO", "4P roam"]:
		var a := _trace(scene_name, 60)
		var b := _trace(scene_name, 120)
		var worst := 0.0
		var at := 0
		for i in a.size():
			var d := a[i].distance_to(b[i])
			if d > worst:
				worst = d
				at = i
		var first := 0
		while first < a.size() - 1 and a[first].distance_to(b[first]) < 0.04:
			first += 1
		_check(worst < 0.08, "rate %s 60/120" % scene_name, "%.3f m at t=%.2f s: %s vs %s; over 4 cm from t=%.2f s: %s vs %s" % [
				worst, (at + 1) / 60.0, a[at], b[at], (first + 1) / 60.0, a[first], b[first]])


# Sampled every 1/60 s; positions are pure functions of t.
func _trace(kind: String, rate: int) -> PackedVector3Array:
	var count := 4 if kind.begins_with("4P") else (3 if kind.begins_with("3P") else 2)
	_make(count)
	var step := 1.0 / rate
	for i in rate * 3:
		cam._physics_process(step)
	var out := PackedVector3Array()
	var sub := rate / 60
	for i in range(1, rate * 4 + 1):
		var t := float(i) / rate
		if kind == "2P blend band":
			# Spacing sweeps the 3.5-4.1 H partial-blend range and beyond.
			var half := (3.8 + 0.6 * sin(t * 1.7)) * H * 0.5
			fighters[0].place(_home(-half))
			fighters[1].place(_home(half))
		elif kind == "2P launch":
			var mover := fighters[1]
			var rig: Rig = mover
			var air := t - 0.5
			# Events land at the start of the same 1/60 s interval at both rates.
			if i == rate / 2 - sub + 1:
				mover.knocked_down = true
				mover.grounded = false
				rig._hit_state = ActiveRagdollFighter.HitTier.LAUNCH
				mover.impact.emit(false)
			if air >= 0.0 and air < 1.6:
				mover.place(_home(1.0 + 3.0 * air, 1.0 + 7.84 * air - 4.9 * air * air))
			if i == roundi(2.1 * 60) * sub - sub + 1:
				mover.knocked_down = false
				mover.grounded = true
		elif kind == "3P KO":
			if i == rate / 2 - sub + 1:
				fighters[2].health = 0
				fighters[2].impact.emit(true)
			fighters[0].place(_home(-2.0 - 2.0 * sin(t)))
			fighters[1].place(_home(2.0 * sin(t * 1.3)))
		else:
			for k in count:
				fighters[k].place(_home((k - 1.5) * 2.0 + 2.0 * sin(t * (0.8 + 0.2 * k)), 1.0 + 0.5 * (1.0 + sin(t * 2.0 + k))))
		cam._physics_process(step)
		if i % sub == 0:
			out.append(cam.global_position)
	return out


# ---- 7. fast reversals -----------------------------------------------------

func _pose(count: int, spread: float) -> void:
	for k in count:
		var u := lerpf(-1.0, 1.0, float(k) / (count - 1))
		fighters[k].place(_home(u * spread))


func _reversals(count: int) -> void:
	var cluster := 0.8
	var wide := edge * 0.9
	var reference := {}
	for spread: float in [cluster, wide]:
		# Walk out from a settled cluster: a cut straight onto a wide pair keeps
		# the opening's tighter side padding by design.
		_make(count)
		_pose(count, cluster)
		_settle(4.0)
		_pose(count, spread)
		_settle(8.0)
		reference[spread] = cam.global_position
	for freq: int in [1, 3, 5, 10]:
		# Largest swing a fighter can make: 15 m/s, the launch speed used above.
		var swing := minf(wide - cluster, 2.0 * 15.0 / (TAU * freq))
		_make(count)
		_pose(count, cluster + swing)
		_settle(4.0)
		var finite := true
		var worst := 0.0
		var previous := cam.global_position
		for i in 2 * hz:
			_pose(count, cluster + swing * (0.5 + 0.5 * cos(TAU * freq * i * dt)))
			_tick()
			finite = finite and _finite()
			worst = maxf(worst, cam.global_position.distance_to(previous))
			previous = cam.global_position
		var label := "reversal %dP %d Hz" % [count, freq]
		_check(finite, label + " finite")
		_check(worst <= MAX_SPEED * dt, label + " step", "%.3f m > %.3f m" % [worst, MAX_SPEED * dt])
		for spread: float in [cluster, wide]:
			var name := "cluster" if spread == cluster else "wide"
			_pose(count, spread)
			_settle(5.0)
			var rest := cam.global_position
			var want: Vector3 = reference[spread]
			# Largest zoom dead band is 5% of depth; 6% adds spring residue.
			_check(absf(rest.z - want.z) <= want.z * 0.06, label + " no stuck zoom " + name,
					"depth %.2f m, fresh settle %.2f m" % [rest.z, want.z])
			var moved := 0.0
			for i in hz:
				_tick()
				moved = maxf(moved, cam.global_position.distance_to(rest))
			# 2 mm over a second is invisible; any oscillation exceeds it.
			_check(moved < 0.002, label + " still " + name, "moved %.4f m" % moved)


# ---- no impact shake (audit row 24) ----------------------------------------

# Reference has no impact shake: research/motion/camera_impact_shake/study.md finds
# a fast residual under 1 px at 720p (largest 0.96 px, baselines 0.08-0.38 px)
# with "No stable oscillator or exponential decay". Hits, slams and wall
# contacts must leave a settled picture exactly where it is.
func _no_shake() -> void:
	for count: int in [2, 4]:
		_make(count)
		_settle()
		var rest := cam.global_position
		var moved := 0.0
		# Ten hits in the second at either rate; nobody is KO'd.
		var every := hz / 10
		for i in hz:
			if i % every == 0:
				var struck := fighters[i / every % count]
				struck.health -= 6 if i / every % 2 == 0 else 14
				struck.impact.emit(false)
				struck.combat_cue.emit(&"slam", struck.global_position)
				struck.combat_cue.emit(&"wall_slam", struck.global_position)
			_tick()
			moved = maxf(moved, cam.global_position.distance_to(rest))
		# 0.5 mm is 0.06 px at 720p and 10 m; the removed kicks were 0.2-0.95 px.
		_check(moved < 0.0005 and _finite(), "no impact shake %dP" % count, "moved %.4f m" % moved)


# ---- 2. openings (F2, F8, F9) ----------------------------------------------

func _arena(name: String, count: int, mode: String) -> Node:
	var arena = MATCH.instantiate()
	arena.player_count = count
	arena.mode_name = mode
	if name != "glade":
		arena.select_stage(load("res://scenes/stages/%s.tscn" % name))
	await physics_frame
	root.add_child(arena)
	return arena


func _opening(name: String, count: int, mode: String) -> void:
	var arena = await _arena(name, count, mode)
	var lens: ArenaCamera = arena.camera
	var label := "opening %dP %s" % [count, mode]
	var previous := lens.global_position
	await physics_frame
	_check(arena.sim_tick == 1, label + " sampled exactly one tick", "sim_tick %d" % arena.sim_tick)
	var step := lens.global_position.distance_to(previous)
	_check(step <= OPEN_STEP and lens.global_position.is_finite(), label + " first tick is a spring step",
			"%.3f m (depth %.3f -> %.3f)" % [step, previous.z, lens.global_position.z])
	# Release the authored hold, if any, and watch the reveal.
	lens.hold_opening = false
	var worst := 0.0
	var at := 0
	previous = lens.global_position
	var start := previous
	for i in hz:
		await physics_frame
		var d := lens.global_position.distance_to(previous)
		previous = lens.global_position
		if d > worst:
			worst = d
			at = i
	# The wide establishing shots dolly in 15-25 m. A critically damped spring from
	# rest peaks at D * omega / e: zoom 4.2 in and 8.4 out, pan and lift 10.8.
	var limit := maxf(RELEASE_SPEED, _glide(previous - start)) * dt
	_check(worst <= limit, label + " no pop in first second",
			"%.3f m > %.3f m at tick %d, moved %.2f m" % [worst, limit, at, start.distance_to(previous)])
	# A round cut inside the same match behaves the same as the first one.
	arena._spawn_pair()
	previous = lens.global_position
	await physics_frame
	step = lens.global_position.distance_to(previous)
	_check(step <= OPEN_STEP, label + " respawn first tick",
			"%.3f m (depth %.3f -> %.3f)" % [step, previous.z, lens.global_position.z])
	arena.free()


func _double_opening() -> void:
	var arena = await _arena("glade", 4, "Deathmatch")
	var lens: ArenaCamera = arena.camera
	await process_frame
	var mode := lens.physics_interpolation_mode
	lens.frame_opening()
	lens.frame_opening()
	await physics_frame
	await physics_frame
	_check(lens.physics_interpolation_mode == mode, "double frame_opening restores interpolation",
			"%d -> %d" % [mode, lens.physics_interpolation_mode])
	arena.free()


# ---- 8. pit ring-out through the mode (F5) ---------------------------------

func _pit(name: String) -> void:
	var arena = await _arena(name, 2, "Deathmatch")
	var lens: ArenaCamera = arena.camera
	for i in hz / 2:
		await physics_frame
	var victim = arena.fighters[1]
	var seen: Array[bool] = []
	victim.impact.connect(func(knockout: bool) -> void: seen.append(knockout))
	# A body dropped through a solid floor is a tunnelling fault and gets rescued,
	# so leave by the side. Past kill_x is out on a closed stage. An open one
	# (Whale, Hideout) lets a flight go on there: only the fall below it decides.
	var stage_node: Node3D = arena.stage
	var edge: float = stage_node.kill_x
	if not stage_node.has_method("is_out_of_bounds"):
		edge *= stage_node.global_basis.x.length()
	var out: float = stage_node.global_position.x + edge + 0.2 - victim.pelvis.global_position.x
	_shift_body(victim, Vector3(out, 0, 0))
	if &"OPEN_LIMIT" in stage_node or &"SEA_LIMIT" in stage_node:
		for i in 2:
			await physics_frame
		_check(victim.health == 100, "open side is not a KO in the air")
		# Just below the mode's -2 H ring-out line.
		_shift_body(victim, Vector3(0, -2.0 * H - 0.2 - victim.pelvis.global_position.y, 0))
	# Compose the shot around the moved body before time resumes. The jump is
	# the test's own teleport, not a motion the game can produce.
	lens.hold_opening = false
	for i in 4 * hz:
		lens._physics_process(dt)
	var survivor = arena.fighters[0]
	var size := lens.get_viewport().get_visible_rect().size
	var previous := lens.global_position
	var worst := 0.0
	var lost := 0
	var returned := -1
	var announced := -1
	var composed := lens.global_position
	var alone := Vector3.INF
	var delay: int = arena._respawn_delay()
	# The match returns the KO'd fighter alone after its respawn delay (3.0 s;
	# reference 5bfIZyc1oE0 76.68 -> 79.68 s and 124.16 -> 127.16 s). It tells the
	# camera the mark of the return one second before (ArenaCamera.expect).
	for i in delay + hz / 2:
		var stood: Vector3 = survivor.pelvis.global_position
		await physics_frame
		if arena.fighters[1] != victim:
			returned = i
			_check(arena.fighters[0] == survivor and survivor.health > 0
					and survivor.pelvis.global_position.distance_to(stood) < 0.05,
					"pit respawn leaves the survivor as he is",
					"moved %.3f m" % survivor.pelvis.global_position.distance_to(stood))
			break
		if announced < 0 and 1 in arena._respawn_marks:
			announced = i
		if announced < 0:
			alone = lens.global_position
		worst = maxf(worst, lens.global_position.distance_to(previous))
		previous = lens.global_position
		var uv := lens.unproject_position(survivor.pelvis.global_position) / size
		lost += 0 if Rect2(0, 0, 1, 1).has_point(uv) else 1
	_check(seen.count(true) == 1, "pit emits exactly one impact(true)", "got %s" % str(seen))
	_check(worst <= MAX_SPEED * dt, "pit KO camera step", "%.3f m > %.3f m" % [worst, MAX_SPEED * dt])
	_check(lost == 0, "pit KO camera stays on the survivor", "%d ticks out of the frame" % lost)
	# The dead fighter is no target: until the match announces the return, the
	# shot closes on the survivor alone, whatever became of the body. Reference
	# reframes in about two seconds (5bfIZyc1oE0 114.8-117.0 s). The match leaves
	# two seconds, in which the lens covers 94% of the way from the shot that the
	# teleport composed.
	_check(announced > 0, "pit KO: the match announces the return to the camera", "tick %d" % announced)
	var way := maxf(0.0, composed.z - lens.min_distance)
	_check(absf(alone.z - lens.min_distance) < 0.05 + 0.08 * way,
			"pit KO shot is the survivor's alone before the return is announced",
			"lens %.2f m, alone %.2f m, at the KO %.2f m, body %s" % [alone.z, lens.min_distance, composed.z,
			str(victim.pelvis.global_position) if is_instance_valid(victim) else "freed"])
	_check(returned >= delay - 2 and returned <= delay + 2, "pit KO fighter returns after the respawn delay",
			"tick %d, delay %d" % [returned, delay])
	# No cut on the return (reference 5bfIZyc1oE0 75-81 s): the shot has opened to
	# the mark, the fighter is in the picture from his first tick (5bfIZyc1oE0
	# 79.8 s, cOZJkHw1MEw 106.8-108.3 s), and the survivor is held all the way.
	var first := lens.global_position.distance_to(previous)
	worst = first
	previous = lens.global_position
	lost = 0
	var back = arena.fighters[1]
	var absent := 0 if Rect2(0, 0, 1, 1).has_point(lens.unproject_position(back.pelvis.global_position) / size) else 1
	for i in hz:
		await physics_frame
		worst = maxf(worst, lens.global_position.distance_to(previous))
		previous = lens.global_position
		var uv := lens.unproject_position(survivor.pelvis.global_position) / size
		lost += 0 if Rect2(0, 0, 1, 1).has_point(uv) else 1
		uv = lens.unproject_position(back.pelvis.global_position) / size
		absent += 0 if Rect2(0, 0, 1, 1).has_point(uv) else 1
	# The springs take the shot out to the fighter from rest.
	var limit := maxf(MAX_SPEED, _glide(lens.global_position - alone) * 1.05) * dt
	_check(first <= OPEN_STEP, "pit respawn is no cut", "%.3f m on the respawn tick" % first)
	_check(worst <= limit, "pit respawn camera step", "%.3f m > %.3f m" % [worst, limit])
	_check(lost == 0, "pit respawn keeps the survivor in the frame", "%d ticks out" % lost)
	_check(absent == 0, "pit respawn has the fighter in the picture from his first tick", "%d ticks out" % absent)
	for f in arena.fighters:
		var uv := lens.unproject_position(f.pelvis.global_position) / size
		_check(Rect2(0, 0, 1, 1).has_point(uv), "pit respawn frames both fighters after a second", str(uv))
	arena.free()


func _shift_body(fighter: Node3D, shift: Vector3) -> void:
	for part: RigidBody3D in fighter.bodies.values():
		part.global_position += shift
		part.linear_velocity = Vector3.ZERO
		part.reset_physics_interpolation()


# KOTH leaves the hill out of the shot, and each marker sits over the drawn head.
func _presentation() -> void:
	var arena = await _arena("glade", 2, "King of the Hill")
	_check(not arena.mode.focus.is_empty() and arena.camera.objectives.is_empty(), "KOTH does not frame the hill")
	for i in hz / 2:
		await physics_frame
	await process_frame
	arena._process(0.0)
	for i in 2:
		var head: Node3D = arena.fighters[i].bodies.Head
		var above := head.get_global_transform_interpolated().origin + Vector3.UP * 0.55
		var gap: float = (arena.hud._markers[i + 1] as Vector2).distance_to(arena.camera.unproject_position(above))
		_check(gap < 0.5, "marker P%d on the drawn head" % (i + 1), "%.2f px off" % gap)
	arena.free()


# ---- solo tracking (F13) ---------------------------------------------------

func _solo(row: int, name: String) -> void:
	tag = name
	var solo = SOLO.instantiate()
	solo.start_mode = row
	await physics_frame
	root.add_child(solo)
	var lens: Camera3D = solo.arena.camera
	var previous := lens.global_position
	await physics_frame
	var step := lens.global_position.distance_to(previous)
	_check(step <= OPEN_STEP, "solo opening first tick", "%.3f m" % step)
	_check(lens.global_basis.is_equal_approx(Basis.IDENTITY), "solo lens basis is identity",
			"scale %s" % str(lens.global_basis.get_scale()))
	solo.queue_free()
	await physics_frame
	await physics_frame
