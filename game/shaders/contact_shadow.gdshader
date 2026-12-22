shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never;

// A small pool of occlusion anchors the soles to the pale playing surface.
void fragment() {
    vec2 p = UV * 2.0 - 1.0;
    float falloff = max(0.0, 1.0 - dot(p, p));
    ALBEDO = vec3(0.055, 0.022, 0.047);
    ALPHA = 0.46 * falloff * falloff;
}
