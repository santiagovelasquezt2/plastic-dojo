extends "res://scripts/matches/glade_match.gd"
## Match-only wardrobe. The other arenas also instantiate glade_match.tscn.
const SATIN := preload("res://assets/stages/glade/satin.gdshader")
const SHADOW := preload("res://assets/stages/glade/footprint.gdshader")
const CONTACT := preload("res://scenes/characters/contact_shadow.gd")
const SKIN := "8a463f"


# Glade [07]. The two outer markers intersect the shelf fungi. Bias only
# the roster finish along the view ray, preserving the projected silhouette,
# collision plane, directional shadows and the original duel shader.
const EDGE_CLEARANCE := """
void vertex() {
	if (PROJECTION_MATRIX[3][3] == 0.0) {
		float edge = smoothstep(5.0, 5.6, abs(MODEL_MATRIX[3].x));
		float distance_to_eye = max(1.0, -MODELVIEW_MATRIX[3].z);
		vec3 eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
		VERTEX = mix(VERTEX, eye, edge * 0.72 / distance_to_eye);
	}
}
"""
var _edge_shader: Shader


func _outfit(i: int) -> Node3D:
	var rig := super(i)
	if stage.name == &"Glade" and player_count >= 3:
		if not _edge_shader:
			_edge_shader = Shader.new()
			_edge_shader.code = Rig.PLASTIC.code + EDGE_CLEARANCE
		rig.match_shader = _edge_shader
	return rig


func _update_player(i: int, dt: float) -> void:
	super(i, dt)
	# The two fitted costumes and their joint corrections belong to shot [05].
	if stage.name != &"Glade" or player_count != 2 or i in _custom_parts or not selection.is_empty():
		return
	var rig := fighters[i].get_node_or_null("FighterP%d" % (i + 1)) as Node3D
	if not rig: # Tutorial outfits already have their own materials.
		return
	var stance := _stances[i]
	var bronze := i == 0
	if dt == 0.0:
		_dress(rig, bronze)
		# Fit the opening guard to the new soles, in the visual rig only.
		for leg in stance._legs:
			var x := (-.032 if leg.lead else -.035) if bronze else (.082 if leg.lead else .188)
			var z := (.15 if bronze else .108) * (-1 if leg.lead else 1)
			var yaw := (70 if leg.lead else 47) if bronze else (84 if leg.lead else 57)
			leg.toe = Basis(Vector3.BACK, atan(stance._slope)) * Basis(Vector3.UP, deg_to_rad(yaw))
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
	hips.position.y += (-.159 if bronze else .047) * guard
	if bronze:
		head.global_position.y += .16 * guard
	for leg in stance._legs:
		stance._plant(leg)
		# Turn the knee around the hip-to-ankle axis without moving
		# either endpoint or twisting the planted slipper.
		var angle := (30 if leg.lead else -65) if bronze else (-22 if leg.lead else 0)
		var axis := leg.thigh.global_position.direction_to(leg.foot.global_position)
		var toe := leg.foot.global_basis
		leg.thigh.global_rotate(axis, deg_to_rad(angle) * guard)
		leg.foot.global_basis = toe
	if bronze:
		_guard_arm(torso, "L", Vector3(-.049, -.034, .177), Vector3(.173, .009, .067), guard)
		_guard_arm(torso, "R", Vector3(.057, -.046, .167), Vector3(-.19, .028, .064), guard)
	else:
		head.global_basis = head.global_basis.slerp(Basis(Vector3.BACK, .144) * Basis(Vector3.UP, 1.13), guard)
		_guard_arm(torso, "R", Vector3(.063, .109, .154), Vector3(.185, -.026, -.067), guard)
		_guard_arm(torso, "L", Vector3(.143, .068, .115), Vector3(.099, -.032, -.147), guard)
	var above: Vector3 = fighters[i].bodies.Head.global_position
	above.x = lerpf(above.x, hips.global_position.x, .48 * guard)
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
	var cloth := "23232b" if bronze else "ffe3ee"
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
			part.scale = Vector3(.9, .68, .94) if bronze else Vector3(.87, .66, .96)
			part.position.y = -.019 if bronze else .095
			var face := mat.duplicate() as ShaderMaterial
			face.set_shader_parameter("match_fill", .88 if bronze else .87)
			face.set_shader_parameter("pigment", Color("ffbdbf") if bronze else Color("ffadbe"))
			part.material_override = face
		elif key in ["ConicalHat", "BrimBinding", "Lip"]:
			part.rotation = Vector3(.051, 0, .172)
			part.position = Vector3(.024, .08, .024)
			_surface(part, "e99976" if key == "ConicalHat" else "6b3026")
		elif key == "SplitCollar":
			# Replace the jacket shell with a bare, tapered toy torso.
			part.mesh = _profile([Vector2(.113, -.02), Vector2(.128, .11),
				Vector2(.156, .205), Vector2(.182, .25), Vector2(.093, .337)])
			part.scale.z = .76
			_surface(part, SKIN)
		elif key == "Vest":
			part.mesh = _profile([Vector2(.128, .024), Vector2(.169, .042),
					Vector2(.148, .091), Vector2(.146, .154), Vector2(.19, .245),
					Vector2(.175, .271), Vector2(.124, .313), Vector2(.087, .346)])
			_surface(part, "a8603c")
			part.material_override.set_shader_parameter("lapels", true)
			part.scale = Vector3(.98, .99, .77)
		elif key in ["Belt", "WaistRoll", "Waistband"]:
			_surface(part, "745156" if bronze else "733730")
		elif key in ["Seat", "Yoke", "WaistBall"] or key.begins_with("HipBall"):
			part.scale *= Vector3(.92, .96, .88)
			_surface(part, cloth, true)
		elif key in ["Ear", "Concha", "NeckStem", "NeckBall"] or key.begins_with("ShoulderBall"):
			_surface(part, SKIN)
		else:
			# Retire the old collar, mask, bangs, toe moulds and exposed
			# sockets. All replacement pieces use the same joint pivots.
			part.hide()

	var hips := rig.get_node("Pelvis") as Node3D
	if not bronze:
		_oval(hips, Vector3(0, .066, 0), Vector3(.173, .047, .136), "fae3e4")
		_oval(hips, Vector3(0, .136, 0), Vector3(.166, .018, .131), "58302a")
		_oval(hips, Vector3(-.089, .135, -.103), Vector3(.072, .169, .028), "ad633d")
	for side in ["L", "R"]:
		var thigh := hips.get_node("Thigh" + side) as Node3D
		var shin := thigh.get_node("Shin" + side) as Node3D
		var foot := shin.get_node("Foot" + side) as Node3D
		var upper := hips.get_node("Torso/UpperArm" + side) as Node3D
		var lower := upper.get_node("LowerArm" + side) as Node3D
		var hand := lower.get_node("Hand" + side) as Node3D
		_segment(upper, lower, .058, .043, SKIN if bronze else "985435")
		var paint := "efb292" if bronze else "201920"
		if side == "L":
			paint = "a46148" if bronze else "a16439"
		_segment(lower, hand, .052, .035, paint)
		if not bronze:
			_oval(upper, Vector3.ZERO, Vector3(.068, .074, .066), "985031")
		_glove(hand, bronze)
		# The outer seam bows out above the bent knee and gathers at the cuff.
		var width := .106 if bronze else .079
		var silk := "cf9dad" if not bronze and side == "L" else cloth
		_segment(thigh, shin, width, width * .96, silk, true)
		var cuff := silk if bronze else ("c997a6" if side == "L" else "e0b5bc")
		_segment(shin, foot, width, .087 if bronze else .057, cuff, true)
		if bronze:
			_oval(thigh, Vector3(-.094 if side == "L" else .094, -.052, .026),
					Vector3(.015, .055, .012), "aa8784")
		_slipper(foot, bronze)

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
		_oval(head, Vector3(0, .165, .05), Vector3(.105, .07, .083), "b06a60")
		_oval(head, Vector3(0, .176, .138), Vector3(.019, .018, .021), "924946")
		_oval(head, Vector3(-.102, .202, .05), Vector3(.044, .068, .078), "49171b")
		# Painted eye and the short lock at each temple remain visible
		# at the shallow angle below the cone.
		for side in [-1, 1]:
			_oval(head, Vector3(side * .057, .195, .12), Vector3(.017, .023, .011), "321820")
			_oval(head, Vector3(side * .124, .279, .063), Vector3(.037, .073, .03), "58201b")
		for i in 4:
			var lock := _oval(head, Vector3((i - 1.5) * .072, .077, -.151),
					Vector3(.078, .157, .073), "813528" if i % 2 else "63241c")
			lock.rotation.x = .47 + .12 * i


func _glove(wrist: Node3D, bronze: bool) -> void:
	var hand := Node3D.new()
	wrist.add_child(hand)
	hand.rotation = Vector3(-.22, .39, -.27) if bronze else Vector3(.26, .18, -.34)
	var skin := "814234" if bronze else "17131e"
	var knuckle := "efbc94" if bronze else "322637"
	_oval(hand, Vector3.ZERO, Vector3(.048, .031, .046), "713f34" if bronze else "ad724d")
	_oval(hand, Vector3(0, -.056, .007), Vector3(.066, .054, .047), skin)
	for j in 4:
		var x := (j - 1.5) * .032
		var finger := _oval(hand, Vector3(x, -.066 + .006 * j, .041),
				Vector3(.015, .044 - .002 * j, .023), knuckle)
		finger.rotation.z = -.32
		_oval(hand, Vector3(x - .007, -.089 + .005 * j, .025), Vector3(.016, .019, .024), skin)
	var thumb := _oval(hand, Vector3(-.049, -.034, .038), Vector3(.023, .047, .021), knuckle)
	thumb.rotation.z = .95


func _slipper(foot: Node3D, bronze: bool) -> void:
	# The heel nestles into the sock. The vamp narrows into a turned-up toe.
	_oval(foot, Vector3(0, -.051, 0), Vector3(.056, .078, .063), "8d5f68" if bronze else "835959")
	var shoe := _oval(foot, Vector3(0, -.123, .036), Vector3(.061, .052, .151),
			"542b45" if bronze else "49444c")
	shoe.rotation.x = .17
	_oval(foot, Vector3(0, -.164, .045), Vector3(.066, .024, .149), "1e1721")
	_oval(foot, Vector3(0, -.122, .143), Vector3(.055, .024, .055), "bc8298" if bronze else "49444c")
	_oval(foot, Vector3(0, -.089, .058), Vector3(.057, .018, .03), "b87a91" if bronze else "af9490")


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
	if satin:
		# Pinched diagonal folds vary in depth and spacing around the leg.
		var rings := [Vector2(.001, -length - bottom * .83), Vector2(bottom * .78, -length - bottom * .55)]
		for i in 23:
			var t := i / 22.0
			var radius := lerpf(bottom, top, t) * (1.0 + .14 * sin(t*PI))
			rings.append(Vector2(radius, -length * (1.0 - t)))
		rings.append_array([Vector2(top * .73, top * .55), Vector2(.001, top * .81)])
		part.mesh = _profile(rings, false, true)
	else:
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
	var profile := [Vector2(.0, .124), Vector2(.536, .074), Vector2(.555, .092),
		Vector2(.545, .121), Vector2(.38, .177), Vector2(.265, .222),
		Vector2(.218, .277), Vector2(.218, .297), Vector2(.198, .303),
		Vector2(.137, .444), Vector2(.092, .463), Vector2(.067, .47),
		Vector2(.099, .55), Vector2(.0, .55)]
	var hat := MeshInstance3D.new()
	hat.name = "BellHat"
	hat.mesh = _profile(profile, true)
	hat.position.y = -.018
	hat.rotation = Vector3(-.082, 0, .015)
	hat.position.z = -.034
	head.add_child(hat)
	_surface(hat, "603723")
	hat.material_override.set_shader_parameter("bronze", true)


func _profile(profile: Array, metal := false, drape := false) -> ArrayMesh:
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
				var edge: Vector2 = profile[j + 1] - profile[j]
				if not metal and ring > 0 and ring < profile.size() - 1:
					edge = (profile[ring + 1] - p).normalized() + (p - profile[ring - 1]).normalized()
				var theta := (k + offset.x) * TAU / sides
				var radial := Vector3(cos(theta), 0, sin(theta))
				var normal := (radial * edge.y - Vector3.UP * edge.x).normalized()
				if drape:
					var wave := p.y * 48.0 + 1.8 * sin(2 * theta + 17 * p.y) + .9 * cos(theta + 29 * p.y)
					var amplitude := smoothstep(.02, .085, p.x)
					p.x += amplitude * (.005 * cos(wave) + .003 * sin(3 * theta + 31 * p.y))
					normal = (normal + Vector3.UP*.27 * sin(wave) * amplitude).normalized()
				surface.set_normal(normal)
				surface.set_color(Color("542832") if seam else Color.WHITE)
				surface.add_vertex(radial * p.x + Vector3.UP * p.y)
	surface.index()
	return surface.commit()
