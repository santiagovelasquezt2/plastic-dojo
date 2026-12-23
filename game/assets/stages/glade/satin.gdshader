shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
uniform vec4 pigment : source_color;
uniform vec3 sun_direction;
uniform float match_fill;
uniform bool bronze;
uniform bool folds;
uniform bool lapels;
varying vec3 local;
void vertex() {
	local = VERTEX;
}
void fragment() {
	vec3 base = pigment.rgb;
	float crease = 0.0;
	vec3 n = NORMAL;
	if (lapels && local.z > .0) {
		float seam = abs(local.x) - .089 - .15 * local.y;
		base = mix(vec3(.99,.82,.68), base, smoothstep(-.006,.002,seam));
		base *= 1.0 - .47 * (1.0 - smoothstep(.0,.015,abs(seam)));
	}
	if (folds) {
		float wave = local.y * 36.0 + local.x * 26.0 + 1.2*sin(local.z * 35.0 + local.y * 16.0);
		crease = pow(.5 + .5*cos(wave), 3.0);
		n = normalize(n + (mat3(VIEW_MATRIX) * MODEL_MATRIX[1].xyz) * sin(wave) * .145);
		base *= 1.0 - crease * .16;
	}
	if (bronze) {
		vec3 hammer = sin(local.xyz*149.0 + cos(local.zxy*83.0));
		n = normalize(n + hammer*.043);
		base *= COLOR.rgb * (.97 + .05*hammer.x);
	}
	NORMAL = n;
	ROUGHNESS = bronze ? .287 : .38 + .16 * crease;
	SPECULAR = bronze ? .55 : .36;
	vec3 light = mat3(VIEW_MATRIX) * sun_direction;
	float wrap = smoothstep(-.14, .27, dot(n, light - VIEW * dot(light, VIEW)));
	float rim = pow(1.0 - clamp(dot(n,VIEW), 0.0, 1.0), 1.92) * (.05 + .73 * wrap);
	// Broad, pale sky reflection along the polished roll and raised creases.
	vec3 reflection = reflect(-VIEW,n);
	float gloss = pow(max(0.0,dot(reflection,normalize(vec3(-.29,.68,.66)))), 12.0);
	vec3 shine = vec3(1.0,.87,.68) * rim + vec3(1.0,.92,.88) * gloss * (bronze ? .69 : .43);
	if (bronze) {
		// The rolled edge also reflects the bright strip of sky at the horizon.
		float horizon = reflection.y - .22;
		shine += vec3(.30,.23,.17) * exp(-90.0 * horizon * horizon) * wrap;
	}
	// Keep the front in shadow beneath the brim, with cool reflected skylight.
	vec3 fill = base * vec3(.33,.234,.37);
	if (lapels) {
		fill += base * vec3(.17,.16,.15);
	}
	// Lift the upward-facing planes on the hat and shoulders.
	shine += vec3(.092,.074,.068) * smoothstep(.56,.96,n.y) * wrap;
	if (folds) {
		fill += base * vec3(.41,.324,.37) * smoothstep(.5, .95, base.r);
	}
	ALBEDO = base;
	EMISSION = match_fill * (fill + (OUTPUT_IS_SRGB ? shine : shine*shine));
}
