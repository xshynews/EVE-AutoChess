extends Control

## A single world for the officer, observation deck and orbital berth.
signal portraits_updated

enum HandPose { REST, PORTRAIT, COMMAND }

const KITS := preload("res://scripts/starchess/sc_commander_kits.gd")
const LAYER_DECK_SPACE := 1
const LAYER_PORTRAIT_BG := 2
const LAYER_FLAGSHIP := 1 << 2
const FIRST_OFFICER_LAYER := 8
const LAYER_PORTRAIT_LIGHTS := 1 << 19
const CHAR_ANCHOR := Vector3(-0.67, 0.0, 0.0)
const STAGE_FOV := 21.5
const STAGE_DISTANCE := 4.08
const JAMB_CANT := .248
const FLAGSHIP_ANCHOR := Vector3(-.08, 5.06, -36.5)
# World-space direction towards the sun, offset clear beyond the flagship bow.
const SUN_DIR := Vector3(.098, .148, -1.)
const SUN_COLOR := Color("ffe3bf")
# The wide right reveal redirects the narrow orbital sun onto the bridge.
# Local +Z points towards the source of a directional light.
const WINDOW_KEY := Vector3(.731, .375, -.571) # yaw 128°, pitch -22°
const DECK_BOUNCE := Vector3(-.262, -.530, .807) # yaw -18°, pitch +32°
const FLAGSHIP_IDS := {
	KITS.MERCHANT: &"rokh", KITS.MIMIC: &"typhoon",
	KITS.WARP: &"raven", KITS.TENDER: &"megathron", KITS.GATE: &"apocalypse",
	KITS.COMMAND: &"maelstrom", KITS.MOTHERHIVE: &"dominix", KITS.EMPRESS: &"abaddon",
}
# Orbit and head angles in degrees. Crown is the projected height above the
# eyes in metres at the eye plane, measured to the 256px cutout's alpha edge.
const RAIL_EYE_Y := 0.36
const RAIL_CROWN_Y := 0.075
const RAIL_DISTANCE := 1.52
const RAIL_PROFILES := {
	KITS.MERCHANT: {"orbit": Vector3(-18., 4., 1.), "offset": -.02, "crown": .115,
			"head": Vector3(3., 4., -1.), "gain": 1.02, "black": 8.},
	KITS.MIMIC: {"orbit": Vector3(21., -5., 3.), "offset": .022, "crown": .128,
			"head": Vector3(-3., -4., 2.), "gain": 1.1, "black": 7.},
	KITS.WARP: {"orbit": Vector3(-27., -3., 2.), "offset": -.034, "crown": .110,
			"head": Vector3(2., 4., -1.), "gain": .98, "black": 9.},
	KITS.TENDER: {"orbit": Vector3(23., 6., -6.), "offset": .026, "crown": .128,
			"head": Vector3(1., -4., 3.), "gain": 1.13, "black": 7.},
	KITS.GATE: {"orbit": Vector3(25., -7., 1.), "offset": .024, "crown": .112,
			"head": Vector3(-5., -2., -2.), "gain": 1.09, "black": 9.},
	KITS.COMMAND: {"orbit": Vector3(-15., 4., 5.), "offset": -.027, "crown": .131,
			"head": Vector3(3., 6., -4.), "gain": 1.06, "black": 8.},
	KITS.MOTHERHIVE: {"orbit": Vector3(13., 7., -2.), "offset": .012, "crown": .124,
			"head": Vector3(6., 2., 1.), "gain": .99, "black": 6.},
	KITS.EMPRESS: {"orbit": Vector3(48., -2., -3.), "offset": .042, "crown": .120,
			"head": Vector3(-2., 1., 1.), "gain": .99, "black": 8.},
}
const NEBULA_PATHS := {
	"caldari": "res://assets/backgrounds/caldari-c07-nebula-4096.png",
	"gallente": "res://assets/backgrounds/gallente-g03-nebula-4096.png",
	"amarr": "res://assets/backgrounds/amarr-a03-nebula-4096.png",
	"minmatar": "res://assets/backgrounds/nebula-duo-4096.png",
}
const FALLBACK_SKY := preload("res://assets/backgrounds/caldari-c07-menu-1920x1080.png")
const SHIP_VISUAL_SCRIPT := preload("res://scripts/visual/eve_ship_visual.gd")
const SURFACE_BASE := preload("res://scripts/starchess/sc_surface.gd")

# Both shader stages use the same moving wrist planes, in skinned metres.
const CUFF_SPACE := """
instance uniform vec3 wrist_l = vec3(0.0);
instance uniform vec3 wrist_r = vec3(0.0);
instance uniform vec3 elbow_l = vec3(0.0);
instance uniform vec3 elbow_r = vec3(0.0);
instance uniform vec3 axis_l = vec3(0.0);
instance uniform vec3 axis_r = vec3(0.0);
instance uniform vec3 chin = vec3(0.0);
varying float window_light;
varying float trim;
varying float collar_lip;
varying float on_deck;
varying float rail_cloth;
instance uniform bool trouser_front = false;

vec4 cuff_coord(vec3 pos, out vec3 axis) {
	axis = pos.x > 0.0 ? axis_l : axis_r;
	vec3 delta = pos - (pos.x > 0.0 ? wrist_l : wrist_r);
	float depth = dot(delta, axis);
	return vec4(delta - axis * depth, depth);
}

float sleeve_weight(vec4 cuff) {
	return (1.0 - smoothstep(0.085, 0.175, length(cuff.xyz)))
			* smoothstep(-0.285, -0.19, cuff.w) * (1.0 - smoothstep(0.006, 0.028, cuff.w));
}
"""

const CUFF_VERTEX := """
	// Leave clearance over the bent hip below the Civire belt buckle.
	if (trouser_front) {
		float fly = 1.0 - smoothstep(0.065, 0.13, abs(VERTEX.x));
		VERTEX.z += 0.018 * fly * smoothstep(0.04, 0.09, VERTEX.z)
				* (1.0 - smoothstep(0.04, 0.11, abs(VERTEX.y - 0.98)));
	}
	if (!is_skin && wrist_l.y > 0.0) {
		vec3 axis;
		vec4 cuff = cuff_coord(VERTEX, axis);
		float radius = length(cuff.xyz);
		float band = 1.0 - smoothstep(0.06, 0.095, radius);
		// Roll the binding out a few millimetres, gathering the cloth behind it.
		float lip = 1.0 - smoothstep(0.002, 0.014, abs(cuff.w + 0.006));
		float gather = 1.0 - smoothstep(0.0, 0.022, abs(cuff.w + 0.029));
		VERTEX += cuff.xyz * band * (0.085 * lip - 0.06 * gather);
	}
"""

const BRIDGE_SHADING := """
	mat4 model_view = VIEW_MATRIX * MODEL_MATRIX;
	vec3 p = transpose(mat3(model_view)) * (VERTEX - model_view[3].xyz);
	vec3 local_n = transpose(mat3(model_view)) * NORMAL;
	on_deck = float((CAMERA_VISIBLE_LAYERS & 1u) != 0u);
	// LAYER_PORTRAIT_LIGHTS belongs solely to the shelf cutout.
	rail_cloth = float((CAMERA_VISIBLE_LAYERS & (1u << 19u)) != 0u && !is_skin) * smoothstep(0.55, 0.72, SCREEN_UV.y);
	trim = 0.0;
	collar_lip = 0.0;
	float sleeve = 0.0;
	float under_collar = 0.0;
	float shade = mix(0.68, 1.0, smoothstep(0.0, 0.17, p.y));
	if (!is_skin && on_deck > 0.5) {
		// Separate the structured ceremonial cowl/lapel collar from the matte wool chest,
		// and carve a physical contact shadow directly underneath the collar overhang.
		collar_lip = smoothstep(1.334, 1.362, p.y) * (1.0 - smoothstep(1.445, 1.485, p.y))
				* (1.0 - smoothstep(0.19, 0.27, length(p.xz)));
		under_collar = smoothstep(1.220, 1.312, p.y) * (1.0 - smoothstep(1.318, 1.340, p.y))
				* smoothstep(-0.04, 0.085, p.z) * (1.0 - smoothstep(0.16, 0.24, abs(p.x)));
		shade *= 1.0 - 0.58 * under_collar;
	}
	if (wrist_l.y > 0.0) {
		vec3 axis;
		vec4 cuff = cuff_coord(p, axis);
		float radius = length(cuff.xyz);
		float near_arm = 1.0 - smoothstep(0.085, 0.175, radius);
		float depth = cuff.w;
		if (is_skin) {
			// Shade the 36 mm of skin just beyond the opening, deepest on
			// the side facing into the sleeve. Attenuate the rim light too.
			float entry = (1.0 - smoothstep(0.062, 0.095, radius)) * (1.0 - smoothstep(-0.004, 0.032, depth));
			shade *= 1.0 - entry * (0.54 + 0.21 * smoothstep(-0.5, 0.5, -dot(local_n, axis)));
		} else {
			sleeve = sleeve_weight(cuff);
			float facing = dot(local_n, axis);
			float inner = smoothstep(0.0, 0.8, -dot(local_n, cuff.xyz) / max(radius, 0.001));
			float rim = 1.0 - smoothstep(0.002, 0.013, abs(depth + 0.005));
			float seam = 1.0 - smoothstep(0.001, 0.008, abs(depth + 0.018));
			float fold = -depth * 113.0 + 28.0 * cuff.x + 15.0 * cuff.z + 0.75 * sin(43.0 * depth);
			float tension = smoothstep(0.012, 0.065, -depth) * (1.0 - smoothstep(0.16, 0.26, -depth)) * (0.6 + 0.4 * sin(33.0 * cuff.y));
			float ridge = 0.58 * rim - 0.36 * seam + 0.39 * cos(fold) * tension;
			NORMAL = normalize(NORMAL + mat3(model_view) * (axis - local_n * facing) * ridge * sleeve);
			shade *= 1.0 - sleeve * (0.42 * inner + 0.20 * seam + 0.24 * tension * smoothstep(0.1, 1.0, -sin(fold)));
			EMISSION += sleeve * (1.0 - inner) * (rim + 0.45 * tension * max(cos(fold), 0.0))
					* (vec3(0.018, 0.028, 0.042) + 0.09 * alb);
			// Deep, tactile elbow-bend & forearm cloth drape folds across wide and fitted sleeves.
			vec3 elb = p.x > 0.0 ? elbow_l : elbow_r;
			vec3 wrs = p.x > 0.0 ? wrist_l : wrist_r;
			vec3 seg = wrs - elb;
			float seg_len = max(length(seg), 0.18);
			vec3 s_dir = seg / seg_len;
			vec3 rel = p - elb;
			float along = dot(rel, s_dir);
			vec3 rad_v = rel - s_dir * along;
			float rad = length(rad_v);
			float arm_mask = smoothstep(0.150, 0.198, abs(p.x))
					* (1.0 - smoothstep(0.135, 0.215, rad))
					* smoothstep(-0.18, -0.02, along)
					* (1.0 - smoothstep(seg_len - 0.01, seg_len + 0.025, along));
			if (arm_mask > 0.001) {
				float u_t = along / seg_len;
				float ang = atan(rad_v.z, rad_v.y * (p.x > 0.0 ? 1.0 : -1.0));
				float elbow_bunch = exp(-pow(u_t - 0.08, 2.0) / 0.062);
				float w1 = sin(along * 29.0 + ang * 2.0 + 0.55);
				float w2 = sin(along * 58.0 - ang * 3.0) * elbow_bunch;
				float w3 = cos(along * 17.0 + ang * 1.0 - 0.4);
				float drape = 0.54 * w1 + 0.52 * w2 + 0.28 * w3;
				vec3 tang = normalize(cross(s_dir, rad_v / max(rad, 0.001)));
				vec3 fold_n = s_dir * (0.82 * cos(along * 29.0 + ang * 2.0 + 0.55)
						+ 0.88 * cos(along * 58.0 - ang * 3.0) * elbow_bunch) + tang * (0.38 * w1);
				NORMAL = normalize(NORMAL + mat3(model_view) * fold_n * arm_mask);
				wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
				nov = abs(dot(wn, wv));
				shade *= 1.0 - arm_mask * 0.46 * smoothstep(0.05, -0.88, drape);
				float crest = smoothstep(0.08, 0.90, drape);
				vec3 fold_tint = mix(vec3(0.024, 0.044, 0.068), vec3(0.048, 0.038, 0.026), smoothstep(-0.2, 0.65, wn.x));
				EMISSION += fold_tint * arm_mask * crest * (0.38 + 0.62 * clamp(wn.y + 0.40, 0.0, 1.0));
			}
			// Pick up warm window glint and cool deck return on the rolled cuff lip.
			float piping = 1.0 - smoothstep(0.002, 0.012, abs(depth + 0.006));
			EMISSION += vec3(0.20, 0.15, 0.095) * on_deck * near_arm * piping
					* (1.0 - inner) * smoothstep(-0.55, 0.60, wn.x + wn.y);
			EMISSION += vec3(0.052, 0.088, 0.132) * on_deck * near_arm * (1.0 - smoothstep(0.002, 0.020, abs(depth + 0.008)))
					* (1.0 - inner) * smoothstep(-0.20, 0.85, -wn.x + 0.45 * wn.y);
		}
	}
	ALBEDO *= shade;
	BACKLIGHT *= shade;
	EMISSION *= shade;
	float bounce = 0.72 - 0.34 * local_n.y;
	EMISSION += (ALBEDO + vec3(0.021)) * vec3(0.069, 0.108, 0.16) * bounce * shade;
	window_light = mix(0.19, 1.0, smoothstep(0.03, 0.81, p.y)) * shade;
	EMISSION += vec3(0.008, 0.015, 0.026) * (1.0 - smoothstep(0.05, 0.42, p.y))
			* clamp(local_n.y + 0.12, 0.0, 1.0);
	if (is_skin) {
		// Cool deck fill on shadow planes and a warm return toward the window.
		EMISSION += ALBEDO * mix(vec3(0.024, 0.042, 0.065), vec3(0.062, 0.033, 0.021),
				smoothstep(-0.6, 0.7, wn.x));
		if (on_deck > 0.5) {
			// Soft scalp contact darkening at the upper forehead hairline so hair meets skin naturally.
			float hairline_ao = smoothstep(1.585, 1.655, p.y) * smoothstep(0.05, 0.62, wn.y);
			ALBEDO *= 1.0 - 0.19 * hairline_ao;
			EMISSION *= vec3(0.27, 0.48, 0.72);
			EMISSION += vec3(0.005, 0.010, 0.018) * shade * (1.0 - smoothstep(-0.3, 0.4, wn.x));
			float temple = smoothstep(0.32, 0.92, -wn.x) * pow(max(1.0 - nov, 0.0), 2.4);
			EMISSION += vec3(0.075, 0.145, 0.235) * temple * shade;
			// Distinct cool ice-blue environmental reflection defining the shadow-side neck and jawline.
			float neck_zone = (1.0 - smoothstep(1.41, 1.56, p.y)) * smoothstep(1.26, 1.36, p.y);
			float cool_neck = smoothstep(-0.10, 0.78, -wn.x) * (0.38 + 0.62 * pow(max(1.0 - nov, 0.0), 1.6));
			EMISSION += vec3(0.040, 0.074, 0.118) * cool_neck * (0.45 + 0.75 * neck_zone) * shade;
			if (chin.y > 0.0) {
				float cool = 1.0 - smoothstep(-0.48, 0.22, wn.x);
				EMISSION *= mix(vec3(1.0), vec3(0.66, 0.80, 0.94), cool);
				ALBEDO *= 1.0 - 0.24 * cool;
				// The jaw occludes the broad window return on the neck.
				// Follow the posed chin, leaving a thin glint on its lower plane.
				vec3 jaw = mat3(MODEL_MATRIX) * (p - chin);
				float under = smoothstep(-0.105, -0.026, jaw.y) * (1.0 - smoothstep(0.01, 0.035, jaw.y));
				float neck = smoothstep(0.028, 0.055, -jaw.z);
				ALBEDO *= 1.0 - 0.62 * neck * under;
				float lip = smoothstep(0.38, 0.86, -wn.y) * smoothstep(-0.15, 0.45, wn.x);
				EMISSION += vec3(0.13, 0.09, 0.054) * lip * (1.0 - neck) * under;
			}
		}
	} else {
		float cloth = (1.0 - smoothstep(0.018, 0.115, dot(alb, vec3(0.21, 0.72, 0.07)))) * (1.0 - trim);
		float return_light = clamp(0.42 + dot(wn, vec3(-0.35, 0.19, 0.36)), 0.0, 1.0);
		EMISSION += vec3(0.009, 0.016, 0.027) * return_light * cloth * shade
				* smoothstep(0.68, 1.18, p.y) * (0.65 + 0.95 * sleeve);
		if (on_deck > 0.5) {
			// Diffuse skylight + structured semi-satin collar rim + cool shoulder contour.
			float skyward = max(0.0, dot(wn, vec3(0.71, 0.68, -0.18)));
			float shoulder = smoothstep(1.06, 1.40, p.y);
			EMISSION += cloth * shoulder * (vec3(0.004, 0.008, 0.014)
					+ vec3(0.044, 0.030, 0.018) * skyward * skyward);
			float collar_bevel = collar_lip * (1.0 - trim) * smoothstep(0.08, 0.88, wn.y + 0.25 * abs(wn.x));
			ALBEDO = mix(ALBEDO, ALBEDO * vec3(1.16, 1.20, 1.28) + vec3(0.014, 0.020, 0.030), collar_lip * (1.0 - trim) * 0.75);
			EMISSION += vec3(0.036, 0.054, 0.078) * collar_bevel;
			float sh_rim = pow(max(1.0 - nov, 0.0), 3.2) * shoulder * smoothstep(-0.28, 0.88, wn.y - 0.32 * wn.x);
			EMISSION += vec3(0.058, 0.098, 0.148) * cloth * sh_rim;
		}
		float reach = smoothstep(0.20, 0.38, length(p.xz)) * smoothstep(1.05, 1.35, p.y);
		float sky = smoothstep(-0.14, 0.95, dot(wn, vec3(-0.81, 0.46, 0.36)));
		EMISSION += vec3(0.058, 0.104, 0.156) * (0.04 + sky) * cloth * reach;
		if (rail_cloth > 0.0) {
			// Unified upper-right cool contour reflection for bottom-rail dark uniforms.
			float facing = smoothstep(-0.22, 0.90, dot(NORMAL, vec3(0.78, 0.52, 0.24)));
			EMISSION += vec3(0.044, 0.076, 0.114) * cloth * rail_cloth * (0.24 + 0.86 * facing);
		}
	}
"""

# PaperDoll's light() uses ROUGHNESS as gloss and adds its own two lobes.
# Scale those lobes after the LUT lookup, including the view-dependent term.
const WINDOW_ATTENUATION := """
	float back = smoothstep(0.1, 0.38, -dot(LIGHT, VIEW));
	lc *= mix(1.0, window_light, back);
	if (is_skin) {
		lc *= 1.0 - 0.26 * back;
		if (on_deck > 0.5) {
			// Sculpted cheekbone terminator with visible pore micro-roughness lobe.
			float penumbra = smoothstep(-0.02, 0.30, nol);
			float wrapped = max(0.0, (nol + 0.09) / 1.09);
			wrap_d = mix(vec3(0.24, 0.11, 0.075) * wrapped,
					vec3(mix(nol_sat, wrapped, 0.16)), penumbra);
			if (LIGHT_IS_DIRECTIONAL && back < 0.1) {
				lc *= 0.52;
			}
			lc *= 1.0 - 0.34 * back;
			lobe = pow(noh, 19.0) * nol_sat;
		} else {
			wrap_d = mix(wrap_d, vec3(1.0, 0.89, 0.82) * max(0.0, (nol + 0.44) / 1.44), 0.37);
		}
		lobe *= 0.32;
	} else {
		if (on_deck > 0.5) {
			// High-roughness matte wool contrast against brushed satin gold trim.
			lobe = 0.0;
			float wool = max(0.0, (nol + 0.10) / 1.10);
			wrap_d = mix(vec3(0.92 * wool), wrap_d * 0.48, trim);
			brdf.b = mix(0.88, brdf.b, trim);
		} else {
			lobe *= 0.10 * (1.0 - trim);
			lc *= 1.0 - rail_cloth * back * 0.32;
		}
	}
"""

const GRAZING_LIGHT := """
	if (on_deck > 0.5) {
		float window = smoothstep(0.42, 0.83, LIGHT.x);
		if (is_skin) {
			float edge = pow(max(1.0 - nov, 0.0), 2.35) * smoothstep(-0.04, 0.50, nol);
			SPECULAR_LIGHT += lc * (vec3(0.092, 0.060, 0.042) * back
					+ vec3(0.072, 0.068, 0.064) * window * window_light) * edge;
		} else {
			// 3-tier roughness separation: satin-brushed gold trim vs structured semi-satin collar rim vs ultra-matte woven wool.
			if (trim > 0.001) {
				float satin = (pow(noh, 22.0) * 0.24 + pow(noh, 6.0) * 0.09) * smoothstep(-0.02, 0.38, nol);
				float lip = pow(max(1.0 - nov, 0.0), 3.6) * smoothstep(0.02, 0.55, nol);
				SPECULAR_LIGHT += lc * vec3(0.96, 0.74, 0.42) * trim * (satin + lip * window * 0.16);
			} else if (collar_lip > 0.01) {
				float lapel_sheen = pow(noh, 15.0) * 0.21 * smoothstep(0.0, 0.48, nol);
				float lapel_edge = pow(max(1.0 - nov, 0.0), 2.4) * smoothstep(-0.04, 0.55, nol);
				SPECULAR_LIGHT += lc * mix(vec3(0.30, 0.42, 0.56), vec3(0.54, 0.46, 0.38), window)
						* collar_lip * (lapel_sheen + lapel_edge * 0.18);
			} else {
				float cloth_rim = pow(max(1.0 - nov, 0.0), 3.4) * smoothstep(-0.05, 0.52, nol);
				SPECULAR_LIGHT += lc * vec3(0.024, 0.035, 0.048) * cloth_rim * (0.4 + 0.6 * back);
			}
		}
	} else {
		float edge = pow(max(1.0 - nov, 0.0), 2.5) * smoothstep(-0.04, 0.36, nol);
		vec3 scatter = is_skin ? vec3(0.14, 0.076, 0.046) : vec3(0.074, 0.065, 0.054);
		SPECULAR_LIGHT += lc * scatter * edge * back * (1.0 - trim);
		if (!LIGHT_IS_DIRECTIONAL) {
			float rim = pow(max(1.0 - nov, 0.0), 2.5) * smoothstep(-0.06, 0.42, nol);
			SPECULAR_LIGHT += lc * vec3(1.0, 0.85, 0.66) * rim * back * (is_skin ? 0.20 : 0.045);
			if (rail_cloth > 0.0) {
				float seam = smoothstep(-0.13, 0.60, nol) * (1.0 - smoothstep(0.25, 0.97, nov));
				vec3 rim_light = lc * back * seam * rail_cloth * 0.26;
				SPECULAR_LIGHT += rim_light / (1.0 + 5.0 * rim_light);
			}
		}
	}
	if (on_deck < 0.5 && trim > 0.001) {
		// A brushed, lengthwise glint and a narrow reflection of the window.
		vec3 grain = normalize(mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0));
		float along = dot(H, grain - NORMAL * dot(grain, NORMAL));
		float brushed = pow(noh, 104.0) * exp(-138.0 * along * along) * (1.0 - 0.88 * nov);
		float fresnel = pow(max(1.0 - nov, 0.0), 6.0) * smoothstep(-0.1, 0.32, nol);
		SPECULAR_LIGHT += lc * vec3(1.0, 0.71, 0.35) * trim * (0.78 * brushed + 0.64 * fresnel * back);
	}
"""

const HAIR_RIM := """
	float back = smoothstep(0.12, 0.42, -dot(LIGHT, VIEW));
	float edge = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.3);
	float strand_break = 0.38 + 0.62 * smoothstep(-0.25, 0.85,
			sin(UV.x * 138.0 + UV.y * 64.0) * cos(UV.y * 112.0 - UV.x * 46.0));
	SPECULAR_LIGHT += lc * back * edge * strand_break * smoothstep(-0.02, 0.58, nol) * vec3(0.075, 0.058, 0.042);
	if (on_deck > 0.5 && LIGHT_IS_DIRECTIONAL && back > 0.0) {
		// Fibrous anisotropic strand breakup instead of a continuous bright halo ring.
		float catch_light = smoothstep(0.02, 0.72, dot(NORMAL, LIGHT));
		float fibre = mix(0.42, 1.0, clamp(1.0 - abs(tol), 0.0, 1.0)) * strand_break;
		SPECULAR_LIGHT += lc * hair_sun.rgb * back * catch_light * fibre * (0.006 + 0.135 * edge);
	}
"""

# Suppress the woven micro-normal on the metal strips before constructing
# the tangent-space normal. Crimson has very little green excess over blue.
const ROBE_TRIM := """
	vec3 dye = diff.rgb * diffuse_color.rgb;
	float gold = smoothstep(0.010, 0.058, dye.g - dye.b) * smoothstep(0.014, 0.068, dye.r - dye.g);
	det_off *= 1.0 - gold;
"""

const ROBE_SHADING := """
	trim = gold;
	ALBEDO *= mix(vec3(1.0), vec3(0.66, 0.55, 0.39) * (1.0 - 0.55 * under_collar), trim);
	// Smooth satin bullion return without screen-space dFdx/dFdy DXT block spikes.
	if (on_deck > 0.5) {
		vec3 bound_n = mat3(INV_VIEW_MATRIX) * NORMAL;
		float sky = smoothstep(-0.35, 0.92, dot(bound_n, vec3(0.55, 0.79, 0.25)));
		float binding_light = (0.14 + 0.72 * sky) * (0.58 - 0.12 * sleeve) * (1.0 - 0.65 * under_collar);
		EMISSION += vec3(0.088, 0.054, 0.020) * gold * binding_light * smoothstep(0.88, 1.03, p.y);
	}
	if (on_deck > 0.5) {
		// The rail shades the waist. Keep the narrow turned edges bright
		// without a broad flare over the side band of the robe.
		float waist = 1.0 - smoothstep(1.02, 1.26, p.y);
		float shadow = 1.0 - waist * (0.31 + 0.46 * gold);
		ALBEDO *= shadow;
		EMISSION *= shadow;
		trim *= shadow;
	}
	if (!FRONT_FACING) {
		window_light = 0.0;
		trim = 0.0;
		ALBEDO = vec3(0.005, 0.003, 0.004);
		EMISSION = vec3(0.001);
		BACKLIGHT = vec3(0.0);
	}
"""

const NEBULA_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, fog_disabled;

uniform sampler2D nebula_curr : source_color, filter_linear;
uniform sampler2D nebula_prev : source_color, filter_linear;
uniform float blend_t = 1.0;
uniform vec4 accent_color : source_color = vec4(0.41, 0.71, 0.84, 1.0);
uniform float time_sec = 0.0;
uniform vec2 sun_uv;
uniform vec4 sun_color : source_color;

float star_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

void fragment() {
	// Pin light and shadow to the same framing as the camera and dossier.
	vec2 uv = (SCREEN_UV - vec2(0.5)) * VIEWPORT_SIZE / vec2(1920.0, 1080.0) + vec2(0.5);
	// The empire skies are 2:1 panoramas. Crop to cover, without stretching.
	vec2 span = VIEWPORT_SIZE / vec2(2.0, 1.0);
	vec2 sky_uv = (SCREEN_UV - vec2(0.5)) * span / max(span.x, span.y) + vec2(0.5);
	vec2 drift = vec2(time_sec * 0.00055, -time_sec * 0.00022);
	vec3 c_prev = texture(nebula_prev, clamp(sky_uv * 0.92 + vec2(0.04) + drift * 0.6, vec2(0.002), vec2(0.998))).rgb;
	vec3 c_curr = texture(nebula_curr, clamp(sky_uv * 0.92 + vec2(0.04) + drift, vec2(0.002), vec2(0.998))).rgb;
	vec3 neb = mix(c_prev, c_curr, smoothstep(0.0, 1.0, clamp(blend_t, 0.0, 1.0)));

	// Veil 4K empire nebula into deep cold abyssal contrast so UI & officer silhouette stay razor-legible.
	float luma = dot(neb, vec3(0.2126, 0.7152, 0.0722));
	vec3 cold_abyss = vec3(0.009, 0.015, 0.026);
	vec3 veiled = mix(vec3(luma), neb, 0.58) * 0.34;
	veiled = mix(cold_abyss, veiled + accent_color.rgb * (0.032 * smoothstep(0.08, 0.65, luma)), 0.88);

	// Keep the core on the projected sun ray even during camera motion.
	vec2 d = (SCREEN_UV - sun_uv) * VIEWPORT_SIZE / 1080.0;
	vec2 bank = d / vec2(0.34, 0.19);
	float cloud = 0.52 + 0.48 * smoothstep(0.02, 0.56, luma);
	veiled = veiled / (vec3(1.0) + veiled * 3.0);
	veiled *= mix(0.06, 0.65, smoothstep(0.11, 0.34, uv.x));
	vec2 head = (uv - vec2(0.37, 0.245)) / vec2(0.108, 0.185);
	veiled *= 1.0 - 0.58 * exp(-dot(head, head));
	veiled += sun_color.rgb * (0.095 * exp(-dot(bank, bank) * 1.45) * cloud
			+ 0.24 * exp(-length(d) * 44.0) + 0.92 * exp(-dot(d, d) * 17500.0));
	veiled += vec3(0.013, 0.029, 0.046) * exp(-dot(head, head) * 0.21);
	vec2 edge_d = (uv - vec2(0.5, 0.46)) * vec2(1.18, 1.24);
	float vig = 1.0 - smoothstep(0.38, 1.08, length(edge_d));
	veiled *= mix(0.46, 1.0, vig);

	// Pinpoint optical starfield in upper orbital sky (zero fuzzy bloom).
	vec2 grid = floor(uv * vec2(320.0, 180.0));
	vec2 f = fract(uv * vec2(320.0, 180.0)) - vec2(0.5);
	float h = star_hash(grid);
	float star_mask = step(0.986, h) * (1.0 - smoothstep(0.26, 0.68, uv.y));
	float core = exp(-dot(f, f) * 42.0);
	float twinkle = 0.78 + 0.22 * sin(time_sec * 1.4 + h * 62.8);
	veiled += mix(vec3(0.76, 0.86, 0.96), accent_color.rgb, 0.25) * (star_mask * core * twinkle * 0.42);

	// Let the cloud bank fall into shadow behind the dossier.
	float shade = smoothstep(0.455, 0.535, uv.x) * smoothstep(0.215, 0.365, uv.y);
	ALBEDO = mix(veiled, cold_abyss * 0.38, shade * 0.87);
}
"""

# Scattering through the glazing crosses the hull's outline, strongest
# where its bow passes in front of the sun. The frame occludes this pass.
const GLASS_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, fog_disabled;

uniform vec2 sun_uv;
uniform vec4 sun_color : source_color;

void fragment() {
	vec2 d = (SCREEN_UV - sun_uv) * VIEWPORT_SIZE / 1080.0;
	float radius = dot(d, d);
	ALBEDO = sun_color.rgb;
	ALPHA = 0.024 * exp(-radius * 96.0) + 0.044 * exp(-radius * 640.0);
}
"""

# Attenuate the actual trim and its specular response in the projection
# of the dossier. The jambs above it retain their metal highlights.
const FRAME_SHADER_CODE := """
shader_type spatial;
uniform vec4 tint : source_color;
uniform vec4 trim : source_color = vec4(0.0);
uniform float rough;
uniform bool parapet = false;

void fragment() {
	vec2 pixel = (SCREEN_UV - 0.5) * VIEWPORT_SIZE + vec2(960.0, 540.0);
	float sill = smoothstep(402.0, 440.0, pixel.y);
	float right = smoothstep(895.0, 985.0, pixel.x);
	float left = 1.0 - smoothstep(325.0, 488.0, pixel.x);
	float exposure = 1.0 - sill * (right + left * 0.94);
	ALBEDO = tint.rgb * exposure;
	ROUGHNESS = rough;
	METALLIC = 0.15;
	SPECULAR = 0.045 * exposure;
	EMISSION = trim.rgb * 0.19 * exposure;
	// The narrow inside bevel catches the sky above the sill.
	float bevel = smoothstep(0.84, 0.98, (mat3(INV_VIEW_MATRIX) * NORMAL).x);
	EMISSION += vec3(0.16, 0.13, 0.10) * bevel * (1.0 - smoothstep(300.0, 555.0, pixel.y));
	if (parapet) {
		vec3 n = mat3(INV_VIEW_MATRIX) * NORMAL;
		float top = max(n.y, 0.0);
		float falloff = 1.0 - smoothstep(798.0, 869.0, pixel.y);
		float grain = fract(sin(dot(floor(UV * vec2(45.0, 390.0)), vec2(17.3, 91.1))) * 421.9);
		float wash = smoothstep(440.0, 925.0, pixel.x);
		float reflected = 0.46 + 0.54 * smoothstep(0.04, 0.96, UV.y);
		EMISSION += exposure * (tint.rgb * (0.50 + 0.39 * falloff + 0.14 * grain)
				+ mix(vec3(0.021, 0.041, 0.061), vec3(0.085, 0.075, 0.064), wash) * top * reflected);
		EMISSION *= 0.32 + 0.68 * falloff;
		ALBEDO *= falloff;
	}
}
"""

# The near shaft shares the orbital sun projection. Render after transparent
# strands so the same air column crosses hair, skin and the visible sky.
const AIR_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
uniform vec2 sun_uv;
uniform vec4 sun_color : source_color;

void fragment() {
	vec2 ray = (SCREEN_UV - sun_uv) * VIEWPORT_SIZE / 1080.0;
	float along = dot(ray, vec2(-0.947, 0.321));
	float across = dot(ray, vec2(0.321, 0.947)) / (0.082 + 0.26 * max(along, 0.0));
	float shaft = exp(-across * across) * smoothstep(0.22, 0.45, along);
	shaft *= 1.0 - smoothstep(0.51, 0.75, along);
	ALBEDO = sun_color.rgb * 0.125;
	ALPHA = 0.085 * shaft;
}
"""

const PORTRAIT_BG_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

uniform vec4 accent_color : source_color = vec4(0.41, 0.71, 0.84, 1.0);

void fragment() {
	vec2 uv = UV;
	vec2 c = uv - vec2(0.77, 0.18);
	float radial = exp(-dot(c, c) * 3.8);
	vec3 dark_slate = vec3(0.020, 0.032, 0.050);
	vec3 rim_glow = accent_color.rgb * (0.16 * radial + 0.07 * (1.0 - smoothstep(0.10, 0.95, uv.y)));
	vec3 col = dark_slate + rim_glow;
	float edge_a = mix(0.88, 0.56, smoothstep(0.62, 1.0, uv.x));
	ALBEDO = max(col, vec3(0.0));
	ALPHA = clamp(edge_a, 0.0, 1.0);
}
"""

static var cached_portraits: Array[Texture2D] = []
var _roster := KITS.playable_commanders()

var _vp: SubViewport
var _shared_world: World3D
var _world_root: Node3D
var _cam_rig: Node3D
var _cam: Camera3D
var _window_trim: ShaderMaterial
var _glass_mat: ShaderMaterial
var _nebula_mat: ShaderMaterial
var _nebula_textures := {}
var _air_mat: ShaderMaterial
var _portrait_bg_mat: ShaderMaterial
var _avatar_shader: Shader
var _robe_shader: Shader
var _hair_shaders := {}
var _cuff_meshes := {}
var _neck_meshes := {}
var _skin_detail: Texture2D
var _weave_detail: Texture2D
var _flagship_root: Node3D
var _flagships: Array[Node3D] = []
var _chars: Array[EvePdCharacter] = []
var _char_ready: Array[bool] = []
var _active_idx := 0
var _locked := false
var _time := 0.0
var _cam_yaw := 0.07
var _cam_yaw_target := 0.07
var _cam_dist := STAGE_DISTANCE
var _cam_dist_target := STAGE_DISTANCE
var _swap_reveal := 1.0
var _nebula_blend := 1.0
var stage_reveal := 1.0
var _thumb_vp: SubViewport
var _thumb_cam: Camera3D
var _rail_rim: OmniLight3D
var _rail_shoulder: OmniLight3D
var _rail_fill: OmniLight3D
var _rail_key: OmniLight3D
var _thumb_queue: Array[int] = []
var _thumb_busy := false
var _baking := -1


static func empire_accent(empire: String) -> Color:
	match empire:
		"caldari": return Color("79badc")
		"gallente": return Color("72bca3")
		"amarr": return Color("e0b26b")
		_: return Color("ce8068")


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	_flagships.resize(_roster.size())
	_chars.resize(_roster.size())
	_char_ready.resize(_roster.size())
	cached_portraits.resize(_roster.size())
	SURFACE_BASE.commander_portraits.resize(_roster.size())
	if DisplayServer.get_name() == "headless":
		return
	_build_viewport()
	# 进入大厅的转场由加载幕布覆盖：这里一次把全部指挥官与当前旗舰建好，
	# sc_context.Transit 等 is_stage_ready() 通过后才揭开，选指挥官时头像/文本已全部就绪。
	_spawn_commanders()
	_ensure_flagship(_active_idx)
	resized.connect(_resize_view)
	_resize_view()


func _resize_view() -> void:
	if size.x < 1. or size.y < 1.:
		return
	_vp.size = Vector2i(size.round())
	_cam.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(STAGE_FOV * .5)) * size.y / 1080.0))


func _exit_tree() -> void:
	_thumb_queue.clear()
	_thumb_busy = false
	for i in _chars.size():
		var ch := _chars[i]
		var cb := _on_character_rebuilt.bind(i)
		if is_instance_valid(ch) and ch.rebuilt.is_connected(cb):
			ch.rebuilt.disconnect(cb)
	for i in _flagships.size():
		var holder := _flagships[i]
		if is_instance_valid(holder):
			_release_sof_refs_recursive(holder)
		_flagships[i] = null
	_cuff_meshes.clear()
	_neck_meshes.clear()
	_chars.clear()
	_nebula_textures.clear()
	_shared_world = null


static func _release_sof_refs_recursive(node: Node) -> void:
	if node == null:
		return
	if node.has_meta(&"sof_controller"):
		var ctrl: Variant = node.get_meta(&"sof_controller")
		if ctrl is EveSofShip:
			var sof := ctrl as EveSofShip
			sof.root = null
			sof._area_materials.clear()
		node.remove_meta(&"sof_controller")
	for child in node.get_children():
		_release_sof_refs_recursive(child)


static func _set_visual_layers_recursive(node: Node, layer_mask: int, disable_shadows := false) -> void:
	if node is VisualInstance3D:
		(node as VisualInstance3D).layers = layer_mask
	if disable_shadows and node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_set_visual_layers_recursive(child, layer_mask, disable_shadows)


func _get_nebula_tex(idx: int) -> Texture2D:
	var slot: String = _roster[idx].empire
	if not _nebula_textures.has(slot):
		var path: String = NEBULA_PATHS[slot]
		if ResourceLoader.exists(path):
			var res := load(path)
			if res is Texture2D:
				_nebula_textures[slot] = res as Texture2D
		if not _nebula_textures.has(slot):
			_nebula_textures[slot] = FALLBACK_SKY
	return _nebula_textures[slot]


func _build_viewport() -> void:
	_shared_world = World3D.new()
	_vp = SubViewport.new()
	_vp.name = "CommanderViewport"
	_vp.world_3d = _shared_world
	_vp.transparent_bg = false
	_vp.handle_input_locally = false
	_vp.gui_disable_input = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.size = Vector2i(1920, 1080)
	add_child(_vp)

	_world_root = Node3D.new()
	_world_root.name = "StageWorld"
	_vp.add_child(_world_root)

	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.008, 0.014, 0.024, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.15, 0.22, 0.32, 1.0)
	env.ambient_light_energy = 0.26
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.04
	env.glow_enabled = false
	# Distance fog is orbital; keep the flagship berth crisp and un-washed.
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 36.
	env.fog_depth_end = 86.
	env.fog_density = .16
	env.fog_light_color = Color("96abc2")
	env.fog_light_energy = .22
	# Short-range contact darkening in the hairline, collar overhang, cuffs and lapel seams.
	env.ssao_enabled = true
	env.ssao_radius = .115
	env.ssao_intensity = 2.75
	env.ssao_light_affect = .82
	we.environment = env
	_world_root.add_child(we)

	# The bridge and shared portrait see the window. The rail and orbital flagship have dedicated rigs.
	var officer_layers := FIRST_OFFICER_LAYER * ((1 << _roster.size()) - 1)
	_bridge_light(WINDOW_KEY, Color("ffe1bc"), 2.68, officer_layers, .58)
	_bridge_light(Vector3(-.62, -.34, .71), Color("82b8e6"), .62, officer_layers)
	# Dedicated orbital lighting for LAYER_FLAGSHIP: soft sun key (suppresses jagged dorsal spine)
	# + warm cloud-bank under-belly bounce + cool abyssal stern rim so the hull integrates into space.
	_flagship_light(Vector3(.48, .36, -.80), Color("efd7b8"), 1.08)
	_flagship_light(Vector3(.22, -.78, .59), Color("e2aa78"), 1.38)
	_flagship_light(Vector3(-.74, -.26, .62), Color("6ca8dc"), .86)
	# Keep the world-space softbox confined to the shared portrait.
	var studio := _officer_fill(Vector3(-.94, 2.13, 1.32), Color("fff3eb"), .78, officer_layers)
	studio.layers = LAYER_PORTRAIT_BG
	# Calibrated bridge fill: cool ice-blue ambient return on the shadow-side neck/shoulder,
	# plus a restrained window-side rim for right sleeve folds and cuff piping.
	_officer_fill(Vector3(-.92, 1.48, .52), Color("6fb4e8"), .78, officer_layers, false, 2.45)
	_officer_fill(Vector3(.88, 1.42, -.28), Color("ffe6c7"), .44, officer_layers, false, 2.35)
	_officer_fill(Vector3(-.52, .32, .92), Color("74acd8"), .42, officer_layers, false, 1.45)

	var nebula_mi := MeshInstance3D.new()
	nebula_mi.name = "OrbitalNebulaBackdrop"
	var neb_quad := QuadMesh.new()
	neb_quad.size = Vector2(92.0, 54.0)
	nebula_mi.mesh = neb_quad
	nebula_mi.position = Vector3(-2.4, 2.2, -62.0)
	nebula_mi.layers = LAYER_DECK_SPACE
	nebula_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var neb_shader := Shader.new()
	neb_shader.code = NEBULA_SHADER_CODE
	_nebula_mat = ShaderMaterial.new()
	_nebula_mat.shader = neb_shader
	_nebula_mat.set_shader_parameter("sun_color", SUN_COLOR)
	var init_neb := _get_nebula_tex(0)
	_nebula_mat.set_shader_parameter("nebula_curr", init_neb)
	_nebula_mat.set_shader_parameter("nebula_prev", init_neb)
	_nebula_mat.set_shader_parameter("blend_t", 1.0)
	nebula_mi.material_override = _nebula_mat
	_world_root.add_child(nebula_mi)

	_flagship_root = Node3D.new()
	_flagship_root.name = "OrbitalFlagshipAnchor"
	_flagship_root.position = FLAGSHIP_ANCHOR
	_world_root.add_child(_flagship_root)

	_build_window()

	# Only the thumbnail camera sees this backdrop.
	var pbg_mi := MeshInstance3D.new()
	pbg_mi.name = "PortraitStudioBackdrop"
	var pbg_quad := QuadMesh.new()
	pbg_quad.size = Vector2(2.6, 2.6)
	pbg_mi.mesh = pbg_quad
	pbg_mi.position = Vector3(CHAR_ANCHOR.x - 0.18, 1.56, -1.6)
	pbg_mi.layers = LAYER_PORTRAIT_BG
	pbg_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pbg_shader := Shader.new()
	pbg_shader.code = PORTRAIT_BG_SHADER_CODE
	_portrait_bg_mat = ShaderMaterial.new()
	_portrait_bg_mat.shader = pbg_shader
	pbg_mi.material_override = _portrait_bg_mat
	_world_root.add_child(pbg_mi)

	_cam_rig = Node3D.new()
	_world_root.add_child(_cam_rig)

	_cam = Camera3D.new()
	_cam.fov = STAGE_FOV
	_cam.near = 0.15
	_cam.far = 140.0
	# Only the exterior is beyond the focal plane. Keep the UI, foreground
	# glass, and the two portrait passes out of the distance filter.
	var optics := CameraAttributesPractical.new()
	optics.dof_blur_far_enabled = true
	optics.dof_blur_far_distance = 44.
	optics.dof_blur_far_transition = 22.
	optics.dof_blur_amount = .006
	_cam.attributes = optics
	_cam.cull_mask = FIRST_OFFICER_LAYER | LAYER_DECK_SPACE | LAYER_FLAGSHIP
	_cam_rig.add_child(_cam)
	var air := MeshInstance3D.new()
	air.name = "ObservationWindowScatter"
	air.mesh = QuadMesh.new()
	air.mesh.size = Vector2(1., 1.)
	air.position.z = -.25
	air.layers = LAYER_DECK_SPACE
	air.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_air_mat = ShaderMaterial.new()
	_air_mat.shader = Shader.new()
	_air_mat.shader.code = AIR_SHADER_CODE
	_air_mat.render_priority = 100
	_air_mat.set_shader_parameter("sun_color", SUN_COLOR)
	air.material_override = _air_mat
	_cam.add_child(air)
	_sync_camera()


func _officer_fill(offset: Vector3, tint: Color, energy: float, officers: int,
		portrait_only := false, reach := 2.65) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.position = CHAR_ANCHOR + offset
	lamp.light_color = tint
	lamp.light_energy = energy
	lamp.omni_range = reach
	lamp.layers = LAYER_PORTRAIT_LIGHTS if portrait_only else LAYER_DECK_SPACE
	lamp.light_cull_mask = officers
	_world_root.add_child(lamp)
	return lamp


func _bridge_light(direction: Vector3, tint: Color, energy: float, officers: int,
		shadow_blur := 0.) -> void:
	var lamp := DirectionalLight3D.new()
	lamp.basis = Basis.looking_at(-direction.normalized(), Vector3.UP)
	lamp.light_color = tint
	lamp.light_energy = energy
	lamp.layers = LAYER_DECK_SPACE | LAYER_PORTRAIT_BG
	lamp.light_cull_mask = LAYER_DECK_SPACE | officers
	if shadow_blur > 0.:
		lamp.shadow_enabled = true
		lamp.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		lamp.directional_shadow_max_distance = 7.2
		lamp.shadow_caster_mask = officers
		lamp.shadow_bias = .016
		lamp.shadow_normal_bias = .52
		lamp.shadow_blur = shadow_blur
	_world_root.add_child(lamp)


func _flagship_light(direction: Vector3, tint: Color, energy: float) -> void:
	var lamp := DirectionalLight3D.new()
	lamp.basis = Basis.looking_at(-direction.normalized(), Vector3.UP)
	lamp.light_color = tint
	lamp.light_energy = energy
	lamp.layers = LAYER_FLAGSHIP
	lamp.light_cull_mask = LAYER_FLAGSHIP
	_world_root.add_child(lamp)


# The sill, its reveal, and the pitched glazing jambs share a local frame.
# All pieces sit behind the officer and in front of the berth.
func _build_window() -> void:
	var frame := Node3D.new()
	frame.name = "BridgeViewport"
	frame.position = Vector3(0., -.17, -3.15)
	_world_root.add_child(frame)
	var glass := MeshInstance3D.new()
	var pane := QuadMesh.new()
	pane.size = Vector2(12., 5.)
	_glass_mat = ShaderMaterial.new()
	_glass_mat.shader = Shader.new()
	_glass_mat.shader.code = GLASS_SHADER_CODE
	_glass_mat.set_shader_parameter("sun_color", SUN_COLOR)
	pane.material = _glass_mat
	glass.mesh = pane
	glass.position = Vector3(0., 3., -.27)
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	frame.add_child(glass)
	var metal := Shader.new()
	metal.code = FRAME_SHADER_CODE
	var shell := _frame_metal(metal, "2e4051", .61)
	var reveal := _frame_metal(metal, "0c141f", .72)
	var cap := _frame_metal(metal, "283749", .72)
	_window_trim = _frame_metal(metal, "1a2734", .45)
	_beam(frame, shell, Vector3(0., .22, 0.), Vector3(12., .44, .34))
	_beam(frame, reveal, Vector3(0., .51, -.02), Vector3(12., .15, .22))
	_beam(frame, shell, Vector3(0., .59, 0.), Vector3(12., .068, .36))
	_beam(frame, cap, Vector3(0., .63, 0.), Vector3(12., .012, .39))
	_beam(frame, cap, Vector3(0., .436, .17), Vector3(12., .012, .032))
	_beam(frame, reveal, Vector3(0., .184, .22), Vector3(12., .065, .11))
	for bay in range(-4, 4):
		var x := (bay + .5) * 1.28
		_beam(frame, _window_trim, Vector3(x, .534, .105), Vector3(1.19, .007, .036))
		_beam(frame, reveal, Vector3(x, .224, .172), Vector3(1.24, .32, .045))
		_beam(frame, shell, Vector3(x, .245, .193), Vector3(1.21, .26, .033))
		_beam(frame, reveal, Vector3(x, .35, .21), Vector3(1.07, .018, .01))
		_beam(frame, _window_trim, Vector3(x - .45, .35, .218), Vector3(.095, .006, .012))
	for side in [-1., 1.]:
		var jamb := Node3D.new()
		jamb.position = Vector3(-2.085 if side < 0. else 2.03, .61, -.08)
		jamb.rotation.z = side * JAMB_CANT
		frame.add_child(jamb)
		_beam(jamb, shell, Vector3(0., 1.9, 0.), Vector3(.16, 4., .25))
		_beam(jamb, reveal, Vector3(0., 1.93, .121), Vector3(.102, 4., .04))
		_beam(jamb, cap, Vector3(-side * .079, 1.93, .09), Vector3(.012, 4., .018))
		_beam(jamb, shell, Vector3(0., 1.9, .14), Vector3(.052, 4., .014))
		_beam(jamb, _window_trim, Vector3(0., .44, .15), Vector3(.008, .19, .006))
		_beam(jamb, shell, Vector3(0., .112, .022), Vector3(.217, .31, .297))
		_beam(jamb, cap, Vector3(0., .272, .02), Vector3(.19, .014, .275))
	_build_balustrade(metal)


func _build_balustrade(metal: Shader) -> void:
	# The aft lip occludes the wrists. A narrow reveal under its rolled
	# front edge carries the same illuminated inlay as the window jambs.
	var rail := Node3D.new()
	rail.name = "ObservationBalustrade"
	rail.position = Vector3(0., .852, .64)
	_world_root.add_child(rail)
	var plate := _frame_metal(metal, "0d1621", .91)
	var edge := _frame_metal(metal, "293d4d", .78)
	var recess := _frame_metal(metal, "050b12", .95)
	for mat in [plate, edge, recess]:
		mat.set_shader_parameter("parapet", true)
	_beam(rail, plate, Vector3(0., -.12, 0.), Vector3(6., .48, .15))
	_beam(rail, recess, Vector3(0., .131, .004), Vector3(6., .028, .166))
	_beam(rail, plate, Vector3(0., .151, 0.), Vector3(6., .022, .19))
	var bevel := _beam(rail, edge, Vector3(0., .151, .094), Vector3(6., .022, .008))
	bevel.rotation.x = -JAMB_CANT
	_beam(rail, _window_trim, Vector3(0., .13, .088), Vector3(6., .002, .006))
	for x in [-.84, -.34]:
		var rib := _beam(rail, recess, Vector3(x, .016, .079), Vector3(.045, .22, .014))
		rib.rotation.z = -JAMB_CANT
		_beam(rib, edge, Vector3(.018, 0., .008), Vector3(.003, .22, .003))
	_beam(rail, edge, Vector3(0., .159, -.088), Vector3(6., .009, .011))
	_beam(rail, recess, Vector3(0., .162, .044), Vector3(6., .001, .013))
	_beam(rail, edge, Vector3(0., .163, .082), Vector3(6., .002, .007))


static func _frame_metal(shader: Shader, tint: String, roughness: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("tint", Color(tint))
	mat.set_shader_parameter("rough", roughness)
	return mat


static func _beam(parent: Node3D, mat: Material, at: Vector3, extent: Vector3) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = extent
	mesh.material = mat
	var beam := MeshInstance3D.new()
	beam.mesh = mesh
	beam.position = at
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(beam)
	return beam


# Frame in the camera plane after posing the hull. This accounts for both
# off-centre mesh origins and tall hulls, which a length-only fit would clip.
static func framed_hull(sid: StringName, extent: Vector2, pose: Vector3, lighting: Vector3, env_tex: Texture2D = null) -> Node3D:
	var model := EveShipModel.instantiate(sid, true, true)
	if model == null:
		return null
	var sof := EveSofShip.controller_of(model)
	if sof != null:
		if env_tex != null:
			sof.set_env_map(env_tex, lighting.x)
		sof.set_lighting(lighting.x, lighting.y, lighting.z)
	var holder := Node3D.new()
	holder.name = "Flagship_%s" % sid
	holder.add_child(model)
	model.basis = Basis.from_euler(pose)
	if not model.has_meta(&"sof_canonical_axes"):
		# The legacy model still has its imported rotation on the mesh child.
		var legacy := SHIP_VISUAL_SCRIPT.zero_pose_basis(sid) * SHIP_VISUAL_SCRIPT.mesh_rot_of(sid).inverse()
		model.basis = model.basis * Basis(Vector3.UP, PI) * legacy
	var bounds := _hull_bounds(model, Transform3D.IDENTITY)
	var fit_scale := minf(extent.x / maxf(bounds.size.x, .001), extent.y / maxf(bounds.size.y, .001))
	model.scale *= fit_scale
	model.position = (model.position - bounds.get_center()) * fit_scale
	return holder


static func _hull_bounds(node: Node3D, parent_xf: Transform3D) -> AABB:
	var xf := parent_xf * node.transform
	var box := AABB()
	if node is MeshInstance3D:
		box = xf * (node as MeshInstance3D).get_aabb()
	for child in node.get_children():
		if child is Node3D:
			var part := _hull_bounds(child, xf)
			if part.has_surface():
				box = box.merge(part) if box.has_surface() else part
	return box


func _ensure_flagship(idx: int) -> void:
	if _flagship_root == null:
		return
	if _flagships[idx] == null:
		var sid: StringName = FLAGSHIP_IDS[_roster[idx].id]
		var light := Vector3(.54, .29, .82) if _roster[idx].empire == "amarr" else Vector3(.68, .44, .88)
		# Canonical +Z is the bow. Bind empire nebula env_map for lower-hull cloud reflection
		# and isolate onto LAYER_FLAGSHIP so dorsal gold ridges never clip under bridge lights.
		var hull := framed_hull(sid, Vector2(6.82, 2.77), Vector3(-.088, 1.23, -.19), light, _get_nebula_tex(idx))
		if hull != null:
			_flagship_root.add_child(hull)
			_set_visual_layers_recursive(hull, LAYER_FLAGSHIP, true)
			_flagships[idx] = hull
	for i in _flagships.size():
		if is_instance_valid(_flagships[i]):
			_flagships[i].visible = i == idx


func _commander_dna(idx: int) -> Dictionary:
	match _roster[idx].id:
		KITS.MERCHANT, KITS.MIMIC:
			return preload("res://scripts/starchess/sc_officer_style.gd").new_officer_dna(_roster[idx].id == KITS.MERCHANT)
		KITS.WARP, KITS.MOTHERHIVE:
			# 0: Caldari Fleet Commander — Male Civire Officer in tailored deep navy-slate military jacket & boots.
			var dna := EvePdCatalog.load_preset("res://assets/paperdoll/presets/civiremaleclothing.json").duplicate(true)
			for m in dna.get("modifiers", []):
				if not (m is Dictionary):
					continue
				var md := m as Dictionary
				var p := String(md.get("path", ""))
				if p == "hair/hair_mohawkcut_01":
					md.colors = [[.075, .07, .08, 1.], [.12, .11, .12, 1.], [.24, .23, .24, 1.]]
				elif p == "outer/jacketcm01":
					md["colors"] = [[0.10, 0.16, 0.24, 1.0], [0.28, 0.39, 0.50, 1.0], [0.16, 0.22, 0.29, 1.0]]
					md.erase("color_variation")
				elif p == "topmiddle/shirtcm01":
					md["colors"] = [[0.16, 0.22, 0.30, 1.0], [0.11, 0.15, 0.21, 1.0], [0.25, 0.35, 0.45, 1.0]]
					md.erase("color_variation")
				elif p == "bottomouter/pantscm01":
					md["colors"] = [[0.10, 0.14, 0.19, 1.0], [0.15, 0.20, 0.26, 1.0], [0.08, 0.11, 0.15, 1.0]]
					md.erase("color_variation")
				elif p == "feet/bootscm01":
					md["colors"] = [[0.07, 0.09, 0.12, 1.0], [0.13, 0.17, 0.21, 1.0], [0.05, 0.06, 0.08, 1.0]]
					md.erase("color_variation")
			if _roster[idx].id == KITS.MOTHERHIVE:
				# Same rig, distinct silver stubble and a dark green fleet coat.
				dna.modifiers = dna.modifiers.filter(func(part): return part.path != "hair/hair_mohawkcut_01")
				for part: Dictionary in dna.modifiers:
					match part.path:
						"outer/jacketcm01":
							part.colors = [[.045, .18, .155, 1.], [.33, .45, .38, 1.], [.075, .115, .12, 1.]]
						"beard/fiveoc/v1", "makeup/eyebrows/eyebrows_01":
							part.erase("color_variation")
							part.colors = [[.52, .53, .5, 1.], [.4, .44, .42, 1.], [.62, .67, .65, 1.]]
			return dna
		KITS.TENDER:
			# 1: Gallente Tender Commander — Female Capsuleer in sleek obsidian-viridian flight bodysuit & short bob hair.
			var dna := EvePdCatalog.load_preset("res://assets/paperdoll/presets/custom_aura_female.json").duplicate(true)
			for m in dna.get("modifiers", []):
				if not (m is Dictionary):
					continue
				var md := m as Dictionary
				var p := String(md.get("path", ""))
				if p == "hair/hair_bob_02":
					md.colors = [[.13, .08, .075, 1.], [.22, .12, .095, 1.], [.31, .17, .12, 1.]]
				elif p == "topouter/bodysuitau":
					md.erase("color_variation")
					md["colors"] = [
						[0.08, 0.12, 0.15, 1.0],
						[0.16, 0.44, 0.38, 1.0],
						[0.14, 0.19, 0.23, 1.0],
					]
					md["specular_colors"] = [
						[0.18, 0.25, 0.27, 0.85],
						[0.19, 0.36, 0.32, 0.70],
						[0.17, 0.21, 0.24, 0.80],
					]
			return dna
		KITS.GATE, KITS.EMPRESS:
			# 2: Amarr Stargate Commander — Female Imperial Prelate in crimson & burnished-gold ceremonial robe.
			var dna := EvePdCatalog.load_preset("res://assets/paperdoll/presets/custom_amarr_robe.json").duplicate(true)
			var empress: bool = _roster[idx].id == KITS.EMPRESS
			for part: Dictionary in dna.modifiers:
				if part.path == "outer/robef01":
					if empress:
						part.colors = [[.118, .115, .128, 1.], [.52, .38, .18, 1.], [.21, .11, .10, 1.]]
					else:
						part.colors[1] = [.49, .36, .17, 1.]
					part.specular_colors = [[.07, .07, .08, .24], [.44, .31, .16, .46], [.14, .09, .08, .36]]
					part.cloth = {"normal_blend": .22, "damping": 4.6, "wind_scale": .78, "max_distance": .10}
				elif part.path == "hair/hair_long_01":
					if empress:
						part.path = "hair/hair_braidedbun_01"
						part.colors = [[.09, .07, .065, 1.], [.16, .12, .095, 1.], [.26, .19, .14, 1.]]
					else:
						part.colors = [[.11, .065, .055, 1.], [.16, .085, .06, 1.], [.25, .145, .09, 1.]]
			return dna
		_:
			# 3: Minmatar Command Officer — Weathered dark charcoal-rust tactical jacket over matte slate-charcoal military trousers.
			var dna := EvePdCatalog.load_preset("res://assets/paperdoll/presets/amarrfemaleclothing.json").duplicate(true)
			dna["skin_tone"] = "c8"
			var mods: Array = dna.get("modifiers", [])
			for i in range(mods.size() - 1, -1, -1):
				if not (mods[i] is Dictionary):
					continue
				var md := mods[i] as Dictionary
				var p := String(md.get("path", ""))
				if p == "outer/jacketaf01":
					md["colors"] = [[0.15, 0.12, 0.11, 1.0], [0.09, 0.10, 0.12, 1.0], [0.33, 0.18, 0.12, 1.0]]
					md["specular_colors"] = [[0.14, 0.14, 0.15, 0.85], [0.18, 0.16, 0.15, 0.80], [0.28, 0.20, 0.16, 0.85]]
					md.erase("color_variation")
				elif p == "bottomouter/pantsaf01":
					# Keep authentic full-length pantsaf01 military trousers (no bare-leg skirt swap!).
					md["colors"] = [[0.09, 0.10, 0.12, 1.0], [0.14, 0.14, 0.16, 1.0], [0.06, 0.07, 0.08, 1.0]]
					md["specular_colors"] = [[0.13, 0.14, 0.16, 0.80], [0.18, 0.16, 0.15, 0.75], [0.10, 0.11, 0.12, 0.80]]
					md.erase("color_variation")
				elif p == "topmiddle/shirtaf01":
					md["colors"] = [[0.10, 0.11, 0.13, 1.0], [0.22, 0.13, 0.10, 1.0], [0.08, 0.09, 0.10, 1.0]]
					md["specular_colors"] = [[0.12, 0.13, 0.14, 0.80], [0.20, 0.15, 0.13, 0.80], [0.12, 0.12, 0.13, 0.80]]
					md.erase("color_variation")
				elif p == "feet/bootsaf01":
					md["colors"] = [[0.07, 0.07, 0.08, 1.0], [0.22, 0.13, 0.10, 1.0], [0.13, 0.14, 0.16, 1.0]]
					md["specular_colors"] = [[0.18, 0.18, 0.20, 0.85], [0.24, 0.18, 0.14, 0.85], [0.16, 0.17, 0.19, 0.85]]
					md.erase("color_variation")
				elif p == "hair/hair_braidedbun_01":
					md["colors"] = [[0.12, 0.10, 0.09, 1.0], [0.16, 0.12, 0.10, 1.0], [0.20, 0.14, 0.11, 1.0]]
			return dna


func _spawn_commander(idx: int) -> void:
	if _world_root == null or idx < 0 or idx >= _roster.size() or is_instance_valid(_chars[idx]):
		return
	var ch := EvePdCharacter.new()
	ch.name = "Commander_%d" % idx
	ch.atlas_size = Vector2i(1024, 512)
	ch.mask_size = Vector2i(512, 256)
	ch.position = CHAR_ANCHOR
	if _roster[idx].id in [KITS.TENDER,KITS.MIMIC]:
		# The flight suit's soles sit above the rig origin.
		ch.position.y -= .016
	ch.rotation.y = _base_char_yaw(idx)
	ch.visible = (idx == _active_idx)
	ch.set_cloth_enabled(idx == _active_idx)
	ch.set_wind(Vector3(0.58, 0.0, 0.22), 0.34)
	_world_root.add_child(ch)
	_chars[idx] = ch
	ch.rebuilt.connect(_on_character_rebuilt.bind(idx))
	var dna := _commander_dna(idx)
	if not dna.is_empty():
		ch.load_dna(dna)


func _spawn_commanders() -> void:
	for i in _roster.size():
		_spawn_commander(i)


func _base_char_yaw(idx: int) -> float:
	match _roster[idx].id:
		KITS.WARP: return .46
		KITS.TENDER: return -.40
		KITS.GATE: return -.41
		KITS.MOTHERHIVE: return -.45
		KITS.EMPRESS: return -.46
		KITS.MERCHANT: return .39
		KITS.MIMIC: return -.38
		_: return .48


# Portrait baking can span several frames. Isolate officers by camera mask so
# a new portrait never replaces the active officer in the observation deck.
func _sync_visibility() -> void:
	_cam.cull_mask = LAYER_DECK_SPACE | LAYER_FLAGSHIP | (FIRST_OFFICER_LAYER << _active_idx)
	for i in _chars.size():
		var ch := _chars[i]
		if is_instance_valid(ch):
			ch.visible = _char_ready[i] and (i == _active_idx or i == _baking)


func _on_character_rebuilt(idx: int) -> void:
	if idx < 0 or idx >= _chars.size() or not is_instance_valid(_chars[idx]):
		return
	_char_ready[idx] = true
	var ch := _chars[idx]
	_set_visual_layers_recursive(ch, FIRST_OFFICER_LAYER << idx)
	_light_officer_materials(ch)
	if cached_portraits[idx] == null:
		_queue_thumbnail_bake(idx)
	_apply_officer_pose(ch, idx, 0.0)
	ch.reset_cloth()
	for s in 8:
		ch.step_cloth_manual(1.0 / 60.0)
	ch.visible = (idx == _active_idx)
	ch.set_cloth_enabled(idx == _active_idx)
	queue_redraw()


# Small seamless relief maps for outfits that ship with just the atlas normal.
# Mip filtering keeps the detail stable between full height and headshots.
static func _surface_relief(skin: bool) -> Texture2D:
	var noise := FastNoiseLite.new()
	if skin:
		noise.noise_type = FastNoiseLite.TYPE_CELLULAR
		noise.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
		noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
		noise.frequency = .145
		noise.fractal_octaves = 3
		var pore := noise.get_seamless_image(128, 128)
		var fine := FastNoiseLite.new()
		fine.frequency = .28
		fine.fractal_octaves = 2
		var grain := fine.get_seamless_image(128, 128)
		for y in 128:
			for x in 128:
				var h := .52 - pore.get_pixel(x, y).r * .34 + (grain.get_pixel(x, y).r - .5) * .22
				pore.set_pixel(x, y, Color(h, h, h))
		pore.bump_map_to_normal_map(2.1)
		pore.convert(Image.FORMAT_RGBA8)
		pore.generate_mipmaps()
		return ImageTexture.create_from_image(pore)
	noise.frequency = .28
	noise.fractal_octaves = 2
	var tile := noise.get_seamless_image(128, 128)
	for y in 128:
		for x in 128:
			var warp := sin(x * TAU / 4.)
			var weft := cos(y * TAU / 4.)
			var twill := .5 + .5 * sin((x + y) * TAU / 6.)
			var h := .36 + lerpf(warp, weft, twill) * .26 + tile.get_pixel(x, y).r * .30
			tile.set_pixel(x, y, Color(h, h, h))
	tile.bump_map_to_normal_map(2.35)
	tile.convert(Image.FORMAT_RGBA8)
	tile.generate_mipmaps()
	return ImageTexture.create_from_image(tile)


func _light_officer_materials(ch: EvePdCharacter) -> void:
	# Use stage-local shader variants. Keep the shared PaperDoll resources and
	# the cloth controller's original material references intact.
	if _avatar_shader == null:
		_skin_detail = _surface_relief(true)
		_weave_detail = _surface_relief(false)
		var source := EvePdCharacter.SHADER_AVATAR.code
		# Apply tailoring after the PaperDoll cloth simulation and before lighting.
		source = source.replace("void vertex()", CUFF_SPACE + "void vertex()")
		source = source.insert(source.find("DIFFUSE_LIGHT +="), WINDOW_ATTENUATION)
		source = source.insert(source.rfind("}"), GRAZING_LIGHT)
		var vertex_end := source.rfind("}", source.find("vec2 dir_to_eq"))
		var output := "EMISSION = emission;"
		_avatar_shader = Shader.new()
		source = source.insert(vertex_end, CUFF_VERTEX)
		_avatar_shader.code = source.replace(output, output + BRIDGE_SHADING)
		_robe_shader = Shader.new()
		source = source.insert(source.find("vec2 nxy ="), ROBE_TRIM)
		_robe_shader.code = source.replace("cull_back", "cull_disabled").replace(
				output, output + BRIDGE_SHADING + ROBE_SHADING)
		for hair: Shader in [EvePdCharacter.SHADER_HAIR_OPAQUE, EvePdCharacter.SHADER_HAIR_TRANS]:
			var lit := Shader.new()
			lit.code = hair.code.insert(hair.code.rfind("}"), HAIR_RIM)
			lit.code = lit.code.replace("DIFFUSE_LIGHT +=", """
	if (on_deck > 0.5 && LIGHT_IS_DIRECTIONAL) {
		lc *= 0.62;
	}
	DIFFUSE_LIGHT +=""")
			lit.code = lit.code.replace("void fragment() {", """
uniform vec4 hair_sun : source_color;
varying float on_deck;
void fragment() {
	on_deck = float((CAMERA_VISIBLE_LAYERS & 1u) != 0u);
""")
			_hair_shaders[hair] = lit
	var cuffs: Array[MeshInstance3D] = []
	_cuff_meshes[ch] = cuffs
	var neck: Array[MeshInstance3D] = []
	_neck_meshes[ch] = neck
	for mesh: MeshInstance3D in ch.find_children("*", "MeshInstance3D", true, false):
		var part: String = mesh.get_meta(&"pd_part", "")
		if part.begins_with("outer/") or part.begins_with("hands/") or part == "topouter/bodysuitau":
			cuffs.append(mesh)
		elif part.begins_with("head/") or part == "topinner/torso_nude":
			neck.append(mesh)
		elif part == "bottomouter/pantscm01":
			mesh.set_instance_shader_parameter(&"trouser_front", true)
		for surface in mesh.get_surface_override_material_count():
			var mat := mesh.get_surface_override_material(surface) as ShaderMaterial
			while mat != null:
				if mat.shader == EvePdCharacter.SHADER_AVATAR:
					mat.shader = _robe_shader if part == "outer/robef01" else _avatar_shader
					var skin := bool(mat.get_shader_parameter("is_skin"))
					mat.set_shader_parameter("normal_detail_tex", _skin_detail if skin else _weave_detail)
					mat.set_shader_parameter("normal_detail_tiling", 24.0 if skin else 34.0)
					mat.set_shader_parameter("has_normal_detail", true)
					mat.set_shader_parameter("normal_detail_strength", .74 if skin else 1.18)
					mat.set_shader_parameter("spec_curve", Vector4(4.5, 18., .11, 4.0) if skin else Vector4(0., 12., .02, 2.0))
					if part.begins_with("hands/"):
						# The hand mesh reaches into the sleeve. Keep the wrist
						# continuous even through the opening of the flared robe.
						mat.set_shader_parameter("cut_mask_influence", 0.)
				elif _hair_shaders.has(mat.shader):
					mat.shader = _hair_shaders[mat.shader]
					mat.set_shader_parameter("hair_sun", Color("ffdcb0"))
					# Cool strand reflection over a darker, less translucent root.
					mat.set_shader_parameter("hair_params", Vector4(.25, 1., .115, 0.))
					mat.set_shader_parameter("hair_spec_color1", Color("b1c5dc"))
					mat.set_shader_parameter("hair_spec_color2", Color("ca9773"))
				if mat.shader != EvePdCharacter.SHADER_GLASS:
					mat.set_shader_parameter("ambient_intensity", .08)
				mat.set_shader_parameter("direct_intensity", 1.08 if part.begins_with("hands/") else 1.25)
				mat = mat.next_pass as ShaderMaterial


func _studio_owns_pose(idx: int) -> bool:
	# Include the initial cloth settling. A failed readback must still
	# return the officer to the bridge when the studio releases the rig.
	return _baking == idx or _thumb_queue.has(idx)


func _queue_thumbnail_bake(idx: int) -> void:
	if not _thumb_queue.has(idx):
		_thumb_queue.append(idx)
	if not _thumb_busy:
		_process_thumbnail_queue()


func _process_thumbnail_queue() -> void:
	if _thumb_busy or not is_inside_tree():
		return
	_thumb_busy = true
	await get_tree().process_frame
	if not is_inside_tree():
		_thumb_busy = false
		return
	if _thumb_vp == null:
		_thumb_vp = SubViewport.new()
		_thumb_vp.name = "PortraitBakeVP"
		_thumb_vp.world_3d = _shared_world
		_thumb_vp.transparent_bg = true
		_thumb_vp.msaa_3d = _vp.msaa_3d
		_thumb_vp.size = Vector2i(256, 256)
		_thumb_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(_thumb_vp)
		_thumb_cam = Camera3D.new()
		_thumb_cam.fov = 21.5
		_thumb_cam.near = 0.08
		_thumb_cam.far = 14.0
		_thumb_cam.cull_mask = LAYER_PORTRAIT_BG
		_thumb_vp.add_child(_thumb_cam)
		# Match the bridge's exact cool-blue left / warm-amber right Chiaroscuro split.
		var officers := FIRST_OFFICER_LAYER * ((1 << _roster.size()) - 1)
		_rail_rim = _officer_fill(Vector3.ZERO, Color("ffcf94"), 6.2, officers, true)
		_rail_fill = _officer_fill(Vector3.ZERO, Color("4ea6ea"), 1.35, officers, true)
		_rail_key = _officer_fill(Vector3.ZERO, Color("ffdfb8"), 1.08, officers, true)

	while not _thumb_queue.is_empty() and is_inside_tree():
		var idx: int = _thumb_queue.pop_front()
		if idx < 0 or idx >= _chars.size() or not _char_ready[idx] or not is_instance_valid(_chars[idx]):
			continue
		_baking = idx
		_thumb_cam.cull_mask = LAYER_PORTRAIT_BG | (FIRST_OFFICER_LAYER << idx)
		_sync_visibility()
		var ch := _chars[idx]
		_apply_officer_pose(ch, idx, 0.0)
		var is_male := ch.gender == "male"
		var target_y := 1.66 if is_male else 1.56
		if _portrait_bg_mat != null:
			_portrait_bg_mat.set_shader_parameter("accent_color", empire_accent(_roster[idx].empire))
		_thumb_cam.fov = 21.5
		_thumb_cam.position = ch.position + Vector3(.24, target_y + .025, 1.52)
		_thumb_cam.look_at(ch.position + Vector3(0.0, target_y, 0.0), Vector3.UP)
		_thumb_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		await get_tree().process_frame
		if not is_inside_tree():
			break
		await get_tree().process_frame
		if not is_inside_tree():
			break
		await RenderingServer.frame_post_draw
		if not is_inside_tree() or not is_instance_valid(_thumb_vp):
			break
		_thumb_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		var img := _thumb_vp.get_texture().get_image()
		if img != null and not img.is_empty() and img.get_used_rect().has_area():
			img.generate_mipmaps()
			SURFACE_BASE.commander_portraits[idx] = ImageTexture.create_from_image(img)

		# Preserve the shared portrait above. Orbit the cutout camera around
		# the posed head independently of the live stage and its lights.
		var sk := ch.get_skeleton()
		var head := _bone_world_pos(sk, sk.global_transform, "Head", ch.position + Vector3.UP * target_y)
		var fallback := head + Vector3(0., .075, .08)
		var left := _bone_world_pos(sk, sk.global_transform, "fj_eyeballLeft", fallback)
		var right := _bone_world_pos(sk, sk.global_transform, "fj_eyeballRight", fallback)
		var eyes := (left + right) * .5
		var profile: Dictionary = RAIL_PROFILES[_roster[idx].id]
		_thumb_cam.cull_mask = LAYER_PORTRAIT_LIGHTS | (FIRST_OFFICER_LAYER << idx)
		var span := float(profile.crown) / (RAIL_EYE_Y - RAIL_CROWN_Y)
		_thumb_cam.fov = rad_to_deg(2. * atan(.5 * span / RAIL_DISTANCE))
		var orbit: Vector3 = profile.orbit * (PI / 180.)
		var lens := Basis.from_euler(Vector3(-orbit.y, orbit.x, orbit.z))
		var center := eyes + lens.x * float(profile.offset) + lens.y * (span * (RAIL_EYE_Y - .5))
		_thumb_cam.global_transform = Transform3D(lens, center + lens.z * RAIL_DISTANCE)
		# Orbit about the eyes with the lens, including each profile's roll.
		# Camera space +X is screen right and -Z is behind the sitter.
		_rail_rim.global_position = eyes + lens * Vector3(.84, .36, -.78)
		_rail_fill.global_position = eyes + lens * Vector3(-.92, .20, -.26)
		_rail_key.global_position = eyes + lens * Vector3(.80, .34, .66)
		if _rail_shoulder == null:
			var mask := FIRST_OFFICER_LAYER * ((1 << _roster.size()) - 1)
			_rail_shoulder = _officer_fill(Vector3.ZERO, Color("ffd49e"), 2.05, mask, true, .96)
		_rail_shoulder.global_position = center + lens * Vector3(.52, .14, -.34)
		_thumb_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		if not is_inside_tree() or not is_instance_valid(_thumb_vp):
			break
		img = _thumb_vp.get_texture().get_image()
		if img != null and not img.is_empty() and img.get_used_rect().has_area():
			# Contrast pivots at half grey. Lift the toe without changing alpha.
			img.adjust_bcs(profile.gain, 1. - profile.black / 127.5, 1.)
			img.generate_mipmaps()
			cached_portraits[idx] = ImageTexture.create_from_image(img)
		_baking = -1
		# Both cameras have read the portrait pose. Restore the live bind
		# before the next stage draw, even if selection changed mid-bake.
		_apply_officer_pose(ch, idx, _time)
		ch.reset_cloth()
		_sync_visibility()
		portraits_updated.emit()
	_thumb_busy = false


func set_commander(idx: int, locked: bool, dir := 1.0, accent := Color("68b5d6")) -> void:
	if idx < 0 or idx >= _roster.size():
		return
	if not is_instance_valid(_chars[idx]):
		_spawn_commander(idx)
	var previous := _active_idx
	_active_idx = idx
	_locked = locked
	if previous != idx:
		_swap_reveal = 0.0
		_nebula_blend = 0.0
		_cam_yaw = .068 - .009 * clampf(dir, -1.0, 1.0)
		_cam_dist = STAGE_DISTANCE + .12
		_ensure_flagship(_active_idx)
		if _nebula_mat != null:
			_nebula_mat.set_shader_parameter("nebula_prev", _get_nebula_tex(previous))
			_nebula_mat.set_shader_parameter("nebula_curr", _get_nebula_tex(_active_idx))
			_nebula_mat.set_shader_parameter("blend_t", 0.0)
		if _cam != null:
			_sync_visibility()
			if is_instance_valid(_chars[previous]):
				_chars[previous].set_cloth_enabled(false)
			var officer := _chars[idx]
			officer.set_cloth_enabled(true)
			if _char_ready[idx]:
				_apply_officer_pose(officer, idx, _time)
				officer.reset_cloth()
				for s in 4:
					officer.step_cloth_manual(1.0 / 60.0)
	_cam_yaw_target = .072 if locked else .068
	_cam_dist_target = STAGE_DISTANCE if locked else STAGE_DISTANCE + .065
	if _window_trim != null:
		_window_trim.set_shader_parameter("trim", accent.lerp(Color("a7d6f4"), .62))
	if _nebula_mat != null:
		_nebula_mat.set_shader_parameter("accent_color", accent)


func _process(delta: float) -> void:
	if _vp == null:
		return
	_time += delta
	_swap_reveal = minf(1.0, _swap_reveal + delta / 0.30)
	_nebula_blend = minf(1.0, _nebula_blend + delta / 0.36)
	var follow := 1.0 - exp(-10.5 * delta)
	_cam_yaw = lerpf(_cam_yaw, _cam_yaw_target + sin(_time * 0.36) * 0.003, follow)
	_cam_dist = lerpf(_cam_dist, _cam_dist_target, follow)
	_sync_camera()

	if _nebula_mat != null:
		_nebula_mat.set_shader_parameter("blend_t", _nebula_blend)
		_nebula_mat.set_shader_parameter("time_sec", _time)

	if _flagship_root != null:
		var swap_glide := pow(clampf(1.0 - _swap_reveal, 0.0, 1.0), 3.0) * -0.55
		_flagship_root.position = FLAGSHIP_ANCHOR + Vector3(
			sin(_time * 0.21) * 0.24 + swap_glide,
			sin(_time * 0.31 + 1.1) * 0.16,
			cos(_time * 0.18) * 0.22
		)
		_flagship_root.rotation = Vector3(
			sin(_time * 0.24 + 0.4) * 0.012,
			sin(_time * 0.16) * 0.018,
			cos(_time * 0.27) * 0.014
		)

	if is_active_ready():
		var active_ch := _chars[_active_idx]
		if is_instance_valid(active_ch):
			_apply_officer_pose(active_ch, _active_idx, _time)
	queue_redraw()


func _sync_camera() -> void:
	if _cam_rig == null or _cam == null:
		return
	# Civire eyes are ten centimetres above the female rig. Ease the lens
	# back for their broader shoulders while holding the crown and berth.
	var tall: bool = _roster[_active_idx].id in [KITS.WARP, KITS.MOTHERHIVE, KITS.MERCHANT]
	var pivot_x := -.328 if _base_char_yaw(_active_idx) > 0. else -.269
	_cam_rig.position = Vector3(pivot_x, 1.326 if tall else 1.260, 0.)
	_cam_rig.rotation = Vector3(-.018, _cam_yaw, 0.)
	_cam.position = Vector3(0., 0., _cam_dist + (.32 if tall else 0.))
	var sun_pixel := _cam.unproject_position(_cam.global_position + SUN_DIR)
	var sun_uv := sun_pixel / Vector2(_vp.size)
	_nebula_mat.set_shader_parameter("sun_uv", sun_uv)
	_glass_mat.set_shader_parameter("sun_uv", sun_uv)
	_air_mat.set_shader_parameter("sun_uv", sun_uv)


static func _bone_world_pos(sk: Skeleton3D, sk_xf: Transform3D, bone_name: String, fallback: Vector3) -> Vector3:
	var bi := sk.find_bone(bone_name)
	if bi < 0:
		return fallback
	return sk_xf * sk.get_bone_global_pose(bi).origin


## Pose from the rest transforms to avoid drift across swaps.
func _apply_officer_pose(ch: EvePdCharacter, idx: int, t: float) -> void:
	var sk := ch.get_skeleton()
	if not is_instance_valid(sk):
		return
	var breath := sin(t * 1.18 + float(idx) * 0.9)
	var sway := sin(t * 0.54 + float(idx) * 1.3)
	var id: String = _roster[idx].id
	var lock_turn := .034 if _locked else 0.
	var glance := sin(t * .42) * .018 + lock_turn
	var studio := _studio_owns_pose(idx)
	var lead := "Right" if ch.rotation.y < 0. else "Left"
	var trail := "Left" if lead == "Right" else "Right"
	var side := 1. if lead == "Right" else -1.
	var robe := id in [KITS.GATE, KITS.EMPRESS]
	var yaw := (-.065 if studio else -.139) * side
	var turn := .11 - ch.rotation.y - .82 * yaw + glance
	var bearing: Vector3 = RAIL_PROFILES[id].head * (PI / 180.)
	if studio:
		_pose_stance(sk, yaw, .062 * side, turn + bearing.y, breath, sway, bearing, .009 if robe else .038)
		_pose_arm(sk, trail, Vector3(.49, .25, .47), 23., .30, .72, HandPose.REST)
		match id:
			KITS.WARP, KITS.MERCHANT:
				_pose_arm(sk, lead, Vector3(.32, -.47, .25), 91., .24, .77, HandPose.PORTRAIT)
			KITS.TENDER, KITS.MIMIC:
				_pose_arm(sk, lead, Vector3(.39, -.46, .34), 95., .20, .72, HandPose.PORTRAIT)
			KITS.GATE:
				_pose_arm(sk, lead, Vector3(.40, -.44, .38), 94., .32, .76, HandPose.PORTRAIT)
			KITS.COMMAND:
				_pose_arm(sk, lead, Vector3(.29, -.51, .32), 86., .13, .72, HandPose.PORTRAIT)
			KITS.MOTHERHIVE:
				_pose_arm(sk, lead, Vector3(.35, -.43, .38), 103., .28, .78, HandPose.PORTRAIT)
			KITS.EMPRESS:
				_pose_arm(sk, lead, Vector3(.39, -.56, .37), 95., -.275, .80, HandPose.PORTRAIT)
	else:
		# Parade rest. Draw the near elbow back and turn both forearms
		# behind the waist. The heavier jacket needs more drop at the shoulder.
		bearing.x -= .026
		bearing.z *= .6
		_pose_stance(sk, yaw, .045 * side, turn + bearing.y, breath, sway, bearing, .009 if robe else .038)
		var jacket := ch.gender == "male"
		_pose_arm(sk, trail, Vector3(.79 if jacket else .61, .66, 1.47), 62., .20, .70, HandPose.COMMAND)
		_pose_arm(sk, lead, Vector3(.31, .48, 1.58), 49., .24, .68, HandPose.COMMAND)
	_sync_cuffs(ch, sk, .001 if robe or id in [KITS.TENDER,KITS.MIMIC] else .015)
	var chin := _bone_world_pos(sk, Transform3D.IDENTITY, "fj_chin_group", Vector3.ZERO)
	for mesh: MeshInstance3D in _neck_meshes[ch]:
		mesh.set_instance_shader_parameter(&"chin", chin)


func _sync_cuffs(ch: EvePdCharacter, sk: Skeleton3D, offset: float) -> void:
	# Both PaperDoll rigs skin in skeleton space. Pass the opening planes and
	# elbow pivots to the garment and hands without making another material per pose.
	for side in ["Left", "Right"]:
		var hand := sk.find_bone(side + "Hand")
		var elbow := sk.find_bone(side + "ForeArm")
		if hand < 0 or elbow < 0:
			continue
		var elbow_pos := sk.get_bone_global_pose(elbow).origin
		var wrist := sk.get_bone_global_pose(hand).origin
		var axis := elbow_pos.direction_to(wrist)
		for mesh: MeshInstance3D in _cuff_meshes[ch]:
			mesh.set_instance_shader_parameter(&"wrist_l" if side == "Left" else &"wrist_r", wrist + axis * offset)
			mesh.set_instance_shader_parameter(&"elbow_l" if side == "Left" else &"elbow_r", elbow_pos)
			mesh.set_instance_shader_parameter(&"axis_l" if side == "Left" else &"axis_r", axis)


static func _pose_stance(sk: Skeleton3D, yaw: float, roll: float, turn: float, breath: float,
		sway: float, bearing: Vector3, spread := .035) -> void:
	# Translate the pelvis over the planted leg. Compensate the slant at the
	# thighs, then counter-rotate the shoulder line independently of the chin.
	var hips := sk.find_bone("Hips")
	if hips >= 0:
		sk.set_bone_pose_position(hips, sk.get_bone_rest(hips).origin + Vector3(.78 * roll, -.001, 0.))
	_set_bone_euler(sk, "Hips", Vector3(0., yaw + .009 * sway, roll))
	_set_bone_euler(sk, "LeftUpLeg", Vector3(-1.7 * spread if roll < 0. else 0., spread, spread - 1.8 * roll))
	_set_bone_euler(sk, "RightUpLeg", Vector3(-1.7 * spread if roll > 0. else 0., -spread, -spread - 1.8 * roll))
	_set_bone_euler(sk, "Spine", Vector3(-.014 + breath * .006, 0., -.60 * roll))
	_set_bone_euler(sk, "Spine2", Vector3(-.016 + breath * .008, -.18 * yaw, -.65 * roll))
	_set_bone_euler(sk, "Neck", Vector3(.012, turn * .34, 0.))
	_set_bone_euler(sk, "Head", Vector3(.009 + breath * .005 + bearing.x, turn * .66, .38 * roll + bearing.z))
	_set_bone_delta(sk, "LeftShoulder", Vector3.BACK, -.08 - .75 * roll + breath * .004)
	_set_bone_delta(sk, "RightShoulder", Vector3.BACK, .08 - .75 * roll - breath * .004)


# Upper arm controls are drop, backswing and inward twist. Rotate about the
# bind axis before lowering so the elbow hinges in the plane of the gesture.
static func _pose_arm(sk: Skeleton3D, side: String, upper: Vector3, bend_degrees: float,
		roll: float, curl: float, gesture: HandPose) -> void:
	var arm := sk.find_bone(side + "Arm")
	var forearm := sk.find_bone(side + "ForeArm")
	if arm < 0 or forearm < 0:
		return
	var mirror := 1. if side == "Left" else -1.
	var axis := sk.get_bone_global_rest(arm).basis.x.normalized()
	var swing := Quaternion(Vector3.RIGHT, upper.y) * Quaternion(Vector3.BACK, -mirror * upper.x)
	_apply_bone_quat(sk, side + "Arm", swing * Quaternion(axis, upper.z))
	# This roll bone skins the first quarter of the sleeve. Release most
	# of the internal rotation here to keep the shoulder seam in place.
	var release := -.74 * upper.z if gesture == HandPose.COMMAND else 0.
	_set_bone_local_euler(sk, side + "Arm_Roll1", Vector3(release, 0., 0.))
	# Both rigs start with a flexed elbow. Positive local Z extends it.
	var bind_bend := axis.angle_to(sk.get_bone_global_rest(forearm).basis.x)
	_set_bone_local_euler(sk, side + "ForeArm", Vector3(0., 0., bind_bend - deg_to_rad(bend_degrees)))
	_pose_natural_hand(sk, side, curl, roll, gesture)


# Distribute pronation up the forearm instead of hinging at the cuff. The
# rig's mirrored bind axes let both hands use the same local rotations.
static func _pose_natural_hand(sk: Skeleton3D, side: String, curl: float, roll: float, gesture: HandPose) -> void:
	_set_bone_local_euler(sk, side + "ForeArm_Roll2", Vector3(roll * .48, 0., 0.))
	_set_bone_local_euler(sk, side + "ForeArm_Roll1", Vector3(roll * .78, 0., 0.))
	var hand := side + "Hand"
	var wrist := Vector3(roll, -.065, -.14)
	var thumb := Vector3(.16, -.23, -.19 * curl)
	if gesture == HandPose.PORTRAIT:
		wrist = Vector3(roll, -.60 if side == "Left" else -.51, -.31)
		thumb = Vector3(.22, -.16, .39)
	elif gesture == HandPose.COMMAND:
		wrist = Vector3(roll, -.09, -.08)
		thumb = Vector3(.15, -.17, -.22 * curl)
	_set_bone_local_euler(sk, hand, wrist)
	_set_bone_local_euler(sk, hand + "Thumb1", thumb)
	_set_bone_local_euler(sk, hand + "Thumb2", Vector3(0., 0., -.32 * curl))
	_set_bone_local_euler(sk, hand + "Thumb3", Vector3(0., 0., -.24 * curl))
	const FINGERS := ["Index", "Middle", "Ring", "Pinky"]
	# Resting fingers curl progressively from index to little finger.
	const FLEX := [Vector3(.16, .36, .18), Vector3(.23, .48, .24),
			Vector3(.34, .68, .33), Vector3(.42, .79, .42)]
	const PORTRAIT_FAN := [-.29, -.08, .18, .44]
	for fi in FINGERS.size():
		var knuckle: String = hand + FINGERS[fi]
		var bend: Vector3 = FLEX[fi] * curl
		var fan := (float(fi) - 1.5) * .022
		if gesture == HandPose.PORTRAIT:
			fan = PORTRAIT_FAN[fi]
		_set_bone_local_euler(sk, knuckle + "1", Vector3(0., fan, -bend.x))
		_set_bone_local_euler(sk, knuckle + "2", Vector3(0., 0., -bend.y))
		_set_bone_local_euler(sk, knuckle + "3", Vector3(0., 0., -bend.z))


static func _set_bone_local_euler(sk: Skeleton3D, bone_name: String, local_euler: Vector3) -> void:
	var bi := sk.find_bone(bone_name)
	if bi < 0:
		return
	var l_rest := sk.get_bone_rest(bi).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(bi, (l_rest * Quaternion.from_euler(local_euler)).normalized())


static func _set_bone_delta(sk: Skeleton3D, bone_name: String, axis_char: Vector3, angle_rad: float) -> void:
	_apply_bone_quat(sk, bone_name, Quaternion(axis_char.normalized(), angle_rad))


static func _set_bone_euler(sk: Skeleton3D, bone_name: String, euler_rad: Vector3) -> void:
	_apply_bone_quat(sk, bone_name, Quaternion.from_euler(euler_rad))


static func _apply_bone_quat(sk: Skeleton3D, bone_name: String, delta_q: Quaternion) -> void:
	var bi := sk.find_bone(bone_name)
	if bi < 0:
		return
	var pbi := sk.get_bone_parent(bi)
	var g_rest := sk.get_bone_global_rest(bi).basis.get_rotation_quaternion()
	var p_rest := sk.get_bone_global_rest(pbi).basis.get_rotation_quaternion() if pbi >= 0 else Quaternion.IDENTITY
	sk.set_bone_pose_rotation(bi, (p_rest.inverse() * delta_q * g_rest).normalized())


func is_active_ready() -> bool:
	return _active_idx >= 0 and _active_idx < _char_ready.size() and _char_ready[_active_idx]


## 加载幕布进度：每位指挥官的 3D 重建与头像烘焙各算一步，当前旗舰算一步。
func entry_progress() -> float:
	if _vp == null:
		return 0.0
	var total := _roster.size() * 2 + 1
	var done := 0
	for i in _roster.size():
		if _char_ready[i]:
			done += 1
		if cached_portraits[i] != null:
			done += 1
	if _flagships.size() > _active_idx and is_instance_valid(_flagships[_active_idx]):
		done += 1
	return clampf(float(done) / float(total), 0.0, 1.0)


func is_stage_ready() -> bool:
	if _vp == null or _flagships.size() <= _active_idx or not is_instance_valid(_flagships[_active_idx]):
		return false
	for i in _roster.size():
		if not _char_ready[i] or cached_portraits[i] == null:
			return false
	return true


func _draw() -> void:
	# Always ground the canvas with the cold space sky behind the lobby so frame-0 / headless never flashes black.
	if FALLBACK_SKY != null:
		draw_texture_rect(FALLBACK_SKY, Rect2(Vector2.ZERO, size), false, Color(0.50, 0.58, 0.68, 1.0))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.010, 0.017, 0.030, 0.66), true)
	if _vp == null or not is_active_ready() or _studio_owns_pose(_active_idx) or stage_reveal <= 0.002:
		return
	var tex := _vp.get_texture()
	if tex == null:
		return
	draw_texture_rect(tex, Rect2(Vector2.ZERO, size), false, Color(1.0, 1.0, 1.0, clampf(stage_reveal, 0.0, 1.0)))
