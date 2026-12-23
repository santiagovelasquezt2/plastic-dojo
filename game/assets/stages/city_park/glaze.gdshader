shader_type spatial;
render_mode cull_disabled, unshaded;

uniform bool bronze = false;
uniform bool valleys = false;

void fragment() {
	// Two bands of sky meet on the convex tiles. Break the narrow
	// reflections at the laps to keep the wet rolls from reading as rails.
	vec3 n = normalize(NORMAL);
	vec3 key = normalize((VIEW_MATRIX * vec4(-0.36, 0.78, -0.52, 0.0)).xyz);
	vec3 edge = normalize((VIEW_MATRIX * vec4(0.38, 0.77, -0.49, 0.0)).xyz);
	vec3 left = normalize(VIEW + key);
	vec3 right = normalize(VIEW + edge);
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
		float rim = exp(-58.0 * (grazing - 0.24) * (grazing - 0.24));
		float shoulder = smoothstep(0.44, 0.85, world.x) * smoothstep(4.05, 4.63, world.y);
		float sky = 1.0 - 0.62 * smoothstep(4.66, 5.24, world.y) * smoothstep(0.21, 0.57, world.x);
		// Separate the narrow reflection of the key on the near limb from
		// the broader highlight on the shoulder and the far side of the tail.
		float limb = 1.0-smoothstep(2.1, 2.85, -world.z);
		float crest = max(0.0, dot(n, right));
		float glint = max(0.0, dot(n, left));
		paint *= vec3(0.87,0.89,0.84) * (1.0 + 0.23 * relief);
		paint += vec3(0.81,0.79,0.72)*sky*rim*across*across*(0.21+0.73*shoulder+0.28*limb);
		paint += vec3(0.14,0.15,0.12)*sky*pow(crest,23.0);
		paint += vec3(0.54,0.57,0.49)*sky*pow(crest,138.0);
		paint += vec3(0.74,0.71,0.58)*pow(glint,130.0);
		// Compress coincident glints where the wrist crosses the back.
		vec3 peak = max(vec3(0.0), paint - 0.46);
		paint -= peak * peak / (peak + 0.17);
	} else {
		// Tilt the narrow band of sky along the rolled edge of the clay.
		vec3 p = (INV_VIEW_MATRIX * vec4(VERTEX,1.0)).xyz * 52.0;
		float wear = sin(p.z*2.1+p.y)*sin(p.x*1.3+p.z);
		float variation = 0.84+0.19*wear+0.12*sin(p.x+p.z*0.27);
		n = normalize(n + vec3(0.033, -0.044, 0.0)*wear);
		float reflection = max(0.0,max(dot(n,left),dot(n,right)));
		paint *= variation;
		float shine = valleys ? 0.15 : 0.64;
		paint += vec3(0.14,0.16,0.19)*pow(reflection,35.0)*variation*shine;
		paint += vec3(0.57,0.61,0.68)*pow(reflection,139.0)*variation*shine;
	}
	vec3 linear_paint = mix(paint / 12.92, pow((paint + 0.055) / 1.055, vec3(2.4)),
			step(vec3(0.04045), paint));
	ALBEDO = OUTPUT_IS_SRGB ? paint : linear_paint;
}
