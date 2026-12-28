shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform vec3 tint;
uniform float gain;
uniform float phase;
uniform float clock;
uniform int style; // 0 aperture, 1 concussion, 2 designation, 3 fleet, 4 EMP
// 5 dashed perimeter, 6 induction, 7 ion front, 8 Raven recovery film

float profile(float d, float w, float aa) {
	return 1.0-smoothstep(max(0.,w-aa*.53),w+aa*.65,abs(d));
}
float arc(float a,float n,float size) {
	float w = min(.14,fwidth(a)*n*.5);
	return 1.-smoothstep(size*.5-w,size*.5+w+.001,abs(fract(a*n+.5)-.5));
}
float hash(float p) {
	return fract(sin(p*17.295)*5711.24);
}
float noise(float t) {
	float u = fract(t);
	return mix(hash(floor(t)), hash(floor(t)+1.),u*u*(3.-2.*u));
}
void fragment() {
	vec2 p = (UV*2.-1.)*1.22;
	float r = length(p);
	float aa = max(.001,fwidth(r));
	float a = atan(p.y,p.x)/TAU+phase;
	float w = abs(r-1.);
	float intensity = 0.;
	vec3 color = tint;
	// Raven and Typhoon use screen-space line widths at both camera distances.
	if (style == 8) {
		float face = FRONT_FACING ? 1.0 : 0.0;
		float grazing = 1.-clamp(abs(dot(normalize(NORMAL),VIEW)),0.,1.);
		float rim = pow(grazing,5.8);
		float reflection = .57+.43*cos(2.*TAU*UV.x+2.9*clock+3.1*UV.y);
		float sweep = exp(-abs(UV.y-1.24*phase+.12)*47.);
		intensity = ((.037*grazing*grazing+.53*rim)*(.54+.46*reflection)
			+ (.012+.22*grazing)*sweep)*face;
		color = mix(tint,vec3(.68,.91,1.),.46*rim);
	} else if (style == 5 || style == 6 || style == 7) {
		float px = max(.0001,length(vec2(dFdx(r),dFdy(r))));
		float line = 1.-smoothstep(.06,1.,w/px);
		if (style == 5) {
			float dashed = arc(a,42.,.69)*arc(a,6.,.96);
			intensity = line*dashed+.055*exp(-w*48.);
		} else if (style == 6) {
			float current = pow(.5+.5*cos(a*TAU*3.-clock*3.),5.);
			intensity = (line+.12*exp(-w*62.))*arc(a,3.,.91)*(.57+current);
			color = mix(tint,vec3(.37,.91,1.),.42*current);
		} else {
			float aft = max(0.,1.-r);
			float n = noise(24.*sin(TAU*a+aft*.37)+clock*.9);
			float ion = sin(208.*aft+5.*n-clock*7.);
			float eddy = (.12+.88*n*n)*(.65+.35*ion);
			float tail = step(r,1.)*exp(-aft*22.)*eddy;
			intensity = line*(.69+.43*n)+.115*exp(-w*81.)+.31*tail;
			color = mix(tint,vec3(.68,.94,1.),line*.42);
		}
	} else if (style == 1 || style == 4) {
		float n = noise(a*124.+clock*1.4)*.66 + noise(a*379.-clock*2.1)*.34;
		float d = r-1.+.018*(n-.5);
		float wave = exp(-abs(d)*38.)*.32+exp(-abs(d)*12.)*.055;
		float edge = profile(d,.005,aa)*(.4+.9*n);
		float aft = max(0.,-d);
		float ripples = .5+.5*cos(190.*aft-5.*n+clock*4.);
		wave += step(d,0.)*exp(-aft*14.)*(n*n+.24*ripples)*.55;
		intensity = edge+wave;
		if (style == 4) {
			intensity += .55*profile(r-.976,.0016,aa)*arc(a,36.,.78);
			intensity += .44*profile(r-.83,.0021,aa)*arc(a,12.,.48);
			intensity += .17*arc(a,240.,.18)*profile(r-.95,.025,aa);
			color = mix(tint,vec3(.74,.94,1),edge*.67);
		}
	} else {
		float major = arc(a,8.,.67);
		float minor = arc(a,12.,.89);
		float dial = arc(a,4.,.075);
		float scale = arc(a,96.,.18)*profile(r-.958,.022,aa);
		scale += arc(a,24.,.071)*profile(r-.94,.046,aa);
		float reticle = profile(r-1.,.004,aa)*minor;
		reticle += profile(r-1.028,.008,aa)*major*.68;
		reticle += .44*profile(r-.898,.003,aa)*arc(a+.02,8.,.5);
		reticle += .23*exp(-w*34.)*minor;
		if (style == 3) {
			intensity = .44*major*profile(r-1.,.008,aa)+profile(r-1.02,.022,aa)*dial;
		} else if (style == 2) {
			float marks = profile(r-1.052,.012,aa)*dial;
			float cursor = 1.-smoothstep(.0,.005,abs(fract(a*4.+.5)-.5)-.026*(r-1.06)*10.);
			marks += cursor*profile(r-1.114,.047,aa);
			intensity = reticle+.62*scale+marks+profile(r-.74,.002,aa)*arc(a,16.,.32)*.42;
			intensity += .019*step(r,1.)+.09*exp(-w*8.);
		} else {
			intensity = reticle+.76*scale+profile(r-.75,.005,aa)*arc(a,3.,.67)*.68;
			intensity += profile(r-1.,.024,aa)*arc(a,6.,.067);
			color = mix(tint,vec3(.75,.9,1.),arc(a,6.,.09)*.95);
		}
	}
	ALBEDO = color*gain*intensity;
	ALPHA = style == 8 ? (FRONT_FACING ? 1. : 0.) : 1.-smoothstep(1.16,1.217,r);
}
