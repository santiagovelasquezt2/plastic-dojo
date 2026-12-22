class_name PickupItem
extends WeaponBase
## Collectible pickups:
## - Noodle Box: heals +35 HP on grab/touch when hurt, or is held & throwable at full HP!
## - Chi Idol: glowing golden figurine granting instant full 5.0 Chi orbs!

signal consumed(fighter: Node, kind: String)

const NOODLE_SIZE: Vector3 = Vector3(0.26, 0.30, 0.26)
const IDOL_HEIGHT: float = 0.38
const IDOL_RADIUS: float = 0.14
const NOODLE_GLB: String = "res://assets/models/weapons/noodle_box.glb"
const IDOL_GLB: String = "res://assets/models/weapons/chi_idol.glb"

const NOODLE_HEAL_AMOUNT: float = 35.0
const FULL_CHI_ORBS: float = 5.0

const IDLE_BOB_BASE: float = 0.06
const IDLE_BOB_AMPLITUDE_NOODLE: float = 0.055
const IDLE_BOB_AMPLITUDE_IDOL: float = 0.075
const IDLE_BOB_SPEED_NOODLE: float = 3.2
const IDLE_BOB_SPEED_IDOL: float = 3.8
const IDLE_SPIN_SPEED_NOODLE: float = 1.6
const IDLE_SPIN_SPEED_IDOL: float = 2.4
const POP_FEEDBACK_DURATION: float = 0.22
const POP_PEAK_SCALE: float = 1.45

@export_enum("noodle_box", "chi_idol") var pickup_kind: String = "noodle_box"

var _consumed: bool = false
var _aura_light: OmniLight3D = null
var _idle_anim_time: float = 0.0
var _grab_pop_timer: float = 0.0


class PickupPopFeedback extends Node3D:
	var elapsed: float = 0.0
	var duration: float = POP_FEEDBACK_DURATION
	var peak_scale: float = POP_PEAK_SCALE
	var peak_scale_reached: float = 1.0
	var current_scale_factor: float = 1.0
	var _start_pos: Vector3 = Vector3.ZERO

	func setup(origin: Vector3, visual: Node3D, kind: String) -> void:
		name = "PickupPopFeedback"
		add_to_group("pickup_pop_fx")
		global_position = origin
		_start_pos = origin
		if visual != null and is_instance_valid(visual):
			if visual.get_parent() != null:
				visual.get_parent().remove_child(visual)
			visual.position = Vector3.ZERO
			visual.scale = Vector3.ONE
			add_child(visual)
		else:
			var fallback := MeshInstance3D.new()
			var sphere := SphereMesh.new()
			sphere.radius = 0.16
			fallback.mesh = sphere
			fallback.material_override = WeaponBase.make_glossy_material(
				Color(1.0, 0.84, 0.24) if kind == "chi_idol" else Color(0.96, 0.94, 0.88),
				0.2,
				0.5 if kind == "chi_idol" else 0.0
			)
			add_child(fallback)

	func _physics_process(delta: float) -> void:
		elapsed += delta
		var t: float = clampf(elapsed / duration, 0.0, 1.0)
		var pop_phase: float = 0.36
		var scale_f: float
		if t < pop_phase:
			var up_t: float = t / pop_phase
			scale_f = lerpf(1.0, peak_scale, sin(up_t * PI * 0.5))
		else:
			var down_t: float = (t - pop_phase) / maxf(0.01, 1.0 - pop_phase)
			scale_f = lerpf(peak_scale, 0.01, down_t * down_t)
		current_scale_factor = scale_f
		peak_scale_reached = maxf(peak_scale_reached, scale_f)
		scale = Vector3.ONE * scale_f
		rotation.y += 14.0 * delta
		global_position = _start_pos + Vector3(0.0, 0.24 * t, 0.0)
		if elapsed >= duration:
			queue_free()


func _ready() -> void:
	weapon_kind = pickup_kind
	base_damage = 12.0
	throw_damage = 22.0 # Throwable Noodle Box ("First Aid" throwable!)
	knockback_force = 13.0
	min_hit_speed = 4.0
	effective_reach = IDOL_HEIGHT if pickup_kind == "chi_idol" else NOODLE_SIZE.y
	throw_spin_speed = 16.0
	mass = 0.65
	can_swing = (pickup_kind == "noodle_box")
	can_throw = (pickup_kind == "noodle_box")
	collision_layer = LAYER_PICKUP
	collision_mask = LAYER_WORLD | LAYER_ONEWAY | LAYER_FIGHTER_BODY
	_ensure_collider()
	super._ready()
	add_to_group("pickups")
	if pickup_kind == "chi_idol":
		_attach_golden_aura()


func _ensure_collider() -> void:
	if get_node_or_null("CollisionShape3D") != null:
		return
	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	if pickup_kind == "chi_idol":
		var cyl := CylinderShape3D.new()
		cyl.radius = IDOL_RADIUS
		cyl.height = IDOL_HEIGHT
		col.shape = cyl
	else:
		var box := BoxShape3D.new()
		box.size = NOODLE_SIZE
		col.shape = box
	add_child(col)


func _build_visuals() -> void:
	if pickup_kind == "chi_idol":
		_attach_glb_or_fallback(IDOL_GLB, _build_idol_fallback)
	else:
		_attach_glb_or_fallback(NOODLE_GLB, _build_noodle_fallback)


func _build_noodle_fallback(root: Node3D) -> void:
	var carton := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = NOODLE_SIZE
	carton.mesh = box
	carton.material_override = make_glossy_material(Color(0.96, 0.94, 0.88), 0.28)
	root.add_child(carton)

	var stamp := MeshInstance3D.new()
	var stamp_mesh := BoxMesh.new()
	stamp_mesh.size = Vector3(0.14, 0.14, NOODLE_SIZE.z + 0.01)
	stamp.mesh = stamp_mesh
	stamp.material_override = make_glossy_material(Color(0.86, 0.16, 0.14), 0.25)
	root.add_child(stamp)

	var stick_mat: StandardMaterial3D = make_glossy_material(Color(0.82, 0.65, 0.38), 0.35)
	for side in [-1.0, 1.0]:
		var stick := MeshInstance3D.new()
		var stick_mesh := CylinderMesh.new()
		stick_mesh.top_radius = 0.01
		stick_mesh.bottom_radius = 0.012
		stick_mesh.height = 0.28
		stick.mesh = stick_mesh
		stick.position = Vector3(side * 0.03, 0.18, 0.0)
		stick.rotation = Vector3(0.0, 0.0, side * -0.22)
		stick.material_override = stick_mat
		root.add_child(stick)


func _build_idol_fallback(root: Node3D) -> void:
	var gold_mat: StandardMaterial3D = make_glossy_material(
		Color(1.0, 0.82, 0.22), 0.16, 0.92, Color(1.0, 0.78, 0.18), 0.9
	)
	var base := MeshInstance3D.new()
	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = IDOL_RADIUS * 0.85
	base_mesh.bottom_radius = IDOL_RADIUS
	base_mesh.height = 0.10
	base.mesh = base_mesh
	base.position = Vector3(0.0, -0.14, 0.0)
	base.material_override = gold_mat
	root.add_child(base)

	var body := MeshInstance3D.new()
	var body_mesh := CapsuleMesh.new()
	body_mesh.radius = IDOL_RADIUS * 0.62
	body_mesh.height = 0.26
	body.mesh = body_mesh
	body.position = Vector3(0.0, 0.04, 0.0)
	body.material_override = gold_mat
	root.add_child(body)


func _attach_golden_aura() -> void:
	_aura_light = OmniLight3D.new()
	_aura_light.light_color = Color(1.0, 0.84, 0.25)
	_aura_light.light_energy = 2.2
	_aura_light.omni_range = 2.8
	add_child(_aura_light)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if _aura_light != null and is_instance_valid(_aura_light):
		_aura_light.light_energy = 1.8 + 0.6 * sin(_age * 5.0)
	_update_toy_animation(delta)
	if not _consumed and holder == null and not is_thrown and _age > 0.15:
		for body in get_colliding_bodies():
			var fighter: Node = _resolve_fighter_owner(body)
			if fighter != null and not _hit_cooldowns.has(fighter.get_instance_id()):
				if try_consume_by(fighter):
					break


func _update_toy_animation(delta: float) -> void:
	if _consumed or _visual_root == null or not is_instance_valid(_visual_root):
		return
	if holder == null and not is_thrown:
		_idle_anim_time += delta
		var is_idol: bool = (pickup_kind == "chi_idol")
		var bob_amp: float = IDLE_BOB_AMPLITUDE_IDOL if is_idol else IDLE_BOB_AMPLITUDE_NOODLE
		var bob_spd: float = IDLE_BOB_SPEED_IDOL if is_idol else IDLE_BOB_SPEED_NOODLE
		var spin_spd: float = IDLE_SPIN_SPEED_IDOL if is_idol else IDLE_SPIN_SPEED_NOODLE
		var breath_amp: float = 0.045 if is_idol else 0.025
		_visual_root.position = Vector3(0.0, IDLE_BOB_BASE + sin(_idle_anim_time * bob_spd) * bob_amp, 0.0)
		_visual_root.rotation = Vector3(0.0, wrapf(_idle_anim_time * spin_spd, 0.0, TAU), sin(_idle_anim_time * 2.2) * 0.08)
		_visual_root.scale = Vector3.ONE * (1.0 + breath_amp * sin(_idle_anim_time * 4.0))
	else:
		_visual_root.position = _visual_root.position.lerp(Vector3.ZERO, minf(1.0, delta * 18.0))
		_visual_root.rotation = _visual_root.rotation.lerp(Vector3.ZERO, minf(1.0, delta * 18.0))
		if _grab_pop_timer > 0.0:
			_grab_pop_timer = maxf(0.0, _grab_pop_timer - delta)
			var pop_t: float = _grab_pop_timer / 0.14
			_visual_root.scale = Vector3.ONE * (1.0 + 0.28 * sin(pop_t * PI))
		else:
			_visual_root.scale = Vector3.ONE


func try_consume_by(fighter: Node) -> bool:
	if _consumed or fighter == null or not is_instance_valid(fighter):
		return false
	if is_thrown and fighter == last_thrower:
		return false
	if "is_alive" in fighter and not bool(fighter.get("is_alive")):
		return false

	if pickup_kind == "chi_idol":
		_consumed = true
		_disarm_for_consume()
		if fighter.has_method("set_chi"):
			fighter.call("set_chi", FULL_CHI_ORBS)
		elif fighter.has_method("add_chi"):
			fighter.call("add_chi", FULL_CHI_ORBS)
		_emit_sfx_with_fighter("chi_charge", global_position, fighter)
		_spawn_pop_feedback()
		consumed.emit(fighter, pickup_kind)
		queue_free()
		return true

	# Noodle Box: consume to heal +35 HP if fighter is below full health; otherwise allow holding/throwing!
	var current_hp: float = float(fighter.get("health")) if "health" in fighter else 100.0
	var max_hp: float = float(fighter.get("max_health")) if "max_health" in fighter else 100.0
	if current_hp < max_hp - 0.5:
		_consumed = true
		_disarm_for_consume()
		if fighter.has_method("heal"):
			fighter.call("heal", NOODLE_HEAL_AMOUNT)
		_emit_sfx_with_fighter("noodle_eat", global_position, fighter)
		_spawn_pop_feedback()
		consumed.emit(fighter, pickup_kind)
		queue_free()
		return true
	return false


func _disarm_for_consume() -> void:
	collision_layer = 0
	collision_mask = 0
	var col := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if col != null:
		col.set_deferred("disabled", true)


func _spawn_pop_feedback() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var visual: Node3D = _visual_root
	_visual_root = null
	var pop := PickupPopFeedback.new()
	parent_node.add_child(pop)
	pop.setup(global_position, visual, pickup_kind)


func on_picked_up(fighter: Node, hand_body: RigidBody3D) -> void:
	if try_consume_by(fighter):
		return
	super.on_picked_up(fighter, hand_body)
	_grab_pop_timer = 0.14


func _on_body_entered(body: Node) -> void:
	if _consumed or body == null:
		return
	var fighter: Node = _resolve_fighter_owner(body)
	if fighter != null and holder == null:
		if is_thrown and fighter != last_thrower:
			# Thrown Noodle Box strikes the target for heavy damage!
			super._on_body_entered(body)
			return
		if not is_thrown and _age > 0.15 and not _hit_cooldowns.has(fighter.get_instance_id()):
			if try_consume_by(fighter):
				return
	super._on_body_entered(body)
