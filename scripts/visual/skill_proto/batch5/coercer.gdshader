shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float age;
varying float release;
varying float seed;
varying float radius;

void vertex() {
	seed = UV2.y;
	radius = UV2.x;
	release = max(0., age-radius*.042-.053*seed);
	vec3 throw_dir = COLOR.rgb*2.-1.;
	vec3 tile = vec3(0.,UV.x*.212,UV.y*.247);
	// Hinge the tiles clear of the hull before ballistic breakup.
	float phi = release*(7.+14.*seed);
	VERTEX.yx += vec2(cos(phi)-1.,sin(phi))*tile.y;
	VERTEX.z *= 1.+release*.84;
	VERTEX += release*(throw_dir*3.2+vec3(-2.7,0.,0.));
	VERTEX.y -= release*release*2.9;
}

void fragment() {
	vec2 p = abs(UV);
	float edge = max(p.x,dot(p,vec2(.5,.8660254)));
	float rim = 1.-smoothstep(.0,max(.045,fwidth(edge)),abs(.84-edge));
	float wave = exp(-abs(age*10.-radius)*2.);
	float heat = exp(-release*10.)*smoothstep(-.025,.016,age);
	float fracture = smoothstep(.06,.19,release);
	float face = (.075+.15*seed+heat*.42+wave*.35)*(1.-fracture*.62);
	vec3 glass = mix(vec3(.012,.245,1.),vec3(.04,.82,1.),seed);
	ALBEDO = glass*(face+rim*(.37+heat+wave)+.14*exp(-abs(.86-edge)*9.));
	ALBEDO += vec3(.32,.84,1.)*wave*(rim+.26)*2.;
	ALPHA = smoothstep(-.53,-.22,age)*(1.-smoothstep(1.72,2.7,radius))*(1.-smoothstep(.07,.28+seed*.27,release));
}
