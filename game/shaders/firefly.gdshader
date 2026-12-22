shader_type spatial;
render_mode unshaded, cull_disabled;

// Depth-writing ribbons stay in focus against the distant mountain range.
void fragment() {
    float edge = abs(UV.y * 2.0 - 1.0);
    float core = 1.0 - smoothstep(0.12, 0.40, edge);
    float heat = 1.0 - UV.x;
    vec3 blue = mix(vec3(0.01, 0.18, 1.0), vec3(0.02, 1.1, 2.3), heat);
    vec3 light = mix(blue, vec3(1.8, 3.2, 4.0), core * heat);
    ALBEDO = light * (1.0 - 0.55 * smoothstep(0.65, 1.0, edge));
}
