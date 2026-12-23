extends Node3D

const GLAZE := preload("res://assets/stages/city_park/glaze.gdshader")


# The parent builds the one-way seats and assigns its default paint in _ready.
# Use the carved boards in the stage mesh and leave both platforms intact.
func apply_finishes() -> void:
	for seat in ["LeftBench", "RightBench"]:
		for part in get_parent().get_node(seat).get_children():
			if part is MeshInstance3D:
				part.visible = false
	for batch in ["bronze", "slate"]:
		var finish := ShaderMaterial.new()
		finish.shader = GLAZE
		finish.set_shader_parameter("bronze", batch == "bronze")
		get_node(batch).material_override = finish
