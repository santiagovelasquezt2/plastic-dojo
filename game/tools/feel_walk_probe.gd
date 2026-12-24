extends SceneTree
## Locomotion probe for docs/feel/walk_legs.md. Prints one CSV row per 60 Hz
## frame: input, pelvis, soles, knees, torso lean and support anchors.
## ./play.sh --headless --fixed-fps 120 --script res://tools/feel_walk_probe.gd -- walk
const Fighter = preload("res://scripts/physics/active_ragdoll_fighter.gd")
const Scene = preload("res://scenes/combat/ragdoll_fighter.tscn")
# [frames, axis, run]
const PLANS := {
	"walk": [[30, 0.0, false], [150, 1.0, false], [45, 0.0, false]],
	"run": [[30, 0.0, false], [150, 1.0, true], [45, 0.0, false]],
	"turn": [[30, 0.0, false], [70, 1.0, true], [80, -1.0, true], [45, 0.0, false]],
	"walkturn": [[30, 0.0, false], [70, 1.0, false], [70, -1.0, false], [45, 0.0, false]],
	"footsies": [[30, 0.0, false], [18, 1.0, false], [14, 0.0, false], [16, -1.0, false], [14, 0.0, false],
		[20, 1.0, false], [30, 0.0, false]],
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var hz := roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	var step := hz / 60
	var plan: Array = PLANS[OS.get_cmdline_user_args()[0]]
	var floor_body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 5)
	collider.shape = box
	floor_body.add_child(collider)
	floor_body.position.y = -0.5
	root.add_child(floor_body)
	var f: Fighter = Scene.instantiate()
	root.add_child(f)
	for i in 49 * step:
		await physics_frame
	print("f,axis,run,px,py,lx,ly,rx,ry,kl,kr,tl,hl,lp,rp,clip,tick,mir,face,vx,thl,thr,pitch")
	var n := 0
	for seg in plan:
		f.set_move(seg[1], seg[2])
		for i in int(seg[0]) * step:
			await physics_frame
			if i % step:
				continue
			var sl: Vector3 = f.bodies.ShinL.to_global(Vector3.DOWN * 53.5 * Fighter.PX)
			var sr: Vector3 = f.bodies.ShinR.to_global(Vector3.DOWN * 53.5 * Fighter.PX)
			var kl := wrapf(f.bodies.ShinL.rotation_degrees.z - f.bodies.ThighL.rotation_degrees.z, -180, 180)
			var kr := wrapf(f.bodies.ShinR.rotation_degrees.z - f.bodies.ThighR.rotation_degrees.z, -180, 180)
			print("%d,%.2f,%d,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.1f,%.1f,%.1f,%.1f,%d,%d,%s,%.2f,%d,%d,%.3f,%.1f,%.1f,%.1f" % [
				n, seg[1], int(seg[2]), f.pelvis.global_position.x, f.pelvis.global_position.y,
				sl.x, sl.y, sr.x, sr.y, kl, kr, f.bodies.Torso.rotation_degrees.z,
				f.bodies.Head.rotation_degrees.z, int(f._plants.has(10)), int(f._plants.has(6)),
				f._motion.clip, f._motion.tick, int(f._motion.mirror_legs), f.facing, f.pelvis.linear_velocity.x,
				f.bodies.ThighL.rotation_degrees.z, f.bodies.ThighR.rotation_degrees.z,
				rad_to_deg(atan2(f.bodies.Head.global_position.x - f.pelvis.global_position.x,
				f.bodies.Head.global_position.y - f.pelvis.global_position.y))])
			n += 1
	quit()
