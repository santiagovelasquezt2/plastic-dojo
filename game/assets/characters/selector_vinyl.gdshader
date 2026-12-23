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

#include "res://assets/characters/hair_strands.gdshaderinc"

void fragment() {
	if (between_strands(UV)) {
		discard;
	}
	vec3 base = pigment.rgb * texture(print_map, UV).rgb;
	if (!OUTPUT_IS_SRGB) {
		base = display_rgb(base);
	}
	vec2 ripple = vec2(texture(surface_grain, UV * 0.42).r,
			texture(surface_grain, UV.yx * 0.42).r) - 0.5;
	// The smaller tooling marks scatter the softbox. The larger patches
	// break up both the paint and the gloss along the moulded planes.
	float fleck = texture(surface_grain, UV * vec2(.265, .136)).r - .5;
	float rough = texture(surface_grain, UV * vec2(.101, .068)).r - .5;
	base *= 1.0 + .57 * fleck + .46 * rough;
	vec3 n = normalize(NORMAL + vec3(ripple, 0.0) * .94);
	float occlusion = pow(COLOR.r, 1.04);
	float key = dot(n, normalize(vec3(0.54, 0.42, 0.76)));
	// Blender stores cavity, softbox visibility and makeup coverage in RGB.
	float visible = COLOR.g;
	float powder = COLOR.b;
	float diffuse = 0.45 + 0.59 * key + 0.09 * n.z;
	diffuse = mix(diffuse, 0.489 + 0.524 * key + 0.064 * n.z, powder);
	vec3 color = base * diffuse * mix(vec3(1.025, 0.978, 0.95),
			vec3(1.013, 0.987, .986), powder);
	color += vec3(.074, .018, .009) * (1.0 - smoothstep(-.32, .52, key)) * base.r;
	// Broad warm reflection from the yellow recess, thin white kicker at right.
	float fresnel = pow(1.0 - max(n.z, 0.0), 3.0);
	color += fresnel * vec3(0.39, 0.28, 0.09);
	float kicker = smoothstep(0.73, 1.04, n.x + n.y * 0.16);
	color += vec3(0.78, 0.71, 0.69) * kicker * kicker * (1.0 - .72 * powder);
	float local_finish = finish + .32 * rough;
	float satin = 1.0 - smoothstep(0.42, 0.66, local_finish);
	float lacquer = 1.0 - smoothstep(.35, .46, local_finish);
	float shine = mix(0.032, 0.58, satin) + .19 * lacquer;
	// Narrow vertical strip lights break into shorter glints on convex folds.
	vec2 strip = (n.xy - vec2(0.204, 0.235)) / vec2(0.105, 0.133);
	float glint = exp(-dot(strip, strip)) * 0.56;
	glint += pow(max(dot(n, normalize(vec3(0.20, 0.54, 0.86))), 0.0), 72.0);
	glint += 0.58 * pow(max(dot(n, normalize(vec3(-0.54, 0.4, 0.75))), 0.0), 95.0);
	glint += 0.16 * pow(max(dot(n, normalize(vec3(0.38, -0.08, 0.93))), 0.0), 52.0);
	// A small hard reflection sits within the broader vinyl sheen.
	glint += 0.72 * pow(max(dot(n, normalize(vec3(.32,.17,.94))),0.0), 235.0);
	vec2 vertical = (n.xy - vec2(.38, -.05)) / vec2(.074, .11);
	glint += .66 * exp(-dot(vertical, vertical)) * lacquer;
	// Long reflections on vertical folds, split across both sides of a pleat.
	vec2 side = (vec2(abs(n.x), n.y) - vec2(.52, .038)) / vec2(.065, .16);
	glint += .57 * exp(-dot(side, side)) * lacquer;
	// Two extra UV islands retain the parent hair and hat materials when
	// swapped in the editor. The fringe reflects a strip across the comb,
	// while the thin lacquered lip catches the centre of the softbox.
	if (UV.x > 3.5) {
		float comb = UV.x - 4.0 - .22 * UV.y * UV.y;
		float strand = .64 + .21 * cos(346.0 * comb) + .15 * sin(197.0 * comb);
		vec2 band = vec2((n.x - .158) / .14, (n.y - .13 - .43 * n.x) / .18);
		vec2 lower_band = vec2((n.x - .23) / .29, (n.y + .56 - .69 * n.x) / .09);
		float anisotropy = exp(-dot(band, band)) * strand * max(n.z, 0.0);
		float rolled = exp(-pow(abs(UV.y - .066) / .022, 2.0));
		glint = glint * .16 + 1.55 * anisotropy + 1.67 * rolled * max(n.y, 0.0);
		glint += 2.46 * exp(-dot(lower_band, lower_band)) * strand * strand;
	} else if (UV.x > 1.5) {
		float highlight = exp(-pow(abs(n.x - .11) / .236, 2.0));
		color += vec3(.48, .42, .39) * highlight;
	}
	// Preserve the iris paint in the latitude band around the lids.
	float eye = exp(-pow(abs(UV.y - .564) / .066, 2.0));
	glint *= mix(0.18, 1.0, visible) * (1.0 - powder * (.36 + .61 * eye));
	color += vec3(1.0, 0.94, 0.87) * shine * glint;
	color += vec3(0.084, 0.072, 0.055) * smoothstep(0.18, 0.96, n.y);
	color *= mix(vec3(0.38, 0.21, 0.15), vec3(1.0), mix(occlusion, 1.0, powder * .5));
	vec3 shade = mix(vec3(.64, .48, .39), vec3(.81, .69, .63), powder);
	color *= mix(shade, vec3(1.0), visible);
	// The warm floor and wall return light to downward-facing folds.
	float bounce = (1.0 - smoothstep(-.72, .55, n.y)) * (.32 + .68 * occlusion);
	color += vec3(.057, .034, .011) * bounce * (.4 + base.r);
	color = max(color, vec3(0.0));
	ALBEDO = OUTPUT_IS_SRGB ? color : pow((color + 0.055) / 1.055, vec3(2.4));
}
