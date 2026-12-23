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
		// A narrow reflection of the moon follows the silhouette as the
		// camera moves. It fades under the coil, below the crest.
		vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		// Small variations in the cast surface break the broad reflection.
		vec3 p = world * 106.0;
		float relief = sin(p.x + sin(p.z)) * sin(p.y + p.z);
		n = normalize(n + vec3(0.026, -0.038, 0.0) * relief);
		float across = max(0.0, dot(n, normalize((VIEW_MATRIX * vec4(0.91, 0.48, 0.0, 0.0)).xyz)));
		float grazing = abs(dot(VIEW, n));
		float rim = exp(-48.0 * (grazing - 0.28) * (grazing - 0.28));
		float shoulder = smoothstep(0.44, 0.85, world.x) * smoothstep(4.05, 4.63, world.y);
		float sky = 1.0 - 0.62 * smoothstep(4.66, 5.24, world.y) * smoothstep(0.21, 0.57, world.x);
		paint *= vec3(0.87, 0.91, 0.93) * (1.0 + 0.13 * relief);
		paint += vec3(0.81, 0.85, 0.84) * sky * rim * pow(across, 2.0) * (0.26 + 0.52 * shoulder);
		paint += vec3(0.23, 0.24, 0.21) * sky * pow(right, 18.0);
		paint += vec3(0.68, 0.72, 0.65) * sky * pow(right, 122.0);
		paint += vec3(0.53, 0.52, 0.42) * pow(left, 94.0);
		// Compress coincident glints where the wrist crosses the back.
		vec3 peak = max(vec3(0.0), paint - 0.42);
		paint -= peak * peak / (peak + 0.17);
	} else {
		float variation = 0.69 + 0.19 * sin(15.0 * UV.y + 3.0 * sin(22.0 * UV.x));
		float reflection = max(left, right);
		paint *= variation;
		paint += vec3(0.54, 0.56, 0.64) * pow(reflection, 64.0) * variation;
	}
	vec3 linear_paint = mix(paint / 12.92, pow((paint + 0.055) / 1.055, vec3(2.4)),
			step(vec3(0.04045), paint));
	ALBEDO = OUTPUT_IS_SRGB ? paint : linear_paint;
}
