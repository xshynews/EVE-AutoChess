shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;
#include "noise.gdshaderinc"
uniform float clock;

void fragment() {
	float d = abs(2.*UV.y-1.);
	float a = 1.-smoothstep(.0,1.,d);
	float u = clamp(UV.x,0.,1.);
	float mode = UV2.y;
	vec3 light = COLOR.rgb;
	if (mode > 4.5) {
		vec2 q = vec2(u*3.6+clock*7.,UV.y*6.8)+mode*7.;
		float swirl = fbm(q);
		float n = fbm(q*vec2(1.31,2.8)+swirl*3.6);
		float y = abs(UV.y*2.-1.+(swirl-.5)*(.82-.47*u));
		// Project a cylindrical Fresnel lobe, softened by turbulent mixing.
		float rho = y/(.61-.29*u+.21*(n-.5));
		float rim = pow(1.-sqrt(max(0.,1.-rho*rho)),1.5);
		float scatter = (.41+rim*.72)*(1.-smoothstep(.52,1.47,rho+.36*(.5-n)));
		float edge = u+.28*(swirl-.5);
		float trail = smoothstep(.0,.44,edge)*(1.-smoothstep(.78,1.,edge));
		light *= scatter*trail*(.03+1.83*n*n)*(1.-smoothstep(.69,1.,d));
		light *= smoothstep(.0,.1,u)*(1.-smoothstep(.94,1.,u));
	} else if (mode > 3.5) {
		vec2 p = UV*2.-1.;
		float r = length(p);
		float flash = exp(-r*7.)+exp(-abs(p.x)*68.-abs(p.y)*4.);
		light = (light+vec3(.47,.58,.69)*exp(-r*6.))*flash*(1.-smoothstep(.51,1.,r));
	} else if (mode > 2.5) {
		vec2 p = vec2(23.*u+clock*2.,UV.y*2.)+mode*17.;
		float streak = fbm(p+noise2(p*2.6));
		light *= a*a*(.025+.72*smoothstep(.29,.82,streak))*smoothstep(.0,.08,u)*(1.-smoothstep(.82,1.,u));
	} else if (mode > .5) {
		light *= a*a*.36+exp(-d*7.)*3.;
	} else {
		light *= a;
	}
	if (mode < 1.5) {
		light *= smoothstep(0.,.052,u)*(1.-smoothstep(.95,1.,u));
	}
	ALBEDO = light*UV2.x;
	ALPHA = 1.;
}
