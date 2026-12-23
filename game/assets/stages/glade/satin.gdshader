shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
uniform vec4 pigment : source_color;
uniform vec3 sun_direction;
uniform float match_fill;
uniform bool bronze;
uniform bool straw;
uniform bool folds;
uniform bool lapels;
uniform bool painted;
uniform sampler2D face_print : source_color, hint_default_white, filter_linear_mipmap;
uniform float knee;
uniform vec4 bend = vec4(0.0,0.0,0.0,1.0);
varying vec3 local;

vec3 rotate_by(vec3 v, vec4 q) {
	return v + 2.0*cross(q.xyz, cross(q.xyz,v) + q.w*v);
}

void vertex() {
	local = VERTEX;
	if (knee > 0.0) {
		// Round the outside of the knee while preserving the cuff pivot.
		vec3 pivot = vec3(0.0,-knee,0.0);
		float t = smoothstep(-.116,.116,-VERTEX.y-knee);
		vec4 q = normalize(mix(vec4(0.,0.,0.,1.),bend,t));
		VERTEX = pivot + rotate_by(VERTEX - pivot, q);
		NORMAL = rotate_by(NORMAL, q);
	}
	if (straw) {
		float radius = length(local.xz);
		// Straighten the woven courses without losing the bound lip.
		VERTEX.y = .474 - .573*radius + .13*(local.y-.474+.573*radius);
	}
}

void fragment() {
	vec3 base = pigment.rgb;
	vec3 n = NORMAL;
	if (painted) {
		// Keep the roster print's dark features and lift the surrounding tint.
		float paint = texture(face_print, UV).r;
		base *= mix(.11, 1.0, smoothstep(.12,.78,paint));
	}
	if (lapels && local.z > .0) {
		float seam = abs(local.x) - .058 - .067 * local.y;
		base = mix(vec3(.79,.62,.68), base, smoothstep(-.006,.002,seam));
		base *= 1.0 - .36 * (1.0 - smoothstep(.0,.023,abs(seam)));
	}
	if (bronze) {
		base *= COLOR.rgb;
		base *= .994 + .014*sin(atan(local.z,local.x)*29.0);
	}
	if (straw) {
		float reed = atan(local.z,local.x) * 46.0;
		base *= .99 + .04*cos(reed) + .035*sin(length(local.xz)*122.0);
		base *= 1.0 - .42*smoothstep(.391,.417,length(local.xz));
	}
	bool pale = folds && base.r > .42;
	ROUGHNESS = bronze ? .28 : (pale ? .61 : (folds ? .38 : .47));
	SPECULAR = bronze ? .41 : .29;
	vec3 light = mat3(VIEW_MATRIX) * sun_direction;
	float wrap = smoothstep(-.14, .27, dot(n, light - VIEW * dot(light, VIEW)));
	float rim = pow(1.0 - clamp(dot(n,VIEW), 0.0, 1.0), 2.35) * (.036 + .47 * wrap);
	vec3 reflection = reflect(-VIEW,n);
	float gloss = pow(max(0.0,dot(reflection,normalize(vec3(-.29,.68,.66)))), 11.0);
	vec3 shine = vec3(1.0,.87,.68) * rim + vec3(1.0,.92,.88) * gloss * .24;
	float strip = reflection.y + .48 * reflection.x - .63;
	float glint = exp(-29.0 * strip * strip) * smoothstep(.15,.85,reflection.z);
	shine += vec3(.4,.37,.36) * glint * .34;
	vec3 fill = base * vec3(.306,.247,.247);
	if (bronze) {
		// Lacquer reflects a tall window in the dome and a narrow horizon
		// across the rolled lip. Occlude the underside and recessed seams.
		float dome = smoothstep(.15,.27,local.y) * (1.0-smoothstep(.365,.417,local.y));
		float band = exp(-9.0*pow(abs(reflection.x-.13),2.0));
		float gold = band * dome * smoothstep(.0,.7,reflection.z);
		float edge = exp(-123.0*(local.y-.108)*(local.y-.108));
		shine += vec3(.46,.43,.41)*gold + vec3(.15,.118,.082)*edge*wrap;
		fill += base*vec3(.28,.31,.27)*dome;
		shine *= smoothstep(.09,.13,local.y);
		shine += vec3(.16,.14,.132)*exp(-3450.0*(local.y-.151)*(local.y-.151));
		fill *= vec3(.89,.84,1.08);
		float roll = exp(-3800.0*(local.y-.239)*(local.y-.239));
		shine += vec3(.183,.158,.136)*roll*band;
		shine += vec3(.16,.136,.109)*smoothstep(.4,.78,n.y)*wrap;
		base *= 1.0 - .33*roll;
	} else if (folds) {
		float phase = 4.0*atan(local.z,local.x) + 14.0*local.y;
		float ripple = sin(phase+1.2*sin(local.y*19.0));
		vec3 draped = normalize(n+vec3(.14,.19,.0)*ripple);
		float sky = smoothstep(.15,.65,n.x + .32*n.y);
		fill += pale ? base*vec3(.37,.343,.397) : vec3(.027,.024,.026);
		shine *= pale ? .46 : .87;
		// Broken sky reflection in the long folds of the silk.
		vec3 ref = reflect(-VIEW,draped);
		float streak = ref.y - .42*ref.x - .21;
		float highlight = exp(-24.0*streak*streak) * smoothstep(.05,.69,ref.z);
		float stitch = exp(-22.0*(ref.y+.14)*(ref.y+.14));
		fill *= .96 + .151*ripple;
		shine += vec3(.24,.22,.26)*stitch*smoothstep(.25,.71,ref.z);
		shine += vec3(.27,.25,.28)*exp(-59.0*ref.x*ref.x)*smoothstep(.3,.84,ref.z);
		shine += vec3(.54,.53,.59)*highlight * (.47+.53*sky);
		if (pale) {
			shine *= .71;
			float shadow = 1.0 - smoothstep(-.72,-.38,local.y);
			base *= 1.0-.213*shadow;
			fill *= 1.0-.37*shadow;
			fill += base*vec3(.117,.103,.124)*smoothstep(-.33,-.12,local.y);
		}
	} else if (painted) {
		fill += base*vec3(.18,.127,.151);
		shine *= .39;
	} else if (lapels || straw) {
		fill += base*vec3(.117,.092,.115);
	} else {
		// Soft contact shade under the hat and warm reflected light below.
		shine *= .81;
		if (base.r < .235) {
			shine += vec3(.68,.66,.76)*gloss;
		}
		if (base.r > .78) {
			fill += base * vec3(.103,.091,.106);
		}
		fill *= 1.0-.48*smoothstep(.18,.34,local.y);
	}
	ALBEDO = base * (pale ? .92 : 1.0);
	EMISSION = match_fill * (fill + (OUTPUT_IS_SRGB ? shine : shine*shine));
}
