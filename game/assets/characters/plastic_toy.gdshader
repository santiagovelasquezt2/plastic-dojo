shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 pigment : source_color = vec4(1.0);
uniform sampler2D print_map : source_color, hint_default_white, filter_linear_mipmap;
uniform sampler2D surface_grain : filter_linear_mipmap, repeat_enable;
uniform float finish : hint_range(0.0, 1.0) = 0.42;

// Bare hands and gloves are matte, with dark grooves between the fingers.
uniform float matte : hint_range(0.0, 1.0) = 0.0;
uniform float match_fill : hint_range(0.0, 1.0) = 0.0;
uniform vec3 sun_direction = vec3(0.0);
// Gain on the finished colour. pigment itself is limited to 1.
uniform vec3 tone = vec3(1.0);
uniform float backlight : hint_range(0.0, 1.0) = 1.0;
// Tint of the side turned away from a soft light at screen left.
uniform vec3 far_side = vec3(1.0);
// Share of the colour that ignores the stage light, for evenly lit straw.
uniform float even : hint_range(0.0, 1.0) = 0.0;

#include "res://assets/characters/hair_strands.gdshaderinc"

void fragment() {
	if (between_strands(UV)) {
		discard;
	}
	bool straw = UV.x > 13.5 && UV.x < 15.5;
	vec2 paint_uv = straw ? UV - vec2(14., 0.) : UV;
	ALBEDO = tone * pigment.rgb * texture(print_map, paint_uv).rgb * mix(0.48, 1.0, COLOR.r);
	ALBEDO *= mix(far_side, vec3(1.0), smoothstep(-0.55, 0.65, dot(NORMAL, vec3(-0.76, 0.33, 0.56))));
	ALBEDO *= mix(vec3(1.0), mix(vec3(0.2, 0.1, 0.06), vec3(1.0), smoothstep(0.2, 0.95, COLOR.r)), matte);
	float grain = texture(surface_grain, UV).r - 0.5;
	ROUGHNESS = clamp(mix(finish, 0.68, matte) + 0.28 * grain * (1.0 - matte), 0.0, 1.0);
	METALLIC = 0.0;
	// Leave a broad reflection on satin. Suppress both lobes on matte hair.
	float satin = 1.0 - smoothstep(0.43, 0.61, finish);
	SPECULAR = mix(0.085, 0.36, satin) * (1.0 - smoothstep(0.68, 0.72, finish));
	NORMAL = normalize(NORMAL + vec3(grain, texture(surface_grain, UV.yx).r - 0.5, 0.0) * mix(1.45, 0.3, matte));
	if (straw) {
		vec2 relief = reed_slope(print_map, paint_uv);
		NORMAL = normalize(NORMAL + vec3(relief, 0.));
		ROUGHNESS = clamp(finish + .71 * relief.y, .25, .68);
	}
	satin *= 1.0 - matte;
	SPECULAR *= 1.0 - 0.45 * matte;
	CLEARCOAT = 0.24 * satin;
	CLEARCOAT_ROUGHNESS = 0.25;
	// Project the backlight onto the viewing plane. At opposite ends of
	// the stage this catches opposite shoulders and the top of the brim.
	vec3 sun = mat3(VIEW_MATRIX) * sun_direction;
	vec3 tangent = sun - VIEW * dot(sun, VIEW);
	float wrap = smoothstep(-0.16, 0.32, dot(NORMAL, tangent));
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = backlight * edge * edge * (0.17 + 0.81 * wrap) * (1.0 - 0.6 * matte);
	vec3 gold = OUTPUT_IS_SRGB ? vec3(1.0, 0.79, 0.46) : vec3(1.0, 0.59, 0.18);
	vec3 bounce = ALBEDO * vec3(0.46, 0.38, 0.34);
	// Hands turn from a warm lit top to a dark underside (4FBm7 357.0).
	bounce *= mix(vec3(1.0), mix(vec3(0.6, 0.45, 0.4), vec3(2.0, 1.7, 1.65), smoothstep(-0.5, 0.75, NORMAL.y)), matte);
	// Preserve detail in black lacquer under the tree's shadow.
	vec3 lift = OUTPUT_IS_SRGB ? vec3(0.064, 0.046, 0.04) : vec3(0.006, 0.004, 0.003);
	lift *= 1.0 - 0.6 * matte;
	EMISSION = match_fill * (bounce + lift + gold * (OUTPUT_IS_SRGB ? rim : rim * rim));
	// Keep the weave's light and dark. Its dyed bands fade under even light.
	float weave = sqrt(dot(texture(print_map, paint_uv).rgb, vec3(0.3, 0.6, 0.1)));
	EMISSION = mix(EMISSION, tone * weave, even);
	ALBEDO *= 1.0 - even;
	SPECULAR *= mix(0.3, 1.0, backlight);
	RIM = (0.034 * satin + 0.08 * match_fill) * backlight;
	RIM_TINT = 0.25;
}
