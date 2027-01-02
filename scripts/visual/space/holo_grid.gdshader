shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never;

uniform float span;

uniform int occupied[11];
uniform vec2 hover = vec2(-1.0);
uniform vec2 target = vec2(-1.0);
// Star Chess opts in. All defaults preserve the static deployment board.
uniform float reveal = 1.0;
uniform float dissolve = 0.0;
uniform float transition = 1.0;
uniform bool placing = false;
uniform bool vacancies_only = false;
uniform bool at_capacity = false;
uniform vec2 magnet = vec2(-1.0);
uniform bool legal = false;
uniform float lock_age = 1.0;

// Optional Lv.100 3D spacetime gravity-well collapse & solitary rebound wave (defaults 0.0 = static flat board):
uniform vec2 grav_origin = vec2(0.0);
uniform float grav_cell_size = 6.0;
uniform float grav_well_depth = 0.0;
uniform float grav_well_r0 = 1.85;
uniform float grav_wave_r = 0.0;
uniform float grav_wave_w = 1.80;
uniform float grav_wave_amp = 0.0;

varying float v_grav_h;
varying float v_grav_slope;

// Crisp, ultra-sheer cold silver-ice architectural survey palette (non-HDR, zero glow).
const vec3 ICE_SILVER = vec3(0.58, 0.70, 0.80);
const vec3 SLATE = vec3(0.45, 0.56, 0.66);
const vec3 NEUTRAL_SLATE = vec3(0.39, 0.48, 0.57);
const vec3 ALLY_SLATE = vec3(0.48, 0.65, 0.78);
const vec3 FOE_SLATE = vec3(0.55, 0.41, 0.45);
const vec3 ICE_STEEL = vec3(0.34, 0.53, 0.68);
const vec3 CHAMPAGNE = vec3(0.60, 0.48, 0.29);
const vec3 CRIMSON = vec3(0.54, 0.15, 0.19);
const vec3 GLASS = vec3(0.003, 0.006, 0.011);

// One pixel of coverage on each axis, even at the far rank.
float hairline(vec2 distance_px) {
	return 1.0 - smoothstep(0.0, 1.0, min(distance_px.x, distance_px.y));
}

// Crisp 1px L-shaped corner micro-ticks at local cell distance q = abs(fract(grid) - 0.5).
float corner_ticks(vec2 q, vec2 px, float radius, float arm) {
	vec2 inset = (radius - q) / px;
	float edge_line = 1.0 - smoothstep(0.0, 1.04, abs(min(inset.x, inset.y)));
	float arm_gate = smoothstep(radius - arm, radius - arm + 0.022, min(q.x, q.y));
	float outer_clip = 1.0 - smoothstep(radius + 0.004, radius + 0.018, max(q.x, q.y));
	return edge_line * arm_gate * outer_clip;
}

// Keep the plane behind the entire hull without moving the picking plane.
void vertex() {
	vec3 v_pos = VERTEX;
	v_grav_h = 0.0;
	v_grav_slope = 0.0;
	if (abs(grav_well_depth) > 0.0005 || abs(grav_wave_amp) > 0.0005) {
		float c_sz = max(grav_cell_size, 0.05);
		vec2 p_cell = v_pos.xz / c_sz;
		vec2 d_c = p_cell - grav_origin;
		float r_c = length(d_c);
		vec2 dir_c = (r_c > 1e-4) ? (d_c / r_c) : vec2(0.0);

		float r0 = max(grav_well_r0, 0.35);
		float u2 = (r_c / r0) * (r_c / r0);
		float well_env = 1.0 - smoothstep(4.5, 10.2, r_c);
		float well_prof = pow(1.0 + u2, -0.88) * well_env;
		float well_h = -grav_well_depth * well_prof;
		float well_slope = abs(grav_well_depth) * (1.76 * r_c / (r0 * r0)) * pow(1.0 + u2, -1.88) * well_env;
		float throat_pull = -grav_well_depth * 0.25 * (r_c / (1.0 + 0.42 * r_c * r_c)) * well_env;

		float sol_h = 0.0;
		float sol_slope = 0.0;
		float sol_push = 0.0;
		if (abs(grav_wave_amp) > 0.0005) {
			float ww = max(grav_wave_w, 0.35);
			float xi = (r_c - grav_wave_r) / ww;
			float crest = exp(-1.35 * xi * xi);
			float xt = xi + 1.28;
			float trough = exp(-0.82 * xt * xt);
			sol_h = grav_wave_amp * (crest - 0.42 * trough);
			sol_slope = abs(grav_wave_amp) * abs(-2.70 * xi * crest + 0.6888 * xt * trough) / ww;
			sol_push = sol_h * 0.22;
		}

		v_grav_h = well_h + sol_h;
		v_grav_slope = well_slope + sol_slope;
		v_pos.y += v_grav_h * c_sz;
		v_pos.xz += dir_c * (throat_pull + sol_push) * c_sz;
	}
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(v_pos, 1.0);
	POSITION.z = mix(CLIP_SPACE_FAR * POSITION.w, POSITION.z, 0.1);
}

void fragment() {
	vec2 p = (UV - 0.5) * span;
	vec2 px = max(fwidth(p), vec2(0.0001));
	vec2 edge = (5.5 - abs(p)) / px;
	float inside = smoothstep(-0.5, 0.5, min(edge.x, edge.y));
	vec2 grid = p + 5.5;
	vec2 q = abs(fract(grid) - 0.5);
	vec2 line_px = (0.5 - q) / px;
	float lattice = hairline(line_px);

	// Crisp 1px CAD '+' intersection ticks (zero radial pinpoint glow).
	float cross_x = (1.0 - smoothstep(0.15, 1.15, line_px.y)) * (1.0 - smoothstep(0.068, 0.098, 0.5 - q.x));
	float cross_y = (1.0 - smoothstep(0.15, 1.15, line_px.x)) * (1.0 - smoothstep(0.068, 0.098, 0.5 - q.y));
	float cad_cross = max(cross_x, cross_y);

	// Zone masks: allied deployment (y >= 7), neutral isolation (4 <= y < 7), hostile staging (y < 4).
	float ally_zone = smoothstep(6.98, 7.02, grid.y) * inside;
	float foe_zone = (1.0 - smoothstep(3.98, 4.02, grid.y)) * inside;
	float neutral_zone = clamp(inside - ally_zone - foe_zone, 0.0, 1.0);

	// Outer 1px matte frame & precision zone boundary lines with column-center datum ticks.
	float border = 1.0 - smoothstep(0.0, 1.05, abs(min(edge.x, edge.y)));
	float ally_line = 1.0 - smoothstep(0.0, 1.05, abs(grid.y - 7.0) / px.y);
	float ally_notch = (1.0 - smoothstep(0.0, 1.05, q.x / px.x))
			* smoothstep(6.995, 7.005, grid.y) * (1.0 - smoothstep(7.065, 7.085, grid.y));
	float ally_border = max(ally_line, ally_notch * 0.85) * inside;

	float foe_line = 1.0 - smoothstep(0.0, 1.05, abs(grid.y - 4.0) / px.y);
	float foe_notch = (1.0 - smoothstep(0.0, 1.05, q.x / px.x))
			* (1.0 - smoothstep(3.995, 4.005, grid.y)) * smoothstep(3.915, 3.935, grid.y);
	float foe_rail = max(foe_line, foe_notch * 0.75) * inside;

	vec3 zone_slate = mix(NEUTRAL_SLATE, ALLY_SLATE, ally_zone * 0.74);
	zone_slate = mix(zone_slate, FOE_SLATE, foe_zone * 0.56);

	// Whisper-subtle cold silver-ice architectural hairlines (recessed neutral isolation, crisp allied berths).
	float lattice_w = 0.035 * neutral_zone + 0.049 * ally_zone + 0.041 * foe_zone;
	float cross_w = 0.044 * neutral_zone + 0.062 * ally_zone + 0.050 * foe_zone;
	float lattice_ink = lattice_w * lattice;
	float cross_ink = cross_w * cad_cross;

	// Subtle precision corner micro-ticks inside allied deployable cells for effortless 1080p zone reading.
	float berth_ticks = ally_zone * corner_ticks(q, px, 0.432, 0.078) * 0.064;

	float base_grid = max(max(lattice_ink, cross_ink), berth_ticks);
	float ink = max(max(base_grid, 0.058 * border), max(0.074 * ally_border, 0.052 * foe_rail));
	vec3 color = mix(zone_slate, ICE_SILVER, step(lattice_ink + 0.001, max(cross_ink, berth_ticks)) * 0.58);
	if (ally_border * 0.074 >= ink - 0.001) {
		color = mix(ALLY_SLATE, ICE_SILVER, 0.42);
	}

	// Razor-thin 1px cold silver-ice / pale champagne corner ticks + segmented coordinate crosshairs on active target.
	vec2 id = floor(grid);
	bool taken = (occupied[clamp(int(id.y), 0, 10)] & (1 << clamp(int(id.x), 0, 10))) != 0;
	bool selected = id == target;
	bool pointed = id == hover;
	float inv_lock = 1.0 - clamp(lock_age, 0.0, 1.0);
	float quint_lock = 1.0 - inv_lock * inv_lock * inv_lock * inv_lock * inv_lock;
	if (inside > 0.5 && (selected || pointed) && !placing) {
		vec2 focus_c = (selected ? target : hover) + 0.5;
		vec2 f_delta = abs(grid - focus_c);
		float axis_row = 1.0 - smoothstep(0.0, 1.08, f_delta.y / px.y);
		float axis_col = 1.0 - smoothstep(0.0, 1.08, f_delta.x / px.x);
		float seg_mask = smoothstep(0.08, 0.14, abs(fract(max(f_delta.x, f_delta.y) + 0.25) - 0.5));
		float clear_center = step(0.46, max(f_delta.x, f_delta.y));
		float axis_fade = exp(-length(grid - focus_c) * 0.20);
		float axis_mark = max(axis_row, axis_col) * seg_mask * clear_center * (selected ? 0.24 : 0.14) * axis_fade;
		if (axis_mark > ink) {
			color = mix(ICE_STEEL, ICE_SILVER, 0.58);
			ink = axis_mark;
		}
	}
	if (inside > 0.5 && (taken || selected || pointed)) {
		float clamp_u = selected ? quint_lock : 1.0;
		float br_r = mix(0.472, 0.420, clamp_u);
		float bracket = corner_ticks(q, px, br_r, 0.145);
		float mark = bracket * (selected ? 0.58 : (pointed ? 0.36 : 0.21));
		if (selected || pointed) {
			float inner_fill = 1.0 - smoothstep(br_r - 0.02, br_r, max(q.x, q.y));
			mark = max(mark, (selected ? 0.020 : 0.009) * inner_fill);
		}
		if (mark > ink) {
			vec3 sel_col = taken ? mix(CHAMPAGNE, ICE_SILVER, 0.35) : mix(ICE_STEEL, ICE_SILVER, 0.58);
			color = selected ? sel_col
					: (pointed ? ICE_SILVER : mix(SLATE, ICE_SILVER, 0.48));
			ink = min(0.66, mark);
		}
	}

	// Static, razor-thin 1px placement corner ticks & precision target coordinate crosshairs.
	if (placing) {
		bool allowed = id.y >= 7.0 && !at_capacity && !(vacancies_only && taken);
		vec2 cell_in = (0.44 - q) / px;
		float cell_rim = (1.0 - smoothstep(0.0, 1.04, abs(min(cell_in.x, cell_in.y))))
				* (1.0 - smoothstep(0.445, 0.458, max(q.x, q.y)));
		float deploy_corners = corner_ticks(q, px, 0.415, 0.105);
		float cell_fill = 1.0 - smoothstep(0.42, 0.44, max(q.x, q.y));
		float lit = allowed ? (0.010 * cell_fill + 0.046 * cell_rim + 0.105 * deploy_corners)
				: (0.004 * cell_fill + 0.024 * cell_rim) * ally_zone;
		vec3 zone_ink = allowed ? mix(ICE_STEEL, ICE_SILVER, 0.46) : CRIMSON;
		if (lit > 0.0005) {
			color = mix(color, zone_ink, clamp(lit / max(ink + lit, 0.001), 0.0, 1.0));
			ink = min(0.66, ink + lit * inside);
		}
		if (magnet.x >= 0.0) {
			vec2 m_center = magnet + 0.5;
			vec2 delta = abs(grid - m_center);
			ivec2 m_id = ivec2(clamp(floor(m_center), vec2(0.0), vec2(10.0)));
			bool m_taken = (occupied[m_id.y] & (1 << m_id.x)) != 0;

			// Segmented 1px tactical coordinate crosshairs + cell-step graduation notches along active row/col.
			float m_row = 1.0 - smoothstep(0.0, 1.08, delta.y / px.y);
			float m_col = 1.0 - smoothstep(0.0, 1.08, delta.x / px.x);
			float outside_cell = step(0.465, max(delta.x, delta.y));
			float dash = smoothstep(0.07, 0.13, abs(fract(max(delta.x, delta.y) * 2.0) - 0.5));
			float grad_r = (1.0 - smoothstep(0.0, 1.08, abs(fract(delta.x) - 0.5) / px.x))
					* (1.0 - smoothstep(0.045, 0.065, delta.y));
			float grad_c = (1.0 - smoothstep(0.0, 1.08, abs(fract(delta.y) - 0.5) / px.y))
					* (1.0 - smoothstep(0.045, 0.065, delta.x));
			float m_axis = max(max(m_row, m_col) * dash, max(grad_r, grad_c) * 0.85)
					* 0.28 * exp(-length(delta) * 0.17) * outside_cell;

			float br_r = mix(0.495, 0.422, quint_lock);
			float bracket = corner_ticks(delta, px, br_r, 0.165);
			float center_pip = legal ? max(m_row, m_col) * (1.0 - smoothstep(0.055, 0.075, max(delta.x, delta.y))) * 0.44 : 0.0;

			float lock = max(max(m_axis, center_pip), bracket * 0.76 + 0.024 * (1.0 - smoothstep(br_r - 0.02, br_r, max(delta.x, delta.y))));
			if (!legal) {
				float diag = abs(delta.x - delta.y) / min(px.x, px.y);
				lock = max(lock, (1.0 - smoothstep(0.0, 1.05, diag))
						* (1.0 - smoothstep(0.14, 0.16, max(delta.x, delta.y))) * 0.64);
			}
			vec3 legal_col = m_taken ? mix(CHAMPAGNE, ICE_SILVER, 0.32) : mix(ICE_STEEL, ICE_SILVER, 0.56);
			vec3 lock_col = legal ? legal_col : CRIMSON;
			if (lock > 0.001) {
				color = mix(color, lock_col, clamp(lock / max(ink + lock, 0.001), 0.0, 1.0));
				ink = max(ink, min(0.76, lock) * inside);
			}
		}
	}

	// EVE Sensor Matrix XY Vector Sweep when reveal < 1.0 (resting reveal == 1.0 stays 100% untouched).
	float wash = (0.028 + 0.006 * ally_zone) * inside * (1.0 - ink);
	float grav_strain = clamp(abs(v_grav_h) * 0.22 + v_grav_slope * 0.55, 0.0, 1.0);
	if (grav_strain > 0.002 && inside > 0.5) {
		float crest_warm = clamp(smoothstep(0.10, 0.85, v_grav_h), 0.0, 1.0);
		vec3 strain_col = mix(ICE_SILVER, CHAMPAGNE, crest_warm * 0.35);
		float grid_hi = max(lattice, cad_cross) * grav_strain * 0.11;
		if (grid_hi > 0.0005) {
			color = mix(color, strain_col, clamp(grid_hi / max(ink + grid_hi, 0.001), 0.0, 0.65));
			ink = min(0.32, ink + grid_hi);
		}
		float throat_dark = smoothstep(0.30, 3.2, -v_grav_h) * 0.14 * (1.0 - ink);
		wash = max(wash, throat_dark);
	}
	float rev = clamp(reveal, 0.0, 1.0);
	float gate = rev * (1.0 - clamp(dissolve, 0.0, 1.0)) * clamp(transition, 0.0, 1.0);
	if (rev > 0.002 && rev < 0.998 && inside > 0.5) {
		float norm_d = max(abs(p.x), abs(p.y)) / 5.5;
		float sweep_mask = 1.0 - smoothstep(rev - 0.08, rev + 0.02, norm_d);
		float knife_d = (norm_d - rev) * 32.0;
		float knife = exp(-knife_d * knife_d) * lattice * 0.58;
		gate = sweep_mask * (1.0 - clamp(dissolve, 0.0, 1.0)) * clamp(transition, 0.0, 1.0);
		ink = min(0.72, ink + knife);
		color = mix(color, ICE_SILVER, clamp(knife * 1.4, 0.0, 1.0));
	}
	ALBEDO = (wash * GLASS + ink * color) / max(wash + ink, 0.0001);
	ALPHA = (wash + ink) * gate;
}
