extends Node3D
## Target faces and curved break pieces from T 38, 10422 and M 316–318.
## Collision runs in the same XY plane as the fighter's swept strikes.

const Debris = preload("res://scripts/props/prop_debris.gd")

var discs: Array[Node3D] = []
var radius := 0.6
var hit_radius := 0.0
var hit_center := Vector3.ZERO
var fragment_spread := 5.4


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


# A heavy punch supplies its facing as a scalar drive; a dash supplies the
# full recoil vector.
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
	var recoil := Vector3.UP * 3
	if impact is Vector3:
		recoil = impact
	elif impact != 0:
		recoil = Vector3(5.6 * float(impact), 8.5, 0)
	hit_center = closest.global_position
	hit_radius = closest.get_meta(&"radius")
	var left := int(closest.get_meta(&"hits")) - 1
	if left > 0:
		closest.set_meta(&"hits", left)
		closest.position += recoil * .012
		closest.rotation.z -= .17
		closest.scale.x = .82
		var wobble := closest.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		wobble.set_parallel().tween_property(closest, "scale:x", 1.0, .085)
		wobble.tween_property(closest, "rotation:z", 0.0, .22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		return true
	discs.erase(closest)
	_break(closest, recoil)
	return true


# Voronoi cells around five off-axis splits. Clip each paint ring against
# the same cell so it stays registered to the solid wood as it tumbles.
const SPLITS := [Vector2(-.55, .38), Vector2(.17, .64), Vector2(.64, -.06),
		Vector2(.02, -.17), Vector2(-.5, -.55)]


func _cell(site: Vector2, size: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 32:
		points.append(Vector2.from_angle(i * TAU / 32) * size)
	for other: Vector2 in SPLITS:
		if site == other or points.is_empty():
			continue
		var normal := other - site
		var midpoint := (other + site) * .5
		var clipped := PackedVector2Array()
		var a := points[-1]
		for b in points:
			var da := normal.dot(a - midpoint)
			var db := normal.dot(b - midpoint)
			if (da < 0) != (db < 0):
				clipped.append(a.lerp(b, da / (da - db)))
			if db < 0:
				clipped.append(b)
			a = b
		points = clipped
	return points


func _break(disc: Node3D, recoil: Vector3) -> void:
	var size := float(disc.get_meta(&"radius"))
	for i in SPLITS.size():
		var site: Vector2 = SPLITS[i]
		var body := Debris.Fragment.new(Debris.WOOD_BOUNCE, Debris.WOOD_FRICTION, 7.0)
		body.mass = .09
		body.continuous_cd = true
		body.collision_layer = 0
		body.collision_mask = 1
		body.linear_damp = .05
		body.angular_damp = .25
		var shard := MeshInstance3D.new()
		var mesh := ImmediateMesh.new()
		shard.mesh = mesh
		body.add_child(shard)
		var hull := PackedVector3Array()
		for ring: MeshInstance3D in disc.get_children():
			var poly := _cell(site, ring.mesh.top_radius / size)
			if poly.size() < 3:
				continue
			var front := PackedVector3Array()
			for point in poly:
				var offset := (point - site) * size
				front.append(Vector3(offset.x, offset.y, ring.position.z + ring.mesh.height * .5))
			mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, ring.mesh.material)
			var depth := Vector3.FORWARD * size * .48
			if ring.get_index() == 0:
				for k in front.size():
					var a := front[k - 1]
					var b := front[k]
					hull.append(a)
					hull.append(a + depth)
					mesh.surface_set_normal((b - a).cross(Vector3.BACK).normalized())
					for point in [a, b, a + depth, b, b + depth, a + depth]:
						mesh.surface_add_vertex(point)
				mesh.surface_set_normal(Vector3.FORWARD)
				for k in range(2, front.size()):
					for point in [front[0], front[k - 1], front[k]]:
						mesh.surface_add_vertex(point + depth)
			mesh.surface_set_normal(Vector3.BACK)
			for k in range(2, front.size()):
				for point in [front[0], front[k], front[k - 1]]:
					mesh.surface_add_vertex(point)
			mesh.surface_end()
		var collider := CollisionShape3D.new()
		var shape := ConvexPolygonShape3D.new()
		shape.points = hull
		collider.shape = shape
		body.add_child(collider)
		add_child(body)
		body.global_position = disc.global_position + Vector3(site.x, site.y, 0) * size
		body.linear_velocity = recoil + Vector3(site.x, site.y, .08 * (i - 2)) * fragment_spread
		body.angular_velocity = Vector3(6 - i * 3.5, i * 4.5 - 7, 11 if i % 2 else -13)
		var lifetime := body.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		lifetime.tween_interval(1.55)
		lifetime.tween_property(shard, "scale", Vector3.ZERO, .20)
		lifetime.tween_callback(body.queue_free)
	disc.queue_free()
