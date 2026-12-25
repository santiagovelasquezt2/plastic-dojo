extends SceneTree
## Each shell is bound rigidly to its physics body. A mesh joint off the physics
## pivot pulls the two shells apart as soon as the limb folds, so every outfit
## has to place shoulder, elbow, hip and knee where the ragdoll bends.

const OUTFITS := {
	"p1": preload("res://scenes/characters/fighter_p1.tscn"),
	"p2": preload("res://scenes/characters/fighter_p2.tscn"),
	"p2_duel": preload("res://scenes/characters/fighter_p2_duel.tscn"),
	"p3": preload("res://scenes/characters/fighter_p3.tscn"),
	"p4": preload("res://scenes/characters/fighter_p4.tscn"),
	"bao": preload("res://scenes/characters/master_bao.tscn"),
}
const JOINTS := {"UpperArm": "Shoulder", "LowerArm": "Elbow", "Thigh": "Hip", "Shin": "Knee"}
const TOLERANCE := 0.002

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("[FIGHTER_PIVOT] FAIL ", message)


func _run() -> void:
	var physics := ActiveRagdollFighter.new()
	physics.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(physics)
	for id: String in OUTFITS:
		var model := OUTFITS[id].instantiate() as Node3D
		root.add_child(model)
		for link: String in JOINTS:
			for side: String in ["L", "R"]:
				var node := model.find_child(link + side, true, false) as Node3D
				var ball := model.find_child(JOINTS[link] + "Ball" + side, true, false) as MeshInstance3D
				_check(node != null and ball != null, "%s %s%s hardware" % [id, link, side])
				if not node or not ball:
					continue
				var anchor: Vector3 = physics._anchors[physics._parts.find(physics.bodies[StringName(link + side)])]
				# The bodies turn about Z, so depth cannot open a joint.
				var error := node.global_position - anchor
				error.z = 0
				_check(error.length() < TOLERANCE, "%s %s%s sits %.1f mm off its physics pivot"
						% [id, link, side, error.length() * 1000])
				# Fold the limb about the physics pivot. The ball must stay in its socket.
				var centre := ball.to_global(ball.get_aabb().get_center())
				var offset := centre - anchor
				offset.z = 0
				var drift := (offset.rotated(Vector3.BACK, PI / 2) - offset).length()
				_check(drift < TOLERANCE * 2, "%s %sBall%s drifts %.1f mm at 90 degrees"
						% [id, JOINTS[link], side, drift * 1000])
		model.free()
	physics.free()
	if failures == 0:
		print("[FIGHTER_PIVOT] PASS")
	quit(1 if failures else 0)
