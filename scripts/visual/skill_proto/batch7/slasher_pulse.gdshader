shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float clock;
uniform float gain;
varying vec3 sphere;

void vertex() {
	sphere = VERTEX;
}

float hash(vec3 p) {
	p = fract(p*vec3(.11369,.13787,.1099));
	p += dot(p,p.yzx+19.19);
	return fract((p.x+p.y)*p.z);
}

float noise(vec3 p) {
	vec3 i = floor(p), q = fract(p);
	q *= q*(3.-2.*q);
	vec4 n = vec4(0.,1.,0.,1.);
	vec4 a = vec4(hash(i),hash(i+n.yxx),hash(i+n.xyx),hash(i+n.yyx));
	vec4 b = vec4(hash(i+n.xxy),hash(i+n.yxy),hash(i+n.xyy),hash(i+1.));
	vec4 m = mix(a,b,q.z);
	return mix(mix(m.x,m.y,q.x),mix(m.z,m.w,q.x),q.y);
}

void fragment() {
	vec3 p = normalize(sphere);
	float mu = abs(dot(normalize(NORMAL),VIEW));
	vec3 q = p*4.2+vec3(0.,clock*2.61,clock*.72);
	float cloud = noise(q)+.39*noise(q*2.6)+.16*noise(q*6.3)+.084*noise(q*15.);
	float filaments = abs(cloud-.82);
	float bolt = exp(-filaments*64.)*(.15+.85*noise(q*1.46));
	float graz = exp(-mu*4.4);
	float ring = exp(-abs(mu-.2-.19*(cloud-.8))*53.);
	vec3 blue = vec3(.014,.072,1.);
	vec3 ice = vec3(.057,.49,1.);
	vec3 c = blue*(.022+cloud*cloud*.081+1.76*graz);
	c += ice*((.088+graz)*exp(-filaments*9.)+1.37*ring+graz*.97);
	c += vec3(.67,.92,1.)*(4.1*exp(-mu*15.)+bolt*(.25+4.03*graz));
	ALBEDO = c*gain;
	ALPHA = FRONT_FACING ? .74 : .19;
}
