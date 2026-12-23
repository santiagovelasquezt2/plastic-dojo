shader_type spatial;
render_mode unshaded;

uniform vec4 pigment : source_color = vec4(1.0);
uniform sampler2D print_map : source_color, hint_default_white, filter_linear_mipmap;
uniform float finish;
uniform sampler2D surface_grain : filter_linear_mipmap, repeat_enable;

// The fixed selector studio is shared by all four slots. Work in display RGB
// for the sampled palette, then return to the viewport's output color space.
vec3 display_rgb(vec3 c) {
	return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c));
}

void fragment() {
	vec3 base = pigment.rgb * texture(print_map, UV).rgb;
	if (!OUTPUT_IS_SRGB) {
		base = display_rgb(base);
	}
	vec2 ripple = vec2(texture(surface_grain, UV * 0.42).r,
			texture(surface_grain, UV.yx * 0.42).r) - 0.5;
	vec3 n = normalize(NORMAL + vec3(ripple, 0.0)*2.2);
	float occlusion = pow(COLOR.r, 1.22);
	float key = dot(n, normalize(vec3(0.54, 0.42, 0.76)));
	float diffuse = 0.55 + 0.49 * key + 0.075 * n.z;
	vec3 color = base * diffuse * vec3(1.02, 0.986, 0.975);
	// Broad warm reflection from the yellow recess, thin white kicker at right.
	float fresnel = pow(1.0 - max(n.z, 0.0), 3.0);
	color += fresnel * vec3(0.33, 0.23, 0.078);
	float kicker = smoothstep(0.73, 1.04, n.x + n.y * 0.16);
	color += vec3(0.78, 0.71, 0.69) * kicker * kicker;
	float satin = 1.0 - smoothstep(0.42, 0.66, finish);
	float shine = mix(0.042, 0.66, satin);
	// Narrow vertical strip lights break into shorter glints on convex folds.
	vec2 strip = (n.xy - vec2(0.255, 0.21)) / vec2(0.125, 0.15);
	float glint = exp(-dot(strip, strip)) * 0.70;
	glint += pow(max(dot(n, normalize(vec3(0.20, 0.54, 0.86))), 0.0), 72.0);
	glint += 0.58 * pow(max(dot(n, normalize(vec3(-0.54, 0.4, 0.75))), 0.0), 95.0);
	glint += 0.16 * pow(max(dot(n, normalize(vec3(0.38, -0.08, 0.93))), 0.0), 52.0);
	color += vec3(1.0, 0.936, 0.845) * shine * glint;
	color += vec3(0.084, 0.072, 0.055) * smoothstep(0.18, 0.96, n.y);
	color *= mix(vec3(0.34, 0.22, 0.16), vec3(1.0), occlusion);
	ALBEDO = OUTPUT_IS_SRGB ? color : pow((color + 0.055) / 1.055, vec3(2.4));
}
