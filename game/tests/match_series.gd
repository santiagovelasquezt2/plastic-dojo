extends SceneTree
## godot --headless --fixed-fps 60 --script tests/match_series.gd [-- --long]

var manager := MatchManager.new()
var entities := Node3D.new()
var hits := 0
var kos := 0
var grabs := 0
var damage_by_slot := PackedFloat64Array()
var kos_by_slot := PackedInt32Array()
var failed := false
var max_gap := 0.0
var worst_gap := ""
var max_depth := 0.0
var max_gap_ticks := 0
var max_dead_ticks := 0
var max_out_ticks := 0
var max_idle_ticks := 0
var max_stun_ticks := 0
var high_water := 0
var total_ticks := 0
var invalid := 0
var previous_ids: Array[int] = []


class Audit:
	var dead := 0
	var outside := 0
	var idle := 0
	var stunned := 0
	var anchor := Vector3.ZERO
	var gapped := 0


func _body(rb: RigidBody3D) -> void:
	var xf := rb.global_transform
	if not xf.is_finite() or not rb.linear_velocity.is_finite() or not rb.angular_velocity.is_finite():
		invalid += 1
	max_depth = maxf(max_depth, absf(xf.origin.z))


func _audit(f: RagdollFighter, tracker: Audit, round_id: int, tick: int) -> void:
	for rb in f.get_ragdoll_bodies():
		_body(rb)
	var gap := 0.0
	for spec in f._joint_specs:
		var a: RigidBody3D = f._bodies[spec.a]
		var b: RigidBody3D = f._bodies[spec.b]
		var from_a := a.to_global(spec.anchor - f._rest_offsets[spec.a])
		var from_b := b.to_global(spec.anchor - f._rest_offsets[spec.b])
		gap = maxf(gap, from_a.distance_to(from_b))
		if gap > max_gap:
			max_gap = gap
			worst_gap = "round=%d tick=%d P%d joint=%s state=%d pos=%s" % [round_id, tick, f.player_id + 1, spec.name, f.state, f.get_focus_position()]
	if tracker.gapped == 11 and gap > 0.10:
		print("[STRETCH] round=%d tick=%d P%d state=%d pos=%s gap=%.4f" % [round_id, tick, f.player_id + 1, f.state, f.get_focus_position(), gap])
	tracker.gapped = tracker.gapped + 1 if gap > 0.10 else 0
	var pos := f.get_focus_position()
	var outside := pos.y < -7.0 or pos.x < -18.0 or pos.x > 12.0
	tracker.outside = tracker.outside + 1 if f.is_alive and outside else 0
	tracker.dead = tracker.dead + 1 if not f.is_alive else 0
	tracker.stunned = tracker.stunned + 1 if f.is_stunned() else 0
	if not f.is_alive or tracker.anchor.distance_to(pos) >= 0.20:
		tracker.anchor = pos
		tracker.idle = 0
	else:
		tracker.idle += 1
	max_idle_ticks = maxi(max_idle_ticks, tracker.idle)
	max_gap_ticks = maxi(max_gap_ticks, tracker.gapped)
	max_out_ticks = maxi(max_out_ticks, tracker.outside)
	max_dead_ticks = maxi(max_dead_ticks, tracker.dead)
	max_stun_ticks = maxi(max_stun_ticks, tracker.stunned)


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true


func _run() -> void:
	root.add_child(load("res://scenes/arena/lantern_cliff_courtyard.tscn").instantiate())
	root.add_child(entities)
	root.add_child(manager)
	manager.configure(entities, null, null)
	var baseline := OS.get_static_memory_usage()
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var long_run := "--long" in OS.get_cmdline_user_args()
	for index in 4:
		var count := 2 if index < 2 else 4
		seed(401 + index)
		manager._rng.seed = 37 + index
		manager.set_damage_scoring(index % 2 == 1)
		if index % 2 == 0:
			manager.start_match("four_way" if count == 4 else "deathmatch", count)
		else:
			manager.restart_match()
		_check(manager.fighters.size() == count, "Unexpected fighter count")
		_check(entities.get_child_count() == count, "Stale entity on restart")
		var trackers: Array[Audit] = []
		hits = 0
		kos = 0
		grabs = 0
		damage_by_slot.resize(count)
		damage_by_slot.fill(0.0)
		kos_by_slot.resize(count)
		kos_by_slot.fill(0)
		for f: RagdollFighter in manager.fighters:
			trackers.append(Audit.new())
			f.is_ai = true
			f.ai_level = 2 + index % 2
			f.damaged.connect(func(victim, amount, attacker):
				hits += 1
				if attacker != victim and attacker in manager.fighters:
					damage_by_slot[attacker.player_id] += amount
			)
			f.ko_occurred.connect(func(victim, attacker, _source):
				kos += 1
				if attacker != victim and attacker in manager.fighters:
					kos_by_slot[attacker.player_id] += 1
			)
			f.sfx_event.connect(func(event, _pos):
				if event == "grab":
					grabs += 1
			)
			_check(f.score == 0 and f.health == 100, "Dirty fighter on restart")
		var seconds := 180 if long_run else 30
		manager.time_remaining = seconds
		var ticks := 0
		while manager.state == MatchManager.MatchState.PLAYING and ticks < seconds * Engine.physics_ticks_per_second + 5:
			await physics_frame
			ticks += 1
			for f: RagdollFighter in manager.fighters:
				_audit(f, trackers[f.player_id], index, ticks)
			for entity in entities.get_children():
				if entity is RigidBody3D:
					_body(entity)
				if entity is NunchakuWeapon and is_instance_valid(entity.handle_b):
					_body(entity.handle_b)
			if ticks == 4:
				for id in previous_ids:
					_check(not is_instance_id_valid(id), "Retained entity from prior match")
			if ticks % 120 == 0:
				high_water = maxi(high_water, OS.get_static_memory_usage())
				_check(get_nodes_in_group("fighters").size() == count, "Stale fighters")
		total_ticks += ticks
		print("[AUDIT] worst gap ", worst_gap)
		previous_ids.clear()
		for node in entities.get_children():
			previous_ids.append(node.get_instance_id())
		print("[AUDIT] seed=%d static_bytes=%d max_gap_m=%.5f gap_ticks=%d dead_ticks=%d outside_ticks=%d idle_ticks=%d stun_ticks=%d" % [401 + index, OS.get_static_memory_usage(), max_gap, max_gap_ticks, max_dead_ticks, max_out_ticks, max_idle_ticks, max_stun_ticks])
		var scores := manager.fighters.map(func(f): return f.score)
		print("[SERIES] round=%d players=%d ticks=%d hits=%d grabs=%d kos=%d scores=%s nodes=%d" % [index, count, ticks, hits, grabs, kos, scores, entities.get_child_count()])
		_check(manager.state == MatchManager.MatchState.FINISHED, "Clock failed")
		_check(hits >= count, "Bots failed to engage")
		_check(not long_run or kos > 0, "No KOs during a full match")
		for slot in count:
			var expected := kos_by_slot[slot]
			if manager.damage_scoring:
				expected = expected * 3 + floori((damage_by_slot[slot] + 1e-9) / 10)
			_check(scores[slot] == expected, "P%d score %d expected %d for %.12f damage, %d KOs" % [slot + 1, scores[slot], expected, damage_by_slot[slot], kos_by_slot[slot]])
		for i in 120:
			await physics_frame
		_check(scores == manager.fighters.map(func(f): return f.score), "Score changed after buzzer")
	manager.return_to_menu()
	await process_frame
	await process_frame
	_check(entities.get_child_count() == 0, "Entities leaked on return to menu")
	var retained := OS.get_static_memory_usage() - baseline
	var orphan_delta := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) - orphans
	print("[AUDIT] ticks=%d invalid=%d max_z_m=%.6f static_start=%d sampled_peak=%d delta_bytes=%d orphan_delta=%d" % [total_ticks, invalid, max_depth, baseline, high_water, retained, orphan_delta])
	_check(invalid == 0 and max_depth < 0.05, "Invalid body or depth drift")
	_check(max_gap_ticks < 12, "Joint gap exceeded 10 cm for 100 ms")
	_check(max_dead_ticks <= 362 and max_out_ticks < 120, "Respawn or bounds failure")
	_check(max_idle_ticks < 1200 and max_stun_ticks < 1200, "Bot stuck or stunned for 10 seconds")
	_check(orphan_delta <= 0 and retained < 16 * 1024 * 1024, "Unexpected memory or orphan growth")
	print("[SERIES] ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)
