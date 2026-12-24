shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;

uniform float phase;
// Bold console-style yellow-and-black radial starburst behind the winner so the
// spokes read crisply even over bright skies (Windmill, Glade).
uniform vec3 ray_color : source_color = vec3(0.96, 0.90, 0.19);
uniform vec3 gap_color : source_color = vec3(0.05, 0.035, 0.01);

void vertex() {
	// Fill the view, keeping the quad's depth just behind the fighter.
	vec4 center = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(0., 0., 0., 1.);
	POSITION = vec4(VERTEX.xy * center.w, center.zw);
}

void fragment() {
	vec2 p = SCREEN_UV - vec2(.5, .49);
	p.x *= VIEWPORT_SIZE.x / VIEWPORT_SIZE.y;
	float r = length(p);
	// Gear the 78 degree/s match clock down to 24 degrees/s clockwise.
	float spokes = cos(24. * (atan(p.y, p.x) - phase * (24. / 78.)));
	float ray = smoothstep(-.16, .24, spokes);
	float inner = smoothstep(.03, .11, r);
	float fade_out = 1. - smoothstep(.32, .56, r);
	float dark_alpha = .86 * (1. - smoothstep(.36, .64, r));
	// Warm compact core halo behind the torso, radiating out into yellow spokes.
	float core = exp(-r * r * 62.) * .65;
	float spoke_mix = clamp(ray * inner + core * (1. - ray * inner), 0., 1.);
	vec3 col = mix(gap_color, ray_color, spoke_mix);
	float a = clamp(max(dark_alpha, (ray * inner * .92 + core) * fade_out), 0., 1.);
	ALBEDO = col;
	ALPHA = a;
}
