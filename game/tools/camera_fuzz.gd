extends SceneTree
## Deterministic headless CAMERA FUZZ harness (tool, not a *_test.gd).
##
## Run (user args go after the engine's own, key=value, comma lists allowed):
##   cd <worktree> && timeout 900 ./play.sh --headless --fixed-fps 60 \
##       --script res://tools/camera_fuzz.gd -- stage=glade players=2 mode=dm scen=corners hz=60
## Keys: stage=all|name,..  players=2,3,4  mode=dm,koth,ctf,dodge|all
##       scen=all|name,..   hz=60,120      secs=<override scenario seconds>
##       seed=<int>         list=1 (print scenario names)   stub=1 (kinematic stub rigs only)
##       geo=0 (disable triangle checks)  watch=<t0>:<t1> (per-tick CF|WATCH dump, seconds)
## Triangle checks (stage meshes, shader displacement / MultiMesh not modelled):
##   VOID_RAY  a screen edge/corner ray hits no stage mesh   NEAR_CLIP  mesh inside the near pyramid
##   TRI_OCCL  mesh triangles between camera and a fighter part
## Output: one "CF|..." line per flag per run, plus "CF|RUN|..." summaries. Parse with grep.
## Camera under test: res://scripts/camera/arena_camera.gd (read-only).

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const STAGES := ["city_park", "glade", "lion_temple", "ninja_hideout", "staring_forest",
		"village", "whale_restaurant", "windmill"]
const MODE_KEYS := {"dm": "Deathmatch", "koth": "King of the Hill", "ctf": "Capture the Fish",
		"dodge": "Dodgeball"}
const SCENARIOS := ["spawn", "corners", "same_corner", "oob_x", "launch8", "pit", "oscillate",
		"respawn_ko", "free_mid", "round_reset", "winner", "pause", "decks", "knock", "recluster",
		"bots", "fuzz"]
const HUD_STRIP := 0.10
const PART_NAMES := ["head_top", "head", "pelvis", "hand_l", "hand_r", "foot_l", "foot_r"]

var args := {}
var rng := RandomNumberGenerator.new()
var hz := 60
var arena: Node
var cam: Camera3D
var stage: Node3D
var vp: SubViewport
var rec: Recorder
var tick := 0
var run_label := ""
var stub_mode := false
var stubs: Array = []
var secs_override := 0.0


# ---------------------------------------------------------------------------
class Stub extends Node3D:
	## Kinematic stand-in with the camera's full-rig contract (bodies, pelvis,
	## health, grounded, knocked_down, impact, combat_cue). Used to compare 60/120 Hz
	## camera trajectories without Jolt differences.
	signal impact(knockout: bool)
	signal combat_cue(kind: StringName, point: Vector3)
	var health := 100
	var grounded := true
	var knocked_down := false
	var pelvis: RigidBody3D
	var bodies: Dictionary[StringName, RigidBody3D] = {}
	const OFFS := {&"Pelvis": Vector3(0, 0, 0), &"Torso": Vector3(0, .35, 0), &"Head": Vector3(0, .8, 0),
			&"UpperArmL": Vector3(.3, .4, 0), &"UpperArmR": Vector3(-.3, .4, 0),
			&"LowerArmL": Vector3(.5, .3, 0), &"LowerArmR": Vector3(-.5, .3, 0),
			&"ThighL": Vector3(.1, -.35, 0), &"ThighR": Vector3(-.1, -.35, 0),
			&"ShinL": Vector3(.1, -.8, 0), &"ShinR": Vector3(-.1, -.8, 0)}
	func _init() -> void:
		for id in OFFS:
			var b := RigidBody3D.new()
			b.name = id
			b.freeze = true
			b.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
			b.collision_layer = 0
			b.collision_mask = 0
			add_child(b)
			bodies[id] = b
		pelvis = bodies[&"Pelvis"]
	func place(p: Vector3) -> void:
		for id in OFFS:
			bodies[id].global_position = p + OFFS[id]


# ---------------------------------------------------------------------------
class Recorder:
	var flags := {}        # name -> {count, first_tick, worst, detail, longest}
	var runs := {}         # name -> current continuous run (ticks)
	var traj := PackedVector4Array()
	var prev_pos := Vector3.INF
	var prev_vel := Vector3.ZERO
	var flips := [[], [], []]   # tick lists of velocity sign flips per axis
	var prev_sign := [0, 0, 0]
	var still_ticks := 0
	var cut_grace := 0
	var occl := {}         # path -> count (collision)
	var vis_occl := {}     # path -> count (mesh)
	var inside := {}       # camera inside collider
	var over := {}         # mesh path -> worst overhang
	var maxz := 0.0
	var minz := INF
	var ticks := 0
	var pelvis_far := 0.0
	var tick_log := PackedStringArray()
	var pel_prev := {}
	var hist := PackedVector3Array()

	func flag(name: String, tick: int, value: float, detail: String, hz: int) -> void:
		var f: Dictionary = flags.get(name, {count = 0, first = tick, worst = 0.0, detail = detail, longest = 0})
		f.count += 1
		if absf(value) >= absf(f.worst):
			f.worst = value
			f.detail = detail
		flags[name] = f
		runs[name] = [tick, runs.get(name, [-9, 0])[1] + 1 if runs.get(name, [-9, 0])[0] == tick - 1 else 1]
		f.longest = maxi(f.longest, runs[name][1])


# ---------------------------------------------------------------------------
func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.split("=", true, 1)
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	_main.call_deferred()


func _list(key: String, default: Array) -> Array:
	if not args.has(key) or args[key] == "all":
		return default
	return Array(String(args[key]).split(","))


func _main() -> void:
	if args.get("list", "") == "1":
		print("CF|SCENARIOS|", ",".join(SCENARIOS))
		quit(0)
		return
	rng.seed = int(args.get("seed", "1337"))
	secs_override = float(args.get("secs", "0"))
	stub_mode = args.get("stub", "0") == "1"
	var stage_list := _list("stage", STAGES)
	var count_list := _list("players", ["2", "3", "4"])
	var mode_list := _list("mode", ["dm"])
	if args.get("mode", "") == "all":
		mode_list = MODE_KEYS.keys()
	var scen_list := _list("scen", SCENARIOS.filter(func(s): return s != "bots"))
	var hz_list := _list("hz", ["60"])
	var t0 := Time.get_ticks_msec()
	for s in stage_list:
		for pc in count_list:
			for m in mode_list:
				for sc in scen_list:
					var traces := {}
					for h in hz_list:
						hz = int(h)
						Engine.physics_ticks_per_second = hz
						await physics_frame
						await physics_frame
						seed_for(s, pc, m, sc)
						traces[hz] = await _run_one(s, int(pc), m, sc)
					if traces.size() == 2 and traces.has(60) and traces.has(120):
						_compare(s, pc, m, sc, traces[60], traces[120])
	print("CF|DONE|elapsed_s=%d" % ((Time.get_ticks_msec() - t0) / 1000))
	quit(0)


func seed_for(s, pc, m, sc) -> void:
	rng.seed = hash("%s%s%s%s%s" % [args.get("seed", "1337"), s, pc, m, sc])


func _compare(s, pc, m, sc, a: PackedVector4Array, b: PackedVector4Array) -> void:
	# a sampled every 1/60 s, b every 1/120 s. Align on sim time.
	var worst := 0.0
	var at := 0
	for i in a.size():
		var j := mini(2 * i, b.size() - 1)
		var d := Vector3(a[i].x - b[j].x, a[i].y - b[j].y, a[i].z - b[j].z).length()
		if d > worst:
			worst = d
			at = i
	print("CF|HZDIFF|%s|%sP|%s|%s|max_delta_m=%.4f|at_t=%.2fs|%s" % [s, pc, m, sc, worst, at / 60.0,
			"FAIL(>1cm)" if worst > 0.01 else "ok"])


# ---------------------------------------------------------------------------
func _fighters() -> Array:
	if stub_mode:
		return stubs
	return arena.fighters if arena else []


func _run_one(stage_name: String, players: int, mode_key: String, scen: String) -> PackedVector4Array:
	var mode_name: String = MODE_KEYS.get(mode_key, mode_key)
	run_label = "%s|%dP|%s|%s|%dHz" % [stage_name, players, mode_name, scen, hz]
	rec = Recorder.new()
	tick = 0
	posed_at = 0
	vp = SubViewport.new()
	vp.size = Vector2i(1280, 720)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(vp)
	if stub_mode:
		arena = null
	else:
		arena = MATCH.instantiate()
		arena.select_stage(load("res://scenes/stages/%s.tscn" % stage_name))
		arena.player_count = players
		arena.mode_name = mode_name
		if scen == "bots":
			arena.bot_seats.assign(range(players))
		vp.add_child(arena)
		stage = arena.stage
		cam = arena.camera
	if stub_mode:
		await _setup_stub(stage_name, players)
	await physics_frame
	await physics_frame
	_stage_info()
	_geo_info()
	var begin := Time.get_ticks_msec()
	await call("_s_" + scen)
	var dt_ms := Time.get_ticks_msec() - begin
	_report(dt_ms)
	var traj := rec.traj
	if args.get("dump", "") != "":
		var n := int(args.dump)
		for i in range(0, mini(n, traj.size()), hz / 30):
			print("CF|TRAJ|%s|t=%.3f|%.4f,%.4f,%.4f" % [run_label, i / float(hz), traj[i].x, traj[i].y, traj[i].z])
	if arena:
		arena.queue_free()
	vp.queue_free()
	await physics_frame
	await physics_frame
	return traj


func _setup_stub(stage_name: String, players: int) -> void:
	var packed: PackedScene = load("res://scenes/stages/%s.tscn" % stage_name)
	stage = packed.instantiate()
	stage.scale = Vector3.ONE * 1.7
	var c: Camera3D = stage.get_node("Camera3D")
	c.set_script(load("res://scripts/camera/arena_camera.gd"))
	vp.add_child(stage)
	cam = c
	stubs.clear()
	for i in players:
		var s := Stub.new()
		stage.add_child(s)
		stubs.append(s)
		s.global_position = Vector3(stage.global_position.x + (i - (players - 1) * .5) * 2.0, 1.0, 0)
		s.place(s.global_position)
	cam.set_fighters(stubs)
	cam.reset_tracking(cam.global_position)


# --- stage geometry info ----------------------------------------------------
var origin_x := 0.0
var kx_raw := 0.0
var kx_world := 0.0
var ky_world := 0.0
var surfaces: Array = []     # {x, y}
var floor_left := 0.0
var floor_right := 0.0
var backdrops: Array = []    # {path, aabb}
var occluders: Array = []    # {path, aabb}
var stage_aabb_x := Vector2(INF, -INF)


func _stage_info() -> void:
	origin_x = stage.global_position.x
	kx_raw = float(stage.get("kill_x"))
	# Same unit rule as ArenaCamera._stage_half_width: stages with their own
	# is_out_of_bounds author world offsets, StageContacts stages local units.
	var unit := 1.0 if stage.has_method(&"is_out_of_bounds") else 1.7
	kx_world = kx_raw * unit
	ky_world = stage.global_position.y + float(stage.get("kill_y")) * unit
	var space := cam.get_world_3d().direct_space_state
	surfaces.clear()
	floor_left = INF
	floor_right = -INF
	var x := origin_x - kx_world - 3.0
	while x <= origin_x + kx_world + 3.0:
		var y := 40.0
		for n in 8:
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, y, 0), Vector3(x, -30, 0), 3)
			var h := space.intersect_ray(q)
			if h.is_empty():
				break
			var cn := str(h.collider.name).to_lower()
			if h.normal.y > .5 and h.position.y < 12.0 and not ("wall" in cn or "ceil" in cn or "boundary" in cn or "kill" in cn):
				surfaces.append(Vector2(x, h.position.y))
				floor_left = minf(floor_left, x)
				floor_right = maxf(floor_right, x)
			y = h.position.y - 0.05
		x += 0.25
	backdrops.clear()
	occluders.clear()
	stage_aabb_x = Vector2(INF, -INF)
	for mi in stage.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if not m.is_visible_in_tree() or m.mesh == null:
			continue
		var ab: AABB = m.global_transform * m.get_aabb()
		var path := str(stage.get_path_to(m))
		var cz := ab.get_center().z
		if ab.size.x > 6.0 and ab.end.z < -1.5:
			backdrops.append({path = path, aabb = ab})
		if ab.end.z > 0.35 and ab.position.z > -0.5 and ab.size.length() < 60.0:
			occluders.append({path = path, aabb = ab})
		if absf(cz) < 8.0 and ab.size.x < 80:
			stage_aabb_x.x = minf(stage_aabb_x.x, ab.position.x)
			stage_aabb_x.y = maxf(stage_aabb_x.y, ab.end.x)
	print("CF|INFO|%s|origin_x=%.2f kill_x_raw=%.2f kill_x_world(x1.7)=%.2f kill_y_world=%.2f floor_x=[%.2f,%.2f] surfaces=%d backdrops=%d fg_occluders=%d mesh_x=[%.1f,%.1f] cam=%s fov=%.1f max_dist=%.2f min_dist=%.2f" % [
			run_label, origin_x, kx_raw, kx_world, ky_world, floor_left, floor_right, surfaces.size(), backdrops.size(),
			occluders.size(), stage_aabb_x.x, stage_aabb_x.y, str(cam.global_position), cam.fov,
			cam.max_distance, cam.min_distance])


# --- per tick sampling ------------------------------------------------------
var _last_ids := []
var posed_at := 0
var _tick_cut := 0


func mark_cut(n := 3) -> void:
	rec.cut_grace = maxi(rec.cut_grace, n)


func _is_alive(f) -> bool:
	if not is_instance_valid(f) or not f.is_inside_tree():
		return false
	if f.health <= 0:
		return false
	var p: Vector3 = f.pelvis.global_position
	if p.y < ky_world or absf(p.x - origin_x) > kx_world + 0.5:
		return false
	return true


func _ends(part: RigidBody3D) -> Array:
	for c in part.get_children():
		if c is CollisionShape3D:
			var s: Shape3D = c.shape
			if s is CapsuleShape3D:
				var h: float = s.height * .5
				return [c.global_transform * Vector3(0, h, 0), c.global_transform * Vector3(0, -h, 0)]
	return [part.global_position, part.global_position]


func _far(part: RigidBody3D, from: Vector3) -> Vector3:
	var e := _ends(part)
	return e[0] if (e[0] - from).length() > (e[1] - from).length() else e[1]


func _parts(f) -> Dictionary:
	var b = f.bodies
	var pel: Vector3 = f.pelvis.global_position
	var head: RigidBody3D = b[&"Head"]
	var he := _ends(head)
	var out := {}
	out["head"] = head.global_position
	out["head_top"] = he[0] if he[0].y > he[1].y else he[1]
	out["pelvis"] = pel
	out["hand_l"] = _far(b[&"LowerArmL"], pel)
	out["hand_r"] = _far(b[&"LowerArmR"], pel)
	out["foot_l"] = _far(b[&"ShinL"], pel)
	out["foot_r"] = _far(b[&"ShinR"], pel)
	return out


func sample() -> void:
	tick += 1
	rec.ticks += 1
	if not is_instance_valid(cam):
		return
	var pos := cam.global_position
	var size := Vector2(vp.size)
	var asp := size.x / size.y
	# --- NaN / Inf
	if not pos.is_finite() or not is_finite(cam.fov) or not cam.global_transform.is_finite():
		rec.flag("NAN_INF", tick, 0.0, "cam=%s fov=%s" % [pos, cam.fov], hz)
		return
	rec.maxz = maxf(rec.maxz, pos.z)
	rec.minz = minf(rec.minz, pos.z)
	rec.traj.append(Vector4(pos.x, pos.y, pos.z, cam.fov))
	if args.has("watch"):
		var w: PackedStringArray = String(args.watch).split(":")
		var t := tick / float(hz)
		if t >= float(w[0]) and t <= float(w[1]):
			var ps := []
			for f in _fighters():
				if is_instance_valid(f) and f.is_inside_tree():
					ps.append("%s:hp=%d p=%s v=%s" % [f.name, f.health, f.pelvis.global_position, f.pelvis.linear_velocity])
			print("CF|WATCH|%s|t=%.3f|cam=%s tier=%s|%s" % [run_label, t, pos, cam._tier, " ; ".join(ps)])
	# cut detection (new fighter instances = round reset)
	var ids := _fighters().map(func(f): return f.get_instance_id() if is_instance_valid(f) else 0)
	if ids != _last_ids:
		if not _last_ids.is_empty():
			mark_cut(3)
		_last_ids = ids
	var live := []
	for f in _fighters():
		if _is_alive(f):
			live.append(f)
	# --- camera step
	var tan_h := tan(deg_to_rad(cam.fov * .5))
	var vis_h := 2.0 * pos.z * tan_h
	var vis_w := vis_h * asp
	if rec.prev_pos.is_finite():
		var d := pos - rec.prev_pos
		var step := maxf(maxf(absf(d.x) / vis_w, absf(d.y) / vis_h), absf(d.z) / maxf(pos.z, 0.1))
		var lim := 0.03 * 60.0 / hz
		if step > lim:
			if rec.cut_grace > 0:
				rec.flag("CUT_STEP_INFO", tick, step, "dpos=%s (documented cut/reset)" % d, hz)
			else:
				rec.flag("CAM_JUMP", tick, step, "dpos=%s frac=%.3f/tick cam=%s since_pose=%.2fs t=%.2fs" % [d, step, pos, (tick - posed_at) / float(hz), tick / float(hz)], hz)
				if tick - posed_at > hz * 3 / 2:
					rec.flag("CAM_JUMP_SETTLED", tick, step, "dpos=%s cam=%s t=%.2fs since_pose=%.2fs" % [d, pos, tick / float(hz), (tick - posed_at) / float(hz)], hz)
		# jitter: velocity sign flips while subjects still
		var v := d * hz
		var still := true
		for f in live:
			var pp: Vector3 = f.pelvis.global_position
			var last: Vector3 = rec.pel_prev.get(f.get_instance_id(), pp)
			rec.pel_prev[f.get_instance_id()] = pp
			if f.pelvis.linear_velocity.length() > 0.6 or (pp - last).length() > 0.02 * 60.0 / hz:
				still = false
		if still and cam._tier == &"" and live.size() > 0:
			rec.still_ticks += 1
		else:
			rec.still_ticks = 0
		for ax in 3:
			var s := 0
			if absf(v[ax]) > 0.01:
				s = 1 if v[ax] > 0 else -1
			if s != 0:
				if rec.prev_sign[ax] != 0 and s != rec.prev_sign[ax] and rec.still_ticks > hz:
					rec.flips[ax].append(tick)
				rec.prev_sign[ax] = s
			rec.flips[ax] = rec.flips[ax].filter(func(t): return t > tick - hz)
			if ax == 0:
				rec.hist.append(pos)
			if rec.hist.size() > hz * 3:
				rec.hist = rec.hist.slice(rec.hist.size() - hz)
			var p2p := 0.0
			if rec.flips[ax].size() >= 4 and rec.still_ticks > hz:
				var lo := INF
				var hi := -INF
				for hp in rec.hist.slice(maxi(0, rec.hist.size() - hz)):
					lo = minf(lo, hp[ax])
					hi = maxf(hi, hp[ax])
				p2p = hi - lo
			if rec.flips[ax].size() >= 4 and rec.still_ticks > hz and p2p > 0.004:
				rec.flag("JITTER", tick, float(rec.flips[ax].size()),
						"axis=%s flips_in_1s=%d p2p=%.4fm still_s=%.1f" % ["xyz"[ax], rec.flips[ax].size(), p2p, rec.still_ticks / float(hz)], hz)
	rec.prev_pos = pos
	rec.cut_grace = maxi(0, rec.cut_grace - 1)
	# --- frustum vs set (at play plane z=0)
	var half_w := pos.z * tan_h * asp
	var edge_l := pos.x - half_w + cam.h_offset
	var edge_r := pos.x + half_w + cam.h_offset
	if edge_r > origin_x + kx_world + 1.0 or edge_l < origin_x - kx_world - 1.0:
		var over := maxf(edge_r - (origin_x + kx_world), (origin_x - kx_world) - edge_l)
		rec.flag("SEES_BEYOND_KILL_X", tick, over, "frustum@z0=[%.2f,%.2f] kill=+-%.2f(world) origin=%.2f" % [edge_l, edge_r, kx_world, origin_x], hz)
	if stage_aabb_x.y > stage_aabb_x.x:
		var o := maxf(edge_r - stage_aabb_x.y, stage_aabb_x.x - edge_l)
		if o > 0.25:
			rec.flag("SEES_BEYOND_SET_X_ATZ0", tick, o, "frustum@z0=[%.2f,%.2f] stage_mesh_x=[%.1f,%.1f]" % [edge_l, edge_r, stage_aabb_x.x, stage_aabb_x.y], hz)
	for bd in backdrops:
		var ab: AABB = bd.aabb
		var depth := pos.z - ab.end.z       # front face of backdrop
		var hw := depth * tan_h * asp
		var hh := depth * tan_h
		var o := maxf(maxf((pos.x + hw + cam.h_offset) - ab.end.x, ab.position.x - (pos.x - hw + cam.h_offset)),
				ab.position.y - (pos.y - hh + cam.v_offset))
		# only count where the backdrop is the farthest visible plane: tag, keep worst
		if o > 0.05:
			rec.over[bd.path] = maxf(rec.over.get(bd.path, 0.0), o)
	# --- projections / visibility / occlusion
	var space := cam.get_world_3d().direct_space_state
	if tick % 4 == 0:
		var pq := PhysicsPointQueryParameters3D.new()
		pq.position = pos
		pq.collision_mask = 3
		for h in space.intersect_point(pq, 4):
			rec.inside[str(h.collider.get_path()) if h.collider.is_inside_tree() else "?"] = rec.inside.get(str(h.collider.name), 0) + 1
			rec.flag("CAM_INSIDE_COLLIDER", tick, 1.0, "cam=%s collider=%s" % [pos, stage.get_path_to(h.collider) if stage.is_ancestor_of(h.collider) else h.collider.name], hz)
	_geo_sample(live)
	var strip := HUD_STRIP * size.y
	for f in live:
		var parts := _parts(f)
		var worst_off := 0.0
		var worst_hud := 0.0
		var wname := ""
		for key in parts:
			var wp: Vector3 = parts[key]
			var behind := cam.is_position_behind(wp)
			var sp := cam.unproject_position(wp)
			var off := maxf(maxf(-sp.x, sp.x - size.x), maxf(-sp.y, sp.y - size.y))
			if behind:
				off = maxf(off, 9999.0)
			if off > 0.0 and off > worst_off:
				worst_off = off
				wname = "%s:%s sp=(%.0f,%.0f)" % [f.name, key, sp.x, sp.y]
			elif off <= 0.0 and sp.y < strip:
				var h := strip - sp.y
				if h > worst_hud:
					worst_hud = h
					wname = "%s:%s sp=(%.0f,%.0f)" % [f.name, key, sp.x, sp.y]
		if worst_off > 0.0:
			var od := "%s px_over=%.0f cam=%s pelvis=%s t=%.2fs since_pose=%.2fs" % [wname, worst_off, pos, f.pelvis.global_position, tick / float(hz), (tick - posed_at) / float(hz)]
			rec.flag("OFFSCREEN", tick, worst_off, od, hz)
			# Teleport transients are a harness effect; report what persists.
			if tick - posed_at > hz * 3 / 2:
				rec.flag("OFFSCREEN_SETTLED", tick, worst_off, od, hz)
		if worst_hud > 0.0 and worst_off <= 0.0:
			rec.flag("UNDER_HUD_STRIP", tick, worst_hud, "%s px_into_strip=%.0f cam=%s" % [wname, worst_hud, pos], hz)
		# collision occlusion between camera and pelvis (ignore the fighter's own bodies)
		if tick % 8 == 0:
			var pel: Vector3 = f.pelvis.global_position
			var ex: Array[RID] = []
			for b in f.bodies.values():
				ex.append(b.get_rid())
			var q := PhysicsRayQueryParameters3D.create(pos, pel, 3, ex)
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				var nm := str(stage.get_path_to(hit.collider)) if stage.is_ancestor_of(hit.collider) else str(hit.collider.name)
				rec.occl[nm] = rec.occl.get(nm, 0) + 1
				rec.flag("COLLISION_OCCLUDER", tick, 1.0, "%s hides %s pelvis=%s cam=%s" % [nm, f.name, pel, pos], hz)
			for oc in occluders:
				var ab: AABB = oc.aabb
				if ab.intersects_segment(pos, pel) and not ab.has_point(pel) and not ab.has_point(pos):
					rec.vis_occl[oc.path] = rec.vis_occl.get(oc.path, 0) + 1


# --- triangle geometry checks ----------------------------------------------
var geo: Array = []       # {path, aabb, inv, tm}
var _tm_cache := {}


func _geo_info() -> void:
	geo.clear()
	if args.get("geo", "1") == "0":
		return
	for mi in stage.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if not m.is_visible_in_tree() or m.mesh == null:
			continue
		if not _tm_cache.has(m.mesh):
			_tm_cache[m.mesh] = m.mesh.generate_triangle_mesh()
		var tm: TriangleMesh = _tm_cache[m.mesh]
		if tm == null:
			continue
		geo.append({path = str(stage.get_path_to(m)), aabb = (m.global_transform * m.get_aabb()).grow(0.01),
				inv = m.global_transform.affine_inverse(), xf = m.global_transform, tm = tm})


## Nearest hit on the segment a-b: {path, pos} or {}.
func _tri_hit(a: Vector3, b: Vector3) -> Dictionary:
	var best := {}
	var bd := INF
	for g in geo:
		var ab: AABB = g.aabb
		if not (ab.has_point(a) or ab.intersects_segment(a, b)):
			continue
		var inv: Transform3D = g.inv
		var h: Dictionary = g.tm.intersect_segment(inv * a, inv * b)
		if h.is_empty():
			# Back faces: retry reversed so single-sided winding cannot hide a hit.
			h = g.tm.intersect_segment(inv * b, inv * a)
		if h.is_empty():
			continue
		var wp: Vector3 = g.xf * h.position
		if a.distance_to(wp) < bd:
			bd = a.distance_to(wp)
			best = {path = g.path, pos = wp}
	return best


func _geo_sample(live: Array) -> void:
	if geo.is_empty() or tick % maxi(1, hz / 4) != 0:
		return
	var pos := cam.global_position
	var size := Vector2(vp.size)
	var settled := tick - posed_at > hz * 3 / 2
	var tag := "_SETTLED" if settled else ""
	var t := tick / float(hz)
	var miss := []
	var pts := {"tl": Vector2(2, 2), "t": Vector2(size.x * .5, 2), "tr": Vector2(size.x - 2, 2),
			"l": Vector2(2, size.y * .5), "r": Vector2(size.x - 2, size.y * .5),
			"bl": Vector2(2, size.y - 2), "b": Vector2(size.x * .5, size.y - 2), "br": Vector2(size.x - 2, size.y - 2)}
	for k in pts:
		var o := cam.project_ray_origin(pts[k])
		var d := cam.project_ray_normal(pts[k])
		if _tri_hit(o, o + d * 400.0).is_empty():
			# where this ray crosses the play plane and z=-8
			var at0 := o + d * (o.z / maxf(-d.z, 0.001))
			miss.append("%s@z0=(%.2f,%.2f)" % [k, at0.x, at0.y])
		var near_p := o + d * 0.02
		var nh := _tri_hit(pos, near_p)
		if not nh.is_empty():
			rec.flag("NEAR_CLIP", tick, 1.0, "%s cam=%s t=%.2fs" % [nh.path, pos, t], hz)
	if not miss.is_empty():
		var sides := 0.0
		for mm in miss:
			if not String(mm).begins_with("t"):
				sides += 1.0
		rec.flag(("VOID_RAY" if sides > 0.0 else "VOID_RAY_TOP_ONLY") + tag, tick, miss.size(), "%s cam=%s t=%.2fs" % [" ".join(miss), pos, t], hz)
	for f in live:
		var parts := _parts(f)
		var covered := []
		var by := {}
		for key in parts:
			var wp: Vector3 = parts[key]
			# Only geometry clearly in front of the part counts (not floor contact).
			var h := _tri_hit(pos, wp.lerp(pos, 0.25 / maxf(pos.distance_to(wp), 0.3)))
			if not h.is_empty():
				covered.append(key)
				by[h.path] = "(%.2f,%.2f,%.2f)" % [h.pos.x, h.pos.y, h.pos.z]
		if covered.size() >= 3:
			rec.flag("TRI_OCCL" + tag, tick, covered.size(), "%s parts=%s by=%s pelvis=%s cam=%s t=%.2fs" % [f.name, ",".join(covered), by, f.pelvis.global_position, pos, t], hz)


func ticks_for(seconds: float) -> int:
	return roundi((secs_override if secs_override > 0.0 else seconds) * hz)


func run(seconds: float) -> void:
	for i in ticks_for(seconds):
		await physics_frame
		sample()
		if _stub_script.is_valid():
			_stub_script.call(tick)


var _stub_script := Callable()


func run_exact(seconds: float) -> void:
	for i in roundi(seconds * hz):
		await physics_frame
		sample()


func _report(ms: int) -> void:
	for name in rec.flags:
		var f: Dictionary = rec.flags[name]
		var secs: float = f.longest / float(hz)
		print("CF|%s|%s|count=%d first_tick=%d(t=%.2fs) worst=%.3f longest_run=%.2fs|%s" % [
				name, run_label, f.count, f.first, f.first / float(hz), f.worst, secs, f.detail])
	for k in rec.occl:
		print("CF|OCCL_COLLIDER|%s|%s|n=%d" % [run_label, k, rec.occl[k]])
	for k in rec.vis_occl:
		print("CF|OCCL_MESH_ADVISORY|%s|%s|n=%d" % [run_label, k, rec.vis_occl[k]])
	for k in rec.over:
		if rec.over[k] > 0.25:
			print("CF|BACKDROP_OVERHANG|%s|%s|worst_m=%.2f" % [run_label, k, rec.over[k]])
	print("CF|RUN|%s|ticks=%d wall_ms=%d cam_z=[%.2f,%.2f] flags=%d" % [run_label, rec.ticks, ms, rec.minz, rec.maxz, rec.flags.size()])


# --- pose helpers -------------------------------------------------------------
func pose(f, p: Vector3, vel := Vector3.ZERO) -> void:
	posed_at = tick
	if stub_mode:
		f.global_position = p
		f.place(p)
		return
	var d: Vector3 = p - f.pelvis.global_position
	for b in f.bodies.values():
		b.global_position += d
		b.linear_velocity = vel
		b.angular_velocity = Vector3.ZERO
		b.reset_physics_interpolation()


func floor_y(x: float) -> float:
	var best := -INF
	for s in surfaces:
		if absf(s.x - x) < 0.13 and s.y > best:
			best = s.y
	if best == -INF:
		var space := cam.get_world_3d().direct_space_state
		var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 40, 0), Vector3(x, -30, 0), 3))
		return h.position.y if not h.is_empty() else ky_world + 2.0
	return best


func above_floor(x: float, lift := 1.2) -> Vector3:
	return Vector3(x, floor_y(x) + lift, 0)


func spread_x(i: int, n: int, lo: float, hi: float) -> float:
	return lerpf(lo, hi, float(i) / maxf(1, n - 1))


func clear_resets() -> void:
	# Prevent the mode from respawning mid-pose-test when a fighter is KO'd on purpose.
	pass


# --- scenarios ---------------------------------------------------------------
func _s_spawn() -> void:
	# Natural opening + 6 s of idle (round start cut is documented).
	mark_cut(3)
	await run(6.0)


func _s_corners() -> void:
	var fs := _fighters()
	await run(1.0)
	for rep in 2:
		for i in fs.size():
			var left := (i % 2 == 0) == (rep == 0)
			pose(fs[i], above_floor(floor_left + 0.6 + (i / 2) * 0.9) if left else above_floor(floor_right - 0.6 - (i / 2) * 0.9))
		await run(4.0)


func _s_same_corner() -> void:
	var fs := _fighters()
	await run(0.5)
	for i in fs.size():
		pose(fs[i], above_floor(floor_left + 0.6 + i * 0.5))
	await run(4.0)
	for i in fs.size():
		pose(fs[i], above_floor(floor_right - 0.6 - i * 0.5))
	await run(4.0)


func _s_oob_x() -> void:
	# One fighter pushed to +-kill_x (raw and x1.7) at launch speed; camera must not chase forever.
	var fs := _fighters()
	await run(1.0)
	pose(fs[0], Vector3(origin_x + kx_raw, floor_y(origin_x) + 1.0, 0), Vector3(8, 4, 0))
	await run(3.0)
	if fs.size() > 1:
		pose(fs[1], Vector3(origin_x - kx_world - 1.0, floor_y(origin_x) + 1.0, 0), Vector3(-8, 4, 0))
	await run(4.0)


func _launch(victim, src, v: Vector3) -> void:
	if stub_mode:
		pose(victim, victim.global_position + Vector3(0, 0.0, 0))
		return
	victim.receive_hit(src, 20, v, false, false, 2, (v).normalized())


func _s_launch8() -> void:
	var fs := _fighters()
	await run(1.5)
	var apex := 0.0
	var base: float = fs[0].pelvis.global_position.y
	for rep in 3:
		var dir: Vector3 = [Vector3(0, 1, 0), Vector3(.6, 1, 0), Vector3(-.6, 1, 0)][rep]
		if stub_mode:
			var p0: Vector3 = fs[0].global_position
			for i in ticks_for(2.4):
				var t := float(i) / hz
				pose(fs[0], p0 + Vector3(dir.x * 3 * t, 8.0 * sin(PI * t / 2.4), 0))
				await physics_frame
				sample()
			continue
		var v: Vector3 = dir.normalized() * 18.0
		fs[0].receive_hit(fs[1], 15, v, false, false, 2, v.normalized())
		for i in ticks_for(3.5):
			await physics_frame
			sample()
			apex = maxf(apex, fs[0].pelvis.global_position.y - base)
		await run(1.5)
	print("CF|NOTE|%s|launch apex above pelvis start=%.2f m" % [run_label, apex])


func _s_pit() -> void:
	var fs := _fighters()
	await run(1.0)
	var x := origin_x + kx_world * 0.5
	pose(fs[0], Vector3(x, ky_world - 1.0, 0), Vector3(0, -10, 0))
	await run(3.5)
	# second: drop straight down through the pit between platforms at a pit x if any
	# Natural ring-out: walk off the right ledge (no teleport below the kill plane).
	var last: float = fs[fs.size() - 1].pelvis.global_position.x
	pose(fs[fs.size() - 1], above_floor(floor_right - 0.2), Vector3(4.0, 0, 0))
	await run(5.0)
	pose(fs[0], above_floor(floor_left + 0.2), Vector3(-4.0, 0, 0))
	await run(5.0)


func _s_oscillate() -> void:
	var fs := _fighters()
	await run(1.0)
	for f in [1.0, 3.0, 5.0, 10.0]:
		var a := above_floor(floor_left * .5 + floor_right * .5 - 2.0)
		var b := above_floor(floor_left * .5 + floor_right * .5 + 2.0)
		for i in ticks_for(3.0):
			var t := float(i) / hz
			var side := 1.0 if sin(TAU * f * t) >= 0.0 else -1.0
			pose(fs[0], a if side > 0 else b)
			await physics_frame
			sample()
		await run(1.0)


func _s_respawn_ko() -> void:
	var fs := _fighters()
	await run(1.5)
	for rep in 3:
		if stub_mode:
			pose(fs[0], above_floor(floor_left + 1.0))
			await run(2.0)
			continue
		fs[rep % fs.size()].health = 0
		fs[rep % fs.size()].impact.emit(true)
		await run(4.5)


func _s_free_mid() -> void:
	# Camera-level contract only: freeing a fighter the match still owns just spams match errors.
	if not stub_mode:
		await run(1.0)
		print("CF|NOTE|%s|free_mid skipped in match mode (use stub=1)" % run_label)
		return
	var fs := _fighters()
	await run(2.0)
	var victim = fs[fs.size() - 1]
	if stub_mode:
		stubs.erase(victim)
		cam.set_fighters(stubs)
		victim.free()
	else:
		# Remove a fighter from the match mid-round (what a disconnect/despawn would do).
		var arr: Array = arena.fighters
		victim.get_parent().remove_child(victim)
		victim.queue_free()
	await run(4.0)
	print("CF|NOTE|%s|freed last fighter mid-match; remaining=%d" % [run_label, _fighters().size()])


func _s_round_reset() -> void:
	var fs := _fighters()
	await run(1.0)
	for i in fs.size():
		pose(fs[i], above_floor(floor_left + 0.6) if i % 2 == 0 else above_floor(floor_right - 0.6))
	await run(2.0)
	if stub_mode:
		await run(2.0)
		return
	mark_cut(4)
	arena._spawn_fighters(arena.player_count)
	arena.mode.respawn()
	await run(4.0)


func _s_winner() -> void:
	if stub_mode:
		await run(2.0)
		return
	arena.mode.limit = 1
	await run(1.0)
	var fs := _fighters()
	for i in range(1, fs.size()):
		fs[i].health = 0
		fs[i].impact.emit(true)
	await run(6.0)


func _s_pause() -> void:
	var fs := _fighters()
	await run(1.0)
	pose(fs[0], above_floor(floor_left + 0.6))
	await run(1.0)
	paused = true
	var held := cam.global_position
	var drift := 0.0
	for i in ticks_for(1.5):
		await physics_frame
		drift = maxf(drift, (cam.global_position - held).length())
	if drift > 0.0001:
		rec.flag("PAUSE_DRIFT", tick, drift, "camera moved %.4f m while get_tree().paused" % drift, hz)
	# teleport while paused, then unpause: camera must not snap
	pose(fs[fs.size() - 1], above_floor(floor_right - 0.6))
	paused = false
	await run(4.0)


func _s_decks() -> void:
	var fs := _fighters()
	# unique deck heights
	var heights := {}
	for s in surfaces:
		var key := snappedf(s.y, 0.3)
		if not heights.has(key):
			heights[key] = s.x
	var ks := heights.keys()
	ks.sort()
	await run(1.0)
	var n := ks.size()
	for rep in mini(n, 6):
		for i in fs.size():
			var k = ks[(rep + i * maxi(1, n / 2)) % n]
			var x: float = heights[k] + (i - 1) * 0.6
			pose(fs[i], Vector3(x, float(k) + 1.2, 0))
		await run(3.0)
	print("CF|NOTE|%s|deck heights=%s" % [run_label, str(ks)])


func _s_knock() -> void:
	var fs := _fighters()
	await run(1.0)
	var vs := [Vector3(30, 6, 0), Vector3(-30, 6, 0), Vector3(0, 30, 0), Vector3(25, 25, 0), Vector3(-25, -10, 0)]
	for v in vs:
		for i in fs.size():
			pose(fs[i], above_floor(origin_x + (i - fs.size() * .5) * 1.2), v if i == 0 else Vector3.ZERO)
		await run(3.5)


func _s_recluster() -> void:
	var fs := _fighters()
	await run(1.0)
	for i in fs.size():
		pose(fs[i], above_floor(floor_left + 0.6 + i * 0.6) if i % 2 == 0 else above_floor(floor_right - 0.6 - i * 0.3))
	await run(3.0)
	var z_spread := cam.global_position.z
	var cx := floor_left * .5 + floor_right * .5
	for i in fs.size():
		pose(fs[i], above_floor(cx + (i - fs.size() * .5) * 0.7))
	await run(3.0)
	var z3 := cam.global_position.z
	await run(3.0)
	var z6 := cam.global_position.z
	var z_end := cam.global_position.z
	print("CF|NOTE|%s|recluster z_spread=%.2f z@3s=%.2f z@6s=%.2f min_dist=%.2f" % [run_label, z_spread, z3, z6, cam.min_distance])
	if z3 > cam.min_distance * 1.35 or z3 - z6 > 0.05 * z3:
		rec.flag("STUCK_ZOOM", tick, z3, "z_spread=%.2f z@3s=%.2f z@6s=%.2f (min_dist=%.2f) cluster x=%.2f" % [z_spread, z3, z6, cam.min_distance, cx], hz)
	_report_if_flag("STUCK_ZOOM")


func _report_if_flag(_n: String) -> void:
	pass


func _s_bots() -> void:
	await run(60.0 if secs_override <= 0.0 else secs_override)


func _s_fuzz() -> void:
	# Seeded random waypoints/velocities across the whole set. Pure kinematic if stub.
	var fs := _fighters()
	await run(1.0)
	for step in 24:
		var i := rng.randi() % fs.size()
		var x := rng.randf_range(floor_left - 1.0, floor_right + 1.0)
		var y := floor_y(x) + rng.randf_range(0.3, 8.0)
		var v := Vector3(rng.randf_range(-20, 20), rng.randf_range(-5, 18), 0)
		pose(fs[i], Vector3(x, y, 0), v)
		await run(rng.randf_range(0.2, 1.8))
