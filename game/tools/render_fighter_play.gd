extends "res://tools/render_fighter_models.gd"
## All five fighters in the pose of one reference gameplay frame each.
## ./play.sh --rendering-driver opengl3 --audio-driver Dummy --fixed-fps 60 \
##   --script res://tools/render_fighter_play.gd -- <outdir> [who,who]
## Writes play_<who>.png and play.json (head pixel). compare_fighter_play.py pairs them.
##
## Joint offsets are read off the reference frame by eye, in build units: x right,
## y up on screen. Depth follows from the bone length, z gives only its sign.
## turn: hips, torso, head as (pitch, yaw, roll) degrees. foot: where the toe points.

const PLAY := {
	"p1": { # 4FB 79, tutorial card. The legs leave the frame at the knee.
		"turn": [Vector3(0, 8, 0), Vector3(0, 6, 0), Vector3(6, 2, 0)],
		"L": [Vector3(42, -25, 1), Vector3(-12, -60, -1), Vector3(.5, 0, 1), Vector3(.4, -.2, .9)],
		"R": [Vector3(-9, -55, 1), Vector3(-6, -62, -1), Vector3(-.2, 0, 1), Vector3(-.2, -.2, .9)],
		"armL": [Vector3(24, -18, 1), Vector3(-6, -5, 1), Vector3(-.2, -.1, 1)],
		"armR": [Vector3(-32, -15, 1), Vector3(35, -2, 1), Vector3(.9, 0, .4)],
		"sky": Color(.16, .13, .1), "key": Color(1, .86, .66),
	},
	"p2": { # gZv, side guard
		"turn": [Vector3(0, 42, 0), Vector3(0, 42, 0), Vector3(4, 34, 0)],
		"L": [Vector3(22, -48, 1), Vector3(-42, -36, -1), Vector3(.8, 0, .6), Vector3(.86, -.12, .5)],
		"R": [Vector3(14, -51, 1), Vector3(-20, -47, -1), Vector3(.8, 0, .6), Vector3(.86, -.12, .5)],
		"armL": [Vector3(24, -27, -1), Vector3(35, 14, 1), Vector3(.9, .3, .3)],
		"armR": [Vector3(-14, -20, 1), Vector3(36, 5, 1), Vector3(1, 0, .1)],
		"sky": Color(.86, .62, .2), "key": Color(1, .86, .6),
	},
	"p3": { # 4FB 1064, challenge card
		"turn": [Vector3(0, 38, 0), Vector3(0, 30, 0), Vector3(2, 14, 4)],
		"L": [Vector3(2, -52, 1), Vector3(-56, -38, -1), Vector3(.8, 0, .6), Vector3(.88, -.25, .4)],
		"R": [Vector3(26, -49, 1), Vector3(-34, -58, -1), Vector3(.8, 0, .6), Vector3(.82, -.3, .48)],
		"armL": [Vector3(24, -26, 1), Vector3(24, 14, 1), Vector3(.9, .1, .4)],
		"armR": [Vector3(-32, -15, 1), Vector3(35, 0, 1), Vector3(.8, 0, .6)],
		"sky": Color(.12, .11, .12), "key": Color(1, .93, .9),
	},
	"p4": { # gameplay guard, 85 x 140 px in the source
		"turn": [Vector3(4, 6, 0), Vector3(8, 6, 0), Vector3(10, 2, 0)],
		"L": [Vector3(37, -24, 1), Vector3(-34, -48, -1), Vector3(.6, 0, .8), Vector3(.35, -.3, .88)],
		"R": [Vector3(-9, -36, 1), Vector3(-3, -52, -1), Vector3(0, 0, 1), Vector3(.1, -.35, .93)],
		"armL": [Vector3(30, -20, 1), Vector3(-18, -5, 1), Vector3(-.4, -.1, .9)],
		"armR": [Vector3(-32, -17, 1), Vector3(33, -3, 1), Vector3(.7, -.1, .7)],
		"sky": Color(.45, .27, .06), "key": Color(1, .85, .6),
	},
	"bao": { # 4FB 79, tutorial card
		"turn": [Vector3(0, 14, 0), Vector3(0, 12, 0), Vector3(0, 6, 3)],
		"L": [Vector3(20, -52, 1), Vector3(12, -62, -1), Vector3(.4, 0, 1), Vector3(.5, -.2, .8)],
		"R": [Vector3(-27, -36, 1), Vector3(34, -60, -1), Vector3(-.7, 0, .7), Vector3(-.9, -.15, .4)],
		"armL": [Vector3(24, -18, 1), Vector3(-30, 3, 1), Vector3(-.9, 0, .4)],
		"armR": [Vector3(-30, -22, 1), Vector3(18, 6, 1), Vector3(.3, -.1, .95)],
		"sky": Color(.2, .17, .11), "key": Color(1, .86, .66),
	},
}


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		printerr("usage (with a renderer): -- <outdir> [who,..]")
		quit(1)
		return
	out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	_studio()
	# Stage light: warm key from behind the left shoulder, dim fill in front.
	var suns := studio.find_children("*", "DirectionalLight3D", false, false)
	suns[0].rotation_degrees = Vector3(-38, -28, 0)
	suns[1].rotation_degrees = Vector3(-30, 155, 0)
	var heads := {}
	for id in args[1].split(",") if args.size() > 1 else PackedStringArray(PLAY.keys()):
		var pose: Dictionary = PLAY[id]
		camera.environment.background_color = pose.sky
		for sun in suns:
			sun.light_color = pose.key
		var rig := _load(id, false)
		studio.add_child(rig)
		await process_frame
		_pose(rig, pose)
		var target := Vector3(0, (420 - 225) * PX, 0)
		camera.set_perspective(rad_to_deg(2 * atan(225 * PX / 3)), .1, 50)
		camera.look_at_from_position(target + Vector3.BACK * 3, target)
		for frame in 3:
			await RenderingServer.frame_post_draw
		studio.get_texture().get_image().save_png(out.path_join("play_%s.png" % id))
		var at := camera.unproject_position((rig.get_node("Pelvis/Torso/Head") as Node3D).global_position)
		heads[id] = [at.x, at.y]
		print("[PLAY] ", id, " head pivot ", at)
		rig.free()
	var file := FileAccess.open(out.path_join("play.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(heads))
	file.close()
	quit()


func _pose(rig: Node3D, pose: Dictionary) -> void:
	var pelvis := rig.get_node("Pelvis") as Node3D
	var torso := pelvis.get_node("Torso") as Node3D
	var turned := [pelvis, torso, torso.get_node("Head")]
	for i in 3:
		var t: Vector3 = pose.turn[i]
		(turned[i] as Node3D).global_basis = Basis.from_euler(t * PI / 180)
	for side: String in ["L", "R"]:
		var row: Array = pose[side]
		var thigh := pelvis.get_node("Thigh" + side) as Node3D
		var shin := thigh.get_node("Shin" + side) as Node3D
		var foot := shin.get_node("Foot" + side) as Node3D
		_aim(thigh, shin.position, Vector3.BACK, row[0], row[2])
		_aim(shin, foot.position, Vector3.BACK, row[1], row[2])
		var ahead: Vector3 = row[3].normalized()
		var across := Vector3.UP.cross(ahead).normalized()
		foot.global_basis = Basis(across, ahead.cross(across), ahead)
		row = pose["arm" + side]
		var outer := Vector3.RIGHT if side == "L" else Vector3.LEFT
		var upper := torso.get_node("UpperArm" + side) as Node3D
		var lower := upper.get_node("LowerArm" + side) as Node3D
		var hand := lower.get_node("Hand" + side) as Node3D
		_aim(upper, lower.position, outer, row[0], outer + Vector3.UP)
		_aim(lower, hand.position, outer, row[1], Vector3.UP)
		hand.global_basis = _frame(row[2], Vector3.UP) * _frame(Vector3.DOWN, outer).inverse()
