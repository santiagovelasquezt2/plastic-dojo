extends SceneTree
## Run with --headless --fixed-fps 120 --script res://tests/fighter_regression.gd

var a := RagdollFighter.new()
var b := RagdollFighter.new()
var tick := 0
var failures := 0
var checks := 0
var extension := 0.0
var start_x := 0.0
var cue_frames := 0
var hit_sounds := 0
var staff: StaffWeapon


func _initialize() -> void:
	root.add_child(load("res://scenes/arena/lantern_cliff_courtyard.tscn").instantiate())
	a.setup(0, Color.GREEN, Vector3(-0.875, 1.3, 0.0))
	b.setup(1, Color.BLUE, Vector3(0.875, 1.3, 0.0))
	root.add_child(a)
	root.add_child(b)
	a.sfx_event.connect(func(event, _position):
		if event == "punch" or event == "kick":
			hit_sounds += 1
	)


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[FIGHTER] FAIL ", label)


func _reset_pair() -> void:
	a.respawn_at(Vector3(-0.45, 1.3, 0))
	b.respawn_at(Vector3(0.45, 1.3, 0))


func _physics_process(dt: float) -> bool:
	tick += 1
	var intent := InputIntent.new()
	var escape := InputIntent.new()
	if a._contact_cue.visible:
		cue_frames += 1
	if tick >= 2540:
		escape.block_held = true
	if tick > 240 and tick < 275:
		extension = maxf(extension, a._get_right_hand_tip().x - a.get_focus_position().x)
	if tick > 780 and tick < 900:
		intent.move = Vector2.RIGHT
	if tick >= 900 and tick < 1110:
		escape.chi_mod_held = true
	match tick:
		240:
			for fighter in [a, b]:
				var forward: float = (fighter._get_right_hand_tip().x - fighter.get_focus_position().x) * fighter.facing
				var stagger: float = fighter._get_right_hand_tip().distance_to(fighter._get_left_hand_tip())
				print("[FIGHTER] forward=", forward, " stagger=", stagger)
				_check(forward > 0.2 and stagger > 0.12, "mirrored guard and spring direction")
			intent.punch_pressed = true
		280:
			print("[FIGHTER] full punch extension=", extension)
			_check(extension > 0.5 and b.health == 100.0, "extend fist without hitting at 1.75 m")
			_check(cue_frames == 0, "no contact cue for a miss")
			intent.grab_pressed = true
		300:
			_check(not b.is_grabbed(), "no grab across open space")
			intent.jump_pressed = true
		360:
			var stride := a._lower_leg_l.position.distance_to(a._lower_leg_r.position)
			print("[FIGHTER] airborne stride=", stride)
			_check(not a.is_grounded() and stride > 0.35, "separated airborne legs")
		540, 1140, 1740:
			_reset_pair()
		780, 1380, 1980:
			intent.grab_pressed = true
			start_x = b.get_focus_position().x
		900:
			var travel := b.get_focus_position().x - start_x
			var gap := a._get_right_hand_tip().distance_to(b.get_focus_position())
			print("[FIGHTER] carry=", travel, " hand to torso=", gap)
			_check(a.is_holding_fighter() and b.is_grabbed() and travel > 1.0 and gap < 0.6, "carry opponent")
		1000:
			_check(b.is_grabbed(), "escape takes sustained input")
		1110:
			_check(not a.is_holding_fighter() and not b.is_grabbed(), "escape releases both fighters")
		1440:
			start_x = b.get_focus_position().x
			_check(b.is_grabbed(), "grab before throw")
			intent.punch_pressed = true
		1470:
			_check(not b.is_grabbed() and b.is_stunned() and b.get_focus_position().x > start_x + 1.0, "throw")
		1739:
			_check(b.is_grounded() and not b.is_stunned(), "recover after throw")
		2020:
			_check(b.is_grabbed(), "grab before reset")
			b.respawn_at(Vector3(3, 1.3, 0))
			_check(not a.is_holding_fighter() and not b.is_grabbed(), "reset releases both fighters")
			_check(not b._torso in a._torso.get_collision_exceptions(), "reset restores pair collisions")
			_reset_pair()
		2260, 2560:
			intent.punch_pressed = true
		2310:
			_check(b.health < 100.0 and cue_frames in range(12, 16) and not a._contact_cue.visible, "brief hit cue")
			_check(a._contact_cue.mesh.rings == 4, "diamond on damage")
			_check(hit_sounds == 1, "only actual hit plays punch sound")
			cue_frames = 0
			_reset_pair()
		2610:
			_check(b.health == 100.0 and cue_frames in range(12, 16) and not a._contact_cue.visible, "brief guard cue")
			_check(a._contact_cue.mesh.rings == 24, "round cue on guard")
			_check(hit_sounds == 1, "no damage sound on block")
			b.receive_hit(100, Vector3.ZERO, null)
			_check(not b.is_alive and b._torso.collision_layer == 0 and b._torso.get_collision_mask_value(1), "KO retains terrain contact only")
			b.respawn_at(Vector3(4, 1.3, 0))
			_check(b._torso.get_collision_mask_value(4) and b._lower_leg_l.get_collision_layer_value(3), "respawn restores core and limb contacts")
			staff = StaffWeapon.new()
			staff.position = Vector3(5, 1.5, 0)
			root.add_child(staff)
		2620:
			b._untangle(staff.global_position)
			_check(staff in b._torso.get_collision_exceptions() and not staff in a._torso.get_collision_exceptions(), "release only the wedged fighter")
			_check(b._torso.get_collision_layer_value(3) and b._torso.get_collision_mask_value(1) and not b._torso.get_collision_mask_value(4), "keep terrain and hurt boxes during release")
		2656:
			_check(not staff in b._torso.get_collision_exceptions() and b._torso.get_collision_mask_value(4), "restore contacts after sliding free")
			b._untangle(staff.global_position)
			b.respawn_at(Vector3(4, 1.3, 0))
			_check(not staff in b._torso.get_collision_exceptions() and b._torso.get_collision_mask_value(4), "respawn clears temporary wedge exceptions")
			print("[FIGHTER] %d checks, %d failures" % [checks, failures])
			quit(1 if failures else 0)
			return true
	a.apply_intent(intent, dt)
	b.apply_intent(escape, dt)
	return false
