extends "res://scripts/matches/glade_match.gd"
## Match-only wardrobe. The other arenas also instantiate glade_match.tscn.
const SATIN := preload("res://assets/stages/glade/satin.gdshader")
const SHADOW := preload("res://assets/stages/glade/footprint.gdshader")
const CONTACT := preload("res://scenes/characters/contact_shadow.gd")
const SKIN := "844638"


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
	if stage.name != &"Glade" or player_count != 2 or i in _custom_parts:
		return
	var rig := fighters[i].get_node("FighterP%d" % (i + 1)) as Node3D
	var stance := _stances[i]
	var bronze := i == 0
	if dt == 0.0:
		_dress(rig, bronze)
		# Fit the opening guard to the new soles, in the visual rig only.
		for leg in stance._legs:
			var x := (.128 if leg.lead else -.026) if bronze else (.057 if leg.lead else .159)
			var z := (.137 if bronze else .105) * (-1 if leg.lead else 1)
			var yaw := (78 if leg.lead else 55) if bronze else (84 if leg.lead else 57)
			leg.toe = Basis(Vector3.BACK, atan(stance._slope)) * Basis(Vector3.UP, deg_to_rad(yaw))
			leg.ankle = Vector3(x, x * stance._slope, z) - leg.toe * CONTACT.SOLE
	var guard := stance._weight
	if bronze:
		# Lower the bell and jaw together while crouched. Return the head
		# pieces to their bind height when the ready stance releases.
		var fit := rig.get_node("Pelvis/Torso/Head/BellFit") as Node3D
		fit.position.y = -.139 * guard
		# Turn the face under the bell towards the open shoulder. The neck
		# stays aimed at the opponent as the body settles into guard.
		fit.rotation.y = 2.12 * guard
	if guard <= 0.0:
		_drape(stance)
		return
	var hips := rig.get_node("Pelvis") as Node3D
	var torso := hips.get_node("Torso") as Node3D
	var head := torso.get_node("Head") as Node3D
	hips.position.y += (-.182 if bronze else .053) * guard
	if bronze:
		# The shoulders follow the turn into the leading knee.
		torso.global_basis = torso.global_basis.slerp(Basis(Vector3.UP, -1.16), guard)
		head.global_position.y += .181 * guard
	for leg in stance._legs:
		stance._plant(leg)
		# Swing the pole around the planted ankle. Both knees project to
		# screen right in the crouch, with the rear knee behind the front.
		var angle := (-158 if leg.lead else -156) if bronze else (-22 if leg.lead else 1)
		var axis := leg.thigh.global_position.direction_to(leg.foot.global_position)
		var toe := leg.foot.global_basis
		leg.thigh.global_rotate(axis, deg_to_rad(angle) * guard)
		leg.foot.global_basis = toe
	_drape(stance)
	if bronze:
		# The back arm wraps around the ribs towards camera. The open
		# shoulder leads the other forearm out to the right of the brim.
		_guard_arm(torso, "R", Vector3(-.054, -.029, .181), Vector3(-.088, .02, .171), 1.54, guard)
		_guard_arm(torso, "L", Vector3(-.141, -.02, .108), Vector3(.182, .024, .068), 1.49, guard)
	else:
		head.global_basis = head.global_basis.slerp(Basis(Vector3.BACK, .134) * Basis(Vector3.UP, 1.048), guard)
		_guard_arm(torso, "R", Vector3(.117, .096, .109), Vector3(.116, -.036, -.149), 1.48, guard)
		_guard_arm(torso, "L", Vector3(.162, .063, .078), Vector3(.077, .038, .167), -1.21, guard)
	var above: Vector3 = fighters[i].bodies.Head.global_position
	above.x = lerpf(above.x, hips.global_position.x, .87 * guard)
	above.y += .55 + guard * (-.111 if bronze else .214)
	hud.set_marker(i + 1, camera.unproject_position(above))


func _guard_arm(torso: Node3D, side: String, reach: Vector3, curl: Vector3, roll: float, weight: float) -> void:
	var upper := torso.get_node("UpperArm" + side) as Node3D
	var lower := upper.get_node("LowerArm" + side) as Node3D
	var hand := lower.get_node("Hand" + side) as Node3D
	var shoulder := Basis(Quaternion(lower.position.normalized(), reach.normalized()))
	var elbow := Basis(Quaternion(hand.position.normalized(), curl.normalized()))
	upper.global_basis = upper.global_basis.slerp(shoulder, weight)
	lower.global_basis = lower.global_basis.slerp(elbow, weight)
	# Turn the rows of knuckles toward the camera over the curled wrists.
	# The wrists have no physics driver. Blend from their local rest pose
	# each frame so they follow the forearms again when play begins.
	var turn := Basis(Vector3.BACK, roll)
	if side == "R":
		turn *= Basis(Vector3.UP, -1.09)
	var wrist := lower.global_basis.inverse() * turn
	hand.basis = Basis.IDENTITY.slerp(wrist, smoothstep(.15, 1.0, weight))


func _dress(rig: Node3D, bronze: bool) -> void:
	var cloth := "1c1d2c" if bronze else "e1c3d5"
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
			part.scale = Vector3(.9, .68, .94) if bronze else Vector3(.89, .709, .96)
			part.position.y = -.075 if bronze else .060
			_surface(part, "994c45" if bronze else "e7a299")
			part.material_override.set_shader_parameter("face_print", mat.get_shader_parameter("print_map"))
			part.material_override.set_shader_parameter("painted", true)
		elif key in ["ConicalHat", "BrimBinding", "Lip"]:
			part.rotation = Vector3(.046, 0, .114)
			part.position = Vector3(.012, .052, .046)
			_surface(part, "c77e68" if key == "ConicalHat" else "66322a")
			part.material_override.set_shader_parameter("straw", true)
		elif key == "SplitCollar":
			# Replace the jacket shell with a bare, tapered toy torso.
			part.mesh = _profile([Vector2(.113, -.02), Vector2(.128, .11),
				Vector2(.156, .205), Vector2(.182, .25), Vector2(.093, .337)])
			part.scale.z = .83
			_surface(part, SKIN)
		elif key == "Vest":
			part.mesh = _profile([Vector2(.167, -.052), Vector2(.161, -.012),
					Vector2(.148, .091), Vector2(.146, .154), Vector2(.19, .245),
					Vector2(.175, .271), Vector2(.124, .313), Vector2(.087, .346)])
			part.rotation = Vector3(.04, -.57, .074)
			_surface(part, "ac6842")
			part.material_override.set_shader_parameter("lapels", true)
			part.scale = Vector3(.936, .99, .795)
		elif key in ["Belt", "WaistRoll", "Waistband"]:
			_surface(part, "b89f9e" if bronze else "dab1ba")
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
	if bronze:
		# A pair of overlapping rolled hems and the two loose ties.
		for i in 2:
			var sash := _oval(hips, Vector3(0, .019 + i*.032, 0),
					Vector3(.172, .013, .158), "64363d" if i == 0 else "fff4e6")
			sash.rotation.x = -.276
		var knot := _oval(hips, Vector3(.151, .003, .045), Vector3(.043, .036, .039), "fff1e2")
		for i in 2:
			var tie := _oval(hips, knot.position + Vector3(.017, -.044, .018 - .064*i),
					Vector3(.014, .065, .015), "e6cbd0")
			tie.rotation.x = -.45 + .93*i
	else:
		_oval(hips, Vector3(0, .111, 0), Vector3(.164, .016, .147), "74433a")
		_oval(hips, Vector3(0, .037, 0), Vector3(.185, .044, .158), "ffdde7").rotation.z = .21
	for side in ["L", "R"]:
		var thigh := hips.get_node("Thigh" + side) as Node3D
		var shin := thigh.get_node("Shin" + side) as Node3D
		var foot := shin.get_node("Foot" + side) as Node3D
		var upper := hips.get_node("Torso/UpperArm" + side) as Node3D
		var lower := upper.get_node("LowerArm" + side) as Node3D
		var hand := lower.get_node("Hand" + side) as Node3D
		var near_arm: bool = side == "R"
		_segment(upper, lower, .054, .041, SKIN if bronze else ("1b1221" if near_arm else "a2622f"))
		_segment(lower, hand, .052, .032, "f8cbb2" if bronze else ("211626" if near_arm else "c58649"))
		if not bronze:
			_oval(lower, Vector3.ZERO, Vector3(.059, .059, .053), "342335" if near_arm else "97583d")
			_oval(upper, Vector3.ZERO, Vector3(.064, .065, .059), "753725")
		_glove(hand, bronze, near_arm)
		var silk := "bb869e" if not bronze and side == "L" else cloth
		_trousers(thigh, shin, foot, silk, bronze)
		_slipper(foot, bronze)

	var head := hips.get_node("Torso/Head") as Node3D
	if bronze:
		var fit := Node3D.new()
		fit.name = "BellFit"
		head.add_child(fit)
		for piece in head.get_children():
			if piece is MeshInstance3D and piece.visible:
				piece.reparent(fit, false)
		_oval(fit, Vector3(0, .001, 0), Vector3(.09, .148, .085), SKIN)
		_bell(fit)
	else:
		# Swept chestnut locks taper onto the collar and frame the printed face.
		for side in [-1, 1]:
			for j in 5:
				var strand := MeshInstance3D.new()
				strand.mesh = _profile([Vector2(.002,-.286), Vector2(.032,-.208),
						Vector2(.046,-.156), Vector2(.036,-.073), Vector2(.049,0),
						Vector2(.018,.105)])
				head.add_child(strand)
				strand.position = Vector3(side * (.131-.004*j*j), .21-.014*j, .054-.052*j)
				strand.rotation = Vector3(.29+.126*j, 0, side*(.175+.17*sin(j)))
				_surface(strand, ["702c1e","461618","8f3f26","55201c","6e281b"][j])
			var eye := _oval(head, Vector3(side*.052, .162, .139),
					Vector3(.025, .022, .016), "1d1014")
			eye.rotation.z = side * .29
			_oval(head, eye.position + Vector3(.007,.008,.013), Vector3.ONE*.008, "fff1dc")
			_oval(head, Vector3(side*.071,.116,.119),Vector3(.029,.014,.011),"d07568")
		_oval(head, Vector3(0, .128, .149), Vector3(.021, .022, .024), "f6b9a7")
		_oval(head, Vector3(0, .089, .142), Vector3(.031, .009, .01), "78232c")


func _glove(wrist: Node3D, bronze: bool, near_arm: bool) -> void:
	var hand := Node3D.new()
	wrist.add_child(hand)
	hand.rotation = Vector3(-.28, .22, -.16) if bronze else Vector3(.26, .18, -.34)
	if bronze:
		hand.position.y = -.114 if near_arm else -.124
		_oval(wrist, Vector3(0, -.062, 0), Vector3(.038, .106, .04), "e6bdab" if near_arm else "86503d")
	elif not bronze:
		hand.scale = Vector3(.72, .68, .69)
	var skin := "92583e" if bronze else "281923"
	var knuckle := "f5d0b4" if bronze else "483042"
	_oval(hand, Vector3.ZERO, Vector3(.048, .031, .046), "713f34" if bronze else "ad724d")
	_oval(hand, Vector3(0, -.056, .007), Vector3(.072, .058, .053), skin)
	for j in 4:
		var x := (j - 1.5) * .035
		var finger := _oval(hand, Vector3(x, -.066 + .006 * j, .041),
				Vector3(.013, .054 - .002 * j, .023), knuckle)
		finger.rotation.z = -.32
		_oval(hand, Vector3(x - .007, -.089 + .005 * j, .025), Vector3(.015, .019, .025), skin)
	var thumb := _oval(hand, Vector3(-.049, -.034, .038), Vector3(.023, .047, .021), knuckle)
	thumb.rotation.z = .95


func _slipper(foot: Node3D, bronze: bool) -> void:
	# The heel nestles into the sock. The vamp narrows into a turned-up toe.
	_oval(foot, Vector3(0, -.051, 0), Vector3(.055, .072, .063), "683b4f" if bronze else "835959")
	var shoe := _oval(foot, Vector3(0, -.123, .036), Vector3(.064, .064, .16),
			"532739" if bronze else "665d78")
	shoe.rotation.x = .168 if bronze else .225
	_oval(foot, Vector3(0, -.172, .045), Vector3(.064, .023, .158), "1e1721")
	_oval(foot, Vector3(0, -.135, .151), Vector3(.054, .029, .055), "cd9ba7" if bronze else "665d78")
	_oval(foot, Vector3(0, -.089, .082), Vector3(.06, .024, .036), "b87a91" if bronze else "af9490")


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


# One continuous leg from hip to gathered cuff. Pass the actual bend of
# each shin to the cloth shader, including after the guard releases.
func _trousers(thigh: Node3D, shin: Node3D, foot: Node3D, silk: String, bronze: bool) -> void:
	var length := shin.position.length() + foot.position.length()
	var width := .114 if bronze else .079
	var rings := [Vector2(.001, -length-.065), Vector2(width*.61, -length-.042)]
	for i in 33:
		var t := i/32.0
		var fullness := .69 + .31*smoothstep(0,.17,t) + .097*sin(t*TAU)
		if not bronze:
			fullness -= .15 * (1.0-smoothstep(.0,.46,t))
		rings.append(Vector2(width * fullness, -length*(1.0-t)))
	rings.append_array([Vector2(width*.78, .045), Vector2(.001, .086)])
	var part := MeshInstance3D.new()
	part.name = "Trousers"
	part.mesh = _profile(rings, false, true)
	part.basis = Basis(Quaternion(Vector3.DOWN, shin.position.normalized()))
	part.extra_cull_margin = length
	thigh.add_child(part)
	_surface(part, silk, true)
	part.material_override.set_shader_parameter("knee", shin.position.length())


func _drape(stance: ReadyStance) -> void:
	for leg in stance._legs:
		var cloth := leg.thigh.get_node("Trousers") as MeshInstance3D
		var shin := leg.shin.global_position.direction_to(leg.foot.global_position)
		var rotation := Quaternion(Vector3.DOWN, cloth.global_basis.inverse() * shin)
		cloth.material_override.set_shader_parameter("bend", Vector4(rotation.x, rotation.y, rotation.z, rotation.w))


func _segment(joint: Node3D, tip: Node3D, top: float, bottom: float, paint: String) -> void:
	var length := tip.position.length()
	var part := MeshInstance3D.new()
	part.mesh = _profile([Vector2(.001, -length - bottom * .85),
				Vector2(bottom * .77, -length - bottom * .57), Vector2(bottom, -length),
				Vector2(bottom * 1.06, -length * .72), Vector2(top * 1.04, -length * .32),
				Vector2(top, 0), Vector2(top * .72, top * .58), Vector2(.001, top * .8)])
	part.basis = Basis(Quaternion(Vector3.DOWN, tip.position.normalized()))
	joint.add_child(part)
	_surface(part, paint)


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
	var profile := [Vector2(0, .113), Vector2(.498, .052), Vector2(.53, .095),
		Vector2(.523, .123), Vector2(.40, .143), Vector2(.272, .182),
		Vector2(.204, .228), Vector2(.197, .253), Vector2(.197, .335),
		Vector2(.159, .394), Vector2(.119, .408), Vector2(.067, .415),
		Vector2(.105, .527), Vector2(0, .529)]
	var hat := MeshInstance3D.new()
	hat.name = "BellHat"
	hat.mesh = _profile(profile, true)
	hat.position.y = -.026
	hat.rotation = Vector3(.016, 0, -.048)
	hat.position.z = -.018
	head.add_child(hat)
	_surface(hat, "70452b")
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
				if (not metal or ring in [4, 5, 8, 9]) and ring > 0 and ring < profile.size() - 1:
					edge = (profile[ring + 1] - p).normalized() + (p - profile[ring - 1]).normalized()
				var theta := (k + offset.x) * TAU / sides
				var radial := Vector3(cos(theta), 0, sin(theta))
				var normal := (radial * edge.y - Vector3.UP * edge.x).normalized()
				if drape:
					var wave := 5*theta + 4*p.y + 1.2*sin(2*theta + 9*p.y)
					var fold := sin(wave) + .47*cos(3*theta - 13*p.y) + .62*sin(3*theta+24*p.y)
					var amplitude := smoothstep(.02, .079, p.x)
					p.x += amplitude * .006 * fold
					var tangent := Vector3(-sin(theta), 0, cos(theta))
					normal = (normal + (tangent * .25*cos(wave) + Vector3.UP*.18*cos(3*theta+24*p.y))*amplitude).normalized()
				surface.set_normal(normal)
				surface.set_color(Color("542832") if seam else Color.WHITE)
				surface.add_vertex(radial * p.x + Vector3.UP * p.y)
	surface.index()
	return surface.commit()
