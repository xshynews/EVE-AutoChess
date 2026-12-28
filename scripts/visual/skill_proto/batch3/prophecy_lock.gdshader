shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float gain;
uniform float clock;
void fragment(){
	vec2 p = UV*2.-1.;
	float r = length(p);
	float a = atan(p.y,p.x);
	float w = max(.003,fwidth(r)*.68);
	float arcs = smoothstep(-.07,.04,cos(a*4.+clock*4.));
	float etch = (1.-smoothstep(0.,w,abs(r-.68)))*arcs;
	etch += (1.-smoothstep(0.,w*.76,abs(r-.635)))*(.7-.46*arcs);
	etch += exp(-min(abs(p.x),abs(p.y))*143.)*smoothstep(.42,.65,r)*(1.-smoothstep(.79,.95,r));
	ALBEDO = vec3(3.,1.69,.27)*etch*gain;
	ALPHA = gain;
}
