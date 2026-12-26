extends Node
## Bends the cloth from the waist to the shins over the hips and knees.
## Every garment piece reads one blend field, set by where a vertex sits at rest.
## Pieces that touch at rest therefore still touch when a leg folds: no open
## rims at the knee, and no thigh pushed through a sash, skirt or belt cord.
## The physics-driven segments stay the source of motion. This only reads them,
## before drawing. Mesh names and parents stay as built, for the editor.

const PX := 1.70 / 335.0
const HIP := 253.0
const KNEE := 313.0
const KNEE_BLEND := 9.0
## How far a hem that rests on the thighs is drawn towards the camera.
const HEM_LIFT := 13.0 * PX
## Draws those hems over the leg they lie on. SoftCloth writes the lift to UV2.x.
## A point moves along its own line of sight, so its place on screen is unchanged.
const HEM_VERTEX := """
void vertex() {
	if (!IN_SHADOW_PASS) {
		mat4 into = inverse(MODEL_MATRIX);
		vec3 eye = PROJECTION_MATRIX[3][3] == 0.0
				? (into * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz - VERTEX
				: mat3(into) * INV_VIEW_MATRIX[2].xyz;
		VERTEX += normalize(eye) * UV2.x;
	}
}
"""
const DRIVERS: Array[NodePath] = [^".", ^"ThighL", ^"ThighL/ShinL", ^"ThighR", ^"ThighR/ShinR"]

static var _weighted := {}
static var _over := {}


class Piece:
	var mesh: MeshInstance3D
	var skeleton: RID


var _bones: Array[Node3D] = []
var _unbind: Array[Transform3D] = [] # From pelvis space at rest to each bone.
var _pieces: Array[Piece] = []
var _sash := false


static func rests_on_legs(part: Node) -> bool:
	return part.name.get_slice("_", 0) in ["SkirtPanel", "Pleats", "WrapFold"]


## Trousers that a sash covers at the hip. Drawn further back there.
static func under_sash(part: Node) -> bool:
	return part.name.get_slice("_", 0) in ["Seat", "Breeches"]


static func over_legs(base: Shader) -> Shader:
	if "void vertex" in base.code:
		return base
	if not _over.has(base):
		var shader := Shader.new()
		shader.code = base.code + HEM_VERTEX
		_over[base] = shader
	return _over[base]


func _init(pelvis: Node3D) -> void:
	name = "SoftCloth"
	process_priority = 100
	process_mode = PROCESS_MODE_ALWAYS
	_sash = pelvis.has_node(^"SkirtPanel") and not pelvis.has_node(^"Pleats")
	for path in DRIVERS:
		var bone := pelvis.get_node(path) as Node3D
		_bones.append(bone)
		_unbind.append(_rest(bone, pelvis).affine_inverse())
	for i in _bones.size():
		for child in _bones[i].get_children():
			var part := child as MeshInstance3D
			if part and part.mesh is ArrayMesh and _is_cloth(part, i):
				_add(part, i)
	_follow()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for piece in _pieces:
			RenderingServer.free_rid(piece.skeleton)


func _process(_delta: float) -> void:
	_follow()


func _add(part: MeshInstance3D, bone: int) -> void:
	var to_pelvis := _unbind[bone].affine_inverse() * part.transform
	# Trousers split at the centre line. A skirt or a sash spans it.
	var spans := bone == 0 and part.name.get_slice("_", 0) not in ["TrouserSkin", "Seat", "Yoke"]
	var key := [part.mesh, to_pelvis, bone]
	if not _weighted.has(key):
		_weighted[key] = _weigh(part.mesh, to_pelvis, bone, spans, spans and _bones[0].has_node(^"Pleats"),
				HEM_LIFT if rests_on_legs(part) else -HEM_LIFT if _sash and under_sash(part) else 0.0)
	part.mesh = _weighted[key]
	part.extra_cull_margin = 1.0
	var piece := Piece.new()
	piece.mesh = part
	piece.skeleton = RenderingServer.skeleton_create()
	RenderingServer.skeleton_allocate_data(piece.skeleton, _bones.size())
	RenderingServer.instance_attach_skeleton(part.get_instance(), piece.skeleton)
	_pieces.append(piece)


func _follow() -> void:
	if not is_instance_valid(_bones[0]):
		return
	var moved: Array[Transform3D] = []
	for i in _bones.size():
		moved.append(_drawn(_bones[i]) * _unbind[i])
	for piece in _pieces:
		if not is_instance_valid(piece.mesh) or not piece.mesh.visible:
			continue
		var bone := _bones.find(piece.mesh.get_parent())
		if bone < 0:
			continue
		# The current local transform, so a later resize of the part still shows.
		var to_pelvis := _unbind[bone].affine_inverse() * piece.mesh.transform
		var to_mesh := (moved[bone] * to_pelvis).affine_inverse()
		for i in _bones.size():
			RenderingServer.skeleton_bone_set_transform(piece.skeleton, i, to_mesh * moved[i] * to_pelvis)


# The rigid shells are drawn between physics ticks. Match them.
func _drawn(node: Node3D) -> Transform3D:
	if not node.is_inside_tree():
		return _rest(node, _bones[0])
	return node.get_global_transform_interpolated() if node.is_physics_interpolated_and_enabled() else node.global_transform


static func _rest(node: Node3D, pelvis: Node3D) -> Transform3D:
	var result := Transform3D.IDENTITY
	while node != pelvis:
		result = node.transform * result
		node = node.get_parent_node_3d()
	return result


static func _is_cloth(part: MeshInstance3D, bone: int) -> bool:
	if "Ball" in part.name or "Socket" in part.name:
		return false
	# Master Bao's belt cord is a ring about the hips. It keeps its shape.
	if part.name.begins_with("HipCord") or part.name.begins_with("Twine"):
		return false
	# On the shins, only what reaches up into the knee.
	return bone not in [2, 4] or part.get_aabb().end.y + part.position.y > -KNEE_BLEND * PX


static func _weigh(source: ArrayMesh, to_pelvis: Transform3D, bone: int, spans: bool, skirt: bool, lift: float) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var bones := PackedInt32Array()
		var weights := PackedFloat32Array()
		var lifts := PackedVector2Array()
		for local: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
			var v := to_pelvis * local
			var x := v.x / PX
			var y := HIP - v.y / PX
			var out := absf(x) # Distance from the centre line, on the leg's own side.
			if bone > 0:
				out = maxf(0.0, x if bone < 3 else -x)
			# The leg takes over along the crease from the crotch to the hip.
			var crease := 244.0 + 20.0 * (1.0 - exp(-pow(absf(atan2(v.x, v.z)) / .52, 1.6)))
			var leg := smoothstep(crease - 13.0, crease + 15.0, y)
			if spans:
				# 4FB 1064: the skirt is one smooth bell. A sash is shorter and stiffer.
				# Both hang from the belt and tilt until the hem rests on the thigh.
				var hang := 0.62 * smoothstep(238.0, 294.0, y) if skirt else 0.78 * smoothstep(233.0, 267.0, y)
				# At the hip they lie on the leg. They bend at least as far as it does.
				var hip := smoothstep(0.5, 1.1, absf(atan2(v.x, v.z)))
				leg = lerpf(hang, maxf(hang, leg), hip * (0.6 if skirt else 1.0))
			# The gusset between the legs stays with the pelvis.
			if not spans:
				leg *= lerpf(smoothstep(0.0, 9.0, out), 1.0, smoothstep(277.0, 289.0, y))
			if spans:
				lifts.append(Vector2(lift * smoothstep(234.0, 248.0, y), 0.0))
				# P4's sash parts left of centre in front and is whole behind.
				var front := smoothstep(0.0, 12.0, v.z / PX)
				var half := 38.0 if skirt else lerpf(9.0, 12.0, front)
				var left := smoothstep(-half, half, x if skirt else x + 5.0 * front)
				bones.append_array([0, 1, 3, 0])
				weights.append_array([1.0 - leg, leg * left, leg * (1.0 - left), 0.0])
				continue
			var covered := smoothstep(0.7, 1.1, absf(atan2(v.x, v.z))) * (1.0 - smoothstep(246.0, 257.0, y))
			lifts.append(Vector2(lift * covered, 0.0))
			var shin := smoothstep(KNEE - KNEE_BLEND, KNEE + KNEE_BLEND, y)
			var side := (1 if v.x > 0 else 3) if bone == 0 else (1 if bone < 3 else 3)
			bones.append_array([0, side, side + 1, 0])
			weights.append_array([1.0 - leg, leg * (1.0 - shin), leg * shin, 0.0])
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
		if lift != 0.0:
			arrays[Mesh.ARRAY_TEX_UV2] = lifts
		mesh.add_surface_from_arrays(source.surface_get_primitive_type(surface), arrays)
		mesh.surface_set_material(surface, source.surface_get_material(surface))
		mesh.surface_set_name(surface, source.surface_get_name(surface))
	mesh.resource_name = source.resource_name
	return mesh
