extends SceneTree
## Can a fighter get from the Staring Forest floor to the beam with ordinary
## moves, with and without the two side branch decks?
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
const STAGE := preload("res://scenes/stages/staring_forest.tscn")
const BEAM_Y := (330.0 - 201.0) * 1.7 / 45.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 120]:
		Engine.physics_ticks_per_second = hz
		for branches in [true, false]:
			for route in ["double_jump", "jump_grab"]:
				var ok := 0
				var note := ""
				var xs := [-2.9, -2.0, -1.0, 0.0, 1.0, 1.7]
				for x: float in xs:
					var stage: Node3D = STAGE.instantiate()
					root.add_child(stage)
					if not branches:
						for side in ["LeftBranch", "RightBranch"]:
							if stage.has_node(side):
								stage.get_node(side).free()
					var f := FIGHTER.instantiate()
					f.position = Vector3(x, 0.25, 0)
					root.add_child(f)
					await _wait(1.0, hz)
					var start: float = f.pelvis.global_position.y
					var peak := start
					f.press(&"jump")
					var gripped := false
					var second := false
					var held := false
					for t in hz * 3:
						await physics_frame
						peak = maxf(peak, f.pelvis.global_position.y)
						if route == "double_jump" and not second and t > hz * 0.2 and f.pelvis.linear_velocity.y < 1.0:
							f.press(&"jump")
							second = true
						if route == "jump_grab" and not held and t > hz * 0.12 and f.pelvis.linear_velocity.y < 6.0:
							f.press(&"grab", Vector2(0, 1), true)
							held = true
						gripped = gripped or is_instance_valid(f.grip)
					var on_beam: bool = f.grounded and f.pelvis.global_position.y > BEAM_Y + 0.6
					ok += int(on_beam if route == "double_jump" else gripped)
					note += " x%.1f:%.2f->%.2f%s" % [x, start, peak, "G" if gripped else ("B" if on_beam else "-")]
					f.free()
					stage.free()
					await physics_frame
				print("[REACH] hz=%d branches=%s %s %d/%d%s" % [hz, branches, route, ok, xs.size(), note])
	print("[REACH] DONE beam_y=%.3f" % BEAM_Y)
	quit()


func _wait(seconds: float, hz: int) -> void:
	for i in roundi(seconds * hz):
		await physics_frame
