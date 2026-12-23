shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, fog_disabled;

uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform vec2 cast_direction = vec2(0.0);

void fragment() {
	vec2 offset = 2.0 * UV - 1.0;
	// Keep a tight core under the shoe and a softer tail away from the sun.
	float falloff = max(0.0, 1.0 - dot(offset, offset));
	float opacity = falloff * falloff * falloff;
	if (dot(cast_direction, cast_direction) > 0.0) {
		vec2 tail = offset - 0.24 * cast_direction;
		float core = max(0.0, 1.0 - 2.1 * dot(offset, offset));
		float penumbra = max(0.0, 1.0 - 1.6 * dot(tail, tail));
		opacity = 0.76 * core * core + 0.4 * penumbra * penumbra;
	}
	ALBEDO = vec3(0.014, 0.008, 0.005);
	ALPHA = strength * opacity;
}
