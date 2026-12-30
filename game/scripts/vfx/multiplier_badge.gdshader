shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never, shadows_disabled, blend_premul_alpha,
		skip_vertex_transform;
// Mixes in display space, as the reference does. A linear mix fades too late, and its
// glow is too weak over a bright sky.

uniform sampler2D ink : hint_default_transparent, filter_linear_mipmap, repeat_disable;
/// Red is the outline, green is the face.
uniform sampler2D mask : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform sampler2D behind : hint_screen_texture, filter_linear, repeat_disable;
/// One digit height in UV.
uniform vec2 em;
/// The bloom: a tight and a wide light from the outline, one between them from the face.
uniform vec3 near_light;
uniform vec3 face_light;
uniform vec3 wide_light;
instance uniform float opacity = 0.0;
/// Width of the flash quad in metres.
uniform float span = 1.0;
/// Progress of the award flash. Below zero there is no flash.
instance uniform float flash = -1.0;

vec3 to_display(vec3 c) {
	return mix(1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, c * 12.92, lessThan(c, vec3(0.0031308)));
}

vec3 to_light(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

vec2 blur(vec2 uv, float reach, float lod) {
	vec2 sum = vec2(0.0);
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			sum += exp2(-float(abs(x) + abs(y)))
					* textureLod(mask, uv + vec2(ivec2(x, y)) * em * reach, lod).rg;
		}
	}
	return sum / 4.0;
}

void vertex() {
	// One percent nearer to the camera, at the same place in the picture. A close camera
	// shows the chest and the head in front of the badge. A far camera shows the flash in
	// front of the chest.
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * 0.99;
}

void fragment() {
	vec4 label = texture(ink, UV) * opacity;
	vec3 under = clamp(texture(behind, SCREEN_UV).rgb, 0.0, 1.0);
	vec3 seen = OUTPUT_IS_SRGB ? under : to_display(under);
	// The bloom goes out before the letters.
	vec3 light = label.rgb + opacity * opacity * (blur(UV, 0.15, 1.5).r * near_light
			+ blur(UV, 0.35, 2.8).g * face_light + blur(UV, 0.71, 4.0).r * wide_light);
	// A bright scene shines through the letters. The outline is lilac over the sky and
	// violet over leaves.
	light += label.a * 0.5 * max(seen - 0.4, 0.0);
	if (flash >= 0.0) {
		// A flat disc that goes out before its core.
		float r = length(UV - 0.5) * span;
		float left = 1.0 - flash;
		float core = exp(-r * r / 0.024);
		float disc = smoothstep(0.39, 0.33, r + 0.03 * flash) * left * mix(0.9 - 0.75 * flash, 1.0 + 0.25 * flash, core);
		float halo = 0.5 * left * left * exp(-max(r - 0.36, 0.0) / 0.17) * smoothstep(0.5 * span, 0.3 * span, r);
		light += max(disc, halo) * mix(vec3(1.0, 0.68, 0.27), vec3(1.0, 0.8, 0.52), smoothstep(0.5, 0.3, r));
	}
	if (OUTPUT_IS_SRGB) {
		ALPHA = label.a;
		ALBEDO = min(light, 1.0);
	} else {
		vec3 shown = to_light(min(seen * (1.0 - label.a) + light, 1.0));
		// A dark ink needs more cover here than in display space.
		vec3 cover = 1.0 - (shown + 0.0001) / (under + 0.0001);
		ALPHA = max(label.a, max(cover.r, max(cover.g, cover.b)));
		ALBEDO = max(shown - under * (1.0 - ALPHA), 0.0);
	}
}
