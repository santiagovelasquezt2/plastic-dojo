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
	float sides = smoothstep(2.8, 4.4, abs(local.x));
	float foreground = smoothstep(0.4, 4.6, local.z);
	float frame = sides * smoothstep(0.56, 1.62, far_side);
	// CoC radii at 360 lines. Keep the fighters and the advancing hand
	// readable. The low flower bed goes soft before the upper casting.
	float low = 1.0 - smoothstep(1.05, 2.7, local.y);
	float flowers = smoothstep(0.38, 0.86, far_side) * (1.0 - smoothstep(1.24, 1.62, far_side));
	float casting = smoothstep(0.41, 1.74, far_side);
	float r = 1.02 + 0.19 * casting + 1.39 * low * flowers;
	float banks = smoothstep(2.65, 6.6, far_side);
	// The outcrop and its lantern project in front of the more distant
	// trunk and carving. Keep the cap as soft as the underlying stone.
	float outcrop = 1.0 - smoothstep(1.95, 2.48, far_side);
	float edge_blur = frame * (1.48 + 2.62 * max(outcrop, 0.62 * low)) * (1.0 - banks);
	r += edge_blur + 2.02 * banks;
	r += 4.65 * foreground;
	// Keep the returning roof corners visible while the risers dissolve.
	float roof = smoothstep(7.2, 9.2, far_side) * (1.0 - smoothstep(11.5, 14.0, far_side));
	r -= 0.98 * roof * smoothstep(4.3, 6.2, local.y);
	r += 0.72 * smoothstep(13.0, 17.5, far_side);

	vec2 radius = vec2(1.018 * VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, 1.0) * r / 360.0;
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
