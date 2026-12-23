extends "res://tools/record_gameplay_sbs.gd"
## ./play.sh --headless --fixed-fps 60 --script res://tools/mo6_wall_rebound_probe.gd -- wall_rebound


func _drive() -> void:
	if is_instance_valid(p2):
		var v := p2._velocity()
		var center := Vector3.ZERO
		for part in p2._parts:
			center += part.global_position * part.mass
		center /= p2._mass
		print("%03d slammed=%s v=(%.6f,%.6f) com=(%.6f,%.6f) roll=%.1f" % [
			tick, p2._wall_slammed, v.x, v.y, center.x, center.y, p2.bodies.Torso.rotation_degrees.z])
	super()
	if tick == 456:
		quit()
