extends Node3D
## A lacquered bob hanging from the rear eye of a swing beam.
## Visual only. The pivot and cord never change the grab volume.
var _angle := 0.0
var _speed := 0.0
var _phase := 0.0
var _last_rider := 0


func _ready() -> void:
	_phase = global_position.x
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color("ffbd48")
	brass.metallic = 0.45
	brass.roughness = 0.28
	var silk := StandardMaterial3D.new()
	silk.albedo_color = Color("b3203a")
	silk.roughness = 0.38
	_segment(0.0, 0.36, 0.016, 0.016, silk)
	_segment(0.34, 0.09, 0.035, 0.094, brass)
	_segment(0.43, 0.08, 0.094, 0.04, brass)
	_segment(0.50, 0.30, 0.041, 0.09, silk)
	_segment(0.55, 0.026, 0.055, 0.06, brass)


func _segment(start: float, length: float, top: float, bottom: float, finish: Material) -> void:
	var part := MeshInstance3D.new()
	var mold := CylinderMesh.new()
	mold.radial_segments = 10
	mold.rings = 1
	mold.top_radius = top
	mold.bottom_radius = bottom
	mold.height = length
	mold.material = finish
	part.mesh = mold
	part.position.y = -start - length * 0.5
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)


func _physics_process(dt: float) -> void:
	_phase += dt * 1.8
	var rider := 0
	for fighter: RagdollFighter in get_tree().get_nodes_in_group("fighters"):
		if fighter.state != RagdollFighter.FighterState.SWINGING:
			continue
		if absf(fighter._swing_anchor.x - global_position.x) > 0.1:
			continue
		rider = fighter.get_instance_id()
		if rider != _last_rider:
			_speed += clampf(fighter.get_linear_velocity().x * 0.4, -2.5, 2.5) + 1.6
		break
	_last_rider = rider
	_speed += (sin(_phase) * 0.9 - 20.0 * sin(_angle) - 1.25 * _speed) * dt
	_angle += _speed * dt
	rotation.z = _angle
