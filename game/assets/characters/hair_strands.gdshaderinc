// P1's feather cards share the Fringe material. Their separate UV island
// contains seven narrow strands per card with uneven lengths and tapered ends.
bool between_strands(vec2 uv) {
	if (uv.x > -0.5) {
		return false;
	}
	float lane = (uv.x + 2.0) * 7.0 + .24 * sin(uv.y * 4.0);
	float length_ratio = .68 + .32 * fract(floor(lane) * .618 + .18);
	float along = uv.y / length_ratio;
	return abs(fract(lane) - .5) > .49 * (1.0 - along * along);
}

// The conical hat carries its reed relief in the straw print. Subtract
// neighbouring samples to reject the gradual dye change down the cone.
vec2 reed_slope(sampler2D straw_map, vec2 uv) {
	vec2 du = vec2(1. / 512., 0.);
	vec2 dv = vec2(0., 1. / 256.);
	return .75 * vec2(texture(straw_map, uv - du).r - texture(straw_map, uv + du).r,
			texture(straw_map, uv + dv).r - texture(straw_map, uv - dv).r);
}
