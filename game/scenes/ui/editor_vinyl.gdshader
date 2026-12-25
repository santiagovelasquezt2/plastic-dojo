shader_type spatial;
render_mode unshaded;

uniform vec4 pigment : source_color = vec4(1.0);
uniform sampler2D artwork : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec2 artwork_scale = vec2(1.0);
uniform float gloss = 0.45;
uniform bool bare_head = false;
uniform bool portrait = false;
uniform bool loose_part = false; // grid icons other than heads: softer key, dimmer glints

// The case has a cool strip light down each side. The loose parts are
// photographed separately under a smaller, harder key from above left.
void fragment() {
	vec3 base = pigment.rgb * texture(artwork, UV * artwork_scale).rgb;
	if (!OUTPUT_IS_SRGB) {
		base = 1.055 * pow(base, vec3(1.0 / 2.4)) - 0.055;
	}
	vec3 n = normalize(NORMAL);
	float key = dot(n, normalize(vec3(-0.46, 0.71, 0.64)));
	float diffuse = portrait ? 0.39 + 0.78 * key : 0.52 + 0.58 * key;
	if (loose_part) {
		diffuse = 0.40 + 0.52 * key;
	}
	float shine = loose_part ? 0.42 * gloss : gloss;
	vec3 color = base * max(0.19, diffuse);
	float rim = smoothstep(0.72, 1.02, abs(n.x) + 0.20 * n.y);
	vec2 strip = (n.xy - vec2(-0.32, 0.4)) / vec2(0.115, 0.19);
	float glint = exp(-dot(strip, strip));
	glint += 0.7 * pow(max(0.0, dot(n, normalize(vec3(0.42, 0.53, 0.77)))), 88.0);
	glint += 0.44 * pow(max(0.0, dot(n, normalize(vec3(-0.28, 0.82, 0.5)))), 54.0);
	color += shine * (vec3(0.77, 0.86, 1.0) * rim * rim + glint);
	// The original head mesh has baked occlusion from the fringe.
	float ao = bare_head ? mix(1.0, COLOR.r, smoothstep(0.34, 0.5, UV.y)) : COLOR.r;
	color *= mix(vec3(0.30, 0.23, 0.19), vec3(1.0), ao);
	color = clamp(color, 0.0, 1.0);
	ALBEDO = OUTPUT_IS_SRGB ? color : pow((color + 0.055) / 1.055, vec3(2.4));
}
