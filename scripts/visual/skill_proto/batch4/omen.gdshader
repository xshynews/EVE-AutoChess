shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform float gain;
uniform float clock;
uniform int pass_id;
uniform float seed;
varying vec3 world;

uniform mat4 field_from_world = mat4(1.0);

void vertex() {
	world = (field_from_world * MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
}

float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(.1031,.1073,.1099));
	q += dot(q,q.yzx+31.23);
	return fract((q.x+q.y)*q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p), u = fract(p);
	u = u*u*(3.-2.*u);
	return mix(mix(hash(i),hash(i+vec2(1,0)),u.x),
	           mix(hash(i+vec2(0,1)),hash(i+1.),u.x),u.y);
}

float folds(vec2 p) {
	return .56*noise(p)+.28*noise(p*2.13)+.16*noise(p*5.27);
}

void fragment() {
	vec2 p = (UV*2.-1.)*1.32;
	float beat = fract(clock-.12);
	float flash = exp(-38.*pow(abs(beat-.48),2.));
	vec3 gold = vec3(1.,.39,.035), pale = vec3(1.,.85,.46);
	vec3 light;
	if (pass_id == 2) {
		float edge = pow(clamp(1.-abs(dot(normalize(NORMAL),VIEW)),0.,1.), 2.8);
		float sweep = exp(-9.*abs(world.x-3.*beat+1.5));
		light = gold*(.044+.062*flash+edge*.51)+pale*(sweep*(.215+edge*.53)+edge*.12);
	} else if (pass_id == 3) {
		float y = .84-p.y;
		vec2 q = vec2(p.x*6.+seed,y*1.5-clock*3.);
		q.x += 1.8*folds(q*.87);
		float ember = folds(q*vec2(3.2,1.));
		float flame = smoothstep(.35,.79,ember)*smoothstep(0.,.62,y)
		            * (1.-smoothstep(.02,1.5,y+abs(p.x)*1.55-ember*.86));
		light = (gold*1.48+pale*max(0.,ember-.59)*8.)*flame;
	} else {
		float r = length(p);
		float a = atan(p.y,p.x) + clock*1.33 - 2.48*r;
		vec2 curl = vec2(cos(a),sin(a))*r;
		float n = folds(curl*6.3+clock*.92);
		float lava = folds(curl*14.+n*3.7+vec2(0.,clock*2.));
		float d = r + .095*(n-.5) + .04*(lava-.5);
		float front = .22+.78*(1.-pow(1.-beat,3.));
		float wave = exp(-14.*abs(d-front))*sin(PI*beat);
		float filaments = pow(.5+.5*sin(d*92.+n*18.+lava*4.-clock*8.),5.);
		float hot = smoothstep(.32,.86,lava+.22*filaments);
		float veil = smoothstep(.06,.46,r)*(1.-smoothstep(.85,1.12,d));
		if (pass_id == 0) {
			float rim = 1.-smoothstep(0.,max(.002,fwidth(r)),abs(r-1.));
			light = gold*(rim*.96+exp(-abs(r-1.)*14.)*.19+wave*.6+veil*.12);
		} else {
			light = vec3(1.,.19,.009)*veil*(.024+hot*.21);
			light += gold*(hot*filaments*.49*veil + wave*(.13+hot*1.18));
			light += pale*(wave*hot*hot*2.4+exp(-abs(d-front)*132.)*sin(PI*beat)*1.6);
		}
		light *= 1.-smoothstep(1.035,1.23,r);
	}
	ALBEDO = light * gain;
	ALPHA = 1.;
}
