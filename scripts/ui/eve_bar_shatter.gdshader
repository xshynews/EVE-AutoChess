shader_type canvas_item;
render_mode unshaded;

// GPU Anisotropic Crystalline Cleavage & Supersonic Fracture Shader V2 for EVE Combat Health Bars:
// - Phase 1 (0.00..hitstop_u): Preserves crisp internal armor/trail/tick/capacitor anatomy while concentrating
//   white-hot energy strictly along the razor oblique sever cut and propagating sub-pixel diagonal cleavage seams.
// - Phase 2 (hitstop_u..1.0): Staggered supersonic fracture wave propagation outward from impact_x (outer wings
//   stay in stressed cracked state until the shock front reaches them, then snap into 3D rigid-body rotation),
//   anisotropic 11x3 diagonal crystal wedges/splinters + larger outer hull end-caps, tight 0.55px directional
//   anti-halation etch, 24 tumbling micro-crystalline slivers, and surgical 0.85px EVE flatline calipers.

uniform vec2 bar_size = vec2(84.0, 11.0);
uniform float progress = 0.0;      // 0..1 over EXIT_SHATTER (0.72s)
uniform float hitstop_u = 0.118;   // ~0.085s / 0.72s
uniform float impact_u = 0.52;     // Normalized horizontal lethal impact point (0.18..0.82)
uniform float trail_u = 0.36;      // Remaining golden lethal damage trail fraction at death
uniform float cap_u = 0.45;        // Remaining capacitor fraction at death
uniform int team = 1;              // 0 = friendly (cryo-cyan/emerald), 1 = enemy (crimson/violet)
uniform int star_tier = 0;         // 0 = 1-star, 1 = 2-star, 2 = 3-star champagne end-caps
uniform float seed = 1.0;

varying vec2 local_px;

const int COLS = 11;
const int ROWS = 3;

void vertex() {
	// Quad is drawn from (-PAD) to (bar_size + PAD), so VERTEX is directly in bar-local logical pixels.
	local_px = VERTEX;
}

float sq(float v) {
	return v * v;
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec3 hash32(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yxz + 33.33);
	return fract((p3.xxy + p3.yzz) * p3.zyx);
}

// Smooth C1 monotonic warp clustering Voronoi seeds tightly around impact_u for sharp inner splinters
// while stretching outer column spacing so end-cap pieces hold bold structural hull silhouettes.
float impact_warp_u(float t, float u0) {
	t = clamp(t, 0.0, 1.0);
	if (t <= u0) {
		float s = clamp(1.0 - t / max(u0, 0.001), 0.0, 1.0);
		float ws = 0.54 * s + 0.46 * pow(max(s, 0.0001), 1.82);
		return u0 * (1.0 - ws);
	} else {
		float s = clamp((t - u0) / max(1.0 - u0, 0.001), 0.0, 1.0);
		float ws = 0.54 * s + 0.46 * pow(max(s, 0.0001), 1.82);
		return u0 + (1.0 - u0) * ws;
	}
}

// Anisotropic diagonal cleavage metric M * d and M^T * M * d.
// Produces exact straight planar Voronoi bisectors tilted into elongated angular splinters/wedges.
vec2 crystal_xform(vec2 d, float c_sign) {
	return vec2(d.x * 0.78 + d.y * 0.64 * c_sign, d.y * 1.36 - d.x * 0.20 * c_sign);
}

vec2 crystal_mtm(vec2 d, float c_sign) {
	vec2 md = crystal_xform(d, c_sign);
	return vec2(md.x * 0.78 - md.y * 0.20 * c_sign, md.x * 0.64 * c_sign + md.y * 1.36);
}

// Deterministic Voronoi seed position inside [0..bar_size.x] x [0..bar_size.y] for cell (c, r).
vec2 cell_seed(int c, int r, float u0, float c_sign) {
	vec3 rnd = hash32(vec2(float(c) * 4.3 + seed * 13.1, float(r) * 8.7 + seed * 5.9));
	float row_shift = (float(r) - 1.0) * 0.30 * c_sign;
	float jx = clamp(0.5 + row_shift + (rnd.x - 0.5) * 0.56, 0.07, 0.93);
	float t_raw = (float(c) + jx) / float(COLS);
	float x = impact_warp_u(t_raw, u0) * bar_size.x;

	float rh = bar_size.y / float(ROWS);
	float jy = clamp(0.5 + (rnd.y - 0.5) * 0.68, 0.14, 0.86);
	float y = (float(r) + jy) * rh;
	return vec2(x, y);
}

// Exact analytical SDF of the EVE Unit Bar silhouette (including 2/3-star open chamfered end-caps).
float bar_silhouette_sdf(vec2 q) {
	float cap_pad = (star_tier > 0) ? 4.0 : 0.0;
	vec2 half_s = bar_size * 0.5;
	vec2 p = q - half_s;
	vec2 d = abs(p) - half_s;
	float box = max(d.x, d.y);
	if (star_tier > 0) {
		float chamfer = (abs(p.x) + abs(p.y) - (half_s.x + half_s.y - cap_pad)) * 0.70710678;
		box = max(box, chamfer);
	}
	return box;
}

// Reconstructs the exact multi-layer pixel color of eve_unit_bar.gd at rest coordinate q.
vec3 sample_bar_anatomy(vec2 q) {
	float cap_pad = (star_tier > 0) ? 4.0 : 0.0;
	float rail_x0 = cap_pad + 1.0;
	float rail_w = max(16.0, bar_size.x - 2.0 - cap_pad * 2.0);
	float u = clamp((q.x - rail_x0) / rail_w, 0.0, 1.0);

	vec3 trough = (team == 0) ? vec3(0.094, 0.200, 0.267) : vec3(0.282, 0.141, 0.208);
	vec3 armor_c = (team == 0) ? vec3(0.141, 0.796, 0.537) : vec3(0.929, 0.282, 0.329);
	vec3 trail_c = vec3(0.949, 0.788, 0.298);
	vec3 gold_c = vec3(0.894, 0.725, 0.459);
	vec3 champ_c = vec3(1.000, 0.929, 0.741);

	vec3 col = trough;
	// Upper 6px HP rail (y in 1..7)
	if (q.y >= 1.0 && q.y < 7.0) {
		float v_hp = (q.y - 1.0) / 6.0;
		if (u <= trail_u) {
			vec3 seg = mix(armor_c, trail_c, smoothstep(0.08, 0.34, u / max(trail_u, 0.01)));
			col = mix(seg * 1.15, seg * 0.85, v_hp);
			if (q.y < 2.0) {
				col = mix(col, vec3(1.0, 0.98, 0.90), 0.52);
			}
			// Razor 1px right-edge trail cursor
			if (abs(u - trail_u) * rail_w < 1.05) {
				col = mix(col, vec3(1.0, 0.97, 0.90), 0.80);
			}
		} else {
			col = trough * mix(0.86, 1.06, v_hp);
			if (q.y < 2.0) {
				col *= 0.50;
			}
		}
		// Crisp 1px top-hanging HP scale ticks every 12px
		if (fract(q.x / 12.0) < (1.0 / 12.0) && q.y < 4.5) {
			col *= 0.52;
		}
	} else if (q.y >= 7.0 && q.y < 8.0) {
		// Dark 1px obsidian instrument separator
		col = vec3(0.031, 0.059, 0.094);
	} else if (q.y >= 8.0 && q.y <= 10.2) {
		// Lower 2px Capacitor track
		col = (u <= cap_u) ? vec3(0.510, 0.729, 0.804) : vec3(0.055, 0.110, 0.160);
	}

	// 2-star / 3-star champagne metallic frame & chamfered end-caps
	if (star_tier > 0) {
		float outer_d = min(min(q.y, bar_size.y - q.y), min(q.x, bar_size.x - q.x));
		if (outer_d < 1.25 || q.x < rail_x0 || q.x > rail_x0 + rail_w) {
			col = mix(gold_c, champ_c, clamp(1.0 - q.y / bar_size.y, 0.0, 1.0));
		}
	}
	return col;
}

// Exact Euclidean pixel signed distance to anisotropic sheared Voronoi cell (c, r).
float voronoi_shard_sdf(vec2 q, int c, int r, vec2 s_center, float u0, float c_sign) {
	float d = bar_silhouette_sdf(q);
	for (int rn = 0; rn < ROWS; rn++) {
		for (int dc = -3; dc <= 3; dc++) {
			int cn = c + dc;
			if (cn < 0 || cn >= COLS || (cn == c && rn == r)) {
				continue;
			}
			vec2 sn = cell_seed(cn, rn, u0, c_sign);
			vec2 mtm = crystal_mtm(sn - s_center, c_sign);
			float len_m = length(mtm);
			if (len_m > 0.0001) {
				d = max(d, dot(q - 0.5 * (s_center + sn), mtm / len_m));
			}
		}
	}
	return d;
}

// Exact Euclidean pixel distance to the nearest internal Voronoi fracture seam (excluding outer bar rim).
float internal_seam_distance(vec2 q, float u0, float c_sign) {
	int best_c = 0;
	int best_r = 0;
	float best_m = 1e9;
	for (int r = 0; r < ROWS; r++) {
		for (int c = 0; c < COLS; c++) {
			vec2 s = cell_seed(c, r, u0, c_sign);
			vec2 md = crystal_xform(q - s, c_sign);
			float d2 = dot(md, md);
			if (d2 < best_m) {
				best_m = d2;
				best_c = c;
				best_r = r;
			}
		}
	}
	vec2 sc = cell_seed(best_c, best_r, u0, c_sign);
	float seam = 1e5;
	for (int rn = 0; rn < ROWS; rn++) {
		for (int dc = -3; dc <= 3; dc++) {
			int cn = best_c + dc;
			if (cn < 0 || cn >= COLS || (cn == best_c && rn == best_r)) {
				continue;
			}
			vec2 sn = cell_seed(cn, rn, u0, c_sign);
			vec2 mtm = crystal_mtm(sn - sc, c_sign);
			float len_m = length(mtm);
			if (len_m > 0.0001) {
				float bd = -dot(q - 0.5 * (sc + sn), mtm / len_m);
				seam = min(seam, bd);
			}
		}
	}
	return max(seam, 0.0);
}

void fragment() {
	float px_aa = max(fwidth(local_px.x), 0.65) * 0.60;
	float u0 = clamp(impact_u, 0.18, 0.82);
	float impact_x = bar_size.x * u0;
	vec2 epicenter = vec2(impact_x, bar_size.y * 0.5);
	float c_sign = (fract(seed * 0.37) < 0.5) ? 1.0 : -1.0;

	vec3 signal_col = (team == 0) ? vec3(0.26, 0.88, 1.00) : vec3(0.98, 0.26, 0.36);
	vec3 plasma_hot = (star_tier >= 1)
			? vec3(1.00, 0.92, 0.68)
			: ((team == 0) ? vec3(0.88, 0.98, 1.00) : vec3(1.00, 0.90, 0.72));

	vec2 slash_dir = normalize(vec2(0.46 * c_sign, 1.0));
	vec2 slash_n = vec2(-slash_dir.y, slash_dir.x);

	vec4 out_col = vec4(0.0);

	// =========================================================================
	// PHASE 1: Crisp-Anatomy Kinetic Sever & Sub-Pixel Diagonal Cleavage Web
	// =========================================================================
	if (progress < hitstop_u) {
		float h_u = clamp(progress / max(hitstop_u, 0.001), 0.0, 1.0);
		// Tectonic shear strictly across the oblique sever plane (0.85px crisp slip)
		float side_slash = sign(dot(local_px - epicenter, slash_n));
		vec2 q = local_px - slash_dir * (side_slash * smoothstep(0.15, 1.0, h_u) * 0.85);
		float sil_d = bar_silhouette_sdf(q);

		if (sil_d < px_aa) {
			float cov = 1.0 - smoothstep(-px_aa, px_aa, sil_d);
			// Preserve crisp internal bar anatomy (armor, golden trail, ticks, separator, capacitor)!
			vec3 body = sample_bar_anatomy(q);

			float dist_u = abs(q.x - impact_x) / max(bar_size.x * 0.74, 1.0);
			float wave_front = h_u * 1.24;

			// Restrained razor shock-front ring (never washes out the bar interior!)
			float front_ring = exp(-sq((dist_u - wave_front) / 0.055));
			body = mix(body, mix(signal_col, plasma_hot, 0.55) * 1.18, front_ring * 0.28);

			// True constant-width sub-pixel diagonal Voronoi cracks racing outward from impact_x
			float seam_d = internal_seam_distance(q, u0, c_sign);
			float crack_reach = smoothstep(dist_u - 0.06, dist_u + 0.03, wave_front);
			float near_boost = mix(0.45, 1.0, exp(-dist_u * 2.1));
			float crack_core = (1.0 - smoothstep(0.0, 0.58, seam_d)) * crack_reach;
			float crack_halo = (1.0 - smoothstep(0.35, 1.35, seam_d)) * crack_reach * near_boost;
			body = mix(body, signal_col * 1.15, clamp(crack_halo * 0.42, 0.0, 0.55));
			body = mix(body, mix(plasma_hot, vec3(1.0), 0.72) * 1.32, clamp(crack_core * (0.65 + 0.35 * near_boost), 0.0, 1.0));

			out_col = vec4(body, cov);
		}

		// Razor oblique kinetic sever cut strictly along the lethal breach axis
		vec2 rel = local_px - epicenter;
		float slash_perp = abs(dot(rel, slash_n));
		float slash_along = abs(dot(rel, slash_dir));
		float slash_len = mix(7.0, 17.5, h_u);
		float length_mask = 1.0 - smoothstep(slash_len * 0.52, slash_len, slash_along);
		float slash_core = exp(-slash_perp * slash_perp / 0.34) * length_mask;
		float slash_rim = exp(-slash_perp * slash_perp / 1.45) * length_mask * 0.42;
		vec3 slash_rgb = mix(signal_col, vec3(1.0, 0.99, 0.96), clamp(slash_core * 1.1, 0.25, 0.95));
		float slash_a = clamp(slash_core + slash_rim, 0.0, 1.0);
		out_col.rgb = mix(out_col.rgb, slash_rgb * 1.28, slash_a);
		out_col.a = max(out_col.a, slash_a * 0.96);

		COLOR = out_col * COLOR;
	} else {
		// =========================================================================
		// PHASE 2 & 3: Supersonic Fracture Wave + 3D Crystal Splinters + Surgical Flatline
		// =========================================================================
		float u = clamp((progress - hitstop_u) / max(1.0 - hitstop_u, 0.001), 0.0, 1.0);

		float best_z = -1e5;
		vec4 shard_accum = vec4(0.0);

		for (int r = 0; r < ROWS; r++) {
			for (int c = 0; c < COLS; c++) {
				vec2 s0 = cell_seed(c, r, u0, c_sign);
				vec3 rnd = hash32(vec2(float(c) * 11.3 + seed * 3.1, float(r) * 19.7 + seed * 9.2));
				vec3 rnd2 = hash32(vec2(float(c) * 5.9 + 17.0, float(r) * 23.1 + seed * 4.7));

				vec2 from_imp = s0 - epicenter;
				float norm_dx = from_imp.x / max(bar_size.x * 0.5, 1.0);
				float dist_u = clamp(abs(s0.x - impact_x) / max(bar_size.x * 0.74, 1.0), 0.0, 1.0);

				// Supersonic fracture wave delay: inner splinters burst immediately while outer
				// structural wing plates stay in stressed cracked tension before snapping free!
				float delay_u = dist_u * 0.16 + rnd2.y * 0.022 * dist_u;
				float pre_u = clamp(u / max(delay_u, 0.0005), 0.0, 1.0);
				float shard_u = clamp((u - delay_u) / max(1.0 - delay_u, 0.001), 0.0, 1.0);
				bool detached = (u >= delay_u);

				float life_end = mix(0.62, 0.98, rnd2.x);
				if (shard_u >= life_end) {
					continue;
				}
				float life_u = shard_u / life_end;

				// Pre-detachment tectonic cleavage slip vs post-detachment zero-G impulse blast
				float dir_x = (abs(norm_dx) < 0.05) ? ((rnd.x < 0.5) ? -0.32 : 0.32) : norm_dx;
				float row_bias = (float(r) - 1.0) * 0.82 + (rnd.y - 0.5) * 0.75;
				if (abs(row_bias) < 0.18) {
					row_bias = (rnd.z < 0.5 ? -0.38 : 0.38);
				}
				float prox = exp(-abs(norm_dx) * 1.85);
				vec2 stress_slip = vec2(sign(dir_x) * 0.85, row_bias * 0.48) * pre_u;

				// Inner breach splinters eject faster & tumble harder; outer hull plates shear with heavier inertia
				float vx = dir_x * mix(88.0, 218.0, rnd.x) + sign(dir_x) * prox * 54.0;
				float vy = row_bias * mix(32.0, 126.0, prox * 0.70 + rnd.y * 0.30);
				float shard_imp = (1.0 - exp(-shard_u * 5.6)) / 5.6;
				vec2 center_now = s0 + stress_slip + vec2(vx, vy) * shard_imp;

				// Tight bounding-circle cull in bar-local logical pixels
				vec2 dp = local_px - center_now;
				if (dot(dp, dp) > 324.0) {
					continue;
				}

				// Continuous 3D rigid-body tumble starting strictly at 0.0 upon detachment (zero 1-frame pop!)
				float spin_scale = mix(0.62, 1.28, prox);
				float roll = (rnd.z - 0.5) * 9.8 * spin_scale * shard_u * (1.0 - 0.20 * shard_u);
				float pitch = (rnd2.y - 0.5) * 13.8 * spin_scale * shard_u;
				float yaw = (rnd2.z - 0.5) * 12.2 * spin_scale * shard_u;

				float cr = cos(roll);
				float sr = sin(roll);
				vec2 unrolled = vec2(dp.x * cr + dp.y * sr, -dp.x * sr + dp.y * cr);

				float sx_3d = sign(cos(yaw) + 0.0001) * max(0.22, abs(cos(yaw)));
				float sy_3d = sign(cos(pitch) + 0.0001) * max(0.20, abs(cos(pitch)));
				float shrink = mix(1.0, 0.44, smoothstep(0.30, 1.0, life_u));

				vec2 q_local = unrolled / (vec2(sx_3d, sy_3d) * max(shrink, 0.08));
				vec2 q0 = s0 + q_local;

				float sd = voronoi_shard_sdf(q0, c, r, s0, u0, c_sign);
				// Crisp high-frequency crystalline micro-facet erosion at end of shard life
				float vapor_erode = smoothstep(0.60, 0.99, life_u) * (1.45 + 1.25 * hash12(floor(q0 * 2.4)));
				float eff_sd = sd + vapor_erode;
				float min_scale = max(min(abs(sx_3d), abs(sy_3d)) * shrink, 0.18);
				float aa_local = px_aa / min_scale;
				float etch_local = (detached ? 0.55 : 0.22) / min_scale;

				if (eff_sd < aa_local + etch_local) {
					float outer_cov = 1.0 - smoothstep(-aa_local, aa_local + etch_local, eff_sd);
					float inner_cov = 1.0 - smoothstep(-aa_local, aa_local, eff_sd);

					// Material-faithful shard core: preserves distinct armor, golden trail, smoked trough,
					// cryo-capacitor, and champagne metallic end-cap identities!
					vec3 raw_anat = sample_bar_anatomy(q0);
					vec3 crystal_base = raw_anat * 1.10 + signal_col * (0.08 + 0.08 * prox);

					// 3D planar facet normal lighting + directional specular sheen across the shard face
					vec3 n3 = normalize(vec3(sin(yaw), sin(pitch), cos(yaw) * cos(pitch)));
					vec3 key_dir = normalize(vec3(-0.34, -0.48, 0.81));
					float ndotl = max(abs(dot(n3, key_dir)), 0.0001);
					float planar_grad = clamp(0.5 + 0.09 * dot(q_local, vec2(-0.65, -0.76)), 0.15, 0.95);
					float facet_sheen = pow(ndotl, 9.0) * (0.65 + 0.70 * planar_grad);
					float edge_glint = pow(max(1.0 - clamp(abs(n3.z), 0.0, 1.0), 0.0001), 2.8);

					vec3 body = crystal_base * mix(1.0, 0.74 + 0.58 * ndotl * (0.75 + 0.45 * planar_grad), detached ? 1.0 : 0.25)
							+ mix(signal_col, vec3(1.0), 0.78) * ((facet_sheen * 0.92 + edge_glint * 0.52) * (detached ? 1.0 : 0.0));

					// Razor cooling plasma cleavage bevel strictly along Voronoi fracture seams
					float heat = detached ? exp(-shard_u * 3.1) : (0.55 + 0.45 * pre_u);
					float seam_w = (detached ? 0.95 : 0.68) / min_scale;
					float rim_mask = 1.0 - smoothstep(0.0, seam_w, abs(eff_sd));
					vec3 rim_col = mix(signal_col * 0.95, mix(plasma_hot, vec3(1.0), 0.55), heat);
					body = mix(body, rim_col * (1.10 + 0.32 * heat), clamp(rim_mask * (0.42 + 0.48 * heat), 0.0, 1.0));

					// Tight 0.55px directional optical anti-halation etch (shadow-biased, never a heavy black cartoon ring!)
					float shadow_bias = detached ? clamp(0.52 + 0.48 * dot(normalize(dp + vec2(0.001)), vec2(0.45, 0.89)), 0.22, 1.0) : 0.35;
					float body_mix = clamp(inner_cov / max(outer_cov, 0.001), 0.0, 1.0);
					vec3 etch_ink = vec3(0.012, 0.024, 0.042);
					vec3 framed_body = mix(mix(body * 0.45, etch_ink, shadow_bias), body, body_mix);
					float etch_alpha_mod = mix(0.58 * shadow_bias, 1.0, body_mix);

					float z_depth = (detached ? (sin(pitch) * 0.5 + prox * 0.2) : -0.4) + rnd.x * 0.08;
					float alpha = outer_cov * etch_alpha_mod * (1.0 - smoothstep(0.78, 1.0, life_u));
					if (z_depth >= best_z) {
						best_z = z_depth;
						shard_accum.rgb = mix(shard_accum.rgb, framed_body, alpha);
						shard_accum.a = max(shard_accum.a, alpha);
					} else {
						shard_accum.rgb = mix(framed_body, shard_accum.rgb, shard_accum.a);
						shard_accum.a = max(shard_accum.a, alpha);
					}
				}
			}
		}
		out_col = shard_accum;

		// =====================================================================
		// LAYER B: Surgical 0.85px EVE Flatline Horizon & Kill-Confirmation Calipers
		// =====================================================================
		if (u < 0.74) {
			float flat_u = u / 0.74;
			float expand = smoothstep(0.0, 0.10, flat_u);
			float pinch = smoothstep(0.18, 1.0, flat_u);
			float half_span = mix(bar_size.x * 0.72, 1.5, pow(max(pinch, 0.0001), 0.75)) * mix(0.72, 1.0, expand);
			float dy = abs(local_px.y - epicenter.y);
			float dx = abs(local_px.x - impact_x);

			// Gapped around the immediate breach early on so it frames splinters cleanly without forming a cross blob
			float breach_gap = mix(smoothstep(2.5, 8.5, dx), 1.0, smoothstep(0.16, 0.42, flat_u));
			float seg_on = (dx < half_span * 0.72) ? 1.0 : step(0.30, fract(local_px.x / 6.0));
			float hor_line = exp(-dy * dy / 0.36) * (1.0 - smoothstep(half_span - 2.5, half_span + 0.8, dx)) * seg_on * breach_gap;

			// Restrained razor micro-seismograph tick (collapses in first 100ms, never a thick vertical cross)
			float spike_h = mix(9.0, 0.0, smoothstep(0.0, 0.18, flat_u));
			float v_spike = exp(-dx * dx / 0.30) * (1.0 - smoothstep(spike_h * 0.45, max(spike_h, 0.4), dy)) * step(0.4, spike_h);

			// Razor 0.85px outward-snapping tactical kill-confirmation calipers [       ]
			float brk_drift = (1.0 - exp(-flat_u * 7.2)) * 25.0;
			float lx = -brk_drift;
			float rx = bar_size.x + brk_drift;
			float in_y_brk = 1.0 - smoothstep(5.2, 6.2, dy);
			float l_vert = exp(-sq(local_px.x - lx) / 0.34) * in_y_brk;
			float l_arms = exp(-sq(dy - 5.2) / 0.32) * step(lx, local_px.x) * step(local_px.x, lx + 3.8);
			float r_vert = exp(-sq(local_px.x - rx) / 0.34) * in_y_brk;
			float r_arms = exp(-sq(dy - 5.2) / 0.32) * step(rx - 3.8, local_px.x) * step(local_px.x, rx);
			float brackets = clamp(l_vert + l_arms + r_vert + r_arms, 0.0, 1.0) * (1.0 - smoothstep(0.26, 0.82, flat_u));

			// Tiny 1.3px optical pinpoint at sever origin (zero fuzzy radial halo)
			float core_pin = exp(-dot(local_px - epicenter, local_px - epicenter) / mix(3.6, 1.0, pinch)) * (1.0 - smoothstep(0.0, 0.24, flat_u));
			float flat_a = clamp(hor_line * (1.0 - flat_u * 0.84) * 0.82 + v_spike * 0.78 + brackets * 0.84 + core_pin * 0.88, 0.0, 1.0);
			vec3 flat_rgb = mix(signal_col, plasma_hot, clamp(0.35 + core_pin + v_spike * 0.6, 0.0, 1.0)) * 1.18;
			out_col.rgb = mix(out_col.rgb, flat_rgb, flat_a);
			out_col.a = max(out_col.a, flat_a);
		}

		// Brief razor residual oblique sever hairline during initial 0.14 of detonation
		if (u < 0.14) {
			float sv_u = 1.0 - u / 0.14;
			vec2 rel = local_px - epicenter;
			float slash = exp(-sq(dot(rel, slash_n)) / 0.32) * (1.0 - smoothstep(10.0, 18.0, abs(dot(rel, slash_dir)))) * sv_u;
			out_col.rgb = mix(out_col.rgb, plasma_hot * 1.18, clamp(slash * 0.72, 0.0, 1.0));
			out_col.a = max(out_col.a, slash * 0.72);
		}

		// =====================================================================
		// LAYER C: 24 Sharp Anisotropic Micro-Crystalline Slivers & Cleavage Flecks
		// =====================================================================
		if (u < 0.66) {
			float sp_u = u / 0.66;
			float sp_imp = (1.0 - exp(-sp_u * 6.4)) / 6.4;
			vec2 rel = local_px - epicenter;
			for (int i = 0; i < 24; i++) {
				vec3 sr = hash32(vec2(float(i) * 17.1 + seed * 5.3, seed * 11.9 + float(i) * 3.7));
				// Align a subset along the oblique sever cleavage plane and the rest along horizontal shear
				vec2 dir;
				if (i < 6) {
					float sgn = (i % 2 == 0) ? 1.0 : -1.0;
					dir = normalize(slash_dir * sgn + slash_n * (sr.x - 0.5) * 0.55);
				} else {
					float ang = (float(i - 6) / 18.0) * 6.2831853 + (sr.x - 0.5) * 0.24;
					dir = normalize(vec2(cos(ang) * 1.85, sin(ang) * 0.72));
				}
				float spd = mix(96.0, 276.0, sr.y);
				float r_head = spd * sp_imp;
				// Tumbling micro-crystal glint modulation (sharp diamond slivers catching key light)
				float tumble_glint = 0.42 + 0.58 * sq(cos(u * (14.0 + 12.0 * sr.x) + sr.z * 6.28));
				float sliver_len = mix(8.5, 2.2, sp_u) * (0.65 + 0.75 * sr.z);

				float proj = dot(rel, dir);
				if (proj > r_head - sliver_len && proj < r_head + 1.0) {
					float perp = abs(dot(rel, vec2(-dir.y, dir.x)));
					if (perp < 1.25) {
						// Tapered diamond-needle profile (sharp at both tip and tail)
						float seg_t = clamp((proj - (r_head - sliver_len)) / max(sliver_len, 0.5), 0.0, 1.0);
						float needle_taper = sin(seg_t * 3.14159265);
						float sp_a = exp(-perp * perp / (0.24 * max(needle_taper, 0.25)))
								* pow(max(seg_t, 0.0001), 0.55) * tumble_glint * (1.0 - smoothstep(0.42, 1.0, sp_u));
						vec3 sp_c = (sr.z > 0.42) ? mix(plasma_hot, vec3(1.0), 0.35) : signal_col;
						out_col.rgb = mix(out_col.rgb, sp_c * 1.26, clamp(sp_a, 0.0, 1.0));
						out_col.a = max(out_col.a, sp_a * 0.94);
					}
				}
			}
		}

		COLOR = out_col * COLOR;
	}
}
