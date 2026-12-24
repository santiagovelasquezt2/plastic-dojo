extends SceneTree
const H := 1.70
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
var hz := 60
var stage: Node3D
var mode := "drop"

func _initialize() -> void:
	_run.call_deferred()

func _ticks(n: int) -> void:
	for _i in n:
		await physics_frame

func _spawn(pos: Vector3) -> ActiveRagdollFighter:
	var f: ActiveRagdollFighter = FIGHTER.instantiate()
	f.position = pos
	root.add_child(f)
	return f

func _minlimb(f) -> float:
	var m := INF
	for l: RigidBody3D in f.bodies.values():
		m = minf(m, l.global_position.y)
	return m

func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120]:
		hz = Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = hz
	stage = load("res://scenes/stages/whale_restaurant.tscn").instantiate()
	stage.scale = Vector3.ONE * H
	root.add_child(stage)
	await _ticks(3)
	var args := OS.get_cmdline_user_args()
	mode = args[0] if args.size() > 0 else "drop"
	print("[PROBE] hz=%d mode=%s water_y=%.3f" % [hz, mode, stage._water_y()])
	match mode:
		"drop": await _drop()
		"slam": await _slam()
		"launch": await _launch()
		"prop": await _prop()
		"deck": await _deck()
		"slam2": await _slam2()
		"embed": await _embed()
	quit(0)

# dense drop grid: fighter standing-start dropped from heights
func _drop() -> void:
	var esc := 0
	var n := 0
	for y in [1.0, 4.0, 8.0]:
		var x := -12.0
		while x <= 12.0001:
			var f := _spawn(Vector3(x, y, 0))
			var worst := INF
			var hp_t := -1.0
			for t in roundi(1.2 * hz):
				await physics_frame
				worst = minf(worst, _minlimb(f))
				if f.health <= 0 and hp_t < 0:
					hp_t = float(t) / hz
			var py: float = f.pelvis.global_position.y
			var over_dock: bool = x > -9.2 and x < 8.2
			n += 1
			var bad: bool = (over_dock and (worst < -0.3 or py < -0.3)) or (not over_dock and f.health > 0 and py < -1.5 and x > -9.0)
			if bad or (x < -9.5 and x > -9.0 and false):
				esc += 1
				print("[ESC] drop x=%.2f y=%.1f hz=%d worst=%.2f pelvis_y=%.2f hp=%d ko_t=%.2f" % [x, y, hz, worst, py, f.health, hp_t])
			elif int(roundf(x * 4)) % 8 == 0 and y == 4.0:
				print("[ok] drop x=%.2f y=%.1f worst=%.2f py=%.2f hp=%d ko_t=%.2f" % [x, y, worst, py, f.health, hp_t])
			f.free()
			await physics_frame
			x += 0.25
	print("[SUM] drop n=%d esc=%d hz=%d" % [n, esc, hz])

func _slam() -> void:
	var targets := {"dock": [[-8.0, 0.0], [-4.0, 0.0], [0.0, 0.0], [3.0, 0.0], [7.0, 0.0], [8.1, 0.0], [-9.2, 0.0]],
		"LeftShelf": [[-13.9, 6.09], [-12.5, 6.09], [-11.1, 6.09]],
		"Balcony": [[-1.6, 4.47], [0.0, 4.47], [1.5, 4.47]],
		"RightLower": [[6.4, 3.2], [7.5, 3.2], [8.9, 3.2]],
		"RightUpper": [[6.4, 7.8], [8.0, 7.8]]}
	var bad := 0
	for label in targets:
		for tgt in targets[label]:
			for v in [15.0, 30.0, 50.0]:
				for dx in [0.0, 0.5]:
					for kd in [false, true]:
						var f := _spawn(Vector3(tgt[0], tgt[1] + 1.4, 0))
						f.knocked_down = kd
						f._down_time = 1.0 if kd else 0.0
						f.grounded = false
						for l: RigidBody3D in f.bodies.values():
							l.linear_velocity = Vector3(v * dx, -v, 0)
						var worst := INF
						for t in roundi(0.8 * hz):
							await physics_frame
							worst = minf(worst, _minlimb(f))
						var py: float = f.pelvis.global_position.y
						var rel: float = py - tgt[1]
						if rel < -0.4 or worst < tgt[1] - 0.7:
							if tgt[0] > -9.3 and tgt[0] < 8.2 or label != "dock":
								bad += 1
								print("[ESC] slam %s x=%.2f v=%.0f vx=%.0f kd=%s hz=%d worst=%.2f pelvis_rel=%.2f hp=%d" % [label, tgt[0], v, v*dx, kd, hz, worst - tgt[1], rel, f.health])
						f.free()
						await physics_frame
	print("[SUM] slam esc=%d hz=%d" % [bad, hz])

func _launch() -> void:
	# lateral launches from each edge into water + water outcome
	for cfg in [[-9.0, 0.0, -1], [8.0, 0.0, 1], [-9.0, 0.0, 1], [8.0, 0.0, -1]]:
		for speed in [5.0, 12.0, 25.0, 45.0]:
			for up in [0.0, 8.0, 20.0]:
				var f := _spawn(Vector3(cfg[0], cfg[1] + 1.0, 0))
				f.knocked_down = true
				f._down_time = 1.0
				f.grounded = false
				for l: RigidBody3D in f.bodies.values():
					l.linear_velocity = Vector3(cfg[2] * speed, up, 0)
				var ko_t := -1.0
				var ent := 0
				var minp := INF
				for t in roundi(3.0 * hz):
					await physics_frame
					minp = minf(minp, f.pelvis.global_position.y)
					if f.health <= 0 and ko_t < 0:
						ko_t = float(t) / hz
				var p := f.pelvis.global_position
				var tag := "ok" if (ko_t >= 0 or (p.y > -0.1)) else "ESC-ALIVE-BELOW"
				print("[%s] launch x0=%.1f dir=%d v=%.0f up=%.0f hz=%d ko_t=%.2f hp=%d end=(%.1f,%.2f)" % [tag, cfg[0], cfg[2], speed, up, hz, ko_t, f.health, p.x, p.y])
				f.free()
				await physics_frame

func _prop() -> void:
	for kind in ["crate", "clay_pot", "gold_pot", "staff", "fish", "nunchaku", "shuriken", "noodles"]:
		for cfg in [[0.0, 1.0, -10.0], [0.0, 6.0, -40.0], [-4.0, 5.0, -25.0], [7.0, 3.0, -30.0], [-12.0, 3.0, -10.0], [12.0, 3.0, -10.0], [-30.0, 2.0, 0.0], [20.0, 4.0, 20.0], [0.0, 4.0, -40.0]]:
			var path := "res://scenes/props/%s.tscn" % kind
			var p: WeaponProp = load(path).instantiate()
			p.position = Vector3(cfg[0], cfg[1], 0)
			root.add_child(p)
			await physics_frame
			p.linear_velocity = Vector3(cfg[2] * 0.3 if cfg[0] > 15 else 0.0, cfg[2], 0) if cfg[2] != 0.0 else Vector3(0, 0, 0)
			if cfg[0] > 15:
				p.linear_velocity = Vector3(cfg[2], 0, 0)
			var mn := INF
			for t in roundi(3.0 * hz):
				await physics_frame
				if not is_instance_valid(p):
					break
				mn = minf(mn, p.global_position.y)
			if is_instance_valid(p):
				var q := p.global_position
				var floor_ok: bool = q.y > -1.6 or abs(q.x) > 9.3
				print("[%s] prop %s start=(%.0f,%.0f) v=%.0f hz=%d end=(%.2f,%.2f,%.2f) min_y=%.2f valid" % ["ok" if floor_ok else "ESC", kind, cfg[0], cfg[1], cfg[2], hz, q.x, q.y, q.z, mn])
				p.free()
			else:
				print("[ok] prop %s start=(%.0f,%.0f) freed" % [kind, cfg[0], cfg[1]])
			await physics_frame

func _deck() -> void:
	# one-way: pass up from below, standing, drop-through for each deck
	var decks := {"LeftShelf": [-12.5, 6.09], "Balcony": [0.0, 4.47], "RightLower": [7.5, 3.2], "RightUpper": [7.5, 7.8]}
	for label in decks:
		var d = decks[label]
		var f := _spawn(Vector3(d[0], d[1] - 1.3, 0))
		f.knocked_down = true
		f._down_time = 1.0
		f.grounded = false
		for l: RigidBody3D in f.bodies.values():
			l.linear_velocity = Vector3(0, 12.0, 0)
		var peak := -INF
		for t in roundi(0.9 * hz):
			await physics_frame
			peak = maxf(peak, f.pelvis.global_position.y)
		print("[deck] %s upward peak_rel=%.2f end_rel=%.2f hz=%d hp=%d" % [label, peak - d[1], f.pelvis.global_position.y - d[1], hz, f.health])
		f.free()
		var g := _spawn(Vector3(d[0], d[1] + 0.1, 0))
		await _ticks(roundi(0.6 * hz))
		var st: float = g.pelvis.global_position.y - d[1]
		g.press(&"jump", Vector2(0, -1))
		await _ticks(roundi(0.6 * hz))
		print("[deck] %s stand_rel=%.2f after_dropthru_rel=%.2f hp=%d onDeck?" % [label, st, g.pelvis.global_position.y - d[1], g.health])
		g.free()
		await physics_frame

func _slam2() -> void:
	var spans := {"dock": [-9.0, 8.0, 0.0], "LeftShelf": [-13.6, -10.7, 6.09], "Balcony": [-2.4, 2.5, 4.47],
		"RightLower": [6.7, 9.2, 3.2], "RightUpper": [6.8, 9.4, 7.83]}
	var bad := 0
	var n := 0
	for label in spans:
		var sp = spans[label]
		var x: float = sp[0]
		while x <= sp[1] + 0.001:
			for v in [15.0, 30.0, 50.0]:
				for vx in [0.0, 3.0, -3.0]:
					for kd in [false, true]:
						var f := _spawn(Vector3(x, sp[2] + 1.4, 0))
						f.knocked_down = kd
						f._down_time = 1.0 if kd else 0.0
						f.grounded = false
						for l: RigidBody3D in f.bodies.values():
							l.linear_velocity = Vector3(vx, -v, 0)
						var worst := INF
						var low_t := -1.0
						for t in roundi(0.7 * hz):
							await physics_frame
							var ly := _minlimb(f)
							worst = minf(worst, ly)
							if low_t < 0 and f.pelvis.global_position.y - sp[2] < -0.5:
								low_t = float(t) / hz
						n += 1
						var rel: float = f.pelvis.global_position.y - sp[2]
						var px: float = f.pelvis.global_position.x
						if low_t >= 0 and px > sp[0] - 0.3 and px < sp[1] + 0.3:
							bad += 1
							print("[ESC] slam2 %s x=%.2f v=%.0f vx=%.0f kd=%s hz=%d low_t=%.2f pelvis=(%.2f,%.2f) rel=%.2f worst_rel=%.2f hp=%d" % [label, x, v, vx, kd, hz, low_t, px, f.pelvis.global_position.y, rel, worst - sp[2], f.health])
						f.free()
						await physics_frame
			x += 0.6
	print("[SUM] slam2 n=%d esc=%d hz=%d" % [n, bad, hz])

func _embed() -> void:
	for cfg in [[0.0, 0.0, "dock"], [-6.0, 0.0, "dock"], [7.9, 0.0, "dockedge"], [0.0, 4.47, "Balcony"], [-12.0, 6.09, "LeftShelf"], [8.0, 3.2, "RightLower"], [8.0, 7.83, "RightUpper"], [-10.7, 1.43, "RockCap"], [0.0, 9.83, "WhaleRoof"]]:
		for dy in [0.0, -0.2, -0.5, -0.9, -1.3, -2.0, -3.0]:
			var f := _spawn(Vector3(cfg[0], cfg[1] + 3.0, 0))
			await _ticks(5)
			var shift := Vector3(cfg[0], cfg[1] + dy, 0) - f.pelvis.global_position
			for l: RigidBody3D in f.bodies.values():
				l.global_position += shift
				l.linear_velocity = Vector3.ZERO
				l.angular_velocity = Vector3.ZERO
			var ko_t := -1.0
			for t in roundi(2.0 * hz):
				await physics_frame
				if f.health <= 0 and ko_t < 0:
					ko_t = float(t) / hz
			var p := f.pelvis.global_position
			print("[embed] %s x=%.1f pelvis_start_rel=%.1f hz=%d -> end=(%.2f,%.2f) rel=%.2f hp=%d ko_t=%.2f" % [cfg[2], cfg[0], dy, hz, p.x, p.y, p.y - cfg[1], f.health, ko_t])
			f.free()
			await physics_frame
