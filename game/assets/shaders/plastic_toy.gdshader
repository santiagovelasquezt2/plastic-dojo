shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Injection-molded ABS / vinyl toy shader for Plastic Dojo.
// Compatible with Godot 4.8 Forward+, Mobile, Compatibility, and Headless.

group_uniforms surface;
uniform vec4 base_color : source_color = vec4(0.89, 0.24, 0.19, 1.0);
uniform sampler2D albedo_texture : source_color, hint_default_white, filter_linear_mipmap;
uniform bool use_vertex_color_mask = false;
uniform float roughness : hint_range(0.04, 1.0) = 0.20;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float specular : hint_range(0.0, 1.0) = 0.58;
uniform float clearcoat : hint_range(0.0, 1.0) = 0.86;
uniform float clearcoat_roughness : hint_range(0.02, 1.0) = 0.14;

group_uniforms toy_sheen;
uniform vec4 fresnel_sheen_color : source_color = vec4(1.0, 0.94, 0.84, 1.0);
uniform float fresnel_sheen_strength : hint_range(0.0, 1.0) = 0.26;
uniform float fresnel_power : hint_range(1.0, 8.0) = 3.2;
uniform vec4 rim_color : source_color = vec4(1.0, 0.86, 0.66, 1.0);
uniform float rim_strength : hint_range(0.0, 1.0) = 0.22;
uniform vec4 subsurface_tint : source_color = vec4(1.0, 0.72, 0.52, 1.0);
uniform float subsurface_strength : hint_range(0.0, 1.0) = 0.14;

group_uniforms molded_detail;
uniform float seam_strength : hint_range(0.0, 1.0) = 0.38;
uniform float seam_width : hint_range(0.002, 0.08) = 0.014;
uniform float seam_ao_strength : hint_range(0.0, 1.0) = 0.32;
uniform float micro_grain_strength : hint_range(0.0, 1.0) = 0.03;
uniform float micro_grain_scale : hint_range(4.0, 180.0) = 48.0;

group_uniforms paint_accent;
uniform sampler2D paint_accent_mask : hint_default_black, filter_linear_mipmap;
uniform vec4 paint_accent_color : source_color = vec4(0.98, 0.84, 0.30, 1.0);
uniform float paint_accent_strength : hint_range(0.0, 1.0) = 0.0;
uniform float paint_accent_roughness : hint_range(0.04, 1.0) = 0.34;

group_uniforms combat_fx;
uniform float chi_glow : hint_range(0.0, 1.0) = 0.0;
uniform vec4 chi_color : source_color = vec4(0.22, 0.90, 1.0, 1.0);
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_local_pos;
varying vec3 v_local_normal;
varying vec3 v_view_axis_x;
varying vec3 v_view_axis_y;
varying vec3 v_view_axis_z;

vec3 safe_normalize(vec3 v, vec3 fallback) {
	float len = length(v);
	return len > 0.0001 ? v / len : fallback;
}

float hash31(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

// Smooth 3D value noise with analytical gradient for tangent-free micro-grain.
vec4 value_noise_grad(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	vec3 u = f * f * (3.0 - 2.0 * f);
	vec3 du = 6.0 * f * (1.0 - f);

	float a = hash31(i + vec3(0.0, 0.0, 0.0));
	float b = hash31(i + vec3(1.0, 0.0, 0.0));
	float c = hash31(i + vec3(0.0, 1.0, 0.0));
	float d = hash31(i + vec3(1.0, 1.0, 0.0));
	float e = hash31(i + vec3(0.0, 0.0, 1.0));
	float g = hash31(i + vec3(1.0, 0.0, 1.0));
	float h = hash31(i + vec3(0.0, 1.0, 1.0));
	float k = hash31(i + vec3(1.0, 1.0, 1.0));

	float k0 = a;
	float k1 = b - a;
	float k2 = c - a;
	float k3 = e - a;
	float k4 = a - b - c + d;
	float k5 = a - c - e + h;
	float k6 = a - b - e + g;
	float k7 = -a + b + c - d + e - g - h + k;

	float val = k0 + k1 * u.x + k2 * u.y + k3 * u.z
		+ k4 * u.x * u.y + k5 * u.y * u.z + k6 * u.z * u.x
		+ k7 * u.x * u.y * u.z;

	vec3 grad = du * vec3(
		k1 + k4 * u.y + k6 * u.z + k7 * u.y * u.z,
		k2 + k5 * u.z + k4 * u.x + k7 * u.z * u.x,
		k3 + k6 * u.x + k5 * u.y + k7 * u.x * u.y
	);

	return vec4(val, grad);
}

void vertex() {
	v_local_pos = VERTEX;
	v_local_normal = safe_normalize(NORMAL, vec3(0.0, 1.0, 0.0));
	v_view_axis_x = safe_normalize((MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz, vec3(1.0, 0.0, 0.0));
	v_view_axis_y = safe_normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, vec3(0.0, 1.0, 0.0));
	v_view_axis_z = safe_normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz, vec3(0.0, 0.0, 1.0));
}

void fragment() {
	// 1. Base ABS pigment + optional vertex-color white-zone mask (for PlayerColor GLBs)
	vec3 tex_albedo = texture(albedo_texture, UV).rgb;
	vec3 plastic_rgb = base_color.rgb * tex_albedo;
	if (use_vertex_color_mask) {
		float white_zone = step(0.99, min(COLOR.r, min(COLOR.g, COLOR.b)));
		plastic_rgb = mix(COLOR.rgb * tex_albedo, plastic_rgb, white_zone);
	}

	// 2. Optional paint-accent mask (tampo-printed stripes, trim, emblems)
	float accent_mask = clamp(texture(paint_accent_mask, UV).r * paint_accent_strength, 0.0, 1.0);
	plastic_rgb = mix(plastic_rgb, paint_accent_color.rgb, accent_mask);

	// 3. Micro-molded parting-line seam (Z=0 mold split) + fine injection-mold satin grain
	float seam_dist = abs(v_local_pos.z);
	float seam_half = max(seam_width, 0.002);
	float seam_t = clamp(seam_dist / seam_half, 0.0, 1.0);
	// Smooth recessed groove profile peaking at Z=0, fading cleanly where normal already faces ±Z
	float seam_alignment = 1.0 - smoothstep(0.65, 0.95, abs(v_local_normal.z));
	float seam_groove = (1.0 - smoothstep(0.0, 1.0, seam_t)) * seam_alignment * seam_strength;
	// Analytical bevel slope on either side of the parting crease
	float seam_slope = (1.0 - seam_t) * smoothstep(0.0, 0.35, seam_t) * seam_alignment * seam_strength;
	float seam_sign = v_local_pos.z >= 0.0 ? 1.0 : -1.0;

	vec4 grain = value_noise_grad(v_local_pos * micro_grain_scale);
	vec3 grain_view = v_view_axis_x * grain.y + v_view_axis_y * grain.z + v_view_axis_z * grain.w;
	vec3 seam_view = v_view_axis_z * (seam_sign * seam_slope * 0.24);
	vec3 normal_perturb = seam_view + grain_view * (micro_grain_strength * 0.14);
	vec3 shaded_normal = safe_normalize(NORMAL + normal_perturb, NORMAL);
	NORMAL = shaded_normal;

	// 4. PBR roughness / clearcoat / AO modulation
	float base_rough = mix(roughness, paint_accent_roughness, accent_mask);
	float grain_rough = (grain.x - 0.5) * (micro_grain_strength * 0.12);
	float final_roughness = clamp(base_rough + grain_rough + seam_groove * 0.22, 0.04, 1.0);
	float final_clearcoat = clamp(clearcoat * (1.0 - accent_mask * 0.28) * (1.0 - seam_groove * 0.65), 0.0, 1.0);
	float seam_ao = clamp(1.0 - seam_groove * seam_ao_strength, 0.35, 1.0);

	// 5. Fresnel toy-edge sheen, studio top-rim highlight, and soft plastic subsurface warmth
	float ndotv = clamp(dot(shaded_normal, VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, fresnel_power);
	float upward_wrap = smoothstep(-0.35, 0.85, shaded_normal.y);

	vec3 sheen_tint = mix(plastic_rgb, fresnel_sheen_color.rgb, 0.62);
	vec3 fresnel_sheen = sheen_tint * fresnel * fresnel_sheen_strength * (1.0 - metallic * 0.55);

	vec3 studio_rim = mix(plastic_rgb, rim_color.rgb, 0.68) * fresnel * (0.45 + 0.55 * upward_wrap) * rim_strength;

	// Subtle translucent plastic wrap glow on grazing curved forms (zero-cost Compatibility-safe SSS cue)
	float wrap_edge = pow(1.0 - ndotv, 1.75) * (1.0 - metallic);
	vec3 sss_wrap = plastic_rgb * subsurface_tint.rgb * wrap_edge * subsurface_strength * 0.35;

	// 6. Combat FX (Chi aura & crisp impact flash)
	vec3 chi_emit = chi_color.rgb * chi_glow * (0.12 + 1.85 * fresnel);
	vec3 flash_emit = vec3(2.4, 2.05, 1.58) * hit_flash;

	ALBEDO = mix(plastic_rgb, vec3(1.0, 0.92, 0.74), hit_flash);
	METALLIC = metallic;
	ROUGHNESS = final_roughness;
	SPECULAR = specular;
	CLEARCOAT = final_clearcoat;
	CLEARCOAT_ROUGHNESS = clamp(clearcoat_roughness + seam_groove * 0.12, 0.02, 1.0);
	AO = seam_ao;
	AO_LIGHT_AFFECT = 0.65;
	EMISSION = (fresnel_sheen + studio_rim + sss_wrap) * seam_ao + chi_emit + flash_emit;
}
