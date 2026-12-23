shader_type canvas_item;
render_mode unshaded;

// Distances in pixels of the 320 × 450 selector panel.
float rounded(vec2 p, vec2 half_size, float radius) {
    vec2 q = abs(p) - half_size + radius;
    return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - radius;
}

void fragment() {
    vec2 p = (UV - 0.5) * vec2(800., 450.) + vec2(160.,225.);
    vec2 q = p - vec2(156.,253.);
    float card = rounded(q, vec2(114.,235.), 19.);
    vec3 gold = vec3(1., .923, .064);
    vec3 fill = mix(vec3(.997,.83,.019), vec3(.997,.906,.029), smoothstep(32.,267.,p.y));
    // Diffuse shadow from the head and the raised shawl collar.
    vec2 head = (p - vec2(160., 121.)) / vec2(45., 57.);
    vec2 robe = (p - vec2(160., 217.)) / vec2(58., 83.);
    float shade = .043 * exp(-dot(head, head)) + .078 * exp(-dot(robe, robe));
    fill -= vec3(.011, 1., .143) * shade;
    vec3 c = mix(fill, gold, smoothstep(-8.,13.,card));
    c -= vec3(.005,.073,.045) * exp(-.17*card*card);
    c -= vec3(.01,.018,.04)*exp(-.035*pow(abs(card+5.),2.));
    c += vec3(0.,.009,.01)*sin(p.x*1.83)*exp(-.012*pow(abs(card-12.),2.));

    float rail = rounded(p-vec2(156.,442.),vec2(77.,11.),10.);
    c = mix(c,vec3(1.,.99,.42),1.-smoothstep(-1.,2.,rail));
    c = mix(c,vec3(1.,.84,.025),1.-smoothstep(-3.,.1,rail));
    c = mix(c,gold,1.-smoothstep(-6.,-3.,rail));
    float tab = rounded(p-vec2(147.,442.),vec2(17.,9.),8.);
    vec2 tip = vec2(abs(q.x)-95.,abs(p.y-442.));
    float arrow = max(-tip.x,tip.x+1.39*tip.y-13.);
    float button = min(tab, arrow);
    c = mix(c,vec3(1.,.99,.76),1.-smoothstep(1.,4.,button));
    c = mix(c,vec3(.54,.015,.02),1.-smoothstep(-1.,1.,button));
    c = mix(c,vec3(.98,.005,.19),1.-smoothstep(-3.,-.5,button+p.y*.24-106.));
    c += vec3(.05,.27,.26) * exp(-.13*pow(abs(p.y-438.),2.)) * (1.-smoothstep(-4.,0.,tab));
    COLOR = vec4(c,1.);
}
