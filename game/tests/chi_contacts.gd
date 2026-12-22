extends SceneTree
## Dash through a guarded, exposed, protected or defeated target at 120 Hz.
const DT := 1.0 / 120.0
var a := RagdollFighter.new()
var b := RagdollFighter.new()
var sounds: Array[String] = []
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("[CHI] FAIL ", label)


func _dash() -> InputIntent:
	var input := InputIntent.new()
	input.move = Vector2.RIGHT
	input.punch_held = true
	input.chi_mod_pressed = true
	input.chi_mod_held = true
	return input


func _run() -> void:
	root.add_child(preload("res://scenes/arena/lantern_cliff_courtyard.tscn").instantiate())
	for fighter in [a, b]:
		fighter.setup(int(fighter == b), Color.WHITE, Vector3(0, 1.3, 0))
		root.add_child(fighter)
		fighter.sfx_event.connect(func(event, _pos): sounds.append(event))
	for mode in ["exposed", "guard", "protected", "defeated"]:
		a.respawn_at(Vector3(-1.2, 1.3, 0))
		b.respawn_at(Vector3(1.2, 1.3, 0))
		var guard := InputIntent.new()
		guard.block_held = mode == "guard"
		for i in (12 if mode == "protected" else 180):
			a.apply_intent(null, DT)
			b.apply_intent(guard, DT)
			await physics_frame
		if mode == "defeated":
			b.receive_hit(100, Vector3.ZERO, null)
			_check(not b.is_alive, "KO setup")
		sounds.clear()
		var closest := INF
		var cue := 0
		for i in 32:
			closest = minf(closest, a.get_focus_position().distance_to(b.get_focus_position()))
			a.apply_intent(_dash() if i == 0 else null, DT)
			if a._contact_cue.visible:
				cue = a._contact_cue.mesh.rings
			b.apply_intent(guard, DT)
			await physics_frame
		print("[CHI] ", mode, " closest=", closest, " hp=", b.health, " sounds=", sounds)
		_check(closest <= 0.92 and sounds.count("firefly_dash") == 1, mode + " in range")
		_check(sounds.count("kick") == int(mode == "exposed"), mode + " kick")
		_check(sounds.count("block") == int(mode == "guard"), mode + " block")
		_check(cue == {"exposed": 4, "guard": 24}.get(mode, 0), mode + " contact shape")
		_check(b.health == {"exposed": 83, "guard": 100, "protected": 100, "defeated": 0}[mode], mode + " damage")
		_check(a.chi_system.is_in_firefly() == (mode in ["protected", "defeated"]), mode + " stop")
	_test_crates()
	print("[CHI] failures=", failures)
	quit(int(failures > 0))


func _test_crates() -> void:
	# Hold several contacts still for eight steps. Extra HP exposes duplicate damage.
	var pos := Vector3(-6, 5, 0)
	var crates: Array[ContainerProp] = []
	for i in 3:
		var crate := preload("res://scenes/weapons/weapon_crate.tscn").instantiate() as ContainerProp
		crate.max_hp = 500
		crate.position = pos + Vector3(i * 0.3, 0, 0)
		root.add_child(crate)
		crates.append(crate)
	crates[2].holder = a
	for dash in [1, 2]:
		a.chi_system.reset()
		for i in 8:
			a.chi_system.tick(_dash() if i == 0 else InputIntent.new(), DT, pos, pos, true, false)
		print("[CHI] dash ", dash, " HP ", crates[0]._hp, " ", crates[1]._hp, " held ", crates[2]._hp)
		for crate in crates:
			var expected: float = 500.0 if crate.holder == a else 500.0 - dash * ChiSystem.FIREFLY_DAMAGE
			_check(crate._hp == expected, "one hit per dash per loose crate, spare own item")
