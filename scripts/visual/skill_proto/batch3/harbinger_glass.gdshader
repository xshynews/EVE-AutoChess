shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float clock;
uniform float gain;
uniform vec4 impacts[8];
varying vec3 position;
void vertex(){ position = VERTEX; }

void fragment(){
	vec3 n = normalize(position);
	float lat = asin(clamp(n.y,-1.,1.))*.63662;
	float sector = atan(n.z,n.x)*2.54648;
	float x = abs(fract(sector)-.5);
	float arch = abs(lat)*1.57+.39*pow(x*2.,1.68);
	float seam = min(.5-x,abs(fract(arch)-.48)*1.38);
	float lead = exp(-seam*62.)+.37*exp(-abs(seam-.047)*98.);
	float petal = abs(length(vec2(x*1.24,lat*2.24))-.34);
	float brass = exp(-petal*84.)+.5*exp(-abs(abs(lat)-.074)*131.);
	float rim = pow(clamp(1.-abs(dot(NORMAL,VIEW)),0.,1.),2.2);
	float facet = .5+.5*sin(9.1*floor(sector)+3.*floor(arch+.52)+clock*2.);
	float hit = 0.;
	for (int i=0; i<8; i++){
		float age = impacts[i].w;
		float d = distance(n,impacts[i].xyz);
		hit += exp(-abs(d-age*1.69)*13.-abs(age)*4.)*step(0.,age);
	}
	vec3 film = mix(vec3(.87,.18,.018),vec3(1.,.69,.19),facet);
	ALBEDO = clamp(gain*(film*(.039+.074*facet+rim*.74+lead*.36+brass*.27)+vec3(1.9,1.18,.42)*hit),vec3(0.),vec3(3.));
	ALPHA = FRONT_FACING ? 1. : .42;
}
