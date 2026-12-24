extends SceneTree
const MATCH := preload("res://scenes/matches/glade_match.tscn")
func _initialize():
	_run.call_deferred()
func _run():
	await process_frame
	var hz := roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	var stride := maxi(1, hz / 60)
	var arena = MATCH.instantiate()
	arena.player_count = 2
	arena.bot_seats = [0, 1]
	arena.bot_seed = 3
	root.add_child(arena)
	var zs := []
	var cs := []
	var reqs := []
	var dbs := []
	var kds := []
	for t in 1800 * stride:
		await physics_frame
		if t % stride == 0:
			zs.append(arena.camera.global_position.z)
			cs.append(arena.camera._center.z)
			reqs.append(arena.camera._safe_high.y - arena.camera._safe_low.y)
			dbs.append(arena.camera._duel_blend)
			kds.append(arena.fighters[0].knocked_down or arena.fighters[1].knocked_down)
	var worst := []
	for i in range(4, zs.size() - 4):
		if absf(zs[i] - zs[i-1]) > 1.5: continue
		var r1 := -log(zs[i]/zs[i-1]) * 60.0
		var r0 := -log(zs[i-1]/zs[i-2]) * 60.0
		var a := absf(r1 - r0) * 60.0
		if a > 15.0:
			worst.append([a, i, zs[i-1], zs[i], cs[i], reqs[i], dbs[i], kds[i]])
	worst.sort_custom(func(x,y): return x[0] > y[0])
	print("hz=", hz, " spikes>15:", worst.size())
	for w in worst.slice(0, 15):
		print("  a=%.1f f=%d z=%.3f->%.3f c=%.3f spanY=%.2f duel=%.2f kd=%s" % w)
	arena.free()
	quit()
