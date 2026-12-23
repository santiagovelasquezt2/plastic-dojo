shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D scene : hint_screen_texture, filter_linear_mipmap, repeat_disable;

void fragment() {
	vec2 uv = SCREEN_UV;
	float lod = max(0.0, log2(1.0 / (360.0 * SCREEN_PIXEL_SIZE.y)));
	vec2 pixel = exp2(lod) * SCREEN_PIXEL_SIZE;
	vec2 p = uv * 2.0 - 1.0;
	float edge = smoothstep(0.54, 1.36, length(p));
	vec3 focused = textureLod(scene, uv, 0.0).rgb;
	vec3 scatter = textureLod(scene, uv, lod + 1.1).rgb;
	vec3 bloom = vec3(0.0);
	vec3 halo = vec3(0.0);
	// Two lobes of scattered light. A blue-weighted broad lobe lets
	// daylight travel farther over the stone than the bronze reflections.
	for (int i = 0; i < 4; i++) {
		vec2 d = vec2(float(i % 2) - 0.5, float(i / 2) - 0.5);
		bloom += 0.25 * textureLod(scene, uv + 5.0 * pixel * d, lod + 2.45).rgb;
		halo += 0.25 * textureLod(scene, uv + 17.0 * pixel * d, lod + 4.28).rgb;
	}
	float sky = smoothstep(0.145, 0.73, halo.b);
	vec3 color = mix(focused, scatter, 0.265 + 0.20 * edge + 0.025 * sky);
	color = mix(color, bloom, 0.048 + 0.054 * edge);
	color += max(bloom - color, vec3(0.0)) * 0.12;
	// Preserve the broad penumbra on the sky side of the contour, too.
	vec3 spill = max(halo - vec3(0.16), vec3(0.0));
	color += spill * (0.078 + 0.18 * sky) * (1.0 - color);
	color += (halo - focused) * 0.235 * sky;
	color += vec3(0.041, 0.041, 0.038) * (1.0 - smoothstep(0.0, 0.24, color.g));
	color *= 1.0 - edge * mix(0.18, 0.055, sky);
	color *= 1.0 - (0.12 + 0.18 * p.x * p.x) * smoothstep(0.87, 1.02, uv.y);
	// Stable luminance dither keeps the long gradients from banding.
	vec2 cell = floor(uv / pixel);
	vec3 seed = fract(cell.xyx * vec3(0.1031, 0.1030, 0.0973));
	seed += dot(seed, seed.yzx + 33.33);
	float grain = fract((seed.x + seed.y) * seed.z) - 0.5;
	color += grain * (0.008 + 0.007 * smoothstep(0.04, 0.17, color.g));
	COLOR = vec4(color, 1.0);
}
