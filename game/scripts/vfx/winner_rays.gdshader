shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;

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
	// Gear the 78 degree/s match clock down to 24 degrees/s clockwise.
	float spokes = cos(24. * (atan(p.y, p.x) - phase * (24. / 78.)));
	float ray = smoothstep(-.32, .46, spokes) * smoothstep(.056, .16, r);
	float edge = 1. - smoothstep(.26, .49, r);
	ALPHA = (.11 + .48 * ray) * edge;
	ALBEDO = vec3(1., .92, .35);
}
