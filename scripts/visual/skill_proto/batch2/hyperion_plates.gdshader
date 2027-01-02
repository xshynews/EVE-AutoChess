shader_type spatial;
render_mode unshaded, cull_disabled, depth_prepass_alpha, blend_mix;
#include "noise.gdshaderinc"
uniform float clock;

void vertex() {
	// Tethers and carrier rails come from the dynamic surface with negative tags.
	if (UV2.y >= 0.) {
		UV2 = INSTANCE_CUSTOM.xy;
	}
}

// Distance to the nearest edge of a point-up hexagon, filtered at board scale.
float lattice(vec2 p) {
	vec2 pitch = vec2(1.,1.73205);
	vec2 a = mod(p,pitch)-pitch*.5;
	vec2 b = mod(p+pitch*.5,pitch)-pitch*.5;
	vec2 cell = dot(a,a)<dot(b,b) ? a : b;
	float seed = hash2(floor((p-cell)*2.+.5));
	vec2 h = abs(cell);
	float d = .5-max(h.x,dot(h,vec2(.5,.866025)));
	float px = max(.01,length(fwidth(p))*.58);
	float line = (1.-smoothstep(.015,.033+px*.54,d))*min(1.,.22/px);
	float charge = pow(.5+.5*cos(clock*5.+seed*TAU),5.);
	return mix(line*(.73+.51*seed)+.24*charge,.27,smoothstep(.28,.59,px));
}

void fragment() {
	vec2 p = UV*2.-1.;
	float band = COLOR.a*8.;
	float contact = UV2.y;
	float phase = clock*4.2+COLOR.b*TAU;
	float scan = exp(-abs(p.y+.35*p.x-1.38*sin(phase*.63))*7.);
	float shimmer = COLOR.r*(.48+.52*sin(phase+p.y*2.1+p.x));
	vec3 fn = cross(dFdx(VERTEX),dFdy(VERTEX));
	float fn_len2 = dot(fn,fn);
	vec3 n = fn_len2 > 1e-10 ? fn * inversesqrt(fn_len2) : normalize(NORMAL);
	n *= dot(n,VIEW) < 0. ? -1. : 1.;
	float fresnel = pow(1.-clamp(dot(n,VIEW),0.,1.),2.);
	vec3 refl = reflect(-VIEW,n);
	float sky = .5+.5*refl.y;
	float glint = pow(max(0.,dot(refl,normalize(vec3(-.52,.81,.31)))),14.);
	float hair = noise2(p*vec2(4.,91.)+COLOR.b*21.);
	float wash = noise2(p*3.1+COLOR.b*14.);
	float light = .35+.85*sky+.44*p.y+.31*wash+.15*hair;
	vec3 steel = mix(vec3(.016,.049,.107),vec3(.098,.245,.428),sky*sky);
	vec3 blue = vec3(.055,.56,1.32);
	vec3 ice = vec3(.51,1.16,1.83);
	vec3 gold = vec3(2.45,.57,.025);
	float flux = .64+.39*shimmer+.48*scan+1.4*fresnel+.63*contact;
	float hot = COLOR.g*smoothstep(.62,1.18,clock)*(1.-smoothstep(2.43,3.52,clock));
	float cells = lattice(p*vec2(5.45,4.92));
	float aa = clamp(fwidth(band)*.48,.06,.35);
	float rim = 1.-smoothstep(.04,.19+aa,abs(band-5.));
	float key = (1.-smoothstep(.06,.116,abs(p.x)))*smoothstep(.49,.68,p.y);
	// The dark carrier is split by a powered channel below the chamfer.
	vec3 metal = steel*light*.31;
	metal += blue*flux*exp(-abs(band-3.)*3.8);
	if (band >= 4.) {
		float frame = 1.-smoothstep(5.,5.+aa,band)+smoothstep(6.,6.96,band);
		metal = steel*(.087+frame*(.23+1.52*sky*sky));
		float joint = smoothstep(.052,.102,abs(abs(p.x)-.34));
		metal *= .48+.52*joint;
		metal += mix(blue,ice,sky)*rim*flux*(.12+.48*joint)+vec3(.62,.82,1.03)*glint*frame;
		metal += gold*hot*(.036+.16*frame)*max(0.,p.y);
		float contact_pad = smoothstep(.56,.72,-p.y)*(1.-joint);
		metal += gold*contact_pad*exp(-abs(band-5.55)*2.4)*flux;
	}
	if (band >= 7.) {
		float edge = exp(-abs(band-7.)*14.);
		float satin = p.y-.51*p.x+.48*refl.y+.34*COLOR.b;
		float highlight = exp(-abs(satin-.68)*7.)+.49*exp(-abs(satin-.84)*24.);
		metal = steel*light*(.26+.36*COLOR.b+.42*highlight)+vec3(.21,.27,.33)*glint;
		metal *= smoothstep(6.93,7.38,band);
		metal += blue*(.021+.136*scan+.23*fresnel)+vec3(.12,.18,.19)*highlight;
		metal += mix(blue,ice,scan*.56)*cells*flux*(.13+.53*wash+.27*scan);
		metal += ice*edge*flux*.38;
		metal += gold*hot*.063*max(0.,p.y);
	}
	ALBEDO = metal+gold*key*(.64+shimmer)+blue*max(0.,contact)*.39;
	ALPHA = UV2.x;
	if (contact < -1.5) {
		// Stepped steel couplers with a recessed amber bus between the locks.
		float y = abs(p.y);
		float x = abs(p.x-.073*p.y);
		float collar = smoothstep(.068,.106,x)*(1.-smoothstep(.16,.21,x));
		float channel = exp(-y*11.)*(.63+.24*sin(16.*p.x-clock*8.));
		float relief = .13+.24*hair+.39*collar+.36*smoothstep(.45,.64,y);
		ALBEDO = steel*relief*(.51+.27*p.y)+gold*channel*(.88-.48*collar);
		ALBEDO += ice*(.13*exp(-abs(y-.83)*18.)+.086*exp(-abs(x-.09)*48.));
	} else if (contact < 0.) {
		float d = abs(p.y);
		ALBEDO = gold*(.78+shimmer)+vec3(2.1,1.3,.25)*exp(-d*6.);
		ALPHA = UV2.x*(1.-smoothstep(.16,1.,d));
	}
}
