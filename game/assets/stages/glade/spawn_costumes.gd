extends "res://scripts/matches/glade_match.gd"
## Match-only wardrobe. The other arenas also instantiate glade_match.tscn.
const SATIN := preload("res://assets/stages/glade/satin.gdshader")
const SHADOW := preload("res://assets/stages/glade/footprint.gdshader")


func _update_player(i: int, dt: float) -> void:
	super(i, dt)
	if stage.name != &"Glade":
		return
	var rig := fighters[i].get_node("FighterP%d" % (i + 1)) as Node3D
	if dt == 0.0:
		_dress(rig, i == 0)
	var stance := _stances[i]
	var guard := stance._weight
	if guard <= 0.0:
		return
	if i == 0:
		# Sit lower into the same two-link solve without moving the Jolt bodies.
		var hips := rig.get_node("Pelvis") as Node3D
		var head := hips.get_node("Torso/Head") as Node3D
		hips.position.y -= .143 * guard
		# The neck joint remains high as the shoulders settle beneath the brim.
		head.global_position.y += .133 * guard
		for leg in stance._legs:
			stance._plant(leg)
	# Bring the back forearm across the chest during the ready pose.
	var side := "L" if i == 0 else "R"
	var upper := rig.get_node("Pelvis/Torso/UpperArm" + side) as Node3D
	var lower := upper.get_node("LowerArm" + side) as Node3D
	var hand := lower.get_node("Hand" + side) as Node3D
	var reach := Vector3(.16,-.025,.08) if i == 0 else Vector3(.145,-.07,.085)
	var curl := Vector3(.13,.034,-.12) if i == 0 else Vector3(.17,.015,-.08)
	var shoulder := Basis(Quaternion(lower.position.normalized(), reach.normalized()))
	var elbow := Basis(Quaternion(hand.position.normalized(), curl.normalized()))
	upper.global_basis = upper.global_basis.slerp(shoulder, guard)
	lower.global_basis = lower.global_basis.slerp(elbow, guard)
	var above: Vector3 = fighters[i].bodies.Head.global_position
	above.y += .55 + guard * (-.17 if i == 0 else .15)
	hud.set_marker(i + 1, camera.unproject_position(above))


func _dress(rig: Node3D, bronze: bool) -> void:
	for part: MeshInstance3D in rig.find_children("*", "MeshInstance3D", true, false):
		var mat := part.material_override as ShaderMaterial
		var key := String(part.name).get_slice("_", 0)
		if key.begins_with("ContactShadow"):
			var cast: Vector2 = mat.get_shader_parameter("cast_direction")
			mat.shader = SHADOW
			mat.set_shader_parameter("cast_direction", cast)
			part.mesh.size = Vector2(1.24, 1.58)
			continue
		if key in ["Crown", "Fringe", "LapelBinding", "HemBinding", "CuffLining", "Mask"]:
			part.hide()
			continue
		if key == "PaintedFace":
			part.scale.y = .75 if bronze else 1.0
			var face := mat.duplicate() as ShaderMaterial
			face.set_shader_parameter("match_fill", .52)
			face.set_shader_parameter("pigment", Color("c5786a"))
			part.material_override = face
			continue
		if key in ["ConicalHat", "BrimBinding"]:
			part.rotation.x = -.195
			part.position.y = .044
			_surface(part, "cc8261" if key == "ConicalHat" else "6b3026")
		elif key in ["SplitCollar", "Insert", "BellSleeve", "SleeveCap", "Forearm"]:
			_surface(part, "995c49" if bronze else "ac6034")
			if key == "BellSleeve":
				part.scale = Vector3(.73, 1, .74)
		elif key in ["Vest", "Belt", "WaistRoll", "Waistband"]:
			_surface(part, "8a2635" if bronze else ("b87d49" if key == "Vest" else "78402f"))
		elif key in ["Breeches", "Flare", "PuffedLeg", "KneeCuff", "ShinBand", "Seat", "Yoke"] \
				or key.begins_with("KneeBall") or key.begins_with("HipBall"):
			_surface(part, "201c2b" if bronze else "ffe8f8", true)
			if key in ["Breeches", "Flare"]:
				part.scale = Vector3(1.56, 1.13, 1.50)
			elif key == "ShinBand":
				part.scale = Vector3(1.39, 1.09, 1.39)
		elif key in ["Outsole", "Slipper", "Instep", "AnkleStem", "TrouserLining"]:
			_surface(part, "3a2533" if bronze else "494453")
		elif key in ["Palm", "Thumb"]:
			_surface(part, "eba77d" if bronze else "5a3222")
			part.scale = Vector3(.84,.77,.85)
		elif key == "ShoulderCap":
			_surface(part, "231b2c")
		elif key == "Ear" or key.begins_with("ElbowBall"):
			_surface(part, "9c4e39")
	var head := rig.get_node("Pelvis/Torso/Head") as Node3D
	if bronze:
		_bell(head)
	else:
		# Short auburn locks under the rear of the straw brim.
		for i in 3:
			var lock := MeshInstance3D.new()
			var strand := SphereMesh.new()
			strand.radius = .062
			strand.height = .32
			strand.radial_segments = 12
			strand.rings = 6
			lock.mesh = strand
			lock.position = Vector3((i - 1) * .069, .088, -.149)
			lock.rotation.x = .37 + .12 * i
			head.add_child(lock)
			_surface(lock, "5a291e")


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
	var bell := SurfaceTool.new()
	bell.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SIDES := 48
	for j in profile.size() - 1:
		var seam := j in [0, 1, 6, 10, 11, 12]
		var edge: Vector2 = profile[j+1] - profile[j]
		for k in SIDES:
			for offset: Vector2i in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.ONE,
					Vector2i.ZERO, Vector2i.ONE, Vector2i.DOWN]:
				var p: Vector2 = profile[j + offset.y]
				var theta := (k + offset.x) * TAU / SIDES
				var radial := Vector3(cos(theta), 0, sin(theta))
				bell.set_normal((radial * edge.y - Vector3.UP * edge.x).normalized())
				bell.set_color(Color("542832") if seam else Color.WHITE)
				bell.add_vertex(radial * p.x + Vector3.UP * p.y)
	bell.index()
	var hat := MeshInstance3D.new()
	hat.name = "BellHat"
	hat.mesh = bell.commit()
	hat.position.y = -.14
	hat.rotation.x = -.085
	head.add_child(hat)
	_surface(hat, "734831")
	hat.material_override.set_shader_parameter("bronze", true)
