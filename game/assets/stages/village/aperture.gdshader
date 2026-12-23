shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, depth_test_disabled;

uniform sampler2D scene : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform mat4 world_to_stage;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float z = mix(CLIP_SPACE_FAR, 1.0, textureLod(depth, uv, 0.0).r);
	vec4 view = INV_PROJECTION_MATRIX * vec4(uv * 2.0 - 1.0, z, 1.0);
	vec3 local = (world_to_stage * INV_VIEW_MATRIX * (view / view.w)).xyz;
	float far_side = -local.z;
	float sides = smoothstep(2.3, 4.6, abs(local.x));
	float foreground = smoothstep(0.4, 4.6, local.z);
	float frame = sides * smoothstep(0.27, 1.7, far_side);
	// Radii in the 360-line active image. Keep a narrow focus band through
	// the cast metal and petals, with the gate and banks falling behind it.
	float distance_blur = smoothstep(2.6, 7.0, far_side);
	float r = 1.06 + max(2.20 * frame, 2.49 * distance_blur);
	r += 4.3 * foreground;
	// The high pavilion retains readable tile edges through the haze.
	r -= 1.23 * smoothstep(7.2, 9.5, far_side) * (1.0 - smoothstep(12.0, 14.0, far_side));
	r += 0.94 * smoothstep(0.36, 0.83, far_side) * (1.0 - smoothstep(1.17, 1.47, far_side));

	vec2 radius = vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, 1.0) * r / 360.0;
	vec2 dir = vec2(1.0, 0.0);
	mat2 turn = mat2(vec2(-0.737369, 0.675490), vec2(-0.675490, -0.737369));
	vec3 disk = vec3(0.0);
	float total = 0.0;
	float scale = length(MODEL_MATRIX[0].xyz);
	// Occlusion-aware aperture gather in Compatibility. Allow some
	// transmission at silhouettes but protect objects on the fight plane.
	for (int i = 0; i < 24; i++) {
		float t = (float(i) + 0.5) / 24.0;
		vec2 tap = uv + radius * dir * sqrt(t);
		float tz = mix(CLIP_SPACE_FAR, 1.0, textureLod(depth, tap, 0.0).r);
		float tw = INV_PROJECTION_MATRIX[2].w * tz + INV_PROJECTION_MATRIX[3].w;
		float offset = (1.0 / view.w - 1.0 / tw) / scale;
		float protect = 1.0 - smoothstep(0.3, 2.1, abs(far_side - offset));
		float weight = (1.0 - 0.49 * t * t) * (1.0 - (0.2 + 0.5 * protect) * smoothstep(0.5, 2.3, offset));
		disk += textureLod(scene, tap, 0.0).rgb * weight;
		total += weight;
		dir = turn * dir;
	}
	ALBEDO = disk / total;
}
