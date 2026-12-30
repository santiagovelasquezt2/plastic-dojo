@tool
extends EditorScenePostImport
## Import script of the fragment models (see their .import files). The simplified hull
## of one piece needs 25 to 60 ms. Made at the first break of a pot or crate, the six of
## them stopped the fight for 180 to 260 ms, and no button of any player acted in that
## time. Now each piece carries its hull, and prop_debris.gd reads it.


func _post_import(scene: Node) -> Object:
	for piece in scene.get_children():
		if piece is MeshInstance3D:
			piece.set_meta(&"hull", piece.mesh.create_convex_shape(true, true))
	return scene
