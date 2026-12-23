extends SceneTree

const MODEL := preload("res://scenes/characters/fighter_p1.tscn")
const SHOWCASE := preload("res://scenes/characters/fighter_showcase.tscn")
const PARTS := {
	"Pelvis": "", "Torso": "Pelvis", "Head": "Torso",
	"UpperArmL": "Torso", "LowerArmL": "UpperArmL", "HandL": "LowerArmL",
	"UpperArmR": "Torso", "LowerArmR": "UpperArmR", "HandR": "LowerArmR",
	"ThighL": "Pelvis", "ShinL": "ThighL", "FootL": "ShinL",
	"ThighR": "Pelvis", "ShinR": "ThighR", "FootR": "ShinR",
}
const JOINTS := {
	"Waist": "Torso", "Neck": "Head",
	"Shoulder": "UpperArm", "Elbow": "LowerArm", "Wrist": "Hand",
	"Hip": "Thigh", "Knee": "Shin", "Ankle": "Foot",
}
const PIXEL := 1.70 / 335.0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("[FIGHTER_MODEL] FAIL ", message)


func _check_rig(model: Node3D) -> void:
	for label: String in PARTS:
		var part := model.find_child(label, true, false) as Node3D
		_check(part != null, label)
		if not part:
			continue
		var parent: String = PARTS[label]
		_check(part.get_parent() == model if parent.is_empty() else part.get_parent().name == parent,
				label + " has incorrect parent")
		_check(part.global_transform.is_finite(), label + " transform")
		var meshes := part.find_children("*", "MeshInstance3D", false, false)
		_check(not meshes.is_empty(), label + " needs direct geometry")
		for item: MeshInstance3D in meshes:
			_check(item.mesh != null and item.get_aabb().has_volume(), item.name + " geometry")
			_check(item.material_override is ShaderMaterial, item.name + " material")
	for joint: String in JOINTS:
		for side: String in ([""] if joint in ["Neck", "Waist"] else ["L", "R"]):
			var ball := model.find_child(joint + "Ball" + side, true, false) as MeshInstance3D
			var socket := model.find_child(joint + "Socket" + side, true, false) as MeshInstance3D
			_check(ball != null and socket != null, joint + side + " ball and socket")
			if ball and socket:
				var driver := ball.get_parent() as Node3D
				_check(driver.name == JOINTS[joint] + side, ball.name + " driver")
				_check(socket.get_parent() == driver.get_parent(), socket.name + " parent")
				var center := ball.to_global(ball.get_aabb().get_center())
				_check(center.distance_to(driver.global_position) < 0.001, ball.name + " pivot")


func _check_height(model: Node3D) -> void:
	var bounds := AABB()
	for item: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var box := item.global_transform * item.get_aabb()
		bounds = box if not bounds.has_volume() else bounds.merge(box)
	var face := model.find_child("PaintedFace", true, false) as MeshInstance3D
	_check(face != null, "missing face")
	if not face:
		return
	var skull := face.global_transform * face.get_aabb()
	var height := skull.end.y - bounds.position.y
	print("[FIGHTER_MODEL] Crown to sole %.4f m, including hair %.4f m" % [height, bounds.size.y])
	_check(absf(bounds.position.y) < 0.001, "sole plane")
	_check(absf(height - 1.70) < 0.002, "crown to sole")
	_check(absf(skull.size.y - 72 * PIXEL) < 0.002, "head height")
	_check(absf(bounds.size.y - 350 * PIXEL) < 3 * PIXEL, "hair silhouette")
	var material := face.material_override as ShaderMaterial
	_check(material != null and material.get_shader_parameter("print_map") is Texture2D,
			"face texture")


func _run() -> void:
	var model := MODEL.instantiate() as Node3D
	var showcase := SHOWCASE.instantiate() as Node3D
	root.add_child(model)
	root.add_child(showcase)
	await physics_frame
	_check_rig(model)
	_check_height(model)
	var guard := showcase.get_node_or_null("Guard") as Node3D
	_check(guard != null and root.get_camera_3d() != null, "showcase setup")
	if guard:
		_check_rig(guard)
		for side in ["L", "R"]:
			var hand := guard.find_child("Hand" + side, true, false) as Node3D
			var foot := guard.find_child("Foot" + side, true, false) as Node3D
			if hand and foot:
				_check(hand.global_position.y > 0.90 and hand.global_position.z > 0.18,
						"guard fist " + side)
				_check(absf(foot.global_position.y - 37 * PIXEL) < 0.001 and
						foot.global_basis.y.is_equal_approx(Vector3.UP), "grounded foot " + side)
	model.free()
	showcase.free()
	if failures == 0:
		print("[FIGHTER_MODEL] PASS")
	quit(1 if failures else 0)
