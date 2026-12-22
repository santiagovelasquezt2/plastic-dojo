extends SceneTree
## ./play.sh --headless --fixed-fps 60 --script res://tests/prop_models_test.gd

# Approximate minimum and maximum in metres relative to the attachment point.
# The basket sits on the ground, and the hats fit the existing 0.2 m head.
const BOUNDS := {
	"plastic_fish": [Vector3(-0.49, -0.19, -0.22), Vector3(0.26, 0.27, 0.22)],
	"fish_basket": [Vector3(-1.16, 0, -1.16), Vector3(1.16, 1.35, 1.16)],
	"dodgeball": [Vector3(-0.24, -0.24, -0.25), Vector3(0.24, 0.24, 0.25)],
	"juggling_frog": [Vector3(-0.39, -0.27, -0.18), Vector3(0.31, 0.32, 0.21)],
	"team_hat_red": [Vector3(-0.43, -0.03, -0.36), Vector3(0.36, 0.41, 0.36)],
	"team_hat_blue": [Vector3(-0.43, -0.03, -0.36), Vector3(0.36, 0.35, 0.36)],
}

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("[PROPS] FAIL ", detail)


func _inspect(prop: String) -> void:
	var packed := load("res://assets/models/props/%s.glb" % prop) as PackedScene
	_check(packed != null, prop + " did not load")
	if packed == null:
		return
	var model := packed.instantiate()
	_check(model is Node3D, prop + " needs a 3D root")
	if model == null:
		return
	root.add_child(model)
	if prop == "plastic_fish":
		var tail := model.get_node_or_null("Koi/Tail") as MeshInstance3D
		var fan := model.get_node_or_null("Koi/Tail/Fan") as MeshInstance3D
		_check(tail != null and tail.global_position.is_equal_approx(Vector3.LEFT * 0.143),
			"fish tail hinge")
		_check(fan != null and fan.global_position.is_equal_approx(Vector3.LEFT * 0.301),
			"fish fan hinge")
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	if model is MeshInstance3D:
		meshes.append(model)
	var bounds := AABB()
	for instance: MeshInstance3D in meshes:
		var mesh := instance.mesh
		_check(mesh != null and mesh.get_surface_count() > 0, prop + " has an empty mesh")
		if mesh == null:
			continue
		for i in mesh.get_surface_count():
			_check(instance.get_active_material(i) != null, prop + " missing material")
		# Include the fish's nested tail and fan in the same coordinate space.
		var box := instance.global_transform * instance.get_aabb()
		_check(box.is_finite() and box.has_volume(), prop + " invalid mesh bounds")
		bounds = bounds.merge(box) if bounds.has_volume() else box
	_check(not meshes.is_empty(), prop + " has no MeshInstance3D")
	_check(bounds.position.distance_to(BOUNDS[prop][0]) < 0.035
		and bounds.end.distance_to(BOUNDS[prop][1]) < 0.035, "%s bounds %s" % [prop, bounds])
	model.free()
	_check(not is_instance_valid(model), prop + " root still alive")
	for instance in meshes:
		_check(not is_instance_valid(instance), prop + " mesh still alive")


func _run() -> void:
	for prop in BOUNDS:
		_inspect(prop)
	print("[PROPS] Checked %d models, %d failures" % [BOUNDS.size(), failures])
	quit(1 if failures else 0)
