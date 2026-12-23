shader_type spatial;
render_mode cull_disabled, ambient_light_disabled;

uniform bool bronze = false;

void fragment() {
	// Keep the painted sky reflection. A second highlight moves with the
	// camera along the polished crest and rounded roof tiles.
	vec3 paint = COLOR.rgb;
	vec3 linear_paint = mix(paint / 12.92, pow((paint + 0.055) / 1.055, vec3(2.4)),
			step(vec3(0.04045), paint));
	vec3 base = OUTPUT_IS_SRGB ? paint : linear_paint;
	EMISSION = base;
	ALBEDO = base * (bronze ? 0.28 : 0.17);
	METALLIC = bronze ? 0.85 : 0.18;
	ROUGHNESS = bronze ? 0.25 : 0.36;
	SPECULAR = bronze ? 0.42 : 0.22;
}
