extends SceneTree

const GLADE := preload("res://scenes/stages/glade.tscn")
const ROSTER := [
	preload("res://scenes/characters/fighter_p1.tscn"),
	preload("res://scenes/characters/fighter_p2.tscn"),
	preload("res://scenes/characters/fighter_p3.tscn"),
	preload("res://scenes/characters/fighter_p4.tscn"),
]
const FEATURE := ["SplitCollar", "ConicalHat", "PinTip", "Gather"]
const TOP := ["SplitCollar", "Vest", "Wrap", "Wrap"]
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		failed = true
		printerr("[FIGHTER_ROSTER] FAIL %d Hz " % Engine.physics_ticks_per_second, reason)


func _run() -> void:
	var stage := GLADE.instantiate() as Node3D
	stage.scale = Vector3.ONE * Fighter.H
	root.add_child(stage)
	for rate in [60, 120]:
		Engine.physics_ticks_per_second = rate
		await physics_frame
		var colors := []
		var faces := []
		for i in ROSTER.size():
			var rig := ROSTER[i].instantiate() as Node3D
			root.add_child(rig)
			var label := "P%d " % (i + 1)
			var detail := rig.find_child(FEATURE[i], true, false) as MeshInstance3D
			_check(detail != null and detail.get_aabb().has_volume(), label + FEATURE[i])
			var top := rig.find_child(TOP[i], true, false) as MeshInstance3D
			var face := rig.find_child("PaintedFace", true, false) as MeshInstance3D
			var color: Color = top.material_override.get_shader_parameter("pigment")
			var print_map: Texture2D = face.material_override.get_shader_parameter("print_map")
			_check(not colors.has(color), label + "duplicate jacket finish")
			_check(print_map != null and print_map.get_size() == Vector2(512, 512)
					and not faces.has(print_map), label + "face print")
			colors.append(color)
			faces.append(print_map)
			await _check_contacts(rig)
			rig.free()
	stage.free()
	if not failed:
		print("[FIGHTER_ROSTER] PASS")
	quit(1 if failed else 0)


func _check_contacts(rig: Node3D) -> void:
	var label := String(rig.name)
	var left := rig.get_node_or_null("ContactShadowL") as MeshInstance3D
	var right := rig.get_node_or_null("ContactShadowR") as MeshInstance3D
	_check(left != null and right != null, label + " shadows")
	if not left or not right:
		return
	var foot: Node3D = rig.get_node("Pelvis/ThighL/ShinL/FootL")
	var other: Node3D = rig.get_node("Pelvis/ThighR/ShinR/FootR")
	# Move only the pelvis as the live rig does. Sample the sloped path,
	# lower deck, then upper deck at known Glade survey coordinates.
	var pelvis: Node3D = rig.get_node("Pelvis")
	var bind := pelvis.position
	for point in [Vector2(1.0, 0.11), Vector2(-1.465, 1.52), Vector2(1.46, 2.4)]:
		pelvis.position = bind + Vector3(point.x, point.y, 0) * Fighter.H
		await physics_frame
		for patch: MeshInstance3D in [left, right]:
			var ankle := foot if patch == left else other
			_check(patch.visible and patch.mesh is PlaneMesh, label + " missing contact")
			_check(absf(patch.global_position.x - ankle.global_position.x) < 0.001
					and absf(patch.global_position.y - point.y * Fighter.H) < 0.04,
					label + " contact off surface " + str(point))
			_check(patch.global_basis.y.normalized().y > 0.96
					and absf(patch.global_basis.y.x) > 0.02, label + " slope")
		var planted: float = left.material_override.get_shader_parameter("strength")
		foot.position.y += 0.7
		await physics_frame
		var lifted: float = left.material_override.get_shader_parameter("strength")
		_check(lifted > 0.0 and lifted < planted and planted > 0.5
				and right.material_override.get_shader_parameter("strength") > 0.5,
				label + " independent height fade")
		foot.position.y += 1.0
		await physics_frame
		_check(not left.visible and right.visible, label + " airborne")
		foot.position.y -= 1.7
	pelvis.position = bind + Vector3(10, 0, 0)
	await physics_frame
	_check(not left.visible and not right.visible, label + " stale shadow off stage")
