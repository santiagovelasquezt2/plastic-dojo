shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, fog_disabled;
uniform float strength;
uniform vec2 cast_direction;
void fragment() {
	vec2 p = 2.0 * UV - 1.0;
	vec2 d = normalize(cast_direction);
	float along = dot(d,p);
	float side = dot(vec2(d.y,-d.x),p);
	float core = 1.0 - smoothstep(.05,.48,length(p));
	vec2 tail = vec2((along-.33)*1.32, side*2.25);
	float penumbra = 1.0 - smoothstep(.15,1.0,length(tail));
	ALBEDO = vec3(.038,.018,.014);
	ALPHA = min(.82, strength*(core + .73*penumbra));
}
