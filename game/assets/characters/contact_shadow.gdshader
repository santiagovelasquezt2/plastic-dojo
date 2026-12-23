shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, fog_disabled;

uniform float strength : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 offset = 2.0 * UV - 1.0;
	float falloff = max(0.0, 1.0 - dot(offset, offset));
	ALBEDO = vec3(0.014, 0.008, 0.005);
	ALPHA = strength * falloff * falloff * falloff;
}
