extends "res://scenes/characters/fighter_p1.gd"
## The juggling partner in his frog suit. Proportions are read from J 11.3 s and
## 149 s: head 0.37 of the standing height wide and 0.26 tall, eyes standing
## proud of the crown, a wide mouth, a pale frill at the neck. All of it is
## built here from primitives over the shared jointed body.

const SKIN := Color("63b82a")
const PALE := Color("a5dc5a")
const DARK := Color("2f6b17")
const HIDDEN := ["BrimBinding", "ConicalHat", "Ear", "Mask", "PaintedFace", "ShinBand", "GripShadow"]


func _ready() -> void:
	var skin := _finish(SKIN)
	var pale := _finish(PALE)
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = pale if mesh.name in [&"Belt", &"WaistRoll"] else skin
		for part: String in HIDDEN:
			if mesh.name.begins_with(part):
				mesh.hide()
	var head := $Pelvis/Torso/Head
	var ink := _finish(Color("0c0f08"))
	var white := _finish(Color("eef2dc"))
	_ball(head, Vector3(0, .20, .02), Vector3(.62, .36, .50), skin)
	_ball(head, Vector3(0, .13, .07), Vector3(.58, .20, .47), pale)
	_ball(head, Vector3(0, .165, .10), Vector3(.585, .035, .44), _finish(DARK))
	for side in [-1.0, 1.0]:
		_ball(head, Vector3(.17 * side, .37, .06), Vector3(.21, .21, .21), skin)
		_ball(head, Vector3(.185 * side, .375, .10), Vector3(.17, .17, .17), white)
		_ball(head, Vector3(.195 * side, .38, .165), Vector3(.075, .09, .05), ink)
		_ball(head, Vector3(.045 * side, .25, .265), Vector3(.022, .016, .016), _finish(DARK))
	_ball($Pelvis/Torso, Vector3(0, .33, .01), Vector3(.46, .09, .36), pale)
	_ball($Pelvis/Torso, Vector3(0, .17, .075), Vector3(.27, .30, .15), pale)
	super()


func _finish(tint: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = .38
	return material


func _ball(parent: Node, at: Vector3, size: Vector3, finish: Material) -> void:
	var ball := MeshInstance3D.new()
	ball.mesh = SphereMesh.new()
	ball.position = at
	ball.scale = size
	ball.material_override = finish
	parent.add_child(ball)
