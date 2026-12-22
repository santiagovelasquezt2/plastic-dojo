shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Use PlayerColor surfaces for the team tint. Keep the printed face's base map.
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform float roughness : hint_range(0.08, 1.0) = 0.245;
uniform float clearcoat : hint_range(0.0, 1.0) = 0.5;
uniform float clearcoat_roughness : hint_range(0.0, 1.0) = 0.175;
uniform float rim_strength : hint_range(0.0, 1.0) = 0.22;
uniform float chi_glow : hint_range(0.0, 1.0) = 0.0;
uniform vec4 chi_color : source_color = vec4(0.25, 0.93, 1.0, 1.0);
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;

void fragment() {
    // A mesh-wide override preserves the colored trim. White accepts team paint.
    float tint_mask = step(0.99, min(COLOR.r, min(COLOR.g, COLOR.b)));
    vec3 plastic = mix(COLOR.rgb, albedo_color.rgb, tint_mask) * texture(albedo_texture, UV).rgb;
    float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
    ALBEDO = mix(plastic, vec3(1.0, 0.91, 0.71), hit_flash);
    ROUGHNESS = roughness;
    SPECULAR = 0.54;
    CLEARCOAT = clearcoat;
    CLEARCOAT_ROUGHNESS = clearcoat_roughness;
    vec3 rim = mix(vec3(1.0, 0.87, 0.69), plastic, 0.32) * edge * rim_strength;
    vec3 chi = chi_color.rgb * chi_glow * (0.10 + 1.9 * edge);
    EMISSION = rim + chi + vec3(2.5, 2.12, 1.66) * hit_flash;
}
