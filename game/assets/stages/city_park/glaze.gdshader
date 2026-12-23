shader_type spatial;
render_mode cull_disabled, unshaded;

uniform bool bronze = false;

void fragment() {
	// Reflect a narrow band of sky in the slate. The cast bronze
	// also picks up a soft silver glint and a warm grazing edge.
	vec3 n = normalize(NORMAL);
	vec3 sky = normalize((VIEW_MATRIX * vec4(-0.18, 0.78, -0.60, 0.0)).xyz);
	float spec = max(0.0, dot(n, normalize(VIEW + sky)));
	vec3 paint = COLOR.rgb;
	if (bronze) {
		float rim = pow(1.0 - clamp(dot(VIEW, n), 0.0, 1.0), 4.0);
		paint += vec3(0.13, 0.14, 0.12) * rim * max(0.0, dot(n, sky));
		paint += vec3(0.36, 0.37, 0.32) * pow(spec, 32.0);
	} else {
		float variation = 0.77 + 0.23 * sin(47.0 * UV.y + 3.0 * sin(22.0 * UV.x));
		paint *= variation;
		paint += vec3(0.105, 0.122, 0.158) * pow(spec, 24.0) * variation;
	}
	vec3 linear_paint = mix(paint / 12.92, pow((paint + 0.055) / 1.055, vec3(2.4)),
			step(vec3(0.04045), paint));
	ALBEDO = OUTPUT_IS_SRGB ? paint : linear_paint;
}
