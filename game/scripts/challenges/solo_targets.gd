extends Node3D
## Target faces and curved break pieces from T 38, 10422 and M 316–318.
## Collision runs in the same XY plane as the fighter's swept strikes.

var discs: Array[Node3D] = []
var radius := 0.6
var hit_radius := 0.0


static func prop(kind: String) -> Node3D:
	var path := "res://assets/props/%s.glb" % kind
	if ResourceLoader.exists(path):
		return load(path).instantiate()
	# Standalone worktrees can run the same mechanics before the props merge.
	var model := Node3D.new()
	if kind == "staff":
		_rod(model, 2.72, 0.04, Color("ab1236"))
		for side in [-1, 1]:
			_rod(model, 0.35, 0.043, Color("dbd7c2")).position.x = side * 1.18
	else:
		for angle in [0.0, PI / 2]:
			var blade := _rod(model, 0.31, 0.055, Color("c7d4e1"))
			blade.rotation.z += angle
			blade.mesh.top_radius = 0
			blade.mesh.bottom_radius = 0.08
	return model


static func _rod(parent: Node3D, length: float, thickness: float, color: Color) -> MeshInstance3D:
	var cylinder := CylinderMesh.new()
	cylinder.height = length
	cylinder.top_radius = thickness
	cylinder.bottom_radius = thickness
	var finish := StandardMaterial3D.new()
	finish.albedo_color = color
	finish.roughness = 0.32
	finish.emission_enabled = true
	finish.emission = color
	finish.emission_energy_multiplier = 0.45
	cylinder.material = finish
	var piece := MeshInstance3D.new()
	piece.mesh = cylinder
	piece.rotation.z = PI / 2
	parent.add_child(piece)
	return piece


func place(at: Vector3, ink := Color("8a4326"), hits := 1) -> void:
	var disc := Node3D.new()
	add_child(disc)
	disc.global_position = at
	discs.append(disc)
	disc.set_meta(&"radius", radius)
	disc.set_meta(&"hits", hits)
	var rings := [Color("64372a"), ink, Color("ffe1a1"), ink, Color("ffe1a1"), ink, Color("ffe1a1")]
	for i in rings.size():
		var ring := _rod(disc, radius * (0.48 if i == 0 else 0.035), radius * (1 - i * 0.15), rings[i])
		ring.rotation = Vector3(PI / 2, 0, 0)
		ring.position.z = radius * (0.23 + i * 0.022) if i else 0.0


# The projectile may be born touching a disc. Consume it on the same
# signal so one throw cannot keep drawing or break a second target.
func strike_ball(kind: StringName, point: Vector3, source: Object, player: ActiveRagdollFighter) -> void:
	if kind == &"lightning_ball" and not source.spent and strike(point, point, .2):
		source.spent = true
		player.combat_cue.emit(&"lightning_explosion", point)


# A heavy punch supplies its facing. A dash supplies the full recoil vector.
func strike(start: Vector3, end: Vector3, reach: float, impact: Variant = 0.0) -> bool:
	var closest: Node3D
	var distance := INF
	for disc in discs:
		var delta := disc.global_position - start
		var point := Geometry3D.get_closest_point_to_segment(disc.global_position, start, end)
		var contact := point.distance_to(disc.global_position) <= float(disc.get_meta(&"radius")) + reach
		if contact and delta.length_squared() < distance:
			distance = delta.length_squared()
			closest = disc
	if closest == null:
		return false
	var drive := 0.0
	var recoil := Vector3.UP * 3
	if impact is Vector3:
		recoil = impact
	elif impact != 0:
		drive = impact
		recoil = Vector3(5.6 * drive, 8.5, 0)
	hit_radius = closest.get_meta(&"radius")
	var left := int(closest.get_meta(&"hits")) - 1
	if left > 0:
		closest.set_meta(&"hits", left)
		closest.position += recoil * .012
		closest.rotation.z -= .17
		closest.scale.x = .82
		create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).tween_property(closest, "scale:x", 1.0, .085)
		return true
	discs.erase(closest)
	_break(closest, drive, recoil)
	return true


func _break(disc: Node3D, drive: float, recoil: Vector3) -> void:
	# Split the concentric face into sectors. Fragments are visual only.
	for i in 5:
		var shard := MeshInstance3D.new()
		var mesh := ImmediateMesh.new()
		shard.mesh = mesh
		add_child(shard)
		shard.position = disc.position
		var angle := i * TAU / 5
		var outward := Vector3.RIGHT.rotated(Vector3.BACK, angle)
		for ring: MeshInstance3D in disc.get_children():
			var r: float = ring.mesh.top_radius
			var front: float = ring.position.z + ring.mesh.height * 0.5
			mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, ring.mesh.material)
			for j in 6:
				var a := outward.rotated(Vector3.BACK, (j - 3) * TAU / 30) * r
				var b := a.rotated(Vector3.BACK, TAU / 30)
				for vertex: Vector3 in [Vector3.ZERO, b, a]:
					mesh.surface_set_normal(Vector3.BACK)
					mesh.surface_add_vertex(vertex + Vector3.BACK * front)
			mesh.surface_end()
		var velocity := recoil + outward * (2.3 if drive != 0 else 4.0)
		var origin := shard.position
		var fall := 14.0 if drive != 0 else 10.0
		var tween := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		tween.tween_method(func(t: float) -> void:
			shard.position = origin + velocity * t + Vector3.DOWN * fall * t * t
			shard.rotation = Vector3(3, 4, 7 + drive * i * 4) * t
			shard.scale = Vector3.ONE * minf(1, (1 - t) * 5), 0.0, 0.97, 0.97)
		tween.tween_callback(shard.queue_free)
	disc.queue_free()
