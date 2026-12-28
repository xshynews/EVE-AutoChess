shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never;
uniform sampler2D background : hint_screen_texture, filter_linear, repeat_disable;
uniform float clock;
uniform float phase;
uniform float gain;
varying vec3 shell;

void vertex() {
	shell = VERTEX;
}

void fragment() {
	vec3 unit = normalize(shell);
	vec3 n = normalize(NORMAL);
	float grazing = 1.-clamp(dot(n,VIEW),0.,1.);
	float rim = pow(grazing,3.1);
	// Wrap an integer number of staggered rows around the keel.
	vec2 pitch = vec2(1.,1.73205);
	float turn = atan(unit.y,unit.z)/TAU;
	vec2 p = vec2(9.7*asin(clamp(unit.x,-1.,1.)),turn*19.*pitch.y);
	vec2 a = mod(p+.5*pitch,pitch)-.5*pitch;
	vec2 b = mod(p,pitch)-.5*pitch;
	vec2 h = dot(a,a) < dot(b,b) ? a : b;
	vec2 cell = p-h;
	cell.y = mod(cell.y+.25,19.*pitch.y);
	float seed = fract(sin(dot(floor(2.*cell),vec2(12.97,4.31)))*1244.1);
	float d = .5-max(abs(h.x),dot(abs(h),vec2(.5,.866025)));
	float px = clamp(length(fwidth(p))*.51,.01,.5);
	float line = (1.-smoothstep(.005,.028+.56*px,d))*min(1.,.14/px);
	float facet = exp(-abs(d-.081)*32.)*max(0.,h.y-h.x)*1.65;
	float sheen = .5+.5*sin(unit.x*6.1+unit.z*4.8+unit.y*3.4-clock*4.3+seed*1.3);
	float wave = exp(-abs(unit.x-2.72*phase+1.36+.19*unit.y)*5.);
	float flicker = .5+.5*sin(clock*5.8+TAU*seed);
	float light = .18+.42*sheen*sheen+.49*wave+.31*flicker;
	float coverage = .087+.91*smoothstep(.06,.64,grazing);
	vec2 deflection = n.xy*(.31+1.86*grazing)+h*(.26+1.31*line);
	vec3 refracted = textureLod(background,SCREEN_UV+deflection/VIEWPORT_SIZE,0.).rgb;
	vec3 plasma = mix(vec3(.032,.27,1.07),vec3(.23,1.12,1.8),sheen);
	vec3 glow = plasma*light*(.083+.145*seed*seed+.22*wave+line*1.23+facet*.29);
	glow *= coverage*(1.-smoothstep(.929,1.,abs(unit.x)));
	glow += vec3(.12,.67,1.35)*(.21*grazing+rim*(.96+.55*sheen));
	glow += vec3(.56,1.32,1.85)*pow(grazing,9.)*1.38;
	ALBEDO = refracted*.93+glow;
	ALPHA = gain*(.19+.29*grazing+.068*wave);
}
