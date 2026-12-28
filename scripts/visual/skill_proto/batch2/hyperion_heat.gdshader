shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
#include "noise.gdshaderinc"
uniform sampler2D background : hint_screen_texture, filter_linear, repeat_disable;
uniform float clock;

void fragment() {
	vec2 uv = clamp(UV,vec2(0.),vec2(1.));
	float mask = sin(uv.y*PI)*sin(uv.x*PI);
	vec2 q = uv*vec2(6.,4.)-vec2(clock*5.,0.)+UV2.y;
	vec2 warp = vec2(fbm(q),fbm(q+3.9))-.5;
	ALBEDO = textureLod(background,SCREEN_UV+warp*mask*.019,0.).rgb;
	ALPHA = mask*UV2.x*.62;
}
