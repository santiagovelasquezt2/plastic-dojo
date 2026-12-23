shader_type spatial;
render_mode cull_disabled;

uniform sampler2D scales : source_color, filter_linear_mipmap;
uniform sampler2D finish : filter_linear_mipmap;
uniform float bend;
uniform bool held;
uniform float fill = 0.0;

// Bend around the narrow wrist. Both the fork and cheek lag the turn.
// The arc preserves length along the spine, including on the return stroke.
void vertex() {
	float distance = (VERTEX.x + .285) * (held ? 1.17 : 1.0);
	if (held) {
		VERTEX.yz *= 1.34;
	}
	float angle = bend * distance;
	float half_angle = .5 * angle;
	float chord = distance * (1.0 - half_angle * half_angle / 6.0);
	mat2 turn = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle)));
	VERTEX.xy = vec2(-.285, 0.) + vec2(cos(half_angle), sin(half_angle)) * chord
		+ turn * vec2(0., VERTEX.y);
	NORMAL.xy = turn * NORMAL.xy;
}

void fragment() {
	ALBEDO = texture(scales, UV).rgb * COLOR.rgb;
	if (held) {
		float green = smoothstep(0.0, .06, ALBEDO.g - ALBEDO.r);
		ALBEDO = mix(ALBEDO, vec3(.08, .78, .105) * (.52 + ALBEDO.g), green);
		EMISSION = ALBEDO * .36;
	} else {
		EMISSION = ALBEDO * fill;
	}
	ROUGHNESS = texture(finish, UV).g;
}
