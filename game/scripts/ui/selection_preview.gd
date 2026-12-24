extends SubViewport
## One isolated studio per player. Re-render only the changed well. The
## selector finish supplies the softbox and the reflection from the recess.
const Parts := preload("res://scripts/ui/editor_parts.gd")
const ReadyStance := preload("res://scripts/matches/glade_ready_stance.gd")
const FRAME := Vector2(224, 432)
const HEIGHTS := [341, 357, 347, 332]
const SOLES := [572, 548, 548, 557]

# Torso and head rotations, then anatomical right / left. Each side gives
# shoulder-to-elbow, elbow-to-wrist, hip-to-knee and knee-to-ankle directions,
# followed by the foot rotation and the way the back of the fist faces
# (cOZJ 50.0). +Z is toward the viewer.
const STANCES := [
	[Vector3(7, 32, -6), Vector3(9, 18, -7),
		[Vector3(-6, -3, 9), Vector3(-2, 10, 4), Vector3(-6, -6, 6), Vector3(-4, -9, -3), Vector3(0, -40, 0), Vector3(-1, 4, -9)],
		[Vector3(4, -9, -1), Vector3(2, -3, 9), Vector3(5, -6, -5), Vector3(-1, -7, -7), Vector3(0, 62, 0), Vector3(-1, -10, -3)]],
	[Vector3(2, 39, 11), Vector3(12, 11, 5),
		[Vector3(-3, -6, 8), Vector3(5, 2, 8), Vector3(-1, -10, 1), Vector3(0, -10, -1), Vector3(0, -8, 0), Vector3(-9, 0, 5)],
		[Vector3(9, 5, -2), Vector3(9, -1, 4), Vector3(7, 3, 7), Vector3(-2, -9, -5), Vector3(50, 65, -15), Vector3(-2, 7, 7)]],
	[Vector3(1, -34, 17), Vector3(8, -16, 19),
		[Vector3(-3, -10, -2), Vector3(-1, 10, 3), Vector3(1, -10, 1), Vector3(1, -10, -1), Vector3(0, -64, 0), Vector3(-10, -1, 0)],
		[Vector3(9, 4, 4), Vector3(6, 8, 4), Vector3(3, 7, 9), Vector3(-1, -10, -1), Vector3(56, -8, 0), Vector3(6, 0, -8)]],
	[Vector3(4, -28, -6), Vector3(10, -22, 6),
		[Vector3(-8, 0, 3), Vector3(-9, -1, 4), Vector3(-7, -7, -3), Vector3(4, -8, -5), Vector3(0, -69, 0), Vector3(-4, 0, -9)],
		[Vector3(5, -8, 5), Vector3(3, 10, 2), Vector3(4, -7, 5), Vector3(3, -10, -2), Vector3(0, -24, 0), Vector3(6, -3, 7)]],
]
var fighter: Node3D
var camera := Camera3D.new()


func _init() -> void:
	own_world_3d = true
	transparent_bg = true
	size = Vector2i(FRAME * 2)
	render_target_update_mode = UPDATE_DISABLED
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	add_child(camera)


func display_fighter(base: int, parts: Array) -> void:
	if fighter:
		fighter.free()
	fighter = Parts.visual_rig(base, parts, true)
	fighter.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(fighter)


func pose(seat: int, locked: bool) -> void:
	var torso: Node3D = fighter.get_node("Pelvis/Torso")
	var head: Node3D = torso.get_node("Head")
	var stance: Array = STANCES[seat]
	torso.global_rotation_degrees = stance[0] if locked else Vector3(0, 0, -1.4)
	head.global_rotation_degrees = stance[1] if locked else Vector3.ZERO
	for i in 2:
		var side := "R" if i == 0 else "L"
		var s := -1.0 if i == 0 else 1.0
		var links: Array = stance[2 + i] if locked else [
			Vector3(.26*s, -1, 0), Vector3(.11*s, -1, 0), Vector3(.09*s, -1, 0),
			Vector3(.03*s, -1, 0), Vector3(0, 15*s, 0)]
		var arm: Node3D = torso.get_node("UpperArm" + side)
		var elbow: Node3D = arm.get_node("LowerArm" + side)
		var hand: Node3D = elbow.get_node("Hand" + side)
		var thigh: Node3D = fighter.get_node("Pelvis/Thigh" + side)
		var shin: Node3D = thigh.get_node("Shin" + side)
		var foot: Node3D = shin.get_node("Foot" + side)
		if locked:
			ReadyStance.fold_arm(arm, elbow, hand, links[0], links[1], links[5], 1.0)
		else:
			_aim(arm, elbow, links[0])
			_aim(elbow, hand, links[1])
			hand.rotation = Vector3.ZERO
		_aim(thigh, shin, links[2])
		_aim(shin, foot, links[3])
		foot.global_rotation_degrees = links[4]
	# Frame the assembled meshes, including unusually wide hats and gloves.
	var bounds := AABB()
	for mesh: MeshInstance3D in fighter.get_node("Pelvis").find_children("*", "MeshInstance3D", true, false):
		var box := mesh.global_transform * mesh.get_aabb()
		bounds = bounds.merge(box) if bounds.has_volume() else box
	var height: float = HEIGHTS[seat] if locked else 360
	var sole: float = SOLES[seat] if locked else 543
	var scale_per_pixel := maxf(bounds.size.y / height, bounds.size.x / 212)
	camera.size = FRAME.y * scale_per_pixel
	camera.position = Vector3(bounds.get_center().x, bounds.position.y + (sole - 365) * scale_per_pixel, 5)
	render_target_update_mode = UPDATE_ONCE


func _aim(joint: Node3D, tip: Node3D, direction: Vector3) -> void:
	joint.global_basis = Basis(Quaternion(tip.position.normalized(), direction.normalized()))
