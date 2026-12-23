extends Node3D

const GLAZE := preload("res://assets/stages/city_park/glaze.gdshader")


# Ink is part of the opaque paper, so it shares the depth blur of the pendant.
# Warm light bleeds through the marks on the two pink lanterns.
const INK := """
shader_type spatial;
render_mode unshaded, cull_disabled;
void fragment() {
	vec3 tint = COLOR.rgb;
	if (tint.r > 0.1) {
		tint *= 1.62;
	}
	ALBEDO = OUTPUT_IS_SRGB ? tint : pow(tint, vec3(2.2));
}
"""


# Keep the one-way seats. The roots cover the ends of the platforms.
func apply_finishes() -> void:
	for seat in ["LeftBench", "RightBench"]:
		for part in get_parent().get_node(seat).get_children():
			if part is MeshInstance3D:
				part.visible = false
	var lettering := ShaderMaterial.new()
	lettering.shader = Shader.new()
	lettering.shader.code = INK
	$ink.material_override = lettering
	for batch in ["bronze", "slate", "valleys"]:
		var finish := ShaderMaterial.new()
		finish.shader = GLAZE
		finish.set_shader_parameter("bronze", batch == "bronze")
		finish.set_shader_parameter("valleys", batch == "valleys")
		get_node(batch).material_override = finish
