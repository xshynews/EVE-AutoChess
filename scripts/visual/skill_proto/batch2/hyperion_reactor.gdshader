shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;
#include "noise.gdshaderinc"
uniform float clock;

void fragment() {
	vec2 q = clamp(UV,vec2(0.),vec2(1.));
	vec2 p = q*2.-1.;
	float d = abs(p.y);
	vec3 c = COLOR.rgb;
	if (UV2.y > 1.5) {
		float glint = exp(-length(p)*5.6)+exp(-d*28.-abs(p.x)*4.);
		c *= glint*(1.-smoothstep(.45,1.,length(p)));
	} else if (UV2.y > .5) {
		float u = q.x;
		float phase = UV2.y*73.;
		vec2 pos = vec2(p.y*2.85+phase,u*5.6-clock*5.2);
		float curl = fbm(pos);
		float column = p.y+(curl-.5)*(.51+u);
		float fuel = fbm(pos*vec2(2.8,1.56)+vec2(curl*3.,column));
		float gas = abs(column)+u*u*.51+.82*(.52-fuel);
		float mask = (1.-smoothstep(.61,.99,d))*(1.-smoothstep(.62,1.,u));
		float fire = (1.-smoothstep(.04,.74,gas))*mask*(.23+fuel*1.32);
		float fringe = exp(-abs(gas-.45)*12.)*mask*curl;
		float ion = smoothstep(.49,.93,u+.39*(curl-.5));
		if (COLOR.b > COLOR.r) {
			c = vec3(.022,.17,1.58)*(fire*1.27+fringe)*smoothstep(.32,.75,u);
		} else {
			c = mix(vec3(1.36,.109,.003),vec3(.025,.16,1.19),ion)*fire;
			c += vec3(1.13,.28,.017)*fire*fire*fire*(1.-ion);
			c += vec3(1.8,1.43,1.22)*fire*fire*(1.-smoothstep(.035,.235,u));
			c += vec3(.084,.33,1.52)*fringe*ion;
		}
	} else {
		c *= (1.-smoothstep(.0,1.,d))+exp(-d*14.);
	}
	ALBEDO = c*UV2.x;
	ALPHA = 1.;
}
