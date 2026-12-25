shader_type spatial;
render_mode unshaded;

uniform vec4 pigment : source_color = vec4(1.0);
uniform sampler2D print_map : source_color, hint_default_white, filter_linear_mipmap;
uniform float finish;
// Bare hands and gloves are matte, with dark grooves between the fingers.
uniform float matte : hint_range(0.0, 1.0) = 0.0;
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
	bool straw = UV.x > 13.5 && UV.x < 15.5;
	vec2 paint_uv = straw ? UV - vec2(14., 0.) : UV;
	vec3 base = pigment.rgb * texture(print_map, paint_uv).rgb;
	if (!OUTPUT_IS_SRGB) {
		base = display_rgb(base);
	}
	vec2 ripple = vec2(texture(surface_grain, UV * 0.42).r,
			texture(surface_grain, UV.yx * 0.42).r) - 0.5;
	// The smaller tooling marks scatter the softbox. The larger patches
	// break up both the paint and the gloss along the moulded planes.
	float fleck = texture(surface_grain, UV * vec2(.265, .136)).r - .5;
	float rough = texture(surface_grain, UV * vec2(.101, .068)).r - .5;
	base *= 1.0 + (1.01 * fleck + .71 * rough) * (1. - .42 * COLOR.b) * (1. - .8 * matte);
	vec3 n = normalize(NORMAL + vec3(ripple, 0.0) * mix(1.31, .54, COLOR.b) * (1. - .85 * matte));
	if (straw) {
		vec2 relief = .69 * reed_slope(print_map, paint_uv);
		n = normalize(n + vec3(relief, 0.0));
		rough += relief.y;
	}
	float occlusion = mix(pow(COLOR.r, 1.079), smoothstep(.08, .92, COLOR.r), matte);
	float key = dot(n, normalize(vec3(0.54, 0.42, 0.76)));
	// Blender stores cavity, softbox visibility and makeup coverage in RGB.
	float visible = COLOR.g;
	float powder = COLOR.b;
	float diffuse = 0.45 + 0.59 * key + 0.09 * n.z;
	diffuse = mix(diffuse, 0.47 + 0.53 * key + 0.074 * n.z, powder);
	vec3 color = base * diffuse * mix(vec3(1.025, 0.978, 0.95),
			vec3(1.026, .975, .96), powder);
	// Matte hands fall softly from the upper right to a deep brown.
	color = mix(color, base * mix(vec3(.4, .2, .09), vec3(.97, .94, .92), smoothstep(-.6, 1.0, key)), matte);
	color *= mix(vec3(1.), mix(vec3(.55, .32, .16), vec3(1.), smoothstep(.02, .55, n.z)), matte);
	color += vec3(.074, .018, .009) * (1.0 - smoothstep(-.32, .52, key)) * base.r * (1. - matte);
	// Broad warm reflection from the yellow recess, thin white kicker at right.
	float fresnel = pow(1.0 - max(n.z, 0.0), 3.0) * (1. - .85 * matte);
	color += fresnel * vec3(0.51, 0.38, 0.128);
	float kicker = smoothstep(0.732, 1.04, n.x + n.y * 0.16);
	color += vec3(.93, .89, .82) * kicker * kicker * (1.0 - .72 * powder) * (1. - .8 * matte);
	float local_finish = finish + .71 * rough;
	float satin = 1.0 - smoothstep(.36, .63, local_finish);
	float lacquer = 1.0 - smoothstep(.32, .53, local_finish);
	// Separate the dim, wide reflection of the studio from the sharp
	// white core of the clearcoat. Narrow highlights survive on dark dyes.
	float shine = mix(.038, .41, satin) + .09 * lacquer;
	// The dark dye shows the narrow side strip along smooth vertical folds.
	float dark = 1. - smoothstep(.065, .16, base.r);
	float side_strip = exp(-pow(abs(n.x - .339) / .044, 2.)) * exp(-pow(abs(n.y) / .104, 2.));
	color += dark * vec3(.112, .091, .066) * side_strip * (1. - matte);
	vec2 strip = (n.xy - vec2(.15, .26)) / vec2(.073, .154);
	vec2 side = (vec2(abs(n.x), n.y) - vec2(.49, .05)) / vec2(.052, .129);
	float glint = .51 * exp(-dot(strip, strip));
	glint += .46 * pow(max(dot(n, normalize(vec3(.20, .54, .86))), 0.), 92.);
	glint += .36 * pow(max(dot(n, normalize(vec3(-.54, .4, .75))), 0.), 113.);
	glint += .09 * pow(max(dot(n, normalize(vec3(.38, -.08, .93))), 0.), 61.);
	float clearcoat = pow(max(dot(n, normalize(vec3(.21,.21,.96))),0.), 382.);
	clearcoat += .69 * pow(max(dot(n, normalize(vec3(.12,.56,.82))),0.), 324.);
	clearcoat += .85 * exp(-dot(side, side));
	vec2 vertical = (n.xy - vec2(.31, -.05)) / vec2(.061, .142);
	clearcoat += .74 * exp(-dot(vertical, vertical));
	glint += clearcoat * lacquer * .9;
	// Extra UV islands retain the parent hair and hat materials when
	// swapped in the editor. The fringe reflects a strip across the comb,
	// while the thin lacquered lip catches the centre of the softbox.
	if (UV.x > 19.5) {
		float edge = exp(-pow(abs(n.x - .12) / .46, 2.));
		glint = .11 * glint + 1.38 * edge;
	} else if (UV.x > 17.5) {
		// The crown catches a fine rim on its way up from the part.
		float rim = exp(-pow(abs(n.z - .216) / .106, 2.));
		glint += 1.16 * rim * smoothstep(.14, .63, n.x + .57 * n.y);
		glint += .14 * pow(max(n.y, 0.), 7.) * smoothstep(-.46, .31, n.x);
	} else if (UV.x > 15.5) {
		// Polished top of the dark bun, with a warm bounce at the part.
		float edge = exp(-pow(abs(UV.y - .257) / .092, 2.));
		glint = .24 * glint + 1.11 * edge * max(n.y, 0.);
		color += vec3(.093, .031, .009) * max(n.y, 0.);
	} else if (straw) {
		// The sloping straw catches one broad reflection above the rim.
		float sweep = pow(max(dot(n, normalize(vec3(.24, .836, .491))), 0.), 36.);
		glint = .34 * glint + .098 * sweep * (1. - smoothstep(.32, .51, UV.y));
	} else if (UV.x > 11.5) {
		// Grazing light along the high golden sweep and the curled lip.
		float crown = exp(-pow(abs(UV.y - .128) / .078, 2.));
		float thread = .77 + .15 * cos(133. * UV.x + 21. * UV.y) + .08 * sin(266. * UV.x + 32. * UV.y);
		glint *= .31;
		color *= vec3(1., .996, .982) * (1. + .033 * sin(198. * UV.x + 41. * UV.y));
		float sweep = (UV.x - 12.5) + .25 * UV.y;
		float ridge = exp(-pow(abs(sweep - .045) / .0051, 2.));
		float lock = exp(-pow(abs(sweep - .13) / .006, 2.));
		glint += (.67 * ridge + .72 * lock) * thread * max(n.z, 0.);
		color *= 1. - .41 * exp(-pow(abs(UV.y - .821) / .082, 2.));
		color += vec3(.066, .044, .017) * smoothstep(.17, .37, UV.y) * max(-n.x, 0.);
		glint += .91 * crown * thread * max(n.y, 0.);
		glint += .44 * thread * exp(-pow(abs(n.x + .51) / .073, 2.)) * max(n.y, 0.);
	} else if (UV.x > 9.5) {
		// A narrow ring of reflected light above the stepped cap.
		float ring = exp(-pow(abs(UV.y - .54) / .164, 2.));
		glint = .21 * glint + .57 * ring * exp(-pow(abs(n.x - .09) / .32, 2.));
	} else if (UV.x > 7.5) {
		// The blonde coil turns over the crown into a shaded undercut.
		float turn = smoothstep(.28, .68, UV.y);
		color *= 1. - .55 * turn;
		color *= vec3(1.01, .91, .78);
		glint = glint * .22 + .42 * smoothstep(.68, .98, n.y);
		glint += .16 * exp(-pow(abs(UV.y - .21) / .063, 2.)) * max(n.y, 0.);
	} else if (UV.x > 5.5) {
		// Short, broken highlights on the high roll, strongest in front.
		float u = UV.x - 6.5;
		float flute = pow(.5 + .5 * cos(196. * u + .78 * sin(83. * u) + .28 * sin(42. * UV.y)), 2.35);
		float roll = exp(-pow(abs(n.y - .49) / .098, 2.)) * flute;
		roll *= .88 + .18 * sin(65. * u);
		float arch = .247 + .018 * cos(28. * u);
		glint = .22 * glint + 3.11 * roll * pow(max(n.z, 0.), 5.19);
		glint += 1.04 * exp(-pow(abs(UV.y - arch) / .024, 2.)) * max(n.y, 0.);
	} else if (UV.x > 3.5) {
		float comb = UV.x - 4.0 - .22 * UV.y * UV.y;
		float strand = .61 + .24 * cos(346.0 * comb) + .15 * sin(197.0 * comb);
		vec2 band = vec2((n.x - .158) / .14, (n.y - .13 - .43 * n.x) / .18);
		vec2 lower_band = vec2((n.x - .23) / .29, (n.y + .56 - .69 * n.x) / .09);
		float anisotropy = exp(-dot(band, band)) * strand * max(n.z, 0.0);
		// The overhead light breaks along the diagonal tips above the eyes.
		vec2 part = (UV - vec2(4.424, .381)) / vec2(.039, .097);
		glint = glint * .052 + .72 * anisotropy * exp(-pow(abs(UV.x - 4.475) / .074, 2.));
		glint += 1.04 * exp(-dot(part, part)) * strand * max(0., n.z);
		float seam = .042 + .017 * sin(7.7 * UV.x);
		glint += 1.15 * exp(-pow(abs(UV.y - seam) / .014, 2.)) * max(n.y, 0.) * (.45 + strand);
		glint += 1.26 * exp(-dot(lower_band, lower_band)) * strand * strand;
		glint += .83 * strand * exp(-pow(abs(UV.y - .731) / .048, 2.))
				* exp(-pow(abs(UV.x - 4.52) / .086, 2.));
	} else if (UV.x > 1.5) {
		float highlight = exp(-pow(abs(n.x - .114) / .227, 2.0));
		float polish = exp(-pow(abs(UV.y - .622) / .436, 2.));
		highlight *= .46 + .61 * polish;
		color += vec3(.54, .601, .79) * highlight * (.88 + .12 * cos(119. * UV.x));
		glint *= .11;
	}
	// Preserve the iris paint in the latitude band around the lids.
	float eye = exp(-pow(abs(UV.y - .564) / .066, 2.0));
	// One broad, dim reflection along the finger crests.
	glint = mix(glint, .52 * pow(max(dot(n, normalize(vec3(.22, .5, .84))), 0.), 14.) * occlusion, matte);
	shine = mix(shine, .41, matte);
	glint *= mix(.24, 1., visible);
	// Soft shoulder on the porcelain finish prevents a clipped forehead.
	// A short reflection on the brow plane and below each squint.
	vec2 brow = (n.xy - vec2(.136, .159)) / vec2(.107, .104);
	vec2 cheek = (n.xy - vec2(.331, .143)) / vec2(.082, .078);
	float porcelain = .181 * (1.0 - exp(-1.61 * glint)) * (1.0 - .92 * eye);
	porcelain += (.161 * exp(-dot(brow, brow)) + .156 * exp(-dot(cheek, cheek))) * (1. - eye);
	// The convex forehead faces the softbox. Its reflected edge stays
	// distinct from the satin plane immediately above the eyes.
	vec2 reflection = (UV - vec2(.516, .32)) / vec2(.024, .081);
	porcelain += .118 * exp(-pow(dot(reflection, reflection), 1.65)) * max(n.z, 0.);
	color.gb *= 1. - .016 * powder * (1. - eye);
	color += vec3(1., .987, .971) * mix(shine * glint, porcelain, powder);
	color += vec3(.079, .068, .052) * smoothstep(.18, .96, n.y) * (1. - .7 * matte);
	color *= mix(mix(vec3(.421, .236, .16), vec3(.2, .09, .04), matte), vec3(1.), mix(occlusion, 1., powder * .41));
	vec3 shade = mix(vec3(.64, .48, .39), vec3(.82, .664, .61), powder);
	color *= mix(shade, vec3(1.0), visible);
	// The warm floor and wall return light to downward-facing folds.
	float bounce = (1.0 - smoothstep(-.72, .55, n.y)) * (.32 + .68 * occlusion) * (1. - .8 * matte);
	color += vec3(.057, .034, .011) * bounce * (.4 + base.r);
	vec3 excess = max(color - .84, vec3(0.));
	color += powder * (.16 * (1. - exp(-excess * 6.25)) - excess);
	color = max(color, vec3(0.));
	ALBEDO = OUTPUT_IS_SRGB ? color : pow((color + 0.055) / 1.055, vec3(2.4));
}
