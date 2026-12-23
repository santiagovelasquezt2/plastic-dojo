shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 pigment : source_color = vec4(1.0);
uniform sampler2D print_map : source_color, hint_default_white, filter_linear_mipmap;
uniform sampler2D surface_grain : filter_linear_mipmap, repeat_enable;
uniform float finish : hint_range(0.2, 0.5) = 0.32;

void fragment() {
	ALBEDO = pigment.rgb * texture(print_map, UV).rgb;
	float grain = texture(surface_grain, UV).r - 0.5;
	ROUGHNESS = clamp(finish + 0.22 * grain, 0.2, 0.52);
	METALLIC = 0.0;
	SPECULAR = 0.48;
	// The engine's rim term follows incident light, including at grazing angles.
	RIM = 0.095;
	RIM_TINT = 0.18;
}
