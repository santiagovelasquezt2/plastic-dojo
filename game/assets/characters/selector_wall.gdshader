shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform int slots = 1;

float rounded_box(vec2 p, vec2 half_size, float radius) {
	vec2 q = abs(p) - half_size + radius;
	return min(max(q.x, q.y), 0.0) + length(max(q, vec2(0.0))) - radius;
}

// The shallow recess receives a very soft shadow behind each toy.
// Approximate the head, shoulders and lower body with overlapping ellipses.
float penumbra(vec2 offset, vec2 extent) {
	vec2 q = offset / extent;
	return exp(-dot(q, q));
}

float wall_shadow(vec2 p, int slot) {
	float hair_width = slot == 1 ? 56.0 : (slot == 2 ? 48.0 : 42.0);
	float head = penumbra(p - vec2(0., 103.), vec2(hair_width, 61.));
	float body = penumbra(p - vec2(0., 218.), vec2(60., 88.));
	float leg_width = slot == 2 ? 42. : 54.;
	float legs = penumbra(p - vec2(0., 337.), vec2(leg_width, 93.));
	float feet = penumbra(vec2(abs(p.x) - 32., p.y - 411.), vec2(30., 28.));
	return (slot == 3 ? .027 : .057) * head + .093 * body + .057 * legs + .021 * feet;
}

void fragment() {
	vec2 p = (SCREEN_UV - 0.5) * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0) * 450.0;
	p.y += 225.0;
	p.x += 160.0 * float(slots);
	int slot = int(floor(p.x / 320.0));
	p.x = mod(p.x, 320.0) - 156.0;
	float d = rounded_box(p - vec2(.85, 247.43), vec2(114.84, 229.0), 17.0);
	float depth = smoothstep(30.0, 403.0, p.y);
	vec3 gold = vec3(.998, .983 - .197 * depth, .087 - .061 * depth);
	gold.g -= (.092 - .076 * depth) * smoothstep(135.0, 149.0, -p.x);
	gold.g += (.027 + .095 * depth) * exp(-pow(abs(p.x+136.0)/6.0, 2.0));
	// The far side of the moulding has a broader, offset amber edge.
	float far_side = smoothstep(48., 106., p.x);
	gold.g -= (0.188 * depth + 0.015) * exp(-abs(d - 7. * far_side)/7.1);
	gold += vec3(.0,.021,.02) * (1. - smoothstep(10., 18., p.y));
	gold.gb += vec2(.018, .013) * depth;
	vec3 recess = vec3(.996, .833 + .063 * smoothstep(43.0, 276.0, p.y), .041 + .006 * depth);
	recess.g += .016 * exp(-pow(abs(p.y - 176.) / 72., 2.));
	recess.gb += vec2(.015, .011) * exp(-pow(abs(p.y - 315.) / 82., 2.));
	recess.g -= 0.012 * exp(-abs(d + 12.0) / 31.0);
	recess.g += 0.038 * exp(-abs(d)/18.0);
	recess.gb += vec2(.008, .005) * exp(-abs(d + 14.0)/17.0);
	float shade = wall_shadow(p - vec2(4., 0.), slot);
	recess -= vec3(.011, 1., .143) * shade;
	vec3 c = mix(recess, gold, smoothstep(-1.96, 1.12, d));
	c -= vec3(.09, .156 + .021 * depth, .068) * exp(-abs(d + .03)/1.76) * (1.0 - .84 * smoothstep(0., 64., p.x));
	c += vec3(0.0, 0.036, 0.047) * exp(-abs(d + 3.0) / 2.0);
	c -= vec3(.012, 0.054, 0.03) * exp(-abs(d - 18.0) / 6.8);
	c += vec3(0.0, 0.005, 0.004) * sin(0.073*p.x+0.2*sin(p.y*0.04));
	// Recessed rocker and red arrows along the clipped lower edge of the slot.
	vec2 q = p - vec2(.27, 441.94);
	float track = rounded_box(q, vec2(77.0, 11.0), 9.5);
	c += vec3(0.0, 0.105, 0.46) * exp(-abs(track)/1.8);
	c.g += 0.035 * (1.0 - smoothstep(-2.0, 0.0, track));
	float arrow = max(88.0-abs(q.x), abs(q.x)-100.0+1.28*abs(q.y));
	float offset = slot == 3 ? -28.0 : (slot == 2 ? 50.0 : (slot == 1 ? 1.0 : 30.0));
	float knob = rounded_box(q + vec2(offset, 0.0), vec2(18.0, 9.0), 9.0);
	c.g -= 0.14 * exp(-abs(knob - 2.4)/1.8);
	c.g -= 0.07 * exp(-abs(track + 2.0)/1.4);
	float button = min(arrow, knob);
	c = mix(c, vec3(1.0, 0.984, 0.57), 1.0 - smoothstep(0.8, 3.7, button));
	vec3 red = mix(vec3(1.0, 0.0, 0.27), vec3(0.74, 0.0, 0.23), smoothstep(-5.0, 7.0, q.y));
	red += vec3(0.08, 0.28, 0.24) * exp(-abs(q.y+6.0)/1.8);
	// A curved reflection follows the upper bevel of the slider.
	vec2 lens = vec2((q.x + offset) / 15.0, (q.y + 5.0) / 2.85);
	lens.y += .76 * lens.x * lens.x;
	red += vec3(.24, .48, .56) * exp(-dot(lens, lens)) * smoothstep(0., 2., -knob);
	red *= 0.76 + 0.24 * smoothstep(-1.0, 4.5, -button);
	c = mix(c, red, 1.0 - smoothstep(-1.1, 1.2, button));
	ALBEDO = OUTPUT_IS_SRGB ? c : pow((c + 0.055) / 1.055, vec3(2.4));
}
