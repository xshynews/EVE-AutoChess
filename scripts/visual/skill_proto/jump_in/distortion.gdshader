shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, fog_disabled;

// ubershaderdistortion.sm_hi, dt1 and dt1_reversed on the flattened cone.
uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D normal_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D mask_map : filter_linear_mipmap, repeat_enable;
uniform float clock;
uniform float fade;

void vertex() {
	VERTEX.z = 0.0;
}

void fragment() {
	vec3 n = normalize(texture(normal_map, UV).rgb * 2.0 - 1.0);
	vec3 direction = TANGENT * n.x + BINORMAL * n.y + NORMAL * n.z;
	// The GR2 indices are CCW, opposite Godot's front winding. The original
	// reversed area changes the mask rate, Fresnel bias and offset together.
	bool reversed = FRONT_FACING;
	float edge = 1.0 - clamp(dot(NORMAL, VIEW) + (reversed ? 0.2 : 0.0), 0.0, 1.0);
	float mask = texture(mask_map, UV + vec2(0.0, clock * (reversed ? 2.0 : 1.0))).r;
	float pixels = edge * edge * mask * (reversed ? 10.0 : 25.0) * fade;
	vec2 target = SCREEN_UV + vec2(-direction.x, direction.y) * pixels / VIEWPORT_SIZE;

	// The board and its grid aren't in the opaque screen copy. Only add light
	// moved into this pixel, and never pull the opaque hull into the blast.
	// Hardware depth is in [0,1]. Far is 1 for standard Z and 0 for
	// reversed Z (including a compatibility clip-space far plane of -1).
	float far_depth = clamp(CLIP_SPACE_FAR, 0.0, 1.0);
	vec2 sampled = vec2(textureLod(depth, SCREEN_UV, 0.0).r, textureLod(depth, target, 0.0).r);
	vec2 distance_from_far = abs(sampled - vec2(far_depth));
	float occupied = max(distance_from_far.x, distance_from_far.y);
	vec3 difference = textureLod(screen, target, 0.0).rgb - textureLod(screen, SCREEN_UV, 0.0).rgb;
	ALBEDO = max(difference, vec3(0.0)) * 0.1;
	ALPHA = 1.0 - step(0.0001, occupied);
}
