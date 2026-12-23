shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 pigment : source_color = vec4(1.0);
uniform sampler2D print_map : source_color, hint_default_white, filter_linear_mipmap;
uniform sampler2D surface_grain : filter_linear_mipmap, repeat_enable;
uniform float finish : hint_range(0.0, 1.0) = 0.42;

uniform float match_fill : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	ALBEDO = pigment.rgb * texture(print_map, UV).rgb;
	float grain = texture(surface_grain, UV).r - 0.5;
	ROUGHNESS = clamp(finish + 0.06 * grain, 0.0, 1.0);
	METALLIC = 0.0;
	// Leave a broad reflection on satin. Suppress both lobes on matte hair.
	float satin = 1.0 - smoothstep(0.43, 0.61, finish);
	SPECULAR = mix(0.085, 0.29, satin) * (1.0 - smoothstep(0.68, 0.72, finish));
	// Fighter-only warm bounce and a soft highlight along the silhouette.
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 warm = vec3(1.0, 0.86, 0.71);
	float bounce = OUTPUT_IS_SRGB ? 0.32 : 0.22;
	float rim = OUTPUT_IS_SRGB ? 0.16 : 0.045;
	EMISSION = match_fill * warm * (bounce * ALBEDO + rim * edge * edge);
	RIM = 0.034 * satin + 0.05 * match_fill;
	RIM_TINT = 0.25;
}
