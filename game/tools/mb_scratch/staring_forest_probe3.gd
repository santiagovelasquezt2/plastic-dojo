extends SceneTree
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
var hz := 60
func _initialize() -> void:
	_run.call_deferred()
func _ticks(n: int) -> void:
	for _i in n:
		await physics_frame
func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	await physics_frame
	var stage: Node3D = load("res://scenes/stages/staring_forest.tscn").instantiate()
	root.add_child(stage)
	await _ticks(3)
	# rescue under beam / under branches / on deck
	for cfg in [[0.0, 4.0], [0.0, 0.5], [-0.7, 0.5], [-4.7, 5.0], [3.5, 5.0], [-4.7, 0.5], [3.5, 0.5], [-8.0, 3.0], [8.0, 6.0]]:
		for wait in [0.6, 1.5]:
			var f: ActiveRagdollFighter = FIGHTER.instantiate()
			f.position = Vector3(cfg[0], cfg[1], 0)
			root.add_child(f)
			await _ticks(roundi(wait * hz))
			var safe := f._last_safe_pos
			var on_deck := f._on_deck
			var gr := f.grounded
			var drop := Vector3(cfg[0], -6.0, 0) - f.pelvis.global_position
			for part: RigidBody3D in f.bodies.values():
				part.global_position += drop
			await _ticks(4)
			print("RESCUE spawn=", cfg, " wait=", wait, " grounded=", gr, " on_deck=", on_deck, " safe=", safe, " -> hp=", f.health, " y=%.2f" % f.pelvis.global_position.y)
			f.free()
			await physics_frame
	# Deck-standing safe pos: is last_safe recorded when on deck?
	print("[P3] done")
	quit(0)
