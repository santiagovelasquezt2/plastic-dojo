extends "res://scripts/matches/glade_match.gd"
## Match-only wardrobe. The other arenas also instantiate glade_match.tscn.
const SATIN := preload("res://assets/stages/glade/satin.gdshader")
const SHADOW := preload("res://assets/stages/glade/footprint.gdshader")
const CONTACT := preload("res://scenes/characters/contact_shadow.gd")
const SKIN := "a35b47"


func _update_player(i: int, dt: float) -> void:
	super(i, dt)
	if stage.name != &"Glade":
		return
	var rig := fighters[i].get_node("FighterP%d" % (i + 1)) as Node3D
	var stance := _stances[i]
	var bronze := i == 0
	if dt == 0.0:
		_dress(rig, bronze)
		# Fit the opening guard to the new soles, in the visual rig only.
		for leg in stance._legs:
			var x := (-.032 if leg.lead else .006) if bronze else (.068 if leg.lead else .208)
			var z := (.09 if bronze else .086) * (-1 if leg.lead else 1)
			var yaw := (57 if leg.lead else 24) if bronze else (77 if leg.lead else 51)
			leg.toe = Basis(Vector3.UP, deg_to_rad(yaw))
			leg.ankle = Vector3(x, x * stance._slope, z) - leg.toe * CONTACT.SOLE
	var guard := stance._weight
	if bronze:
		# Lower the bell and jaw together while crouched. Return the head
		# pieces to their bind height when the ready stance releases.
		var fit := rig.get_node("Pelvis/Torso/Head/BellFit") as Node3D
		fit.position.y = -.139 * guard
	if guard <= 0.0:
		return
	var hips := rig.get_node("Pelvis") as Node3D
	var torso := hips.get_node("Torso") as Node3D
	var head := torso.get_node("Head") as Node3D
	if bronze:
		# Keep the chin seated in the collar as the shoulders settle.
		hips.position.y -= .159 * guard
		head.global_position.y += .16 * guard
		for leg in stance._legs:
			stance._plant(leg)
			# Open the knees about the hip-to-ankle axis. Both endpoints and
			# the planted slipper's orientation stay fixed.
			var axis := leg.thigh.global_position.direction_to(leg.foot.global_position)
			var toe := leg.foot.global_basis
			leg.thigh.global_rotate(axis, deg_to_rad(92 if leg.lead else -66) * guard)
			leg.foot.global_basis = toe
		_guard_arm(torso, "L", Vector3(-.19, -.032, -.034), Vector3(.111, .029, .126), guard)
		_guard_arm(torso, "R", Vector3(-.066, -.063, .165), Vector3(-.032, .079, .17), guard)
	else:
		hips.position.y += .037 * guard
		for leg in stance._legs:
			stance._plant(leg)
		head.global_basis = head.global_basis.slerp(Basis(Vector3.UP, .885), guard)
		_guard_arm(torso, "R", Vector3(.09, .117, .143), Vector3(.166, -.046, -.082), guard)
		_guard_arm(torso, "L", Vector3(.16, .053, .105), Vector3(.084, -.05, .16), guard)
	var above: Vector3 = fighters[i].bodies.Head.global_position
	above.y += .55 + guard * (-.111 if bronze else .214)
	hud.set_marker(i + 1, camera.unproject_position(above))


func _guard_arm(torso: Node3D, side: String, reach: Vector3, curl: Vector3, weight: float) -> void:
	var upper := torso.get_node("UpperArm" + side) as Node3D
	var lower := upper.get_node("LowerArm" + side) as Node3D
	var hand := lower.get_node("Hand" + side) as Node3D
	var shoulder := Basis(Quaternion(lower.position.normalized(), reach.normalized()))
	var elbow := Basis(Quaternion(hand.position.normalized(), curl.normalized()))
	upper.global_basis = upper.global_basis.slerp(shoulder, weight)
	lower.global_basis = lower.global_basis.slerp(elbow, weight)


func _dress(rig: Node3D, bronze: bool) -> void:
	var cloth := "1c1928" if bronze else "ffe6f2"
	for part: MeshInstance3D in rig.find_children("*", "MeshInstance3D", true, false):
		var mat := part.material_override as ShaderMaterial
		var key := String(part.name).get_slice("_", 0)
		if key.begins_with("ContactShadow"):
			var cast: Vector2 = mat.get_shader_parameter("cast_direction")
			mat.shader = SHADOW
			mat.set_shader_parameter("cast_direction", cast)
			part.mesh.size = Vector2(1.24, 1.58)
		elif key == "PaintedFace":
			# Preserve the roster's painted features beneath the brim.
			part.scale.y = .68 if bronze else .79
			part.position.y = -.019 if bronze else .073
			var face := mat.duplicate() as ShaderMaterial
			face.set_shader_parameter("match_fill", .88 if bronze else 1.24)
			face.set_shader_parameter("pigment", Color("ffbdbf") if bronze else Color(1.08, 1.24, 1.69))
			part.material_override = face
		elif key in ["ConicalHat", "BrimBinding", "Lip"]:
			part.rotation = Vector3(.072, 0, .262)
			part.position = Vector3(.049, .08, .001)
			_surface(part, "cf8168" if key == "ConicalHat" else "6b3026")
		elif key == "SplitCollar":
			# Replace the jacket shell with a bare, tapered toy torso.
			part.mesh = _profile([Vector2(.113, -.02), Vector2(.128, .11),
				Vector2(.168, .205), Vector2(.172, .25), Vector2(.093, .337)])
			part.scale.z = .76
			_surface(part, SKIN)
		elif key == "Vest":
			_surface(part, "c68144")
			part.material_override.set_shader_parameter("lapels", true)
			part.scale = Vector3(1.06, 1.0, 1.25)
		elif key in ["Belt", "WaistRoll", "Waistband"]:
			_surface(part, "d7c4c2" if bronze else "78402f")
		elif key in ["Seat", "Yoke", "WaistBall"] or key.begins_with("HipBall"):
			_surface(part, cloth, true)
		elif key in ["Palm", "Knuckle", "GripShadow"] or key.begins_with("WristBall"):
			_surface(part, "d29971" if bronze else "16121e")
			part.scale = Vector3(.84, .68, .85)
		elif key in ["Ear", "Concha", "NeckStem", "NeckBall"] or key.begins_with("ShoulderBall"):
			_surface(part, SKIN)
		else:
			# Retire the old collar, mask, bangs, toe moulds and exposed
			# sockets. All replacement pieces use the same joint pivots.
			part.hide()

	var hips := rig.get_node("Pelvis") as Node3D
	if not bronze:
		_oval(hips, Vector3(0, .008, 0), Vector3(.189, .034, .148), "ffe7f2")
		_oval(hips, Vector3(0, .074, 0), Vector3(.183, .022, .14), "58302a")
		_oval(hips, Vector3(-.089, .11, -.103), Vector3(.077, .19, .031), "bc7748")
	for side in ["L", "R"]:
		var thigh := hips.get_node("Thigh" + side) as Node3D
		var shin := thigh.get_node("Shin" + side) as Node3D
		var foot := shin.get_node("Foot" + side) as Node3D
		var upper := hips.get_node("Torso/UpperArm" + side) as Node3D
		var lower := upper.get_node("LowerArm" + side) as Node3D
		var hand := lower.get_node("Hand" + side) as Node3D
		_segment(upper, lower, .066, .054, SKIN if bronze else "8f5034")
		var skin := "ffd5b7" if side == "L" else "b4795c"
		_segment(lower, hand, .057, .045, skin if bronze else "191420")
		if bronze:
			_oval(hand, Vector3(0, -.015, 0), Vector3(.062, .051, .063), "804434")
			for j in 4:
				var finger := _oval(hand, Vector3((j - 1.5) * .031, -.082, .074),
						Vector3(.014, .046, .018), "fad0ab")
				finger.rotation.z = -.18
		else:
			_oval(upper, Vector3.ZERO, Vector3(.076, .086, .08), "211928")
			_oval(lower, Vector3(0, -.023, 0), Vector3(.066, .063, .062), "241c2b")
		# Overlapping rounded caps keep the knee covered through flexion.
		var width := .129 if bronze else .099
		_segment(thigh, shin, width, width, cloth, true)
		_segment(shin, foot, width, .111 if bronze else .069, cloth, true)
		if bronze:
			_oval(thigh, Vector3(-.128 if side == "L" else .128, -.067, .026),
					Vector3(.028, .091, .019), "e9dcd6")
			_oval(foot, Vector3(0, -.113, .163), Vector3(.071, .021, .038), "f4d9cf")
		var trim := "cfb4bb" if bronze else "98695e"
		_oval(foot, Vector3(0, -.032, .002), Vector3(.077, .084, .076), trim)
		_oval(foot, Vector3(0, -.108, .043), Vector3(.094, .075, .156),
				"a45c7c" if bronze else "393744")
		_oval(foot, Vector3(0, -.149, .043), Vector3(.097, .039, .161), "271f29")

	var head := hips.get_node("Torso/Head") as Node3D
	if bronze:
		var fit := Node3D.new()
		fit.name = "BellFit"
		head.add_child(fit)
		for piece in head.get_children():
			if piece is MeshInstance3D and piece.visible:
				piece.reparent(fit, false)
		_oval(fit, Vector3(0, .045, 0), Vector3(.086, .116, .082), SKIN)
		_bell(fit)
	else:
		_oval(head, Vector3(-.118, .202, .064), Vector3(.051, .107, .105), "49171b")
		# Painted eye and the short lock at each temple remain visible
		# at the shallow angle below the cone.
		for side in [-1, 1]:
			_oval(head, Vector3(side * .063, .206, .134), Vector3(.017, .023, .011), "321820")
			_oval(head, Vector3(side * .124, .279, .063), Vector3(.037, .073, .03), "58201b")
		for i in 4:
			var lock := _oval(head, Vector3((i - 1.5) * .072, .077, -.151),
					Vector3(.07, .193, .067), "813528" if i % 2 else "63241c")
			lock.rotation.x = .47 + .12 * i


func _oval(parent: Node3D, center: Vector3, radii: Vector3, paint: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1
	sphere.height = 2
	sphere.radial_segments = 20
	sphere.rings = 12
	part.mesh = sphere
	part.scale = radii
	part.position = center
	parent.add_child(part)
	_surface(part, paint)
	return part


func _segment(joint: Node3D, tip: Node3D, top: float, bottom: float, paint: String, satin := false) -> void:
	var length := tip.position.length()
	var part := MeshInstance3D.new()
	part.mesh = _profile([Vector2(.001, -length - bottom * .85),
			Vector2(bottom * .77, -length - bottom * .57), Vector2(bottom, -length),
			Vector2(bottom * 1.06, -length * .72), Vector2(top * 1.04, -length * .32),
			Vector2(top, 0), Vector2(top * .72, top * .58), Vector2(.001, top * .8)])
	part.basis = Basis(Quaternion(Vector3.DOWN, tip.position.normalized()))
	joint.add_child(part)
	_surface(part, paint, satin)


func _surface(part: MeshInstance3D, pigment: String, folds := false) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = SATIN
	mat.set_shader_parameter("pigment", Color(pigment))
	mat.set_shader_parameter("folds", folds)
	mat.set_shader_parameter("match_fill", fighter_fill)
	mat.set_shader_parameter("sun_direction", _sun.global_basis.z.normalized())
	part.material_override = mat


func _bell(head: Node3D) -> void:
	# Radius and height from the neck pivot. Roll the brim back underneath,
	# then step the crown inwards at the dark seam and the flared finial.
	var profile := [Vector2(.0,.124), Vector2(.535,.12), Vector2(.55,.138),
		Vector2(.536,.163), Vector2(.382,.18), Vector2(.275,.237),
		Vector2(.218,.277), Vector2(.218,.297), Vector2(.198,.303),
		Vector2(.159,.427), Vector2(.105,.448), Vector2(.075,.45),
		Vector2(.105,.534), Vector2(.0,.534)]
	var hat := MeshInstance3D.new()
	hat.name = "BellHat"
	hat.mesh = _profile(profile, true)
	hat.position.y = -.035
	hat.rotation = Vector3(-.061, 0, -.022)
	hat.position.z = -.034
	head.add_child(hat)
	_surface(hat, "6a422b")
	hat.material_override.set_shader_parameter("bronze", true)


func _profile(profile: Array, metal := false) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 48 if metal else 20
	for j in profile.size() - 1:
		var seam := metal and j in [0, 1, 6, 10, 11, 12]
		for k in sides:
			for offset: Vector2i in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.ONE,
					Vector2i.ZERO, Vector2i.ONE, Vector2i.DOWN]:
				var ring := j + offset.y
				var p: Vector2 = profile[ring]
				var edge: Vector2 = profile[j+1] - profile[j]
				if not metal and ring > 0 and ring < profile.size() - 1:
					edge = (profile[ring+1] - p).normalized() + (p - profile[ring-1]).normalized()
				var theta := (k + offset.x) * TAU / sides
				var radial := Vector3(cos(theta), 0, sin(theta))
				surface.set_normal((radial * edge.y - Vector3.UP * edge.x).normalized())
				surface.set_color(Color("542832") if seam else Color.WHITE)
				surface.add_vertex(radial * p.x + Vector3.UP * p.y)
	surface.index()
	return surface.commit()
