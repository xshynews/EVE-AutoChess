extends RefCounted

## All random draws are local to this recipe. Neither combat rolls nor the
## order in which the camera visits poses may affect the system.
enum Mood { AMARR, CALDARI, GALLENTE, MINMATAR, ABYSSAL }
enum Biome { TEMPERATE, GAS, LAVA, ICE, BARREN, PLASMA, STORM, OCEAN }
const BIOMES := ["Temperate", "Gas", "Lava", "Ice", "Barren", "Plasma", "Storm", "Ocean"]
const ROCKY := [Biome.TEMPERATE, Biome.OCEAN, Biome.LAVA, Biome.ICE, Biome.BARREN, Biome.PLASMA, Biome.STORM]
# Keep the material set resident across round changes. The first seven indices
# match the rows in scattering.png. Ocean shares the terrestrial material.
const LAND := preload("res://assets/space/planets/continents.png")
const BASALT := preload("res://assets/space/planets/basalt.png")
const REGOLITH := preload("res://assets/space/planets/regolith.png")
const CLOUDS := preload("res://assets/space/planets/clouds.png")
const SURFACES := [LAND, preload("res://assets/space/planets/belts.png"), BASALT,
		preload("res://assets/space/planets/ice.png"), REGOLITH, BASALT, CLOUDS, LAND]
const SHELL_HEIGHTS := [.017, .019, .035, .0125, .020, .050, .012, .015]
const NAMES := ["Amarr", "Caldari", "Gallente", "Minmatar", "Abyssal"]
const BACKGROUNDS := ["amarr_a03", "caldari_c07", "gallente_g03", "minmatar_dust", "abyssal_rift"]

# Centre of a dust lane in each equirectangular panorama, then its roll.
const LANES := {
	"amarr_a03": Vector3(.385, .48, -.32),
	"caldari_c07": Vector3(.754, .43, .40),
	"caldari_c02": Vector3(.19, .46, -.30),
	"caldari_c06": Vector3(.416, .40, -.39),
	"gallente_g03": Vector3(.235, .485, .48),
	"minmatar_dust": Vector3(.60, .465, -.44),
	"abyssal_rift": Vector3(.183, .436, .38),
	"nebula_duo": Vector3(.497, .496, .26),
}
# Dust, secondary filaments, fill light and sunlight (sRGB).
const PALETTES := [
	["ffb653", "875344", "ffd69c", "ffe6bc"],
	["75c9ef", "387482", "7ad6ff", "c5eaff"],
	["69e7ba", "9062c9", "84fae9", "d3fff1"],
	["ff7750", "c37a3e", "ffac7b", "ffceb0"],
	["9281ff", "346cce", "829fff", "dfd6ff"],
]

var system_seed: int
var mood: int
var panorama: Basis
var planet_side: float
var planet_height: float
var planet_radius: float
var sun_position: Vector2
var ring_tilt: float
var ring_open: float
var moon_radius: float
var surface_seed: float
var biome: Biome
var close_orbit: bool = false
var close_radius: float = 0.54


func _init(value: int, faction: int = -1, background_id: String = "") -> void:
	system_seed = value
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([value, "New Eden"])
	var roll := rng.randi_range(0, NAMES.size() - 1)
	mood = faction if faction >= 0 and faction < NAMES.size() else roll
	planet_side = -1.0 if rng.randf() < .5 else 1.0
	var high := rng.randf() < .5
	planet_height = (.325 if high else .63) + rng.randf_range(-.055, .055)
	var rings := rng.randf() < .21
	planet_radius = rng.randf_range(.115, .159) if rings else rng.randf_range(.177, .257)
	ring_tilt = rng.randf_range(.035, .19) * planet_side * (1.0 if high else -1.0)
	ring_open = rng.randf_range(.28, .48) if rings else 0.0
	moon_radius = rng.randf_range(.022, .042) if not rings and rng.randf() < .74 else 0.0
	var gas_giant := rings or rng.randf() < .045
	sun_position = Vector2(.5 - planet_side * rng.randf_range(.328, .386),
			rng.randf_range(-.095, -.045))
	surface_seed = rng.randf_range(1.0, 89.0)
	var lane: Vector3 = LANES.get(background_id, LANES[BACKGROUNDS[mood]])
	# World-space sphere, oriented for the default deployment and battle pitches.
	var longitude := (lane.x + rng.randf_range(-.035, .035)) * TAU
	var latitude := (.5 - lane.y + rng.randf_range(-.035, .035)) * PI
	var direction := Vector3(sin(longitude) * cos(latitude), sin(latitude), cos(longitude) * cos(latitude))
	var reference := Basis.from_euler(Vector3(-.838, -.12, 0.0))
	panorama = Basis.looking_at(direction) * Basis(Vector3.BACK, lane.z + rng.randf_range(-.22, .22)) * reference.inverse()
	biome = Biome.GAS if gas_giant else ROCKY[rng.randi_range(0, ROCKY.size() - 1)]
	var scale_rng := RandomNumberGenerator.new()
	scale_rng.seed = hash([value, "close_orbit"])
	close_orbit = (not rings) and scale_rng.randf() < 0.42
	close_radius = scale_rng.randf_range(0.46, 0.62)


func color(index: int) -> Color:
	return Color(PALETTES[mood][index])


func apply(material: ShaderMaterial) -> void:
	var names := ["dust", "filament", "air", "sunlight"]
	for i in names.size():
		material.set_shader_parameter(names[i], color(i))
	material.set_shader_parameter("panorama", panorama)
	material.set_shader_parameter("surface_seed", surface_seed)
	material.set_shader_parameter("biome", biome)
	material.set_shader_parameter("shell_height", SHELL_HEIGHTS[biome])
	material.set_shader_parameter("surface_map", SURFACES[biome])
	material.set_shader_parameter("moon_map", REGOLITH)
	material.set_shader_parameter("cloud_map", CLOUDS)
	material.set_shader_parameter("city_map", preload("res://assets/space/planets/cities.png"))
	material.set_shader_parameter("storm_map", preload("res://assets/space/planets/lightning.png"))
	material.set_shader_parameter("scatter_map", preload("res://assets/space/planets/scattering.png"))
	material.set_shader_parameter("ring_map", preload("res://assets/space/planets/rings.png"))
	material.set_shader_parameter("ring", Vector2(ring_tilt, ring_open))


## Projected sky coordinates use viewport fractions, radii use viewport height.
## Bound camera parallax to the side margins, including at extreme orbit angles.
func framing(eye: Transform3D, aspect: float) -> Dictionary:
	var offset := Vector2(eye.basis.z.x, eye.basis.z.y - .74)
	offset += Vector2(eye.origin.x, -eye.origin.z) * .002
	offset = offset.clamp(Vector2(-1, -1), Vector2.ONE)
	var high := planet_height < .5
	var x: float
	var y: float
	var radius: float
	if close_orbit:
		radius = close_radius
		y = clampf(planet_height + offset.y * .065, .28, .72)
		# Place center outside the viewport edge so a monumental planetary arc
		# sweeps across the flank while its inner limb stays clear of the board.
		var inner_margin := lerpf(.268, .305, smoothstep(.28, .72, y))
		x = .5 + planet_side * (inner_margin + radius / aspect) + offset.x * .022
	else:
		var inset := (.095 if ring_open > 0.0 else .068) - (.0 if high else .021)
		x = .5 + planet_side * (.5 - inset) + offset.x * .031
		y = clampf(planet_height + offset.y * .087, .235, .715)
		# The projected board widens toward the player. Budget less room for
		# the lower limb and allow for the entire radius of the outer ring.
		var margin := lerpf(.235, .174, smoothstep(.32, .60, y))
		var room := margin - minf(x, 1.0 - x)
		radius = minf(planet_radius, room * aspect / (1.95 if ring_open > 0.0 else 1.0))
	var sun := sun_position + offset * .014
	var moon_r := 0.0 if close_orbit else minf(moon_radius, aspect * .035)
	var moon_y := y + .355 if high else y - .355
	var moon_x := .5 + planet_side * (.366 if high else .327) + offset.x * .010
	# The top edge only catches spill from an off-screen star. Set the key
	# elevation in board space so even a vertical orbit cannot put it below Y=0.
	var right := eye.basis.x.slide(Vector3.UP).normalized()
	var ahead := Vector3.UP.cross(right)
	var toward_star := right * ((sun.x - .5) * aspect) + ahead * .39
	var key := eye.basis.inverse() * (toward_star + Vector3.UP * (.04 - sun.y)).normalized()
	return {
		"planet": Vector3(x, y, radius),
		"moon": Vector3(moon_x, moon_y, moon_r),
		"sun_pos": sun,
		"key_dir": key
	}
