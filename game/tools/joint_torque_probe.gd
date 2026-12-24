extends SceneTree
## Joint drive torque census for ActiveRagdollFighter (lane body-hybrid-v1).
## Runs the 6 body_telemetry_probe scenarios and records |tau| = I_z * alpha
## of every joint drive on FighterA each physics tick, split into
## "tracking" (no hit state, not knocked down) and "hit" (hitstun/knockdown).
## Used to place per-joint torque caps above normal tracking demand so the
## caps only bind when an impact drives a large error (research B1).
##   ./play.sh --headless --fixed-fps 120 --script res://tools/joint_torque_probe.gd

const Probe := preload("res://tools/body_telemetry_probe.gd")

var _track: Array = []
var _hit: Array = []
var _harness


func _initialize() -> void:
	_run.call_deferred()


func _sample(_f60: int, _sub: int) -> void:
	var f: ActiveRagdollFighter = _harness.a
	if not is_instance_valid(f) or f._angular.size() != 11:
		return
	var hit: bool = f.knocked_down or f._hit_state >= 0 or is_instance_valid(f.held_by)
	var dest: Array = _hit if hit else _track
	for i in 11:
		var v = f._angular[i]
		if v == null:
			continue
		dest[i].append(absf(float(v)) * f._parts[i].inertia.z)


func _pct(values: Array, q: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted := values.duplicate()
	sorted.sort()
	return sorted[mini(sorted.size() - 1, int(q * sorted.size()))]


func _run() -> void:
	for i in 11:
		_track.append([])
		_hit.append([])
	_harness = Probe.Harness.new(self, Engine.physics_ticks_per_second)
	await _harness.run_all(_sample)
	print("[TORQUE] hz=%d  body: track p50/p99/max | hit p50/p99/max (N*m)" % Engine.physics_ticks_per_second)
	for i in 11:
		print("[TORQUE] %-10s %7.2f %7.2f %7.2f | %7.2f %7.2f %7.2f" % [Probe.NODE_NAMES[i],
			_pct(_track[i], .5), _pct(_track[i], .99), _pct(_track[i], 1.0),
			_pct(_hit[i], .5), _pct(_hit[i], .99), _pct(_hit[i], 1.0)])
	quit()
