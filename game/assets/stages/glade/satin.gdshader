shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
uniform vec4 pigment : source_color;
uniform vec3 sun_direction;
uniform float match_fill;
uniform bool bronze;
uniform bool folds;
uniform bool lapels;
// Hands: no gloss, dark grooves between the fingers.
uniform float matte = 0.0;
varying vec3 local;
void vertex() {
	local = VERTEX;
}
void fragment() {
	vec3 base = pigment.rgb;
	float crease = 0.0;
	vec3 n = NORMAL;
	if (lapels && local.z > .0) {
		float seam = abs(local.x) - .042 - .145 * local.y;
		base = mix(vec3(.84,.54,.5), base, smoothstep(-.006,.002,seam));
		base *= 1.0 - .47 * (1.0 - smoothstep(.0,.015,abs(seam)));
	}
	if (folds) {
		float wave = local.y * 45.0 + local.x * 23.0 + 1.7*sin(local.z * 37.0 + local.y * 28.0);
		crease = pow(.5 + .5*cos(wave), 3.0);
		n = normalize(n + (mat3(VIEW_MATRIX) * MODEL_MATRIX[1].xyz) * sin(wave) * .145);
		base *= 1.0 - crease * .135;
	}
	if (bronze) {
		vec3 hammer = sin(local.xyz*149.0 + cos(local.zxy*83.0));
		n = normalize(n + hammer*.055);
		base *= COLOR.rgb * (.97 + .05*hammer.x);
	}
	base *= mix(vec3(1.0), mix(vec3(.17, .1, .07), vec3(1.0), smoothstep(.08, .9, COLOR.r)), matte);
	NORMAL = n;
	ROUGHNESS = bronze ? .287 : .34 + .15 * crease;
	SPECULAR = bronze ? .55 : .36;
	vec3 light = mat3(VIEW_MATRIX) * sun_direction;
	float wrap = smoothstep(-.14, .27, dot(n, light - VIEW * dot(light, VIEW)));
	float rim = pow(1.0 - clamp(dot(n,VIEW), 0.0, 1.0), 1.92) * (.05 + .73 * wrap);
	// Narrow, pale sky reflection along the polished roll and raised creases.
	vec3 reflection = reflect(-VIEW,n);
	float gloss = pow(max(0.0,dot(reflection,normalize(vec3(-.29,.68,.66)))), bronze ? 16.0 : 26.0);
	vec3 shine = vec3(1.0,.87,.68) * rim + vec3(1.0,.92,.88) * gloss * (bronze ? .68 : (folds ? .77 : .49));
	if (bronze) {
		// The rolled edge also reflects the bright strip of sky at the horizon.
		float horizon = reflection.y - .22;
		shine += vec3(.19,.152,.107) * exp(-90.0 * horizon * horizon) * wrap;
	}
	// A second strip of reflected sky picks out ridges across the folds.
	float strip = reflection.y + .48 * reflection.x - .63;
	float glint = exp(-68.0 * strip * strip) * smoothstep(.15,.85,reflection.z);
	shine += vec3(.4,.37,.36) * glint * (folds ? 1.0 : (bronze ? .17 : .7));
	// Keep the front in shadow beneath the brim, with cool reflected skylight.
	vec3 fill = base * vec3(.315,.223,.327);
	if (lapels) {
		fill += base * vec3(.139,.121,.116);
	}
	// Lift the upward-facing planes on the hat and shoulders.
	shine += vec3(.133,.113,.099) * smoothstep(.56,.96,n.y) * wrap;
	if (folds) {
		fill += base * vec3(.4,.366,.419) * smoothstep(.14, .85, base.r);
	}
	shine *= 1.0 - .82 * matte;
	SPECULAR *= 1.0 - .7 * matte;
	ROUGHNESS = mix(ROUGHNESS, .7, matte);
	ALBEDO = base;
	EMISSION = match_fill * (fill + (OUTPUT_IS_SRGB ? shine : shine*shine));
}
