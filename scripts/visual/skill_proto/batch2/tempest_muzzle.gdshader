shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;
#include "noise.gdshaderinc"
uniform float clock;

void fragment() {
	vec2 p = UV*2.-1.;
	float radius = length(p);
	float n = fbm(p*6.-clock*11.);
	vec2 d = abs(p)+.085*(n-.5);
	// The brake vents through two long opposing slots and two shorter ports.
	float gas = max(0.,1.-radius);
	float ports = exp(-d.x*15.)+exp(-d.y*10.);
	float blade = exp(-abs(p.x)*103.)+exp(-abs(p.y)*88.);
	float heat = (ports*(.1+3.*n*n)+blade*1.84)*gas*gas;
	heat += max(.0,n-.29)*2.3*exp(-radius*4.)*gas;
	if (UV2.y > .5) {
		heat = pow(gas,5.)*(.5+n)+.9*exp(-abs(p.y)*56.)*gas;
	}
	vec3 fire = vec3(1.,.193,.022)*heat*1.6;
	fire += vec3(1.,.71,.33)*(heat*heat*.4+12.*exp(-radius*21.));
	ALBEDO = fire*COLOR.rgb*UV2.x;
	ALPHA = 1.;
}
