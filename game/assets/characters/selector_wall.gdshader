shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform int slots = 1;

float rounded_box(vec2 p, vec2 half_size, float radius) {
	vec2 q = abs(p) - half_size + radius;
	return min(max(q.x, q.y), 0.0) + length(max(q, vec2(0.0))) - radius;
}

void fragment() {
	vec2 p = (SCREEN_UV - 0.5) * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0) * 450.0;
	p.y += 225.0;
	p.x += 160.0 * float(slots);
	int slot = int(floor(p.x / 320.0));
	p.x = mod(p.x, 320.0) - 157.0;
	float d = rounded_box(p - vec2(0.0, 247.0), vec2(115.0, 229.0), 18.0);
	float depth = smoothstep(30.0, 403.0, p.y);
	vec3 gold = vec3(1.0, 0.968 - 0.216 * depth, 0.064);
	gold.g += 0.155 * exp(-pow(abs(abs(p.x)-140.0)/9.0, 2.0));
	gold.g -= (0.17 * depth + 0.04) * exp(-abs(d)/12.0);
	vec3 recess = vec3(1.0, 0.82 + 0.064 * smoothstep(30.0, 290.0, p.y), 0.024);
	recess.g += 0.045 * exp(-abs(d)/22.0);
	vec3 c = mix(recess, gold, smoothstep(-2.0, 2.0, d));
	c -= vec3(0.05, 0.14, 0.05) * exp(-abs(d + 0.5)/1.65);
	c += vec3(0.0, 0.065, 0.104) * exp(-abs(d + 3.0) / 3.0);
	c -= vec3(0.0, 0.043, 0.03) * exp(-abs(d - 18.0) / 6.8);
	c += vec3(0.0, 0.017, 0.013) * sin(0.073*p.x+0.2*sin(p.y*0.04));
	// Recessed rocker and red arrows along the clipped lower edge of the slot.
	vec2 q = p - vec2(0.0, 441.0);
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
	vec3 red = mix(vec3(1.0, 0.0, 0.27), vec3(0.65, 0.0, 0.17), smoothstep(-5.0, 7.0, q.y));
	red += vec3(0.08, 0.28, 0.24) * exp(-abs(q.y+6.0)/1.8);
	red *= 0.76 + 0.24 * smoothstep(-1.0, 4.5, -button);
	c = mix(c, red, 1.0 - smoothstep(-1.1, 1.2, button));
	ALBEDO = OUTPUT_IS_SRGB ? c : pow((c + 0.055) / 1.055, vec3(2.4));
}
