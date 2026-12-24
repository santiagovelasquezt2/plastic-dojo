extends SceneTree

const SHOWCASE := preload("res://scenes/characters/master_bao_showcase.tscn")
const PIXEL := 1.70 / 334.0
# Joint name, parent, driver and selector pivot ordinate.
const CORE := [
	["Waist", "Pelvis", "Torso", 232],
	["Neck", "Torso", "Head", 155],
]
# Shoulder, elbow, hip and knee are the pivots of active_ragdoll_fighter.gd
# (185, 222, 253, 313 on the 335 ruler) on this 334 ruler. The old elbow, 204,
# was the biceps swivel seam, 79 mm above the joint the physics bends.
const LIMBS := [
	["Shoulder", "Torso", "UpperArm", 417 - 235 * 334.0 / 335.0],
	["Elbow", "UpperArm", "LowerArm", 417 - 198 * 334.0 / 335.0],
	["Wrist", "LowerArm", "Hand", 257],
	["Hip", "Pelvis", "Thigh", 417 - 167 * 334.0 / 335.0],
	["Knee", "Thigh", "Shin", 417 - 107 * 334.0 / 335.0],
	["Ankle", "Shin", "Foot", 383],
]
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		printerr("[MASTER_BAO] FAIL ", message)
		failures += 1


func _joint(model: Node3D, spec: Array, side: String) -> void:
	var label: String = spec[0]
	var parent: String = spec[1]
	if parent not in ["Torso", "Pelvis"]:
		parent += side
	var driver := model.find_child(spec[2] + side, true, false) as Node3D
	_check(driver != null, label + side + " driver")
	if not driver:
		return
	_check(driver.get_parent().name == parent, driver.name + " parent")
	_check(absf(driver.global_position.y - (417 - spec[3]) * PIXEL) < 0.001,
			driver.name + " pivot height")
	var ball := driver.get_node_or_null(label + "Ball" + side) as MeshInstance3D
	var socket := driver.get_parent().get_node_or_null(label + "Socket" + side) as MeshInstance3D
	_check(ball != null and socket != null, label + side + " hardware")
	if not ball or not socket:
		return
	var rest := driver.transform
	var center := ball.get_aabb().get_center()
	var cup := socket.global_transform
	driver.rotate_x(0.55)
	driver.rotate_y(-0.4)
	_check(ball.to_global(center).distance_to(driver.global_position) < 0.001,
			ball.name + " moved off pivot")
	_check(socket.global_transform.is_equal_approx(cup), socket.name + " followed ball")
	driver.transform = rest


func _dimensions(model: Node3D) -> void:
	var bounds := AABB()
	for piece: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var box := piece.global_transform * piece.get_aabb()
		_check(box.has_volume() and box.is_finite(), piece.name + " bounds")
		bounds = bounds.merge(box) if bounds.has_volume() else box
		var finish := piece.mesh.surface_get_material(0) as StandardMaterial3D
		_check(finish != null and finish.roughness >= 0.25 and finish.roughness < 0.5,
				piece.name + " molded finish")
		if piece.name in ["PaintedFace", "Beard"]:
			_check(finish.albedo_texture != null, piece.name + " embedded paint")
	_check(absf(bounds.position.y) < 0.001, "sole plane")
	_check(absf(bounds.size.y - 1.70) < 0.002, "standing height")
	var head := model.get_node("Pelvis/Torso/Head")
	var face := head.get_node("PaintedFace") as MeshInstance3D
	var beard := head.get_node("Beard") as MeshInstance3D
	_check(absf(face.get_aabb().size.y / PIXEL - 72.0) < 0.2, "head height")
	var tip := (beard.global_transform * beard.get_aabb()).position.y
	_check(absf(417.0 - tip / PIXEL - 189.0) < 2.0, "beard length")
	print("[MASTER_BAO] Crown to sole %.4f m" % bounds.size.y)


func _run() -> void:
	var scene := SHOWCASE.instantiate() as Node3D
	root.add_child(scene)
	var model := scene.get_node("MasterBao") as Node3D
	_check(model.get_node("Pelvis").get_parent() == model, "pelvis root")
	_check(root.get_camera_3d() == scene.get_node("FrontCamera"), "showcase camera")
	_dimensions(model)
	for rate in [60, 120]:
		Engine.physics_ticks_per_second = rate
		await physics_frame
		for spec in CORE:
			_joint(model, spec, "")
		for side in ["L", "R"]:
			for spec in LIMBS:
				_joint(model, spec, side)
		# A physics driver should retain control across ticks.
		var arm := model.get_node("Pelvis/Torso/UpperArmL") as Node3D
		var hand := arm.get_node("LowerArmL/HandL") as Node3D
		var start := hand.global_position
		var rest := arm.transform
		arm.rotate_x(-0.8)
		await physics_frame
		_check(hand.global_position.distance_to(start) > 0.2, "arm swing at %d Hz" % rate)
		arm.transform = rest
		_check(hand.global_position.is_equal_approx(start), "rest pose at %d Hz" % rate)
	scene.free()
	if failures == 0:
		print("[MASTER_BAO] PASS")
	quit(1 if failures else 0)
