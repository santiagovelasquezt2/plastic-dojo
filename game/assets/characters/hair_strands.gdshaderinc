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
