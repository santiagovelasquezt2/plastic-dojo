shader_type spatial;
render_mode cull_disabled, unshaded;

uniform bool bronze = false;

void fragment() {
	// Reflect a broad patch of sky in the slate. The hammered bronze
	// also picks up a compact silver glint and a warm grazing edge.
	vec3 n = normalize(NORMAL);
	vec3 sky = normalize((VIEW_MATRIX * vec4(-0.18, 0.78, -0.60, 0.0)).xyz);
	float spec = max(0.0, dot(n, normalize(VIEW + sky)));
	vec3 paint = COLOR.rgb;
	if (bronze) {
		float rim = pow(1.0 - clamp(dot(VIEW, n), 0.0, 1.0), 4.0);
		paint += vec3(0.24, 0.21, 0.135) * rim * max(0.0, dot(n, sky));
		paint += vec3(0.81, 0.79, 0.72) * pow(spec, 74.0);
	} else {
		paint += vec3(0.023, 0.024, 0.028) * pow(spec, 8.0);
	}
	vec3 linear_paint = mix(paint / 12.92, pow((paint + 0.055) / 1.055, vec3(2.4)),
			step(vec3(0.04045), paint));
	ALBEDO = OUTPUT_IS_SRGB ? paint : linear_paint;
}
