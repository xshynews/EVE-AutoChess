shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float clock;
uniform float gain;
uniform int mode;
void vertex() {
	if (mode==2) {
		vec2 p = UV*2.-1.;
		VERTEX.z -= .58*dot(p,p);
	}
}

void fragment() {
	vec2 p = UV*2.-1.;
	float r = length(p);
	vec3 jade = vec3(.042, 1., .48);
	vec3 c;
	if (mode==2) {
		// Concentric caustics run outwards from the intercepted projectile.
		float ripple = pow(.5+.5*cos(32.*r-clock*38.), 5.);
		float edge = abs(r-.89);
		c = jade*(.18+.52*ripple+1.37*exp(-edge*16.)+.91*exp(-abs(r-.76)*69.));
		c += vec3(.52, 1., .81)*3.85*exp(-edge*68.);
		c *= 1.-smoothstep(.90,.97,r);
	} else if (mode==4) {
		c = jade*(.74*exp(-r*3.8)+.16*exp(-r*r*4.));
	} else {
		vec3 light = mode==1?vec3(1., .045, .006):jade;
		float lens = exp(-abs(p.y)*207.-abs(p.x)*3.);
		c = light*(1.87*exp(-r*11.)+.52*exp(-r*4.3)+1.41*lens);
		c+=mix(light, vec3(1.), .72)*5.4*exp(-r*r*419.);
		if (mode==3) {
			float angle = atan(p.y, p.x);
			float scatter = pow(abs(cos(angle*7.+clock*4.+sin(angle*5.))), 31.);
			c+=vec3(1., .266, .052)*scatter*1.53*exp(-r*6.);
		}
	}
	ALBEDO = c*gain;
	ALPHA = mode==2 ? 1. : 1.-smoothstep(.79, 1., max(abs(p.x), abs(p.y)));
}
