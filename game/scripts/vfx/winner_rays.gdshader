shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;

uniform float phase;
// Warm golden light, kept under the display ceiling so the pale sky keeps
// its colour instead of clipping to flat white behind the burst.
uniform vec3 ray_color : source_color = vec3(1.0, 0.84, 0.32);
uniform float peak = 0.92;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear;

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
	// Soft golden spokes over a faint ambient wash, never a hard zebra edge.
	float ray = smoothstep(-.55, .38, spokes);
	float inner = smoothstep(.055, .145, r);
	float edge = 1. - smoothstep(.27, .505, r);
	float shape = (.05 + .21 * ray) * inner * edge;
	// Add only the light that still fits below the ceiling. The dark fence
	// receives the full golden ray; the bright sky only warms slightly.
	vec3 behind = texture(screen_texture, SCREEN_UV).rgb;
	vec3 room = max(vec3(0.), vec3(peak) - behind);
	vec3 light = min(ray_color * shape, room);
	ALBEDO = light / max(shape, .001);
	ALPHA = shape;
}
