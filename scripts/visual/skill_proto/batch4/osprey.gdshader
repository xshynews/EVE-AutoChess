shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
uniform int mode;
uniform float clock;
uniform float gain = 1.;
varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	vec3 sea = vec3(.018,.89,.68);
	vec3 pearl = vec3(.59,.84,1.);
	vec2 p = UV*2.-1.;
	vec3 light;
	if (mode == 1) {
		float edge = abs(dot(VIEW,NORMAL));
		float refraction = pow(abs(dot(NORMAL,normalize(vec3(sin(clock*4.),.33,.87)))),8.);
		light = sea*(.026+edge*.14)+pearl*(refraction*.48+exp(-abs(local.y)*81.)*2.21);
	} else if (mode == 2 || mode == 3) {
		float ndv = clamp(abs(dot(normalize(NORMAL),VIEW)),0.,1.);
		float fresnel = pow(1.-ndv,2.9);
		float standing = local.y*16.+sin(local.x*5.+clock*6.)+cos(local.z*6.-clock*3.);
		float caustic = pow(.5+.5*cos(standing-clock*5.),6.);
		vec3 film = mix(sea,vec3(.42,.55,1.),.5+.5*cos(standing*.53+ndv*9.));
		if (mode == 2) {
			light = film*(.041+.145*caustic+fresnel*.78)+pearl*(.41+caustic)*pow(fresnel,2.);
		} else {
			float waves = pow(.5+.5*cos(38.*ndv-clock*19.+standing*.19),7.);
			float belt = exp(-abs(local.y)*5.);
			light = film*(fresnel*(.28+.41*waves)+belt*.18+waves*.038);
			light += pearl*(.36*pow(fresnel,4.)+.39*exp(-abs(local.y)*88.));
		}
	} else if (mode == 4) {
		float col = round(5.*p.x);
		float amp = .16+.62*pow(.5+.5*cos(clock*23.+col*1.1),.67);
		float d = abs(5.*p.x-col);
		light = (sea*exp(-d*9.)+pearl*(1.-smoothstep(.023,.074,d))*1.62)
		        *(1.-smoothstep(amp,amp+.06,abs(p.y)))*step(abs(col),4.);
	} else {
		light = sea*(.59*exp(-6.*dot(p,p))+.48*exp(-abs(length(p)-.52)*28.));
	}
	ALBEDO = light*gain;
	ALPHA = 1.;
}
