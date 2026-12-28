shader_type canvas_item;
render_mode unshaded;

// Cold Hard-Sci-Fi Optical Typography Shader (EVE CarbonUI / Star Citizen MFD discipline).
// Vertical anodized metallic glyph sheen, ~3% optical reticle micro-line modulation,
// horizontal slit-reveal with 1px specular knife-edge, and transient sub-pixel R/B convergence lock.
uniform float reveal : hint_range(0.0, 1.0) = 1.0;
uniform vec3 scan_tint : source_color = vec3(0.41, 0.71, 0.84);
uniform float converge : hint_range(0.0, 1.0) = 0.0;
uniform float micro_line : hint_range(0.0, 0.10) = 0.03;
uniform float metallic_contrast : hint_range(0.0, 0.25) = 0.10;
uniform vec2 span_x = vec2(0.0, 320.0);
uniform vec2 span_y = vec2(0.0, 44.0);

varying vec2 v_local;
varying vec4 v_ink;

void vertex() {
	v_local = VERTEX;
	v_ink = COLOR;
}

void fragment() {
	vec4 base_tex = texture(TEXTURE, UV);
	float alpha = base_tex.a;
	vec3 glyph_rgb = base_tex.rgb * v_ink.rgb;

	if (converge > 0.001) {
		float shift_u = TEXTURE_PIXEL_SIZE.x * 0.7 * converge;
		float a_r = texture(TEXTURE, UV - vec2(shift_u, 0.0)).a;
		float a_b = texture(TEXTURE, UV + vec2(shift_u, 0.0)).a;
		float fringe_r = max(0.0, a_r - alpha);
		float fringe_b = max(0.0, a_b - alpha);
		alpha = max(alpha, max(a_r, a_b) * 0.62);
		glyph_rgb += scan_tint * (fringe_b * 0.52) + vec3(0.88, 0.94, 0.99) * (fringe_r * 0.40);
	}

	float luma = dot(v_ink.rgb, vec3(0.2126, 0.7152, 0.0722));
	if (luma >= 0.08) {
		float h_span = max(4.0, span_y.y - span_y.x);
		float gy = clamp((v_local.y - span_y.x) / h_span, 0.0, 1.0);
		float anodize = mix(1.0 + metallic_contrast * 0.65, 1.0 - metallic_contrast * 0.85, smoothstep(0.08, 0.92, gy));
		vec3 crown_tint = mix(vec3(0.97, 0.99, 1.02), vec3(0.89, 0.93, 0.97), smoothstep(0.0, 0.85, gy));
		glyph_rgb *= anodize * crown_tint;

		float reticle = 1.0 - micro_line * (0.5 + 0.5 * sin(v_local.y * 3.14159265));
		glyph_rgb *= reticle;
	}

	float out_a = alpha * v_ink.a;
	if (reveal < 0.999) {
		float w_span = max(1.0, span_x.y - span_x.x);
		float hx = clamp((v_local.x - span_x.x) / w_span, 0.0, 1.0);
		float px_u = 1.25 / w_span;
		float slit_mask = 1.0 - smoothstep(reveal - px_u, reveal + px_u * 0.35, hx);
		out_a *= slit_mask;
		if (reveal > 0.001 && luma >= 0.08) {
			float knife = 1.0 - smoothstep(0.0, px_u * 1.6, abs(hx - reveal));
			glyph_rgb = mix(glyph_rgb, mix(scan_tint, vec3(0.95, 0.98, 1.0), 0.45), knife * 0.78);
		}
	}

	COLOR = vec4(glyph_rgb, out_a);
}
