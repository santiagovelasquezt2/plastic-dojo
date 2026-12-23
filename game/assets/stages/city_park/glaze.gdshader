shader_type spatial;
render_mode cull_disabled, unshaded;

uniform bool bronze = false;

void fragment() {
	// Two bands of sky meet on the convex tiles. Break the narrow
	// reflections at the laps to keep the wet rolls from reading as rails.
	vec3 n = normalize(NORMAL);
	vec3 key = normalize((VIEW_MATRIX * vec4(-0.36, 0.78, -0.52, 0.0)).xyz);
	vec3 edge = normalize((VIEW_MATRIX * vec4(0.38, 0.77, -0.49, 0.0)).xyz);
	float left = max(0.0, dot(n, normalize(VIEW + key)));
	float right = max(0.0, dot(n, normalize(VIEW + edge)));
	vec3 paint = COLOR.rgb;
	if (bronze) {
		float rim = pow(1.0 - clamp(dot(VIEW, n), 0.0, 1.0), 3.0);
		paint *= smoothstep(0.0, 0.065, max(paint.g, 0.035));
		paint += vec3(0.24, 0.26, 0.22) * rim * max(0.0, dot(n, edge));
		paint += vec3(0.53, 0.57, 0.51) * pow(right, 49.0);
		paint += vec3(0.31, 0.28, 0.19) * pow(left, 64.0);
	} else {
		float variation = 0.73 + 0.27 * sin(47.0 * UV.y + 3.0 * sin(22.0 * UV.x));
		float reflection = max(left, right);
		paint *= variation;
		paint += vec3(0.43, 0.47, 0.53) * pow(reflection, 56.0) * variation * variation;
	}
	vec3 linear_paint = mix(paint / 12.92, pow((paint + 0.055) / 1.055, vec3(2.4)),
			step(vec3(0.04045), paint));
	ALBEDO = OUTPUT_IS_SRGB ? paint : linear_paint;
}
