extends SceneTree
## Restarting Acrobatics must point the camera at a marker in the new arena,
## not at the one that is being freed with the old arena.

const SOLO := preload("res://scenes/challenges/solo_challenges.tscn")
const Game := preload("res://scripts/challenges/solo_challenges.gd")

var hz := 60
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[ACROBATICS_RESTART] FAIL %d Hz %s" % [hz, label])


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	var solo := SOLO.instantiate()
	solo.start_mode = Game.Mode.ACROBATICS
	root.add_child(solo)
	for attempt in 3:
		if attempt > 0:
			solo.start_challenge(Game.Mode.ACROBATICS)
		for i in roundi(0.5 * hz):
			await physics_frame
		var targets: Array = solo.arena.camera.objectives
		_check(targets.size() == 1, "attempt %d has one target marker" % attempt)
		var live: bool = targets.size() == 1 and is_instance_valid(targets[0])
		_check(live, "attempt %d marker is alive" % attempt)
		_check(live and solo.arena.is_ancestor_of(targets[0]), "attempt %d marker belongs to this arena" % attempt)
	print("[ACROBATICS_RESTART] %s %d Hz %d checks" % ["PASS" if failures == 0 else "FAILED", hz, checks])
	quit(1 if failures else 0)
