shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 pigment : source_color = vec4(1.0);
uniform sampler2D print_map : source_color, hint_default_white, filter_linear_mipmap;
uniform sampler2D surface_grain : filter_linear_mipmap, repeat_enable;
uniform float finish : hint_range(0.0, 1.0) = 0.42;

void fragment() {
	ALBEDO = pigment.rgb * texture(print_map, UV).rgb;
	float grain = texture(surface_grain, UV).r - 0.5;
	ROUGHNESS = clamp(finish + 0.06 * grain, 0.0, 1.0);
	METALLIC = 0.0;
	// Leave a broad reflection on satin. Suppress both lobes on matte hair.
	float satin = 1.0 - smoothstep(0.43, 0.61, finish);
	SPECULAR = mix(0.085, 0.29, satin) * (1.0 - smoothstep(0.68, 0.72, finish));
	RIM = 0.034 * satin;
	RIM_TINT = 0.25;
}
