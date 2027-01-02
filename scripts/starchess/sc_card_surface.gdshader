shader_type canvas_item;
render_mode unshaded;

// The plate is drawn on an oversize rectangle. Work in face coordinates so
// the optical rim, art and stepped rail follow the same transform as the type.
uniform vec2 face;
uniform vec4 tint : source_color;
uniform vec4 silver : source_color;
uniform vec4 gold : source_color;
uniform sampler2D insignia : filter_linear, repeat_disable;
uniform sampler2D portrait : filter_linear, repeat_disable;
uniform vec4 crop;
uniform vec2 center;
uniform vec2 art_size;
uniform float nameplate_y = 213.0;
uniform bool combat_back = false;
uniform float slate_back : hint_range(0.0, 1.0) = 0.0;
uniform float shop_idle : hint_range(0.0, 1.0) = 0.0;
uniform float reserve_tuck : hint_range(0.0, 1.0) = 0.0;
uniform float seed;
uniform float power;
uniform vec2 pointer;
uniform float lift;
uniform float hover_zoom = 0.0;
uniform float frost;
uniform float credit;
uniform float flash;
uniform float scan;
uniform float scan_duration = 0.52;
uniform float dissolve;
uniform int dissolve_mode = 0;
uniform float materialize = 1.0;
uniform int materialize_dir = 0;
uniform float blank_face = 0.0;
uniform float shutdown = 0.0;
uniform float drawer_shutter = 0.0;
uniform float trace = 0.0;
uniform vec4 trace_color : source_color = vec4(0.41, 0.71, 0.84, 1.0);
uniform int tier;
uniform bool promoted;
uniform float tech_t2 = 0.0;
uniform float milestone_rank = 0.0;
uniform vec4 index_ink : source_color;
uniform float copies = 1.0;
uniform bool matching;
uniform bool affordable;
uniform vec4 occ0_xy = vec4(1.0, 0.0, 0.0, 1.0);
uniform vec2 occ0_o = vec2(9999.0);
uniform float occ0_weight = 0.0;
uniform vec4 occ1_xy = vec4(1.0, 0.0, 0.0, 1.0);
uniform vec2 occ1_o = vec2(9999.0);
uniform float occ1_weight = 0.0;
const float OCC_GAP = 3.0;
varying vec2 card;

const vec3 PLATINUM = vec3(0.83, 0.91, 0.98);
const vec3 ICE = vec3(0.52, 0.79, 0.94);

void vertex() {
	card = VERTEX;
}

float sq(float v) {
	return v * v;
}

float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// Exact Plan B concept outer silhouette SDF (negative inside):
// - 20px top-right 45-deg chamfer, 14px bottom-left 45-deg chamfer, 4.5px top-left & 4px bottom-right chamfers
// - Wide shallow trapezoid step-in along the top edge (depth 4.2px)
float hull_plate_sdf(vec2 p, vec2 h) {
	vec2 q = abs(p) - h;
	float box = max(q.x, q.y);
	float tr = (p.x - p.y - (h.x + h.y - 20.0)) * 0.70710678;
	float bl = (-p.x + p.y - (h.x + h.y - 14.0)) * 0.70710678;
	float tl = (-p.x - p.y - (h.x + h.y - 4.5)) * 0.70710678;
	float br = (p.x + p.y - (h.x + h.y - 4.0)) * 0.70710678;
	float d = max(box, max(max(tr, bl), max(tl, br)));

	float cx = p.x + 2.0;
	float top_depth = 4.2 * (1.0 - reserve_tuck);
	float notch_box = max(abs(cx) - 34.0, (p.y + h.y) - top_depth);
	float notch_ramp = (abs(cx) - (34.0 + top_depth) - (p.y + h.y)) * 0.70710678;
	float top_carve = max(notch_box, notch_ramp);
	return max(d, -top_carve);
}

// The optical gap is measured in the covering plate's own pixels.
float occlusion(vec2 point, vec4 basis, vec2 origin, float weight, inout float seam) {
	if (weight <= 0.001) {
		return 1.0;
	}
	vec2 p = basis.xy * point.x + basis.zw * point.y + origin;
	float d = hull_plate_sdf(p - face * 0.5, face * 0.5);
	seam = max(seam, weight * (1.0 - smoothstep(0.15, 0.70, abs(d - 3.3))));
	return mix(1.0, smoothstep(OCC_GAP - 0.8, OCC_GAP + 0.6, d), weight);
}


// The stepped rail leaves a recess for the grip between y=103 and y=206.5.
float rail_right(float y) {
	float width = mix(14.5, 10.0, clamp((y - 92.0) / 6.0, 0.0, 1.0));
	return width * (1.0 - 0.20 * shop_idle);
}

float rail_left(float y) {
	float in_top = clamp((y - 103.0) / 5.5, 0.0, 1.0);
	float out_bot = clamp((y - 201.0) / 5.5, 0.0, 1.0);
	return 5.2 * (in_top - out_bot);
}

// Distance to the ends of each shoe, in face pixels. The notch floor,
// long right span and centre of the bottom edge stay exposed.
float clamp_mask(vec2 pos) {
	vec2 far_edge = face - card;
	float shoulders = (1.0 - smoothstep(21.5, 24.0, card.y)) * smoothstep(26.0, 28.5, abs(pos.x + 2.0));
	float instrument = 1.0 - smoothstep(55.5, 58.0, max(far_edge.x, card.y));
	float heel = 1.0 - smoothstep(41.5, 44.0, max(far_edge.x, far_edge.y));
	float toe = 1.0 - smoothstep(39.5, 42.0, max(card.x, far_edge.y + 14.0));
	return max(max(shoulders, instrument), max(heel, toe));
}

float stroke(float distance_px, float width, float aa) {
	return 1.0 - smoothstep(-aa, aa, abs(distance_px) - width * 0.5);
}

vec3 spine_alloy(float rl, float rr, float grain, float aa, bool is_t2, vec3 inlay) {
	float across = smoothstep(rl, rr, card.x);
	float brush = sin(card.x * 5.2) * 0.025 + grain * 0.02;
	float polish = promoted ? 0.035 : 0.0;
	vec3 rail_col = mix(tint.rgb, silver.rgb, 0.74 + 0.24 * across);
	rail_col *= mix(1.06, 0.88, card.y / face.y) + brush + polish;
	rail_col = mix(rail_col, tint.rgb * 0.66, 1.0 - smoothstep(0.6, 1.6, card.x - rl));
	rail_col = mix(rail_col, mix(silver.rgb, PLATINUM, 0.48), stroke(card.x - (rr - 0.8), 1.0, aa));

	// The rotated serial sits on a milled bed with a shadow and a cut lip.
	if (card.x >= 1.8 && card.x <= rr - 2.4 && card.y < 90.0) {
		float bed = smoothstep(17.5, 18.5, card.y) * (1.0 - smoothstep(87.5, 88.5, card.y));
		rail_col = mix(rail_col, tint.rgb * 0.72, 0.34 * bed);
		rail_col = mix(rail_col, tint.rgb * 0.5, stroke(card.y - 18.0, 1.0, aa));
		rail_col = mix(rail_col, silver.rgb * 1.24, stroke(card.y - 88.0, 1.0, aa));
	}
	float pin_d = length(card - vec2(7.2 * (1.0 - 0.20 * shop_idle), 10.5));
	rail_col = mix(rail_col, vec3(0.30, 0.35, 0.40), 1.0 - smoothstep(2.4, 3.1, pin_d));
	rail_col = mix(rail_col, vec3(0.05, 0.07, 0.09), 1.0 - smoothstep(1.1, 1.7, pin_d));
	if (is_t2) {
		float seam = min(abs(card.y - 95.5), abs(card.y - 204.5));
		rail_col = mix(rail_col, inlay, max(stroke(pin_d - 2.5, 1.0, aa), stroke(seam, 1.2, aa)));
	}
	return rail_col * (affordable ? 1.0 : 0.52) * (1.0 - 0.32 * shop_idle);
}

vec3 copy_channel(float aa) {
	// A single continuous inlay shows progress toward the fourth copy.
	vec3 grip = vec3(0.065, 0.094, 0.120);
	float span = 3.0 + (copies - 1.0) * 20.0;
	float fill = stroke(card.x - 2.0, 1.6, aa) * stroke(card.y - 120.5 - 0.5 * span, span, aa);
	vec3 lit = mix(silver.rgb, PLATINUM, 0.38);
	if (matching) {
		lit = mix(lit, vec3(0.45, 0.96, 0.88), 0.55 + 0.35 * sin(TIME * 4.2));
	}
	return mix(grip, lit, fill);
}

// Optical glass with a single etched datum above the nameplate.
vec4 blueprint_backdrop(vec2 c, vec2 ptr, float lft) {
	// Zero-haze crystal optical glass (no milky acrylic tint; pure crisp transparency + pointer-driven razor glint).
	float d_ar = (c.x + c.y * 0.58) - dot(ptr, vec2(46.0, 28.0));
	float lft_boost = 1.0 + 0.55 * lft;
	float ar_a = (d_ar - 118.0) / 13.0;
	float ar_b = (d_ar - 242.0) / 6.5;
	float ar_sheen = (exp(-(ar_a * ar_a)) * 0.042
			+ exp(-(ar_b * ar_b)) * 0.030) * lft_boost;
	vec3 col = mix(vec3(0.45, 0.60, 0.72), vec3(0.94, 0.98, 1.0), clamp(ar_sheen * 14.0, 0.0, 1.0));

	float base_rule = (1.0 - smoothstep(0.0, 0.75, abs(c.y - nameplate_y)))
			* step(22.0, c.x) * step(c.x, face.x - 14.0);
	float tech = base_rule * 0.24;
	// Preserve the original etching solely on the read-only combat hand tabs.
	if (combat_back) {
		vec2 ul = c - vec2(43.0, 37.0);
		float in_ul = step(abs(ul.x), 18.0) * step(abs(ul.y), 18.0);
		vec2 ulg = abs(fract((ul + 4.5) / 9.0) - 0.5) * 9.0;
		vec2 rulings = vec2(1.0) - smoothstep(vec2(0.0), vec2(1.0), ulg);
		float ul_grid = in_ul * (rulings.x + rulings.y);
		tech += ul_grid * 0.10;
	}
	col += vec3(0.66, 0.82, 0.94) * tech;
	float tech_alpha = clamp(tech * 3.4, 0.0, 1.0);
	return vec4(col, tech_alpha);
}

// Hull and mirror share the same projection. The mirror never receives rim light.
vec4 hull_with_reflection(vec3 under, vec2 p, float pixel, vec3 reflection, out float hull_contour) {
	// Fit the occupied alpha bounds uniformly, reserving parallax at both edges.
	vec2 room = art_size * (1.0 + 0.045 * max(power, hover_zoom));
	float safe_half = min(center.x - 14.5, face.x - center.x) - 12.5 * pixel - abs(pointer.x) * 1.4;
	room.x = max(1.0, min(room.x, min(art_size.x + 4.0, 2.0 * safe_half)));
	vec2 fit = room / crop.zw;
	float scale = min(fit.x, fit.y);
	vec2 tex_size = vec2(textureSize(portrait, 0));
	vec2 step_uv = 1.0 / (scale * tex_size);

	float ref_alpha = 0.0;
	// Soft dark mirror reflection directly beneath the hull.
	vec2 ref_p = vec2(p.x, -(p.y - 54.0) * 1.15 - 12.0);
	vec2 ref_uv = (crop.xy + crop.zw * 0.5 + ref_p / scale) / tex_size;
	if (p.y > 18.0 && p.y < 88.0 && ref_uv.x > 0.0 && ref_uv.x < 1.0 && ref_uv.y > 0.0 && ref_uv.y < 1.0) {
		float fade = (1.0 - smoothstep(20.0, 84.0, p.y)) * smoothstep(16.0, 30.0, p.y);
		vec4 ref_s = 0.5 * (texture(portrait, ref_uv + vec2(0.0, step_uv.y * 2.0))
				+ texture(portrait, ref_uv - vec2(0.0, step_uv.y * 2.0)));
		ref_alpha = ref_s.a * fade * 0.34 * (1.0 - slate_back);
		under = mix(under, under + ref_s.rgb * 0.42, ref_alpha);
	}

	// Main ship hull (4-tap subpixel AA).
	vec2 uv = (crop.xy + crop.zw * 0.5 + p / scale) / tex_size;
	vec2 d = step_uv * pixel * 0.25;
	vec4 ship = 0.25 * (texture(portrait, uv + d) + texture(portrait, uv - d)
			+ texture(portrait, uv + vec2(d.x, -d.y)) + texture(portrait, uv - vec2(d.x, -d.y)));

	vec3 luma = vec3(0.3, 0.59, 0.11);
	float value = dot(ship.rgb, luma);
	float dark = 1.0 - smoothstep(0.10, 0.34, value);
	float rim = 0.0;
	hull_contour = 0.0;
	if ((ship.a > 0.0 && dark > 0.0) || materialize < 0.999 || dissolve > 0.001) {
		vec2 dx = vec2(step_uv.x * 1.35, 0.0);
		vec2 dy = vec2(0.0, step_uv.y * 1.35);
		vec4 gx = texture(portrait, uv + dx) - texture(portrait, uv - dx);
		vec4 gy = texture(portrait, uv + dy) - texture(portrait, uv - dy);
		vec2 gradient = vec2(gx.a, gy.a);
		float alpha_grad = length(gradient);
		// Use alpha alone for the grazing light so panel seams stay dark.
		float incidence = dot(gradient, vec2(0.8, 0.6)) / max(alpha_grad, 0.001);
		rim = dark * smoothstep(0.12, 0.90, alpha_grad) * (0.52 + 0.24 * incidence);
		float luma_grad = length(vec2(dot(gx.rgb, luma), dot(gy.rgb, luma))) * ship.a;
		hull_contour = clamp(alpha_grad * 1.15 + luma_grad * 1.65, 0.0, 1.0);
	}

	float shadow = texture(portrait, uv - step_uv * (vec2(1.0, 5.0) - pointer * 2.0)).a;
	under *= 1.0 - shadow * 0.46;
	vec3 metal = pow(ship.rgb, vec3(0.86)) * (affordable ? 1.24 : 0.74);
	float lift_shadow = 0.085 * (1.0 - smoothstep(0.0, 0.14, value));
	metal += vec3(0.56, 0.76, 0.92) * (rim + lift_shadow);
	metal += reflection * (0.08 + 0.36 * dot(metal, vec3(0.3, 0.6, 0.1)));
	metal *= 1.0 - 0.16 * shop_idle;
	return vec4(mix(under, metal, ship.a), clamp(max(ship.a, ref_alpha * 0.5), 0.0, 1.0));
}

void fragment() {
	vec2 half_size = face * 0.5;
	vec2 pos = card - half_size;
	vec2 p = card - center;
	float edge = -hull_plate_sdf(pos, half_size);
	float pixel = max(length(dFdx(card)), 0.001);
	float aa = pixel * 0.55;
	float grain = hash(floor(card * 1.6)) - 0.5;
	bool is_t2 = tech_t2 > 0.5;

	vec3 reflection = vec3(0.0);
	if (lift > 0.0) {
		float incidence_x = pos.x + pos.y * (0.40 + pointer.x * 0.13);
		float band = incidence_x - dot(pointer, vec2(131.0, 58.0));
		float glint = exp(-band * band / 1670.0) + 0.56 * exp(-pow(abs(band + 23.0), 2.0) / 36.0);
		reflection = mix(vec3(0.85, 0.90, 0.95), silver.rgb, 0.25) * glint * lift * (is_t2 ? 0.92 : 0.55);
	}

	// Etched blueprint on clear optical glass.
	vec4 bp = blueprint_backdrop(card, pointer, lift);
	vec3 base = bp.rgb;
	float tech_alpha = bp.a;
	if (!affordable) {
		base *= 0.68;
	}

	// Project the three extraction modes onto the same hull and rim masks.
	vec2 warp_shift = vec2(0.0);
	float solid_keep = 1.0;
	float wake_contour_k = 0.0;
	float blueprint_k = 0.0;
	float salvage_clamp_k = 0.0;
	float laser_blade = 0.0;
	float laser_core = 0.0;
	float wake_curtain = 0.0;
	vec3 fx_energy_col = (is_t2 || matching) ? PLATINUM : ICE;

	if (dissolve > 0.001) {
		float y_u = card.y / max(face.y, 1.0);
		if (dissolve_mode == 1) {
			// Salvage clamps the hull before the lateral shear.
			fx_energy_col = PLATINUM;
			float cut_y = mix(-0.04, 1.08, smoothstep(0.0, 0.92, dissolve));
			float behind = cut_y - y_u;

			salvage_clamp_k = smoothstep(0.0, 0.08, dissolve) * step(behind, 0.02);
			blueprint_k = smoothstep(-0.32, 0.0, behind) * (1.0 - smoothstep(0.0, 0.03, behind));
			solid_keep = 1.0 - smoothstep(-0.010, 0.012, behind);

			if (behind > 0.0) {
				float band_id = floor(card.y / 9.0);
				float dir = (mod(band_id, 2.0) < 0.5) ? -1.0 : 1.0;
				float wake_u = clamp(behind / 0.26, 0.0, 1.0);
				float pinch_x = (face.x * 0.5 - card.x) * wake_u * 0.22;
				warp_shift = vec2(dir * wake_u * 18.0 + pinch_x, -wake_u * 5.0);
				float rib_gap = step(0.24, fract(card.y / 4.5));
				wake_contour_k = sq(1.0 - wake_u) * (0.45 + 0.55 * rib_gap);
				wake_curtain = exp(-behind * 18.0) * 0.34 * rib_gap;
			}
			float beam_px = abs(behind) * face.y;
			laser_core = exp(-sq(beam_px / 1.35)) * step(0.005, dissolve) * step(dissolve, 0.97);
			laser_blade = exp(-sq(beam_px / 2.85)) * step(0.005, dissolve) * step(dissolve, 0.97);
		} else if (dissolve_mode == 2) {
			// Shop extraction travels down the card.
			float cut_y = mix(-0.04, 1.06, smoothstep(0.0, 0.93, dissolve));
			float behind = cut_y - y_u;

			float pre_lock = smoothstep(0.0, 0.09, dissolve);
			blueprint_k = pre_lock * smoothstep(-0.34, 0.0, behind) * (1.0 - smoothstep(0.0, 0.028, behind));
			solid_keep = 1.0 - smoothstep(-0.010, 0.012, behind);

			if (behind > 0.0) {
				float wake_u = clamp(behind / 0.22, 0.0, 1.0);
				warp_shift = vec2(0.0, -wake_u * 14.0);
				float scan_line = 0.58 + 0.42 * step(0.32, fract(card.y / 3.5));
				wake_contour_k = pow(max(1.0 - wake_u, 0.0), 1.75) * scan_line;
				wake_curtain = exp(-behind * 18.5) * 0.30 * scan_line;
			}
			float scan_px = abs(behind) * face.y;
			laser_core = exp(-sq(scan_px / 1.25)) * step(0.005, dissolve) * step(dissolve, 0.97);
			laser_blade = exp(-sq(scan_px / 2.65)) * step(0.005, dissolve) * step(dissolve, 0.97);
		} else {
			// Deployment rises from the lower chamfer.
			float x_norm_c = (card.x - face.x * 0.5) / max(face.x * 0.5, 1.0);
			float x_arch = sq(x_norm_c) * 0.028;
			float front_y = mix(1.01, -0.14, smoothstep(0.0, 0.88, dissolve));
			float behind = (y_u + x_arch) - front_y;

			float pre_lock = smoothstep(0.0, 0.10, dissolve);
			blueprint_k = pre_lock * smoothstep(-0.28, -0.005, behind) * (1.0 - smoothstep(-0.005, 0.025, behind));
			solid_keep = 1.0 - smoothstep(-0.010, 0.012, behind);

			if (behind > 0.0) {
				float wake_u = clamp(behind / 0.24, 0.0, 1.0);
				warp_shift = vec2(0.0, wake_u * 11.0);
				float scan_line = 0.62 + 0.38 * step(0.35, fract(card.y / 3.5));
				wake_contour_k = pow(max(1.0 - wake_u, 0.0), 1.65) * scan_line;
				wake_curtain = exp(-behind * 17.0) * 0.28 * scan_line;
			}
			float scan_px = abs(behind) * face.y;
			laser_core = exp(-sq(scan_px / 1.25)) * step(0.005, dissolve) * step(dissolve, 0.96);
			laser_blade = exp(-sq(scan_px / 2.55)) * step(0.005, dissolve) * step(dissolve, 0.96);
		}
	}

	float ship_alpha = 0.0;
	float hull_contour = 0.0;
	if (edge > -aa && card.y < 232.0 && crop.z > 0.0) {
		vec2 local = p + warp_shift - pointer * vec2(1.4, 1.8);
		local.y -= local.x * pointer.x * 0.016;
		vec4 hull = hull_with_reflection(base, local, pixel, reflection, hull_contour);
		base = hull.rgb;
		ship_alpha = hull.a;
		if (salvage_clamp_k > 0.001) {
			float luma = dot(base, vec3(0.299, 0.587, 0.114));
			vec3 cold = mix(base, ICE * luma, 0.66) * 0.52;
			cold += ICE * hull_contour * (0.08 + 0.14 * salvage_clamp_k);
			base = mix(base, cold, salvage_clamp_k * ship_alpha);
		}
		if (blueprint_k > 0.005) {
			base = mix(base, fx_energy_col, clamp(hull_contour * blueprint_k, 0.0, 0.92));
		}
		base += flash * silver.rgb * 0.22 * (1.0 - smoothstep(190.0, 232.0, card.y));
	}

	base += grain * 0.008;
	vec3 plain_hull = base;

	// Traveling specular sweep. Only upgraded hardware carries the filament.
	float diagonal = card.x + card.y * 0.48;
	float sweep = diagonal - mix(-80.0, 450.0, scan);
	float foil = 0.0;
	if (is_t2) {
		float x = diagonal + 120.0 - fract(TIME / 6.0 + seed) * 1170.0;
		foil = exp(-x * x / 1550.0) + 0.38 * exp(-pow(abs(x - 48.0), 2.0) / 56.0);
		base += PLATINUM * foil * (0.09 + grain * 0.03);
	}
	base += vec3(0.82, 0.88, 0.94) * 0.14 * exp(-sweep * sweep / 1350.0);
	base += reflection * (0.036 + 0.016 * grain + 0.10 * exp(-abs(edge - 4.0)));

	float edge_refract = exp(-max(edge, 0.0) * 1.15);
	base += vec3(0.72, 0.88, 0.98) * edge_refract * 0.045;
	float inner_contour = 1.0 - smoothstep(0.0, 0.35 + aa, abs(edge - 8.5));

	// Only the printed field gets a dark backing. Leave the exposed bevel,
	// level slits and spine to their original materials and masks below.
	float print_y = card.y - nameplate_y;
	float backing = (0.70 * smoothstep(-26.0, 6.0, print_y) + 0.30 * smoothstep(1.0, 19.0, print_y))
			* smoothstep(2.0, 5.5, edge) * smoothstep(14.0, 19.0, card.x);
	base = mix(base, vec3(0.016, 0.028, 0.046), backing);

	float clamp_zone = clamp_mask(pos);
	float rim_w = mix(0.95, 1.9, clamp_zone);
	float rim_mask = 1.0 - smoothstep(rim_w - aa, rim_w + aa, edge);
	float rim_alpha = rim_mask * mix(0.22 + 0.22 * lift, 0.86 + 0.08 * lift, clamp_zone);
	vec3 inlay = mix(PLATINUM, gold.rgb, 0.52) + vec3(0.25 * foil);
	if (edge < 5.5 + aa) {
		float incidence = clamp(0.52 - pos.x / face.x * 0.63 - pos.y / face.y * 0.57, 0.0, 1.0);
		float spec = exp(-sq((diagonal - 62.0) / 47.0)) + 0.64 * exp(-sq((diagonal - 320.0) / 39.0));
		vec3 glass_rim_col = mix(vec3(0.34, 0.44, 0.54), PLATINUM, clamp(spec * 0.45 + lift * 0.25, 0.0, 1.0));
		float ridge = 1.0 - smoothstep(0.35, 1.65, edge);
		float polish = clamp(0.42 * incidence + 0.38 * ridge + 0.36 * spec + grain * 0.10, 0.0, 1.0);
		vec3 titanium = mix(vec3(0.20, 0.25, 0.31), vec3(0.46, 0.54, 0.63), polish);
		titanium = mix(titanium, silver.rgb, 0.16) + reflection * 0.22;
		vec3 bevel = mix(glass_rim_col, titanium, clamp_zone);
		if (trace > 0.001 && trace < 0.999) {
			float front = mix(-40.0, face.y + 40.0, trace);
			float band = exp(-sq((card.y - front) / 14.0));
			float intensity = dot(trace_color.rgb, vec3(0.299, 0.587, 0.114));
			bevel = mix(bevel, mix(ICE, PLATINUM, intensity), band * (1.0 - trace));
		}
		base = mix(base, bevel, rim_mask);
		// Follow the same SDF around the chamfer and both notch shoulders.
		if (is_t2) {
			float filament = stroke(edge - 2.35, 0.85, aa) * clamp_zone;
			base = mix(base, inlay, filament);
			rim_alpha = max(rim_alpha, filament);
		}
		if (tier >= 3 && card.x > face.x - 46.0 && card.y < 46.0) {
			float groove = stroke(edge - 4.8, 0.85, aa);
			base = mix(base, tier == 5 ? silver.rgb * 0.95 : titanium, groove);
			rim_alpha = max(rim_alpha, groove * 0.94);
		}
		base *= 1.0 - 0.45 * shop_idle;
	}

	// Optical slits share the nameplate datum and are clipped with the face.
	float slit = 0.0;
	if (abs(print_y) < 0.65 + aa && card.x >= 22.0 - aa && card.x <= 56.0 + aa) {
		float i = floor((card.x - 19.5) / 13.0);
		float threshold = i < 1.0 ? 10.0 : (i < 2.0 ? 40.0 : 100.0);
		vec3 lit = i < 1.0 ? ICE : (i < 2.0 ? PLATINUM : mix(PLATINUM, index_ink.rgb, 0.45));
		slit = stroke(card.x - (26.0 + i * 13.0), 8.0, aa) * stroke(print_y, 1.3, aa);
		base = mix(base, milestone_rank >= threshold ? lit : vec3(0.18, 0.24, 0.30), slit);
	}

	// The opaque rail and its recessed insert cover the left edge of the pane.
	float rr = rail_right(card.y);
	float rl = rail_left(card.y);
	float in_rail = smoothstep(rl - aa, rl + aa, card.x) * (1.0 - smoothstep(rr - aa, rr + aa, card.x));
	float in_grip_zone = 1.0 - smoothstep(rl - 1.5 - aa, rl - 1.5 + aa, card.x);
	float in_left_channel = (1.0 - in_rail) * (1.0 - smoothstep(rr + 1.8 - aa, rr + 1.8 + aa, card.x));
	base = mix(base, vec3(0.018, 0.022, 0.028), in_left_channel * step(0.0, edge));
	if (rl > 2.0 && in_grip_zone > 0.001) {
		base = mix(base, copy_channel(aa), in_grip_zone);
	}
	if (in_rail > 0.001) {
		base = mix(base, spine_alloy(rl, rr, grain, aa, is_t2, inlay), in_rail);
	}

	// Reversible ice-blue lock frost.
	if (frost > 0.0) {
		float front = diagonal - mix(-68.0, 437.0, frost);
		float frozen = 1.0 - smoothstep(-27.0, 27.0, front + grain * 8.0);
		float sheen = exp(-front * front / 990.0) + 0.45 * exp(-front * front / 19.0);
		float lip = exp(-max(edge, 0.0) * 0.092);
		vec3 ice = vec3(0.48, 0.83, 1.0);
		base = mix(base, ice, frozen * (0.032 + lip * (0.33 + grain * 0.16)));
		base += ice * sheen * (0.11 + lip * 0.32);
	}
	base += inlay * credit * (0.04 + 0.55 * clamp_zone * exp(-abs(edge - 2.5) * 0.28));

	float coverage = smoothstep(-aa, aa, edge);
	vec2 offset = vec2(0.0, 3.0 + lift * 5.0) - pointer * 4.0;
	// Clear glass casts only an ultra-faint edge shadow (no heavy opaque dark drop-shadow).
	float shadow = (0.09 + 0.06 * lift) *
			(1.0 - smoothstep(-1.0, 8.0 + 4.0 * lift, hull_plate_sdf(pos - offset, half_size)));
	vec3 outside = vec3(0.005, 0.010, 0.018);
	if (is_t2) {
		outside += inlay * 0.28 * clamp_zone * exp(min(edge, 0.0) * 0.42);
		shadow = max(shadow, (1.0 - smoothstep(1.2, 8.5, -edge)) * 0.16 * clamp_zone);
	}
	if (matching) {
		float pulse = 0.72 + 0.20 * sin(TIME * 3.8);
		// Keep the merge cue on the hardware so it cannot close the glass spans.
		float hardware = max(clamp_zone, 1.0 - smoothstep(10.0, 14.5, card.x));
		outside += vec3(0.36, 0.90, 0.82) * pulse * hardware * exp(min(edge, 0.0) * 0.44);
		shadow = max(shadow, (1.0 - smoothstep(1.2, 8.5, -edge)) * 0.42 * hardware);
	}

	outside *= (1.0 - 0.45 * shop_idle) * (1.0 - reserve_tuck);

	// Keep the glass clear behind the etching, hull, and metalwork.
	float d_glint = (card.x + card.y * 0.58) - dot(pointer, vec2(46.0, 28.0));
	float glint_a = (exp(-sq((d_glint - 118.0) / 11.5)) * 0.030
			+ exp(-sq((d_glint - 242.0) / 6.0)) * 0.020) * (1.0 + 0.65 * lift);
	float glass_alpha = 0.012 + glint_a + edge_refract * 0.055;
	glass_alpha = max(glass_alpha, tech_alpha * 0.48);
	glass_alpha = max(glass_alpha, inner_contour * (0.075 + 0.035 * lift));
	glass_alpha = max(glass_alpha, max(rim_alpha, slit));
	glass_alpha = max(glass_alpha, clamp(in_rail + in_grip_zone + in_left_channel * 0.88, 0.0, 1.0));
	glass_alpha = max(glass_alpha, clamp(ship_alpha * 1.15, 0.0, 1.0));
	glass_alpha = clamp(glass_alpha + frost * 0.22 + flash * 0.18, 0.0, 1.0);

	float alpha_body = glass_alpha;
	// A matte card already has a solid print field. Increasing the glass
	// coverage here would light the transition above the name like a second rim.
	alpha_body = max(alpha_body, backing * (1.0 - slate_back));
	// Put obsidian behind the optics, before the silhouette, wipes and fan masks.
	float matte = combat_back ? 1.0 : slate_back;
	if (matte > 0.0) {
		vec3 slate = mix(vec3(0.075, 0.122, 0.17), vec3(6.0, 11.0, 18.0) / 255.0,
				smoothstep(0.0, nameplate_y - 26.0, card.y));
		float cover = (1.0 - alpha_body) * matte;
		base = mix(base, slate, cover / max(alpha_body + cover, 0.00001));
		alpha_body += cover;
		// The reserve retains the same moving hull, without the rail, foil or type bed.
		if (reserve_tuck > 0.0) {
			vec3 reserve = mix(slate * 0.73, plain_hull * 0.82, clamp(ship_alpha * 1.15, 0.0, 1.0));
			reserve = mix(reserve, vec3(0.19, 0.28, 0.35), 1.0 - smoothstep(1.0 - aa, 1.0 + aa, edge));
			base = mix(base, reserve, reserve_tuck);
		}
	}
	float spine_mask = clamp(in_rail + in_grip_zone, 0.0, 1.0) * (1.0 - reserve_tuck);

	// V8 materialization prints from the top (0) or the bottom (1).
	if (materialize < 0.999) {
		float raw_y = card.y / max(face.y, 1.0);
		float y_norm = (materialize_dir == 1) ? (1.0 - raw_y) : raw_y;
		// Travel past both ends so the feather leaves no trace at rest.
		float rail_lead = mix(-0.02, 1.04, clamp(materialize * 1.55, 0.0, 1.0));
		float scan_front = mix(-0.06, 1.08, smoothstep(0.04, 0.96, materialize));
		float solid_printed = 1.0 - smoothstep(scan_front - 0.025, scan_front + 0.008, y_norm);
		float rail_printed = 1.0 - smoothstep(rail_lead - 0.04, rail_lead + 0.015, y_norm);
		float cut_mask = mix(solid_printed, max(solid_printed, rail_printed), spine_mask);

		// The leading wireframe shows only the hull contours and the chamfer.
		float wire_blueprint = clamp(hull_contour * 1.28 + rim_mask * 0.82, 0.0, 1.0);
		float ahead_mask = (1.0 - solid_printed) * smoothstep(0.0, 0.18, materialize);
		vec3 wire_col = (is_t2 || matching) ? PLATINUM : ICE;
		float knife_px = (y_norm - scan_front) * face.y;
		float knife_core = exp(-sq(knife_px / 1.45)) * step(0.01, materialize) * step(materialize, 0.985);
		float knife_wake = exp(clamp(knife_px, -22.0, 0.0) / 7.5) * step(knife_px, 0.5)
				* step(0.01, materialize) * step(materialize, 0.985) * 0.34;
		vec3 knife_col = mix(wire_col, vec3(0.95, 0.99, 1.0), 0.65);

		base = mix(base, wire_col * 1.12, ahead_mask * clamp(wire_blueprint + 0.12, 0.0, 1.0));
		base = mix(base, wire_col * 1.16, knife_wake);
		base = mix(base, knife_col * 1.28, clamp(knife_core, 0.0, 1.0));
		float wire_alpha = ahead_mask * wire_blueprint * 0.78;
		alpha_body = clamp(alpha_body * cut_mask + (wire_alpha + knife_core * 0.96 + knife_wake * 0.55) * step(0.0, edge), 0.0, 1.0);
		shadow *= materialize;
	}

	// V8 shutdown closes five louvers from the bottom up.
	if (shutdown > 0.001) {
		float y_norm = clamp(card.y / max(face.y, 1.0), 0.0, 1.0);
		float deindex_y = mix(1.05, -0.08, smoothstep(0.0, 0.88, shutdown));
		float above_deindex = 1.0 - smoothstep(deindex_y - 0.025, deindex_y + 0.010, y_norm);

		float band_idx = floor(clamp(y_norm, 0.0, 0.999) * 5.0);
		float band_v = fract(y_norm * 5.0);
		float band_stagger = (4.0 - band_idx) * 0.075;
		float row_close = clamp(shutdown * 1.32 - band_stagger, 0.0, 1.0);

		float x_span = max(face.x - rr, 1.0);
		float x_u = clamp((card.x - rr) / x_span, 0.0, 1.0);
		float x_keep = 1.0 - smoothstep(1.0 - row_close - 0.035, 1.0 - row_close + 0.015, x_u);
		float v_slit = step(abs(band_v - 0.5) * 2.0, mix(1.02, 0.34, row_close));
		float glass_keep = x_keep * v_slit * above_deindex;

		float shear_edge = exp(-sq((x_u - (1.0 - row_close)) * x_span / 2.2))
				* step(0.02, row_close) * step(row_close, 0.98) * step(rr, card.x) * above_deindex;
		float wipe_edge = exp(-sq((y_norm - deindex_y) * face.y / 2.2))
				* step(0.01, shutdown) * step(shutdown, 0.96);

		float rail_fold = clamp((shutdown - 0.18) / 0.80, 0.0, 1.0);
		float rail_end = mix(1.04, -0.02, rail_fold);
		float spine_keep = 1.0 - smoothstep(rail_end - 0.035, rail_end + 0.015, y_norm);
		float final_keep = mix(glass_keep, spine_keep, spine_mask);

		vec3 retract_col = ICE;
		float hot_edge = clamp(shear_edge * 0.82 + wipe_edge, 0.0, 1.0);
		base = mix(base, retract_col * 1.26, hot_edge);
		alpha_body = clamp(alpha_body * final_keep + hot_edge * 0.92 * step(0.0, edge), 0.0, 1.0);
		shadow *= 1.0 - smoothstep(0.0, 0.55, shutdown);
	}

	// Deployment, salvage, and shop extraction retract the rail behind the cut.
	if (dissolve > 0.001) {
		bool top_down_cut = (dissolve_mode == 1 || dissolve_mode == 2);
		float spine_start = top_down_cut ? 0.20 : 0.36;
		float spine_prog = clamp((dissolve - spine_start) / (1.0 - spine_start), 0.0, 1.0);
		float y_norm = card.y / max(face.y, 1.0);
		float spine_y = top_down_cut ? (1.0 - y_norm) : y_norm;
		float spine_alive = 1.0 - smoothstep(1.0 - spine_prog - 0.035, 1.0 - spine_prog + 0.015, spine_y);
		float spine_tip = exp(-sq((spine_y - (1.0 - spine_prog)) * face.y / 2.6))
				* step(0.02, spine_prog) * step(spine_prog, 0.98) * spine_mask;

		float ghost_contour = clamp((hull_contour * 1.38 + rim_mask * 0.78) * wake_contour_k, 0.0, 1.0);
		float combined_alive = mix(solid_keep, max(solid_keep, spine_alive), spine_mask);
		float wake_alpha = clamp(ghost_contour * 0.90 + wake_curtain + laser_blade * 0.96 + spine_tip, 0.0, 1.0);

		vec3 core_col = mix(fx_energy_col, vec3(1.0), 0.62);
		base = mix(base, fx_energy_col * 1.18, clamp(ghost_contour + wake_curtain * 1.6, 0.0, 1.0) * (1.0 - solid_keep));
		base = mix(base, fx_energy_col * 1.22, clamp(laser_blade, 0.0, 1.0));
		base = mix(base, core_col * 1.28, clamp(laser_core + spine_tip, 0.0, 1.0));
		alpha_body = clamp(alpha_body * combined_alive + wake_alpha * step(0.0, edge), 0.0, 1.0);
		// The beam has left the plate. Fade its trailing wireframe before recycling the slot.
		alpha_body *= 1.0 - smoothstep(0.92, 1.0, dissolve);
		shadow *= 1.0 - smoothstep(0.0, 0.40, dissolve);
	}

	if (blank_face > 0.001) {
		float keep_f = clamp(1.0 - blank_face, 0.0, 1.0);
		alpha_body *= keep_f;
		shadow *= keep_f;
	}

	// Drawer close only. A travelling aperture keeps the left alloy rail
	// full-width while the crystal and hull retract together behind it.
	if (drawer_shutter > 0.0) {
		float lip = mix(face.x + 2.0, rr + 1.8, drawer_shutter);
		float keep = 1.0 - smoothstep(lip - aa, lip + aa, card.x);
		float glint = (1.0 - smoothstep(0.0, 1.6, abs(card.x - lip + 0.7)))
				* sin(3.14159265 * drawer_shutter);
		base = mix(base, ICE, glint * 0.68);
		alpha_body = max(alpha_body, glint * 0.66) * keep;
		shadow *= keep * (1.0 - drawer_shutter);
	}

	// Resolve fractional pixels once at the silhouette, including the shadow.
	float plate_a = alpha_body * coverage;
	float shadow_a = shadow * (1.0 - coverage);
	float seam = 0.0;
	float mask0 = occlusion(card, occ0_xy, occ0_o, occ0_weight, seam);
	float mask1 = occlusion(card, occ1_xy, occ1_o, occ1_weight, seam);
	plate_a *= mask0 * mask1;
	shadow_a *= mask0 * mask1;
	base += ICE * (0.06 * seam * max(rim_mask, ship_alpha));
	float alpha = plate_a + shadow_a;
	vec3 rgb = (base * plate_a + outside * shadow_a) / max(alpha, 0.00001);
	COLOR = vec4(rgb, alpha) * COLOR;
}
