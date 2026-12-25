extends Node3D
## Rigid glTF segments face +Z. Drive the segment nodes directly from physics.
## Only the initial pose is applied here. No animation competes with the driver.

const ContactShadow := preload("res://scenes/characters/contact_shadow.gd")
const SoftCloth := preload("res://scenes/characters/soft_cloth.gd")
const PLASTIC := preload("res://assets/characters/plastic_toy.gdshader")
const SELECTOR := preload("res://assets/characters/selector_vinyl.gdshader")
const GRAIN := preload("res://assets/characters/textures/grain.png")

@export var selector_finish := false
@export var combat_stance := false
@export_range(0.0, 1.0) var match_fill := 0.0
var match_shader := PLASTIC
var sun_direction := Vector3.ZERO


func _ready() -> void:
	var finishes := {}
	for mesh_instance: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		# Editor parts can supply a tint or a procedural mesh via the override.
		var source := mesh_instance.get_active_material(0) as StandardMaterial3D
		# The original's hands are matte beside the glossy clothes.
		var hand := mesh_instance.get_parent().name in [&"HandL", &"HandR"]
		var key := [source, SoftCloth.rests_on_legs(mesh_instance) or SoftCloth.under_sash(mesh_instance), hand]
		if not finishes.has(key):
			var material := ShaderMaterial.new()
			material.shader = SELECTOR if selector_finish else match_shader
			if key[1]:
				material.shader = SoftCloth.over_legs(material.shader)
			material.set_shader_parameter("pigment", source.albedo_color)
			material.set_shader_parameter("finish", source.roughness)
			material.set_shader_parameter("matte", 1.0 if hand else 0.0)
			if not selector_finish:
				material.set_shader_parameter("match_fill", match_fill)
				material.set_shader_parameter("sun_direction", sun_direction)
			material.set_shader_parameter("surface_grain", GRAIN)
			if source.albedo_texture:
				material.set_shader_parameter("print_map", source.albedo_texture)
			finishes[key] = material
		mesh_instance.material_override = finishes[key]
	add_child(SoftCloth.new($Pelvis))
	if combat_stance:
		_guard()
	add_child(ContactShadow.new($Pelvis/ThighL/ShinL/FootL, sun_direction))
	add_child(ContactShadow.new($Pelvis/ThighR/ShinR/FootR, sun_direction))


# Express the intended segment directions in fighter space so the same pose
# also works when the entire fighter faces the other player.
func _aim(pivot: Node3D, tip: Node3D, direction: Vector3) -> void:
	var swing := Quaternion(tip.position.normalized(), direction.normalized())
	pivot.global_basis = global_basis * Basis(swing)


func _guard() -> void:
	var pelvis := $Pelvis as Node3D
	var torso := $Pelvis/Torso as Node3D
	torso.rotation_degrees = Vector3(6, 22, -4)
	$Pelvis/Torso/Head.rotation_degrees = Vector3(-4, -27, 3)
	for side in ["L", "R"]:
		var sign_x := 1.0 if side == "L" else -1.0
		var thigh := pelvis.get_node("Thigh" + side) as Node3D
		var shin := thigh.get_node("Shin" + side) as Node3D
		var foot := shin.get_node("Foot" + side) as Node3D
		_aim(thigh, shin, Vector3(sign_x * 0.21, -0.19, 0.12))
		_aim(shin, foot, Vector3(sign_x * 0.13, -0.31, -0.12))
		foot.global_basis = global_basis * Basis(Vector3.UP, sign_x * 0.48)

		var upper := torso.get_node("UpperArm" + side) as Node3D
		var lower := upper.get_node("LowerArm" + side) as Node3D
		var hand := lower.get_node("Hand" + side) as Node3D
		if side == "R":
			_aim(upper, lower, Vector3(-0.155, -0.09, 0.05))
			_aim(lower, hand, Vector3(0.13, 0.012, 0.14))
		else:
			_aim(upper, lower, Vector3(0.126, -0.128, 0.103))
			_aim(lower, hand, Vector3(-0.017, 0.06, 0.18))
		hand.rotate_object_local(Vector3.UP, sign_x * -0.94)

	# Feet remain level. Lower the bent figure by the lost vertical reach.
	var ankle := $Pelvis/ThighL/ShinL/FootL as Node3D
	pelvis.position.y -= to_local(ankle.global_position).y - 37.0 * 1.70 / 335.0
