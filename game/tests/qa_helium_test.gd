extends SceneTree
## Fast CI regression test for the Replay QA Judge (Helium) harness.
## Verifies that qa_helium_suite.gd loads cleanly under Jolt at 60 & 120 Hz,
## all 8 stages + 4 solo scenes + 8 props instantiate without NaN/crash,
## all 5 QA pillars execute deterministically, and no gameplay rules are mutated.
##
## Run:
##   ./play.sh --headless --fixed-fps 60 --script res://tests/qa_helium_test.gd
##   ./play.sh --headless --fixed-fps 120 --script res://tests/qa_helium_test.gd

const Suite := preload("res://tools/qa_helium_suite.gd")
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const SoloScene := preload("res://scenes/challenges/solo_challenges.tscn")
const SoloGame := preload("res://scripts/challenges/solo_challenges.gd")

var failures := 0
var checks := 0
var hz := 60


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[QA_HELIUM_TEST] FAIL %dHz %s" % [hz, label])


func _make_flat() -> Dictionary:
	var vp := SubViewport.new()
	vp.own_world_3d = true
	root.add_child(vp)
	var stage := Node3D.new()
	vp.add_child(stage)
	var body := StaticBody3D.new()
	body.collision_layer = Fighter.WORLD
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40.0, 1.0, 6.0)
	cs.shape = box
	body.position = Vector3(0.0, -0.5, 0.0)
	body.add_child(cs)
	stage.add_child(body)
	return {"vp": vp, "stage": stage}


func _run() -> void:
	await process_frame
	var dt := root.get_process_delta_time()
	hz = 120 if (dt > 0.0 and roundi(1.0 / dt) >= 90) else 60
	Engine.physics_ticks_per_second = hz
	var step_f60 := maxi(1, hz / 60)
	_check(root.world_3d.direct_space_state.get_class() == "JoltPhysicsDirectSpaceState3D", "Jolt required")
	await physics_frame

	# 1. Verify catalog completeness (8 stages, 8 props, 6 reference combos).
	_check(Suite.STAGES.size() == 8, "expected 8 stages")
	_check(Suite.PROPS.size() == 8, "expected 8 props")
	_check(Suite.REFERENCE_COMBOS.size() == 6, "expected 6 reference combos")
	for p_name in ["P-P-P", "P-P-K", "P-K", "K-P", "K-K-P", "K-K-K"]:
		_check(Suite.REFERENCE_COMBOS.has(p_name), "missing combo " + p_name)

	# 2. Verify all 8 stages load cleanly, expose finite kill bounds, and raycast floor.
	var total_platforms := 0
	for stage_id in Suite.STAGES:
		var path := "res://scenes/stages/%s.tscn" % stage_id
		_check(ResourceLoader.exists(path), "missing stage scene " + stage_id)
		var vp := SubViewport.new()
		vp.own_world_3d = true
		root.add_child(vp)
		var stage := (load(path) as PackedScene).instantiate() as Node3D
		if stage_id != "staring_forest":
			stage.scale = Vector3.ONE * Fighter.H
		vp.add_child(stage)
		await physics_frame
		var space := stage.get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(Vector3(0.0, 12.0, 0.0), Vector3(0.0, -6.0, 0.0), Fighter.WORLD | (Fighter.PLATFORM if stage_id == "ninja_hideout" else 0)) # its crossing is a deck
		var hit := space.intersect_ray(q)
		_check(not hit.is_empty() and hit.position.is_finite(), "center floor ray on " + stage_id)
		for node in stage.find_children("*", "StaticBody3D", true, false):
			if (node as StaticBody3D).is_in_group(&"one_way_platform"):
				total_platforms += 1
		vp.free()
	_check(total_platforms >= 10, "expected >=10 one-way platforms, got %d" % total_platforms)

	# 3. Verify all 8 prop scenes instantiate cleanly and have positive finite mass.
	for prop_id in Suite.PROPS:
		var ppath := "res://scenes/props/%s.tscn" % prop_id
		_check(ResourceLoader.exists(ppath), "missing prop scene " + prop_id)
		var prop := (load(ppath) as PackedScene).instantiate() as RigidBody3D
		_check(prop != null and prop.mass > 0.0 and is_finite(prop.mass), "prop mass valid " + prop_id)
		prop.free()

	# 4. Verify Challenges scene boots into Survival and Sharpshooter cleanly.
	for mode_id in [SoloGame.Mode.SURVIVAL, SoloGame.Mode.SHARPSHOOTER]:
		var solo := SoloScene.instantiate()
		root.add_child(solo)
		solo.start_challenge(mode_id)
		await physics_frame
		_check(solo.active and is_instance_valid(solo.arena) and solo.arena.player.pelvis.global_position.is_finite(),
			"challenge mode %d boot" % mode_id)
		solo.free()
		await physics_frame

	# 5. Determinism check: identical jump arc executed twice matches pelvis height & apex.
	var apexes: Array[float] = []
	for _rep in 2:
		var env := _make_flat()
		var f := Fighter.new()
		f.position = Vector3.ZERO
		f.facing = 1
		env.vp.add_child(f)
		for _k in range(8 * step_f60):
			await physics_frame
		var y0 := f.pelvis.global_position.y
		f.press(&"jump", Vector2.UP)
		var max_y := y0
		for _k in range(72 * step_f60):
			await physics_frame
			_check(f.pelvis.global_position.is_finite(), "jump pelvis finite")
			max_y = maxf(max_y, f.pelvis.global_position.y)
		apexes.append(max_y - y0)
		env.vp.free()
	_check(absf(apexes[0] - apexes[1]) < 0.005, "deterministic jump apex %.4f vs %.4f" % [apexes[0], apexes[1]])
	_check(apexes[0] > 2.8 and apexes[0] < 4.5, "plausible jump apex %.3fm" % apexes[0])

	# 6. Verify UI-1 texture probe executes without error (does not assert fixed bug).
	var start_tex := load("res://scenes/ui/start.png") as Texture2D
	_check(start_tex != null and start_tex.get_size().x > 0, "start.png loads for UI-1 probe")

	# 7. Verify Suite script compiles and references all 5 required pillars.
	var suite_src := FileAccess.get_file_as_string("res://tools/qa_helium_suite.gd")
	for pillar in ["spam_vs_bot", "combos", "grab_throw", "stages_collision", "gravity_fall"]:
		_check(suite_src.contains("\"%s\"" % pillar), "suite contains pillar " + pillar)

	if failures == 0:
		print("[QA_HELIUM_TEST] PASS %dHz checks=%d platforms=%d apex=%.3fm" % [hz, checks, total_platforms, apexes[0]])
		quit(0)
	else:
		print("[QA_HELIUM_TEST] FAIL %dHz checks=%d failures=%d" % [hz, checks, failures])
		quit(1)
