extends Node3D

const GLAZE := preload("res://assets/stages/city_park/glaze.gdshader")


# Keep the lettering on the paper legible through the lens pass.
# Depth-test against the architecture and let the lamp glow spill over it.
const INK := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
void fragment() {
	ALBEDO = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb, vec3(2.2));
	ALPHA = 0.59;
}
"""


# The parent builds the one-way seats and assigns its default paint in _ready.
# Use the stone ledges in the stage mesh and leave both platforms intact.
func apply_finishes() -> void:
	for seat in ["LeftBench", "RightBench"]:
		for part in get_parent().get_node(seat).get_children():
			if part is MeshInstance3D:
				part.visible = false
	var lettering := ShaderMaterial.new()
	lettering.shader = Shader.new()
	lettering.shader.code = INK
	lettering.render_priority = -115
	$ink.material_override = lettering
	for batch in ["bronze", "slate"]:
		var finish := ShaderMaterial.new()
		finish.shader = GLAZE
		finish.set_shader_parameter("bronze", batch == "bronze")
		get_node(batch).material_override = finish
