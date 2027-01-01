shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

// Values match Pass in sc_trigger_fx. Time and normalized phase are both
// presentation-clock inputs so the entire pass freezes at speed zero.
const int CLAMP = 0;
const int WAVE = 1;
const int GANTRY = 2;
const int PLATE = 3;
const int LIDAR = 4;
const int DOME = 6;
const int SPARK = 7;
const int DISC = 8;
const int LANCE = 9;
const int PILLAR = 10;
const int FLARE = 11;
const int EMBER = 12;
const int CANOPY = 13;
const int AMARR = 1;
const int CALDARI = 2;
const int GALLENTE = 3;
const int MINMATAR = 4;
uniform int optic = 0;
uniform int empire = 0;
uniform vec3 ink : source_color;
uniform vec3 trim : source_color;
uniform vec3 accent : source_color;
uniform float age = 0.0;
uniform float energy = 1.0;
// Premultiplied blend: keep most of the layer additive, but let dense cores
// occlude part of the bright nebula so their hue survives instead of clipping.
uniform float solidity = 0.55;
uniform float phase = 0.0;
uniform float spin = 1.0;
uniform int rank = 0;
uniform bool harmonic = false;
uniform bool welding = false;
uniform bool casting = false;
uniform bool combat = false;
uniform vec3 origin = vec3(0.0);
uniform float radius = 1.0;
uniform float sweep = 0.0;
uniform vec3 impact_dir = vec3(0.0);
uniform vec3 incoming_dir = vec3(0.0);
uniform vec3 shell_ratio = vec3(1.0);

varying vec3 local_hit;
varying vec3 surface_normal;
varying flat float sparkle;
varying flat float tint;

float bell(float x) {
	return exp(-x * x);
}

float hash21(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float field(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f *= f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	mat2 octave = mat2(vec2(1.64, 1.23), vec2(-1.23, 1.64));
	float v = 0.56 * field(p);
	p = octave * p + 7.1;
	return v + 0.29 * field(p) + 0.15 * field(octave * p + 3.7);
}

// DRYDOCK

// Each quadrant is a jaw with a recessed track, a stepped lip and a pair
// of end stops. Folding into a quadrant keeps the four gantry mounts axial.
vec3 clamp_light(vec2 p) {
	float d = length(p) - 0.86;
	float px = clamp(fwidth(d), 0.002, 0.024);
	float a = atan(abs(p.y), max(abs(p.x), 0.00001));
	float arc = min(a, 0.5 * PI - a);
	bool outer = spin > 0.0;
	float side = outer ? 1.0 : -1.0;
	float stop = outer ? 0.65 : 0.48;
	float edge = stop - arc - max(d * side, 0.0) * 0.72;
	float jaw = smoothstep(-px, px, edge);
	float rail = bell(d / max(0.0045, px * 0.68));
	float shoulder = smoothstep(0.28, 0.32, arc);
	float lip = d * side - 0.064 + 0.025 * shoulder;
	float casing = smoothstep(-px, px, d * side) * (1.0 - smoothstep(-px, px, lip));
	float bevel = bell(lip / max(0.003, px * 0.64));
	float latch = bell((edge - 0.032) / max(0.012, px)) + 0.62 * bell(edge / max(0.008, px));
	float ticks = bell((fract(arc * 20.0 + 0.5) - 0.5) / max(0.091, px * 13.0));
	float travel = bell((arc - fract(age * 1.62) * 0.86) * 17.0);
	vec3 light = ink * (0.85 * rail + 0.25 * bevel + 0.16 * bell(d * 29.0));
	light += ink * casing * (0.065 + 0.36 * ticks + 0.31 * travel);
	light += trim * (travel + 0.48 * bell(arc * 16.0)) * rail;
	light += accent * latch * bell(lip * 18.0);
	return light * jaw;
}

// The quad follows the 3D boom. Its phase measures the weld height from
// the bottom of that boom, so both carriage shoes travel with the laser.
vec3 gantry_light(vec2 uv) {
	float x = abs(uv.x - 0.5);
	float h = 1.0 - uv.y;
	float d = h - phase;
	float width = clamp(fwidth(uv.x) * 0.64, 0.025, 0.14);
	float core = bell(x / width);
	float gate = smoothstep(0.0, 0.09, min(h, 1.0 - h));
	float feed = bell((fract(abs(d) * 6.0 + age * 3.1) - 0.5) * 9.0);
	float shoe = bell((abs(d) - 0.033) * 142.0) * (1.0 - smoothstep(0.12, 0.23, x));
	float flare = bell(d * 83.0) * bell(x * 4.4);
	vec3 light = ink * (core * (0.62 + 0.43 * feed) + 0.17 * bell(x * 8.0));
	light += accent * (shoe + 0.75 * bell(d * 25.0) * bell(x * 5.8));
	light += trim * (0.54 * core + 1.15 * flare);
	return light * gate;
}

// The seam is evaluated directly on the copied hull. Freshly welded
// cells stay luminous behind it, then cool into the grazing highlights.
vec3 weld_light(vec3 p, float rim, float lattice) {
	float d = p.y - sweep;
	float seam = bell(d / clamp(0.74 * fwidth(d), 0.006, 0.020));
	float hot = bell(d * 19.0);
	float wake = (1.0 - smoothstep(-0.024, 0.024, d)) * exp(-abs(d) * 5.8);
	float arc = field(p.xz * 35.0 + vec2(p.y * 13.0, age * 11.0));
	float fresh = lattice * (0.72 * wake + 0.33 * hot) * (0.66 + 0.63 * arc);
	float glint = smoothstep(0.68, 0.93, arc) * lattice * hot;
	vec3 light = ink * (fresh + 0.43 * hot + 0.25 * rim * rim * wake);
	light += accent * glint + trim * rim * hot * 0.24;
	return mix(light, trim * 1.55, seam);
}

// TRANSPONDER
uniform bool telemetry = false;
uniform bool receiver = false;
uniform vec3 scan_axis = vec3(1.0, 0.0, 0.0);
uniform vec3 reach = vec3(0.0);
uniform float lift = 0.0; // Exposed for the route audit. Geometry uses only the endpoints.
varying vec3 ruler;
const float HALF_QUAD_PX = 6.0;

// Box-filter a stroke in pixel units. Even subpixel widths cut to zero.
float stroke(float d, float half_width) {
	return clamp(half_width + 0.5 - abs(d), 0.0, min(1.0, 2.0 * half_width));
}

float pixel_step(float d) {
	return max(length(vec2(dFdx(d), dFdy(d))), 0.00001);
}

vec3 lidar_light(vec2 uv) {
	// Undo perspective interpolation for fixed-pixel dashes. The three
	// transverse range marks stay at actual fractions of the 3D baseline.
	vec2 px = ruler.xy / max(ruler.z, 0.0001);
	float dash = smoothstep(1.0, 2.0, abs(mod(px.x + 7.0, 14.0) - 7.0));
	float line = stroke(px.y, 0.8 * phase) * (0.12 + 0.88 * dash);
	float du = abs(uv.x - 0.5);
	float mark = min(du, abs(du - 0.3)) / pixel_step(uv.x);
	float height = du < 0.15 ? 5.0 : 3.5;
	float tick = stroke(mark, 0.5 * phase) * stroke(px.y, height * phase);
	vec3 body = mix(ink, trim, 0.78 * smoothstep(0.80, 1.0, energy));
	// Approximate display-space coverage under linear additive blending.
	return max(body * line * line, trim * tick);
}

// One planar reticle. The source carries 10-degree graduations, with
// longer 30-degree divisions. The receiver has four short locking jaws.
vec3 azimuth_light(vec2 p) {
	float r = length(p);
	float d = r - 0.86;
	float radial_px = pixel_step(d);
	float theta = atan(abs(p.y), max(abs(p.x), 0.00001));
	float arc = min(theta, 0.5 * PI - theta);
	float cross_px = pixel_step(theta);
	float rail = stroke(d / radial_px, 0.5);
	float notch = stroke(arc / cross_px, 0.58) * (1.0 - smoothstep(0.095, 0.11, abs(d)));
	if (receiver) {
		float jaw = smoothstep(0.045, 0.065, arc) * (1.0 - smoothstep(0.51, 0.53, arc));
		float end_stop = stroke((arc - 0.52) / cross_px, 0.55) * (1.0 - smoothstep(0.045, 0.060, abs(d + 0.04)));
		return max(ink * rail * jaw, trim * max(notch, end_stop));
	}
	float division = round(arc * 18.0 / PI);
	float tick = stroke((arc - division * PI / 18.0) / cross_px, 0.5);
	float height = mod(division, 3.0) < 0.5 ? 0.087 : 0.046;
	tick *= smoothstep(0.0, radial_px, d) * (1.0 - smoothstep(height, height + radial_px, d));
	return max(trim * notch, max(ink * rail * 0.77 * smoothstep(0.028, 0.046, arc), accent * tick));
}

// Sweep along the banked bow axis on the original triangles. Grazing
// facets retain a short, cool reflection immediately behind the seam.
vec3 scan_light(vec3 p, float rim) {
	float d = dot(p, scan_axis) - sweep;
	float seam = stroke(d / pixel_step(d), 0.9);
	float band = 1.0 - smoothstep(0.0, 0.115, abs(d));
	float edge = rim * rim;
	float reflection = exp(-abs(d) * 5.0) * (1.0 - smoothstep(0.0, 0.08, d));
	vec3 plate = ink * (0.045 + 0.25 * edge + 0.32 * band);
	plate += accent * reflection * (0.14 + 0.42 * edge);
	return mix(plate, trim * 1.2, seam);
}

// The origin is the struck triangle. Expand in its tangent plane, retaining
// enough normal distance to keep the opposite side of a rib in shadow.
vec3 armor_roll(vec3 p, vec3 eye) {
	vec3 n = surface_normal / max(length(surface_normal), 0.0001);
	// Resolve the incident half-vector on the actual banked plate normals.
	vec3 source = dot(incoming_dir, incoming_dir) > 0.5 ? incoming_dir : impact_dir;
	vec3 axis = normalize(source + 0.44 * impact_dir);
	float depth = dot(p, axis);
	vec3 lateral = p - axis * depth;
	float r = length(vec2(length(lateral), depth * 0.68));
	float d = r - (0.09 + 0.83 * phase);
	float facing = smoothstep(-0.28, 0.88, dot(n, axis));
	float lit_side = smoothstep(-0.94, 0.06, depth + 0.21 * dot(lateral, scan_axis));
	vec3 h = eye + axis;
	float glint = pow(max(0.0, dot(n, h / max(length(h), 0.0001))), 10.0);
	float ridge = bell(d / (0.078 + 0.068 * phase));
	float wash = bell((d + 0.065) * 2.86);
	vec3 specular = mix(trim, ink, 0.42 + 0.55 * phase) * ridge * (0.31 + 1.52 * glint);
	vec3 reflection = ink * (0.64 + 0.55 * facing) * wash;
	return (reflection + specular) * (0.22 + 0.78 * facing) * (0.25 + 0.75 * lit_side);
}

// Only the incoming hemisphere catches this delayed heat. The soft inner
// film falls off sooner than the grazing lip, leaving the bridge visible.
vec3 canopy(vec3 p, float rim) {
	float incidence = dot(p, impact_dir);
	float cap = smoothstep(-0.22, 0.54, incidence);
	float phase_t = smoothstep(0.084, 0.285, age);
	float cloud = field(4.2 * p.xy + p.z * 2.6 + vec2(phase_t * 0.65, -phase_t));
	float edge = bell((rim - 0.72 + 0.14 * phase_t) * 5.2);
	float film = 0.072 + 0.21 * rim + 0.32 * edge;
	return ink * cap * film * (0.63 + 0.37 * cloud);
}

// Align each shard with its projected velocity. Launch, drag and
// varying elevation are analytic, so replay/seek costs one instanced draw.
void vertex() {
	local_hit = VERTEX;
	surface_normal = NORMAL;
	sparkle = 1.0;
	tint = 0.0;
	ruler = vec3(0.0, 0.0, 1.0);
	if (optic == PLATE) {
		local_hit = ((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - origin) / max(radius, 0.0001);
		surface_normal = MODEL_NORMAL_MATRIX * NORMAL;
		// Resolve subpixel depth ties with the original opaque triangles.
		// Keep the weld coordinates on the unmodified world-space surface.
		MODELVIEW_MATRIX[3].z += 0.00035 * radius;
	} else if (optic == FLARE) {
		local_hit = mat3(VIEW_MATRIX) * impact_dir;
	} else if (casting && (optic == CLAMP || optic == DISC)) {
		// World-space radial vector, including bank on the canted planes.
		local_hit = mat3(MODEL_MATRIX) * VERTEX;
		if (optic == DISC) {
			local_hit.y += MODEL_MATRIX[3].y - origin.y;
		}
	} else if (optic == LIDAR) {
		// One quad, no axial displacement. Expand only across the projected
		// baseline, in view space, preserving depth and hull occlusion.
		vec4 a = PROJECTION_MATRIX * MODELVIEW_MATRIX[3];
		vec4 b = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(reach, 1.0));
		vec2 delta = 0.5 * VIEWPORT_SIZE * (b.xy / max(b.w, 0.001) - a.xy / max(a.w, 0.001));
		float span = max(length(delta), 0.0001);
		vec2 normal_px = vec2(-delta.y, delta.x) / span;
		float w = mix(a.w, b.w, UV.x);
		float offset = (2.0 * UV.y - 1.0) * HALF_QUAD_PX;
		vec2 scale = vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]);
		vec2 eye_offset = normal_px * (2.0 * w * offset) / (VIEWPORT_SIZE * scale);
		VERTEX = reach * UV.x + mat3(INV_VIEW_MATRIX) * vec3(eye_offset, 0.0);
		ruler = vec3(UV.x * span, offset, 1.0) * w;
	} else if (optic == SPARK) {
		float id = float(INSTANCE_ID) + 1.0;
		float speed = hash21(vec2(id, 6.5));
		float detach = hash21(vec2(id, 0.3));
		float elevation = hash21(vec2(id, 1.8));
		float a = id * 2.39996 + speed * 0.85;
		bool hit = dot(impact_dir, impact_dir) > 0.5;
		float delay = hit ? (id > 28.0 ? 0.32 : 0.042) : 0.15;
		float t = clamp((phase - delay * detach) * (1.0 + 0.32 * speed), 0.0, 1.0);
		float damping = 3.2;
		float stride = (0.48 + 1.16 * speed) * (welding ? 0.87 : 1.0);
		if (hit) {
			damping = 5.8;
		} else if (rank == 40 && empire == MINMATAR) {
			damping = 4.7;
			stride *= 1.23;
		} else if (rank == 40 && empire == AMARR) {
			damping = 1.72;
			stride *= 0.74;
		}
		float drag = exp(-damping * t);
		float radial = (welding ? 0.72 : 0.20) * detach + stride * (1.0 - drag);
		float vertical = elevation * 2.25 - 0.55;
		vec3 axis = vec3(cos(a), 0.0, sin(a));
		vec3 pos = axis * radial + vec3(0.0, t * (vertical - 0.65 * t), 0.0);
		vec3 vel = axis * (damping * stride * drag) + vec3(0.0, vertical - 1.3 * t, 0.0);
		bool spall = combat && hit;
		bool heavy = mod(id, 2.0) < 0.5;
		if (spall) {
			float release = heavy ? mix(0.060, 0.085, detach) : mix(0.038, 0.053, detach);
			float flight = max(0.0, age - release);
			vec3 across = scan_axis;
			float spread = (hash21(vec2(id, 3.75)) - 0.5) * 1.92;
			vec3 ray = normalize(impact_dir + across * spread
				+ cross(impact_dir, across) * (elevation - 0.5) * 0.72);
			float velocity = heavy ? mix(5.8, 11.7, speed) : mix(15.5, 26.0, speed);
			drag = exp(-1.2 * flight);
			pos = ray * (velocity * (1.0 - drag) / 1.2);
			vel = ray * (velocity * drag);
			sparkle = smoothstep(0.0, 0.012, flight) * (heavy ?
				1.0 - smoothstep(0.26, 0.395, age) : 1.0 - smoothstep(0.106, 0.17, age));
		} else if (hit) {
			// Match the physical chips' shallow fan. Drag changes speed only.
			vec3 ref = abs(impact_dir.y) > 0.95 ? vec3(1.,0.,0.) : vec3(0.,1.,0.);
			vec3 tangent = normalize(cross(impact_dir, ref));
			vec3 ray = impact_dir + tangent * mix(-0.28, 0.28, detach)
				+ cross(impact_dir, tangent) * mix(-0.08, 0.08, elevation);
			vec3 launch = normalize(ray) * (stride * 0.76);
			pos = launch * (1.0 - drag);
			vel = launch * (damping * drag);
		}
		vec4 eye = MODELVIEW_MATRIX * vec4(pos, 1.0);
		vec3 v = mat3(MODELVIEW_MATRIX) * vel;
		vec2 projected = v.xy * (-eye.z) + eye.xy * v.z;
		vec2 dir = projected / max(length(projected), 0.0001);
		vec2 side = vec2(-dir.y, dir.x);
		float size = max(length(MODEL_MATRIX[0].xyz), 0.0001);
		float depth = abs((PROJECTION_MATRIX * eye).w);
		float pixel = 2.0 * depth / max(size * abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y, 0.0001);
		float mass = hash21(vec2(id, 2.4));
		float width = clamp(pixel * (3.6 + mass * 3.2), 0.008, 0.080);
		float span = max(width * 1.8, (0.025 + 0.35 * speed * mass) * (0.22 + drag));
		if (hit) {
			span *= 1.28;
			width *= 0.65;
		} else if (rank < 40) {
			span *= 1.48;
			width *= 1.22;
		} else if (rank == 40 && empire == AMARR) {
			width *= 1.85;
			span = width * (1.2 + 1.5 * mass);
		} else if (rank == 40 && empire == GALLENTE) {
			width *= 1.3;
			span = width * (1.6 + speed * 3.9);
		} else if (rank == 40 && empire == MINMATAR) {
			span *= 1.5;
		}
		if (spall) {
			width = pixel * (heavy ? 5.8 : 3.1) * (0.8 + 0.48 * mass);
			span = pixel * (heavy ? 9.6 : 15.5) * (0.76 + 0.52 * speed) * drag;
		} else if (casting) {
			width = min(width, 3.0 * pixel);
			span = min(span, 0.14 + 0.17 * drag);
		}
		vec2 tail = side * width * VERTEX.x + dir * span * VERTEX.y;
		vec3 local_tail = mat3(INV_VIEW_MATRIX) * vec3(tail, 0.0);
		VERTEX = pos + local_tail;
		if (!spall) {
			sparkle = smoothstep(0.0, 0.045, t) * (1.0 - smoothstep(0.49, 1.0, t));
			if (casting) {
				sparkle *= smoothstep(0.24, 0.94, mass);
			}
		}
		tint = hash21(vec2(id, 56.0));
	}
}

// Nearest cell of two interlaced triangular grids. Each plane contributes
// a line mask and a persistent per-cell intensity, including at the poles.
vec2 hex_plane(vec2 p, float aa) {
	vec2 g = vec2(1.0, 1.7320508);
	vec2 a = mod(p + 0.5 * g, g) - 0.5 * g;
	vec2 b = mod(p, g) - 0.5 * g;
	vec2 h = dot(a, a) < dot(b, b) ? a : b;
	vec2 q = abs(h);
	float d = 0.5 - max(q.x, dot(q, vec2(0.5, 0.8660254)));
	return vec2(1.0 - smoothstep(0.0, aa, d), hash21(round((p - h) * 2.0)));
}

vec2 honeycomb(vec3 p, vec3 n) {
	vec3 w = abs(n) / max(length(n), 0.0001);
	w = w * w * w * w;
	w /= max(w.x + w.y + w.z, 0.0001);
	float aa = clamp(0.82 * length(fwidth(p)), 0.044, 0.145);
	return hex_plane(p.zy, aa) * w.x + hex_plane(p.xz, aa) * w.y + hex_plane(p.xy, aa) * w.z;
}

vec3 shield(vec3 p, float rim, bool front_face) {
	// Evaluate the grid in equal physical units on all axes. Using sphere
	// coordinates directly would stretch every hex along a long hull.
	vec2 cell = honeycomb(p * shell_ratio * 6.25, surface_normal / max(shell_ratio, vec3(0.0001)));
	float edge = rim * rim;
	float aperture = 1.0;
	float distance_to_front;
	float cap = 0.0;
	float overdrive = 0.0;
	if (welding) {
		distance_to_front = p.y - mix(-0.86, 1.28, smoothstep(0.0, 0.74, phase));
		float px = clamp(fwidth(distance_to_front), 0.006, 0.085);
		aperture = 1.0 - smoothstep(-px, px, distance_to_front);
		// Keep the far edge of the open scan plane visible above the bow.
		cap = bell(distance_to_front / (0.91 * px)) + 0.26 * bell(distance_to_front * 13.0);
	} else if (rank == 10) {
		distance_to_front = p.y - mix(-0.7, 1.25, smoothstep(0.0, 0.56, phase));
		// The fitted shell faces local -Z. Catch only the bow shoulders
		// and grazing edge, leaving the bridge and aft armor readable.
		aperture = smoothstep(-0.48, -0.17, p.y) * smoothstep(-0.12, 0.65, -p.z);
		aperture *= 0.14 + 0.54 * rim;
	} else {
		float incidence = clamp(dot(p, impact_dir), -1.0, 1.0);
		if (age < 0.0) {
			float flicker = 0.42 + 0.58 * bell((cell.y - fract(-age * 1.8)) * 4.0);
			return front_face ? ink * (edge * 0.89 + cell.x * flicker * 0.62 + 0.024)
				* smoothstep(-0.8, 0.24, incidence) : vec3(0.0);
		}
		distance_to_front = incidence - (0.98 - 1.8 * phase);
		vec3 side = cross(impact_dir, vec3(0.0, 1.0, 0.0));
		aperture = smoothstep(0.03, 0.56, incidence) * smoothstep(-0.12, 0.37, dot(p, side));
		overdrive = exp(-5.7 * (1.0 - incidence)) * (1.0 - smoothstep(0.15, 0.72, phase));
	}
	float crest = bell(distance_to_front * 8.0);
	float dissolve = smoothstep(welding ? 0.86 : 0.68, 1.0, phase);
	float alive = 1.0 - smoothstep(cell.y * 0.55, cell.y * 0.55 + 0.45, dissolve);
	float panel = 0.027 + 0.16 * edge + 0.105 * smoothstep(0.57, 0.95, cell.y);
	float mesh = cell.x * (0.39 + 0.66 * rim + 0.48 * crest);
	if (empire == CALDARI) {
		mesh *= 1.44;
		panel *= 0.72;
	}
	vec3 light = ink * (panel + mesh + crest * 0.18 + edge * 0.58);
	light += trim * (edge * edge * 0.59 + crest * (0.12 + mesh * 0.56));
	if (!welding && rank == 0) {
		light *= 0.55 + 0.39 * rim + 0.12 * cell.y;
	}
	light += overdrive * (trim * cell.x * 1.85 + ink * (0.12 + 0.65 * cell.y * cell.y));
	return (front_face ? light * aperture * alive : vec3(0.0)) + (trim + ink * 0.49) * cap;
}

vec3 reactor(vec3 p, float rim) {
	float grid = honeycomb(p * 8.0, surface_normal).x;
	if (welding) {
		return weld_light(p, rim, grid);
	}
	if (empire == CALDARI && rank == 40) {
		grid *= 2.1;
	}
	float r = length(p);
	float front = r - mix(-0.04, 1.16, smoothstep(0.0, 0.75, phase));
	float surge = bell(front * 9.0);
	float edge = rim * rim;
	vec3 light = ink * (0.055 + 0.64 * edge + 0.25 * surge + grid * (0.09 + surge * 0.32))
		+ trim * (0.35 * edge * edge + 0.65 * bell(front * 51.0));
	return rank == 100 ? light * mix(0.46, 1.0, smoothstep(0.08, 0.65, r)) : light;
}

vec3 pressure(vec2 p) {
	float r = max(length(p), 0.0001);
	vec2 axis = p / r;
	float px = clamp(fwidth(r), 0.0018, 0.036);
	float eddy = fbm(axis * 8.4 + vec2(-phase, 1.7 * phase));
	float s = 0.88 - r + (eddy - 0.5) * (0.042 + 0.11 * phase);
	vec2 gas = axis * 23.0 + vec2(13.0 * s, -phase * 4.4);
	float density = fbm(gas + (eddy - 0.5) * 1.6);
	float knots = field(2.7 * gas + vec2(4.4 * density, 2.1 * eddy));
	float arc = 0.52 + 0.64 * smoothstep(0.22, 0.76, density);
	float rim = bell(s / max(0.006, 0.83 * px));
	float haze = exp(-abs(s) * (s < 0.0 ? 42.0 : 14.0));
	float wake = smoothstep(0.0, 0.034, s) * (1.0 - smoothstep(0.03, 0.26, s));
	float sheets = bell((s - 0.04 - density * 0.08) * 74.0);
	float ripples = bell((s - 0.015 - eddy * 0.03) * 150.0);
	float bounds = smoothstep(0.48, 0.65, r) * (1.0 - smoothstep(0.95, 0.998, r));
	float gas_light = (0.19 + 1.42 * knots * knots) * density * density;
	vec3 plasma = ink * (haze * 0.36 + wake * (sheets * 0.36 + gas_light) + ripples * 0.22);
	if (dot(impact_dir, impact_dir) > 0.5) {
		// Align deck shear and ejecta.
		vec2 dir = impact_dir.xz / max(length(impact_dir.xz), 0.001);
		float fan = smoothstep(0.94, 0.99, dot(axis, dir));
		float streak = field(axis * 32.0 + vec2(phase * 0.8, 0.0));
		float chips = smoothstep(0.51, 0.85, streak) * bell((s - 0.14 * knots) * 9.0);
		return (ink * chips + trim * chips * chips) * fan * bounds;
	}
	plasma += mix(ink, trim, 0.68) * (rim * 1.35);
	if (harmonic) {
		plasma += ink * 0.56 * bell((s - 0.14) / max(px, 0.008));
	}
	return plasma * (bounds * arc);
}

// The guide is measured in screen pixels, but lives on a depth-tested
// plane. Bearing follows the bow independently of camera orbit and bank.
vec3 cast_arc(vec2 p, vec2 view_axis) {
	float d = length(p) - 0.86;
	float line = stroke(d / pixel_step(d), 0.62);
	float span = max(length(local_hit.xz), 0.0001);
	vec2 radial = local_hit.xz / span;
	float ahead = dot(radial, scan_axis.xz);
	float near_side = smoothstep(-0.45, 0.38, dot(radial, view_axis));
	float bearing = acos(clamp(ahead, -1.0, 1.0));
	float wisps = field(radial * 4.1 + vec2(age * 1.7, spin));
	float segments = (1.0 - smoothstep(0.68, 1.49, bearing)) * (0.57 + 0.43 * wisps);
	if (optic == DISC) {
		// Each secondary plane catches a single shoulder glint.
		float side = dot(radial, vec2(-scan_axis.z, scan_axis.x)) * spin;
		segments *= smoothstep(0.38, 0.55, side) * (1.0 - smoothstep(0.75, 0.94, bearing));
	}
	float sweep_glint = bell((bearing - 0.15 - 7.2 * age) * 8.0);
	vec3 rail = mix(ink, trim, 0.22 + 0.52 * sweep_glint);
	// Tilted segments can rise above the hull even with the pivot below it.
	// Feather out at the waterline, leaving depth testing to cut the far arc.
	float below = optic == DISC ? 1.0 - smoothstep(-0.06 * span, 0.0, local_hit.y) : 1.0;
	return rail * line * segments * mix(0.23, 1.0, near_side) * below;
}

// Short sheets of displaced gas at the prow. No radial continuation.
vec3 bow_wake(vec2 p) {
	float along = p.x - mix(0.46, 0.89, phase) + 0.32 * abs(p.y);
	float mask = bell(p.y * 3.8) * smoothstep(0.08, 0.27, p.x);
	float wisps = field(vec2(13.0 * along, p.y * 29.0 + phase));
	float heat = bell((along + 0.045 * (wisps - 0.5)) * 24.0);
	return (ink * 0.38 * bell(along * 8.0) + trim * heat) * mask * wisps;
}

vec3 contact_collar(vec2 p) {
	float r = length(p * vec2(1.0, 1.65));
	return ink * (0.46 * bell(r * 2.2)) + trim * (1.35 * bell(r * 5.5));
}

// Each lance has its own spatial origin. The rails are truly parallel,
// including during retraction, and the prism triad rotates as a group.
vec3 lance(vec2 p) {
	float h = 0.5 - p.y * 0.5;
	float cut = 1.0 - smoothstep(0.0, 0.10, age) + smoothstep(0.40, 0.68, phase);
	float trail = smoothstep(cut - 0.018, cut + 0.012, h) * (1.0 - smoothstep(0.32, 0.98, h));
	float x = abs(p.x);
	float w = clamp(fwidth(p.x), 0.035, 0.16);
	float contact = bell((h - cut) * 45.0);
	if (empire == AMARR) {
		float spire = bell(x / max(w, spin > 0.0 ? 0.084 : 0.071));
		float prism = bell((x - 0.26) / w);
		float filigree = spin > 0.0 ? 0.28 : 0.45;
		return (trim * (1.62 * spire + contact * bell(x * 2.8)) + ink *
			(0.78 * bell(x * 3.8) + filigree * prism + 0.12 * bell(x * 1.9))) * trail;
	}
	float rails = bell(x / max(w, 0.057));
	float drift = h * 3.71 - age * 2.4;
	float warp = field(vec2(drift, spin * 4.13)) - 0.5;
	float fiber = field(vec2(drift * 2.34 + warp, spin + 7.1));
	vec3 light = trim * (1.48 * rails + contact * bell(x * 2.2));
	light += ink * (0.81 * bell(x * 5.0) + (0.14 + 0.39 * fiber) * bell(x * 2.7));
	light += ink * 0.42 * bell((p.x - 0.29 - 0.24 * warp) / w) * fiber;
	return light * trail;
}

vec3 pillar(vec2 p) {
	float h = 0.5 - p.y * 0.5;
	if (combat) {
		// Feather the foot radially so a broad sheet cannot form a bright
		// horizontal edge behind the contact. A short plume leans off axis.
		float lateral = p.x + 0.23 * (h - 0.076);
		float throat = bell(lateral / mix(0.092, 0.023, h));
		float gas = fbm(vec2(27.0 * lateral, 3.1 * h - age * 4.6));
		float plume = bell(lateral * 5.8) * (0.18 + 0.62 * gas);
		return (ink * plume + trim * throat * 0.82) * smoothstep(0.0, 0.105, h)
			* (1.0 - smoothstep(0.10, 0.74, h));
	}
	float width = (1.0 + 0.42 * exp(-max(h - 0.075, 0.0) * 10.0)) * (1.0 - 0.43 * h);
	float x = abs(p.x) / max(width * 0.82, 0.1);
	// Pool the brightest energy at the surface. The column narrows into
	// the feather without changing the discharge's time envelope.
	float throat = mix(0.112, 0.024, smoothstep(0.08, 0.66, h));
	float axis = bell(x / throat);
	float moffat = pow(max(1.0 + 86.0 * x * x, 1.0), -1.75);
	float rays = fbm(vec2(p.x * 14.0, 1.65 * h - age * 1.95));
	float wisps = fbm(vec2(p.x * 39.0 + 1.3, 3.1 * h - age * 4.6));
	float curtain = smoothstep(0.28, 0.83, 0.62 * rays + 0.38 * wisps);
	float toe = smoothstep(0.0, 0.092, h);
	float sky = 1.0 - smoothstep(0.12, 0.92, h);
	float scatter = exp(-pow(max(x * 2.65, 0.0), 1.42));
	vec3 light = ink * (scatter * (0.085 + 0.49 * curtain) + 0.48 * moffat);
	light += trim * (1.32 * axis + 0.35 * moffat + 0.63 * bell((h - 0.08) * 17.0) * bell(x * 4.0));
	return light * toe * sky * (1.0 - smoothstep(0.68, 0.99, abs(p.x)));
}

vec3 star_blade(vec2 p) {
	// Undo the billboard aspect before measuring the plasma footprint.
	vec2 q = p * vec2(2.63, empire == CALDARI && rank == 40 ? 0.474 : 1.0);
	vec2 axis = vec2(local_hit.x, -local_hit.y);
	axis = length(axis) > 0.08 ? normalize(axis) : vec2(0.8, -0.6);
	vec2 oblique = vec2(dot(q, axis), dot(q, vec2(-axis.y, axis.x)));
	float r = length(q);
	float pin = 1.0 - smoothstep(0.043, 0.093, age);
	float shock_radius = mix(0.095, rank == 100 ? 0.37 : 0.31, smoothstep(0.0, 0.135, age));
	float arc = length(oblique * vec2(1.1, 0.84)) - shock_radius;
	float crescent = bell(arc * 38.0) * smoothstep(-0.12, 0.91, (oblique.x + 0.48 * oblique.y) / max(r, 0.001));
	float corona = bell(length(oblique - vec2(0.042, 0.0)) * 5.6);
	return trim * (1.78 * bell(r * 13.0) * pin + 0.42 * crescent)
		+ ink * (0.72 * corona + 0.66 * crescent);
}

vec3 discharge_ember(vec2 p) {
	float r2 = dot(p, p);
	if (age < (combat ? 0.105 : 0.060)) {
		return vec3(2.3, 2.22, 2.08) * exp(-r2 * 148.0) + ink * 0.37 * exp(-r2 * 9.0);
	}
	float gas = fbm(p * 5.2 - vec2(phase * 1.3, float(empire) + phase));
	float wisp = smoothstep(0.16 + 0.26 * phase, 0.74, gas);
	return mix(ink, ink * ink, phase) * wisp * exp(-r2 * 4.7) * (1.0 - smoothstep(0.54, 1.0, r2));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec3 light = vec3(0.0);
	if (casting && (optic == CLAMP || (optic == DISC && spin != 0.0))) {
		vec2 eye = INV_VIEW_MATRIX[2].xz;
		light = cast_arc(p, eye / max(length(eye), 0.0001));
	} else if (optic == CLAMP) {
		light = telemetry ? azimuth_light(p) : clamp_light(p);
	} else if (optic == WAVE) {
		light = casting ? bow_wake(local_hit.xz) : pressure(p);
	} else if (optic == GANTRY) {
		light = gantry_light(UV);
	} else if (optic == PLATE || optic == DOME) {
		vec3 n = NORMAL / max(length(NORMAL), 0.0001);
		float rim = 1.0 - clamp(abs(dot(n, VIEW)), 0.0, 1.0);
		if (optic == PLATE) {
			if (dot(impact_dir, impact_dir) > 0.5) {
				light = armor_roll(local_hit, mat3(INV_VIEW_MATRIX) * VIEW);
			} else {
				light = telemetry ? scan_light(local_hit, rim) : reactor(local_hit, rim);
			}
		} else {
			light = shield(local_hit, rim, FRONT_FACING);
		}
	} else if (optic == CANOPY) {
		float rim = 1.0 - clamp(abs(dot(normalize(NORMAL), VIEW)), 0.0, 1.0);
		light = FRONT_FACING ? canopy(local_hit, rim) : vec3(0.0);
	} else if (optic == LIDAR) {
		light = lidar_light(UV);
	} else if (optic == SPARK) {
		// Asymmetric shutter: a compact incandescent head, cooler exhaust.
		float tail = smoothstep(-1.0, -0.34, -p.y) * (1.0 - smoothstep(0.42, 1.0, -p.y));
		float hot = bell(p.x * 3.0) * tail * (0.35 + 0.65 * bell((p.y + 0.36) * 2.55));
		vec3 color = mix(ink, trim, tint);
		if (welding && tint < 0.42) {
			color = accent;
		} else if (rank == 40 && empire == AMARR) {
			hot = (1.0 - smoothstep(0.33, 0.89, abs(p.x) + abs(p.y))) * (0.64 + 0.36 * step(0.0, p.x));
		} else if (rank == 40 && empire == MINMATAR) {
			color = mix(vec3(1.0, 0.12, 0.012), trim, tint * tint);
		}
		light = (color * (hot * 1.55 + 0.31 * exp(-dot(p, p) * 5.0)) + trim * hot * hot * 0.46) * sparkle;
		if (combat && dot(impact_dir, impact_dir) > 0.5) {
			float head = bell(p.x * 2.45) * bell((p.y + 0.38) * 3.65);
			float trail = bell(p.x * 4.2) * (1.0 - smoothstep(-0.38, 0.96, p.y)) * smoothstep(-0.74, -0.38, p.y);
			vec3 metal = mix(trim, ink, smoothstep(0.10, 0.39, age));
			light = (metal * head * 2.3 + ink * trail * 1.1) * sparkle;
		}
	} else if (optic == DISC) {
		light = contact_collar(p);
	} else if (optic == LANCE) {
		light = lance(p);
	} else if (optic == PILLAR) {
		light = pillar(p);
	} else if (optic == FLARE) {
		light = star_blade(p);
	} else if (optic == EMBER) {
		light = discharge_ember(p);
	}
	float peak = telemetry ? 1.2 : 3.0;
	float envelope = clamp(energy, 0.0, 1.0);
	vec3 radiance = clamp(light, vec3(0.0), vec3(peak));
	float coverage = smoothstep(0.02, 0.6, max(radiance.r, max(radiance.g, radiance.b)));
	ALBEDO = radiance;
	ALPHA = clamp(coverage * envelope * solidity, 0.0, 1.0);
	float fade = 1.0;
	if (combat && (optic == LIDAR || optic == LANCE || optic == PILLAR || optic == FLARE)) {
		fade = 1.0 - smoothstep(824.0, 880.0, SCREEN_UV.y * 1080.0);
	}
	// blend_premul_alpha does not multiply RGB by alpha: apply the envelope here.
	ALBEDO *= envelope * fade;
	ALPHA *= fade;
}
