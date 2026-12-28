// Orthographic rays in planet radii, +Z toward the eye. All data textures
// are linear. The Serenity material presets supply the surface light and
// in-scatter tables, indexed by solar incidence and view angle.
uniform vec3 planet;
uniform vec3 moon;
uniform vec2 ring;
uniform vec3 key_dir;
uniform vec2 sun_pos;
uniform int biome;
uniform float shell_height;
uniform float surface_seed;
uniform float system_age;
uniform vec3 air : source_color;
uniform vec3 sunlight : source_color;
uniform sampler2D surface_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D moon_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D city_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D cloud_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D storm_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D scatter_map : filter_linear, repeat_disable;
uniform sampler2D ring_map : filter_linear_mipmap, repeat_disable;

// Same order as SpaceComposition.Biome.
const int TEMPERATE = 0;
const int GAS = 1;
const int LAVA = 2;
const int ICE = 3;
const int BARREN = 4;
const int PLASMA = 5;
const int STORM = 6;
const int OCEAN = 7;

vec3 hash3(vec3 p) {
	p = fract(p * vec3(.1031, .1030, .0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

// The first two basis vectors span the orbital plane. Explicit LOD keeps
// longitude wrapping and the divergent branches at silhouettes seam-free.
vec2 globe_uv(vec3 n, mat3 orbit, float spin) {
	vec3 local = n * orbit;
	return vec2(atan(local.x, local.y) / TAU + spin,
			.5 - asin(clamp(local.z, -.99999, .99999)) / PI);
}

vec3 topography(sampler2D atlas, vec2 uv, float lod) {
	vec2 dx = vec2(exp2(lod) / 2048.0, 0.0);
	vec2 dy = dx.yx * 2.0;
	return vec3(textureLod(atlas, uv, lod).r,
			textureLod(atlas, uv + dx, lod).r - textureLod(atlas, uv - dx, lod).r,
			textureLod(atlas, uv + dy, lod).r - textureLod(atlas, uv - dy, lod).r);
}

float relief_light(vec3 n, vec3 axis, vec2 slopes, float scale) {
	vec3 east = cross(axis, n);
	east *= inversesqrt(max(.0001, dot(east, east)));
	vec3 north = cross(n, east);
	vec3 normal = normalize(n + scale * (north * slopes.y - east * slopes.x));
	return max(dot(normal, key_dir), 0.0) * smoothstep(-.075, .10, dot(n, key_dir));
}

// The same optical depth profile attenuates the star and the camera ray.
vec4 ring_profile(float r, float footprint) {
	float u = (r - 1.13) / .81;
	vec4 profile = textureLod(ring_map, vec2(u, .5), max(0., log2(970. * footprint)));
	profile.a *= smoothstep(.0, .055, u) * (1.0 - smoothstep(.95, 1., u));
	profile.a *= .12 + .88 * smoothstep(.011, .024, abs(u - .696) + footprint * .28);
	return profile;
}

float ring_shadow(vec3 n, vec3 axis, float pixel) {
	float incidence = dot(axis, key_dir);
	if (ring.y == 0.0 || abs(incidence) < .001) {
		return 1.0;
	}
	float t = -dot(n, axis) / incidence;
	if (t <= 0.0) {
		return 1.0;
	}
	float r = length(n + key_dir * t);
	return 1.0 - .91 * ring_profile(r, (pixel + .003 * t) / abs(incidence)).a;
}

vec3 draw_rings(vec3 sky, vec3 n, vec3 axis, float pixel) {
	vec3 p = vec3(n.xy, -dot(n.xy, axis.xy) / axis.z);
	float r = length(p);
	if (r <= 1.13 || r >= 1.94 || (n.z > .0 && p.z < n.z)) {
		return sky;
	}
	float t = max(-dot(p, key_dir), 0.0);
	float visible = smoothstep(.97, 1.04, length(p + key_dir * t));
	float slope = p.z / (axis.z * r);
	vec4 grains = ring_profile(r, pixel * sqrt(1.0 + slope * slope));
	float incidence = dot(axis, key_dir);
	vec3 color = mix(grains.rgb, vec3(.663, .816, .843), .33);
	color *= .014 + sunlight * visible * (incidence > 0.0 ? .74 : .37);
	float opacity = 1.0 - exp(-.54 * grains.a * (.4 + .6 * grains.a) / axis.z);
	return mix(sky, color, opacity);
}

vec3 gas_belts(float h) {
	vec3 deep = vec3(.026, .057, .091);
	vec3 rust = mix(vec3(.45, .145, .056), vec3(.081, .25, .36), fract(surface_seed * .53));
	vec3 belts = mix(deep, rust, smoothstep(.14, .405, h));
	return mix(belts, vec3(.94, .80, .64), smoothstep(.375, .82, h));
}

vec3 crust(float h, float latitude, float sea, float water) {
	if (biome == TEMPERATE || biome == OCEAN) {
		vec3 ocean = mix(vec3(.004, .023, .062), vec3(.04, .205, .208),
				smoothstep(sea - .045, sea, h));
		float desert = smoothstep(.22, .52, h - abs(latitude) * .32);
		vec3 rock = mix(vec3(.071, .137, .063), vec3(.416, .256, .121), desert);
		rock = mix(rock, vec3(.185, .13, .095), smoothstep(.49, .73, h));
		vec3 snow = vec3(.74, .79, .81);
		return mix(mix(rock, ocean, water), snow, smoothstep(.79, .96, abs(latitude) + .21 * h));
	}
	if (biome == ICE) {
		vec3 frost = mix(vec3(.027, .091, .132), vec3(.30, .55, .68), smoothstep(.1, .55, h));
		return mix(frost, vec3(.9, .96, 1.), smoothstep(.48, .86, h));
	}
	if (biome == BARREN) {
		return mix(vec3(.046, .032, .028), vec3(.69, .48, .31), h);
	}
	if (biome == STORM) {
		return mix(vec3(.018, .027, .081), vec3(.39, .43, .56), h);
	}
	return mix(vec3(.024, .016, .015), vec3(.25, .21, .19), h * h);
}

// Intersect a second sphere along the view ray and the sunlight ray.
// Both intersections use the same rotating texture, including at sunset.
vec3 weather(vec3 ground, vec3 n, mat3 orbit, float spin, float lod, vec3 direct) {
	const float HEIGHT = .005;
	const float GAP = HEIGHT * (2.0 + HEIGHT);
	float day = dot(n, key_dir);
	float path = sqrt(day * day + GAP) - day;
	float drift = spin + .175 + system_age * .00023;
	vec2 projected = globe_uv((n + key_dir * path) / (1.0 + HEIGHT), orbit, drift);
	float shadow = textureLod(cloud_map, projected, lod + .3).r;
	vec3 top = vec3(n.xy, sqrt(n.z * n.z + GAP)) / (1.0 + HEIGHT);
	vec2 uv = globe_uv(top, orbit, drift);
	float vapor = textureLod(cloud_map, uv, lod).r;
	float opacity = smoothstep(.15, .79, vapor);
	float sun = dot(top, key_dir);
	vec3 clouds = mix(vec3(1., .48, .21), vec3(.85, .88, .92), smoothstep(-.06, .13, sun))
			* direct * pow(max(.0, sun + .065), .69);
	clouds *= .6 + vapor;
	if (biome == PLASMA || biome == STORM) {
		float lightning = textureLod(storm_map, uv * vec2(2., 1.), lod).r;
		float glow = .68 + .32 * sin(system_age * 1.6 + uv.y * 93.0 + uv.x * TAU * 7.);
		clouds += vec3(.31, .52, 1.0) * lightning * (.7 + 6.0 * glow);
		opacity = biome == STORM ? .26 + .73 * opacity : opacity * .62;
	}
	ground *= 1.0 - .66 * smoothstep(.14, .69, shadow) * smoothstep(-.04, .1, day);
	return mix(ground, clouds + vec3(.002, .003, .006), opacity);
}

vec3 surface(vec3 n, mat3 orbit, float lod, float day, vec3 direct) {
	float spin = fract(surface_seed) + system_age * .00049;
	vec2 uv = globe_uv(n, orbit, spin);
	if (biome == GAS) {
		uv.x += .006 * sin(uv.y * 89. + system_age * .12);
		float h = textureLod(surface_map, uv, lod).r;
		return gas_belts(h) * (direct * pow(max(.0, day + .023), .73) + vec3(.004, .007, .012));
	}
	vec3 terrain = topography(surface_map, uv, lod);
	float sea = biome == OCEAN ? .558 : .385;
	float water = (biome == OCEAN || biome == TEMPERATE) ? 1.0 - smoothstep(sea, sea + .009, terrain.x) : .0;
	vec3 albedo = crust(terrain.x, dot(n, orbit[2]), sea, water);
	float diffuse = relief_light(n, orbit[2], terrain.yz, (1.0 - water) * 2.65);
	// Only exposed ocean reflects the solar disc. The glint broadens
	// toward the horizon with a weaker, wide lobe from the waves.
	float spec = .0;
	vec3 emission = vec3(.0);
	float night = 1.0 - smoothstep(-.24, .06, day);
	if (biome == TEMPERATE || biome == OCEAN) {
		float nh = max(.0, dot(n, normalize(key_dir + vec3(.0, .0, 1.))));
		float fresnel = .027 + .973 * pow(1.0 - n.z, 5.);
		spec = water * fresnel * (21. * pow(nh, 320.) + 3.5 * pow(nh, 55.));
		float city = textureLod(city_map, uv, lod).r;
		float habitable = (1.0 - water) * (1.0 - smoothstep(sea + .10, sea + .27, terrain.x));
		emission = vec3(2.15, 1.22, .41) * night * habitable * city;
	} else if (biome == LAVA || biome == PLASMA) {
		float hot = 1.0 - smoothstep(.0, .117, terrain.x);
		vec3 edge = biome == LAVA ? vec3(.83, .036, .001) : vec3(.016, .29, .56);
		vec3 core = biome == LAVA ? vec3(4.6, 1.23, .12) : vec3(.32, 3.1, 4.3);
		emission = (edge * hot + core * pow(hot, 4.)) * (.43 + .75 * night);
	}
	vec3 ground = (albedo * diffuse + spec) * direct + emission;
	ground += albedo * air * (.006 + .024 * n.z);
	if (biome == TEMPERATE || biome == OCEAN || biome == STORM || biome == PLASMA) {
		ground = weather(ground, n, orbit, spin, lod, direct);
	}
	return ground;
}

vec3 world(vec3 sky, vec2 xy, float pixel, bool satellite) {
	float d = length(xy);
	vec3 n = vec3(xy, sqrt(max(.0, 1.0 - d * d)));
	vec3 east = vec3(cos(ring.x), sin(ring.x), .0);
	float tilt = ring.y > .0 ? ring.y : .18;
	vec3 axis = vec3(-east.y, east.x, .0) * sqrt(1.0 - tilt * tilt) + vec3(.0, .0, tilt);
	mat3 orbit = mat3(east, cross(east, axis), axis);
	float day = dot(n, key_dir);
	float lod = max(.0, log2(256.0 * pixel / max(.13, n.z)));
	float coverage = 1.0 - smoothstep(1.0 - pixel * .65, 1.0 + pixel * .65, d);
	if (satellite) {
		vec2 uv = globe_uv(n, orbit, surface_seed * .36 + system_age * .00013);
		vec3 rock = topography(moon_map, uv, lod);
		float light = relief_light(n, axis, rock.yz, 3.1);
		return mix(sky, (.049 + rock.x * .48) * (sunlight * light + .022 * air * n.z), coverage);
	}

	float row = biome == OCEAN ? .0 : float(biome);
	vec2 lut = (clamp(vec2(.5 + .5 * day, n.z), .0, 1.) * 127. + vec2(.5, .5 + row * 128.)) / vec2(256., 896.);
	vec3 haze = textureLod(scatter_map, lut, .0).rgb;
	vec3 result = sky;
	float visibility = ring_shadow(n, axis, pixel);
	if (coverage > .0) {
		vec3 light = textureLod(scatter_map, lut + vec2(.5, .0), .0).rgb;
		vec3 direct = light * mix(sunlight, vec3(1.), .4) * (1.44 * visibility);
		result = mix(sky, surface(n, orbit, lod, day, direct), coverage);
	}

	// Analytic phase functions on top of Serenity's optical depth LUTs.
	// Use the tangent column outside the solid limb, with exponential
	// density falloff, and a tighter aerosol layer near the ground.
	float mu = -key_dir.z;
	float rayleigh = .75 * (1.0 + mu * mu);
	const float G = .67;
	float mie = (1.0 - G * G) / pow(1.0 + G * G - 2.0 * G * mu, 1.5);
	float altitude = max(.0, d - 1.) / shell_height;
	float horizon = exp(-altitude * 2.9);
	float twilight = exp(-abs(day + .012) * 13.0);
	float limb = exp(-n.z * 6.5);
	float scatter = mix(.27, 1.0, visibility) * horizon;
	vec3 sunset = vec3(1., .39, .075) * twilight * (.008 + 1.32 * exp(-5.2 * n.z));
	result += (haze * rayleigh * (.43 + .97 * limb) + sunset) * scatter;
	result += sunlight * mie * limb * (.76 * exp(-altitude * 6.0) + .17 * exp(-altitude * .72))
			* smoothstep(-.16, .72, day) * visibility;
	if (ring.y > .0) {
		result = draw_rings(result, n, axis, pixel);
	}
	return result;
}
