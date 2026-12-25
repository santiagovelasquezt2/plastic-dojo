extends SceneTree
## Two fighters standing on a stage, framed like a reference capture.
## Args: -- <stage> <camera x> <camera y> <distance> <x1> <x2> <out.png>   (stage units)
const H := ActiveRagdollFighter.H


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var a := OS.get_cmdline_user_args()
	root.size = Vector2i(1280, 720)
	var stage: Node3D = load("res://scenes/stages/%s.tscn" % a[0]).instantiate()
	stage.scale = Vector3.ONE * H
	root.add_child(stage)
	(stage.get_node("Camera3D") as Camera3D).position = Vector3(float(a[1]), float(a[2]), float(a[3]))
	for i in 3:
		await physics_frame
	var cast: Node = load("res://scenes/matches/glade_match.tscn").instantiate()
	for i in 2:
		var x := float(a[4 + i]) * H
		var ray := PhysicsRayQueryParameters3D.create(Vector3(x, 20, 0), Vector3(x, -4, 0), 1)
		var fighter: ActiveRagdollFighter = preload("res://scenes/combat/ragdoll_fighter.tscn").instantiate()
		fighter.position = root.world_3d.direct_space_state.intersect_ray(ray).position + Vector3.UP * 0.05
		fighter.facing = 1 if i == 0 else -1
		var rig: Node3D = cast.outfits[i].instantiate()
		fighter.add_child(rig)
		root.add_child(fighter)
		fighter.bind_visual_rig(rig)
	cast.free()
	for i in 50:
		await physics_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(a[6])
	quit()
