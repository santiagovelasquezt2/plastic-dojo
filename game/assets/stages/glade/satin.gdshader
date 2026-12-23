shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
uniform vec4 pigment : source_color;
uniform vec3 sun_direction;
uniform float match_fill;
uniform bool bronze;
uniform bool folds;
varying vec3 local;
void vertex() {
	local = VERTEX;
}
void fragment() {
	vec3 base = pigment.rgb;
	float crease = 0.0;
	vec3 n = NORMAL;
	if (folds) {
		// Diagonal compression folds wrap each rigid leg, deepest at the cuffs.
		float wave = local.y * 78.0 + local.x * 28.0 + 1.7 * sin(local.z * 34.0 + local.y * 29.0);
		crease = pow(0.5 + 0.5*cos(wave), 5.0);
		n = normalize(n + (mat3(VIEW_MATRIX) * MODEL_MATRIX[1].xyz) * sin(wave) * .21);
		base *= 1.0 - crease * .23;
	}
	if (bronze) {
		base *= COLOR.rgb;
	}
	NORMAL = n;
	ROUGHNESS = bronze ? .287 : .38 + .16 * crease;
	SPECULAR = bronze ? .55 : .36;
	vec3 light = mat3(VIEW_MATRIX) * sun_direction;
	float wrap = smoothstep(-.14, .27, dot(n, light - VIEW * dot(light, VIEW)));
	float rim = pow(1.0 - clamp(dot(n,VIEW), 0.0, 1.0), 2.15) * (.08 + .84 * wrap);
	// Broad, pale sky reflection along the polished roll and raised creases.
	vec3 reflection = reflect(-VIEW,n);
	float gloss = pow(max(0.0,dot(reflection,normalize(vec3(-.29,.68,.66)))), 12.0);
	vec3 shine = vec3(1.0,.87,.68) * rim + vec3(1.0,.92,.88) * gloss * (bronze ? .73 : .47);
	if (bronze) {
		// The rolled edge also reflects the bright strip of sky at the horizon.
		float horizon = reflection.y - .23;
		shine += vec3(.32,.26,.19) * exp(-90.0 * horizon * horizon) * wrap;
	}
	// Keep the front in shadow beneath the brim, with cool reflected skylight.
	vec3 fill = base * vec3(.285,.225,.37);
	// Lift the upward-facing planes on the hat and shoulders.
	shine += vec3(.13,.11,.10) * smoothstep(.56,.96,n.y) * wrap;
	if (folds) {
		fill += base * vec3(.29,.19,.20) * smoothstep(.5, .95, base.r);
	}
	ALBEDO = base;
	EMISSION = match_fill * (fill + (OUTPUT_IS_SRGB ? shine : shine*shine));
}
