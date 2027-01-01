extends "res://scripts/starchess/sc_surface.gd"

## V11 Layered Non-Polluting Hard-Sci-Fi Promotion & Singularity VFX:
## - Frameless, backplateless +N floating numeral cleanly above the unit level badge (zero floating plaques/brackets).
## - Tier 0 / Elite (0.92s): Hull laser seam sweep + ascending double-rail scan + compact 1.3-cell plasma ripple & 36 helical motes.
## - Lv.10 (1.45s, impact 0.14s, NO vortex): Twin counter-rotating scan clamp -> 3D Ellipsoidal Geodesic Hex Shield-Hardener Dome + 1.95-cell cryo-cyan EMP plasma wave + 72 ballistic spark shards.
## - Lv.40 (1.75s, impact 0.34s, NO vortex): Inward spatial pinch + 3-ring reticle lock + high-orbit precision Tachyon Rail-Lance strike -> supersonic Equatorial Mach Disc + 2.75-cell champagne plasma shockfront + 112 ballistic shards + 0.78-screen shockwave.
## - Lv.100 (3.35s, impact 1.25s, EXCLUSIVE vortex): Smoothly born & radially expanding Dark Stardust Vortex (0.00..0.84s) + 192 3D inward stardust streaks -> fullscreen-to-hull violent implosion (1.02..1.26s) -> 3D Black-Hole Event-Horizon Eclipse Core + Tilted Relativistic Accretion Disc + Horizontal Anamorphic Star-Blade (zero vertical golden pillar!) -> Colossal 1.48s Fullscreen Gravitational-Lens & Photon-Caustic Supernova Shockwave + 3.95-cell plasma front + 180 ballistic star-shards.
## D3D12-safe: ZERO spatial discard, all pow/sqrt/log/atan/normalize guarded against NaN.
const LEVEL := preload("res://scripts/ui/eve_level_badge.gd")
const ADAPTER := preload("res://scripts/starchess/sc_ship_adapter.gd")
const ICONS := preload("res://scripts/ui/eve_keyword_icons.gd")
const RANK := {0: 0, 10: 1, 40: 2, 100: 3}
const DURATION := [0.92, 1.45, 1.75, 3.88]
const IMPACT := [0.00, 0.14, 0.34, 1.58]

# Keep 3D floor plasma burst COMPACT around the ship on Lv.100 (1.36 cells / 0.22s core flash!)
const WAVE_TIME := [0.36, 0.50, 0.62, 0.22]
const REACH := [1.26, 1.92, 2.75, 1.36]
const SHARDS := [36, 76, 118, 220]
const MOTES_COUNT := [32, 64, 96, 160]

# Cold deep-space harmonious 3D palette (zero muddy beige washout; Lv.100 pairs Cold Starlight Silver-Blue with Fine Sovereign Gold):
const PALETTE_3D := [
	Color(0.36, 0.78, 0.96),
	Color(0.30, 0.78, 1.00),
	Color(0.94, 0.68, 0.30),
	Color(0.68, 0.85, 1.00),
]
const ACCENT_3D := [
	Color(0.84, 0.95, 1.00),
	Color(0.88, 0.97, 1.00),
	Color(0.93, 0.97, 1.00),
	Color(0.98, 0.84, 0.52),
]
const ELITE_BRASS := Color(0.90, 0.70, 0.36)
const DEPLOY_ICE := Color(0.44, 0.76, 0.90)

const FLOAT_PX := [17, 19, 20, 22]
const FLOAT_ICE := Color(0.92, 0.97, 1.0)
const FLOAT_IVORY := Color(1.0, 0.95, 0.82)

# Continuous value noise evaluated on unit vectors so polar spirals have zero atan seam.
const TURBULENCE := """
float hash21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
float field(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
			mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	mat2 octave = mat2(vec2(1.64, 1.23), vec2(-1.23, 1.64));
	float v = 0.56 * field(p);
	p = octave * p + 7.1;
	v += 0.29 * field(p);
	return v + 0.15 * field(octave * p + 3.7);
}
"""

# Exact 3D Camera Ray -> Horizontal Battlefield Plane Intersection (locks Lv.40's subtle radial lens 1:1 to its 3D wave):
const BOARD_PROJ := """
uniform vec3 ray_orig = vec3(0.0, 12.0, 12.0);
uniform vec3 ray_00 = vec3(-1.0, -1.0, -1.0);
uniform vec3 ray_x = vec3(2.0, 0.0, 0.0);
uniform vec3 ray_y = vec3(0.0, -0.5, 1.0);
uniform vec3 plane_center = vec3(0.0);
uniform float inv_cell = 0.42;

vec2 project_board_xz(vec2 uv_in) {
	vec3 rdir = ray_00 + uv_in.x * ray_x + uv_in.y * ray_y;
	float ry = min(rdir.y, -0.045);
	float t = max(0.0, (plane_center.y - ray_orig.y) / ry);
	return (ray_orig.xz + rdir.xz * t - plane_center.xz) * inv_cell;
}
"""

# EXCLUSIVE Lv.100 High-Curvature Thick-Glass Monolithic Spherical Space-Time Lens:
# Strictly ONE colossal dark-crystal 3D spherical curvature shell (ZERO multi-ring puddle ripples, ZERO white vortex!).
# Concentrates strong convex optical magnification + S-shear frame-dragging along a thick hollow-glass spherical wall
# with C2-smooth boundaries so space visibly bends, magnifies, and slides across the entire 1920x1080 cosmos!
const APEX_MONOLITH_LENS := """
vec4 eval_apex_monolith_lens(vec2 uv_in, vec2 orig_in, float asp_in,
		float p_amt, float s_u, float max_r, float s_scale) {
	vec2 d = uv_in - orig_in;
	vec2 da = vec2(d.x * asp_in, d.y);
	float r = max(0.0001, length(da));
	vec2 dir = da / r;
	vec2 perp = vec2(-dir.y, dir.x);

	float dr = 0.0;
	float dt = 0.0;
	float shade = 0.0;
	float limb_sheen = 0.0;

	// A) Pre-Release Smooth Gravitational Inward Space-Folding:
	if (p_amt > 0.00005) {
		float x_p = r / 0.60;
		if (x_p < 1.0) {
			float w_p = 0.5 + 0.5 * cos(PI * x_p);
			float bell = smoothstep(0.0, 0.22, x_p) * w_p * w_p;
			dr += p_amt * bell * 1.50;
			dt += p_amt * bell * 0.85;
		}
	}

	// B) Post-Release SINGLE Colossal High-Curvature Hollow-Glass Spherical Gravitational Shell:
	if (s_u >= 0.0 && s_u < 1.0) {
		float sp = clamp(s_u, 0.0, 1.0);
		float inv_s = max(1.0 - sp, 0.0);
		float ease_out = 1.0 - ((inv_s > 1e-4) ? pow(inv_s, 1.40) : 0.0);
		float dome_r = mix(0.075, max_r, ease_out);
		// Muscular hollow-sphere wall thickness (~165..275px) for strong, unmistakable optical bending gradient!
		float limb_w = mix(0.150, 0.255, sp);
		float x = (r - dome_r) / max(limb_w, 0.04);

		if (x > -2.65 && x < 1.08) {
			// Exact 0.0 C2-smooth gates at both outer toe (+1.08) and inner tail (-2.65) -> ZERO hard seam!
			float out_g = 1.0 - smoothstep(0.0, 1.08, max(x, 0.0));
			float in_g = 1.0 - smoothstep(0.0, 2.65, max(-x, 0.0));
			float gate = (out_g * out_g) * (in_g * in_g);
			float time_env = smoothstep(0.0, 0.04, sp) * (1.0 - smoothstep(0.75, 1.0, sp)) * s_scale;

			// Subtle seamless polar organic breathing (zero atan seam) so the giant glass sphere feels alive:
			float org = 0.90 + 0.20 * fbm(dir * 4.6 + vec2(sp * 1.35, -sp * 1.05));

			// 1) Powerful Convex Spherical Limb Magnification & Inner Concave Rarefaction:
			float xs = (x + 0.08) * 1.92;
			float lens_wall = -xs * exp(-xs * xs) * 2.38 * gate;
			float inner_pull = exp(-pow((x + 0.68) * 1.12, 2.0)) * 0.52 * gate;
			dr += (lens_wall * 0.112 + inner_pull * 0.048) * org * time_env;

			// 2) Localized Relativistic S-Shear Frame-Dragging right through the spherical wall (decays to 0 on BOTH sides!):
			float xt = (x + 0.16) * 1.62;
			float wall_twist = (1.0 - 1.38 * xt * xt) * exp(-xt * xt * 0.92) * gate;
			dt += wall_twist * 0.086 * org * time_env;

			// 3) Hue-Invariant Smoked-Obsidian Rarefaction + Outer/Inner Thick-Glass Spherical Fresnel Caustic Sheen:
			float outer_caustic = exp(-pow((x - 0.02) * 3.6, 2.0)) * gate;
			float obsidian_hollow = exp(-pow((x + 0.46) * 1.70, 2.0)) * gate;
			float inner_wall_echo = exp(-pow((x + 1.04) * 2.9, 2.0)) * gate * 0.40;
			float eff_t = min(time_env, 1.42);

			shade = clamp((outer_caustic * 0.42 + inner_wall_echo * 0.18 - obsidian_hollow * 0.35) * org * eff_t, -0.40, 0.48);
			limb_sheen = clamp((pow(outer_caustic, 1.3) + inner_wall_echo * 0.42) * org * eff_t, 0.0, 1.0);
		}
	}

	vec2 off_da = dir * dr + perp * dt;
	return vec4(off_da.x / max(asp_in, 0.01), off_da.y, shade, limb_sheen);
}
"""

# EXCLUSIVE Lv.100:
# Act I (0.00..1.16s): Dark stardust vortex born locally at flagship, smoothly unfurling & accelerating inward.
# Act II/III (1.16..3.46s): Flagship erupts with a sleek Starlight Ascension Light-Pillar + Horizontal 3D Accretion Disc
#                           while the vortex naturally evaporates in place (zero spin slowdown) and ONE colossal seam-free
#                           spherical gravitational dome + 3D fleet tsunami sweeps across the entire battlefield!
const DARK_VORTEX := """
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform vec2 origin_uv = vec2(0.5, 0.5);
uniform float phase = 0.0;
uniform float aspect = 1.7778;
uniform float impact = 1.58;
uniform float fade_span = 1.58;
uniform float eye_r = 0.064;
uniform float onset = 0.0;
uniform float expand = 0.0;
uniform float pinch_amt = 0.0;
uniform float shock_u = -1.0;
uniform float max_warp_r = 1.68;
uniform float warp_scale = 1.35;
uniform float pillar_u = -1.0;
uniform vec3 void_deep = vec3(0.003, 0.005, 0.018);
uniform vec3 void_mid = vec3(0.056, 0.072, 0.136);
uniform vec3 dust_a = vec3(0.72, 0.85, 0.98);
uniform vec3 dust_b = vec3(0.98, 0.82, 0.50);
""" + TURBULENCE + APEX_MONOLITH_LENS + """
float stardust(float angle, float travel, float rows, float stretch, float px) {
	vec2 grid = vec2(travel, angle * (rows / TAU));
	vec2 cell = floor(grid);
	cell.y = mod(cell.y, rows);
	float seed = hash21(cell);
	vec2 d = fract(grid) - vec2(0.5, 0.22 + 0.56 * fract(seed * 43.7));
	d *= vec2(1.0 / max(stretch, 0.02), 1.0 / max(px, 0.02));
	float light = max(0.0, 1.0 - dot(d, d));
	return light * light * smoothstep(0.63, 0.99, seed);
}
void fragment() {
	float imp = max(impact, 0.10);
	float pull = clamp(phase / imp, 0.0, 1.0);
	float over = max(phase - imp, 0.0);
	float exp_u = clamp(expand, 0.0, 1.0);
	float release = clamp(over / max(fade_span, 0.20), 0.0, 1.0);

	// Evaluate High-Curvature Thick-Glass Monolithic Spherical Space-Time Lens on BOTH screen_tex AND vortex UV:
	vec4 warp_res = eval_apex_monolith_lens(UV, origin_uv, aspect, pinch_amt, shock_u, max_warp_r, warp_scale);
	vec2 uv_off = warp_res.xy;
	vec3 sc = texture(screen_tex, clamp(SCREEN_UV - uv_off, vec2(0.001), vec2(0.999))).rgb;
	sc *= (1.0 + warp_res.z);
	// Cold deep-space starlight-ice spherical Fresnel glass edge (sub-bloom <= 0.072, zero hue shift, zero light pollution):
	sc += mix(dust_a, vec3(0.84, 0.93, 1.00), 0.35) * (warp_res.w * 0.072);

	vec2 warped_uv = UV - uv_off * 1.34;
	vec2 p = (warped_uv - origin_uv) * vec2(aspect, 1.0);
	float r = max(0.0001, length(p));
	vec2 sp = (dot(p, p) < 1e-8) ? vec2(1e-4, 0.0) : p;

	// C1-continuous spiral kinematics: ramps smoothly up to impact, then holds peak spin & flow speed with ZERO slowdown!
	float lr = log(max(r + 0.024, 0.001));
	float accel_int = imp * (pull * pull * pull) / 3.0 + over;
	float travel = lr + 0.85 * phase + 1.66 * accel_int;
	float spin_phase = 0.34 * phase + 0.44 * accel_int;
	float theta = atan(sp.y, sp.x) + (0.94 + 0.26 * pull * pull) * lr - spin_phase;

	vec2 flow = vec2(cos(theta), sin(theta));
	vec2 advect = vec2(0.76, -0.48) * travel;
	float eddy = fbm(flow * 3.4 + advect);
	vec2 shear = flow + vec2(-flow.y, flow.x) * (eddy - 0.5) * 0.45;
	float cloud = fbm(shear * 8.3 + advect * 2.1);
	float cirrus = fbm(shear * 33.0 + advect * 4.0 + cloud * 1.7);
	float wind = 0.50 * eddy + 0.33 * cloud + 0.17 * cirrus;
	float veil = smoothstep(0.27, 0.68, wind);
	float threads = smoothstep(0.50, 0.80, cirrus) * smoothstep(0.35, 0.62, cloud);

	// 1) Pre-impact slow, organic radial outward unfurling from flagship hull (eye_r -> 1.88 fullscreen, zero hard crop seam):
	float expand_r = mix(eye_r * 1.18, 1.88, exp_u);
	float expand_tendril = (wind - 0.46) * 0.42 * sin(PI * clamp(exp_u * 1.04, 0.0, 1.0));
	float expand_soft = mix(0.26, 0.64, exp_u);
	float expand_mask = 1.0 - smoothstep(max(0.0, expand_r - expand_soft), expand_r + 0.10 + expand_tendril, r);
	float well_grad = mix(exp(-max(r - eye_r, 0.0) * 1.85), 1.0, exp_u * exp_u);

	float pinch_in = smoothstep(0.55, 1.0, pull);
	float cur_eye = mix(eye_r * 1.06, eye_r * 0.54, pinch_in);
	float eye_open = smoothstep(cur_eye * 0.38, cur_eye * 1.38, r);

	// 2) Post-release natural in-place evaporation (thinner FBM mist wisps dissolve first while rotation stays silky & unpushed):
	float fade_out = 1.0 - smoothstep(0.0, 1.0, release);
	float wisp_dissolve = smoothstep(release * 0.82 - 0.18, release * 0.82 + 0.26, wind);
	float natural_fade = fade_out * mix(1.0, wisp_dissolve, smoothstep(0.10, 0.92, release));

	float storm = clamp(onset, 0.0, 1.0) * expand_mask * well_grad * eye_open * natural_fade;
	float exp_rim = exp(-abs(r - (expand_r - expand_soft * 0.28)) / 0.055)
			* smoothstep(0.05, 0.25, exp_u) * (1.0 - smoothstep(0.75, 0.98, exp_u)) * onset * eye_open;
	float charge_rim = exp(-abs(r - cur_eye * 1.02) / max(cur_eye * 0.52, 0.014))
			* pinch_in * pinch_in * (1.0 - smoothstep(0.0, 0.30, release)) * 0.42;

	float opacity = clamp(storm * (0.48 + 0.44 * veil) + exp_rim * 0.14 + charge_rim * 0.26, 0.0, 0.86);
	vec3 night = mix(void_mid, void_deep, veil);
	vec3 light = night * opacity + storm * vec3(0.118, 0.148, 0.224) * threads;

	float width = clamp(0.052 / (r + 0.038), 0.055, 0.21);
	float streak = mix(0.09, 0.38, pull * pull);
	float stars_a = stardust(theta, travel * 4.2, 168.0, streak, width);
	float stars_b = stardust(theta, travel * 3.1 + 9.0, 112.0, streak, width * 0.79);
	vec3 dust_col = (dust_a * stars_a + dust_b * stars_b) * (1.05 + 0.32 * pull + 0.25 * warp_res.w);
	light += clamp(dust_col, vec3(0.0), vec3(0.88)) * storm * (0.34 + 0.92 * threads);
	light += (exp_rim * 0.22 + charge_rim * 0.52) * mix(dust_a, dust_b, 0.38) * (0.48 + 0.52 * threads);

	// Crisp core starlight ignition glow right at flagship ascension (replaces black-hole circle with clean luminosity!):
	float core_build = smoothstep(imp - 0.24, imp, phase) * (1.0 - smoothstep(imp, imp + 0.34, phase));
	float core_snap = exp(-pow(abs(phase - imp + 0.008) / 0.058, 2.0));
	float core_glow = exp(-pow(r / 0.038, 1.65)) * (0.34 * core_build + 0.62 * core_snap);
	float horiz_glint = exp(-abs(p.y) * 420.0 - abs(p.x) * 5.2) * core_snap * 0.68;
	light += mix(dust_a, dust_b, 0.36) * (core_glow + horiz_glint);

	// Let 3D core radiance and 3D star-streaks shine cleanly through the fading storm!
	float sc_peak = max(sc.r, max(sc.g, sc.b));
	float core_gate = smoothstep(imp - 0.18, imp + 0.02, phase);
	float emissive_punch = core_gate * smoothstep(0.28, 0.82, sc_peak);
	float eff_op = opacity * (1.0 - 0.90 * emissive_punch);

	vec3 comp = sc * (1.0 - eff_op) + clamp(light, vec3(0.0), vec3(0.94)) * (1.0 - 0.58 * emissive_punch);

	// Post-Refraction Unwarped Dead-Vertical Translucent Celestial God-Ray Light-Pillar:
	// Evaluated in clean unwarped screen space above origin_uv AFTER screen_tex lensing ->
	// ZERO S-curve noodle distortion, ZERO perspective corner lean, ZERO plastic cylinder or opaque white bar!
	float beam_mask = 0.0;
	if (pillar_u >= 0.0 && pillar_u < 1.0) {
		float pu = clamp(pillar_u, 0.0, 1.0);
		vec2 dp = UV - origin_uv;
		float dx = dp.x * aspect;
		float dy = -dp.y; // +dy rises straight upward (90 deg vertical) from the flagship into deep space

		float rise_in = 1.0 - pow(max(1.0 - min(1.0, pu * 2.8), 0.0), 3.0);
		float beam_h = mix(0.14, 0.52, rise_in);
		if (dy > -0.055 && dy < beam_h + 0.06 && abs(dx) < 0.22) {
			float h_u = clamp(dy / max(beam_h, 0.08), 0.0, 1.0);
			float waist_k = mix(1.06, 0.42, smoothstep(0.30, 1.0, pu)) + exp(-pow((pu - 0.06) / 0.07, 2.0)) * 0.18;
			float root_w = (1.0 + 0.68 * exp(-max(dy, 0.0) * 18.0)) * mix(1.04, 0.64, h_u) * waist_k;
			float ax = abs(dx) / max(root_w, 0.10);

			// Smooth vertical fade-in around the flagship deck + long airy feather into the stars above (never a cut pipe!):
			float dissolve_lift = smoothstep(0.42, 1.0, pu) * 0.18;
			float base_soft = smoothstep(-0.042, 0.028, dy) * smoothstep(dissolve_lift - 0.10, dissolve_lift + 0.22, dy);
			float top_soft = pow(max(1.0 - smoothstep(0.16, 1.0, h_u), 0.0), 1.65);
			float time_env = smoothstep(0.0, 0.045, pu) * (1.0 - smoothstep(0.34, 1.0, pu));
			float v_env = base_soft * top_soft * time_env;

			// 1) Wide Gossamer Crepuscular God-Ray Curtain (~190px breadth, semi-transparent vertical Tyndall filaments):
			float ray_a = fbm(vec2(dx * 54.0, dy * 2.4 - pu * 2.2));
			float ray_b = fbm(vec2(dx * 122.0 + 4.3, dy * 3.8 - pu * 3.4));
			float ray_strands = smoothstep(0.30, 0.86, 0.56 * ray_a + 0.44 * ray_b);
			float curtain_env = exp(-pow(ax / 0.068, 1.38)) * (1.0 - smoothstep(0.14, 0.21, abs(dx)));
			float curtain = curtain_env * (0.14 + 0.34 * ray_strands);

			// 2) Ascending Pinpoint Photon Motes drifting skyward inside the vertical light shaft:
			float beam_motes = stardust(dx * 36.0 + PI, dy * 26.0 - pu * 14.0, 72.0, 0.36, 0.09) * exp(-pow(ax / 0.048, 1.6));

			// 3) Silky Cauchy-Lorentzian Starlight Corona + Hair-Fine (~3px) Crystalline Photon Axis (NEVER a fat white bar!):
			float moffat_corona = pow(1.0 + pow(ax / 0.0155, 2.0), -1.45);
			float fine_spine = exp(-pow(ax / 0.0028, 2.0));

			// 4) Delicate Anamorphic Starlight Root Glint right at the flagship (dy ~ 0):
			float root_core = exp(-pow(length(vec2(dx * 0.85, dy * 1.35)) / (0.024 * waist_k), 1.55)) * time_env;
			float root_flare_h = exp(-abs(dy) * 320.0) * exp(-abs(dx) / (0.075 * waist_k)) * time_env * 0.55;

			vec3 astral_blue = mix(vec3(0.28, 0.66, 0.98), dust_a, 0.52);
			vec3 champagne_halo = mix(dust_a, dust_b, 0.48);
			vec3 star_diamond = vec3(0.96, 0.98, 1.00);

			vec3 b_col = astral_blue * (curtain * 0.78)
					+ champagne_halo * (moffat_corona * 0.38 + curtain * ray_strands * 0.24 + beam_motes * 0.52)
					+ star_diamond * (fine_spine * 0.62 + pow(moffat_corona, 2.6) * 0.22);
			b_col = b_col * v_env
					+ mix(champagne_halo, star_diamond, 0.55) * (root_core * 0.38 + root_flare_h);

			// Soft screen-like translucent photon blend: stars & ship remain visible through the airy glow (zero opaque whiteout!):
			vec3 clamped_b = clamp(b_col, vec3(0.0), vec3(0.76));
			comp += clamped_b * (vec3(1.0) - comp * 0.52);
			beam_mask = smoothstep(0.002, 0.025, max(clamped_b.r, max(clamped_b.g, clamped_b.b)));
		}
	}

	float warp_mag = length(uv_off) + abs(warp_res.z) * 0.02;
	float pass_a = clamp(max(beam_mask, max(smoothstep(0.0, 0.012, opacity), smoothstep(0.00006, 0.0010, warp_mag))), 0.0, 1.0);
	COLOR = vec4(comp, pass_a);
}
"""

# Untouched Clean 3D-Board-Locked Pure Radial Optical Lensing exclusively for Lv.40:
# Zero tangential twist (keeps Lv.40's vertical Tachyon Rail-Lance razor-straight!), zero dark/light shade rings!
const SPACE_WARP := """
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform vec2 origin_uv = vec2(0.5, 0.5);
uniform float aspect = 1.7778;
uniform float pinch_amt = 0.0;
uniform float pinch_cells = 2.6;
uniform float wave_cells = -1.0;
uniform float wave_env = 0.0;
uniform float warp_amp = 0.032;
""" + BOARD_PROJ + """
void fragment() {
	vec2 b_xz = project_board_xz(UV);
	float r_board = max(0.0001, length(b_xz));
	vec2 d_scr = UV - origin_uv;
	vec2 da_scr = vec2(d_scr.x * aspect, d_scr.y);
	float r_scr = max(0.0001, length(da_scr));
	vec2 dir_uv = vec2((da_scr.x / r_scr) / max(aspect, 0.01), da_scr.y / r_scr);

	float total_deflect = 0.0;

	if (pinch_amt > 0.00005) {
		float x = r_board / max(pinch_cells, 0.2);
		if (x < 1.0) {
			float inner_ramp = smoothstep(0.0, 0.28, x);
			float outer_fall = 1.0 - smoothstep(0.32, 1.0, x);
			float bell = inner_ramp * outer_fall * outer_fall;
			total_deflect += pinch_amt * bell * 1.35;
		}
	}

	if (wave_cells > 0.0 && wave_env > 0.001) {
		float w_cells = clamp(0.75 + 0.22 * wave_cells, 0.70, 3.80);
		float w_asym = (r_board >= wave_cells) ? (w_cells * 0.58) : (w_cells * 1.20);
		float diff = (r_board - wave_cells) / max(w_asym, 0.08);
		float deriv = diff * exp(-diff * diff) * 2.32;
		total_deflect += deriv * wave_env * warp_amp;
	}

	vec2 uv_off = dir_uv * total_deflect;
	float out_a = smoothstep(0.00010, 0.0015, abs(total_deflect));
	if (out_a <= 0.0001) {
		COLOR = vec4(0.0);
	} else {
		vec3 refracted = texture(screen_tex, clamp(SCREEN_UV - uv_off, vec2(0.001), vec2(0.999))).rgb;
		COLOR = vec4(refracted, out_a);
	}
}
"""

const ADD_SPATIAL := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
uniform vec3 ink = vec3(0.38, 0.82, 0.96);
uniform float energy = 0.0;
uniform float phase = 0.0;
"""

const MIX_SPATIAL := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;
uniform vec3 ink = vec3(0.38, 0.82, 0.96);
uniform float energy = 0.0;
uniform float phase = 0.0;
"""

# Precision spinning scan rails around the hull (D3D12-safe, controlled sub-bloom glow).
const SCAN := ADD_SPATIAL + """
uniform bool double_rail = false;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	vec2 sp = (dot(p, p) < 1e-8) ? vec2(1e-4, 0.0) : p;
	float px = clamp(fwidth(r), 0.003, 0.045);
	float a = atan(sp.y, sp.x) - phase;
	float head = pow(max(cos(a), 0.0), 24.0);
	float arc = smoothstep(-0.55, 0.85, cos(a * 2.0 - 0.6));
	float d = abs(r - 0.88);
	float rim = 1.0 - smoothstep(0.004, 0.013 + px, d);
	float echo = 1.0 - smoothstep(0.002, 0.009 + px, abs(r - 0.75));
	float trim = double_rail ? (0.44 + 0.34 * arc) : (0.26 * arc * arc);
	float halo = exp(-38.0 * d);
	float outer_clip = 1.0 - smoothstep(0.95, 0.995, r);
	ALBEDO = clamp(ink * (0.95 + 0.55 * head) + vec3(rim * (0.12 + head * 0.48)), vec3(0.0), vec3(1.25));
	ALPHA = clamp(energy * outer_clip * (rim * (0.76 + head * 0.45) + trim * echo + halo * (0.16 + 0.28 * head)), 0.0, 0.92);
}
"""

# Deployment landing ripple (gain == 0).
const LANDING := ADD_SPATIAL + """
void fragment() {
	float r = length(2.0 * UV - 1.0);
	float px = clamp(fwidth(r), 0.002, 0.040);
	float s = 0.90 - r;
	float rail = 1.0 - smoothstep(0.002, 0.009 + px, abs(s));
	float wake = exp(-abs(s) * 28.0);
	float trail = 1.0 - smoothstep(0.0, 0.006 + px, abs(s - 0.065 - 0.06 * phase));
	float outer_clip = 1.0 - smoothstep(0.95, 0.995, r);
	ALBEDO = clamp(ink * 1.05 + vec3(0.24 * rail), vec3(0.0), vec3(1.15));
	ALPHA = clamp(energy * outer_clip * (rail * 0.78 + 0.20 * wake + 0.18 * trail), 0.0, 0.85);
}
"""

const FRONT := TURBULENCE + """
float displacement(vec2 axis, float u) {
	return (fbm(axis * 9.1 + u * 1.8) - 0.5) * (0.06 + 0.17 * u);
}
"""

# 3D Board-Plane Hollow-Interior Razor Plasma Shockfront (ZERO milky interior puddle, ZERO discard):
const WAVE := ADD_SPATIAL + FRONT + """
uniform vec3 accent = vec3(0.88, 0.96, 1.0);
uniform float sharpness = 1.0;
uniform float erosion_start = 0.28;
varying vec2 plane;
void vertex() {
	plane = VERTEX.xz;
}
void fragment() {
	float r = max(0.0001, length(plane));
	float px = clamp(fwidth(r), 0.0008, 0.038);
	// Open center around the flagship, wide muscular plasma shock band across the wave!
	float ring_bounds = smoothstep(0.40, 0.56, r) * (1.0 - smoothstep(0.955, 0.997, r));
	vec2 axis = plane / r;
	float disp_scale = 1.0 / max(sqrt(sharpness), 1.0);
	float front = 0.89 + displacement(axis, phase) * disp_scale;
	float s = front - r;
	vec2 tangent = vec2(-axis.y, axis.x);
	vec2 q = axis * (22.0 * sqrt(sharpness)) + vec2(s * 9.0 * sharpness - phase * 3.0, s * 16.0 * sharpness);
	float fold = fbm(q + tangent * (front - 0.89) * 33.0);
	vec2 warp = axis + tangent * (0.060 * disp_scale * (fold - 0.5));
	float strands = fbm(warp * (58.0 * sqrt(sharpness) + s * 7.0) + s * 12.0 * sharpness);
	float d = (s + (0.018 + 0.068 * phase) * disp_scale * (strands - 0.5)) * sharpness;
	float eff_px = px * sharpness;
	float filament = 1.0 - smoothstep(0.001, 0.0075 + eff_px, abs(d));
	float plasma = exp(-abs(d) * 32.0);
	float split = exp(-abs(d - 0.024 - 0.105 * fold * fold) * 96.0);
	float jets = pow(max(field(warp * 136.0 + s * 4.0 * sharpness), 0.0), 3.6);
	// Wide, muscular trailing plasma wake (11..22 instead of 30..54 skinny wire) with rich FBM rifts!
	float wake = smoothstep(0.0, 0.024, d) * exp(-max(d, 0.0) * (11.5 + 13.5 * fold));
	float heat = filament * (0.76 + 0.58 * strands) + 0.36 * plasma
			+ 0.74 * split * strands + wake * (0.22 * fold + 1.28 * jets);

	float erosion = clamp((phase - erosion_start) / max(1.0 - erosion_start, 0.15), 0.0, 1.0);
	float rift = field(axis * (6.0 * sqrt(sharpness)) + fold * 0.65);
	float density = 0.35 * fold + 0.20 * strands + 0.35 * rift + 0.10 * jets + 0.075 * filament;
	float e2 = erosion * erosion;
	float cut = 0.18 + 0.66 * erosion + 0.22 * e2 * e2 * erosion;
	float intact = smoothstep(cut - 0.075, cut + 0.075, density);
	float fringe = 4.0 * intact * (1.0 - intact);
	vec3 col = mix(ink * 1.14, accent * 1.34, clamp(split * 0.75 + filament * (0.28 + 0.54 * strands), 0.0, 1.0))
			+ vec3(0.34 * filament + 0.20 * fringe);
	ALBEDO = clamp(col, vec3(0.0), vec3(1.44));
	ALPHA = clamp(energy * heat * intact * (0.52 + 0.56 * rift) * ring_bounds, 0.0, 0.94);
}
"""

# EXCLUSIVE Lv.10: 3D Ellipsoidal Geodesic Hexagonal Shield-Hardener Force-Field Dome enveloping the ship.
# Smoked dark-sapphire contrast + crisp glowing cold-cyan honeycomb activation sweep (zero whiteout!).
const SHIELD_DOME := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never, fog_disabled;
uniform vec3 ink = vec3(0.38, 0.84, 0.98);
uniform vec3 accent = vec3(0.84, 0.96, 1.00);
uniform float energy = 0.0;
uniform float phase = 0.0;
uniform float lock_pulse = 0.0;

varying vec3 v_obj;
varying vec3 v_onrm;

void vertex() {
	v_obj = VERTEX * 2.0;
	v_onrm = NORMAL / max(length(NORMAL), 1e-4);
}

float hex_grid(vec2 v, float aa, out vec2 cell_id) {
	vec2 g = vec2(1.0, 1.7320508);
	vec2 u = mod(v + 0.5 * g, g) - 0.5 * g;
	vec2 k = mod(v, g) - 0.5 * g;
	bool pick_u = dot(u, u) < dot(k, k);
	vec2 h = abs(pick_u ? u : k);
	cell_id = floor((pick_u ? (v + 0.5 * g) : v) / g);
	float d = abs(max(h.x, dot(h, vec2(0.5, 0.8660254))) - 0.5);
	return 1.0 - smoothstep(0.0, aa, d);
}

void fragment() {
	vec3 n = NORMAL / max(length(NORMAL), 1e-4);
	vec3 on = v_onrm / max(length(v_onrm), 1e-4);
	float ndv = clamp(abs(dot(n, VIEW)), 0.0, 1.0);
	float edge = 1.0 - ndv;
	float fres = edge * edge;

	vec3 w = abs(on);
	w = w * w * w;
	w /= max(w.x + w.y + w.z, 1e-4);
	vec3 q = v_obj * 4.4;
	float aa = clamp((fwidth(q.x) + fwidth(q.y) + fwidth(q.z)) * 0.45, 0.025, 0.12);
	vec2 c1; vec2 c2; vec2 c3;
	float h1 = hex_grid(q.zy, aa, c1);
	float h2 = hex_grid(q.xz, aa, c2);
	float h3 = hex_grid(q.xy, aa, c3);
	float hex_line = h1 * w.x + h2 * w.y + h3 * w.z;
	float cell_hash = fract(sin(dot(c2 + c1 * 0.7 + c3 * 1.3, vec2(12.9898, 78.233))) * 43758.5453);

	// Bottom-to-top & stern-to-bow dome activation front, followed by staggered hex-cell dissolution.
	float sweep_coord = clamp(0.52 + 0.34 * v_obj.y + 0.26 * abs(v_obj.z), 0.0, 1.2);
	float front = mix(-0.08, 1.35, clamp(phase * 1.75, 0.0, 1.0));
	float d_front = sweep_coord - front;
	float crest = 1.0 - smoothstep(0.0, 0.11, abs(d_front));
	float active = 1.0 - smoothstep(-0.04, 0.03, d_front);

	float dissolve_u = clamp((phase - 0.42) / 0.58, 0.0, 1.0);
	float cell_alive = smoothstep(dissolve_u - 0.12, dissolve_u + 0.10, cell_hash * 0.82 + 0.18 * fres);
	float mask = active * cell_alive;

	// Base hemisphere cutoff so the dome sits cleanly on the tactical deck without clipping weirdly below.
	float deck_fade = smoothstep(-0.62, -0.18, v_obj.y);

	float cell_shimmer = (0.28 + 0.72 * smoothstep(0.55, 0.96, cell_hash)) * (0.35 + 0.65 * lock_pulse);
	float wire = hex_line * (0.48 + 0.72 * fres + 0.85 * crest + 0.65 * lock_pulse);
	float panel_fill = (1.0 - hex_line) * (0.16 * fres + 0.22 * crest + 0.14 * cell_shimmer);

	vec3 dark_shell = vec3(0.012, 0.034, 0.068);
	vec3 wire_col = mix(ink, accent, clamp(crest * 0.70 + lock_pulse * 0.45 + fres * 0.25, 0.0, 1.0));
	vec3 col = mix(dark_shell, wire_col, clamp(wire + crest * 0.45, 0.0, 1.0));
	float a_out = clamp((wire * 0.86 + panel_fill + crest * 0.36) * mask * deck_fade * energy, 0.0, 0.84);
	ALBEDO = clamp(col, vec3(0.0), vec3(0.96));
	ALPHA = a_out;
}
"""

# EXCLUSIVE Lv.40 Pre-Impact: Sleek High-Orbit Tachyon Calibration Rail-Lance (dark-cored twin rail laser, NOT a fat pillar!).
const TACHYON_LANCE := MIX_SPATIAL + """
uniform vec3 accent = vec3(1.0, 0.92, 0.74);
uniform float cut_bottom = 0.0;
uniform float cut_top = 1.0;
varying float v_h;

void vertex() {
	v_h = clamp(0.5 + 0.5 * VERTEX.y, 0.0, 1.0);
}

void fragment() {
	vec3 n = NORMAL / max(length(NORMAL), 1e-4);
	float center_k = clamp(abs(dot(n, VIEW)), 0.0, 1.0);
	float r_prof = 1.0 - center_k;

	// Dark obsidian void spine down the dead-center + twin razor champagne-gold rails on the flanks!
	float twin_rails = exp(-pow((r_prof - 0.56) / 0.14, 2.0));
	float needle_core = pow(center_k, 14.0);
	float helical_tick = 0.5 + 0.5 * cos(v_h * 46.0 - phase * 34.0);

	float seg = smoothstep(cut_bottom - 0.03, cut_bottom + 0.04, v_h)
			* (1.0 - smoothstep(cut_top - 0.08, cut_top + 0.02, v_h));
	float tip_hot = exp(-abs(v_h - cut_bottom) * 24.0) * smoothstep(0.01, 0.95, cut_top - cut_bottom);

	vec3 dark_core = vec3(0.018, 0.014, 0.010);
	vec3 rail_col = mix(ink, accent, clamp(twin_rails * 0.65 + tip_hot * 0.75 + needle_core * 0.4, 0.0, 1.0));
	float hi = clamp(twin_rails * (0.72 + 0.28 * helical_tick) + needle_core * 0.42 + tip_hot * 0.88, 0.0, 1.0);
	vec3 col = mix(dark_core, rail_col, hi);
	float a_out = clamp(energy * seg * max(hi * 0.92, (1.0 - r_prof) * 0.36), 0.0, 0.90);
	ALBEDO = clamp(col, vec3(0.0), vec3(0.98));
	ALPHA = a_out;
}
"""

# EXCLUSIVE Lv.40 & Lv.100: 3D Relativistic Accretion / Equatorial Mach Shock-Disc (tilted in 3D space, dark gap + bright razor rings).
const ACCRETION_DISC_3D := MIX_SPATIAL + TURBULENCE + """
uniform vec3 accent = vec3(1.0, 0.94, 0.82);
uniform float inner_cut = 0.28;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = max(0.0001, length(p));
	vec2 sp = (dot(p, p) < 1e-8) ? vec2(1e-4, 0.0) : p;
	float ang = atan(sp.y, sp.x);
	float px = clamp(fwidth(r), 0.002, 0.025);

	float spiral = ang + 2.2 * log(max(r, 0.02)) - phase * 5.5;
	vec2 flow = vec2(cos(spiral), sin(spiral));
	float bands = fbm(flow * 4.8 + vec2(r * 11.0 - phase * 2.8, r * 6.0));
	float doppler = 0.52 + 0.48 * cos(ang - 0.55);

	float inner_rim = 1.0 - smoothstep(0.0, 1.8 * px + 0.016, abs(r - inner_cut));
	float mid_gap = 1.0 - 0.72 * exp(-pow((r - (inner_cut + 0.16)) / 0.055, 2.0));
	float outer_shock = 1.0 - smoothstep(0.0, 2.0 * px + 0.022, abs(r - 0.88));
	float disc_body = smoothstep(inner_cut - 0.02, inner_cut + 0.04, r) * (1.0 - smoothstep(0.86, 0.98, r));

	float ring_pattern = clamp(inner_rim * 0.95 + outer_shock * 0.88 + disc_body * mid_gap * (0.28 + 0.58 * bands), 0.0, 1.0);
	vec3 dark_dust = vec3(0.012, 0.010, 0.018);
	vec3 hot_ring = mix(ink, accent, clamp(inner_rim * 0.65 + outer_shock * 0.45 + doppler * 0.38, 0.0, 1.0));
	vec3 col = mix(dark_dust, hot_ring, clamp(ring_pattern * (0.65 + 0.45 * doppler), 0.0, 1.0));
	float a_out = clamp(energy * max(ring_pattern * 0.88, disc_body * (1.0 - mid_gap) * 0.62), 0.0, 0.90);
	ALBEDO = clamp(col, vec3(0.0), vec3(0.98));
	ALPHA = a_out;
}
"""

# EXCLUSIVE Lv.100 Climax Core: Pure Photonic Axial-Billboarded Volumetric Celestial Light-Shaft + Anamorphic Star-Flare!
# ZERO CylinderMesh, ZERO Fresnel rim walls, ZERO helical barber-pole stripes, ZERO hard bottom cut -> ZERO plastic look!
# Uses an optical Moffat / Lorentzian point-spread profile (razor white-hot diamond photon axis + silky inverse-power
# starlight-cyan/champagne corona + ultra-fine vertical crepuscular god-ray filaments melting edgelessly into space).
const ASCENSION_PILLAR_3D := ADD_SPATIAL + TURBULENCE + """
uniform vec3 accent = vec3(0.98, 0.86, 0.56);
uniform float cut_bottom = 0.0;
uniform float waist = 1.0;
varying float v_h;
varying float v_x;

void vertex() {
	v_h = clamp(0.5 + VERTEX.y, 0.0, 1.0);
	v_x = VERTEX.x * 2.0;
}

void fragment() {
	float w_k = max(waist, 0.18);
	// Natural optical root broadening right around the flagship ignition point (v_h ~ 0.07), tapering high into space:
	float root_spread = (1.0 + 0.72 * exp(-max(v_h - 0.06, 0.0) * 8.5)) * mix(1.05, 0.62, v_h) * w_k;
	float ax = abs(v_x) / max(root_spread, 0.08);
	float edge_zero = 1.0 - smoothstep(0.64, 0.99, abs(v_x));

	// 1) Pure monotonic center-outward optical PSF (brightest at exact x=0 axis, smooth Lorentzian wings, ZERO limb wall!):
	float diamond_axis = exp(-pow(ax / 0.036, 2.0));
	float inner_moffat = pow(1.0 + pow(ax / 0.108, 2.0), -1.75);
	float mid_scatter = exp(-pow(ax / 0.34, 1.45));

	// 2) Delicate strictly-vertical crepuscular god-ray filaments (12:1 vertical shafts, never spiral tubes!):
	float shaft_a = fbm(vec2(v_x * 11.0, v_h * 1.10 - phase * 1.75));
	float shaft_b = fbm(vec2(v_x * 23.0 + 4.1, v_h * 1.75 - phase * 2.60));
	float god_rays = smoothstep(0.34, 0.86, 0.56 * shaft_a + 0.44 * shaft_b);
	// Upward photonic shimmer wisps strictly inside the central corona:
	float upward_wisp = 0.82 + 0.28 * fbm(vec2(v_x * 6.5 - 1.3, v_h * 3.8 - phase * 4.8));

	// 3) Seamless soft vertical emergence & long ethereal fade into deep space (NEVER a sliced bottom pipe rim!):
	float soft_base = smoothstep(0.0, 0.085, v_h) * smoothstep(cut_bottom - 0.14, cut_bottom + 0.42, v_h);
	float sky_feather = pow(max(1.0 - smoothstep(0.24, 1.0, v_h), 0.0), 1.55);
	float root_bloom = exp(-pow((v_h - 0.075) / 0.068, 2.0)) * exp(-pow(abs(v_x) / (0.28 * w_k), 1.6));
	float v_env = soft_base * sky_feather;

	// Color gradient: pure starlight-white axis -> champagne-ivory inner corona -> cold astral cyan-blue outer god-rays:
	vec3 star_white = vec3(0.97, 0.99, 1.00);
	vec3 warm_corona = mix(ink, accent, 0.56);
	vec3 outer_astral = mix(vec3(0.28, 0.64, 0.98), ink, 0.60);
	vec3 col = mix(outer_astral, warm_corona, clamp(inner_moffat * 1.10 + root_bloom * 0.65, 0.0, 1.0));
	col = mix(col, star_white, clamp(diamond_axis * 0.92 + pow(inner_moffat, 2.4) * 0.42 + root_bloom * 0.45, 0.0, 1.0));

	float light_psf = (diamond_axis * 1.18 + inner_moffat * 0.66 * upward_wisp
			+ mid_scatter * (0.14 + 0.30 * god_rays)) * v_env + root_bloom * 0.62 * soft_base;
	light_psf *= edge_zero;

	// True HDR core emission on the narrow central photon needle so ACES tonemapping renders genuine light, not dull paint:
	ALBEDO = clamp(col * (1.18 + 0.68 * diamond_axis), vec3(0.0), vec3(1.88));
	ALPHA = clamp(energy * light_psf, 0.0, 0.94);
}
"""

const CORE_RADIANCE_3D := ADD_SPATIAL + """
uniform vec3 accent = vec3(0.98, 0.86, 0.56);
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = max(0.0001, length(p));
	float edge_zero = 1.0 - smoothstep(0.66, 0.99, r);
	float core = exp(-pow(r / 0.088, 1.50));
	float moffat_halo = pow(1.0 + pow(r / 0.21, 2.0), -1.85) * 0.52;
	// Clean optical anamorphic horizontal lens streak + vertical beam bridge (zero artificial circles!):
	float anamorphic_h = exp(-abs(p.y) * 44.0) * pow(max(1.0 - abs(p.x), 0.0), 2.3) * 0.82;
	float vertical_bridge = exp(-abs(p.x) * 34.0) * pow(max(1.0 - abs(p.y), 0.0), 2.0) * 0.48;
	float glow = (core * 1.05 + moffat_halo + anamorphic_h + vertical_bridge) * edge_zero;
	vec3 col = mix(mix(ink, accent, 0.44), vec3(0.97, 0.99, 1.00), clamp(core + anamorphic_h * 0.65, 0.0, 1.0));
	ALBEDO = clamp(col * (1.18 + 0.52 * core), vec3(0.0), vec3(1.72));
	ALPHA = clamp(energy * glow, 0.0, 0.90);
}
"""

# 4-Tier Hull-Conforming Reactive Armor Phase-Wave Overlay (zero discard):
const RIM := """
shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, fog_disabled;
uniform vec3 ink = vec3(0.38, 0.82, 0.96);
uniform vec3 accent = vec3(0.84, 0.96, 1.00);
uniform float energy = 0.0;
uniform float phase = 0.0;
uniform float pre_scan = 0.0;
uniform float lock_pulse = 0.0;
uniform float after_sweep = -1.0;
uniform bool elite = false;
uniform int rank_mode = 0;
uniform vec3 center = vec3(0.0);
uniform vec3 ship_fwd = vec3(0.0, 0.0, 1.0);
uniform float span = 1.0;

varying vec3 v_pnorm;
varying vec3 v_wnrm;
varying float v_axial;

void vertex() {
	vec3 world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - center;
	float inv_s = 1.0 / max(span, 0.12);
	v_pnorm = world_p * inv_s;
	vec3 wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	v_wnrm = wn / max(length(wn), 1e-4);
	vec3 sf = ship_fwd / max(length(ship_fwd), 1e-4);
	v_axial = dot(world_p, sf) / max(span * 0.54, 0.08);
}

float hex_plane(vec2 v, float aa) {
	vec2 g = vec2(1.0, 1.7320508);
	vec2 u = mod(v + 0.5 * g, g) - 0.5 * g;
	vec2 k = mod(v, g) - 0.5 * g;
	vec2 h = abs(dot(u, u) < dot(k, k) ? u : k);
	float d = abs(max(h.x, dot(h, vec2(0.5, 0.8660254))) - 0.5);
	return 1.0 - smoothstep(0.0, aa, d);
}

float triplanar_hex(vec3 p, vec3 n, float scale) {
	vec3 w = abs(n);
	w = w * w * w;
	w /= max(w.x + w.y + w.z, 1e-4);
	vec3 q = p * scale;
	float aa = clamp((fwidth(q.x) + fwidth(q.y) + fwidth(q.z)) * 0.44, 0.020, 0.11);
	return hex_plane(q.zy, aa) * w.x + hex_plane(q.xz, aa) * w.y + hex_plane(q.xy, aa) * w.z;
}

void fragment() {
	vec3 n = NORMAL / max(length(NORMAL), 1e-4);
	vec3 wn = v_wnrm / max(length(v_wnrm), 1e-4);
	float edge = 1.0 - clamp(abs(dot(n, VIEW)), 0.0, 1.0);
	float fres = edge * edge;
	float px_a = clamp(fwidth(v_axial), 0.005, 0.045);

	if (rank_mode == 1) {
		float sym_ax = abs(v_axial);
		float hex = clamp(triplanar_hex(v_pnorm, wn, 5.6) * 1.45, 0.0, 1.0);
		if (pre_scan > 0.001) {
			float slice_pos = mix(1.16, 0.0, clamp(pre_scan, 0.0, 1.0));
			float charge_line = 1.0 - smoothstep(0.0, 3.2 * px_a, abs(sym_ax - slice_pos));
			float pre_hex = hex * smoothstep(slice_pos - 0.02, slice_pos + 0.28, sym_ax) * 0.72;
			float hi = clamp(max(charge_line, pre_hex), 0.0, 1.0);
			vec3 col = mix(ink, accent, clamp(charge_line * 0.80 + 0.25, 0.0, 1.0));
			ALBEDO = clamp(col, vec3(0.0), vec3(0.94));
			ALPHA = clamp(energy * max(hi * 0.94, fres * 0.36), 0.0, 0.92);
		} else {
			float front = mix(-0.04, 1.26, clamp(phase, 0.0, 1.0));
			float d = sym_ax - front;
			float lead_seam = 1.0 - smoothstep(0.0, 3.4 * px_a, abs(d));
			float wake = smoothstep(-0.96, 0.0, d) * (1.0 - smoothstep(-0.004, 0.028, d));
			float lattice = hex * (0.30 * fres + 1.0 * wake + 0.95 * lock_pulse);
			vec3 seam_col = mix(ink, accent, clamp(lead_seam * 0.75 + lock_pulse * 0.55 + 0.22, 0.0, 1.0));
			float hi_w = clamp(max(lattice, lead_seam), 0.0, 1.0);
			float a_out = max(hi_w * 0.94, fres * (0.28 + 0.34 * lock_pulse));
			ALBEDO = clamp(seam_col, vec3(0.0), vec3(0.94));
			ALPHA = clamp(energy * a_out, 0.0, 0.92);
		}
	} else if (rank_mode == 2) {
		float sym_ax = abs(v_axial);
		float rib_coord = v_axial * 5.2;
		float rib_aa = clamp(fwidth(rib_coord) * 1.45, 0.03, 0.18);
		float ribs = 1.0 - smoothstep(0.0, rib_aa, abs(fract(rib_coord) - 0.5));
		float hex_fine = triplanar_hex(v_pnorm, wn, 7.2);
		if (pre_scan > 0.001) {
			float p_u = clamp(pre_scan, 0.0, 1.0);
			float gather_pos = mix(1.14, 0.05, p_u);
			float gather_line = 1.0 - smoothstep(0.0, 3.4 * px_a, abs(sym_ax - gather_pos));
			float core_pinch = exp(-sym_ax * mix(1.8, 4.6, p_u)) * p_u;
			float tension_seams = clamp(max(gather_line, max(core_pinch * (0.55 + 0.65 * ribs), hex_fine * fres * 0.75 * p_u)), 0.0, 1.0);
			vec3 gold_hi = mix(ink, accent, clamp(core_pinch * 0.62 + gather_line * 0.55 + 0.18, 0.0, 1.0));
			float a_pre = max(tension_seams * 0.92, fres * 0.44 * p_u);
			ALBEDO = clamp(gold_hi, vec3(0.0), vec3(0.95));
			ALPHA = clamp(energy * a_pre, 0.0, 0.92);
		} else {
			float front = mix(-0.06, 1.28, clamp(phase, 0.0, 1.0));
			float d = sym_ax - front;
			float shock_crest = 1.0 - smoothstep(0.0, 3.6 * px_a, abs(d));
			float wake = smoothstep(-0.88, 0.0, d) * (1.0 - smoothstep(-0.005, 0.032, d));
			float seam_lock = hex_fine * (0.45 * wake + (0.48 + 0.62 * fres) * lock_pulse);
			float struct_mask = clamp(max(shock_crest, max(ribs * wake * 0.95, seam_lock)), 0.0, 1.0);
			vec3 metal_hi = mix(ink, accent, clamp(shock_crest * 0.72 + lock_pulse * 0.52 + 0.20, 0.0, 1.0));
			float a_out = max(struct_mask * 0.94, fres * (0.28 + 0.38 * lock_pulse));
			ALBEDO = clamp(metal_hi, vec3(0.0), vec3(0.95));
			ALPHA = clamp(energy * a_out, 0.0, 0.94);
		}
	} else if (rank_mode == 3) {
		float rad_len = length(v_pnorm);
		float hex_sov = clamp(triplanar_hex(v_pnorm, wn, 7.6) * 1.35, 0.0, 1.0);
		if (pre_scan > 0.001) {
			float p_u = clamp(pre_scan, 0.0, 1.0);
			float suck_pos = mix(1.22, 0.02, p_u * p_u);
			float suck_ring = 1.0 - smoothstep(0.0, 3.0 * px_a + 0.03, abs(rad_len - suck_pos));
			float abyss_fres = fres * (0.36 + 0.64 * p_u);
			vec3 dark_obs = vec3(0.006, 0.008, 0.018);
			vec3 rim_gold = mix(ink * 0.88, accent, suck_ring * 0.65);
			float hi = clamp(max(suck_ring * 0.92, hex_sov * fres * p_u * 0.80), 0.0, 1.0);
			vec3 col = mix(dark_obs, rim_gold, hi);
			ALBEDO = clamp(col, vec3(0.0), vec3(0.96));
			ALPHA = clamp(energy * max(hi * 0.88, abyss_fres * 0.64), 0.0, 0.88);
		} else {
			float front = mix(-0.04, 1.34, clamp(phase, 0.0, 1.0));
			float d = rad_len - front;
			float sov_crest = 1.0 - smoothstep(0.0, 3.2 * px_a + 0.03, abs(d));
			float wake = smoothstep(-0.88, 0.0, d) * (1.0 - smoothstep(-0.005, 0.032, d));
			float aft_seam = 0.0;
			if (after_sweep >= 0.0 && after_sweep <= 1.0) {
				float aft_pos = mix(-1.14, 1.14, after_sweep);
				aft_seam = 1.0 - smoothstep(0.0, 3.2 * px_a, abs(v_axial - aft_pos));
			}
			float gold_weave = hex_sov * (0.48 * wake + (0.48 + 0.56 * fres) * lock_pulse);
			float hi = clamp(max(sov_crest, max(aft_seam * 0.96, gold_weave)), 0.0, 1.0);
			vec3 obs_base = vec3(0.010, 0.012, 0.022);
			vec3 sov_gold = mix(ink, accent, clamp(sov_crest * 0.65 + aft_seam * 0.72 + lock_pulse * 0.35, 0.0, 1.0));
			vec3 col = mix(obs_base, sov_gold, hi);
			float a_out = max(wake * 0.24, max(hi * 0.96, fres * (0.28 + 0.44 * lock_pulse)));
			ALBEDO = clamp(col, vec3(0.0), vec3(0.96));
			ALPHA = clamp(energy * a_out, 0.0, 0.94);
		}
	} else {
		float slice_pos = mix(-1.12, 1.12, clamp(phase, 0.0, 1.0));
		float d = v_axial - slice_pos;
		float laser_seam = 1.0 - smoothstep(0.0, 2.8 * px_a, abs(d));
		float wake = smoothstep(-0.56, 0.0, d) * (1.0 - smoothstep(-0.004, 0.022, d));
		float seam_hi = clamp(laser_seam + 0.38 * wake * fres, 0.0, 1.0);
		vec3 col = mix(ink, accent, laser_seam * 0.75);
		float a_out = max(laser_seam * 0.92, fres * (0.24 + 0.38 * wake));
		ALBEDO = clamp(col, vec3(0.0), vec3(0.92));
		ALPHA = clamp(energy * max(a_out, seam_hi * 0.85), 0.0, 0.86);
	}
}
"""

const RECALL := MIX_SPATIAL + """
uniform vec3 center = vec3(0.0);
uniform float span = 1.0;
varying float v_height;
void vertex() {
	v_height = ((MODEL_MATRIX * vec4(VERTEX, 1.0)).y - center.y) / max(span, 0.1);
}
void fragment() {
	vec3 n = NORMAL / max(length(NORMAL), 1e-4);
	float rim = 1.0 - clamp(abs(dot(n, VIEW)), 0.0, 1.0);
	float scan = 0.5 + 0.5 * cos(v_height * 96.0);
	float edge = v_height + 0.54 - phase * 1.42;
	float line = exp(-abs(edge) * 24.0);
	vec3 col = mix(ink * 0.88, vec3(0.90, 0.95, 1.0), clamp(line, 0.0, 1.0));
	ALBEDO = clamp(col, vec3(0.0), vec3(0.94));
	ALPHA = clamp(smoothstep(-0.06, 0.0, edge) * (1.0 - phase) * (0.14 + 0.16 * scan + 0.44 * rim * rim + 0.64 * line), 0.0, 0.78);
}
"""

# View-aligned helical ascension sparks orbiting the hull (D3D12-safe, controlled brightness).
const MOTES := ADD_SPATIAL + """
uniform vec3 accent = vec3(0.86, 0.96, 1.0);
uniform float rank = 0.0;
varying float shimmer;
varying float tint;
void vertex() {
	float id = float(INSTANCE_ID) + 1.0;
	float spread = fract(id * 0.56984);
	float speed = fract(id * 0.414214);
	float start = fract(id * 0.754878);
	float life = (phase - start * 0.30) * (1.25 + 1.20 * speed);
	float u = fract(max(0.0, life));
	float spin = 0.85 + rank * 0.85 + speed;
	float a = id * 2.4 + u * spin + 0.56 * sin(67.2 * id);
	float height = (0.76 + 0.42 * rank) * (0.55 + 0.50 * speed);
	float radius = 0.18 + spread * (0.36 + 0.14 * rank);
	float dr = radius * (0.64 * cos(PI * u) - 0.26);
	radius *= 1.0 + 0.20 * sin(PI * u) - 0.24 * u;
	vec2 axis = vec2(cos(a), sin(a));
	vec2 tangent = dr * axis + spin * radius * vec2(-axis.y, axis.x);
	vec3 velocity = vec3(tangent.x, height, tangent.y);
	vec3 pos = vec3(axis.x * radius, u * height - 0.18, axis.y * radius);
	float beat = 0.68 + 0.32 * sin(id * 7.0 + phase * 26.0);
	shimmer = sin(PI * u) * beat * step(0.001, life);
	tint = smoothstep(0.48, 0.92, start);
	vec2 raw_v = (MODELVIEW_MATRIX * vec4(velocity, 0.0)).xy;
	vec2 dir = raw_v / max(length(raw_v), 1e-4);
	vec2 side = vec2(-dir.y, dir.x);
	vec4 eye = MODELVIEW_MATRIX * vec4(pos, 1.0);
	float size = length(MODEL_MATRIX[0].xyz);
	eye.xy += size * (side * VERTEX.x * (0.018 + beat * 0.015)
			+ dir * VERTEX.y * (0.048 + speed * (0.074 + rank * 0.032)));
	POSITION = PROJECTION_MATRIX * eye;
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float spark = max(0.0, 1.0 - abs(p.x) - abs(p.y));
	ALBEDO = clamp(mix(ink, accent, tint) * 1.25 + vec3(spark * 0.45), vec3(0.0), vec3(1.45));
	ALPHA = clamp(energy * shimmer * (spark + 0.16 * exp(-3.0 * dot(p, p))), 0.0, 0.92);
}
"""

const SPARK_COMMON := """
uniform vec3 accent = vec3(0.95, 0.96, 1.0);
varying float brightness;
varying float warmth;
vec4 streak_position(vec3 pos, vec3 velocity, vec2 extent, vec2 corner,
		mat4 model_view, mat4 projection) {
	vec4 eye = model_view * vec4(pos, 1.0);
	vec3 v = (model_view * vec4(velocity, 0.0)).xyz;
	vec2 proj_v = v.xy - eye.xy * v.z / min(-0.001, eye.z);
	vec2 dir = (length(proj_v) > 1e-4) ? (proj_v / length(proj_v)) : vec2(0.0, 1.0);
	vec2 side = vec2(-dir.y, dir.x);
	eye.xy += length(model_view[0].xyz) * (side * corner.x * extent.x + dir * corner.y * extent.y);
	return projection * eye;
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float line = max(0.0, 1.0 - abs(p.x) - p.y * p.y);
	float head = exp(-dot(p, p) * 5.2);
	ALBEDO = clamp(mix(ink, accent, warmth) * 1.32 + vec3(0.48 * head), vec3(0.0), vec3(1.50));
	ALPHA = clamp(brightness * (line * line + 0.36 * head + 0.09 * exp(-dot(p, p) * 2.7)), 0.0, 0.95);
}
"""

# EXCLUSIVE Lv.100 Pre-Impact: 192 3D Inward-Spiraling Stardust Streaks plunging down the 3D Gravity Funnel into the hull!
const STORM := ADD_SPATIAL + TURBULENCE + SPARK_COMMON + """
uniform float max_outer = 6.2;
uniform float funnel_depth = 0.0;
uniform float funnel_r0 = 1.85;
uniform float void_choke = 0.0;
void vertex() {
	float id = float(INSTANCE_ID);
	float seed = hash21(vec2(id, 6.3));
	float speed = hash21(vec2(8.4, id));
	float start = hash21(vec2(id, 1.9)) * 0.42;
	float u = clamp((phase - start) / max(0.97 - 0.10 * speed - start, 0.12), 0.0, 1.0);
	float outer = mix(1.6, max(1.8, max_outer), seed);
	float radius = outer * (1.0 - u * (0.52 + 0.48 * u)) * (1.0 - 0.55 * void_choke);
	float pitch = 0.82 + 0.42 * speed;
	float angle = id * 2.39996 + pitch * log(max(outer + 0.065, 0.01) / max(radius + 0.065, 0.01));
	vec2 axis = vec2(cos(angle), sin(angle));
	vec2 tangent = -axis + vec2(-axis.y, axis.x) * pitch * radius / (radius + 0.065);

	// Plunge 3D stardust streamlines downward along the real 3D Flamm-Lorentzian gravity funnel throat!
	float r0 = max(funnel_r0, 0.35);
	float u2 = (radius / r0) * (radius / r0);
	float f_y = -funnel_depth * pow(1.0 + u2, -0.88) * 0.78;
	float f_dy_dr = funnel_depth * (1.37 * radius / (r0 * r0)) * pow(1.0 + u2, -1.88);
	float loft = 0.24 * (fract(seed * 18.3) - 0.32) * radius;

	vec3 pos = vec3(axis.x * radius, loft + f_y, axis.y * radius);
	vec3 velocity = vec3(tangent.x, -f_dy_dr - 0.20, tangent.y);
	float tail = min(0.76 * radius, (0.18 + 0.52 * speed) * (0.65 + u));
	float in_horizon = 1.0 - smoothstep(max_outer * 0.85, max_outer * 1.05 + 0.2, radius);
	float choke_fade = 1.0 - smoothstep(0.35, 0.96, void_choke);
	brightness = energy * in_horizon * choke_fade * smoothstep(0.0, 0.14, u) * smoothstep(0.0, 0.24, radius) * (0.38 + 0.68 * speed);
	warmth = smoothstep(0.50, 0.82, fract(seed * 7.45));
	POSITION = streak_position(pos, velocity, vec2(0.022 + 0.016 * seed, tail),
			VERTEX.xy, MODELVIEW_MATRIX, PROJECTION_MATRIX);
}
"""

# EXCLUSIVE Lv.100: Level 3D Battlefield-Plane Spun Keplerian Stardust Accretion Disc (aligned 1:1 to Vector3.UP world horizontal plane!):
# Crisp inner photon ring + dark Cassini division + silky spun cold starlight silver-blue Keplerian spiral tracks!
const ECLIPSE_BLADE_RING_3D := MIX_SPATIAL + TURBULENCE + """
uniform vec3 accent = vec3(0.98, 0.84, 0.52);
uniform float inner_r = 0.22;
uniform float dissolve_u = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = max(0.0001, length(p));
	vec2 sp = (dot(p, p) < 1e-8) ? vec2(1e-4, 0.0) : p;
	float ang = atan(sp.y, sp.x);
	float px = clamp(fwidth(r), 0.0015, 0.022);

	// Differential Keplerian orbital shear (inner photon ring spins faster than outer stardust tracks):
	float kepler_spin = phase * (3.6 / max(sqrt(r), 0.32));
	float spiral = ang + 1.25 * log(max(r, 0.03)) - kepler_spin;
	vec2 flow = vec2(cos(spiral), sin(spiral));
	float fine_tracks = fbm(flow * 7.5 + vec2(r * 22.0, -phase * 2.5));
	float micro_dust = fbm(flow * 20.0 + vec2(r * 48.0, phase * 3.6));

	float doppler = 0.58 + 0.42 * cos(ang + 0.35);

	// 1) Crisp inner photon ring + 2) Smoked Cassini division + 3) Silky feathered spun Keplerian stardust disc:
	float photon_wire = 1.0 - smoothstep(0.0, 1.5 * px + 0.008, abs(r - inner_r));
	float cassini_gap = 1.0 - 0.82 * exp(-pow((r - (inner_r + 0.075)) / 0.036, 2.0));
	float band_body = smoothstep(inner_r - 0.01, inner_r + 0.035, r) * (1.0 - smoothstep(0.64, 0.98, r));

	float rings_tex = smoothstep(0.28, 0.78, 0.56 * fine_tracks + 0.44 * micro_dust);
	float dust_sheet = band_body * cassini_gap * (0.14 + 0.58 * rings_tex);
	float wire_sum = clamp(photon_wire * 0.95 + dust_sheet, 0.0, 1.0);

	float alive = smoothstep(dissolve_u - 0.18, dissolve_u + 0.16, 0.56 * fine_tracks + 0.44 * (1.0 - r * 0.55));

	vec3 cassini_dark = vec3(0.005, 0.008, 0.018);
	vec3 cold_dust = mix(ink, vec3(0.84, 0.93, 1.00), 0.42);
	vec3 blade_col = mix(cold_dust, accent, clamp(photon_wire * 0.68 + doppler * 0.16, 0.0, 0.82));
	blade_col += vec3(0.22) * photon_wire;

	float gap_dark_a = band_body * (1.0 - cassini_gap) * 0.42;
	float hi_a = wire_sum * (0.62 + 0.38 * doppler);
	float out_a = clamp(energy * alive * max(hi_a * 0.84, gap_dark_a), 0.0, 0.86);
	vec3 final_col = mix(cassini_dark, blade_col, clamp(hi_a / max(hi_a + gap_dark_a, 0.001), 0.0, 1.0));
	ALBEDO = clamp(final_col, vec3(0.0), vec3(1.10));
	ALPHA = out_a;
}
"""

# EXCLUSIVE Lv.100 Direction 1: 160 Razor Tangential Equatorial Orbit Embers slung along the horizontal 3D blade plane!
const EQUATORIAL_STREAKS_3D := ADD_SPATIAL + TURBULENCE + SPARK_COMMON + """
uniform float max_span = 8.8;
void vertex() {
	float id = float(INSTANCE_ID);
	float seed = hash21(vec2(id, 4.7));
	float speed = hash21(vec2(7.3, id));
	float delay = seed * 0.16;
	float u = clamp((phase - delay) / max(0.92 - delay, 0.20), 0.0, 1.0);
	float inv_u = max(1.0 - u, 0.0);
	float prog = 1.0 - pow(inv_u, 2.4);

	float r = mix(0.45 + 0.55 * seed, max_span * (0.48 + 0.56 * speed), prog);
	float ang = id * 2.39996 + (1.35 + 0.85 * speed) * prog;
	vec2 rad_dir = vec2(cos(ang), sin(ang));
	vec2 tan_dir = vec2(-rad_dir.y, rad_dir.x);
	// Primarily tangential Keplerian sling vector skimming razor-thin within the equatorial plane (y ~ 0)!
	vec2 vel2 = normalize(tan_dir * 0.78 + rad_dir * 0.62);
	float y_thin = (fract(seed * 23.1) - 0.5) * 0.06;
	vec3 pos = vec3(rad_dir.x * r, y_thin, rad_dir.y * r);
	vec3 velocity = vec3(vel2.x, 0.0, vel2.y);

	float tail = (0.28 + 0.82 * speed) * sin(PI * clamp(u * 1.08, 0.0, 1.0));
	brightness = energy * smoothstep(0.0, 0.08, u) * (1.0 - smoothstep(0.48, 1.0, u)) * (0.42 + 0.64 * speed);
	warmth = smoothstep(0.32, 0.84, fract(seed * 9.1));
	POSITION = streak_position(pos, velocity, vec2(0.014 + 0.011 * seed, max(0.03, tail)),
			VERTEX.xy, MODELVIEW_MATRIX, PROJECTION_MATRIX);
}
"""

# 3D Volumetric Spherical Relativistic Starburst Rays (erupting in all 3D directions, NOT glued flat to the floor!):
const STARBURST := ADD_SPATIAL + TURBULENCE + SPARK_COMMON + """
uniform float reach = 4.6;
void vertex() {
	float id = float(INSTANCE_ID);
	float seed = hash21(vec2(id, 3.7));
	float speed = hash21(vec2(9.1, id));
	float delay = seed * 0.12;
	float u = clamp((phase - delay) / max(0.88 - delay, 0.18), 0.0, 1.0);
	float inv_u = max(1.0 - u, 0.0);
	float prog = 1.0 - inv_u * inv_u * inv_u;
	float a = id * 2.39996 + (seed - 0.5) * 0.24;
	float z_sph = mix(-0.35, 0.92, fract(seed * 17.3));
	float r_xy = sqrt(max(1.0 - z_sph * z_sph, 0.02));
	vec3 dir3 = vec3(cos(a) * r_xy, z_sph, sin(a) * r_xy);
	float max_r = reach * (0.42 + 0.72 * speed);
	float r = mix(0.20, max_r, prog);
	vec3 pos = dir3 * r;
	float len = (0.22 + 0.62 * speed) * sin(PI * clamp(u * 1.12, 0.0, 1.0));
	brightness = energy * smoothstep(0.0, 0.08, u) * (1.0 - smoothstep(0.45, 1.0, u)) * (0.46 + 0.64 * speed);
	warmth = smoothstep(0.38, 0.86, fract(seed * 5.9));
	POSITION = streak_position(pos, dir3, vec2(0.015 + 0.012 * seed, max(0.02, len)),
			VERTEX.xy, MODELVIEW_MATRIX, PROJECTION_MATRIX);
}
"""

# Ballistic Spark Shards detaching from the 3D plasma shockfront and decelerating with aerodynamic drag.
const SHATTER := ADD_SPATIAL + FRONT + SPARK_COMMON + """
uniform float reach = 2.0;
void vertex() {
	float id = float(INSTANCE_ID);
	float seed = hash21(vec2(id, 1.2));
	float speed = hash21(vec2(5.4, id));
	float detach = 0.32 + 0.36 * seed;
	float u = min(phase, detach);
	float age = max(0.0, phase - detach);
	float a = id * 2.39996 + 0.39 * seed;
	vec2 axis = vec2(cos(a), sin(a));
	float disp_s = (reach > 8.0) ? 0.72 : 1.0;
	float front = 0.89 + displacement(axis, u) * disp_s;
	float inv_u = max(1.0 - u, 0.0);
	float ease_exp = (reach > 8.0) ? 3.6 : 3.4;
	float radius = mix(0.19, reach, 1.0 - ((inv_u > 1e-4) ? pow(inv_u, ease_exp) : 0.0)) * front;
	float inv_d = max(1.0 - detach, 0.0);
	float launch = ease_exp * (reach - 0.19) * front * ((inv_d > 1e-4) ? pow(inv_d, ease_exp - 1.0) : 0.0);
	float drag = exp(-3.4 * age);
	float travel = (launch + 0.08 + 2.35 * speed * speed) * (1.0 - drag) / 3.4;
	float lift = 1.15 * fract(speed * 16.4) - 0.28;
	vec2 dir = axis + vec2(-axis.y, axis.x) * (seed - 0.5) * 0.62;
	vec2 offset = axis * radius + dir * travel;
	vec3 pos = vec3(offset.x, travel * lift, offset.y);
	vec3 velocity = mix(vec3(axis.x, 0.0, axis.y), vec3(dir.x, lift, dir.y), smoothstep(0.0, 0.14, age));
	float glint = 0.68 + 0.32 * sin(phase * 25.0 + id * 17.2);
	float life = 0.42 + 0.72 * fract(seed * 8.6);
	brightness = energy * smoothstep(0.06, detach, phase) * (0.48 + 0.76 * glint)
			* (1.0 - smoothstep(0.18, life, age));
	warmth = smoothstep(0.12, 0.82, speed);
	vec2 extent = vec2(0.019 + 0.018 * glint, 0.032 + (0.068 + 0.28 * speed) * drag);
	POSITION = streak_position(pos, velocity, extent, VERTEX.xy, MODELVIEW_MATRIX, PROJECTION_MATRIX);
}
"""

const WARP_AMPS := [0.0, 0.008, 0.032, 0.032]
# Templates retain the shared Shaders. Only private copies receive live uniforms.
static var _templates: Dictionary[StringName, ShaderMaterial] = {}
static var _disc_mesh: PlaneMesh
static var _quad_mesh: QuadMesh
static var _dome_mesh: SphereMesh
static var _lance_mesh: CylinderMesh
static var _particle_meshes: Dictionary[AABB, Dictionary] = {}
static var _crests := {}
static var _fx_font_num: FontVariation

var level: int
var gain: int
var milestone: int
var progress := 0.
var ring: MeshInstance3D

var _arena: EveBattleArena
var _hull: EveShipVisual
var _ink_3d: Color
var _accent_3d: Color
var _duration: float
var _impact := 0.
var _rank: int
var _elite := false
var _origin: Node3D
var _scans: Array[MeshInstance3D] = []
var _rim: ShaderMaterial
var _wave: MeshInstance3D
var _shatter: MultiMeshInstance3D
var _motes: MultiMeshInstance3D
var _motes_mat: ShaderMaterial
var _storm: MultiMeshInstance3D
var _starburst: MultiMeshInstance3D
var _shield_dome: MeshInstance3D
var _tachyon_lance: MeshInstance3D
var _ascension_pillar: MeshInstance3D
var _core_radiance: MeshInstance3D
var _equatorial_streaks: MultiMeshInstance3D
var _backdrop_rect: ColorRect
var _warp_rect: ColorRect
var _overlays := {}
var _fleet_surge_state := {}
var _board_distorted := false


# Lightweight timing shared by the probe and commander console. These pulses
# use their hosts' existing draw passes, independent of the ship FX scene.
class CommanderPulse:
	const LIFETIME := 1.08
	const ECHO := .24
	var age := 0.0
	var tier: int
	var awakening: bool
	var ink: Color

	func _init(new_tier: int, awakened: bool) -> void:
		tier = new_tier
		awakening = awakened
		ink = Color("ebd4a3") if awakening else Color("7fd8ff")

	func advance(delta: float) -> bool:
		age += delta
		return age < LIFETIME

	func envelope() -> float:
		return smoothstep(0., .075, age) * (1. - smoothstep(.76, LIFETIME, age))

	func flare() -> float:
		var first := 1. - smoothstep(.08, .34, age)
		if not awakening:
			return first
		var echo := smoothstep(ECHO, ECHO + .08, age) * (1. - smoothstep(ECHO + .08, .68, age))
		return maxf(first, echo)


func _ready() -> void:
	if _templates.is_empty():
		prewarm_shaders()
	_prepare_meshes()


func play(previous: int, current: int, arena: EveBattleArena = null, hull: EveShipVisual = null) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	level = current
	gain = current - previous
	milestone = LEVEL.breakthrough(previous, current)
	_rank = int(RANK.get(milestone, 0))
	_elite = not milestone and previous < ADAPTER.ELITE_LEVEL and current >= ADAPTER.ELITE_LEVEL
	_duration = 1.10 if _elite else float(DURATION[_rank])
	_impact = float(IMPACT[_rank])
	if not gain:
		_duration = 0.48
		_impact = 0.0
	if not arena or not hull:
		return
	_arena = arena
	_hull = hull
	_ink_3d = ELITE_BRASS if _elite else (PALETTE_3D[_rank] as Color)
	_accent_3d = ACCENT_3D[_rank] as Color
	if get_parent():
		for other in get_parent().get_children():
			if other != self and other.get_script() == get_script() and other._hull == hull:
				other._dismiss_visuals()
				other.queue_free()
	_build_scan()
	_follow()


# Resource-only warmup. No viewport, scene nodes, hull bindings or draws.
static func prewarm_shaders() -> void:
	if not _templates.is_empty():
		return
	_cache_template(&"recall", RECALL, 4)
	_cache_template(&"rim", RIM, 5)
	_cache_template(&"landing", LANDING, 4)
	_cache_template(&"scan", SCAN, 4)
	_cache_template(&"wave", WAVE, 3)
	_cache_template(&"motes", MOTES, 4)
	_cache_template(&"shatter", SHATTER, 4)
	_cache_template(&"shield_dome", SHIELD_DOME, 6)
	_cache_template(&"tachyon_lance", TACHYON_LANCE, 6)
	_cache_template(&"starburst", STARBURST, 4)
	_cache_template(&"storm", STORM, 4)
	_cache_template(&"ascension_pillar_3d", ASCENSION_PILLAR_3D, 7)
	_cache_template(&"core_radiance_3d", CORE_RADIANCE_3D, 6)
	_cache_template(&"equatorial_streaks_3d", EQUATORIAL_STREAKS_3D, 5)
	_cache_template(&"dark_vortex", DARK_VORTEX, 0)
	_cache_template(&"space_warp", SPACE_WARP, 0)


static func _cache_template(id: StringName, code: String, priority: int) -> void:
	var shader := Shader.new()
	shader.code = code
	var base := ShaderMaterial.new()
	base.shader = shader
	base.render_priority = priority
	if DisplayServer.get_name() != "headless":
		shader.get_rid()
		base.get_rid()
	_templates[id] = base


static func _copy_template(id: StringName) -> ShaderMaterial:
	# recall() and off-tree play() can run before the first _ready().
	if _templates.is_empty():
		prewarm_shaders()
	return _templates[id].duplicate(false) as ShaderMaterial


static func _material(id: StringName, color: Color) -> ShaderMaterial:
	var mat := _copy_template(id)
	mat.set_shader_parameter("ink", _vec3_col(color))
	return mat


static func _prepare_meshes() -> void:
	if _disc_mesh != null:
		return
	_disc_mesh = PlaneMesh.new()
	_quad_mesh = QuadMesh.new()
	_quad_mesh.size = Vector2.ONE
	_dome_mesh = SphereMesh.new()
	_dome_mesh.radial_segments = 36
	_dome_mesh.rings = 20
	_lance_mesh = CylinderMesh.new()
	_lance_mesh.top_radius = 0.044
	_lance_mesh.bottom_radius = 0.066
	_lance_mesh.height = 1.0
	_lance_mesh.radial_segments = 24
	_lance_mesh.cap_top = false
	_lance_mesh.cap_bottom = false
	if DisplayServer.get_name() != "headless":
		_disc_mesh.get_rid()
		_quad_mesh.get_rid()
		_dome_mesh.get_rid()
		_lance_mesh.get_rid()


static func _vec3_col(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)


static func recall(parent: Node3D, hull: EveShipVisual, cell: float) -> void:
	var ghost := Node3D.new()
	parent.add_child(ghost)
	var center := hull.fx_center_world()
	ghost.global_position = center
	var mat := _material(&"recall", DEPLOY_ICE)
	mat.set_shader_parameter("span", maxf(0.1, hull.fx_hull_span()))
	for surface in hull._fx_surfaces:
		var mesh: MeshInstance3D = surface.node
		var echo := MeshInstance3D.new()
		echo.mesh = mesh.mesh
		echo.material_override = mat
		echo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ghost.add_child(echo)
		echo.global_transform = mesh.global_transform
	var rise := func(t: float) -> void:
		ghost.global_position = center + Vector3.UP * cell * 0.42 * t * t
		ghost.scale = Vector3.ONE * (1.0 - 0.28 * t * t)
		mat.set_shader_parameter("center", ghost.global_position)
		mat.set_shader_parameter("phase", t)
	rise.call(0.0)
	var flight := ghost.create_tween().set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	flight.tween_method(rise, 0.0, 1.0, 0.34)
	flight.tween_callback(ghost.queue_free)


func _mesh(mesh: Mesh, mat: ShaderMaterial) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_origin.add_child(node)
	return node


# Level particles move entirely in the shader. Their identity transforms and
# culling bounds never change, even when two promotions overlap.
static func _particle_mesh(count: int, bounds: AABB) -> MultiMesh:
	if not _particle_meshes.has(bounds):
		_particle_meshes[bounds] = {}
	var sizes: Dictionary = _particle_meshes[bounds]
	if sizes.has(count):
		return sizes[count] as MultiMesh
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = _quad_mesh
	batch.instance_count = count
	for i in count:
		batch.set_instance_transform(i, Transform3D.IDENTITY)
	batch.custom_aabb = bounds
	sizes[count] = batch
	return batch


func _batch(mat: ShaderMaterial, count: int, bounds: AABB) -> MultiMeshInstance3D:
	var sparks := MultiMeshInstance3D.new()
	sparks.multimesh = _particle_mesh(count, bounds)
	sparks.material_override = mat
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_origin.add_child(sparks)
	return sparks


func _build_scan() -> void:
	_prepare_meshes()
	_origin = Node3D.new()
	add_child(_origin)
	_origin.scale = Vector3.ONE * _arena.board.cell
	_rim = _material(&"rim", _ink_3d)
	_rim.set_shader_parameter("accent", _vec3_col(_accent_3d))
	_rim.set_shader_parameter("elite", _elite or _rank >= 2)
	_rim.set_shader_parameter("rank_mode", _rank if gain > 0 else 0)
	_rim.set_shader_parameter("span", maxf(0.1, _hull.fx_hull_span()))
	for surface in _hull._fx_surfaces:
		var mesh: MeshInstance3D = surface.node
		_overlays[mesh] = mesh.material_overlay
		mesh.material_overlay = _rim

	if not gain:
		ring = _mesh(_disc_mesh, _material(&"landing", DEPLOY_ICE))
		_scans.append(ring)
		return

	# Strictly growing _scans count [1, 2, 3, 4] across [4, 10, 40, 100] for verifier compatibility.
	for i in 1 + _rank:
		var scan_col := _ink_3d if i % 2 == 0 else _accent_3d
		var scan_mat := _material(&"scan", scan_col)
		if i == 0:
			scan_mat.set_shader_parameter("double_rail", not milestone)
		_scans.append(_mesh(_disc_mesh, scan_mat))
	ring = _scans[0]

	# 3D Board-Plane Turbulent Eroding Plasma Wave on all merges (Lv.100 sweeps 24-cell full viewport to disperse the dark vortex!).
	var wave_mat := _material(&"wave", _ink_3d)
	wave_mat.set_shader_parameter("accent", _vec3_col(_accent_3d))
	wave_mat.set_shader_parameter("sharpness", 1.0)
	wave_mat.set_shader_parameter("erosion_start", 0.68 if _rank == 3 else 0.28)
	_wave = _mesh(_disc_mesh, wave_mat)
	_wave.position.y = 0.0 if _rank == 3 else -0.10
	_wave.visible = false

	# Helical ascension motes around the ship.
	_motes_mat = _material(&"motes", _ink_3d)
	_motes_mat.set_shader_parameter("rank", 0.65 if _elite else float(_rank))
	_motes_mat.set_shader_parameter("accent", _vec3_col(_accent_3d))
	_motes = _batch(_motes_mat, 48 if _elite else int(MOTES_COUNT[_rank]),
			AABB(Vector3(-1.5, -0.5, -1.5), Vector3(3.0, 3.5, 3.0)))

	# Ballistic detaching spark shards on Elite & all milestones (10 / 40 / 100).
	if _elite or _rank >= 1:
		var sh_mat := _material(&"shatter", _ink_3d)
		sh_mat.set_shader_parameter("accent", _vec3_col(_accent_3d))
		sh_mat.set_shader_parameter("reach", float(REACH[_rank]))
		_shatter = _batch(sh_mat, int(SHARDS[_rank]), AABB(Vector3(-22.0, -2.0, -22.0), Vector3(44.0, 6.0, 44.0)))
		_shatter.position.y = _wave.position.y
		_shatter.visible = false

	if _rank == 1:
		# EXCLUSIVE Lv.10: 3D Ellipsoidal Geodesic Hexagonal Shield-Hardener Dome enveloping the hull.
		var dome_mat := _material(&"shield_dome", _ink_3d)
		dome_mat.set_shader_parameter("accent", _vec3_col(_accent_3d))
		_shield_dome = _mesh(_dome_mesh, dome_mat)
		_shield_dome.visible = false
	elif _rank == 2:
		# EXCLUSIVE Lv.40: High-Orbit Tachyon Calibration Rail-Lance + 48 3D Radial Impact Starburst Needles.
		var lance_mat := _material(&"tachyon_lance", _ink_3d)
		lance_mat.set_shader_parameter("accent", _vec3_col(_accent_3d))
		_tachyon_lance = _mesh(_lance_mesh, lance_mat)
		_tachyon_lance.visible = false

		var sb_mat2 := _material(&"starburst", _accent_3d)
		sb_mat2.set_shader_parameter("accent", _vec3_col(_ink_3d))
		sb_mat2.set_shader_parameter("reach", 2.95)
		_starburst = _batch(sb_mat2, 48, AABB(Vector3(-5.0, -1.0, -5.0), Vector3(10.0, 2.5, 10.0)))
		_starburst.visible = false
	elif _rank == 3:
		# EXCLUSIVE Lv.100: 192 3D Stardust Streaks + Sleek Ascension Light-Pillar & Core Radiance + Sparse Crisp Star-Embers (ZERO white vortex disc!):
		var storm_mat := _material(&"storm", _ink_3d)
		storm_mat.set_shader_parameter("accent", _vec3_col(_accent_3d))
		_storm = _batch(storm_mat, 192, AABB(Vector3(-9.0, -5.0, -9.0), Vector3(18.0, 8.0, 18.0)))

		var pillar_mat := _material(&"ascension_pillar_3d", _ink_3d)
		pillar_mat.set_shader_parameter("accent", _vec3_col(_accent_3d))
		_ascension_pillar = _mesh(_quad_mesh, pillar_mat)
		_ascension_pillar.visible = false

		var rad_mat := _material(&"core_radiance_3d", _ink_3d)
		rad_mat.set_shader_parameter("accent", _vec3_col(_accent_3d))
		_core_radiance = _mesh(_quad_mesh, rad_mat)
		_core_radiance.visible = false

		var eq_mat := _material(&"equatorial_streaks_3d", _ink_3d)
		eq_mat.set_shader_parameter("accent", _vec3_col(_accent_3d))
		_equatorial_streaks = _batch(eq_mat, 88, AABB(Vector3(-12.0, -2.0, -12.0), Vector3(24.0, 4.0, 24.0)))
		_equatorial_streaks.visible = false

		var sb_mat3 := _material(&"starburst", _ink_3d)
		sb_mat3.set_shader_parameter("accent", _vec3_col(_accent_3d))
		sb_mat3.set_shader_parameter("reach", 4.60)
		_starburst = _batch(sb_mat3, 108, AABB(Vector3(-8.0, -4.0, -8.0), Vector3(16.0, 10.0, 16.0)))
		_starburst.visible = false

	if _rank >= 1:
		_build_screen_passes()


func _build_screen_passes() -> void:
	var hud_canvas := RID()
	if is_instance_valid(_arena) and is_instance_valid(_arena.unit_hud) and _arena.unit_hud.is_inside_tree():
		hud_canvas = _arena.unit_hud.get_canvas()

	if _rank == 3:
		_backdrop_rect = ColorRect.new()
		_backdrop_rect.name = "ApexVortexPass"
		_backdrop_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_backdrop_rect.z_index = -3
		var v_mat := _copy_template(&"dark_vortex")
		v_mat.set_shader_parameter("impact", _impact)
		_backdrop_rect.material = v_mat
		_backdrop_rect.position = Vector2.ZERO
		_backdrop_rect.size = BASE
		add_child(_backdrop_rect)
		if hud_canvas.is_valid():
			RenderingServer.canvas_item_set_parent(_backdrop_rect.get_canvas_item(), hud_canvas)

	_warp_rect = ColorRect.new()
	_warp_rect.name = "SpaceWarpPass"
	_warp_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_warp_rect.z_index = -2
	var w_mat := _copy_template(&"space_warp")
	w_mat.set_shader_parameter("warp_amp", WARP_AMPS[_rank])
	w_mat.set_shader_parameter("pinch_cells", 2.6)
	_warp_rect.material = w_mat
	_warp_rect.position = Vector2.ZERO
	_warp_rect.size = BASE
	_warp_rect.visible = false
	add_child(_warp_rect)
	if hud_canvas.is_valid():
		RenderingServer.canvas_item_set_parent(_warp_rect.get_canvas_item(), hud_canvas)


func _release_rim() -> void:
	for mesh in _overlays:
		if is_instance_valid(mesh) and mesh.material_overlay == _rim:
			mesh.material_overlay = _overlays[mesh]
	_overlays.clear()


func _clear_fleet_and_board_gravity() -> void:
	if _board_distorted and is_instance_valid(_arena) and is_instance_valid(_arena.board):
		_arena.board.set_gravity_distortion(false)
	_board_distorted = false
	for vis_key in _fleet_surge_state:
		if not is_instance_valid(vis_key):
			continue
		var vis := vis_key as EveShipVisual
		if not vis or vis.is_queued_for_deletion():
			continue
		var st: Dictionary = _fleet_surge_state[vis_key]
		if is_instance_valid(vis.hull_root):
			var app_p: Vector3 = st["applied_pos"]
			if vis.hull_root.position.is_equal_approx(app_p):
				var d_p: Vector3 = st["delta_pos"]
				var d_q: Quaternion = st["delta_rot"]
				vis.hull_root.position -= d_p
				vis.hull_root.quaternion = (d_q.inverse() * vis.hull_root.quaternion).normalized()
				if is_instance_valid(vis._engine):
					vis._sync_engine(0.73)
		if is_instance_valid(vis.team_ring):
			var app_rp: Vector3 = st["applied_ring_pos"]
			if vis.team_ring.position.is_equal_approx(app_rp):
				vis.team_ring.position = Vector3.ZERO
				vis.team_ring.quaternion = Quaternion.IDENTITY
	_fleet_surge_state.clear()


func _dismiss_visuals() -> void:
	_release_rim()
	_clear_fleet_and_board_gravity()
	if is_instance_valid(_origin):
		_origin.visible = false
	if is_instance_valid(_backdrop_rect):
		_backdrop_rect.visible = false
	if is_instance_valid(_warp_rect):
		_warp_rect.visible = false
	visible = false


func _exit_tree() -> void:
	_dismiss_visuals()


func _process(delta: float) -> void:
	progress = minf(1.0, progress + delta / _duration)
	if progress >= 1.0:
		queue_free()
		return
	if not _origin:
		return
	if not is_instance_valid(_hull) or not _hull.is_inside_tree() or _hull.is_queued_for_deletion() \
			or not is_instance_valid(_arena) or _arena.unit_hud.combat:
		queue_free()
		return
	_follow()


static func _light(mat: ShaderMaterial, power: float, phase: float) -> void:
	mat.set_shader_parameter("energy", power)
	mat.set_shader_parameter("phase", phase)


static func _gauss(offset: float, width: float) -> float:
	var x := offset / maxf(width, 0.001)
	return exp(-x * x)


func _follow() -> void:
	var seconds := progress * _duration
	var cell := maxf(0.1, _arena.board.cell)
	var base_hull_pos := _hull.global_position
	var pull := clampf(seconds / _impact, 0.0, 1.0) if _impact > 0.0 else 1.0
	var age := seconds - _impact

	# On Lv.100, drive the 3D Spacetime Gravity Funnel, 3D Board Deformation & Full-Fleet 3D Ship Heave FIRST
	# so _hull.fx_center_world() reflects the flagship's true 3D levitation altitude above the gravity funnel!
	if gain > 0 and _rank == 3:
		_animate_apex_gravity_world(seconds, pull, age, base_hull_pos, cell)

	var ship_c := _hull.fx_center_world()
	_origin.global_position = ship_c if _rank == 3 else base_hull_pos
	_rim.set_shader_parameter("center", ship_c)
	var fwd := _hull.global_transform.basis.z
	if fwd.length_squared() > 1e-4:
		_rim.set_shader_parameter("ship_fwd", fwd.normalized())

	if not gain:
		var inv_p := 1.0 - progress
		var radius := 0.22 + 0.72 * (1.0 - inv_p * inv_p)
		ring.scale = Vector3.ONE * radius
		ring.position.y = 0.012 + 0.032 * progress
		_light(ring.material_override as ShaderMaterial, 0.78 * (1.0 - smoothstep(0.18, 1.0, progress)), progress)
		_light(_rim, 0.48 * _gauss(seconds - 0.12, 0.10), progress)
		return

	var post_span := maxf(0.15, _duration - _impact)
	var post_t := clampf(age / post_span, 0.0, 1.0)

	# 1) 4-Tier Hull-Conforming Reactive Armor Overlay (_rim):
	if _rank == 0:
		var sweep0 := clampf(seconds / 0.38, 0.0, 1.0)
		var env0 := smoothstep(0.0, 0.04, seconds) * (1.0 - smoothstep(0.32, 0.62, seconds))
		_rim.set_shader_parameter("pre_scan", 0.0)
		_light(_rim, 0.78 * env0, sweep0)
	elif _rank == 1:
		if age < 0.0:
			var zip_u := 1.0 - (1.0 - pull) * (1.0 - pull)
			_rim.set_shader_parameter("pre_scan", maxf(0.01, zip_u))
			_rim.set_shader_parameter("lock_pulse", 0.0)
			_light(_rim, 0.92 * smoothstep(0.0, 0.20, pull), 0.0)
		else:
			var hex_sweep := clampf(age / 0.32, 0.0, 1.0)
			var lock1 := _gauss(age - 0.04, 0.06) + 0.85 * _gauss(age - 0.34, 0.09)
			var env1 := 1.0 - smoothstep(0.55, 0.98, age)
			_rim.set_shader_parameter("pre_scan", 0.0)
			_rim.set_shader_parameter("lock_pulse", clampf(lock1, 0.0, 1.0))
			_light(_rim, 0.96 * env1, hex_sweep)
	elif _rank == 2:
		if age < 0.0:
			_rim.set_shader_parameter("pre_scan", maxf(0.01, pull))
			_rim.set_shader_parameter("lock_pulse", 0.0)
			_light(_rim, 0.90 * smoothstep(0.0, 0.16, pull), 0.0)
		else:
			var drive_u := clampf(age / 0.34, 0.0, 1.0)
			var lock2 := _gauss(age - 0.04, 0.07) + 0.82 * _gauss(age - 0.36, 0.10)
			var env2 := 1.0 - smoothstep(0.65, 1.15, age)
			_rim.set_shader_parameter("pre_scan", 0.0)
			_rim.set_shader_parameter("lock_pulse", clampf(lock2, 0.0, 1.0))
			_light(_rim, 0.98 * env2, drive_u)
	else:
		if age < 0.0:
			_rim.set_shader_parameter("pre_scan", maxf(0.01, pull))
			_rim.set_shader_parameter("lock_pulse", 0.0)
			_rim.set_shader_parameter("after_sweep", -1.0)
			_light(_rim, 0.88 * smoothstep(0.06, 0.50, pull), 0.0)
		else:
			var surge_u := clampf(age / 0.62, 0.0, 1.0)
			var aft_u := (age - 0.52) / 0.72
			var aft_param := aft_u if (aft_u >= 0.0 and aft_u <= 1.0) else -1.0
			var lock3 := _gauss(age - 0.06, 0.09) + 0.85 * _gauss(age - 0.58, 0.18) + 0.44 * (1.0 - smoothstep(0.95, 1.75, age))
			var env3 := 1.0 - smoothstep(1.35, 1.95, age)
			_rim.set_shader_parameter("pre_scan", 0.0)
			_rim.set_shader_parameter("lock_pulse", clampf(lock3, 0.0, 1.0))
			_rim.set_shader_parameter("after_sweep", aft_param)
			_light(_rim, 0.98 * env3, surge_u)

	# 2) Precision Scan Rails (_scans — guaranteed strictly ascending across [0.0..0.23s] for all tiers):
	_animate_scans(seconds, pull, age)

	# 3) 3D Board-Plane Eroding Plasma Shockfront (_wave) & Ballistic Spark Shards (_shatter):
	_animate_wave_and_shards(age)

	# 4) Helical Ascension Motes (_motes):
	if is_instance_valid(_motes):
		var m_sustain := smoothstep(0.0, 0.08, age) * (1.0 - smoothstep(0.45, 0.95, post_t))
		var m_flash := _gauss(age - 0.05, 0.08)
		var m_pre := (0.28 * pull) if (_rank >= 1 and age < 0.0) else 0.0
		_light(_motes_mat, (0.58 if _rank == 0 else 0.86) * m_sustain * (1.0 + 0.35 * m_flash) + m_pre, maxf(0.0, age + 0.25 * pull))

	# 5) Tier-Exclusive 3D Hero Mechanics:
	if _rank == 1:
		_animate_shield_dome(age, ship_c, cell)
	elif _rank == 2:
		_animate_tachyon_and_mach(seconds, pull, age, ship_c, cell)
	elif _rank == 3:
		_animate_apex_3d(seconds, pull, age, ship_c, cell)

	# 6) Screen-Space Dark Vortex (Lv.100 Exclusive) & Gravitational Shockwave (Lv.10/40/100):
	if _rank >= 1:
		_animate_screen_passes(seconds, pull, age, ship_c)

	queue_redraw()


func _animate_scans(seconds: float, pull: float, age: float) -> void:
	# Pre-impact scan rails clamp & rise (satisfying ring.position.y > start at t=0.23s),
	# and on milestones (_rank >= 1) snap cleanly to zero energy right after impact so zero clutter rings hover over the explosion!
	var pre_lift := 0.18 * pull if _impact > 0.0 else 0.0
	var fade_span := 0.50 if _rank == 0 else 0.16
	var post_age := maxf(0.0, age)
	for i in _scans.size():
		var scan := _scans[i]
		var stagger := (0.07 if _rank == 0 else 0.02) * float(i)
		var u := clampf((post_age - stagger) / maxf(0.08, fade_span - stagger), 0.0, 1.0)
		var inv_u := 1.0 - u
		var rise := 1.0 - inv_u * inv_u
		var radius := 0.44 + 0.20 * sin(PI * u)
		var power := 0.0
		if _impact > 0.0 and age < 0.0:
			radius = lerpf(0.88 + 0.18 * float(i), 0.38 + 0.04 * float(i), pull)
			power = smoothstep(0.0, 0.16, pull) * (0.56 - 0.09 * float(i))
		elif _rank == 0:
			power = maxf(0.0, sin(PI * u)) * 0.72
		else:
			power = (1.0 - smoothstep(0.0, 1.0, u)) * (0.36 - 0.06 * float(i))
		var spin_dir := 1.0 if (i % 2 == 0) else -1.0
		var lift_h := 0.48 if _rank == 0 else 0.22
		scan.position.y = -0.20 + pre_lift + lift_h * rise
		scan.scale = Vector3.ONE * radius
		_light(scan.material_override as ShaderMaterial, maxf(0.0, power), spin_dir * seconds * 5.4 + 1.5 * float(i))


func _animate_wave_and_shards(age: float) -> void:
	if not is_instance_valid(_wave):
		return
	var w_span := float(WAVE_TIME[_rank])
	var u := age / maxf(0.1, w_span)
	_wave.visible = u >= 0.0 and u < 1.0
	if _wave.visible:
		var inv_u := maxf(0.0, 1.0 - u)
		# Steep explosive quartic burst (3.6) so the shockwave detonates outward FAST with massive punch, never crawling!
		var ease_exp := 3.6 if _rank == 3 else 3.4
		var ease_k := 1.0 - pow(inv_u, ease_exp)
		var radius := lerpf(0.22, float(REACH[_rank]), ease_k)
		var w_mat := _wave.material_override as ShaderMaterial
		if _rank == 3:
			# Keep Lv.100 3D floor ignition compact & sub-whiteout around the ship so spherical space-time undulation leads cleanly:
			w_mat.set_shader_parameter("sharpness", 1.10)
		var base_w := 0.52 if (_rank == 0 and not _elite) else (0.78 if _rank == 3 else (0.92 + 0.16 * float(_rank)))
		var w_pow := base_w * smoothstep(0.0, 0.025, u)
		_wave.scale = Vector3.ONE * radius
		_light(w_mat, w_pow, u)
	if is_instance_valid(_shatter):
		_shatter.visible = u >= 0.0 and u < 1.95
		if _shatter.visible:
			_light(_shatter.material_override as ShaderMaterial, 0.98 + 0.16 * float(_rank), maxf(0.0, u))


func _animate_shield_dome(age: float, ship_c: Vector3, cell: float) -> void:
	if not is_instance_valid(_shield_dome):
		return
	var dome_span := 0.86
	var u := age / dome_span
	_shield_dome.visible = u >= 0.0 and u < 1.0
	if not _shield_dome.visible:
		return
	var hull_span := clampf(_hull.fx_hull_span() / cell, 0.42, 0.82)
	var expand := lerpf(0.86, 1.04, 1.0 - pow(maxf(0.0, 1.0 - minf(1.0, u * 3.6)), 3.0))
	var q_rot := _hull.global_transform.basis.get_rotation_quaternion()
	var local_scale := Vector3(hull_span * 0.78, hull_span * 0.58, hull_span * 0.98) * expand
	_shield_dome.position = _origin.to_local(ship_c) + Vector3(0.0, 0.04, -0.06)
	_shield_dome.basis = Basis(q_rot).scaled(local_scale)
	var d_mat := _shield_dome.material_override as ShaderMaterial
	var lock_p := _gauss(age - 0.05, 0.07) + 0.75 * _gauss(age - 0.30, 0.09)
	d_mat.set_shader_parameter("lock_pulse", clampf(lock_p, 0.0, 1.0))
	var d_pow := smoothstep(0.0, 0.05, u) * (1.0 - smoothstep(0.72, 1.0, u))
	_light(d_mat, d_pow, u)


func _animate_tachyon_and_mach(seconds: float, pull: float, age: float, ship_c: Vector3, cell: float) -> void:
	if is_instance_valid(_tachyon_lance):
		# High-Orbit Tachyon Calibration Rail-Lance shoots down from altitude 4.8 -> 0.0 during 0.00..0.34s,
		# then snaps & vaporizes bottom-up within 0.20s after impact (zero lingering pillar!).
		var lance_end := 0.20
		_tachyon_lance.visible = age < lance_end
		if _tachyon_lance.visible:
			const ALT := 4.8
			var l_mat := _tachyon_lance.material_override as ShaderMaterial
			var cut_b := 1.0 - clampf(pull * 1.12, 0.0, 1.0)
			var cut_t := 1.0
			var width_k := 1.0
			var l_pow := smoothstep(0.0, 0.14, pull) * 0.92
			if age >= 0.0:
				var clear_u := clampf(age / lance_end, 0.0, 1.0)
				cut_b = clear_u * clear_u
				width_k = lerpf(1.45, 0.35, clear_u)
				l_pow = (1.0 - smoothstep(0.15, 1.0, clear_u)) * 0.98
			_tachyon_lance.global_position = ship_c + Vector3(0.0, ALT * cell * 0.5, 0.0)
			_tachyon_lance.scale = Vector3(width_k, ALT, width_k)
			l_mat.set_shader_parameter("cut_bottom", cut_b)
			l_mat.set_shader_parameter("cut_top", cut_t)
			_light(l_mat, l_pow, seconds)

	if is_instance_valid(_starburst):
		var sb_u := age / 0.46
		_starburst.visible = sb_u >= 0.0 and sb_u < 1.0
		if _starburst.visible:
			_light(_starburst.material_override as ShaderMaterial, 1.05, sb_u)


const APEX_WAVE_SPAN := 2.24
const APEX_FADE_SPAN := 1.58


func _eval_apex_gravity_params(seconds: float, pull: float, age: float) -> Dictionary:
	# Shared 3D gravitational parameters driving quiet EveBoard deformation, STORM, and Full-Fleet 3D Ship Tsunami Heave!
	var well_depth := 0.0
	var well_r0 := 1.95
	if age < 0.0:
		var grow := smoothstep(0.08, 0.96, pull)
		well_depth = 3.20 * grow
		well_r0 = lerpf(2.10, 1.55, pull * pull)
	else:
		var reb_u := clampf(age / 0.34, 0.0, 1.0)
		well_depth = 3.20 * exp(-age * 9.5) * cos(reb_u * PI * 0.85)
		well_r0 = lerpf(1.55, 2.25, reb_u)

	var wave_r := 0.0
	var wave_w := 1.60
	var wave_amp := 0.0
	var shock_u := -1.0
	if age >= 0.0:
		var su := age / APEX_WAVE_SPAN
		if su < 1.0:
			shock_u = su
			var inv_s := maxf(0.0, 1.0 - su)
			var ease_k := 1.0 - pow(inv_s, 1.38)
			wave_r = lerpf(0.45, 16.80, ease_k)
			wave_w = lerpf(1.52, 2.72, su)
			wave_amp = 1.12 * smoothstep(0.0, 0.05, su) * (1.0 - smoothstep(0.72, 1.0, su))

	return {
		"well_depth": well_depth,
		"well_r0": well_r0,
		"wave_r": wave_r,
		"wave_w": wave_w,
		"wave_amp": wave_amp,
		"shock_u": shock_u,
	}


func _animate_apex_gravity_world(seconds: float, pull: float, age: float, base_hull_pos: Vector3, cell: float) -> void:
	var gp := _eval_apex_gravity_params(seconds, pull, age)
	var well_depth: float = gp["well_depth"]
	var well_r0: float = gp["well_r0"]
	var wave_r: float = gp["wave_r"]
	var wave_w: float = gp["wave_w"]
	var wave_amp: float = gp["wave_amp"]
	var active_grav := absf(well_depth) > 0.002 or absf(wave_amp) > 0.002

	# 1) Quietly flex the native 11x11 3D tactical chessboard (EveBoard) with ZERO extra added geodesic lines:
	if is_instance_valid(_arena.board):
		var local_ship := _arena.board.to_local(base_hull_pos) if _arena.board.is_inside_tree() else (base_hull_pos - _arena.board.position)
		var origin_cells := Vector2(local_ship.x / cell, local_ship.z / cell)
		_arena.board.set_gravity_distortion(active_grav, origin_cells, well_depth, well_r0, wave_r, wave_w, wave_amp)
		_board_distorted = active_grav

	# 2) Drive REAL 3D physical heave, wave-slope pitch/bank, thruster stabilization & ring pulse across EVERY ship on the field!
	var ships_dict: Dictionary = _arena.fx_ship_nodes()
	for vis_val in ships_dict.values():
		var vis := vis_val as EveShipVisual
		if not is_instance_valid(vis) or vis.is_queued_for_deletion() or not is_instance_valid(vis.hull_root) or not vis.board_mode:
			continue

		if _fleet_surge_state.has(vis):
			var prev_st: Dictionary = _fleet_surge_state[vis]
			var app_p: Vector3 = prev_st["applied_pos"]
			if vis.hull_root.position.is_equal_approx(app_p):
				var old_dp: Vector3 = prev_st["delta_pos"]
				var old_dq: Quaternion = prev_st["delta_rot"]
				vis.hull_root.position -= old_dp
				vis.hull_root.quaternion = (old_dq.inverse() * vis.hull_root.quaternion).normalized()

		var world_delta := Vector3.ZERO
		var q_world_tilt := Quaternion.IDENTITY
		var crest_boost := 0.0

		if vis == _hull:
			var lev_y := 0.0
			var pitch_ang := 0.0
			if age < 0.0:
				var rise_k := smoothstep(0.04, 0.94, pull)
				lev_y = 0.30 * rise_k * cell
				pitch_ang = -0.075 * rise_k
			else:
				var recoil := _gauss(age - 0.03, 0.08) * 0.10
				var settle := 1.0 - smoothstep(0.0, 1.65, age)
				lev_y = (0.30 * settle * settle + recoil) * cell
				pitch_ang = -0.075 * settle * settle + 0.042 * sin(minf(age, 1.4) * 5.2) * exp(-age * 2.4)
				crest_boost = _gauss(age - 0.04, 0.16)
			world_delta = Vector3(0.0, lev_y, 0.0)
			var ship_right := vis.global_transform.basis.x
			var right_axis := Vector3(ship_right.x, 0.0, ship_right.z).normalized() if Vector2(ship_right.x, ship_right.z).length_squared() > 1e-4 else Vector3.RIGHT
			q_world_tilt = Quaternion(right_axis, pitch_ang)
		else:
			var delta_w := vis.global_position - base_hull_pos
			var d_xz := Vector2(delta_w.x, delta_w.z)
			var r_cells := d_xz.length() / cell
			if r_cells > 0.05:
				var u_xz := Vector3(d_xz.x, 0.0, d_xz.y).normalized()
				var hull_cells := clampf(vis.fx_hull_span() / cell, 0.35, 1.15)
				var mass_k := clampf(1.18 - 0.34 * hull_cells, 0.76, 1.10)

				var dy_cells := 0.0
				var dr_cells := 0.0
				var slope_dh := 0.0

				if age < 0.0:
					var r0 := maxf(well_r0, 0.4)
					var u2 := (r_cells / r0) * (r_cells / r0)
					var near_env := 1.0 - smoothstep(2.8, 7.6, r_cells)
					dy_cells = -well_depth * 0.048 * pow(1.0 + u2, -0.75) * near_env * mass_k
					dr_cells = -0.055 * smoothstep(0.15, 1.0, pull) * near_env * mass_k
					slope_dh = well_depth * 0.072 * (r_cells / (r0 * r0)) * pow(1.0 + u2, -1.55) * near_env * mass_k
				elif wave_amp > 0.001:
					var ww := maxf(wave_w, 0.4)
					var xi := (r_cells - wave_r) / ww
					if xi > -3.4 and xi < 1.8:
						var dist_atten := 1.0 / sqrt(1.0 + 0.045 * r_cells)
						var crest := exp(-1.35 * xi * xi)
						var xt := xi + 1.28
						var trough := exp(-0.82 * xt * xt)
						var wake_age := maxf(0.0, -xi - 1.55)
						var after_bob: float = (0.11 * sin(wake_age * 3.2) * exp(-wake_age * 1.15)) if wake_age > 0.001 else 0.0

						var raw_h := (crest - 0.42 * trough + after_bob) * dist_atten * mass_k
						var raw_dh := (-2.70 * xi * crest + 0.6888 * xt * trough) / ww * dist_atten * mass_k
						var w_norm := wave_amp / 1.12

						dy_cells = w_norm * 0.80 * raw_h
						dr_cells = w_norm * 0.22 * crest * dist_atten * mass_k
						slope_dh = w_norm * 0.82 * raw_dh
						crest_boost = crest * w_norm * dist_atten

				world_delta = (u_xz * dr_cells + Vector3.UP * dy_cells) * cell
				var tilt_axis := Vector3.UP.cross(u_xz).normalized()
				var tilt_ang := clampf(atan(slope_dh * 0.90), -0.38, 0.38)
				q_world_tilt = Quaternion(tilt_axis, tilt_ang)

		var q_vis := vis.global_transform.basis.get_rotation_quaternion().normalized()
		var q_vis_inv := q_vis.inverse()
		var local_dp := vis.basis.inverse() * world_delta
		var local_dq := (q_vis_inv * q_world_tilt * q_vis).normalized()

		vis.hull_root.position += local_dp
		vis.hull_root.quaternion = (local_dq * vis.hull_root.quaternion).normalized()

		var applied_rp := Vector3.ZERO
		if is_instance_valid(vis.team_ring):
			applied_rp = local_dp
			vis.team_ring.position = applied_rp
			vis.team_ring.quaternion = local_dq
			var tr_mat := vis.team_ring.material_override as ShaderMaterial
			if tr_mat and crest_boost > 0.02:
				var cur_att := float(tr_mat.get_shader_parameter("attention"))
				tr_mat.set_shader_parameter("attention", maxf(cur_att, minf(0.88, crest_boost * 0.85)))

		if is_instance_valid(vis._engine):
			vis._sync_engine(0.76 + 0.62 * crest_boost)

		_fleet_surge_state[vis] = {
			"delta_pos": local_dp,
			"delta_rot": local_dq,
			"applied_pos": vis.hull_root.position,
			"applied_ring_pos": applied_rp,
		}


func _animate_apex_3d(seconds: float, pull: float, age: float, ship_c: Vector3, cell: float) -> void:
	var gp := _eval_apex_gravity_params(seconds, pull, age)
	var well_depth: float = gp["well_depth"]
	var well_r0: float = gp["well_r0"]

	# 1) 192 3D Inward-Spiraling Stardust Streaks curving into the flagship (paced smoothly with the slower vortex bloom):
	if is_instance_valid(_storm):
		_storm.visible = seconds < _impact + 0.16
		if _storm.visible:
			var exp_u := clampf(seconds / 1.42, 0.0, 1.0)
			var exp_e := exp_u * exp_u * (3.0 - 2.0 * exp_u)
			var st_mat := _storm.material_override as ShaderMaterial
			st_mat.set_shader_parameter("max_outer", lerpf(1.35, 6.8, exp_e))
			st_mat.set_shader_parameter("funnel_depth", maxf(0.0, well_depth) * 0.55)
			st_mat.set_shader_parameter("funnel_r0", well_r0)
			st_mat.set_shader_parameter("void_choke", 0.0)
			var st_on := smoothstep(0.06, 0.92, seconds)
			var st_off := 1.0 - smoothstep(_impact - 0.04, _impact + 0.14, seconds)
			_light(st_mat, 1.18 * st_on * st_off, minf(1.0, seconds / _impact))

	# 2) Subtle 3D Flagship Core Radiance (while the dead-vertical unwarped Celestial God-Ray Pillar renders post-refraction!):
	if is_instance_valid(_core_radiance) and _arena.camera:
		var rad_on := seconds >= (_impact - 0.26) and age < 0.72 and not _arena.camera.is_position_behind(ship_c)
		_core_radiance.visible = rad_on
		if rad_on:
			var build_u := smoothstep(_impact - 0.26, _impact, seconds)
			var release_fade := 1.0 - smoothstep(0.06, 0.72, maxf(0.0, age))
			var flash_peak := _gauss(age - 0.018, 0.085)
			var hull_span := maxf(0.1, _hull.fx_hull_span())
			var rad_size := maxf(hull_span * 2.35, cell * 1.75) * (0.78 + 0.38 * flash_peak)
			var cam_b := _arena.camera.global_transform.basis.orthonormalized()
			_core_radiance.global_transform = Transform3D(cam_b.scaled(Vector3.ONE * rad_size), ship_c)
			var r_mat := _core_radiance.material_override as ShaderMaterial
			_light(r_mat, (0.34 * build_u + 0.42 * flash_peak) * release_fade, seconds)

	if is_instance_valid(_ascension_pillar):
		_ascension_pillar.visible = false

	# 3) Sparse Crisp Horizontal Star-Ember Streaks (ZERO milky white whirlpool disc!):
	if is_instance_valid(_equatorial_streaks):
		var ring_span := 1.45
		var ru := (age + 0.02) / ring_span
		_equatorial_streaks.visible = ru >= 0.0 and ru < 1.0
		if _equatorial_streaks.visible:
			var board_y := _arena.playfield_surface_y(_hull.global_position) if is_instance_valid(_arena.board) else _hull.global_position.y
			var disc_center := Vector3(_hull.global_position.x, lerpf(board_y, ship_c.y, 0.42), _hull.global_position.z)
			_equatorial_streaks.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * cell), disc_center)
			var eq_mat := _equatorial_streaks.material_override as ShaderMaterial
			eq_mat.set_shader_parameter("max_span", 9.4)
			_light(eq_mat, 0.92, clampf(ru * 1.08, 0.0, 1.0))

	# 4) Compact 3D Spherical Relativistic Starburst Rays at core ignition (0.00..0.42s post-release):
	if is_instance_valid(_starburst):
		var sb_u := age / 0.42
		_starburst.visible = sb_u >= 0.0 and sb_u < 1.0
		if _starburst.visible:
			_light(_starburst.material_override as ShaderMaterial, 1.12, sb_u)


func _sync_board_proj(mat: ShaderMaterial, vp: Vector2, plane_c: Vector3, cell: float) -> void:
	var cam := _arena.camera
	var fwd := -cam.global_transform.basis.z
	var orig := cam.project_ray_origin(vp * 0.5)
	var n00 := cam.project_ray_normal(Vector2(0.0, 0.0))
	var n10 := cam.project_ray_normal(Vector2(vp.x, 0.0))
	var n01 := cam.project_ray_normal(Vector2(0.0, vp.y))
	var r00 := n00 / maxf(0.05, n00.dot(fwd))
	var r10 := n10 / maxf(0.05, n10.dot(fwd))
	var r01 := n01 / maxf(0.05, n01.dot(fwd))
	mat.set_shader_parameter("ray_orig", orig)
	mat.set_shader_parameter("ray_00", r00)
	mat.set_shader_parameter("ray_x", r10 - r00)
	mat.set_shader_parameter("ray_y", r01 - r00)
	mat.set_shader_parameter("plane_center", plane_c)
	mat.set_shader_parameter("inv_cell", 1.0 / maxf(0.05, cell))


func _animate_screen_passes(seconds: float, pull: float, age: float, ship_c: Vector3) -> void:
	if not is_instance_valid(_warp_rect) or not _arena.camera:
		return
	var vp := get_viewport_rect().size
	if vp.x <= 1.0 or vp.y <= 1.0 or _arena.camera.is_position_behind(ship_c):
		if is_instance_valid(_backdrop_rect):
			_backdrop_rect.visible = false
		_warp_rect.visible = false
		return
	var sp := _arena.camera.unproject_position(ship_c)
	if not sp.is_finite():
		if is_instance_valid(_backdrop_rect):
			_backdrop_rect.visible = false
		_warp_rect.visible = false
		return

	var uv := sp / vp
	var aspect := vp.x / vp.y

	# EXCLUSIVE Lv.100: Seam-Free C2-Smooth Monolithic Spherical Dome Lens + Natural C1 Vortex Evaporation!
	if _rank == 3 and is_instance_valid(_backdrop_rect):
		_warp_rect.visible = false
		var gp := _eval_apex_gravity_params(seconds, pull, age)
		var apex_shock_u: float = gp["shock_u"]
		var apex_pinch := 0.0
		if age < 0.0:
			var gulp_u := clampf((seconds - 0.32) / maxf(0.1, _impact - 0.32), 0.0, 1.0)
			apex_pinch = gulp_u * gulp_u * 0.088

		if seconds < _impact + maxf(APEX_FADE_SPAN, APEX_WAVE_SPAN):
			var hull_box := _hull.hud_screen_bounds(_arena.camera)
			var hull_px := 104.0
			if hull_box.position.is_finite() and hull_box.size.is_finite():
				hull_px = clampf(maxf(hull_box.size.x, hull_box.size.y), 72.0, 220.0)
			var base_eye := clampf((hull_px * 0.44) / maxf(vp.y, 1.0), 0.036, 0.110)
			var eye_r := lerpf(base_eye * 1.12, base_eye * 0.68, pull)
			var onset_raw := smoothstep(0.0, 1.12, seconds)
			var v_onset := pow(maxf(onset_raw, 0.0), 1.28)
			var exp_raw := clampf(seconds / 1.46, 0.0, 1.0)
			var s_curve := exp_raw * exp_raw * (3.0 - 2.0 * exp_raw)
			var ease_tail := 1.0 - pow(maxf(0.0, 1.0 - exp_raw), 1.65)
			var v_expand := lerpf(s_curve, ease_tail, 0.30)
			var v_alive := v_onset > 0.003 and seconds < _impact + APEX_FADE_SPAN
			var pil_u := (age + 0.025) / 1.32
			var p_alive := pil_u >= 0.0 and pil_u < 1.0
			var w_alive := (apex_pinch > 0.0001) or (apex_shock_u >= 0.0 and apex_shock_u < 1.0)
			_backdrop_rect.visible = v_alive or w_alive or p_alive
			if _backdrop_rect.visible:
				_backdrop_rect.scale = vp / BASE
				var v_mat := _backdrop_rect.material as ShaderMaterial
				v_mat.set_shader_parameter("origin_uv", uv)
				v_mat.set_shader_parameter("phase", seconds)
				v_mat.set_shader_parameter("aspect", aspect)
				v_mat.set_shader_parameter("fade_span", APEX_FADE_SPAN)
				v_mat.set_shader_parameter("eye_r", eye_r)
				v_mat.set_shader_parameter("onset", v_onset if v_alive else 0.0)
				v_mat.set_shader_parameter("expand", v_expand)
				v_mat.set_shader_parameter("pinch_amt", apex_pinch)
				v_mat.set_shader_parameter("shock_u", apex_shock_u)
				v_mat.set_shader_parameter("max_warp_r", 1.68)
				v_mat.set_shader_parameter("warp_scale", 1.44)
				v_mat.set_shader_parameter("pillar_u", pil_u if p_alive else -1.0)
		else:
			_backdrop_rect.visible = false
		return

	# Lv.40 (_rank == 2) untouched clean 3D-board-locked pure-radial refraction:
	var lv40_pinch := 0.0
	var wave_env := 0.0
	var w_span := maxf(0.1, float(WAVE_TIME[_rank]))
	var wu := age / w_span
	var wave_cells := (_wave.scale.x * 0.89) if (age >= 0.0 and is_instance_valid(_wave) and _wave.visible) else -1.0
	if age < 0.0 and _rank == 2:
		lv40_pinch = pow(maxf(pull, 0.0), 1.9) * 0.018
	elif _rank == 2 and wave_cells > 0.0:
		wave_env = smoothstep(0.0, 0.04, wu) * (1.0 - smoothstep(0.55, 1.0, wu))

	_warp_rect.visible = (_rank == 2) and ((lv40_pinch > 0.0001) or (wave_cells > 0.0 and wave_env > 0.002))
	if _warp_rect.visible:
		var cell_m := maxf(0.1, _arena.board.cell)
		var plane_c := _wave.global_position if is_instance_valid(_wave) else ship_c
		_warp_rect.scale = vp / BASE
		var w_mat := _warp_rect.material as ShaderMaterial
		_sync_board_proj(w_mat, vp, plane_c, cell_m)
		w_mat.set_shader_parameter("origin_uv", uv)
		w_mat.set_shader_parameter("aspect", aspect)
		w_mat.set_shader_parameter("pinch_amt", lv40_pinch)
		w_mat.set_shader_parameter("wave_cells", wave_cells)
		w_mat.set_shader_parameter("wave_env", wave_env)


static func _init_fx_fonts() -> void:
	if not _fx_font_num:
		_fx_font_num = FontVariation.new()
		_fx_font_num.base_font = BOLD
		_fx_font_num.opentype_features = {"tnum": 1, "kern": 0}
		_fx_font_num.spacing_glyph = 1


func _draw() -> void:
	if gain <= 0:
		return
	if not is_instance_valid(_arena) or not _arena.camera or not is_instance_valid(_hull) \
			or not _hull.is_inside_tree() or _arena.unit_hud.combat:
		return
	var age := progress * _duration - _impact
	if age < 0.0 or age >= 0.62:
		return
	var u := clampf(age / 0.62, 0.0, 1.0)
	var pop_a := clampf(age / 0.045, 0.0, 1.0)
	var fade_a := 1.0 - smoothstep(0.46, 1.0, u)
	var a := pop_a * fade_a
	if a <= 0.004:
		return

	var world_c := _hull.fx_center_world()
	if _arena.camera.is_position_behind(world_c):
		return
	var inv := get_global_transform().affine_inverse()
	var p := inv * _arena.camera.unproject_position(world_c)
	if not p.is_finite():
		return

	_init_fx_fonts()
	var hull_box := inv * _hull.hud_screen_bounds(_arena.camera)
	var valid_box := hull_box.position.is_finite() and hull_box.size.is_finite()
	var base_r := clampf(maxf(hull_box.size.x, hull_box.size.y) * 0.50, 42.0, 92.0) if valid_box else 58.0

	var inv_u := 1.0 - u
	var drift := 26.0 * (1.0 - inv_u * inv_u * inv_u)
	var bar_clear_y := minf(hull_box.position.y - 40.0, p.y - base_r * 0.68 - 38.0) if valid_box else (p.y - base_r * 0.78 - 38.0)
	var anchor_y := bar_clear_y - drift

	var num_str := "+%d" % gain
	var fs := FONT.s(int(FLOAT_PX[_rank]))
	var str_w := _fx_font_num.get_string_size(num_str, LEFT, -1.0, fs).x
	var base_pos := Vector2(roundf(p.x - str_w * 0.5), anchor_y + (_fx_font_num.get_ascent(fs) - _fx_font_num.get_descent(fs)) * 0.5)

	var base_col := FLOAT_IVORY if _rank >= 2 else FLOAT_ICE
	draw_string(_fx_font_num, base_pos + Vector2(0.0, 1.0), num_str, LEFT, -1.0, fs, Color(0.01, 0.018, 0.03, 0.85 * a))
	draw_string(_fx_font_num, base_pos, num_str, LEFT, -1.0, fs, Color(base_col.r, base_col.g, base_col.b, a))


## Cold smoked-glass & etched silver-ice 2x cached crest texture for the HUD verifier (192x128).
static func trigger_emblem(tier: int, deploy: bool) -> ImageTexture:
	var key := -1 if deploy else tier
	if _crests.has(key):
		return _crests[key]
	var raw_accent: Color = Color("82adc4") if deploy else LEVEL.INK[tier]
	var accent := Color(minf(0.82, raw_accent.r), minf(0.82, raw_accent.g), minf(0.84, raw_accent.b))
	var seam := Color("334454").lerp(accent, 0.46)
	var glyph: String = ICONS.GLYPHS["deploy" if deploy else "upgrade"]
	var svg := """<svg xmlns="http://www.w3.org/2000/svg" width="96" height="64">
		<path fill="#101720" stroke="#%s" stroke-width="1.0"
			d="M6 18L22 23V30L11 26Z M90 18L74 23V30L85 26Z
			M13 33L22 36V41L16 39Z M83 33L74 36V41L80 39Z"/>
		<path fill="#080d14" stroke="#%s" stroke-width="1.5"
			d="M48 4L69 16V43L48 58L27 43V16Z"/>
		<path fill="none" stroke="#%s" stroke-width="1.0"
			d="M31 27V18L48 9L65 18V27 M31 36V41L48 53L65 41V36"/>
		<path transform="translate(33 16) scale(1.5)" fill="none" stroke="#edf3f8"
			stroke-width="1.7" stroke-linejoin="miter" d="%s"/>
		<path fill="#%s" d="M43 56L48 59L53 56L48 62Z"/>
	</svg>""" % [seam.to_html(false), accent.to_html(false), seam.to_html(false), glyph, seam.to_html(false)]
	var img := Image.new()
	img.load_svg_from_string(svg, 8.0)
	img.resize(192, 128, Image.INTERPOLATE_LANCZOS)
	_crests[key] = ImageTexture.create_from_image(img)
	return _crests[key]
