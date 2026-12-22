extends SceneTree
## Verifies all Blender-generated weapon .glb and arena_props .glb assets import cleanly
## as PackedScenes with valid MeshInstance3D children, PBR materials, game-ready triangle
## counts, and exact / sane non-degenerate AABBs.

const WEAPON_BOUNDS: Dictionary = {
	"staff.glb": [Vector3(-0.045, -0.85, -0.045), Vector3(0.045, 0.85, 0.045)],
	"nunchaku_handle.glb": [Vector3(-0.038, -0.17, -0.038), Vector3(0.038, 0.17, 0.038)],
	"shuriken.glb": [Vector3(-0.14, -0.14, -0.0125), Vector3(0.14, 0.14, 0.0125)],
	"clay_pot.glb": [Vector3(-0.22, -0.225, -0.22), Vector3(0.22, 0.225, 0.22)],
	"noodle_box.glb": [Vector3(-0.13, -0.15, -0.13), Vector3(0.13, 0.15, 0.13)],
	"weapon_crate.glb": [Vector3(-0.275, -0.275, -0.275), Vector3(0.275, 0.275, 0.275)],
	"chi_idol.glb": [Vector3(-0.14, -0.19, -0.14), Vector3(0.14, 0.19, 0.14)],
}

const ARENA_PROPS: Array[String] = [
	"paper_lantern.glb",
	"gong_stand.glb",
	"dojo_bonsai.glb",
	"stone_lion_mini.glb",
	"plastic_cloud.glb",
	"pagoda_banner.glb",
]

const MIN_TRIS: int = 200
const MAX_TRIS: int = 2500

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("[FAIL] blender_weapons_test: ", detail)


func _collect_meshes(node: Node) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		result.append(node as MeshInstance3D)
	for child in node.find_children("*", "MeshInstance3D", true, false):
		if child is MeshInstance3D:
			result.append(child as MeshInstance3D)
	return result


func _count_mesh_tris(mesh: Mesh) -> int:
	var tris: int = 0
	for s in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(s)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays.size() > Mesh.ARRAY_INDEX and arrays[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
		if indices.size() > 0:
			tris += indices.size() / 3
		elif arrays.size() > Mesh.ARRAY_VERTEX and arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
			tris += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return tris


func _verify_glb(path: String, expected_bounds: Variant, min_extent: float, max_extent: float) -> void:
	_check(ResourceLoader.exists(path), "Missing resource: " + path)
	var res: Resource = ResourceLoader.load(path)
	_check(res is PackedScene, "Failed to load as PackedScene: " + path)
	if not (res is PackedScene):
		return

	var inst: Node = (res as PackedScene).instantiate()
	_check(inst != null and inst is Node3D, "Instantiated root is not Node3D: " + path)
	if inst == null:
		return

	var meshes: Array[MeshInstance3D] = _collect_meshes(inst)
	_check(not meshes.is_empty(), "No MeshInstance3D found in: " + path)

	var combined_aabb := AABB()
	var has_aabb := false
	var total_tris: int = 0

	for mi in meshes:
		_check(mi.mesh != null, "Null mesh on MeshInstance3D in: " + path)
		if mi.mesh == null:
			continue
		_check(mi.transform.is_equal_approx(Transform3D.IDENTITY), "Non-identity mesh transform in: " + path)
		var surf_count: int = mi.mesh.get_surface_count()
		_check(surf_count >= 1, "Zero mesh surfaces in: " + path)
		for s in range(surf_count):
			var mat: Material = mi.mesh.surface_get_material(s)
			_check(mat != null, "Missing material on surface %d in %s" % [s, path])
			if mat is BaseMaterial3D:
				var bm := mat as BaseMaterial3D
				_check(bm.roughness >= 0.15 and bm.roughness <= 0.40, "Out-of-range plastic roughness %.3f in %s" % [bm.roughness, path])
		total_tris += _count_mesh_tris(mi.mesh)
		var aabb: AABB = mi.get_aabb()
		if not has_aabb:
			combined_aabb = aabb
			has_aabb = true
		else:
			combined_aabb = combined_aabb.merge(aabb)

	_check(has_aabb, "No AABB computed for: " + path)
	_check(combined_aabb.position.is_finite() and combined_aabb.size.is_finite(), "Non-finite AABB in: " + path)
	_check(
		combined_aabb.size.x >= min_extent and combined_aabb.size.y >= min_extent and combined_aabb.size.z >= min_extent,
		"Degenerate tiny AABB %s in %s" % [str(combined_aabb.size), path]
	)
	_check(
		combined_aabb.size.x <= max_extent and combined_aabb.size.y <= max_extent and combined_aabb.size.z <= max_extent,
		"Oversized AABB %s in %s" % [str(combined_aabb.size), path]
	)
	_check(
		total_tris >= MIN_TRIS and total_tris <= MAX_TRIS,
		"Triangle count %d outside [%d, %d] in %s" % [total_tris, MIN_TRIS, MAX_TRIS, path]
	)

	if expected_bounds is Array and (expected_bounds as Array).size() == 2:
		var exp_min: Vector3 = (expected_bounds as Array)[0]
		var exp_max: Vector3 = (expected_bounds as Array)[1]
		var eps: float = 0.001
		_check(
			combined_aabb.position.distance_to(exp_min) < eps and combined_aabb.end.distance_to(exp_max) < eps,
			"Exact weapon bounds mismatch in %s: got %s..%s expected %s..%s" % [
				path, str(combined_aabb.position), str(combined_aabb.end), str(exp_min), str(exp_max)
			]
		)

	print(
		"[MODEL] ", path.get_file(),
		" tris=", total_tris,
		" meshes=", meshes.size(),
		" aabb=", combined_aabb.position.snapped(Vector3(0.0001, 0.0001, 0.0001)),
		"..", combined_aabb.end.snapped(Vector3(0.0001, 0.0001, 0.0001))
	)
	inst.free()


func _run() -> void:
	var baseline_orphans: float = Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)

	for file_name: String in WEAPON_BOUNDS.keys():
		_verify_glb("res://assets/models/weapons/" + file_name, WEAPON_BOUNDS[file_name], 0.02, 2.0)

	for prop_name: String in ARENA_PROPS:
		_verify_glb("res://assets/models/arena_props/" + prop_name, null, 0.04, 3.5)

	var end_orphans: float = Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	_check(end_orphans <= baseline_orphans, "Leaked orphan nodes: %d -> %d" % [int(baseline_orphans), int(end_orphans)])

	if _failures == 0:
		print("[PASS] blender_weapons_test checks=", _checks)
	else:
		printerr("[FAIL] blender_weapons_test checks=", _checks, " failures=", _failures)
	quit(int(_failures > 0))
