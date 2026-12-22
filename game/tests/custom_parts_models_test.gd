extends SceneTree
## ./play.sh --headless --fixed-fps 60 --script res://tests/custom_parts_models_test.gd
## Repeat at 120 after importing the project.

# Opposite corners in head/torso space, in metres. Allow modest sculpt changes
# while catching a moved pivot, a mirrored facing or a missing silhouette feature.
const CORNERS := {
	"hat_master_beard": [Vector3(-0.21, -0.41, -0.25), Vector3(0.31, 0.16, 0.25)],
	"hat_ninja_hood": [Vector3(-0.57, -0.19, -0.24), Vector3(0.25, 0.32, 0.24)],
	"hat_chef": [Vector3(-0.31, 0.09, -0.30), Vector3(0.27, 0.47, 0.29)],
	"hat_dragon_crown": [Vector3(-0.25, 0.10, -0.26), Vector3(0.34, 0.44, 0.26)],
	"acc_back_scroll": [Vector3(-0.35, -0.21, -0.28), Vector3(0.13, 0.24, 0.28)],
	"acc_shoulder_pads": [Vector3(-0.15, 0.02, -0.37), Vector3(0.15, 0.22, 0.37)],
}

var failures := 0


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("[PARTS] FAIL ", label)


func _inspect_mesh(part: String, mesh: Mesh) -> void:
	var bounds := mesh.get_aabb()
	_check(bounds.is_finite() and bounds.has_volume(), part + " invalid bounds")
	_check(bounds.position.distance_to(CORNERS[part][0]) < 0.03 and
			bounds.end.distance_to(CORNERS[part][1]) < 0.03, "%s socket bounds %s" % [part, bounds])
	_check(mesh.get_surface_count() >= 2, part + " missing enamel detail")
	for i in mesh.get_surface_count():
		var material := mesh.surface_get_material(i) as StandardMaterial3D
		_check(material != null and material.roughness < 0.4, "%s gloss %d" % [part, i])

	# Project actual triangle vertices at the fighter's game yaw. Use a 720p
	# display at the widest EntityFrameCamera setting (38 degrees, 24 metres).
	var faces := mesh.get_faces()
	_check(not faces.is_empty() and faces.size() % 3 == 0, part + " missing triangles")
	var yaw := deg_to_rad(-40.0 if part.begins_with("hat_") else -47.0)
	var turn := Basis(Vector3.UP, yaw)
	var focal_pixels := 360.0 / tan(deg_to_rad(19.0))
	var screen := Rect2()
	for i in faces.size():
		var v := turn * faces[i]
		if not v.is_finite():
			_check(false, part + " non-finite vertex")
			return
		var p := Vector2(v.x, v.y) * focal_pixels / (24.0 - v.z)
		screen = Rect2(p, Vector2.ZERO) if i == 0 else screen.expand(p)
	_check(screen.size.x >= 16.0 and screen.size.y >= 8.0, part + " too small at 720p")
	print("[PARTS] ", part, " 720p footprint ", screen.size.round(), " px")


func _inspect_part(part: String) -> void:
	var packed := load("res://assets/models/custom/%s.glb" % part) as PackedScene
	_check(packed != null, part + " missing PackedScene")
	if packed == null:
		return
	var model := packed.instantiate()
	_check(model is Node3D, part + " expected a 3D root")
	if model == null:
		return
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	if model is MeshInstance3D:
		meshes.append(model)
	_check(meshes.size() == 1, part + " expected one rigid mesh")
	for node in meshes:
		var piece := node as MeshInstance3D
		var parent: Node = piece
		while parent != null:
			_check(parent is Node3D and parent.transform.is_equal_approx(Transform3D.IDENTITY),
					part + " non-identity socket transform")
			parent = parent.get_parent()
		_check(piece.mesh != null, part + " missing mesh")
		if piece.mesh != null:
			_inspect_mesh(part, piece.mesh)
	model.free()
	_check(not is_instance_valid(model), part + " root still alive")
	for node in meshes:
		_check(not is_instance_valid(node), part + " mesh still alive")


func _initialize() -> void:
	for part in CORNERS:
		_inspect_part(part)
	print("[PARTS] Checked %d cosmetics, %d failures" % [CORNERS.size(), failures])
	quit(1 if failures else 0)
