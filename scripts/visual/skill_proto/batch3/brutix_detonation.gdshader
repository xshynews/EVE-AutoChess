shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform float gain;
uniform float age;
uniform float seed_id;

float hash(vec3 p) {
	p = fract(p*vec3(.1031,.1030,.0973));
	p += dot(p,p.yxz+33.33);
	return fract((p.x+p.y)*p.z);
}
float noise3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f *= f*(3.-2.*f);
	vec3 a = vec3(1.,0.,0.);
	vec3 b = a.yxz;
	vec3 c = a.yzx;
	return mix(mix(mix(hash(i),hash(i+a),f.x),mix(hash(i+b),hash(i+a+b),f.x),f.y),
		mix(mix(hash(i+c),hash(i+a+c),f.x),mix(hash(i+b+c),hash(i+1.),f.x),f.y),f.z);
}

void fragment() {
	vec2 xy = UV*2.-1.;
	xy.y *= -1.;
	float r2 = dot(xy,xy);
	float alive = step(r2, 1.0);
	// Integrate fire and absorbing smoke together, from the camera toward
	// the far hemisphere. Advect folds up and around the expansion front.
	float z = sqrt(max(0.0, 1.-r2));
	vec3 radiance = vec3(0.);
	float transmit = 1.;
	float heat = 1.-smoothstep(.02,.83,age);
	if (alive > 0.5) {
		for (int i=0;i<16;i++) {
			vec3 p = vec3(xy,z*(.9375-float(i)*.125));
			float r = length(p);
			vec3 q = p*3.72 + seed_id*8.2;
			q.y -= age*3.7;
			q += .59*sin(q.yzx*1.73-age*4.2+r*6.);
			float eddy = noise3(q);
			float n = eddy*.51+.26*noise3(q*2.24+eddy*2.)
					+.15*noise3(q*5.27)+.08*noise3(q*12.43);
			float shell = r + (n-.47)*.92;
			float density = (1.-smoothstep(.57,.74,shell))*(1.-smoothstep(.79,1.,r));
			float fuel = clamp((.54-shell)*3.7+heat*.65-.54-age*.44,0.,1.);
			vec3 soot = mix(vec3(.004,.008,.012),vec3(.056,.083,.095),n*n+.21*p.y);
			vec3 fire = vec3(.008,1.15,.46)*fuel*fuel*2.1 + vec3(4.8,5.,4.3)*pow(fuel,7.)*heat;
			fire += vec3(.012,.55,.29)*heat*exp(-abs(shell-.49)*42.)*(.32+eddy);
			float opacity = density*(.31+.63*n);
			radiance += (soot+fire)*opacity*transmit;
			transmit *= 1.-opacity;
			if (transmit < .018) {break;}
		}
	}
	float opacity = (1.-transmit)*alive;
	ALBEDO = (radiance/max(.001,opacity))*alive;
	ALPHA = opacity*gain;
}
