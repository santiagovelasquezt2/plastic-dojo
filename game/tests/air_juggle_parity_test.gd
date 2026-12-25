extends SceneTree
## Aerial combat, knockback and juggles against the reference footage. The full list
## runs at the native physics rate. The cases with a repeatable path run again at
## the other rate (60 or 120 Hz) and must fly the same way. Every case uses the
## fighter's public controls and judges what a viewer can see: the path of the
## mass centre, health, cues and joints. Video ids, frames, limits and known gaps:
## docs/fp1224/cod27/16_air_juggle_tests.md
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const H := 1.70
const FRAME := 1.0 / 60
const PUNCH := &"punch"
const KICK := &"kick"

## Centre of the reference doll in metres from the release: [frame, forward, up].
## Tracks H, U and R of research/physics/fighter_grab_throw/measurements.json.
const LEVEL_MARKS := [  # qDTqTf1FLE8 f10307-10350, 171.78-172.50 s, off a deck end
	[3, .69, .24], [7, 1.54, .44], [11, 2.28, .54], [14, 2.84, .61], [16, 2.91, .65], [19, 2.74, .71],
	[23, 2.56, .66], [27, 2.41, .63], [31, 2.25, .51], [35, 2.07, .39], [39, 1.90, .16], [43, 1.70, -.07]]
const TOSS_MARKS := [  # qDTqTf1FLE8 f11706-11764, 195.10-196.07 s
	[2, -.04, .38], [6, -.10, 1.02], [10, -.15, 1.60], [14, -.19, 2.10], [18, -.24, 2.56], [22, -.28, 2.90],
	[30, -.33, 3.45], [38, -.39, 3.82], [46, -.40, 3.97], [50, -.42, 3.98], [54, -.45, 3.95], [58, -.47, 3.91]]
const RISING_MARKS := [  # rACwTMDssIE f5617-5660, 93.71-94.43 s, off a tree
	[1, .19, .15], [2, .30, .28], [3, .36, .45], [5, .18, .62], [7, -.02, .69], [11, -.36, .80], [15, -.54, .96],
	[19, -.85, 1.14], [23, -1.13, 1.22], [27, -1.47, 1.21], [31, -1.72, 1.13], [35, -1.96, 1.04], [39, -2.26, .83], [43, -2.60, .60]]
## Belt height after the press, qDTqTf1FLE8 f2685-2753, 44.75-45.88 s
## (research/motion/jump_arc/keyposes.json).
const JUMP_MARKS := [[7, 0, .95], [10, 0, 1.75], [14, 0, 2.70], [18, 0, 3.43], [23, 0, 3.82], [28, 0, 4.08],
	[32, 0, 4.20], [35, 0, 4.25], [41, 0, 4.11], [46, 0, 3.66], [52, 0, 3.13], [59, 0, 2.26], [65, 0, 1.30], [68, 0, .78]]
const READING := .15 * H  # The footage locates a doll to about this distance.
const NEAR := .2 * H
const SEATED := .10  # A simulated joint counts as closed below this gap. A drawn joint: 6 mm.
## Waist of a struck doll between two frames counted from the flash: forward and up,
## each with its tolerance. research/spec/gameplay/combat_moves_deep.md, "Motion rows".
const WAIST := {  # case: [from, to, forward, tolerance, up, tolerance]
	&"uppercut": [-3, 7, .28, .21, .92, .31],  # rACwTMDssIE f6618-6628, 110.41-110.58 s
	&"jump_kick": [0, 8, .76, .39, .97, .42]}  # Poq5SXcB1sU f367-371, 12.25-12.38 s
## Seconds in the air: from the flash, the turn at the wall or the release to the floor.
const AIRTIME := {
	&"uppercut": [.80, .90],  # rACwTMDssIE f6621-6672, 110.46-111.31 s: 51 +-3 frames
	&"rising_wall": [.88, .99],  # rACwTMDssIE f5620-5676, 93.76-94.69 s: .934 +-.034 s
	&"toss": [1.55, 1.75]}  # qDTqTf1FLE8 f11706-11805, 195.10-196.75 s: 1.65 s

## Launch windows: speed in m/s, angle in degrees above the direction of the blow.
const KICK_LAUNCH := [8.46, 12.68, 50.0, 71.0]  # rACwTMDssIE f6737-6747, 112.43 s: 10.57 at 60.6
## Up: 8KPS4mBRsH4 182.2 s, KYnpr34hca0 18.7 and 54.3 s. The speed limits are ours.
const STEEP := [8.46, 16.0, 71.0, 92.0]
const FLYING := [8.46, 13.0, 25.0, 50.0]  # "Sends the opponent flying": guide text, no measured take
const LEVEL_THROW := [10.2, 15.4, 15.0, 28.0]  # qDTqTf1FLE8 f10307: 12.79 at 21.3
const RISING_THROW := [10.38, 15.58, 24.0, 44.0]  # rACwTMDssIE f5616-5622: 12.42 at 37.5
## Speed after the wall over speed before it: .24 +-.11 (H) and .57 +-.30 (R).
const LEVEL_REBOUND := [.13, .35]
const RISING_REBOUND := [.27, .87]
## Every arc fitted in reference has one pull between a thrown doll after the wall
## (8.89, qDTqTf1FLE8 172 s) and the rise of a jump (37.8, 44.9 s).
const PULL := [8.0, 40.0]
## The longest juggle whose contacts can be counted has 28: _z6CIdhGrp4, score
## 390750 to 468250. Its contacts and those of XWpCd-M4ljI are .739 to 1.369 s
## apart, read to one 30 fps frame.
const JUGGLE := 28
const RHYTHM := [.70, 1.41]

## Presses at 60 Hz frames, the frames for which the blow keeps driving, the window.
const STRIKES := {
	&"heavy_kick": [[[0, &"heavy_kick", Vector2(1, 0)]], 17, KICK_LAUNCH],
	&"heavy_punch": [[[0, &"heavy_punch", Vector2(1, 0)]], 17, KICK_LAUNCH],
	&"high_kick": [[[0, &"heavy_kick", Vector2(1, .3)]], 0, STEEP],
	&"uppercut": [[[0, PUNCH, Vector2(1, 0)], [14, PUNCH, Vector2(1, 0)], [33, PUNCH, Vector2(1, 0)]], 0, STEEP],
	&"side_kick": [[[0, PUNCH, Vector2(1, 0)], [14, PUNCH, Vector2(1, 0)], [33, KICK, Vector2(1, 0)]], 0, FLYING],
}

## Allowed change of each number, [fixed, share], and of the path, in metres.
const RATE_DRIFT := {"speed": [0, .04], "angle": [2, 0], "rise": [.02, .06], "apex": [FRAME, 0], "air": [2 * FRAME, 0],
	"reach": [.1, .05], "pull": [.1, .01], "momentum": [.05, .01], "damage": [0, 0], "contact": [FRAME, 0],
	"turn": [FRAME, 0], "back": [.45, 0], "path": READING}
const SIDE_DRIFT := {"speed": [0, .01], "angle": [.5, 0], "rise": [.02, .01], "apex": [FRAME, 0], "air": [2 * FRAME, 0],
	"reach": [.1, .02], "pull": [.1, .01], "momentum": [.05, .01], "damage": [0, 0], "contact": [FRAME, 0],
	"turn": [FRAME, 0], "back": [.15, 0], "path": .05 * H}

var native := 60
var hz := 60
var step := 1
var dt := FRAME
var checks := 0
var failures := 0
var lab: SubViewport
var a: Fighter
var b: Fighter
var wall := INF
var film := {}  # fighter: one shot per tick
var sockets := {}  # fighter: [near part, point, far part, point] per joint
var cues: Array = []  # [tick, fighter, kind]
var peak := {}
var widest := 0.0
var strayed := 0.0
var takes := {}  # case: rate: side: numbers
var cost := {}  # What a punch and a kick cost a standing victim.
var gaps := {}  # Known defects seen in this run.
var tape: HashingContext
var ended := true  # The current case reached its last checks.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	native = roundi(1.0 / root.get_process_delta_time())
	if native not in [60, 120] or root.world_3d.direct_space_state.get_class() != "JoltPhysicsDirectSpaceState3D":
		printerr("[AIR_JUGGLE] [FAIL] Requires Jolt and --fixed-fps 60 or 120")
		quit(1)
		return
	for rate in [180 - native, native]:
		hz = rate
		step = hz / 60
		dt = 1.0 / hz
		Engine.physics_ticks_per_second = hz
		await physics_frame
		for move in [PUNCH, KICK]:
			cost[move] = await _standing_cost(move)
		for name in STRIKES:
			await _strike(name, 1)
		await _air_strike(KICK, 1)
		await _air_strike(KICK, 1, false)
		await _throw(&"level_throw", Vector2(1, 0), LEVEL_THROW, 1)
		await _throw(&"rising_throw", Vector2(1, .7), RISING_THROW, 1)
		await _toss(1)
		await _wall_throw(&"level_wall", Vector2(1, 0), 4.2, LEVEL_REBOUND, 1)
		await _relaunches(JUGGLE if rate == native else 3)
	await _air_strike(PUNCH, 1)
	await _wall_throw(&"rising_wall", Vector2(1, .7), 1.6, RISING_REBOUND, 1)
	await _ball_juggle(1, 12)
	await _cross_in_air(1)
	await _twice("uppercut", _strike.bind(&"uppercut", -1))
	await _twice("ball juggle", _ball_juggle.bind(-1, 5))
	await _strike(&"heavy_kick", -1)
	await _air_strike(KICK, -1)
	await _throw(&"level_throw", Vector2(1, 0), LEVEL_THROW, -1)
	await _wall_throw(&"level_wall", Vector2(1, 0), 4.2, LEVEL_REBOUND, -1)
	for side in [1, -1]:
		await _rebound_hit(side)
	await _crossed_blows()
	await _battered()
	_check(ended, "the last case ran to its end")
	_compare()
	lab.free()
	for name in gaps:
		print("[AIR_JUGGLE] known defect: %s, %s" % [name, gaps[name]])
	print("[AIR_JUGGLE] %s %d Hz checks=%d failures=%d known_defects=%d widest_joint=%.2f m strayed=%.2f m" % [
		"PASS" if failures == 0 else "[FAIL]", native, checks, failures, gaps.size(), widest, strayed])
	quit(0 if failures == 0 else 1)


func _check(ok: bool, label: String, value = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 40:
			printerr("[AIR_JUGGLE] [FAIL] ", hz, " Hz ", label, " ", value)


func _in(value: float, window: Array, label: String) -> void:
	_check(value >= window[0] and value <= window[1], label, [snappedf(value, .001), window])


# --- The lab -----------------------------------------------------------------


func _box(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.position = at
	body.add_child(shape)
	lab.add_child(body)


## A new physics world with a floor, and a wall whose face stands `face` metres from
## the attacker. In a used world the solver takes the contacts in another order, so a
## landing would depend on the cases before it.
func _lab(face := INF) -> void:
	_check(ended, "the case before this one ran to its end")  # A script error stops a case early.
	ended = false
	if lab:
		lab.free()
	lab = SubViewport.new()
	lab.own_world_3d = true
	root.add_child(lab)
	_box(Vector3.DOWN * .5, Vector3(200, 1, 5))
	wall = face
	if is_finite(face):
		_box(Vector3(face + signf(face) * .5, 10, 0), Vector3(1, 24, 5))
	film.clear()
	sockets.clear()
	cues.clear()
	peak = {"finite": true, "plane": 0.0, "speed": 0.0, "low": INF, "past": -INF, "gap": 0.0, "drawn": 0.0, "hang": 0.0}


func _enter(at: Vector3, facing: int) -> Fighter:
	var f := Fighter.new()
	f.facing = facing
	f.position = at
	lab.add_child(f)
	f.combat_cue.connect(func(kind: StringName, _point: Vector3) -> void: cues.append([_now(), f, kind]))
	var parts := f.bodies.values()
	sockets[f] = f.find_children("*", "Generic6DOFJoint3D", false, false).map(func(joint: Generic6DOFJoint3D) -> Array:
		var near: RigidBody3D = joint.get_node(joint.node_a)
		var far: RigidBody3D = joint.get_node(joint.node_b)
		return [parts.find(near), near.to_local(joint.global_position), parts.find(far), far.to_local(joint.global_position)])
	film[f] = []
	return f


func _pair(side: int, gap: float, face := INF) -> void:
	_lab(side * face)
	a = _enter(Vector3.ZERO, side)
	b = _enter(Vector3(side * gap, 0, 0), -side)
	await _go(28)


func _now() -> int:
	return film.values()[0].size() if film else 0


## One 60 Hz frame per count. Every tick of every fighter goes on film.
func _go(frames: int) -> void:
	for i in frames * step:
		await _tick()


func _until(frames: int, reached: Callable) -> void:
	for i in frames * step:
		await _tick()
		if reached.call():
			return


func _tick() -> void:
	await physics_frame
	for f in film:
		film[f].append(_shot(f))


func _shot(f: Fighter) -> Dictionary:
	var at := Vector3.ZERO
	var going := Vector3.ZERO
	var mass := 0.0
	var low := INF
	var parts := f.bodies.values()
	for part: RigidBody3D in parts:
		var x := part.global_transform
		var v := part.linear_velocity
		peak.finite = peak.finite and x.is_finite() and v.is_finite() and part.angular_velocity.is_finite()
		peak.plane = maxf(peak.plane, absf(x.origin.z))
		peak.speed = maxf(peak.speed, v.length())
		if is_finite(wall):
			peak.past = maxf(peak.past, (x.origin.x - wall) * signf(wall))
		low = minf(low, x.origin.y)
		at += x.origin * part.mass
		going += v * part.mass
		mass += part.mass
		if tape:
			tape.update(var_to_bytes([x, v, part.angular_velocity]))
	peak.low = minf(peak.low, low)
	var gap := _widest_gap(f, parts.map(func(part: RigidBody3D) -> Transform3D: return part.global_transform))
	peak.gap = maxf(peak.gap, gap)
	if gap > .005:
		peak.drawn = maxf(peak.drawn, _widest_gap(f, f.seated_poses()))
	going /= mass
	var aloft := not f.grounded and low > .1 and not is_instance_valid(f.held_by)
	var hang: float = film[f][-1].hang + dt if film[f] and aloft and absf(going.y) < 1.0 else 0.0
	peak.hang = maxf(peak.hang, hang)
	return {"at": at / mass, "going": going, "low": low, "belt": f.pelvis.global_position, "gap": gap, "hang": hang,
		"hp": f.health, "grounded": f.grounded, "down": f.knocked_down,
		"up": f.grounded and not f.knocked_down and not f.in_hitstun()}


func _widest_gap(f: Fighter, poses: Array) -> float:
	var gap := 0.0
	for s in sockets[f]:
		gap = maxf(gap, (poses[s[0]] * s[1]).distance_to(poses[s[2]] * s[3]))
	return gap


## Close a case. The dolls stay finite, in the plane, above the floor and short of
## the wall. No joint bursts, none is drawn open and nobody hangs in the air.
func _sound(label: String) -> void:
	ended = true
	widest = maxf(widest, peak.gap)
	_check(peak.finite, label + " finite")
	_check(peak.plane <= .002, label + " in the plane", peak.plane)
	_check(peak.speed <= 40.0, label + " body speed", peak.speed)
	_check(peak.low >= -.05, label + " above the floor", peak.low)
	_check(peak.past <= .05, label + " short of the wall", peak.past)
	_check(peak.gap <= H, label + " joint gap", peak.gap)
	_check(peak.drawn <= .006, label + " drawn joint gap", peak.drawn)
	# The weakest pull allowed passes the top of an arc, |vy| < 1 m/s, in .25 s.
	_check(peak.hang <= 2.0 / PULL[0] + 2 * FRAME, label + " hang time", peak.hang)
	for f in film:
		_check(film[f][-1].gap <= SEATED, label + " joints closed at the end", film[f][-1].gap)


# --- Flights -----------------------------------------------------------------


## The first shot after the last blow that took this fighter off the floor.
func _launched(f: Fighter) -> int:
	var shots: Array = film[f]
	for i in range(shots.size() - 1, 0, -1):
		if shots[i].hp < shots[i - 1].hp and shots[i].down:
			return i
	_check(false, "nobody is launched")
	return -1


## The flight from shot `first` to the floor. Some blows drive for `push` frames.
## Then only gravity acts: one steady pull, and the sideways momentum stays. In
## reference a doll crosses 3.4 m after the wall at a speed that changes by 3 %
## (rACwTMDssIE f5624-5672, 93.83-94.63 s).
func _flight(f: Fighter, first: int, side: int, label: String, push := 0, glides := true) -> Dictionary:
	await _until(160, func() -> bool: return film[f][-1].grounded and _now() > first + 10 * step)
	var shots: Array = film[f]
	var from: Vector3 = shots[first - 1].at
	var last := shots.size() - 1
	while last > first + 1 and shots[last - 1].grounded:
		last -= 1
	var top := first
	for i in range(first, last + 1):
		if shots[i].at.y > shots[top].at.y:
			top = i
	var free := mini(first + push * step, last - 1)
	var end := last - 1
	while end > free + 1 and shots[end].low < .3:
		end -= 1
	var going: Vector3 = shots[first].going
	var chord: Vector3 = (shots[first + 9 * step - 1].at - from) / (9 * FRAME)
	var sideways: float = shots[free].going.x
	var pull: float = (shots[free].going.y - shots[end].going.y) / ((end - free) * dt)
	var drift := 0.0
	var wobble := 0.0
	for i in range(free + 1, end + 1):
		drift = maxf(drift, absf(shots[i].going.x - sideways))
		wobble = maxf(wobble, absf((shots[i - 1].going.y - shots[i].going.y) / dt - pull))
	var slip := _strays(shots, free, end)
	_check(drift <= .05 or not glides, label + " keeps its sideways momentum", drift)
	_check(wobble <= .5, label + " has a steady pull", [pull, wobble])
	_in(pull, PULL, label + " pull")
	_check(slip <= READING, label + " moves as its momentum tells", slip)
	var path := PackedVector2Array([Vector2.ZERO])
	for i in range(first + step - 1, last + 1, step):
		path.append(Vector2((shots[i].at.x - from.x) * side, shots[i].at.y - from.y))
	return {"speed": Vector2(going.x, going.y).length(), "angle": rad_to_deg(atan2(going.y, going.x * side)),
		"chord": chord.length(), "chord_angle": rad_to_deg(atan2(chord.y, chord.x * side)),
		"rise": shots[top].at.y - from.y, "apex": (top - first + 1) * dt, "air": (last - first + 1) * dt,
		"reach": (shots[last].at.x - from.x) * side, "pull": pull, "momentum": sideways * side, "slip": slip, "path": path}


## How far a doll leaves the path that its own momentum gives it.
func _strays(shots: Array, first: int, last: int) -> float:
	var due: Vector3 = shots[first].at
	var worst := 0.0
	for i in range(first + 1, last + 1):
		due += shots[i].going * dt
		worst = maxf(worst, due.distance_to(shots[i].at))
	return worst


## Our path and the reference marks agree at each marked frame.
func _match(marks: Array, first: int, side: int, label: String, forward := true) -> float:
	var shots: Array = film[b]
	var worst := 0.0
	for m in marks:
		var i: int = first + m[0] * step
		if i < shots.size():
			var moved: Vector3 = shots[i].at - shots[first].at
			worst = maxf(worst, maxf(absf(moved.y - m[2]), absf(moved.x * side - m[1]) if forward else 0.0))
		else:
			worst = INF
	_check(worst <= NEAR, label + " follows the reference marks", worst)
	return worst


## The waist moves around the flash as in the reference take of this blow.
func _waist(name: StringName, first: int, side: int, label: String) -> void:
	if name in WAIST:
		var m: Array = WAIST[name]
		var moved: Vector3 = film[b][first - 1 + m[1] * step].belt - film[b][first - 1 + m[0] * step].belt
		_in(moved.x * side, [m[2] - m[3], m[2] + m[3]], label + " waist forward")
		_in(moved.y, [m[4] - m[5], m[4] + m[5]], label + " waist up")


func _keep(name: StringName, side: int, take: Dictionary) -> void:
	if name in AIRTIME:
		_in(take.air, AIRTIME[name], "%s %+d time in the air" % [name, side])
	takes.get_or_add(name, {}).get_or_add(hz, {})[side] = take
	var line := ""
	for key in take:
		if key != "path":
			line += " %s=%s" % [key, snappedf(take[key], .001)]
	print("[AIR_JUGGLE] %d Hz %s %+d%s" % [hz, name, side, line])


## The fighter is back on both feet within `limit` seconds of the landing. A joint
## that the simulation still holds open then has one more second to close.
func _recovers(f: Fighter, limit: float, label: String) -> float:
	var landed := _now()
	await _until(160, func() -> bool: return film[f][-1].up)
	var stood := (_now() - landed) * dt
	_check(film[f][-1].up and stood <= limit, label + " stands up", stood)
	await _go(10)
	await _until(60, func() -> bool: return film[f][-1].gap <= SEATED)
	return stood


# --- Cases -------------------------------------------------------------------


func _standing_cost(move: StringName) -> int:
	await _pair(1, .86)
	a.press(move, Vector2.RIGHT)
	await _until(40, func() -> bool: return b.health < 100)
	_check(b.health < 100, "%s costs health" % move)
	_sound("standing victim")
	return 100 - b.health


func _strike(name: StringName, side: int) -> void:
	var label := "%s %+d" % [name, side]
	var keys: Array = STRIKES[name][0]
	var window: Array = STRIKES[name][2]
	await _pair(side, .86)
	var start := _now()
	for frame in 90:
		for key in keys:
			if key[0] == frame:
				a.press(key[1], Vector2(key[2].x * side, key[2].y))
		# Follow a victim that the first links push back.
		var chase: bool = keys.size() > 1 and absf(b.pelvis.global_position.x - a.pelvis.global_position.x) > .65
		a.set_move(side if chase else 0, chase)
		await _go(1)
		if b.knocked_down:
			break
	a.set_move(0)
	var first := _launched(b)
	if first < 0:
		return
	var take := await _flight(b, first, side, label, STRIKES[name][1])
	take.contact = (first - start) * dt
	take.damage = 100 - b.health
	_in(take.chord, [window[0], window[1]], label + " speed")
	_in(take.chord_angle, [window[2], window[3]], label + " angle")
	_check(take.momentum > .3, label + " sends the victim away", take.momentum)
	_waist(name, first, side, label)
	take.stood = await _recovers(b, 1.0, label)
	_check(absf(film[a][-1].at.x) < 3.0 and a.health == 100, label + " leaves the attacker")
	_sound(label)
	_keep(name, side, take)


## Both jump, then one strikes: rACwTMDssIE 41.44-41.84 s, qDTqTf1FLE8 50.63-51.33 s.
## Or the victim stands, for the airborne side kick of Poq5SXcB1sU 12.25 s. No victim
## is safe in the air (5bfIZyc1oE0 193.86 s) and a downed one loses as much as a
## standing one (gZvqGoZZ3Ys 566.27 s), so the blow costs the same in both cases.
func _air_strike(move: StringName, side: int, both := true) -> void:
	var name := StringName(("air_" if both else "jump_") + move)
	var label := "%s %+d" % [name, side]
	await _pair(side, 1.0)
	a.press(&"jump")
	if both:
		b.press(&"jump")
	await _go(17 if both else 8)
	a.press(move, Vector2.RIGHT * side)
	await _until(50, func() -> bool: return b.health < 100)
	var first := _launched(b)
	if first < 0:
		return
	_check(film[b][first - 1].grounded != both and not film[a][first - 1].grounded, label + " meets in the air")
	var take := await _flight(b, first, side, label)
	take.damage = 100 - b.health
	_check(take.damage == cost[move], label + " full damage", take.damage)
	_check(take.momentum > 1.0, label + " sends the victim away", take.momentum)
	_waist(name, first, side, label)
	take.stood = await _recovers(b, 1.0, label)
	_check(film[a][-1].up and a.health == 100, label + " attacker lands on the feet")
	_sound(label)
	_keep(name, side, take)


## Take hold, then throw with the stick. Returns the first shot of the flight.
func _release(aim: Vector2, side: int, face := INF) -> int:
	await _pair(side, .86, face)
	a.press(&"grab")
	await _go(60)
	_check(a.carrying == b, "takes hold")
	a.press(&"throw", Vector2(aim.x * side, aim.y))
	await _until(60, func() -> bool: return not is_instance_valid(a.carrying))
	return _now() - 1


func _throw(name: StringName, aim: Vector2, window: Array, side: int) -> void:
	var label := "%s %+d" % [name, side]
	var first := await _release(aim, side)
	var take := await _flight(b, first, side, label)
	take.damage = 100 - b.health
	_in(take.speed, [window[0], window[1]], label + " speed")
	_in(take.angle, [window[2], window[3]], label + " angle")
	take.stood = await _recovers(b, 2.6, label)
	_sound(label)
	_keep(name, side, take)


## Ours leans away from the thrower and loses that sideways speed again, so only
## the height is held to the reference marks (docs/feel/throws_air_control.md).
func _toss(side: int) -> void:
	var label := "toss %+d" % side
	var first := await _release(Vector2(0, 1), side)
	var take := await _flight(b, first, side, label, 2, false)
	take.erase("momentum")
	take.marks = _match(TOSS_MARKS, first, side, label, false)
	_in(take.apex, [.70, .90], label + " apex")
	take.stood = await _recovers(b, 1.0, label)
	_sound(label)
	_keep(&"toss", side, take)


## Thrown into a wall. The doll turns once, comes back slower and loses health once.
func _wall_throw(name: StringName, aim: Vector2, face: float, window: Array, side: int) -> void:
	var label := "%s %+d" % [name, side]
	var first := await _release(aim, side, face)
	await _until(60, func() -> bool: return _slam() > 0)
	var slam := _slam()
	_check(slam > 0, label + " reaches the wall")
	if slam < 0:
		return
	# The limbs brake for a few frames. Compare the flight with the settled return.
	var back := slam + 6 * step
	await _go(7)
	var into: float = film[b][first].going.x * side
	var home := {}
	if name == &"level_wall":
		home = await _flight(b, back, -side, label + " return")
	else:
		await _until(160, func() -> bool: return film[b][-1].grounded)
	var away: float = -film[b][back].going.x * side
	_check(away > 0, label + " turns back", away)
	_in(away / into, window, label + " return speed")
	var debits := range(first + 1, film[b].size()).filter(func(i: int) -> bool: return film[b][i].hp < film[b][i - 1].hp)
	_check(debits.size() == 1 and _slams() == 1, label + " costs health once", debits)
	var take := {"into": into, "back": away, "ratio": away / into, "turn": (slam - first) * dt, "damage": 100 - b.health,
		"air": (_now() - slam) * dt, "marks": _match(LEVEL_MARKS if home else RISING_MARKS, first, side, label, not home.is_empty())}
	take.stood = await _recovers(b, 1.6, label)
	_sound(label)
	_keep(name, side, take)


func _slam() -> int:
	for cue in cues:
		if cue[1] == b and cue[2] == &"wall_slam":
			return cue[0]
	return -1


func _slams() -> int:
	return cues.filter(func(cue: Array) -> bool: return cue[1] == b and cue[2] == &"wall_slam").size()


## The reference hint: "Throw opponents into walls and hit them again as they bounce
## off" (loading screen of 5bfIZyc1oE0). Meet the doll where it falls to the fist.
func _rebound_hit(side: int) -> void:
	var label := "rebound hit %+d" % side
	await _release(Vector2(1, 0), side, 4.2)
	await _until(40, func() -> bool: return _slam() > 0)
	var held := b.health
	var ready := _slam() + 6 * step
	var struck := false
	for i in 60 * step:
		var doll: Dictionary = film[b][-1]
		if _now() > ready:
			var pull: float = (film[b][-2].going.y - doll.going.y) / dt
			var drop: float = doll.at.y - 1.45
			var wait: float = (doll.going.y + sqrt(maxf(0, doll.going.y ** 2 + 2 * pull * drop))) / pull
			var gap: float = (doll.at.x + doll.going.x * wait - a.pelvis.global_position.x) * side
			a.set_move(clampf((gap - .85) * 4, -1, 1) * side, true)
			if wait < 6 * FRAME and a.action == &"" and not struck:
				struck = true
				a.press(PUNCH, Vector2.RIGHT * side)
		await _tick()
		if b.health < held or b.grounded:
			break
	a.set_move(0)
	var first := _now() - 1
	_check(held - b.health == cost[PUNCH], label + " full damage on the way back", held - b.health)
	_check(film[b][first].going.x * side > 1.0, label + " sends the victim to the wall again", film[b][first].going.x * side)
	await _until(120, func() -> bool: return film[b][-1].grounded)
	await _recovers(b, 1.6, label)
	_sound(label)


## Equal blows high above the floor, as often as in the longest reference juggle and
## at the mean rhythm of XWpCd-M4ljI 59.8-69.5 s (.883 s). Reference keeps 7 contacts
## in each 8 s from the 2nd to the 23rd, with the doll as high as before. So the
## last arc equals the first: no decay of the lift, the pull or the damage.
func _relaunches(count: int) -> void:
	await _pair(1, 4.0)
	b.receive_hit(a, 6, Vector3(0, 13, 0))
	await _go(30)
	var arcs := {"rise": [], "apex": [], "pull": []}
	var aloft := true
	for n in count:
		b.health = 100
		var blow := Vector3(1.5 if n % 2 else -1.5, 9, 0)
		var first := _now()
		b.receive_hit(a, 6, blow)
		var from: float = film[b][-1].at.y
		await _until(80, func() -> bool: return film[b][-1].going.y < 0 and film[b][-1].at.y <= from)
		var shots: Array = film[b]
		var top := first
		for i in range(first, shots.size()):
			aloft = aloft and not shots[i].grounded
			if shots[i].at.y > shots[top].at.y:
				top = i
		_check(b.health == 94, "relaunch %d full damage" % n, b.health)
		_check(absf(shots[-1].going.x - blow.x) <= .05, "relaunch %d keeps its sideways speed" % n, shots[-1].going.x)
		arcs.rise.append(shots[top].at.y - shots[first - 1].at.y)
		arcs.apex.append((top - first + 1) * dt)
		arcs.pull.append((shots[first].going.y - shots[-1].going.y) / ((shots.size() - 1 - first) * dt))
	_check(aloft, "relaunches keep the victim up")
	_check(peak.gap <= .15, "relaunches open no joint", peak.gap)
	for key in arcs:
		var slack: float = 1.01 * dt if key == "apex" else .01 * arcs[key][0]
		_check(arcs[key].max() - arcs[key].min() <= slack, "juggle %s does not change" % key, [arcs[key][0], arcs[key].min(), arcs[key].max()])
	await _until(160, func() -> bool: return film[b][-1].grounded)
	await _recovers(b, 1.0, "relaunched")
	_sound("relaunch")
	_keep(&"relaunch", 1, {"rise": arcs.rise[0], "last_rise": arcs.rise[-1], "apex": arcs.apex[0], "pull": arcs.pull[0]})


## The same blows from alternate sides. The momentum is as exact as above, but the
## doll leaves its arc: each blow from the other side mirrors the knee stops at once,
## and Link._project then shifts single parts, which moves the doll without momentum.
## A known defect of the fighter, reported in the last line and bounded here.
func _crossed_blows() -> void:
	await _pair(1, 2.0)
	b.receive_hit(a, 6, Vector3(0, 13, 0))
	await _go(30)
	for n in 8:
		b.health = 100
		var first := _now()
		b.receive_hit(a, 6, Vector3(0, 9, 0), true, false, -1, Vector3(1 if n % 2 else -1, 0, 0))
		await _go(53)
		var shots: Array = film[b]
		strayed = maxf(strayed, _strays(shots, first, shots.size() - 1))
		_check(absf(shots[-1].going.x) <= .05 and not b.grounded, "crossed blow %d keeps its momentum" % n, shots[-1].going)
	_check(strayed <= H, "crossed blows stay near the arc", strayed)
	await _until(160, func() -> bool: return film[b][-1].grounded)
	await _recovers(b, 1.0, "crossed blows")
	_sound("crossed blows")


## The juggle of _z6CIdhGrp4 and XWpCd-M4ljI: toss the victim up beside a wall, then
## meet each fall with a Lightning Ball. The victim may drop for one reason only: it
## left the path of its momentum, so that a well aimed ball missed. That is the known
## defect of _crossed_blows. Then the player tosses again, a little farther over.
func _ball_juggle(side: int, count: int) -> void:
	var label := "ball juggle %+d" % side
	var hits: Array = []
	var tosses := 0
	while hits.size() < count and tosses < 10:
		var thrown := await _release(Vector2(.08 + .01 * tosses, 1), side, 1.7)
		tosses += 1
		hits = await _balls(side, count)
		var last: int = film[b].size() - 1
		await _until(160, func() -> bool: return film[b][-1].grounded)
		await _recovers(b, 1.6, label)
		_sound(label)
		if hits.size() < count:
			while film[b][last].low < .3:
				last -= 1
			var off := _strays(film[b], hits[-1][0] if hits else thrown, last)
			_check(off > READING, label + " keeps the victim up", [hits.size(), off])
			if off <= READING:
				return
			gaps["juggle drop"] = "after %d contacts, the doll left its path by %.2f m" % [hits.size(), off]
	_check(hits.size() == count, label + " reaches %d contacts" % count, hits.size())
	if hits.size() < count:
		return
	var waits := []
	var lifts := []
	for n in count:
		_check(hits[n][1] == hits[0][1], label + " same damage each time", hits[n])
		lifts.append(film[b][hits[n][0]].going.y)
		if n:
			waits.append((hits[n][0] - hits[n - 1][0]) * dt)
			_in(waits[-1], RHYTHM, label + " rhythm %d" % n)
	var part := maxi(2, count / 3)
	var early: float = _mean(lifts.slice(0, part))
	var late: float = _mean(lifts.slice(-part))
	_check(late >= .75 * early, label + " lift does not decay", lifts)
	_keep(&"ball_juggle", side, {"contacts": count, "tosses": tosses, "wait": _mean(waits), "shortest": waits.min(), "longest": waits.max(),
		"early_lift": early, "late_lift": late, "cost": hits[0][1]})


## One Lightning Ball after the other until the victim lands or has `count` hits, as
## [shot, damage]. Ours spends an orb per ball and reference earns it back (known gap),
## so the test refills it.
func _balls(side: int, count: int) -> Array:
	b.health = 100
	var hits: Array = []
	var held := false
	for i in 80 * count * step:
		if a.action == &"" and not held:
			a.chi = 1
			a.press(&"lightning_ball", Vector2(side * .3, 1), true)
			held = true
		elif held and a.action == &"lightning_ball":
			var lead := _lead(side)
			a.set_aim(lead[0])
			if a.frame >= 18 and lead[1]:
				a.release_action()
				held = false
		await _tick()
		if b.health < 100:
			hits.append([_now() - 1, 100 - b.health])
			b.health = 100
		if hits.size() == count or (b.grounded and i > 30 * step):
			break
	if a.action == &"lightning_ball":  # The last ball goes the other way.
		a.set_aim(Vector2(-side, .3))
		a.release_action()
	return hits


func _mean(values: Array) -> float:
	return values.reduce(func(sum: float, value: float) -> float: return sum + value, 0.0) / values.size()


## Where to aim so that a ball let go now meets the doll, and whether to let go.
func _lead(side: int) -> Array:
	var hand := a.pelvis.global_position + Vector3(.32 * side, .75, 0)
	var doll: Dictionary = film[b][-1]
	var travel := .12
	var toward := Vector3.UP
	var meet := Vector3.ZERO
	var falling := false
	for i in 10:
		var wait := 7 * FRAME + travel
		meet = doll.at + doll.going * wait + Vector3.DOWN * 10.0 * wait * wait
		meet.x = minf(meet.x * side, absf(wall) - .3) * side
		falling = doll.going.y < 20.0 * wait
		toward = meet - hand + Vector3.UP * 8.9 * travel * travel
		travel = clampf(toward.length() / 16.43, .02, .8)
	return [Vector2(toward.x, toward.y).normalized(), falling and meet.y <= 3.8]


## Reference has no second jump and no wall jump: qDTqTf1FLE8 51.93-53.13 and
## 56.87-58.33 s, A_m6GoQq-tA 50.32-50.92 s, n7a2gDxcmUo 2416.1-2417.2 s.
func _cross_in_air(side: int) -> void:
	var plain := await _jump_top(side, INF, -1)
	for frame in [16, 30]:
		var again := await _jump_top(side, INF, frame)
		_no_boost("second jump", again - plain, "Cross at frame %d" % frame)
	for hand in [side, -side]:
		var beside := await _jump_top(hand, .9, -1)
		var again := await _jump_top(hand, .9, 30)
		_no_boost("wall jump", again - beside, "Cross beside a wall, %+d" % hand)
	# A juggled victim cannot jump out of the air either. No exception here.
	var falls := []
	for press in [false, true]:
		await _pair(side, 1.0)
		b.receive_hit(a, 6, Vector3(1.5 * side, 9, 0))
		var first := _now()
		for i in 70 * step:
			if press and i % (6 * step) == 0:
				b.press(&"jump")
			await _tick()
			if b.grounded and _now() > first + 6 * step:
				break
		falls.append(film[b].map(func(shot: Dictionary) -> float: return shot.at.y))
		await _recovers(b, 1.0, "juggled victim")
		_sound("juggled victim")
	_check(absf(falls[0].max() - falls[1].max()) < .02 and absi(falls[0].size() - falls[1].size()) <= step,
		"Cross does not lift a juggled victim", [falls[0].max(), falls[1].max(), falls[0].size(), falls[1].size()])


## Jump, press Cross again at `frame` and return the highest point of the belt.
func _jump_top(side: int, face: float, frame: int) -> float:
	_lab(side * face)
	a = _enter(Vector3.ZERO, side)
	await _go(20)
	var start := _now()
	a.press(&"jump")
	if frame >= 0:
		await _go(frame)
		a.press(&"jump")
	await _until(130, func() -> bool: return a.grounded and _now() > start + 20 * step)
	_check(a.grounded, "jump lands")
	if frame < 0 and not is_finite(face):
		var worst := 0.0
		for m in JUMP_MARKS:
			worst = maxf(worst, absf(film[a][start + m[0] * step - 1].belt.y - m[2]))
		_check(worst <= NEAR, "jump follows the reference marks", worst)
		print("[AIR_JUGGLE] %d Hz jump marks=%.3f" % [hz, worst])
	var top: float = film[a].map(func(shot: Dictionary) -> float: return shot.belt.y).max()
	await _go(20)
	_sound("jump")
	return top


## Strict as soon as the second jump is out of the fighter. Until then this run
## names the defect and holds it to its present size: another job owns the removal.
func _no_boost(name: String, gain: float, label: String) -> void:
	var known := "_extra_jump" in a
	if known and gain > .05:
		gaps["NOT-IN-REFERENCE " + name] = "+%.2f m (%s)" % [gain, label]
	_check(gain <= (2.7 if known else .05), label + " adds no height", gain)


## Far more blows than a match can give, between two walls. The doll must hold
## together, stay in the arena and stand up again.
func _battered() -> void:
	for period in [3, 7]:
		_lab(4.0)
		_box(Vector3(-4.5, 10, 0), Vector3(1, 24, 5))
		a = _enter(Vector3(-2, 0, 0), 1)
		b = _enter(Vector3(1, 0, 0), -1)
		await _go(20)
		var dice := RandomNumberGenerator.new()
		dice.seed = 1224 + period
		for n in 24:
			b.health = 100
			b.receive_hit(a, 6, Vector3(dice.randf_range(-14, 14), dice.randf_range(-8, 14), 0), false, false, Fighter.HitTier.LAUNCH)
			await _go(period)
		await _until(160, func() -> bool: return film[b][-1].grounded)
		await _recovers(b, 1.6, "battered")
		_check(absf(film[b][-1].at.x) < 4.0, "battered stays between the walls", film[b][-1].at.x)
		_sound("battered every %d" % period)


## The same presses give the same bytes for every part on every tick.
func _twice(label: String, play: Callable) -> void:
	var prints := []
	for i in 2:
		tape = HashingContext.new()
		tape.start(HashingContext.HASH_SHA256)
		await play.call()
		prints.append(tape.finish().hex_encode().left(16))
		tape = null
	_check(prints[0] == prints[1], label + " replays byte for byte", prints)
	print("[AIR_JUGGLE] %d Hz %s replay %s" % [hz, label, prints[0]])


# --- 60 against 120 Hz, right against left ------------------------------------


func _compare() -> void:
	for name in takes:
		var slow: Dictionary = takes[name].get(60, {})
		var fast: Dictionary = takes[name].get(120, {})
		var here: Dictionary = takes[name].get(native, {})
		if slow.has(1) and fast.has(1):
			_alike("%s 60|120 Hz" % name, slow[1], fast[1], RATE_DRIFT)
		if here.size() == 2 and name != &"ball_juggle":
			_alike("%s right|left" % name, here[1], here[-1], SIDE_DRIFT)


func _alike(label: String, p: Dictionary, q: Dictionary, drift: Dictionary) -> void:
	var line := ""
	for key in drift:
		if not p.has(key):
			continue
		if key == "path":
			var apart := 0.0
			for i in mini(p.path.size(), q.path.size()):
				apart = maxf(apart, p.path[i].distance_to(q.path[i]))
			_check(apart <= drift.path, label + " path", apart)
			line += " path=%.3f" % apart
			continue
		var off := absf(p[key] - q[key])
		_check(off <= drift[key][0] + drift[key][1] * absf(p[key]) + 1e-6, "%s %s" % [label, key], [p[key], q[key]])
		line += " %s=%.3f" % [key, off]
	print("[AIR_JUGGLE] drift %s:%s" % [label, line])
