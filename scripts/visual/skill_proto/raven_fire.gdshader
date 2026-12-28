shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;
#include "batch2/noise.gdshaderinc"
uniform float clock;
uniform float gain;
uniform float phase;
uniform float age;

void fragment() {
	vec2 p = UV*2.-1.;
	float h = 1.-UV.y;
	vec3 energy;
	if (age >= 0.) {
		// Radiative flash inside a ragged, rapidly cooling ball of ejecta.
		float r = length(p);
		vec2 q = p*(3.6-1.92*age)+phase;
		float n = fbm(q+clock*.69);
		float m = fbm(q*2.76+n*2.4-age*2.7);
		float d = r+.49*(m-.5)+.34*(n-.5);
		float core = exp(-d*d*23.)*exp(-age*5.);
		float ball = (1.-smoothstep(.16,.62,d))*(.32+m*m*2.74);
		float wave = exp(-abs(d-.49)*21.)*n;
		energy = vec3(3.7,2.6,2.13)*core+vec3(1.32,.177,.014)*ball;
		energy += vec3(1.4,.127,.004)*(wave+.39*exp(-r*r*3.1));
		energy *= 1.-smoothstep(.69,.99,r);
	} else {
		float time = clock*3.95+phase;
		vec2 q = vec2(p.x*2.24+phase,h*4.36-time);
		float eddy = fbm(q);
		float twist = p.x+(.5-eddy)*(.47+h*.88)+.14*h*sin(9.*h-time);
		float n = fbm(vec2(twist*5.18+phase,3.07*h-time)+eddy*1.63);
		float ropes = noise2(vec2(twist*14.+n*4.,h*5.-time*1.6));
		float d = abs(twist)*.89+.83*h+(.54-n)*.94+(.5-ropes)*.23;
		float body = (1.-smoothstep(.23,.75,d))*(.32+n*1.29);
		float tongue = exp(-abs(d-.47)*15.)*n;
		float foot = smoothstep(.0,.18,h+.079*(n-.64)-.12*p.x*p.x);
		float tip = foot*(1.-smoothstep(.76,.996,h));
		float streaks = body*body*smoothstep(.42,.92,ropes*.51+n*.49);
		energy = vec3(.91,.069,.001)*body+vec3(1.62,.68,.054)*streaks;
		energy += vec3(.86,.13,.004)*(tongue+.18*exp(-3.*abs(twist))*(1.-h));
		energy *= tip*(1.-smoothstep(.61,.99,abs(p.x)));
	}
	ALBEDO = energy*gain;
	ALPHA = 1.;
}
