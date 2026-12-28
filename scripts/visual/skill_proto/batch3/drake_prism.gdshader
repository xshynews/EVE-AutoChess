shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform float gain;
uniform float clock;
void fragment(){
	// MSAA can extrapolate the facet UV outside a thin, edge-on triangle.
	vec2 lip = max(vec2(0.),min(UV,1.-UV));
	float trim = exp(-min(lip.x,lip.y)*41.);
	float split = abs(UV.x-UV.y);
	float facet = abs(dot(VIEW,NORMAL));
	float phase = clock*5.+UV2.x*18.85+UV2.y*2.;
	float spec = pow(.5+.5*cos(phase+facet*7.),5.);
	vec3 glass = mix(vec3(.023,.029,.127),vec3(.31,.067,.7),facet*facet);
	glass += vec3(.12,.33,.56)*(spec+.19)*step(UV.x,UV.y);
	vec3 rim = mix(vec3(.72,.18,1.5),vec3(.19,1.22,1.58),spec);
	ALBEDO = gain*(glass+rim*(trim+.26*exp(-split*62.)));
	ALPHA = gain*(.74+trim*.2);
}
