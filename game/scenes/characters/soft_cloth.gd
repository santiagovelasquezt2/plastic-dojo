extends Node
## Bends one continuous cloth mesh between the rigid shells around it.
## The shells stay the source of motion. This only reads them, before drawing.

const PX := 1.70 / 335.0
const HIP := 253.0
const KNEE := 313.0
const DRIVERS: Array[NodePath] = [^".", ^"ThighL", ^"ThighL/ShinL", ^"ThighR", ^"ThighR/ShinR"]

static var _weighted := {}

var _cloth: MeshInstance3D
var _bones: Array[Node3D] = []
var _unbind: Array[Transform3D] = []
var _skeleton: RID


func _init(cloth: MeshInstance3D) -> void:
	name = "SoftCloth"
	process_priority = 100
	process_mode = PROCESS_MODE_ALWAYS
	_cloth = cloth
	var pelvis := cloth.get_parent() as Node3D
	for path in DRIVERS:
		var bone := pelvis.get_node(path) as Node3D
		_bones.append(bone)
		_unbind.append(bone.global_transform.affine_inverse() * pelvis.global_transform)
	var source := cloth.mesh
	if not _weighted.has(source):
		_weighted[source] = _weigh(source)
	cloth.mesh = _weighted[source]
	cloth.extra_cull_margin = 1.0
	_skeleton = RenderingServer.skeleton_create()
	RenderingServer.skeleton_allocate_data(_skeleton, _bones.size())
	_follow()
	RenderingServer.instance_attach_skeleton(cloth.get_instance(), _skeleton)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _skeleton.is_valid():
		RenderingServer.free_rid(_skeleton)


func _process(_delta: float) -> void:
	_follow()


func _follow() -> void:
	if not is_instance_valid(_cloth):
		return
	var to_cloth := _drawn(_bones[0]).affine_inverse()
	for i in _bones.size():
		RenderingServer.skeleton_bone_set_transform(_skeleton, i, to_cloth * _drawn(_bones[i]) * _unbind[i])


# The rigid shells are drawn between physics ticks. Match them.
func _drawn(node: Node3D) -> Transform3D:
	return node.get_global_transform_interpolated() if node.is_physics_interpolated_and_enabled() else node.global_transform


static func _weigh(source: Mesh) -> ArrayMesh:
	var arrays := source.surface_get_arrays(0)
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	for v: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		var x := absf(v.x / PX)
		var y := HIP - v.y / PX
		# The leg takes over along the crease from the crotch to the hip.
		var crease := 244.0 + 20.0 * (1.0 - exp(-pow(absf(atan2(v.x, v.z)) / .52, 1.6)))
		var leg := smoothstep(crease - 13.0, crease + 15.0, y)
		# The gusset between the legs stays with the pelvis.
		leg *= lerpf(smoothstep(0.0, 9.0, x), 1.0, smoothstep(272.0, 286.0, y))
		var shin := smoothstep(KNEE - 9.0, KNEE + 9.0, y)
		var side := 1 if v.x > 0 else 3
		bones.append_array([0, side, side + 1, 0])
		weights.append_array([1.0 - leg, leg * (1.0 - shin), leg * shin, 0.0])
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, source.surface_get_material(0))
	return mesh
