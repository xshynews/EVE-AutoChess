shader_type spatial;
// Refract only the opaque background. Additive event horizons render afterwards.
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled;
uniform sampler2D sky : hint_screen_texture, filter_linear, repeat_disable;
uniform float clock;
uniform float gain;
uniform float spin;
void fragment() {
	vec2 p = (UV*2.-1.)*1.6;
	float r = length(p);
	float f = exp(-abs(r-.86)*4.);
	vec2 delta = vec2(-p.y,p.x)*spin*.026 + p*(.038+.01*sin(10.*r-clock*5.));
	vec2 uv = SCREEN_UV+delta*f;
	vec3 bent = vec3(texture(sky,uv+.004*f*p).r,texture(sky,uv).g,texture(sky,uv-.004*f*p).b);
	ALBEDO = mix(vec3(.001,.0002,.009),bent,smoothstep(.65,1.04,r));
	ALPHA = gain*(1.-smoothstep(1.,1.46,r));
}
