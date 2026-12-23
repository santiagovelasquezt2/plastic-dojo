shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

uniform float phase;

void vertex() {
	// Fill the view, keeping the quad's depth just behind the fighter.
	vec4 center = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(0., 0., 0., 1.);
	POSITION = vec4(VERTEX.xy * center.w, center.zw);
}

void fragment() {
	vec2 p = SCREEN_UV - vec2(.5, .45);
	p.x *= VIEWPORT_SIZE.x / VIEWPORT_SIZE.y;
	float r = length(p);
	float edge = smoothstep(.21, .65, r);
	float spokes = cos(24. * (atan(p.y, p.x) - phase));
	float ray = smoothstep(-.12, .12, spokes) * smoothstep(.055, .15, r);
	float gold = ray * .66 + .10;
	float shade = .94 * edge;
	ALPHA = mix(gold, 1., shade);
	ALBEDO = mix(vec3(1., .46, .08), vec3(1., .88, .19), ray) *
		gold * (1. - shade) / ALPHA;
}
