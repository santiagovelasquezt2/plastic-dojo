extends SceneTree
## fp1224 baseline: measures OUR build's physics feel from simulated body motion
## on a flat floor, at 60 and 120 physics ticks per second in one process.
## Times are in F60 (one 60 Hz frame), lengths in m and H (1.70 m).
## A scenario that never makes contact prints MISS, never a number.
##
##   ./play.sh --headless --fixed-fps 120 --script res://tools/physics_feel_probe.gd
##
## Optional user args (after `--`): any of loco hits chi debris.
## Output: FEEL|hz|item|value|unit

const FighterScene := preload("res://scenes/combat/ragdoll_fighter.tscn")
const Motion := preload("res://scripts/physics/motion_keypose_v2.gd")
const Debris := preload("res://scripts/props/prop_debris.gd")
const H := 1.70
const SETTLE_F60 := 60
const AT := [2, 4, 8, 12, 20, 30]
const FEET: Array[StringName] = [&"ShinL", &"ShinR"]
const TRUNK: Array[StringName] = [&"Pelvis", &"Torso", &"Head"]

var hz := 60
var step := 1
var arena: Node3D
var a: ActiveRagdollFighter
var b: ActiveRagdollFighter


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var wanted := OS.get_cmdline_user_args()
	var launch_hz := Engine.physics_ticks_per_second
	print("[FEEL] backend=", root.world_3d.direct_space_state.get_class())
	for section: String in ["loco", "hits", "chi", "debris"]:
		var selected := false
		for arg in wanted:
			selected = selected or arg in ["loco", "hits", "chi", "debris"]
		if selected and not wanted.has(section):
			continue
		for rate: int in [60, 120]:
			hz = rate
			step = rate / 60
			Engine.physics_ticks_per_second = rate
			await physics_frame
			match section:
				"loco": await _locomotion()
				"hits": await _hits()
				"chi": await _chi()
				"debris": await _debris()
			print("[FEEL] done %s %d" % [section, rate])
	if is_instance_valid(arena):
		arena.free()
	Engine.physics_ticks_per_second = launch_hz
	print("[FEEL] COMPLETE")
	quit(0)


# ---------------------------------------------------------------- output

func _out(item: String, value: Variant, unit: String) -> void:
	var text := str(value)
	if value is float:
		text = "%.3f" % value
	print("FEEL|%d|%s|%s|%s" % [hz, item, text, unit])


## A length or speed, printed in SI and in body heights.
func _len(item: String, value: float, unit := "m") -> void:
	_out(item, value, unit)
	_out(item + " (H)", value / H, unit.replace("m", "H"))


func _miss(item: String, why := "") -> void:
	_out(item, "MISS" + ("" if why == "" else " " + why), "-")


# ---------------------------------------------------------------- world

func _setup() -> void:
	if is_instance_valid(arena):
		arena.free()
	seed(42)
	Motion.directed_take = &""
	arena = Node3D.new()
	root.add_child(arena)
	var floor_body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(400, 1, 6)
	collider.shape = shape
	floor_body.add_child(collider)
	floor_body.position = Vector3(0, -0.5, 0)
	arena.add_child(floor_body)
	a = null
	b = null


func _fighter(x: float, facing: int) -> ActiveRagdollFighter:
	var f: ActiveRagdollFighter = FighterScene.instantiate()
	f.position = Vector3(x, 0, 0)
	f.facing = facing
	arena.add_child(f)
	return f


func _wait(f60: int) -> void:
	for i in f60 * step:
		await physics_frame


static func _com(f: ActiveRagdollFighter) -> Vector3:
	var total := Vector3.ZERO
	var mass := 0.0
	for part: RigidBody3D in f.bodies.values():
		total += part.global_position * part.mass
		mass += part.mass
	return total / mass


static func _com_v(f: ActiveRagdollFighter) -> Vector3:
	var total := Vector3.ZERO
	var mass := 0.0
	for part: RigidBody3D in f.bodies.values():
		total += part.linear_velocity * part.mass
		mass += part.mass
	return total / mass


## Lowest world point of one link's collision shape.
static func _bottom(body: RigidBody3D) -> float:
	var low := INF
	for child in body.get_children():
		var c := child as CollisionShape3D
		if not c or not c.shape:
			continue
		var t := c.global_transform
		if c.shape is CapsuleShape3D:
			var s := c.shape as CapsuleShape3D
			var half := maxf(0.0, s.height * .5 - s.radius)
			low = minf(low, t.origin.y - absf(t.basis.y.y) * half - s.radius)
		elif c.shape is SphereShape3D:
			low = minf(low, t.origin.y - (c.shape as SphereShape3D).radius)
		elif c.shape is BoxShape3D:
			var e := (c.shape as BoxShape3D).size * .5
			low = minf(low, t.origin.y - absf(t.basis.x.y) * e.x - absf(t.basis.y.y) * e.y - absf(t.basis.z.y) * e.z)
	return low if low != INF else body.global_position.y


static func _low(f: ActiveRagdollFighter, ids: Array) -> float:
	var low := INF
	for id: StringName in ids:
		low = minf(low, _bottom(f.bodies[id]))
	return low


## Torso tilt from vertical in degrees, positive toward `dir`.
static func _lean(f: ActiveRagdollFighter, dir: int) -> float:
	var up: Vector3 = f.bodies[&"Torso"].global_basis.y
	return rad_to_deg(atan2(up.x, up.y)) * dir


func _snap(f: ActiveRagdollFighter) -> Dictionary:
	return {
		"p": f.bodies[&"Pelvis"].global_position,
		"c": _com(f),
		"v": _com_v(f),
		"pv": f.bodies[&"Pelvis"].linear_velocity,
		"low": _low(f, f.bodies.keys()),
		"feet": _low(f, FEET),
		"trunk": _low(f, TRUNK),
		"lean": _lean(f, 1),
		"stun": f.in_hitstun(),
		"kd": f.knocked_down,
		"ground": f.grounded,
		"action": f.action,
		"hp": f.health,
		"chi": f.chi,
		"hand": f.hand_position(),
	}


## Samples both fighters for `f60` frames. `drive` gets the tick index first.
func _record(f60: int, drive := Callable()) -> Array:
	var ta: Array[Dictionary] = []
	var tb: Array[Dictionary] = []
	for i in f60 * step:
		if drive.is_valid():
			drive.call(i)
		await physics_frame
		if is_instance_valid(a):
			ta.append(_snap(a))
		if is_instance_valid(b):
			tb.append(_snap(b))
	return [ta, tb]


func _f60(ticks: int) -> float:
	return float(ticks) / step


static func _mean(t: Array, from: int, to: int, key: String) -> float:
	var sum := 0.0
	for i in range(from, to):
		sum += float(t[i][key])
	return sum / maxi(1, to - from)


static func _mean_vx(t: Array, from: int, to: int) -> float:
	var sum := 0.0
	for i in range(from, to):
		sum += t[i].v.x
	return sum / maxi(1, to - from)


## First tick at or after `from` where `test` holds for `hold` ticks in a row.
static func _sustained(t: Array, from: int, hold: int, test: Callable) -> int:
	var run := 0
	for i in range(from, t.size()):
		run = run + 1 if test.call(t[i]) else 0
		if run >= hold:
			return i - hold + 1
	return -1


# ---------------------------------------------------------------- A. locomotion

func _steady(running: bool) -> Dictionary:
	_setup()
	a = _fighter(0, 1)
	await _wait(SETTLE_F60)
	var x0 := _com(a).x
	var idle_lean := _lean(a, 1)
	var idle_y := a.pelvis.global_position.y
	a.set_move(1.0, running)
	var t: Array = (await _record(240))[0]
	var speed: float = (t[-1].c.x - t[120 * step - 1].c.x) / 2.0
	return {"t": t, "speed": speed, "x0": x0, "idle_lean": idle_lean, "idle_y": idle_y}


func _locomotion() -> void:
	var walk := await _steady(false)
	_len("loco.walk.speed", walk.speed, "m/s")

	var run := await _steady(true)
	var speed: float = run.speed
	var t: Array = run.t
	_len("loco.run.speed", speed, "m/s")
	var k := _sustained(t, 0, 1, func(s): return s.v.x >= 0.9 * speed)
	if k < 0:
		_miss("loco.run.t90")
	else:
		_out("loco.run.t90", _f60(k + 1), "F60")
		_len("loco.run.d90", t[k].c.x - run.x0)
	_out("loco.lean.idle", run.idle_lean, "deg")
	_out("loco.lean.run_steady", _mean(t, 120 * step, t.size(), "lean"), "deg")
	var fwd := -INF
	var back := INF
	for i in 45 * step:
		fwd = maxf(fwd, t[i].lean)
		back = minf(back, t[i].lean)
	_out("loco.lean.start_max_fwd", fwd, "deg")
	_out("loco.lean.start_min", back, "deg")

	# Run to stop (continues the same steady run).
	var x0 := _com(a).x
	a.set_move(0.0, false)
	t = (await _record(150))[0]
	var limit := 0.1 * speed
	k = _sustained(t, 0, 20 * step, func(s): return absf(s.v.x) <= limit)
	if k < 0:
		_miss("loco.stop.time", "never below 10% run speed")
	else:
		_out("loco.stop.time", _f60(k + 1), "F60")
		_len("loco.stop.distance", t[k].c.x - x0)
	_len("loco.stop.final_drift", t[-1].c.x - x0)
	fwd = -INF
	back = INF
	for i in 60 * step:
		fwd = maxf(fwd, t[i].lean)
		back = minf(back, t[i].lean)
	_out("loco.lean.brake_max_fwd", fwd, "deg")
	_out("loco.lean.brake_max_back", back, "deg")

	# Reversal.
	await _steady(true)
	x0 = _com(a).x
	a.set_move(-1.0, true)
	t = (await _record(180))[0]
	k = _sustained(t, 0, 1, func(s): return s.v.x <= 0.0)
	if k < 0:
		_miss("loco.reverse.t_zero")
	else:
		_out("loco.reverse.t_zero", _f60(k + 1), "F60")
	k = _sustained(t, 0, 1, func(s): return s.v.x <= -0.9 * speed)
	if k < 0:
		_miss("loco.reverse.t90")
	else:
		_out("loco.reverse.t90", _f60(k + 1), "F60")
	var far := x0
	for s: Dictionary in t:
		far = maxf(far, s.c.x)
	_len("loco.reverse.overshoot", far - x0)

	await _jump_landing("run", speed)
	await _jump_landing("release", speed)
	await _jump_landing("stand", speed)


## kind: "run" keeps the stick held, "release" runs, jumps and lets go in the
## air (lands into stand), "stand" is a neutral jump from idle.
func _jump_landing(kind: String, speed: float) -> void:
	var idle_y := 0.0
	if kind == "stand":
		_setup()
		a = _fighter(0, 1)
		await _wait(SETTLE_F60)
		idle_y = a.pelvis.global_position.y
	else:
		var base := await _steady(true)
		idle_y = base.idle_y
	var y0 := _com(a).y
	a.press(&"jump")
	var drive := func(i: int) -> void:
		if kind == "release" and i == 20 * step:
			a.set_move(0.0, false)
	var t: Array = (await _record(180, drive))[0]
	var id := "loco.jump_%s" % kind
	var up := _sustained(t, 0, 1, func(s): return s.feet > 0.12)
	if up < 0:
		_miss(id, "never left floor")
		return
	var down := _sustained(t, up + 1, 1, func(s): return s.feet <= 0.05 and s.v.y <= 0.5)
	if down < 0:
		_miss(id, "never landed")
		return
	var apex := y0
	for i in down:
		apex = maxf(apex, t[i].c.y)
	_len(id + ".apex_rise", apex - y0)
	_out(id + ".airtime", _f60(down - up), "F60")
	var before: float = t[maxi(0, down - 2 * step)].v.x
	var after: float = _mean_vx(t, down + 4 * step, down + 8 * step)
	_len(id + ".vx_before", before, "m/s")
	_len(id + ".vx_after6", after, "m/s")
	if absf(before) > 0.5:
		_out(id + ".speed_kept", 100.0 * after / before, "%")
	var k := -1
	if kind == "run":
		var low := INF
		for i in range(down, mini(t.size(), down + 45 * step)):
			low = minf(low, t[i].v.x)
		_len(id + ".vx_min_after", low, "m/s")
		var last_slow := down - 1
		for i in range(down, mini(t.size(), down + 60 * step)):
			if t[i].v.x < 0.9 * speed:
				last_slow = i
		_out(id + ".delay_to_90pct", _f60(last_slow + 1 - down), "F60")
	else:
		k = _sustained(t, down, 12 * step, func(s): return absf(s.v.x) < 0.2 and absf(s.p.y - idle_y) < 0.05)
		if k < 0:
			_miss(id + ".delay_to_stand", "not settled")
		else:
			_out(id + ".delay_to_stand", _f60(k - down), "F60")


# ---------------------------------------------------------------- B. hits

func _hits() -> void:
	await _hit("light_punch", [&"punch"], [0.86, 0.75, 1.0])
	await _hit("light_kick", [&"kick"], [0.86, 0.75, 1.0])
	await _hit("heavy_punch", [&"heavy_punch"], [0.86, 0.75, 1.0])
	await _hit("heavy_kick", [&"heavy_kick"], [1.26, 1.05, 0.86])
	for n in 8:
		var moves: Array[StringName] = []
		var label := "string_"
		for bit in [4, 2, 1]:
			moves.append(&"kick" if n & bit else &"punch")
			label += "K" if n & bit else "P"
		await _hit(label, moves, [0.86, 0.75, 1.0])


func _hit(label: String, moves: Array, gaps: Array) -> void:
	var id := "hit." + label
	var best := 0
	for gap: float in gaps:
		_setup()
		a = _fighter(0, 1)
		b = _fighter(gap, -1)
		await _wait(SETTLE_F60)
		var pressed := [1]
		var contacts: Array[int] = []
		var hp := [b.health]
		a.press(moves[0], Vector2.RIGHT)
		var drive := func(i: int) -> void:
			if b.health < hp[0]:
				hp[0] = b.health
				contacts.append(i - 1)
			var n: int = pressed[0]
			if n < moves.size() and a.action != &"" and a._combo_step == n - 1 \
					and a._combo_buffer == &"" and a.frame >= a._window().x:
				a.press(moves[n])
				pressed[0] = n + 1
		var traces := await _record(360, drive)
		best = maxi(best, contacts.size())
		if contacts.size() < moves.size():
			continue
		_out(id + ".gap", gap, "m start")
		for i in range(1, moves.size()):
			_out(id + ".interval%d" % i, _f60(contacts[i] - contacts[i - 1]), "F60")
		_out(id + ".first_contact", _f60(contacts[0] + 1), "F60 after press")
		_reaction(id, traces[1], contacts[moves.size() - 1])
		return
	_miss(id, "landed %d/%d" % [best, moves.size()])


## Victim reaction after the contact tick. "Away" is +x.
func _reaction(id: String, t: Array, hit: int) -> void:
	var before: Dictionary = t[maxi(0, hit - 1)]
	var origin: Vector3 = before.p
	for at: int in AT:
		var i := mini(t.size() - 1, hit + at * step)
		_len(id + ".dx+%d" % at, t[i].p.x - origin.x)
		_len(id + ".dy+%d" % at, t[i].p.y - origin.y)
	var peak := 0.0
	var peak_pelvis := 0.0
	var rise := 0.0
	var reach := 0.0
	var clearance := 0.0
	for i in range(hit, mini(t.size(), hit + 150 * step)):
		peak = maxf(peak, t[i].v.length())
		peak_pelvis = maxf(peak_pelvis, t[i].pv.length())
		rise = maxf(rise, t[i].p.y - origin.y)
		reach = maxf(reach, t[i].p.x - origin.x)
		clearance = maxf(clearance, t[i].low)
	_len(id + ".peak_speed_com", peak, "m/s")
	_len(id + ".peak_speed_pelvis", peak_pelvis, "m/s")
	var lv: Vector3 = t[mini(t.size() - 1, hit + 2 * step)].v
	_len(id + ".launch_speed", Vector2(lv.x, lv.y).length(), "m/s")
	_out(id + ".launch_angle", rad_to_deg(atan2(lv.y, lv.x)), "deg")
	_len(id + ".peak_rise_pelvis", rise)
	_len(id + ".peak_clearance", clearance)
	_len(id + ".max_dx", reach)
	_len(id + ".final_dx", t[-1].p.x - origin.x)

	var up := _sustained(t, hit, 2 * step, func(s): return s.low > 0.05)
	var down := -1
	if up >= 0 and up < hit + 30 * step:
		down = _sustained(t, up + 1, 1, func(s): return s.low <= 0.03)
		if down < 0:
			_miss(id + ".flight_time", "never landed")
		else:
			_out(id + ".flight_time", _f60(down - up), "F60")
	else:
		_out(id + ".flight_time", 0.0, "F60")

	var free := _sustained(t, hit + 1, 1, func(s): return not s.stun)
	if free < 0:
		_miss(id + ".control_back", "still in hitstun")
	else:
		_out(id + ".control_back", _f60(free - hit), "F60")
	var idle_y: float = before.p.y
	var guard := _sustained(t, hit + 2 * step, 12 * step, func(s):
		return not s.stun and absf(s.lean) < 15.0 and absf(s.p.y - idle_y) < 0.08 and s.v.length() < 0.4)
	if guard < 0:
		_miss(id + ".posture_back", "not settled")
	else:
		_out(id + ".posture_back", _f60(guard - hit), "F60")

	# Knockdown: the trunk (pelvis, torso or head) reaches the floor.
	var floored := _sustained(t, hit + 1, 1, func(s): return s.trunk <= 0.04)
	_out(id + ".knockdown", "yes" if floored >= 0 else "no", "-")
	if floored < 0:
		return
	var rose := _sustained(t, floored, 1, func(s): return not s.kd)
	var end := rose if rose > floored else t.size() - 1
	var stop := _sustained(t, floored, 6 * step, func(s): return absf(s.v.x) < 0.2)
	if stop < 0:
		stop = end
	_len(id + ".slide_distance", t[stop].p.x - t[floored].p.x)
	var bounce := 0.0
	var left := false
	for i in range(floored + 1, end + 1):
		if t[i].trunk > 0.04:
			left = true
			bounce = maxf(bounce, t[i].trunk)
		elif left:
			break
	_len(id + ".bounce_height", bounce)
	if free >= 0:
		_out(id + ".time_down_to_control", _f60(free - floored), "F60")
	if rose >= 0:
		_out(id + ".time_down_to_rise", _f60(rose - floored), "F60")


# ---------------------------------------------------------------- C. chi

func _chi() -> void:
	await _firefly()
	await _ball()
	for orbs in [1, 2]:
		await _slam(orbs)
	await _meditate()


func _firefly() -> void:
	_setup()
	a = _fighter(0, 1)
	await _wait(SETTLE_F60)
	var x0 := _com(a).x
	a.chi = 1
	a.press(&"firefly", Vector2.RIGHT)
	var t: Array = (await _record(180))[0]
	var go := _sustained(t, 0, 1, func(s): return s.v.x > 3.0)
	if go < 0:
		_miss("chi.firefly.dash", "no dash")
		return
	_out("chi.firefly.startup", _f60(go + 1), "F60")
	var peak := 0.0
	for s: Dictionary in t:
		peak = maxf(peak, s.v.x)
	_len("chi.firefly.peak_speed", peak, "m/s")
	var slow := _sustained(t, go, 4 * step, func(s): return s.v.x < 3.0)
	if slow > go:
		_out("chi.firefly.dash_time", _f60(slow - go), "F60")
		_len("chi.firefly.mean_speed", (t[slow].c.x - t[go].c.x) / (_f60(slow - go) / 60.0), "m/s")
		_len("chi.firefly.dash_distance", t[slow].c.x - x0)
	_len("chi.firefly.total_distance", t[-1].c.x - x0)
	await _projectile_hit("chi.firefly_victim", &"firefly", 3.7, Vector2.RIGHT)


## One-press chi move against a standing victim `gap` metres away.
func _projectile_hit(id: String, move: StringName, gap: float, aim: Vector2) -> void:
	_setup()
	a = _fighter(0, 1)
	b = _fighter(gap, -1)
	await _wait(SETTLE_F60)
	a.chi = 1
	a.press(move, aim)
	var traces := await _record(240)
	var t: Array = traces[1]
	var hit := _sustained(t, 0, 1, func(s): return s.hp < 100)
	if hit < 0:
		_miss(id, "gap %.2f m" % gap)
		return
	_out(id + ".contact", _f60(hit + 1), "F60 after press")
	_reaction(id, t, hit)


func _ball() -> void:
	_setup()
	a = _fighter(0, 1)
	await _wait(SETTLE_F60)
	a.chi = 5
	a.press(&"lightning_ball", Vector2(1, 0.14), true)
	var debits: Array[int] = []
	var last := [5]
	var drive := func(i: int) -> void:
		if a.chi < last[0]:
			last[0] = a.chi
			debits.append(i)
	await _record(170, drive)
	if debits.is_empty():
		_miss("chi.ball.charge", "no orb spent")
	for i in debits.size():
		_out("chi.ball.orb%d_at" % (i + 1), _f60(debits[i]), "F60 after press")
	if debits.size() >= 3:
		_out("chi.ball.charge_interval", _f60(debits[-1] - debits[1]) / (debits.size() - 2), "F60")
	await _ball_flight("chi.ball.charged", true)

	_setup()
	a = _fighter(0, 1)
	await _wait(SETTLE_F60)
	a.chi = 1
	a.press(&"lightning_ball", Vector2(1, 0.14))
	await _ball_flight("chi.ball.tap", false)
	await _projectile_hit("chi.ball_victim", &"lightning_ball", 3.7, Vector2(1, 0.14))


## Releases (or waits for) the shot and follows the ball position.
func _ball_flight(id: String, release: bool) -> void:
	if release:
		a.release_action()
	var path: Array[Vector3] = []
	var born := -1
	for i in 150 * step:
		await physics_frame
		if not a._projectiles.is_empty():
			if born < 0:
				born = i
			path.append(a._projectiles[0].position)
		elif born >= 0:
			break
	if path.size() <= 6 * step:
		_miss(id, "no ball in flight")
		return
	_out(id + ".launch_delay", _f60(born + 1), "F60 after release" if release else "F60 after press")
	var d: Vector3 = path[6 * step] - path[0]
	_len(id + ".speed_first6", d.length() / 0.1, "m/s")
	_len(id + ".speed_x", d.x / 0.1, "m/s")
	_out(id + ".flight_time", _f60(path.size()), "F60")
	_len(id + ".range", path[-1].x - path[0].x)
	_len(id + ".start_height", path[0].y)


func _slam(orbs: int) -> void:
	var id := "chi.slam%dorb" % orbs
	_setup()
	a = _fighter(0, 1)
	await _wait(SETTLE_F60)
	a.chi = orbs
	var y0 := a.pelvis.global_position.y
	a.press(&"slam")
	var t: Array = (await _record(150))[0]
	var down_hand := 0.0
	var down_body := 0.0
	var rise := 0.0
	var top_hand := 0.0
	for i in range(2 * step, t.size()):
		# 2 F60 finite difference, identical window at both rates.
		var v: float = (t[i].hand.y - t[i - 2 * step].hand.y) * 30.0
		down_hand = maxf(down_hand, -v)
		down_body = maxf(down_body, -t[i].v.y)
		rise = maxf(rise, t[i].p.y - y0)
		top_hand = maxf(top_hand, t[i].hand.y)
	_len(id + ".hand_descent_speed", down_hand, "m/s")
	_len(id + ".com_descent_speed", down_body, "m/s")
	_len(id + ".pelvis_rise", rise)
	_len(id + ".hand_top", top_hand)

	var first := INF
	var arrivals := {}
	for dist: float in [0.5, 1.0, 1.5, 2.0, 2.5, 3.0]:
		_setup()
		a = _fighter(0, 1)
		b = _fighter(dist, -1)
		await _wait(SETTLE_F60)
		var x0 := a.pelvis.global_position.x
		var gap := b.pelvis.global_position.x - x0
		a.chi = orbs
		a.press(&"slam")
		var traces := await _record(240)
		var v: Array = traces[1]
		var label := "%s.at%.1fm" % [id, dist]
		var hit := _sustained(v, 0, 1, func(s): return s.hp < 100)
		if hit < 0:
			_miss(label, "wave never hit")
			continue
		arrivals[dist] = hit
		first = minf(first, hit)
		_out(label + ".arrival", _f60(hit + 1), "F60 after press")
		_len(label + ".gap_at_press", gap)
		var origin: Vector3 = v[maxi(0, hit - 1)].p
		var lv: Vector3 = v[mini(v.size() - 1, hit + 2 * step)].v
		_len(label + ".push_speed", Vector2(lv.x, lv.y).length(), "m/s")
		_out(label + ".push_angle", rad_to_deg(atan2(lv.y, lv.x)), "deg")
		var rise2 := 0.0
		var speed := 0.0
		for i in range(hit, mini(v.size(), hit + 120 * step)):
			rise2 = maxf(rise2, v[i].p.y - origin.y)
			speed = maxf(speed, v[i].v.length())
		_len(label + ".push_peak_speed", speed, "m/s")
		_len(label + ".push_peak_rise", rise2)
		_len(label + ".push_dx30", v[mini(v.size() - 1, hit + 30 * step)].p.x - origin.x)
		_len(label + ".push_final_dx", v[-1].p.x - origin.x)
		_out(label + ".damage", 100 - int(v[-1].hp), "hp")
	# Wave radius over time: extra F60 after the earliest arrival.
	for dist: float in arrivals:
		_out("%s.wave_reaches_%.1fm" % [id, dist], _f60(int(arrivals[dist] - first)), "F60 after first arrival")


func _meditate() -> void:
	_setup()
	a = _fighter(0, 1)
	await _wait(SETTLE_F60)
	var y0 := a.pelvis.global_position.y
	a.health = 30
	a.chi = 5
	a.press(&"meditate", Vector2.ZERO, true)
	var t: Array = (await _record(260))[0]
	var pulses: Array[int] = []
	var hp := 30
	var rise := 0.0
	var clearance := 0.0
	for i in t.size():
		if t[i].hp > hp:
			_out("chi.meditate.heal%d" % (pulses.size() + 1), int(t[i].hp) - hp, "hp")
			hp = t[i].hp
			pulses.append(i)
		rise = maxf(rise, t[i].p.y - y0)
		clearance = maxf(clearance, t[i].low)
	if pulses.is_empty():
		_miss("chi.meditate.pulse")
	else:
		_out("chi.meditate.first_pulse", _f60(pulses[0] + 1), "F60 after press")
		for i in range(1, pulses.size()):
			_out("chi.meditate.interval%d" % i, _f60(pulses[i] - pulses[i - 1]), "F60")
	_len("chi.meditate.pelvis_rise_max", rise)
	_len("chi.meditate.pelvis_rise_mean", _mean_rise(t, 64 * step, 180 * step, y0))
	_len("chi.meditate.lowest_point_max", clearance)


static func _mean_rise(t: Array, from: int, to: int, y0: float) -> float:
	var sum := 0.0
	for i in range(from, to):
		sum += t[i].p.y - y0
	return sum / maxi(1, to - from)


# ---------------------------------------------------------------- D. debris

func _debris() -> void:
	for kind: String in ["clay_pot", "gold_pot", "crate"]:
		await _break(kind, "rest", Vector3.ZERO)
		await _break(kind, "thrown", Vector3(10, 0, 0))


## Shatters one prop 1 m above the floor and tracks every fragment.
func _break(kind: String, label: String, incoming: Vector3) -> void:
	var id := "break.%s_%s" % [kind, label]
	_setup()
	var prop: WeaponProp = load("res://scenes/props/%s.tscn" % kind).instantiate()
	prop.position = Vector3(0, 1.0, 0)
	arena.add_child(prop)
	var origin := prop.global_position
	if not prop.shatter(maxf(prop.break_impulse, 20.0), incoming):
		_miss(id, "did not break")
		return
	var debris: Node = null
	for child in arena.get_children():
		if child.get_script() == Debris:
			debris = child
	if not debris:
		_miss(id, "no debris")
		return
	var pieces: Array[RigidBody3D] = []
	for child in debris.get_children():
		if child is RigidBody3D:
			pieces.append(child)
	var n := pieces.size()
	_out(id + ".pieces", n, "count")
	if n == 0:
		return
	var start: Array[Vector3] = []
	var speed: Array[float] = []
	var top: Array[float] = []
	var bounces: Array[int] = []
	var falling: Array[bool] = []
	var far: Array[float] = []
	for piece in pieces:
		start.append(piece.global_position)
		speed.append(0.0)
		top.append(0.0)
		bounces.append(0)
		falling.append(false)
		far.append(0.0)
	var life := -1
	for i in 360 * step:
		await physics_frame
		if not is_instance_valid(debris):
			life = i + 1
			break
		for j in n:
			var piece := pieces[j]
			if not is_instance_valid(piece):
				continue
			var v := piece.linear_velocity
			# Outward speed 2 F60 after the burst, same instant at both rates.
			if i == 2 * step - 1:
				speed[j] = v.length()
			top[j] = maxf(top[j], piece.global_position.y - start[j].y)
			if v.y < -0.6:
				falling[j] = true
			elif falling[j] and v.y > 0.25:
				bounces[j] += 1
				falling[j] = false
			var d := piece.global_position - origin
			far[j] = Vector2(d.x, d.z).length()
	_len(id + ".outward_speed_mean", _avg(speed), "m/s")
	_len(id + ".outward_speed_max", speed.max(), "m/s")
	_len(id + ".peak_rise_mean", _avg(top))
	_len(id + ".peak_rise_max", top.max())
	_out(id + ".bounces_mean", _avg(bounces), "count")
	_out(id + ".bounces_max", bounces.max(), "count")
	_len(id + ".spread_mean", _avg(far))
	_len(id + ".spread_max", far.max())
	if life < 0:
		_miss(id + ".lifetime", "still alive after 360")
	else:
		_out(id + ".lifetime", _f60(life), "F60")


static func _avg(values: Array) -> float:
	var sum := 0.0
	for v in values:
		sum += float(v)
	return sum / maxi(1, values.size())
