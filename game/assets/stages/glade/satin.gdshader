shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
uniform vec4 pigment : source_color;
uniform vec3 sun_direction;
uniform float match_fill;
uniform bool bronze;
uniform bool straw;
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
		float seam = abs(local.x) - .047 - .115 * local.y;
		base = mix(vec3(.95,.81,.76), base, smoothstep(-.006,.002,seam));
		base *= 1.0 - .47 * (1.0 - smoothstep(.0,.024,abs(seam)));
	}
	if (folds) {
		float wave = local.y * 45.0 + local.x * 23.0 + 1.7*sin(local.z * 37.0 + local.y * 28.0);
		crease = pow(.5 + .5*cos(wave), 3.0);
		n = normalize(n + (mat3(VIEW_MATRIX) * MODEL_MATRIX[1].xyz) * sin(wave) * .145);
		base *= 1.0 - crease * .135;
	}
	if (bronze) {
		float rib = sin(atan(local.z,local.x)*45.0 + .35*sin(71.0*local.y));
		vec3 hammer = sin(local.xyz*149.0 + cos(local.zxy*83.0));
		base *= .92 + rib*.236 + .05*sin(158.0*local.y);
		n = normalize(n + vec3(.123,.061,.03)*rib);
		n = normalize(n + hammer*.055);
		base *= COLOR.rgb * (.97 + .05*hammer.x);
	}
	if (straw) {
		float reed = atan(local.z,local.x) * 58.0;
		float course = length(local.xz)*137.0;
		base *= .97 + .12*cos(reed + sin(course)) + .09*sin(course);
		n = normalize(n + vec3(.08*cos(reed),.05*sin(course),0.0));
	}
	NORMAL = n;
	ROUGHNESS = bronze ? .34 : .45 + .14 * crease;
	SPECULAR = bronze ? .55 : .36;
	vec3 light = mat3(VIEW_MATRIX) * sun_direction;
	float wrap = smoothstep(-.14, .27, dot(n, light - VIEW * dot(light, VIEW)));
	float rim = pow(1.0 - clamp(dot(n,VIEW), 0.0, 1.0), 1.79) * (.047 + .59 * wrap);
	// Narrow, pale sky reflection along the polished roll and raised creases.
	vec3 reflection = reflect(-VIEW,n);
	float gloss = pow(max(0.0,dot(reflection,normalize(vec3(-.29,.68,.66)))), bronze ? 11.0 : 8.0);
	vec3 shine = vec3(1.0,.87,.68) * rim + vec3(1.0,.92,.88) * gloss * (bronze ? .48 : (folds ? .235 : .33));
	if (bronze) {
		// The rolled edge also reflects the bright strip of sky at the horizon.
		float horizon = reflection.y - .22;
		shine += vec3(.19,.152,.107) * exp(-90.0 * horizon * horizon) * wrap;
	}
	// A second strip of reflected sky picks out ridges across the folds.
	float strip = reflection.y + .48 * reflection.x - .63;
	float glint = exp(-26.0 * strip * strip) * smoothstep(.15,.85,reflection.z);
	shine += vec3(.4,.37,.36) * glint * (folds ? .31 : (bronze ? .17 : .47));
	// Keep the front in shadow beneath the brim, with cool reflected skylight.
	vec3 fill = base * vec3(.315,.223,.327);
	if (lapels) {
		fill += base * vec3(.12,.084,.117);
	}
	// Lift the upward-facing planes on the hat and shoulders.
	shine += vec3(.104,.099,.087) * smoothstep(.56,.96,n.y) * wrap;
	if (folds) {
		fill += base * vec3(.4,.366,.419) * smoothstep(.14, .85, base.r);
	}
	ALBEDO = base;
	EMISSION = match_fill * (fill + (OUTPUT_IS_SRGB ? shine : shine*shine));
}
