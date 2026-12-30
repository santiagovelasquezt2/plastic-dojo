extends SceneTree
## A fight must not stop to prepare something that it needs for the first time. The first
## broken pot or crate held the game up for 180 to 260 ms and the first use of each move for
## up to 40 ms. In that time no button of any player did anything.

const Takes := preload("res://scripts/physics/motion_keypose_v2.gd")
const Debris := preload("res://scripts/props/prop_debris.gd")
const MAIN := preload("res://scenes/main.tscn")
const PROPS := "res://scenes/props/"

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, got = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[FIRST_USE] FAIL %s got %s" % [label, got])


func _run() -> void:
	await process_frame
	Engine.physics_ticks_per_second = roundi(1.0 / root.get_process_delta_time())
	_takes()
	await _pieces()
	print("[FIRST_USE] %s checks=%d failures=%d" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	quit(int(failures > 0))


## The game has read and projected every take before anyone can press a button.
func _takes() -> void:
	_check(Takes._clips.is_empty(), "no take is there before the game starts", Takes._clips.keys())
	var main := MAIN.instantiate()
	root.add_child(main)
	for id in Takes.CLIP_SPEC:
		_check(Takes._clips.has(id) and not Takes._clips[id].hinges.is_empty(), "%s is ready when the game starts" % id)
	main.free()


## The import makes the hull of every piece of everything that can break, and the debris
## takes it from there. It is the hull that the fight used to compute.
func _pieces() -> void:
	var kinds := 0
	for file in DirAccess.get_files_at(PROPS):
		if not file.ends_with(".tscn"):
			continue
		var prop: Node = load(PROPS + file).instantiate()
		if prop is WeaponProp and prop.fragments:
			kinds += 1
			var crate: bool = prop.kind == &"crate"
			var stored := []
			var source: Node = prop.fragments.instantiate()
			for piece: MeshInstance3D in source.get_children():
				var hull: ConvexPolygonShape3D = piece.get_meta(&"hull") if piece.has_meta(&"hull") else null
				_check(hull != null, "%s %s has a hull" % [prop.kind, piece.name])
				_check(hull and hull.points == piece.mesh.create_convex_shape(true, true).points, "%s %s has its own hull" % [prop.kind, piece.name])
				stored.append(hull.points if hull else PackedVector3Array())
			source.free()
			_check(stored.size() > 1, "%s breaks into pieces" % prop.kind, stored.size())
			for again in 2: # The second one breaks like the first.
				var debris := Debris.new()
				root.add_child(debris)
				debris.scatter(prop.fragments, Transform3D(Basis.IDENTITY, Vector3.UP * 3), Vector3.RIGHT, crate)
				var bodies := debris.get_children().filter(func(node): return node is RigidBody3D)
				_check(bodies.size() == stored.size(), "%s: a body for each piece" % prop.kind, bodies.size())
				for i in bodies.size():
					var points: PackedVector3Array = stored[i].duplicate()
					if not crate:
						for k in points.size():
							points[k] *= Debris.CHIP_SCALE
					_check(bodies[i].get_child(0).shape.points == points, "%s piece %d falls with that hull" % [prop.kind, i])
				await physics_frame
				debris.free()
		prop.free()
	_check(kinds >= 3, "clay pot, gold pot and crate", kinds)
