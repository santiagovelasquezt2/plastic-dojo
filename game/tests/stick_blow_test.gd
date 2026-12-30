extends SceneTree
## Blows and grabs with the stick held, as a thumb does it in a fight. In reach of the rival
## the feet are planted: the stick aims the blow and does not push him through.
## Target rhythm: the run ends 1.1 m from the rival as the first punch starts,
## a string stays within .85 m, and the fighter closes in on a rival out of reach.
## 3 to 6 frames after the last punch the fighter runs on beneath a launched rival;
## 25 frames after the last kick the fighter steps off.
## DualSense in seat 1, Xbox pad in seat 2, in a real match. Times are 60 Hz frames.

const Router := preload("res://scripts/input/pad_router.gd")
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const MAIN := preload("res://scenes/main.tscn")
const PADS := ["DualSense Wireless Controller", "Xbox Series X Controller"]
const PUNCH := JOY_BUTTON_X
const KICK := JOY_BUTTON_Y
const EVERY := {PUNCH: 16, KICK: 24} # A steady rhythm that links the blows.
const LINKS := {PUNCH: 3, KICK: 4}
const DAMAGE := {PUNCH: 24, KICK: 36}

var pads: Router
var hz := 60
var checks := 0
var failures := 0
var main: Node
var arena: Node


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, got = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 40:
			printerr("[BLOW] FAIL %d Hz %s got %s" % [hz, label, got])


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	pads = root.get_node("Pads")
	pads.deadzone = 0
	for id in 2:
		pads.simulate_connect(id, PADS[id], "guid%d" % id)
		pads.join(id, id)
	_check(pads.seat_kinds.slice(0, 2) == [&"playstation", &"xbox"], "one PS5 pad and one Xbox pad", pads.seat_kinds)
	main = MAIN.instantiate()
	root.add_child(main)
	main.player_count = 2
	main.bot_seats.clear()
	main._start_match("Glade", "Deathmatch", false, 600, 0, false)
	arena = main.get_node("GladeMatch")
	arena._pickups = arena.Pickups.new(1) # No loose equipment in the way.
	arena._pickups._ticks = 1 << 40
	await _one_blow()
	await _let_go_early()
	await _strings()
	await _long_step()
	await _follows()
	await _steps_off()
	await _air()
	await _fetch()
	main.free()
	for id in 2:
		_let_go(id)
		pads.leave(id)
		pads.simulate_disconnect(id)
	print("[BLOW] %s %d Hz checks=%d failures=%d" % ["PASS" if failures == 0 else "FAIL", hz, checks, failures])
	quit(int(failures > 0))


func _stick(id: int, v: Vector2) -> void:
	pads.simulate_motion(id, JOY_AXIS_LEFT_X, v.x)
	pads.simulate_motion(id, JOY_AXIS_LEFT_Y, -v.y)


func _let_go(id: int) -> void:
	for axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		if Input.get_joy_axis(id, axis) != 0:
			pads.simulate_motion(id, axis, 0)
	for button in [PUNCH, KICK, JOY_BUTTON_A, JOY_BUTTON_RIGHT_SHOULDER]:
		if Input.is_joy_button_pressed(id, button):
			pads.simulate_button(id, button, false)


func _wait(frames: float) -> void:
	for i in roundi(frames * hz / 60):
		await physics_frame


func _place(f: Fighter, x: float) -> void:
	var shift := x - f.pelvis.global_position.x
	for part in f._parts:
		part.global_position.x += shift


## Seat `id` strikes a rival who stands still.
## way: "rest" and "held" are the stick during the whole blow. "turn" is a stick to a
## rival behind him, pushed with the press. "run" is a run of 2.2 m into the press.
## after: the stick from the first contact of the last blow on, 1 to the rival, -1 away.
func _strike(id: int, button: JoyButton, links: int, way: String, gap: float, after := 1) -> Dictionary:
	for seat in 2:
		_let_go(seat)
	arena._spawn_pair()
	await _wait(20)
	var a: Fighter = arena.fighters[id]
	var b: Fighter = arena.fighters[1 - id]
	var dir := -a.facing if way == "turn" else a.facing
	_place(a, -2.4 * dir)
	_place(b, (-2.4 + gap + (2.2 if way == "run" else 0.0)) * dir)
	await _wait(12)
	if way != "rest":
		_stick(id, Vector2(dir, 0))
	if way == "run":
		for i in hz:
			if (b.pelvis.global_position.x - a.pelvis.global_position.x) * dir <= gap:
				break
			await physics_frame
	var got := {hits = [], path = [], free = INF, hurt = b.health, launched = false, leaves = INF, struck = false, top = 0.0}
	var from := a.pelvis.global_position.x
	var step := hz / 60
	var left := 0
	for i in (links * EVERY[button] + 60) * step:
		var beat: int = i % (EVERY[button] * step)
		if i / step / EVERY[button] < links:
			if beat == 0:
				pads.simulate_button(id, button, true)
			elif beat == 5 * step:
				pads.simulate_button(id, button, false)
		var health := b.health
		await physics_frame
		var now := float(i + 1) / step
		if b.health < health:
			got.hits.append(now)
			if got.hits.size() == links and way != "rest":
				_stick(id, Vector2(dir * after, 0))
		got.launched = got.launched or b._hit_state == Fighter.HitTier.LAUNCH
		got.struck = got.struck or a.action != &""
		got.top = maxf(got.top, a._velocity().x * dir)
		if got.leaves == INF and got.hits.size() == links and a._velocity().x * dir * after > .5 * Fighter.RUN:
			got.leaves = now
		if got.free == INF:
			got.path.append((a.pelvis.global_position.x - from) * dir)
			if got.struck and a.action == &"" and i >= (links - 1) * EVERY[button] * step + step:
				got.free = now
				left = 12 * step
		else:
			left -= 1
			if left == 0:
				break
	got.hurt -= b.health
	return got


static func _span(path: Array) -> float:
	return path.max() - path.min()


## Way from the press to the last contact.
func _approach(got: Dictionary) -> float:
	return _span(got.path.slice(0, roundi(got.hits[-1] * hz / 60))) if got.hits else INF


## The old blow took the full speed of the run with it: 2.4 m for a jab at nothing.
func _one_blow() -> void:
	for id in 2:
		for button in [PUNCH, KICK]:
			var blow := "%s %s" % [PADS[id], "punch" if button == PUNCH else "kick"]
			var still := {}
			for way in ["rest", "held", "run", "turn"]:
				for gap in [.8, 1.1]:
					var got := await _strike(id, button, 1, way, gap)
					var label := "%s, stick %s, %.1f m: " % [blow, way, gap]
					_check(got.hits.size() == 1, label + "hits", got.hits)
					_check(got.hits.size() == 1 and got.hits[0] <= (9 if button == PUNCH else 11.5), label + "in time", got.hits)
					var way_out := _span(got.path)
					_check(way_out < .75, label + "stays on his spot", way_out)
					if way == "rest":
						still[gap] = got
					elif way == "held":
						# A kick with the stick at rest rocks him back .2 m. A held stick keeps the ground.
						var lost := 0.0
						for k in mini(got.path.size(), still[gap].path.size()):
							lost = maxf(lost, still[gap].path[k] - got.path[k])
						_check(lost < .05, label + "gives no ground", lost)
						_check(got.path[-1] < .3, label + "gains no ground", got.path[-1])
						_check(absf(got.free - still[gap].free) < .1, label + "as long as with the stick at rest", [got.free, still[gap].free])
			for way in ["held", "run", "turn"]:
				var got := await _strike(id, button, 1, way, 3.6)
				_check(got.hits.is_empty() and got.struck and _span(got.path) < (1.1 if way == "run" else .85),
						"%s, stick %s, nobody there: stays" % [blow, way], _span(got.path))
			var close := await _strike(id, button, 1, "held", 1.7)
			_check(close.hits.size() == 1 and close.path[-1] > .6 and close.path[-1] < 1.1, blow + ": steps up to a rival 1.7 m away", [close.hits, close.path[-1]])


## The thumb lets go of a small tilt just after the press. The end of the walk used to go on
## in the kick and threw him .6 m back.
func _let_go_early() -> void:
	for id in 2:
		for tilt in [.45, .65, .85, 1.0]:
			for early in [6, 2, 0]:
				for seat in 2:
					_let_go(seat)
				arena._spawn_pair()
				await _wait(20)
				var f: Fighter = arena.fighters[id]
				var dir := f.facing
				_place(f, -3.4 * dir)
				_place(arena.fighters[1 - id], 5.5 * dir)
				await _wait(12)
				_stick(id, Vector2(dir * tilt, 0))
				await _wait(26)
				pads.simulate_button(id, KICK, true)
				var from := f.pelvis.global_position.x
				var back := 0.0
				for i in 30 * hz / 60:
					if i == early * hz / 60:
						_stick(id, Vector2.ZERO)
					await physics_frame
					back = maxf(back, (from - f.pelvis.global_position.x) * dir)
				_check(back < .33, "%s kick, tilt %.2f let go %d frames later: not thrown back" % [PADS[id], tilt, early], back)


## The whole string stays on the rival. After the last kick he used to run 3 m through him.
func _strings() -> void:
	var id := 0
	for button in [PUNCH, KICK]:
		for way in ["held", "run", "turn"]:
			for gap in [.75, 1.2]:
				id = 1 - id
				var links: int = LINKS[button]
				var got := await _strike(id, button, links, way, gap)
				var label := "%s string of %d, stick %s, %.2f m: " % [PADS[id], links, way, gap]
				_check(got.hits.size() == links and got.hurt == DAMAGE[button] and got.launched, label + "connects", [got.hits, got.hurt])
				_check(_approach(got) < (1.3 if button == PUNCH else 1.9), label + "stays on the rival", _approach(got))
				if button == KICK:
					_check(got.path[-1] < 2, label + "stands on his leg after the last kick", got.path[-1])


## A rival 2.0 to 2.3 m away. He keeps closing in while the fist is out, until it lands.
## With his feet planted by then he stopped short, and the string lost its launch. Out of a
## run the step of the punch does not add to the run: 10 m/s looked like a dash.
func _long_step() -> void:
	var id := 0
	for way in ["held", "run"]:
		for gap in [2.0, 2.15, 2.3]:
			id = 1 - id
			var label := "%s punch, stick %s, %.2f m: " % [PADS[id], way, gap]
			var got := await _strike(id, PUNCH, 1, way, gap)
			_check(got.hits.size() == 1, label + "lands", got.hits)
			_check(got.path[-1] < gap - .65, label + "stops in front of him", got.path[-1])
			if way == "run":
				_check(got.top < 1.1 * Fighter.RUN, label + "no faster than the run", got.top)
			got = await _strike(id, PUNCH, 3, way, gap)
			_check(got.hits.size() == 3 and got.hurt == DAMAGE[PUNCH] and got.launched, label + "the string launches", [got.hits, got.hurt])


## The first blow sends the rival out of reach. With the stick to him the next one still
## lands. The second kick comes from the leg he stood on. It used to trail behind him with a
## locked knee and catch on the floor.
func _follows() -> void:
	for id in 2:
		for button in [PUNCH, KICK]:
			for way in ["held", "rest"]:
				for seat in 2:
					_let_go(seat)
				arena._spawn_pair()
				await _wait(20)
				var a: Fighter = arena.fighters[id]
				var b: Fighter = arena.fighters[1 - id]
				var dir := a.facing
				_place(a, -2.4 * dir)
				_place(b, -1.4 * dir)
				await _wait(12)
				if way == "held":
					_stick(id, Vector2(dir, 0))
				var hits := 0
				for i in 2 * EVERY[button] * hz / 60:
					var beat: int = i % (EVERY[button] * hz / 60)
					if beat == 0:
						pads.simulate_button(id, button, true)
					elif beat == 5 * hz / 60:
						pads.simulate_button(id, button, false)
					var health := b.health
					await physics_frame
					if b.health < health:
						hits += 1
						if hits == 1:
							_place(b, a.pelvis.global_position.x + 1.9 * dir)
				_check(hits == (2 if way == "held" else 1), "%s second %s, stick %s, rival out of reach" % [
						PADS[id], "punch" if button == PUNCH else "kick", way], hits)


## The last punch launches the rival and he runs on beneath him. After the last kick he
## first puts his foot down. With the stick at rest he plays the whole follow-through.
func _steps_off() -> void:
	for id in 2:
		for button in [PUNCH, KICK]:
			for way in ["held", "rest"]:
				for after in [1, -1]:
					if way == "rest" and after < 0:
						continue
					var links: int = LINKS[button]
					var got := await _strike(id, button, links, way, .9, after)
					var label := "%s %s, stick %s %d: " % [PADS[id], "last punch" if button == PUNCH else "last kick", way, after]
					_check(got.hits.size() == links, label + "connects", got.hits)
					if got.hits.size() != links:
						continue
					var lock: float = got.free - got.hits[-1]
					var leaves: float = got.leaves - got.hits[-1]
					if way == "rest":
						_check(lock >= 26, label + "follows through", lock)
					elif button == PUNCH and after > 0:
						_check(leaves >= 3 and leaves <= 10, label + "is on his way 3 to 10 frames after the contact", leaves)
					else:
						_check(absf(lock - 22) <= 1, label + "is free 22 frames after the contact", lock)
						_check(leaves >= 22 and leaves <= 29, label + "is on his way 22 to 29 frames after the contact", leaves)


## In the air the approach goes on. Only a blow from the ground plants him.
func _air() -> void:
	for id in 2:
		for button in [PUNCH, KICK]:
			for seat in 2:
				_let_go(seat)
			arena._spawn_pair()
			await _wait(20)
			var a: Fighter = arena.fighters[id]
			var dir := a.facing
			_place(a, -4.0 * dir)
			_place(arena.fighters[1 - id], 5.5 * dir)
			await _wait(12)
			_stick(id, Vector2(dir, 0))
			await _wait(16)
			pads.simulate_button(id, JOY_BUTTON_A, true)
			await _wait(8)
			pads.simulate_button(id, button, true)
			var from := a.pelvis.global_position.x
			await _wait(20)
			var way := (a.pelvis.global_position.x - from) * dir
			_check(way > 1.4, "%s air %s out of a run flies on" % [PADS[id], "punch" if button == PUNCH else "kick"], way)


## R1 beside an object. A level stick walks, so it leaves the hand on its way to the
## floor. It used to turn the reach up again: a pot came 10 frames late, the rest not at all.
func _fetch() -> void:
	var id := 0
	for kind in ["clay_pot", "crate", "staff", "shuriken", "fish"]:
		for gap in [.45, .7]:
			id = 1 - id
			var still := INF
			for way in ["at rest", "held to it", "20 degrees up", "then away"]:
				for seat in 2:
					_let_go(seat)
				arena._spawn_pair()
				await _wait(20)
				var f: Fighter = arena.fighters[id]
				var dir := f.facing
				_place(f, -2.4 * dir)
				_place(arena.fighters[1 - id], 5.5 * dir)
				var prop: WeaponProp = load("res://scenes/props/%s.tscn" % kind).instantiate()
				arena.add_child(prop)
				prop.global_position = f._floor_point() + Vector3(gap * dir, .3, 0)
				await _wait(40)
				if way != "at rest":
					_stick(id, Vector2(dir, 0).rotated(deg_to_rad(20 * dir if way == "20 degrees up" else 0)))
				pads.simulate_button(id, JOY_BUTTON_RIGHT_SHOULDER, true)
				var caught := INF
				for i in 24 * hz / 60:
					if way == "then away" and i == 2 * hz / 60:
						_stick(id, Vector2(-dir, 0))
					await physics_frame
					if f.held_prop == prop:
						caught = (i + 1) * 60.0 / hz
						break
				if way == "at rest":
					still = caught
				_check(caught < INF and caught <= still + 1, "%s %s at %.2f m, stick %s: in the hand" % [PADS[id], kind, gap, way], [caught, still])
				if is_instance_valid(f.held_prop):
					f.held_prop.drop()
				prop.free()
				await physics_frame
