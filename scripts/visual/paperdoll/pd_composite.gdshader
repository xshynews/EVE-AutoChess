shader_type canvas_item;
render_mode blend_disabled, unshaded;

// EVE PaperDoll 乒乓 GPU 纹理合成器（12 种原版合成模式，D3D12 与 GLES3 逐像素一致）。
// 采样器总数：6（远低于 GLES3 16 上限）。
// 操作在原始 UNORM [0,1] 空间进行，与 D3D11 B8G8R8A8_UNORM 一致。

uniform sampler2D dst_tex : hint_default_black, filter_nearest, repeat_disable;
uniform sampler2D src_tex : hint_default_black, filter_linear, repeat_disable;
uniform sampler2D mask_tex : hint_default_white, filter_linear, repeat_disable;
uniform sampler2D zone_tex : hint_default_black, filter_linear, repeat_disable;
uniform sampler2D overlay_tex : hint_default_black, filter_linear, repeat_disable;
uniform sampler2D pattern_tex : hint_default_black, filter_linear, repeat_enable;

// 0=clear, 1=copyblit, 2=simpleblit, 3=colorizedblit, 4=colorizedcopyblit,
// 5=patternblit, 6=maskednormalblit, 7=twistnormalblit,
// 8=blitintoalpha1(sub), 9=blitintoalpha2(add_mask), 10=blitintoalphawithzones, 11=expandopaque
uniform int op_mode = 0;

uniform vec4 subrect_uv = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec4 source_uvs = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec4 src_rev_uv = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec4 mask_rev_uv = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec4 zone_rev_uv = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec4 overlay_rev_uv = vec4(0.0, 0.0, 1.0, 1.0);

uniform bool src_l8 = false;
uniform bool src_l8a8 = false;
uniform bool mask_l8 = false;
uniform bool mask_l8a8 = false;
uniform bool zone_l8 = false;
uniform bool blit_as_normal = false;
uniform bool use_mask = false;
uniform bool mult_alpha = false;
uniform bool skip_alpha = false;
uniform bool add_alpha = false;
uniform bool use_alpha_test = false;

uniform float strength = 1.0;
uniform float alpha_mult = 1.0;
uniform vec4 clear_color = vec4(0.0, 0.0, 0.0, 0.0);

uniform vec4 color1 = vec4(0.5, 0.5, 0.5, 1.0);
uniform vec4 color2 = vec4(0.5, 0.5, 0.5, 1.0);
uniform vec4 color3 = vec4(0.5, 0.5, 0.5, 1.0);
uniform vec4 pattern_color1 = vec4(0.5, 0.5, 0.5, 1.0);
uniform vec4 pattern_color2 = vec4(0.5, 0.5, 0.5, 1.0);
uniform vec4 pattern_color3 = vec4(0.5, 0.5, 0.5, 1.0);
uniform vec4 pattern_transform = vec4(0.0, 0.0, 1.0, 1.0);
uniform float pattern_rotation = 0.0;
uniform vec2 texel_size = vec2(0.0009765625, 0.001953125);

vec4 sample_cutout(sampler2D t, vec4 rev, vec2 u, out bool inside) {
	vec2 tuv = (u - rev.xy) / max(rev.zw, vec2(1e-6));
	inside = (tuv.x >= 0.0 && tuv.x <= 1.0 && tuv.y >= 0.0 && tuv.y <= 1.0);
	if (!inside) {
		return vec4(0.0);
	}
	return texture(t, tuv);
}

vec4 unpack_src(vec4 raw) {
	if (src_l8a8) {
		if (blit_as_normal) {
			vec2 nxy = raw.rg * 2.0 - 1.0;
			float nz = sqrt(max(1.0 - dot(nxy, nxy), 0.0));
			return vec4(nxy * 0.5 + 0.5, nz * 0.5 + 0.5, 1.0);
		}
		return vec4(raw.r, raw.r, raw.r, raw.g);
	}
	if (src_l8) {
		return vec4(raw.r, raw.r, raw.r, 1.0);
	}
	return raw;
}

float unpack_alpha(vec4 raw, bool is_l8, bool is_l8a8) {
	if (is_l8) return raw.r;
	if (is_l8a8) return raw.g;
	return raw.a;
}

vec4 decode_zone(vec4 raw_z, bool is_l8) {
	if (!is_l8) {
		return raw_z;
	}
	float x = raw_z.r;
	if (x >= 0.5) return vec4(1.0, 1.0, 1.0, 0.0);
	if (x <= 0.164706) return vec4(1.0, x * 6.071428, 0.0, 1.0);
	if (x <= 0.329412) return vec4(1.0, 1.0, (x - 0.164706) * 6.071428, 1.0);
	return vec4(1.0, 0.0, 1.0 - (x - 0.329412) * 6.071428, 1.0);
}

float blend_alpha(float src_a, float dst_a) {
	float s = skip_alpha ? 0.0 : src_a;
	float d = add_alpha ? dst_a : 0.0;
	return clamp(s + d, 0.0, 1.0);
}

vec4 eval_composite(vec2 uv) {
	if (op_mode == 0) {
		return clear_color;
	}
	vec4 dst = texture(dst_tex, uv);
	if (uv.x < subrect_uv.x || uv.x > subrect_uv.z || uv.y < subrect_uv.y || uv.y > subrect_uv.w) {
		return dst;
	}
	if (op_mode == 11) {
		if (dst.a > 0.001) {
			return dst;
		}
		vec3 sum = vec3(0.0);
		float cnt = 0.0;
		for (int dy = -1; dy <= 1; dy++) {
			for (int dx = -1; dx <= 1; dx++) {
				if (dx == 0 && dy == 0) continue;
				vec4 n = texture(dst_tex, clamp(uv + vec2(float(dx), float(dy)) * texel_size, vec2(0.0), vec2(1.0)));
				if (n.a > 0.001) {
					sum += n.rgb;
					cnt += 1.0;
				}
			}
		}
		return cnt > 0.0 ? vec4(sum / cnt, 1.0) : dst;
	}

	vec2 local_uv = (uv - subrect_uv.xy) / max(subrect_uv.zw - subrect_uv.xy, vec2(1e-6));
	vec2 u = mix(source_uvs.xy, source_uvs.zw, local_uv);

	bool in_s = false;
	vec4 raw_s = sample_cutout(src_tex, src_rev_uv, u, in_s);

	if (op_mode == 1) {
		if (!in_s) return dst;
		vec4 s = unpack_src(raw_s);
		return vec4(s.rgb, clamp(s.a * alpha_mult, 0.0, 1.0));
	}
	if (op_mode == 2) {
		bool in_m = false;
		vec4 raw_m = sample_cutout(mask_tex, mask_rev_uv, u, in_m);
		if (!in_s && !in_m) return dst;
		vec4 s = unpack_src(raw_s);
		float ma = in_m ? unpack_alpha(raw_m, mask_l8, mask_l8a8) : 0.0;
		float a = clamp((mult_alpha ? s.a * ma : ma) * strength, 0.0, 1.0);
		if (a <= 0.0001 && !in_s) return dst;
		return vec4(mix(dst.rgb, s.rgb, a), blend_alpha(a, dst.a));
	}
	if (op_mode == 3 || op_mode == 4 || op_mode == 5) {
		bool in_z = false;
		bool in_o = false;
		bool in_m = false;
		vec4 raw_z = sample_cutout(zone_tex, zone_rev_uv, u, in_z);
		vec4 raw_o = sample_cutout(overlay_tex, overlay_rev_uv, u, in_o);
		vec4 raw_m = use_mask ? sample_cutout(mask_tex, mask_rev_uv, u, in_m) : vec4(0.0);
		if (!in_s && !in_m && op_mode != 4) return dst;
		vec4 detail = unpack_src(raw_s);
		vec4 z = in_z ? decode_zone(raw_z, zone_l8) : vec4(0.0);
		vec3 c1 = color1.rgb;
		if (op_mode == 5) {
			float rad = radians(pattern_rotation);
			float cr = cos(rad);
			float sr = sin(rad);
			vec2 pu = local_uv - vec2(0.5);
			vec2 rp = vec2(pu.x * cr - pu.y * sr, pu.x * sr + pu.y * cr) + vec2(0.5);
			vec2 puv = fract((rp + pattern_transform.xy) * pattern_transform.zw);
			vec4 pz = texture(pattern_tex, puv);
			c1 = mix(pz.r * pattern_color1.rgb, pattern_color2.rgb, pz.g);
			c1 = mix(c1, pattern_color3.rgb, pz.b);
		}
		vec3 zc = (z.r * c1) * (1.0 - z.g) + z.g * color2.rgb;
		zc = zc * (1.0 - z.b) + z.b * color3.rgb;
		vec3 rgb = detail.rgb * zc * z.a * 2.0 + detail.rgb * (1.0 - z.a);
		if (in_o) {
			rgb = mix(rgb, raw_o.rgb, raw_o.a);
		}
		float ma = use_mask ? (in_m ? unpack_alpha(raw_m, mask_l8, mask_l8a8) : 0.0) : detail.a;
		float a = clamp(ma * strength, 0.0, 1.0);
		if (op_mode == 4) return vec4(rgb, a);
		if (use_alpha_test && a < 0.003922) return dst;
		if (a <= 0.0001) return dst;
		return vec4(mix(dst.rgb, rgb, a), blend_alpha(a, dst.a));
	}
	if (op_mode == 6) {
		if (!in_s) return dst;
		vec2 nxy = raw_s.rg * 2.0 - 1.0;
		float nz = sqrt(max(1.0 - dot(nxy, nxy), 0.0));
		vec3 nrgb = vec3(nxy * 0.5 + 0.5, nz * 0.5 + 0.5);
		return vec4(mix(dst.rgb, nrgb, clamp(raw_s.a * strength, 0.0, 1.0)), dst.a);
	}
	if (op_mode == 7) {
		if (!in_s) return dst;
		vec2 delta = (raw_s.rg * 2.0 - 1.0) * 0.5 * strength;
		return vec4(clamp(dst.rg + delta, vec2(0.0), vec2(1.0)), dst.b, dst.a);
	}
	if (op_mode == 8) {
		if (!in_s) return dst;
		return vec4(dst.rgb, clamp(dst.a - unpack_alpha(raw_s, src_l8, src_l8a8), 0.0, 1.0));
	}
	if (op_mode == 9) {
		bool in_m = false;
		vec4 raw_m = sample_cutout(mask_tex, mask_rev_uv, u, in_m);
		if (!in_s || !in_m) return dst;
		return vec4(dst.rgb, clamp(dst.a + unpack_alpha(raw_s, src_l8, src_l8a8) * unpack_alpha(raw_m, mask_l8, mask_l8a8), 0.0, 1.0));
	}
	if (op_mode == 10) {
		bool in_m = false;
		bool in_z = false;
		vec4 raw_m = sample_cutout(mask_tex, mask_rev_uv, u, in_m);
		vec4 raw_z = sample_cutout(zone_tex, zone_rev_uv, u, in_z);
		if (!in_s || !in_m) return dst;
		float sa = unpack_alpha(raw_s, src_l8, src_l8a8);
		float ma = unpack_alpha(raw_m, mask_l8, mask_l8a8);
		vec4 z = in_z ? decode_zone(raw_z, zone_l8) : vec4(0.0);
		float zw = (z.r * color1.r) * (1.0 - z.g) + z.g * color1.g;
		zw = zw * (1.0 - z.b) + z.b * color1.b;
		float val = mix(sa, sa * zw, z.a);
		return vec4(dst.rgb, clamp(dst.a + min(ma, val), 0.0, 1.0));
	}
	return dst;
}

void fragment() {
	COLOR = eval_composite(UV);
}
