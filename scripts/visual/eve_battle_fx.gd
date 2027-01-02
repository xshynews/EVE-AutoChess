extends Node3D

## Explicit presentation events only. A weapon cycle is never a skill cast.
signal skill_started(source: EveShip, serial: int, target_id: int)
signal skill_cancelled(source_id: int, serial: int)
signal skills_cleared

## Four rebuilt weapon families with shared shield/hull contact feedback.
## Electronic warfare uses persistent state-driven fields alongside weapon FX.
const Profiles := preload("res://scripts/visual/eve_weapon_fx_profiles.gd")
const CastProfiles := preload("res://scripts/starchess/sc_ship_vfx_profiles.gd")
const OPTICS := preload("res://scripts/starchess/sc_trigger_optics.gdshader")
const PLATE := 3 # Pass.PLATE in sc_trigger_fx
const CANOPY := 13 # Thermal hemisphere in sc_trigger_optics
const ROLL_TIME := .285
var _canopy_mesh: SphereMesh
var _spall_mesh: PrismMesh
const WEAPON_AUDIO := preload("res://scripts/core/eve_weapon_audio.gd")
const BAND := preload("res://scripts/visual/fx_combat_band.gdshader")
const BURST := preload("res://scripts/visual/fx_combat_burst.gdshader")
const AURA := preload("res://scripts/visual/fx_combat_aura.gdshader")
const STREAK := preload("res://scripts/visual/fx_artillery_streak.gdshader")
## ⚠️ 无人机组件**目前没有接进正式对局**（只有 `deploy_drone_squadron()` 一个入口，
##    全仓没有调用点）。这里刻意**不用 preload**：`eve_drone_squadron.gd` 顶部
##    preload 了 `drone_models.gd`，而后者把 7 个 .obj + 28 张贴图全写成 preload
##    （约 15MB）。preload 是编译期解析 ⇒ 每次进战斗场景都会连带加载这一整套，
##    哪怕无人机一个都不出现。
##    ⇒ 改成首次真正调用时才 load；等组件正式接入后再决定要不要换回 preload。
static var _drone_squadron_cache: GDScript = null

func _drone_squadron() -> GDScript:
	if _drone_squadron_cache == null:
		_drone_squadron_cache = load("res://scripts/visual/eve_drone_squadron.gd") as GDScript
	return _drone_squadron_cache

const ELECTRONIC := preload("res://scripts/visual/eve_electronic_fx.gd")
const EXHAUST_NOISE := preload("res://assets/vfx/combat/scourge/caustic_05c.png")
const TRAIL := preload("res://scripts/visual/fx_missile_trail.gdshader")
const LASER_BODY := preload("res://scripts/visual/fx_laser_body.gdshader")
const LASER_WAKE := preload("res://scripts/visual/fx_laser_wake.gdshader")
const LASER_POWER_END := 0.54 # fx_laser_power.gdshaderinc
const LASER_MIN_DOT := cos(deg_to_rad(25.0))
const LASER_MAX_JUMP := 0.35
const EVE_IMPACT := preload("res://scripts/visual/fx_eve_impact.gdshader")
const ARMOR_SHEAR := preload("res://scripts/visual/fx_impact.gdshader")
const KINETIC_ROUND := preload("res://scripts/visual/fx_kinetic_round.gdshader")
const HYBRID_WAKE := preload("res://scripts/visual/fx_hybrid_wake.gdshader")
const DEBRIS := preload("res://scripts/visual/fx_debris.gdshader")
const WarpIn := preload("res://scripts/visual/eve_warp_in_fx.gd")
const Wreck := preload("res://scripts/visual/eve_wreck_fx.gd")
const IMPACT_FIRE := preload("res://assets/vfx/combat/impact_fire.png")
const IMPACT_FIRE_FLOW := preload("res://assets/vfx/combat/impact_fire_flow.png")
const IMPACT_SPLASH := preload("res://assets/vfx/combat/impact_splash.png")
const IMPACT_SPLASH_FLOW := preload("res://assets/vfx/combat/impact_splash_flow.png")
const IMPACT_ELECTRIC := preload("res://assets/vfx/combat/impact_electric.png")
const IMPACT_ORANGE_RAMP := preload("res://assets/vfx/combat/impact_orange_ramp.png")
const IMPACT_HEAT_RAMP := preload("res://assets/vfx/combat/impact_heat_ramp.png")
const BEAM_MAP := preload("res://assets/vfx/combat/beam_profile.png")
const ELECTRIC_MAP := preload("res://assets/vfx/combat/electric_mask.png")
const PULSE_MAP := preload("res://assets/vfx/combat/pulse_stream.png")
const METERS_PER_UNIT := 1000.0
const MAX_FX := 140
const MAX_FLASHES := 16
const FLASH_LIFE := .240
const CONTACT_TIME := .060
const SPALL_START := .038
const SPALL_END := .385
const MIST_START := .150
const IMPACT_END := .400
const MAIN_BEAM_WIDTH := [.55, .70, .85, 1.12, 1.45]
const SCREEN_MAX_SCALE := 12.0
const SCREEN_MIN_PIXELS := {
	BAND: 18.0, AURA: 48.0, BURST: 28.0,
	KINETIC_ROUND: 4.0, STREAK: 4.0, LASER_BODY: 32.0, LASER_WAKE: 18.0, HYBRID_WAKE: 12.0, EVE_IMPACT: 32.0,
}
const FX_ENABLED_DEFAULT := true
const MISSILE_BURST_INTERVAL := 0.18
const MISSILE_COAST_TIME := EveCombatCore.MISSILE_COAST_TIME
const MISSILE_GLOW_RISE_TIME := 0.68
# Match the launch transient to the visibly lit jet, after the silent cold coast.
const MISSILE_AUDIO_IGNITION_POWER := 0.20
const MISSILE_AUDIO_IGNITION_BRIGHTNESS := 0.18
# Shared damage-feed semantics, independent of the new weapon art direction.
const QUALITY_COLORS: Array[Color] = [
	Color(0.44, 0.52, 0.56), Color(0.62, 0.70, 0.72), Color(0.70, 0.82, 0.86),
	Color(0.55, 0.78, 0.82), Color(0.35, 0.70, 0.90),
	Color(0.85, 0.68, 0.28), Color(0.95, 0.45, 0.30),
]
static var shield_decal_mid_color := Color(0.05, 0.30, 1.0)
static var shield_decal_high_color := Color(0.32, 0.70, 1.0)
var fx_enabled := true
var screen_compensation := true
var paused := false
var playback_rate := 1.0
var _clock := 0.0
var _serial := 0
var _fx: Array[Dictionary] = []
var _advancing_fx := false
var _flashes: Array[HullFlash] = []
var _flights: Dictionary = {}
var _cannon_salvos: Array[Dictionary] = []
var _ribbon_mesh: PlaneMesh
var _quad_mesh: QuadMesh
var stats := {"laser": 0, "hybrid": 0, "proj": 0, "missile": 0, "suppression": 0, "jam": 0, "destruction": 0, "drone": 0}
var laser_tint := Color(1.0, 0.80, 0.38)
var electronic: Node3D
var _electronic_visuals: Array[WeakRef] = []
var _electronic_relations := {}
var _suppression_link_style := 0
var weapon_audio: WEAPON_AUDIO
var _skill_focus := false

const LiveSkill := preload("res://scripts/visual/skill_proto/live.gd")
const SkillDrone := preload("res://scripts/visual/skill_proto/drone.gd")
const SkillField := preload("res://scripts/visual/skill_proto/field.gd")
const Showcase := preload("res://scripts/visual/skill_proto/stages/showcase.gd")
const Hyperion := preload("res://scripts/visual/skill_proto/batch2/hyperion.gd")
const Tempest := preload("res://scripts/visual/skill_proto/batch2/tempest.gd")
const Maelstrom := preload("res://scripts/visual/skill_proto/batch2/maelstrom.gd")
const Megathron := preload("res://scripts/visual/skill_proto/batch2/megathron.gd")

# The live stage uses the same joined edges as Showcase. Keep preview
# scripts independent and let the original stage own its choreography.
class LiveBatch1 extends "res://scripts/visual/skill_proto/stages/batch1.gd":
	var _strips := Showcase.StripBuffer.new()
	var _curve_points := Showcase.CurveBuffer.new(32)

	func _instance(mesh: Mesh, shader: Shader) -> MeshInstance3D:
		return super._instance(_strips.mesh if mesh == _lines else mesh,shader)

	func ribbon(points: PackedVector3Array, radius: float, tint: Color, gain: float,
			tail := 1., head := 1., gaps := -.1) -> void:
		_strips.ribbon(points,radius*.72,tint,gain*combat.accent,tail,head,gaps,view.origin)

	func segment(a: Vector3, b: Vector3, radius: float, tint: Color, gain: float, tail := .08) -> void:
		_strips.segment(a,b,radius*.72,tint,gain*combat.accent,tail,view.origin)

	func burst(origin: Vector3, age: float, tint: Color, count: int, reach: float, seed_id: int, push := Vector3.ZERO) -> void:
		_strips.burst(origin,age,tint,count,reach,seed_id,push,view.origin,true,combat.accent)

	func curve(a: Vector3, b: Vector3, c: Vector3, d: Vector3, start: float, stop: float,
			width: float, color: Color, power: float, tail := .04) -> void:
		if start >= stop or power < .002 or power*combat.accent < .002: return
		ribbon(_curve_points.sample(a,b,c,d,start,stop),width,color,power,tail)

	func end_frame() -> void:
		_strips.flush()
		super.end_frame()


# Batch 2's plate shader consumes the same UV2 tags as its tethers. Keep
# the stage's original effect, materials, plate MultiMesh and hull samples.
# Only the four dynamic triangle streams use packed uploads in combat.
class HyperionDraw extends "res://scripts/visual/skill_proto/batch2/hyperion.gd":
	var _targets: Dictionary[Shader, ArrayMesh] = {}
	var _target: ArrayMesh
	var _arrays: Array = []
	var _positions := PackedVector3Array()
	var _colors := PackedColorArray()
	var _uv := PackedVector2Array()
	var _tags := PackedVector2Array()
	static var _quad_indices: Dictionary[int, PackedInt32Array] = {}
	var _count := 0
	var _points := PackedVector3Array()
	var _last_view: Transform3D

	func _init(original: Hyperion) -> void:
		f = original.f
		models = original.models
		rest = original.rest
		anchors = original.anchors
		sockets = original.sockets
		spine = original.spine
		vents = original.vents
		plates = original.plates
		materials = original.materials
		_arrays.resize(Mesh.ARRAY_MAX)
		_points.resize(26)
		# arrange() creates the armor instance before the plate MultiMesh.
		# Preserve that draw order and create the other passes on first use.
		surfaces = original.surfaces
		for child in f.fleet.get_children():
			if child is MeshInstance3D and child.mesh == surfaces[ARMOR]:
				var armor := ArrayMesh.new()
				child.mesh = armor
				_targets[ARMOR] = armor
				surfaces[ARMOR] = armor
				break
		time = -INF

	# All streams consist of (a,b,c), (a,c,d), including the 25 quads
	# per exhaust strand. The count is bounded by the authored pass.
	static func _indices_for(count: int) -> PackedInt32Array:
		if _quad_indices.has(count): return _quad_indices[count]
		var indices := PackedInt32Array()
		indices.resize((count >> 2)*6)
		var k := 0
		for j in range(0,count,4):
			indices[k] = j
			indices[k+1] = j+1
			indices[k+2] = j+2
			indices[k+3] = j
			indices[k+4] = j+2
			indices[k+5] = j+3
			k += 6
		_quad_indices[count] = indices
		return indices

	func sample(original: Hyperion, sample_time: float) -> void:
		# Plate poses and light inputs are functions of sample time. The
		# camera also drives the strips. The parent still follows the hull.
		if time == sample_time and f.view == _last_view: return
		_last_view = f.view
		f.begin_frame()
		time = sample_time
		eye = f.view.basis
		models[0].position = rest[0]
		draw(time)
		finish()
		f.end_frame()
		original.active_plates = active_plates
		original.time = time
		original.eye = eye

	func use(shader: Shader, priority := 0) -> void:
		finish()
		_gain_scale = f.combat.accent
		if not _targets.has(shader):
			var instance := MeshInstance3D.new()
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var surface := ArrayMesh.new()
			instance.mesh = surface
			var material := ShaderMaterial.new()
			material.shader = shader
			material.render_priority = priority
			instance.material_override = material
			f.fleet.add_child(instance)
			materials[shader] = material
			surfaces[shader] = surface
			_targets[shader] = surface
		_target = _targets[shader]
		materials[shader].set_shader_parameter(&"clock",time)

	func _resize(size: int) -> void:
		_positions.resize(size)
		_colors.resize(size)
		_uv.resize(size)
		_tags.resize(size)

	func finish() -> void:
		if not _target: return
		if _target.get_surface_count(): _target.clear_surfaces()
		if _count:
			_resize(_count)
			_arrays[Mesh.ARRAY_VERTEX] = _positions
			_arrays[Mesh.ARRAY_COLOR] = _colors
			_arrays[Mesh.ARRAY_TEX_UV] = _uv
			_arrays[Mesh.ARRAY_TEX_UV2] = _tags
			_arrays[Mesh.ARRAY_INDEX] = _indices_for(_count)
			_target.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,_arrays)
			_arrays.fill(null)
			_count = 0
		_target = null

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color, gain: float,
			param := 0., u := 0., v := 1.) -> void:
		var j := _count
		_count += 4
		if _count > _positions.size(): _resize(_count+252)
		_positions[j] = a
		_positions[j+1] = b
		_positions[j+2] = c
		_positions[j+3] = d
		_uv[j] = Vector2(u,0.)
		_uv[j+1] = Vector2(u,1.)
		_uv[j+2] = Vector2(v,1.)
		_uv[j+3] = Vector2(v,0.)
		var tag := Vector2(gain*_gain_scale,param)
		for k in 4:
			_colors[j+k] = tint
			_tags[j+k] = tag

	func _exhaust(p: Vector3, index: int, gain: float) -> void:
		# Same 26 samples and operation order as Hyperion._exhaust. Hoist
		# the strand's seed, wind and rotation rate out of the point loop.
		for j in 9:
			var id := index*13+j
			var phase := r(id+23)*TAU
			var ion := j >= 6
			var height := (1.69+r(id+8)*.92+.18*index)*(.68+.31*gain)
			var width := .4+.21*r(id+31)
			if ion:
				height *= 1.18
				width *= .69
			var root := p+Z.rotated(Y,phase)*(.29 if ion else .18)
			var seed_value := r(id)
			var twist := 3.9+seed_value*2.2
			var rotation := time*(3.+seed_value*2.)
			var drift := .55+.36*sin(time*4.+phase)
			for k in 26:
				var u := k/25.
				var curl := Z.rotated(Y,phase+u*twist-rotation)*u*(.23+.19*u)
				_points[k] = root+Y*u*height+curl-X*u*u*drift
			path(_points,width,width*.52,COBALT if ion else AMBER,gain*(.64+.3*seed_value),1.+id*.02)


class LiveBatch2 extends "res://scripts/visual/skill_proto/stages/batch2.gd":
	var _writer: HyperionDraw

	func advance(delta: float) -> void:
		if not live or not effect is Hyperion:
			super.advance(delta)
			return
		if not _writer:
			_writer = HyperionDraw.new(effect as Hyperion)
		t = minf(t+delta,combat.length)
		playing = t < LENGTHS[skill]
		_writer.sample(effect as Hyperion,t)


const RAY_SHADERS := [BAND, AURA, LASER_BODY, LASER_WAKE, KINETIC_ROUND, HYBRID_WAKE, STREAK]
const GUIDE_SHADERS := [SkillField.BEAM, SkillField.LANE]
const CONTACT_SHADERS := [SkillField.RING, SkillField.FLARE]
const GUIDE_STYLES := [2, 3, 5, 6]
const CONTACT_STYLES := [1, 4, 7]
const SKILL_STAGES := [
	Showcase,
	LiveBatch1,
	LiveBatch2,
	preload("res://scripts/visual/skill_proto/stages/batch3.gd"),
	preload("res://scripts/visual/skill_proto/stages/batch4.gd"),
	preload("res://scripts/visual/skill_proto/stages/batch5.gd"),
	preload("res://scripts/visual/skill_proto/stages/batch6.gd"),
	preload("res://scripts/visual/skill_proto/stages/batch7.gd"),
]
var live_skills := {}
var live_combat := false
var _orbit: EveOrbitCamera
var _flagship_impacts := {}
var _skill_contacts := {}
var _salvo_flare_positions := PackedVector3Array()
var _contact_centers := PackedVector3Array()
var _contact_ranges := PackedFloat64Array()
var _expired_skills: Array[Vector2i] = []
static var _stage_slots: Dictionary[String, Vector2i] = {}
static var _primed: Dictionary[Shader, ShaderMaterial] = {}
static var _warmed := false

# Combat-only variants of the additive ray shaders. Their final function is
# fragment(). Feather per pixel so a near miss keeps its world endpoints,
# including the laser's frozen wake. Preview materials stay shared as-is.
static var _deck_shaders: Dictionary[Shader, Shader] = {}


func _beam_shader(source: Shader) -> Shader:
	return _deck_shader(source) if live_combat else source


static func _deck_shader(source: Shader) -> Shader:
	if not _deck_shaders.has(source):
		var shader := Shader.new()
		var code := source.code
		var fade := "\n\tALPHA *= 1.0 - smoothstep(824.0, 880.0, SCREEN_UV.y * 1080.0);\n"
		shader.code = code.insert(code.rfind("}"), fade)
		_deck_shaders[source] = shader
	return _deck_shaders[source]


static func _index_stages() -> void:
	if not _stage_slots.is_empty(): return
	for batch in SKILL_STAGES.size():
		var names: Array = SKILL_STAGES[batch].SHIPS
		for index in names.size():
			_stage_slots[names[index]] = Vector2i(batch, index)


func prewarm_combat_fx() -> void:
	if _warmed or DisplayServer.get_name() == "headless": return
	_warmed = true
	SkillDrone.preload_catalogue()
	Showcase.prewarm_samples()
	# Keep all probes under a single disabled, invisible owner until the
	# first draw. No probe nodes enter the static resource caches.
	var geometry := SkillField.new()
	geometry.live = true
	geometry.hide()
	geometry.process_mode = Node.PROCESS_MODE_DISABLED
	geometry.build_live(null)
	LiveSkill.share_geometry(geometry)
	for mesh: Mesh in [geometry._quad, geometry._ball, geometry._tube]:
		mesh.get_rid()
	_mesh_setup()
	_missile_geometry()
	_index_stages()
	# Staging precedes bind_combat, so request the deck variants explicitly.
	for source: Shader in RAY_SHADERS + GUIDE_SHADERS + [SkillField.RIBBON, TRAIL]:
		_prime_material(_deck_shader(source))
	for shader: Shader in [BURST, EVE_IMPACT, ARMOR_SHEAR, DEBRIS, OPTICS, SkillField.RING,
			SkillField.FLARE, SkillField.SHELL, SkillField.MISSILE, SkillDrone.PLATING,
			Showcase.RAVEN_SHIELD, Showcase.RAVEN_CRUST, Showcase.RAVEN_ASH, Showcase.RAVEN_FIRE,
			Tempest.BREECH, Tempest.CORDITE, Tempest.MUZZLE, Tempest.TRACER,
			Maelstrom.CRACK, Maelstrom.CARBON, Maelstrom.FLAK,
			Megathron.COIL, Megathron.PLASMA, Megathron.RESIDUE,
			LiveBatch1.PHASE, LiveBatch1.SIGIL, LiveBatch1.LENS, LiveBatch1.VORTEX, LiveBatch1.WAKE,
			SkillField.RIBBON, Hyperion.ARMOR, Hyperion.HEAT, Hyperion.REACTOR, Hyperion.PRESSURE]:
		_prime_material(shader)
	# Pair the shaders with the two actual vertex layouts so the renderer
	# sees the pipelines during staging, including Scythe's portal passes.
	var stream := ArrayMesh.new()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO,Vector3.RIGHT,Vector3.UP])
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray([Color.WHITE,Color.WHITE,Color.WHITE])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO,Vector2.RIGHT,Vector2.UP])
	arrays[Mesh.ARRAY_TEX_UV2] = arrays[Mesh.ARRAY_TEX_UV]
	stream.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	for shader: Shader in [Tempest.BREECH,Tempest.CORDITE,Tempest.MUZZLE,Tempest.TRACER,
			Maelstrom.CRACK,Maelstrom.CARBON,Maelstrom.FLAK,Megathron.COIL,Megathron.PLASMA,
			Hyperion.ARMOR,Hyperion.HEAT,Hyperion.REACTOR,Hyperion.PRESSURE,_deck_shader(SkillField.RIBBON)]:
		_prime_instance(geometry,stream,shader)
	for shader: Shader in [LiveBatch1.SIGIL,LiveBatch1.LENS,LiveBatch1.VORTEX,LiveBatch1.WAKE,
			SkillField.RING,SkillField.FLARE,Showcase.RAVEN_CRUST,Showcase.RAVEN_ASH,Showcase.RAVEN_FIRE]:
		_prime_instance(geometry,geometry._quad,shader)
	for shader: Shader in [SkillField.SHELL,SkillField.MISSILE,Showcase.RAVEN_SHIELD]:
		_prime_instance(geometry,geometry._ball,shader)
	if is_inside_tree():
		add_child(geometry)
		RenderingServer.frame_post_draw.connect(geometry.queue_free, Object.CONNECT_ONE_SHOT)
	else:
		geometry.free()


static func _prime_instance(owner_node: Node3D, geometry: Mesh, shader: Shader) -> void:
	var probe := MeshInstance3D.new()
	probe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	probe.mesh = geometry
	probe.material_override = _primed[shader]
	owner_node.add_child(probe)


static func _prime_material(shader: Shader) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.get_rid()
	# Force the first uniform reflection here, before the stage calls
	# get_shader_parameter() on its first rendered sample.
	shader.get_shader_uniform_list()
	_primed[shader] = mat


# Each primed material has a single consumer. Later instances share only
# the shader, so an age, tint or texture can never leak between effects.
static func _take_material(shader: Shader) -> ShaderMaterial:
	if _primed.has(shader):
		var ready_mat := _primed[shader]
		_primed.erase(shader)
		return ready_mat
	var mat := ShaderMaterial.new()
	mat.shader = shader
	return mat


# A flash follows a point in the banked hull's frame. A volley can heat
# the same spot repeatedly without adding several lights at that point.
class HullFlash extends OmniLight3D:
	var anchor: Node3D
	var local_point: Vector3
	var local_sweep := Vector3.ZERO
	var owner_id := 0
	var peak := 0.
	var age := 0.
	var duration := FLASH_LIFE

	func _init() -> void:
		shadow_enabled = false
		omni_attenuation = 1.65
		light_indirect_energy = 0.
		light_volumetric_fog_energy = .12
		hide()

	func release() -> void:
		hide()
		light_energy = 0.
		anchor = null
		owner_id = 0

	func advance(dt: float) -> void:
		age += dt
		if age < 0.:
			light_energy = 0.
			return
		if age >= duration or (anchor != null and (not is_instance_valid(anchor)
				or not anchor.is_visible_in_tree() or anchor.is_queued_for_deletion())):
			release()
			return
		var u := age / duration
		if is_instance_valid(anchor):
			global_position = anchor.to_global(local_point + local_sweep * smoothstep(.14, .94, u))
		# A narrow peak leaves the bevels lit at lower power as the hot spot travels.
		var heat := .62 + .38 * smoothstep(0., .19, u) - .49 * smoothstep(.24, .54, u)
		light_energy = peak * heat * (1. - smoothstep(.43, 1., u))


func _flash(at: Vector3, normal: Vector3, tint: Color, power: float, reach: float,
		visual: Node3D, owner_id := 0, age := 0., duration := FLASH_LIFE) -> void:
	if not fx_enabled or age >= duration or not is_inside_tree(): return
	# Short-range motor lights stay at the nozzle.
	var lift := clampf(.09 * reach, .42, .56) if reach >= 4.5 else .2 * reach
	var point := at + normal.normalized() * lift
	var anchor := visual
	if visual is EveShipVisual and is_instance_valid(visual.hull_root):
		anchor = visual.hull_root
	var slot: HullFlash
	var weakest: HullFlash
	for lamp in _flashes:
		if not lamp.visible:
			slot = lamp
		elif lamp.anchor == anchor and lamp.duration == duration and lamp.global_position.distance_squared_to(point) < reach * reach * .0625:
			# Reheat nearby plating instead of stacking four coincident pools.
			slot = lamp
			break
		elif not weakest or lamp.light_energy < weakest.light_energy:
			weakest = lamp
	if not slot:
		if _flashes.size() < MAX_FLASHES:
			slot = HullFlash.new()
			add_child(slot)
			_flashes.append(slot)
		else:
			slot = weakest
	slot.anchor = anchor
	slot.local_point = anchor.to_local(point) if is_instance_valid(anchor) else point
	slot.local_sweep = Vector3.ZERO
	if visual is EveShipVisual and reach >= 4.5:
		var tangent: Vector3 = visual.fx_basis_world().x.slide(normal)
		slot.local_sweep = anchor.global_basis.inverse() * tangent * minf(.65, visual.fx_hull_span() * .16)
	slot.global_position = point
	slot.owner_id = owner_id
	slot.light_color = tint
	slot.omni_range = reach
	slot.peak = power
	slot.duration = duration
	slot.age = age
	slot.show()
	slot.advance(0.)


func _armor_light(at: Vector3, normal: Vector3, tint: Color, tier: int,
		hull: Node3D, owner_id := 0, age := 0., duration := FLASH_LIFE, gain := 1.,
		incoming := Vector3.ZERO) -> void:
	var weight := (clampi(tier, 1, 5) - 1) * .25
	var face := (normal + incoming * 1.35).normalized()
	_flash(at, face, tint.lerp(Color.WHITE, .06), lerpf(14., 21., weight) * gain,
			lerpf(4.5, 6.2, weight), hull, owner_id, age, duration)


# Casts and impacts share the same banked geometry. Leave the ship's own
# overlays alone, including any promotion or skill already in progress.
func copy_plates(parent: Node3D, hull: EveShipVisual, material: ShaderMaterial) -> Array:
	var plates := []
	for surface: Dictionary in hull._fx_surfaces:
		if not is_instance_valid(surface.node) or not surface.node.is_inside_tree() or not surface.node.mesh: continue
		var source: MeshInstance3D = surface.node
		var echo := MeshInstance3D.new()
		echo.mesh = source.mesh
		echo.material_override = material
		echo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		echo.hide()
		parent.add_child(echo)
		plates.append({"source":source, "copy":echo})
	return plates


func sync_plates(plates: Array, energy: float) -> void:
	for plate: Dictionary in plates:
		var echo: MeshInstance3D = plate.copy
		echo.visible = energy > .002 and is_instance_valid(plate.source) and plate.source.is_visible_in_tree()
		if echo.visible:
			echo.global_transform = plate.source.global_transform


# This is a banked hull envelope, independent of the impact flash and
# projectile. The direction is expressed in its unscaled unit sphere.
func make_canopy(parent: Node3D, tint: Color) -> MeshInstance3D:
	if not _canopy_mesh:
		_canopy_mesh = SphereMesh.new()
		_canopy_mesh.radius = 1.
		_canopy_mesh.height = 2.
		_canopy_mesh.radial_segments = 48
		_canopy_mesh.rings = 24
	var mat := _take_material(OPTICS)
	mat.render_priority = 3 + CANOPY
	mat.set_shader_parameter("optic", CANOPY)
	mat.set_shader_parameter("ink", tint)
	var shell := MeshInstance3D.new()
	shell.mesh = _canopy_mesh
	shell.material_override = mat
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.hide()
	parent.add_child(shell)
	return shell


func sync_canopy(shell: MeshInstance3D, hull: EveShipVisual, incoming: Vector3, age: float, gain := 1.) -> void:
	var heat := smoothstep(.074, .113, age) * (1. - smoothstep(.174, ROLL_TIME, age))
	shell.visible = heat > .001
	if not shell.visible: return
	var axes := hull.fx_basis_world()
	var half_span := hull.fx_hull_span() * .5
	var radii := Vector3(hull.fx_transverse_extent(axes.x), hull.fx_transverse_extent(axes.y),
			hull.fx_transverse_extent(axes.z)) * 1.09 + Vector3.ONE * half_span * .14
	shell.global_transform = Transform3D(axes * Basis.from_scale(radii), hull.fx_center_world())
	shell.material_override.set_shader_parameter("impact_dir", axes.transposed() * incoming)
	shell.material_override.set_shader_parameter("age", age)
	shell.material_override.set_shader_parameter("energy", .40 * heat * gain)


func roll_plates(plates: Array, hull: EveShipVisual, at: Vector3, normal: Vector3, age: float,
		strength: float, incoming := Vector3.ZERO) -> void:
	if plates.is_empty(): return
	if age < 0. or age >= ROLL_TIME or normal.is_zero_approx() \
			or not is_instance_valid(hull) or not hull.is_visible_in_tree():
		sync_plates(plates, 0.)
		return
	var frame := hull.fx_basis_world()
	var tangent := frame.x.slide(normal)
	if tangent.length_squared() < .01:
		tangent = frame.z.slide(normal)
	var phase := age / ROLL_TIME
	var energy := strength * (.27 + .73 * smoothstep(0., .055, age)) * (1. - smoothstep(.095, ROLL_TIME, age))
	var mat: ShaderMaterial = plates[0].copy.material_override
	mat.set_shader_parameter("origin", at)
	mat.set_shader_parameter("radius", hull.fx_hull_span() * .5)
	mat.set_shader_parameter("scan_axis", tangent.normalized())
	mat.set_shader_parameter("impact_dir", normal)
	mat.set_shader_parameter("incoming_dir", incoming)
	mat.set_shader_parameter("phase", phase)
	mat.set_shader_parameter("age", age)
	mat.set_shader_parameter("energy", energy)
	sync_plates(plates, energy)


func _start_roll(group: Dictionary, hull: EveShipVisual, at: Vector3, normal: Vector3,
		incoming: Vector3, tint: Color, delay: float) -> void:
	if group.t - delay >= ROLL_TIME or group.get("anchors", {}).get("packet_index", 0) > 0:
		return
	if live_combat and group.gain <= .26: return
	var mat := _take_material(OPTICS)
	mat.render_priority = 3 + PLATE
	mat.set_shader_parameter("optic", PLATE)
	mat.set_shader_parameter("ink", tint)
	mat.set_shader_parameter("trim", tint.lerp(Color.WHITE, .78))
	var local := hull.fx_basis_world().transposed()
	group.roll = {"plates":copy_plates(group.node, hull, mat), "hull":hull, "start":delay,
			"local_point":hull.hull_root.to_local(at), "local_dir":local * normal, "incoming":local * incoming}
	if live_combat and group.lead > .35:
		group.roll.shell = make_canopy(group.node, tint)
	_sync_roll(group)


func _sync_roll(group: Dictionary) -> void:
	var roll: Dictionary = group.roll
	var age: float = group.t - roll.start
	if age >= ROLL_TIME or not is_instance_valid(roll.hull) or not roll.hull.is_inside_tree():
		for plate in roll.plates:
			plate.copy.hide()
			plate.copy.queue_free()
		if roll.has("shell"):
			roll.shell.hide()
			roll.shell.queue_free()
		group.erase("roll")
		return
	var axes: Basis = roll.hull.fx_basis_world()
	var incoming: Vector3 = axes * roll.incoming
	roll_plates(roll.plates, roll.hull, roll.hull.hull_root.to_global(roll.local_point),
			axes * roll.local_dir, age, .86 * group.gain, incoming)
	if roll.has("shell"):
		sync_canopy(roll.shell, roll.hull, incoming, age, group.gain)


# Use the orbit's engagement distance as the midpoint of the depth ramp.
# Bound it so a zoomed-out overview still resolves distant guns as pinpoints.
func _focus_distance() -> float:
	return clampf(_orbit.get_distance(), 22., 60.) if is_instance_valid(_orbit) else 44.


func _near_weight(at: Vector3) -> float:
	var camera := get_viewport().get_camera_3d()
	if not camera: return .5
	return smoothstep(.80, 1.24, _focus_distance() / maxf(.01, camera.global_position.distance_to(at)))


func _exposure(at: Vector3) -> float:
	return lerpf(.60, 1.15, _near_weight(at))


# Resolve the upper flank, then check the sight line for an occluding rib.
# A split hull can be empty at its bounds centre. fx_contact_world samples
# the nearest real triangle in that case.
func cast_surface(hull: EveShipVisual, camera: Camera3D, aim: Vector3) -> Vector3:
	var eye := camera.global_position
	var toward_eye := hull.fx_center_world().direction_to(eye)
	var flank := (toward_eye * .82 + Vector3.UP * .34).normalized()
	var start := aim + flank * hull.fx_hull_span()
	var hit := hull._fx_ray_surface(start, aim)
	var point: Vector3 = hit.point if hit else hull.fx_contact_world(start)
	# On a narrow spine the upper ray can still skim the silhouette. Move
	# inward on the same visible plate, retaining the first ray on open hulls.
	var inward := hull._fx_ray_surface(eye, point.lerp(aim, .58))
	if inward and inward.point.distance_to(point) < hull.fx_hull_span() * .10:
		return inward.point
	return hull._fx_ray_surface(eye, point).get("point", point)


func flash_cast(hull: EveShipVisual, tint: Color, age: float, aim := Vector3.INF, contact := Vector3.INF) -> Dictionary:
	if not fx_enabled or age >= IMPACT_END or not is_instance_valid(hull): return {}
	var center := hull.fx_center_world()
	var camera := get_viewport().get_camera_3d()
	if not contact.is_finite() and live_combat and camera:
		contact = cast_surface(hull, camera, center)
	if contact.is_finite():
		var incident := camera.global_position.direction_to(contact) if camera else Vector3.DOWN
		var face := _contact_normal(hull, contact, incident, false)
		_armor_light(contact, face, tint, hull.ship.cost, hull, 0, age)
		return {"origin":contact, "normal":face}
	if not aim.is_finite() or aim.distance_squared_to(center) < .01:
		aim = center + hull.fx_basis_world().x * hull.fx_hull_span()
	var frames := hull.fx_mount_frames_world(aim, 1, true)
	var at: Vector3 = frames[0].origin if frames else hull.fx_mount_world(aim)
	var normal: Vector3 = frames[0].normal if frames else _contact_normal(hull, at, aim.direction_to(at), false)
	_armor_light(at, normal, tint, hull.ship.cost, hull, 0, age)
	return {"origin":at, "normal":normal}


func _weapon_color(weapon: StringName, tint: Color = Color.WHITE) -> Color:
	match weapon:
		&"hybrid": return Color(.38, .88, 1.)
		&"proj": return Color(1., .83, .61)
		&"missile": return Color(1., .54, .22)
		_: return tint


func _ready() -> void:
	# Arena -> Effects -> BattleFx. Standalone weapon previews have no orbit rig.
	var arena := get_parent().get_parent() as EveBattleArena
	if arena != null:
		prewarm_combat_fx()
		_orbit = arena.orion_cam
		arena.ship_visual_ready.connect(_on_ship_visual_ready)


func _on_ship_visual_ready(_id: int, visual: EveShipVisual) -> void:
	if fx_enabled and not live_combat and DisplayServer.get_name() != "headless":
		LiveSkill.prewarm_hull(visual)
	if not fx_enabled or (not visual.board_mode and visual.ship.team == 0):
		return
	# Campaign placement rebuilds the whole allied fleet on every drag. Leave
	# unchanged slots alone when their previous visual is pending deletion.
	if visual.ship.team == 0:
		for old in visual.get_parent().get_children():
			if old is EveShipVisual and old.is_queued_for_deletion() and old.ship.team == 0 \
					and old.ship.ship_key == visual.ship.ship_key and old.position.is_equal_approx(visual.position):
				return
	WarpIn.play(self, visual, visual.ship.team)


func present_skill(e: Dictionary, ships: Array, visuals: Dictionary, view: Camera3D) -> void:
	var id := Vector2i(e.source_id,e.serial)
	if e.kind == "start":
		for s: EveShip in ships:
			if s.id == id.x:
				skill_started.emit(s,id.y,e.target_id)
				break
		# 阿尔格斯级延长既有无人机只算一次施法监听，不重新播放部署特效。
		if bool(e.get("extend", false)): return
		if not fx_enabled or not is_instance_valid(visuals.get(id.x)): return
		_index_stages()
		var slot: Vector2i = _stage_slots.get(String(e.ship), Vector2i(-1, -1))
		if slot.x < 0:
			push_error("Missing skill prototype for %s" % e.ship)
			return
		var field: SkillField = SKILL_STAGES[slot.x].new()
		field.name = "Skill_%s_%d" % [e.ship,id.y]
		field.live = true
		field.combat = LiveSkill.new()
		field.process_mode = Node.PROCESS_MODE_DISABLED
		add_child(field)
		live_skills[id] = field
		field.combat.setup(field,e,visuals,view,slot.y)
		if live_combat:
			field._line_material.shader = _beam_shader(SkillField.RIBBON)
		# Evolved casts have a timed bow discharge in the trigger controller.
		var caster: EveShipVisual = field.combat.source
		if EveShipVisual.LEVEL.tier(int(caster.ship.get_meta(EveShipVisual.LEVEL.META, 0))) == 0:
			flash_cast(caster, CastProfiles.equip_proc(e.ship).ink, 0., e.to / METERS_PER_UNIT)
		if caster.ship.cost == 5:
			_flagship_impacts[id] = true
	elif e.kind == "cancel":
		skill_cancelled.emit(id.x,id.y)
		_drop_skill(id)
	elif live_skills.has(id):
		var cast: LiveSkill = live_skills[id].combat
		cast.accept(e)
		if e.kind == "shot":
			# Thorax adds two seconds of rounds per kill. Follow the actual
			# volley count, including further extensions during the same cast.
			if cast.key == "thorax" and cast.first.count > 0:
				cast.extra_fire_time = maxf(cast.extra_fire_time, 5.0 * (float(e.count) / cast.first.count - 1.0))
			var caster: EveShipVisual = live_skills[id].combat.source
			flash_cast(caster, CastProfiles.equip_proc(e.ship).ink, 0., e.to / METERS_PER_UNIT)
		# Only the first damaging contact of a cast, even for volleys and area attacks.
		if e.kind in ["impact", "area"] and e.get("amount", 0.0) > 0.0 \
				and _flagship_impacts.erase(id) and fx_enabled and is_instance_valid(_orbit):
			_orbit.add_shake(0.85, 0.30)


func sync_skills(time: float) -> void:
	for id: Vector2i in live_skills:
		var field: SkillField = live_skills[id]
		field.combat.suppress_spikes = live_combat
		if not field.combat.draw_at(time):
			_expired_skills.append(id)
			continue
		if live_combat and not field._used.is_empty():
			_filter_guides(field)
		if field._used.has(SkillField.MISSILE):
			_shape_salvo(field)
		if _skill_contacts.has(id):
			_filter_contact_layers(field, _skill_contacts[id])
	for id in _expired_skills:
		_drop_skill(id)
	_expired_skills.clear()


func _filter_guides(field: SkillField) -> void:
	# The live skill stage repopulates its own designation and perimeter
	# rings every frame, independently of the trigger controller.
	var guide := 1. - smoothstep(.012, .045, field.combat.age)
	# The Rokh stage charges five launcher sockets at regular intervals.
	# Keep their illumination on the metal, remove the floating charge
	# discs and pins. Exhaust flares and distant EMP contacts stay intact.
	var rack: bool = field.combat.key == "rokh" and field.combat.age < 1.18
	if rack:
		for i in int(field._used.get(LiveSkill.SIGIL, 0)):
			var disc: MeshInstance3D = field._pool[LiveSkill.SIGIL][i]
			if disc.material_override.get_shader_parameter("mode") == 4:
				disc.hide()
	if not field.combat.grades_layers:
		var reach := field.extent.length() + .4 if rack else 0.
		for i in int(field._used.get(SkillField.FLARE, 0)):
			var flare: MeshInstance3D = field._pool[SkillField.FLARE][i]
			if rack and flare.position.distance_to(field.caster) <= reach:
				flare.hide()
			flare.material_override.set_shader_parameter(&"spikes", 0.)
	for i in int(field._used.get(SkillField.RING, 0)):
		var ring: MeshInstance3D = field._pool[SkillField.RING][i]
		var mat := ring.material_override as ShaderMaterial
		if mat.get_shader_parameter("style") not in GUIDE_STYLES: continue
		if guide <= .002:
			ring.hide()
		else:
			mat.set_shader_parameter("gain", mat.get_shader_parameter("gain") * guide)
	for shader: Shader in GUIDE_SHADERS:
		for i in int(field._used.get(shader, 0)):
			var ray: MeshInstance3D = field._pool[shader][i]
			if ray.material_override.shader == shader:
				ray.material_override.shader = _beam_shader(shader)


# Skill salvos rebuild their curved paths and pooled +Y casings every frame.
# Keep their path endpoints, replacing just the round flare at each nozzle.
func _shape_salvo(field: SkillField) -> void:
	var cast: LiveSkill = field.combat
	var source := cast.source.fx_center_world()
	var flare_count: int = field._used.get(SkillField.FLARE, 0)
	if _salvo_flare_positions.size() < flare_count: _salvo_flare_positions.resize(flare_count)
	for j in flare_count:
		var flare: MeshInstance3D = field._pool[SkillField.FLARE][j]
		_salvo_flare_positions[j] = flare.global_position
	var focus := _focus_distance()
	var camera := get_viewport().get_camera_3d()
	var eye := camera.global_position if camera else Vector3.ZERO
	# Also update idle jets, which can become active again on the next wave.
	if cast.salvo_focus != focus or cast.salvo_compensation != screen_compensation:
		for jet in cast.salvo_jets:
			var material := jet.material_override as ShaderMaterial
			if cast.salvo_focus != focus: material.set_shader_parameter(&"focus_distance",focus)
			if cast.salvo_compensation != screen_compensation:
				material.set_shader_parameter(&"screen_compensation",screen_compensation)
		cast.salvo_focus = focus
		cast.salvo_compensation = screen_compensation
	var casings: Array = field._pool[SkillField.MISSILE]
	for i in int(field._used[SkillField.MISSILE]):
		var casing: MeshInstance3D = casings[i]
		var barrel := casing.global_basis.y
		var nozzle := casing.global_position - barrel * .76
		var tolerance := barrel.length_squared() * .01
		for j in flare_count:
			if _salvo_flare_positions[j].distance_squared_to(nozzle) < tolerance:
				nozzle = _salvo_flare_positions[j]
				field._pool[SkillField.FLARE][j].hide()
				break
		var traveled := source.distance_to(nozzle)
		var remaining := nozzle.distance_to(field.to_global(cast.shot(i)))
		var phase := traveled / maxf(.01, traveled + remaining)
		var depth := smoothstep(.80,1.24,focus/maxf(.01,eye.distance_to(nozzle))) if camera else .5
		var width := lerpf(.24, .54, depth) * (1. - .24 * phase)
		casing.scale *= Vector3(width, lerpf(.48, 1.18, depth) * (.75 + .48 * phase), width)
		casing.global_position = nozzle + casing.global_basis.y * .76
		if i == cast.salvo_jets.size():
			var plume := _motor_streak(i * 17.17, 0.)
			casing.add_child(plume)
			cast.salvo_jets.append(plume)
			var material := plume.material_override as ShaderMaterial
			material.set_shader_parameter(&"focus_distance",focus)
			material.set_shader_parameter(&"power",1.9)
			material.set_shader_parameter(&"brightness",.58)
		var jet := cast.salvo_jets[i]
		var caliber := clampf(barrel.length() * 3., .65, 1.35)
		var axes := Basis(Quaternion(Vector3.BACK, -barrel.normalized()))
		jet.global_transform = Transform3D(axes.scaled(Vector3.ONE * caliber), nozzle)
		var mat := jet.material_override as ShaderMaterial
		mat.set_shader_parameter(&"phase",phase)
		mat.set_shader_parameter(&"age",cast.age)


# Some skill stages draw an extra concussion wave or white flare over the
# resolved hit. The stage refreshes its pooled layers each frame. Only replace
# those on confirmed victims, leaving cast apertures and area markers intact.
func _filter_contact_layers(field: SkillField, receivers: Dictionary) -> void:
	if not field._used.has(SkillField.RING) and not field._used.has(SkillField.FLARE): return
	var count := 0
	if _contact_centers.size() < receivers.size():
		_contact_centers.resize(receivers.size())
		_contact_ranges.resize(receivers.size())
	for target_id in receivers:
		var target: EveShipVisual = field.combat.visuals.get(target_id)
		if not is_instance_valid(target) or not target.is_inside_tree(): continue
		_contact_centers[count] = target.fx_center_world()
		_contact_ranges[count] = target.fx_hull_span() * .55
		count += 1
	for shader: Shader in CONTACT_SHADERS:
		var wave := shader == SkillField.RING
		for i in int(field._used.get(shader, 0)):
			var layer: MeshInstance3D = field._pool[shader][i]
			if not layer.visible: continue
			if wave:
				var mat := layer.material_override as ShaderMaterial
				if mat.get_shader_parameter("style") not in CONTACT_STYLES: continue
			var center := layer.global_position
			for j in count:
				var offset := center - _contact_centers[j]
				if wave: offset.y = 0. # Some wavefronts are projected onto the board.
				if offset.length() <= _contact_ranges[j]:
					layer.hide()
					break


func _drop_skill(id: Vector2i) -> void:
	_flagship_impacts.erase(id)
	_skill_contacts.erase(id)
	if live_skills.has(id):
		live_skills[id].hide()
		live_skills[id].queue_free()
		live_skills.erase(id)


func clear_skills(_winner := -1) -> void:
	for id in live_skills.keys(): _drop_skill(id)
	skills_cleared.emit()


func remove_skill_source(s: EveShip) -> void:
	for id in live_skills.keys():
		if id.x == s.id: _drop_skill(id)


func set_skill_focus(weapon_db: float, _music_db: float) -> void:
	_skill_focus = weapon_db <= -3.0
	if weapon_audio:
		weapon_audio.focus_active = _skill_focus

func ensure_weapon_audio() -> WEAPON_AUDIO:
	if weapon_audio == null:
		weapon_audio = WEAPON_AUDIO.new()
		weapon_audio.focus_active = _skill_focus
		weapon_audio.name = "WeaponAudio"
		add_child(weapon_audio)
	return weapon_audio


func sync_weapon_audio(ships: Array[EveShip], active: bool) -> void:
	ensure_weapon_audio().sync_charges(ships, active and fx_enabled)


func _ensure_electronic() -> void:
	if electronic != null: return
	electronic = ELECTRONIC.new()
	electronic.name = "ElectronicFields"
	add_child(electronic)
	electronic.set_screen_compensation(screen_compensation)
	electronic.set_suppression_link_style(_suppression_link_style)


func set_suppression_link_style(style: int) -> void:
	_suppression_link_style = clampi(style, 0, 1)
	if electronic != null:
		electronic.set_suppression_link_style(_suppression_link_style)


func sync_electronic_state(snapshot: Dictionary, visuals: Dictionary) -> void:
	if not fx_enabled: return
	_ensure_electronic()
	electronic.sync_state(snapshot, visuals)
	var suppressed := {}
	var jammed := {}
	var active := {}
	for relation in snapshot.get("relations", []):
		var key := "%d:%d" % [relation.source_id, relation.target_id]
		active[key] = true
		if not _electronic_relations.has(key): stats.suppression += 1
		suppressed[relation.target_id] = maxf(float(suppressed.get(relation.target_id, 0.0)), float(relation.strength))
	for state in snapshot.get("jams", []): jammed[state.target_id] = state.remaining
	_electronic_relations = active
	_electronic_visuals.clear()
	for id in visuals:
		var visual: Node3D = visuals[id]
		if not is_instance_valid(visual): continue
		visual.set_electronic_status(float(suppressed.get(id, 0.0)), float(jammed.get(id, 0.0)))
		_electronic_visuals.append(weakref(visual))


func electronic_attempt(event: Dictionary, visuals: Dictionary) -> void:
	if not fx_enabled: return
	_ensure_electronic()
	electronic.attempt(event, visuals)
	if bool(event.success): stats.jam += 1

func _mesh_setup() -> void:
	if _quad_mesh == null:
		_quad_mesh = QuadMesh.new()
		_quad_mesh.size = Vector2.ONE
		_ribbon_mesh = PlaneMesh.new()
		_ribbon_mesh.orientation = PlaneMesh.FACE_Z
		_ribbon_mesh.size = Vector2.ONE
		_ribbon_mesh.subdivide_depth = 32

func set_timing(is_paused: bool, rate: float = 1.0) -> void:
	paused = is_paused
	playback_rate = maxf(0.0, rate)

func set_screen_compensation(enabled: bool) -> void:
	screen_compensation = enabled
	if electronic != null: electronic.set_screen_compensation(enabled)
	for group in _fx:
		for mat in group.materials:
			if SCREEN_MIN_PIXELS.has(mat.shader) or mat.shader == TRAIL or _deck_shaders.find_key(mat.shader) != null:
				mat.set_shader_parameter("screen_compensation", enabled)
	for flight in _flights.values():
		for round in flight.rounds:
			if is_instance_valid(round.trail):
				round.trail.material_override.set_shader_parameter("screen_compensation", enabled)
			if is_instance_valid(round.node):
				round.plume.set_shader_parameter("screen_compensation", enabled)


# Drone squadrons still use a minimum silhouette for their physical craft.
func _screen_geometry_scale(at: Vector3, world_size: float, minimum_pixels: float) -> float:
	if not screen_compensation:
		return 1.0
	var camera := get_viewport().get_camera_3d()
	if camera == null or camera.is_position_behind(at):
		return 1.0
	var a := camera.unproject_position(at)
	var right := camera.global_basis.x.normalized()
	var b := camera.unproject_position(at + right * world_size)
	var pixels_per_world := a.distance_to(camera.unproject_position(at + right))
	var far_weight := smoothstep(1.0 / 36.0, 1.0 / 18.0, 1.0 / maxf(pixels_per_world, 0.001))
	return lerpf(1.0, clampf(minimum_pixels / maxf(a.distance_to(b), 0.001), 1.0, 6.0), far_weight)


func active_count() -> int:
	return live_skills.size() + _fx.size() + _flights.size() + (electronic.active_count() if electronic != null else 0)


# World-space pairs for a single HUD projection pass. A shuttered laser
# retains a frozen wake but immediately relinquishes its screen corridor.
func append_combat_vectors(points: PackedVector3Array) -> void:
	if not fx_enabled: return
	for group in _fx:
		match group.get("weapon"):
			&"laser":
				if group.t >= LASER_POWER_END or group.anchors.is_empty(): continue
			&"hybrid":
				if group.t >= group.propagation_time + .33: continue
			&"proj", &"drone":
				if group.t >= group.propagation_time + .06: continue
			_:
				continue
		points.append(group.get("launch_point", group.a))
		points.append(group.b)
	for flight_id in _flights:
		var flight: Dictionary = _flights[flight_id]
		for round in flight.rounds:
			if not round.launched or round.landed: continue
			var head: Vector3 = round.node.global_position
			var axis: Vector3 = round.node.global_basis.z
			points.append(head + axis * 3.)
			points.append(head - axis * .5)
	for skill_id in live_skills:
		var field = live_skills[skill_id]
		var cast: LiveSkill = field.combat
		if not is_instance_valid(cast.source) or cast.age >= cast.ended: continue
		for i in int(field._used.get(field.MISSILE, 0)):
			var casing: MeshInstance3D = field._pool[field.MISSILE][i]
			var pos := casing.global_position
			var axis := casing.global_basis.y
			points.append(pos + axis)
			points.append(pos - axis.normalized() * 3.)
		var start: Vector3 = field.to_global(field.muzzle)
		for id in cast.ids:
			if id == cast.first.source_id or not cast.is_active(id): continue
			points.append(start)
			points.append(field.to_global(cast.point(id)))


func _trim_fx() -> void:
	while _fx.size() > MAX_FX:
		var old: Dictionary = _fx.pop_front()
		if is_instance_valid(old.node):
			old.node.hide()
			old.node.queue_free()


func _group(life: float, label: String, node: Node3D = null) -> Dictionary:
	_mesh_setup()
	if node == null:
		node = Node3D.new()
	node.name = label
	add_child(node)
	var result := {"node": node, "t": 0.0, "life": life, "materials": [],
		"moving": [], "fresh": true, "paths": [], "markers": []}
	_fx.append(result)
	if not _advancing_fx: _trim_fx()
	return result

func _material(shader: Shader, group: Dictionary, life: float, delay: float = 0.0) -> ShaderMaterial:
	var mat := _take_material(_beam_shader(shader) if shader in RAY_SHADERS else shader)
	mat.set_shader_parameter("age", 0.0)
	mat.set_shader_parameter("lifetime", life)
	mat.set_shader_parameter("delay", delay)
	if SCREEN_MIN_PIXELS.has(shader):
		mat.set_shader_parameter("screen_compensation", screen_compensation)
		mat.set_shader_parameter("screen_min_px", SCREEN_MIN_PIXELS[shader])
	if shader in [KINETIC_ROUND, HYBRID_WAKE, LASER_BODY, LASER_WAKE, STREAK]:
		mat.set_shader_parameter("focus_distance", _focus_distance())
	group.materials.append(mat)
	return mat

func _band(group: Dictionary, a: Vector3, b: Vector3, style: int,
		width: float, tint: Color, life: float, energy: float = 2.0,
		curve: Vector2 = Vector2.ZERO, delay: float = 0.0, phase: float = 0.0) -> ShaderMaterial:
	var mat := _material(BAND, group, life, delay)
	mat.set_shader_parameter("point_a", a)
	mat.set_shader_parameter("point_b", b)
	mat.set_shader_parameter("width", width)
	mat.set_shader_parameter("screen_min_px", clampf(width * 48.0, 8.0, 32.0))
	mat.set_shader_parameter("style", style)
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("energy", energy)
	mat.set_shader_parameter("seed", phase)
	mat.set_shader_parameter("bend", curve)
	mat.set_shader_parameter("beam_map", BEAM_MAP)
	mat.set_shader_parameter("electric_map", ELECTRIC_MAP)
	mat.set_shader_parameter("pulse_map", PULSE_MAP)
	mat.set_shader_parameter("pattern_reference",group.get("pattern_reference",0.0))
	var mi := MeshInstance3D.new()
	mi.mesh = _ribbon_mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Shader builds world-space path outside the unit source mesh bounds.
	var box := AABB(a.min(b), a.max(b) - a.min(b))
	box = box.grow(maxf(width * SCREEN_MAX_SCALE, curve.length()) + 2.0)
	mi.custom_aabb = box
	group.node.add_child(mi)
	_bind_path(group, mi, mat)
	return mat

func _aura(group: Dictionary, a: Vector3, b: Vector3, width: float, tint: Color,
		life: float, energy: float, style: int = 0, curve := Vector2.ZERO,
		delay: float = 0.0, phase: float = 0.0) -> ShaderMaterial:
	var mat := _material(AURA, group, life, delay)
	for pair in [["point_a", a], ["point_b", b], ["width", width], ["tint", tint],
			["energy", energy], ["style", style], ["bend", curve], ["seed", phase]]:
		mat.set_shader_parameter(pair[0], pair[1])
	mat.set_shader_parameter("screen_min_px", clampf(width * 12.0, 28.0, 96.0))
	mat.set_shader_parameter("pattern_reference",group.get("pattern_reference",0.0))
	var mi := MeshInstance3D.new()
	mi.mesh = _ribbon_mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(a.min(b), a.max(b) - a.min(b)).grow(width * SCREEN_MAX_SCALE * 1.4 + curve.length())
	group.node.add_child(mi)
	_bind_path(group, mi, mat)
	return mat


func _bind_path(group: Dictionary, node: MeshInstance3D, mat: ShaderMaterial,
		follow: bool = true, freeze_after: float = -1.0) -> void:
	if not bool(group.get("path_stage", false)):
		return
	var basis := _basis_for((group.b - group.a).normalized())
	var a: Vector3 = mat.get_shader_parameter("point_a")
	var b: Vector3 = mat.get_shader_parameter("point_b")
	group.paths.append({"node": node, "material": mat,
		"offset_a": basis.transposed() * (a - group.a),
		"offset_b": basis.transposed() * (b - group.b),
		"padding": float(mat.get_shader_parameter("width")) * SCREEN_MAX_SCALE * 1.5 + 2.0,
		"follow": follow, "freeze_after": freeze_after, "frozen": false})


func _bind_marker(group: Dictionary, node: MeshInstance3D, fraction: float) -> void:
	if not group.has("anchors"):
		return
	var basis := _basis_for((group.b - group.a).normalized())
	var mat := node.material_override as ShaderMaterial
	var mist := mat.shader == EVE_IMPACT
	var firing: Vector3 = Vector3.ZERO if mist else mat.get_shader_parameter("firing_axis")
	group.markers.append({"node": node, "fraction": fraction,
		"offset": basis.transposed() * (node.position - group.a.lerp(group.b, fraction)),
		"oriented": not mist and not bool(mat.get_shader_parameter("billboard")),
		"firing": firing.length_squared() > 0.01})
	if not group.hit and group.weapon==&"hybrid" and fraction>0.0:
		group.markers[-1]["graze_fraction"] = fraction / group.miss_fraction


func _shutter_laser(group: Dictionary) -> void:
	group.erase("contact_cue")
	for lamp in _flashes:
		if lamp.owner_id == group.node.get_instance_id():
			lamp.release()
	# Keep the last accepted shader coordinates, including the wake on a miss.
	for path in group.paths:
		path.frozen = true
	if group.anchors.has("laser_salvo"):
		group.anchors.laser_salvo.shuttered = true
	group.anchors = {}
	if float(group.t) < LASER_POWER_END:
		group.t = LASER_POWER_END
		if group.has("roll"): _sync_roll(group)
		group.life = minf(float(group.life), 0.72)
		# sync_attachments can also run independently or while paused.
		for mat in group.materials:
			mat.set_shader_parameter("age", LASER_POWER_END)


func _blink_deadline(visual) -> float:
	var ship: EveShip = visual.get("ship") if is_instance_valid(visual) else null
	return float(ship.skill_memory.get("blink_mutex_until", -999.0)) if ship else -999.0


func _laser_can_track(group: Dictionary, source, target, a: Vector3, b: Vector3) -> bool:
	if a.distance_to(b) < 0.08 or (b - a).normalized().dot(group.initial_dir) < LASER_MIN_DOT:
		return false
	# A staggered hardpoint may still be lit when the simulator starts a dash.
	# Detect the new move even before interpolation produces a visible jump.
	if is_instance_valid(source):
		var ship: EveShip = source.get("ship")
		if ship and ship.skill_effects.has("untargetable"):
			return false
		if _blink_deadline(source) > group.src_blink_until:
			return false
	if is_instance_valid(target) and _blink_deadline(target) > group.tgt_blink_until:
		return false
	var src_c: Vector3 = source.fx_center_world() if is_instance_valid(source) else a
	var tgt_c: Vector3 = target.fx_center_world() if is_instance_valid(target) else b
	if is_instance_valid(source) and src_c.distance_to(group.prev_src_center) > LASER_MAX_JUMP:
		return false
	if is_instance_valid(target) and tgt_c.distance_to(group.prev_tgt_center) > LASER_MAX_JUMP:
		return false
	group.prev_src_center = src_c
	group.prev_tgt_center = tgt_c
	return true


func sync_attachments() -> void:
	for group in _fx:
		if not is_instance_valid(group.node) or not group.node.is_inside_tree() or not group.has("anchors") or group.anchors.is_empty():
			continue
		var source = group.anchors.get("source_visual")
		var target = group.anchors.get("target_visual")
		var a: Vector3 = group.a
		var b: Vector3 = group.b
		var prior_fraction: float = group.get("miss_fraction",1.)
		var source_live: bool = is_instance_valid(source) and source.is_inside_tree()
		var target_live: bool = is_instance_valid(target) and target.is_inside_tree()
		var aim: Vector3 = target.fx_center_world() if target_live and target.visible else b
		if source_live and source.visible:
			if group.anchors.has("source_mount_index"):
				a = source.fx_cannon_mount_world(aim, int(group.anchors.source_mount_index))
			else:
				a = source.fx_mount_world(aim)
			if group.anchors.has("source_focus_clearance"):
				var center: Vector3 = source.fx_center_world()
				var axis := (aim - center).normalized()
				a = center + axis * (source.fx_transverse_extent(axis) + float(group.anchors.source_focus_clearance))
		if target_live and target.visible:
			if not group.hit:
				b = _miss_endpoint(group,a,target)
			else:
				b = target.fx_contact_world(a,group.shield,Vector2.ZERO,group.get("shield_slot",-1))
		if group.get("weapon") == &"laser" and not _laser_can_track(group,
				source if source_live else null, target if target_live else null, a, b):
			_shutter_laser(group)
			continue
		if a.distance_squared_to(b) < 0.000001:
			continue
		# The first sync reconstructs offsets even at rest. Later identical
		# paths need only advance the wake freeze, including when paused.
		if group.has("path_synced") and a == group.a and b == group.b \
				and prior_fraction == group.get("miss_fraction",1.):
			for path: Dictionary in group.paths:
				if not path.frozen and path.freeze_after >= 0. and group.t >= path.freeze_after:
					path.frozen = true
			continue
		group.path_synced = true
		group.a = a
		group.b = b
		var direction := (b - a).normalized()
		var basis := _basis_for(direction)
		var launch: Vector3 = group.get("launch_point",a)
		for path: Dictionary in group.paths:
			if path.frozen:
				continue
			var pa: Vector3 = launch + basis * path.offset_a
			var pb: Vector3 = b + basis * path.offset_b
			var material: ShaderMaterial = path.material
			material.set_shader_parameter(&"point_a", pa)
			material.set_shader_parameter(&"point_b", pb)
			if not group.hit and group.weapon==&"laser":
				material.set_shader_parameter(&"miss_fraction",group.miss_fraction)
			var low := pa.min(pb)
			path.node.custom_aabb = AABB(low,pa.max(pb)-low).grow(path.padding)
			# A laser wake captures the final powered path once. Later ship motion
			# cannot drag the spent light through space or reopen its source.
			path.frozen = not path.follow or (path.freeze_after >= 0.0 and group.t >= path.freeze_after)
		for marker in group.markers:
			var fraction: float = marker.graze_fraction*group.miss_fraction if marker.has("graze_fraction") else marker.fraction
			marker.node.position = a.lerp(b, fraction) + basis * marker.offset
			if marker.oriented:
				marker.node.quaternion = Quaternion(Vector3.BACK, direction)
			if marker.firing:
				marker.node.material_override.set_shader_parameter("firing_axis", direction)


# Uploads are sequential. Each missile owns its mesh, but the CPU work
# arrays can be reused as soon as add_surface_from_arrays returns.
var _trail_indices: Dictionary[int, PackedInt32Array] = {}
var _trail_vertices := PackedVector3Array()
var _trail_tangents := PackedVector3Array()
var _trail_uvs := PackedVector2Array()
var _trail_distances := PackedFloat64Array()
var _trail_arrays: Array = []


func _polyline_mesh(points: Array, mesh: ArrayMesh = null) -> ArrayMesh:
	var count := points.size()
	if _trail_distances.size() != count:
		_trail_vertices.resize(count * 2)
		_trail_tangents.resize(count * 2)
		_trail_uvs.resize(count * 2)
		_trail_distances.resize(count)
		_trail_distances[0] = 0.
	var distance := 0.0
	for i in range(1, count):
		var p: Vector3 = points[i]
		distance += p.distance_to(points[i - 1])
		_trail_distances[i] = distance
	var span := maxf(.001, distance)
	for i in count:
		var prev := maxi(0, i - 1)
		var next := mini(count - 1, i + 1)
		var toward: Vector3 = points[next] - points[prev]
		var tangent := toward.normalized()
		var j := i * 2
		_trail_vertices[j] = points[i]
		_trail_vertices[j + 1] = points[i]
		_trail_tangents[j] = tangent
		_trail_tangents[j + 1] = tangent
		var v := _trail_distances[i] / span
		_trail_uvs[j] = Vector2(0., v)
		_trail_uvs[j + 1] = Vector2(1., v)
	var indices: PackedInt32Array
	if _trail_indices.has(count):
		indices = _trail_indices[count]
	else:
		indices.resize(maxi(0, count - 1) * 6)
		for i in range(1, count):
			var j := i * 2
			var k := (i - 1) * 6
			indices[k] = j - 2
			indices[k + 1] = j - 1
			indices[k + 2] = j
			indices[k + 3] = j - 1
			indices[k + 4] = j + 1
			indices[k + 5] = j
		if count <= 64: _trail_indices[count] = indices
	if _trail_arrays.is_empty(): _trail_arrays.resize(Mesh.ARRAY_MAX)
	_trail_arrays[Mesh.ARRAY_VERTEX] = _trail_vertices
	_trail_arrays[Mesh.ARRAY_NORMAL] = _trail_tangents
	_trail_arrays[Mesh.ARRAY_TEX_UV] = _trail_uvs
	_trail_arrays[Mesh.ARRAY_INDEX] = indices
	if mesh == null:
		mesh = ArrayMesh.new()
	else:
		mesh.clear_surfaces()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _trail_arrays)
	_trail_arrays.fill(null)
	return mesh


func _eve_sprite(group: Dictionary, at: Vector3, size: float, shader: Shader,
		life: float, delay: float = 0.0) -> ShaderMaterial:
	var mat := _material(shader, group, life, delay)
	mat.set_shader_parameter("screen_min_px", clampf(size * 14.0, 12.0, 56.0))
	mat.set_shader_parameter("screen_max_scale", 8.0)
	var mi := MeshInstance3D.new()
	mi.mesh = _quad_mesh
	mi.custom_aabb = _quad_mesh.get_aabb().grow(SCREEN_MAX_SCALE * 0.5)
	mi.material_override = mat
	mi.position = at
	mi.scale = Vector3.ONE * size
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	group.node.add_child(mi)
	return mat


func _rail_charge(group: Dictionary, a: Vector3, b: Vector3, size: float,
		tint: Color, rng: RandomNumberGenerator) -> void:
	# Live rails share the continuous, advected laser wake. A ballistic
	# tracer uses the same arrival gate with much shorter persistence.
	var hybrid: bool = group.weapon == &"hybrid"
	var span: float = group.propagation_time * group.get("miss_fraction", 1.)
	var mat := _material(LASER_WAKE if live_combat else HYBRID_WAKE, group, .32 if hybrid else .16, .012)
	if live_combat:
		mat.set_shader_parameter("tracer", true)
		mat.set_shader_parameter("travel_time", span)
		mat.set_shader_parameter("screen_min_px", 13. * group.caliber)
		size = 1.05 * group.caliber
	else:
		mat.set_shader_parameter("propagation_time", span)
		mat.set_shader_parameter("atlas", IMPACT_ELECTRIC)
	mat.set_shader_parameter("energy", 1.1 if hybrid else .46)
	mat.set_shader_parameter("point_a", a)
	mat.set_shader_parameter("point_b", b)
	mat.set_shader_parameter("width", size)
	mat.set_shader_parameter("effect_scale", size)
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("seed", rng.randf_range(0.0, 100.0))
	var mi := MeshInstance3D.new()
	mi.mesh = _ribbon_mesh
	mi.material_override = mat
	mi.custom_aabb = AABB(a.min(b), a.max(b) - a.min(b)).grow(size * SCREEN_MAX_SCALE)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	group.node.add_child(mi)
	_bind_path(group, mi, mat, true, group.propagation_time)


func _muzzle(group: Dictionary, at: Vector3, direction: Vector3, size: float,
		tint: Color, rng: RandomNumberGenerator, delay := 0.) -> void:
	var source: Node3D = group.anchors.get("source_visual")
	var normal: Vector3 = group.anchors.get("mount_normal", Vector3.ZERO)
	if normal.is_zero_approx():
		normal = _contact_normal(source, at, -direction, false)
	var color := _weapon_color(group.weapon, tint)
	var exposure := _exposure(at)
	if live_combat:
		size *= lerpf(.45, 1.04, group.lead)
	var light_gain: float = group.gain * (.42 if live_combat else 1.)
	_armor_light(at, normal, color, group.tier, source, group.node.get_instance_id(), -delay, FLASH_LIFE, light_gain)
	var pin := _burst(group, at, size * .85, 2, color, .070, 5.4 * exposure, delay)
	pin.material_override.set_shader_parameter("hold_fraction", .42)
	pin.material_override.set_shader_parameter("firing_axis", direction)
	_bind_marker(group, pin, 0.)
	# A soft, depth-tested cloud also works on arenas without volumetric fog.
	var mist := _impact_particle(group, at + direction * size * .24, size * (2.35 if live_combat else 4.5),
			FLASH_LIFE, delay, rng, false, (.15 if live_combat else .54) * exposure)
	mist.material_override.set_shader_parameter("mist_tint", color)
	mist.material_override.set_shader_parameter("backscatter", true)
	_bind_marker(group, mist, 0.)

func _burst(group: Dictionary, at: Vector3, size: float, shape: int, tint: Color,
		life: float, energy: float = 3.0, delay: float = 0.0,
		normal: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mat := _material(BURST, group, life, delay)
	mat.set_shader_parameter("shape", shape)
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("energy", energy)
	mat.set_shader_parameter("seed", float(_serial) * 0.73 + size)
	mat.set_shader_parameter("electric_map", ELECTRIC_MAP)
	mat.set_shader_parameter("billboard", normal.length_squared() < 0.01)
	mat.set_shader_parameter("firing_axis", Vector3.ZERO)
	mat.set_shader_parameter("screen_min_px", clampf(size * (10.0 if shape == 0 else 14.0), 12.0, 32.0))
	mat.set_shader_parameter("screen_max_scale", 8.0)
	var mi := MeshInstance3D.new()
	mi.mesh = _quad_mesh
	mi.custom_aabb = _quad_mesh.get_aabb().grow(SCREEN_MAX_SCALE * 0.5)
	mi.material_override = mat
	mi.position = at
	mi.scale = Vector3.ONE * size
	if normal.length_squared() > 0.01:
		mi.quaternion = Quaternion(Vector3.BACK, normal.normalized())
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	group.node.add_child(mi)
	return mi

func _basis_for(direction: Vector3) -> Basis:
	var up := Vector3.UP if absf(direction.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	var side := direction.cross(up).normalized()
	return Basis(side, side.cross(direction).normalized(), direction)


func _laser(group: Dictionary, a: Vector3, b: Vector3, direction: Vector3,
		size: float, tint: Color, hit: bool, quality: int, layer: StringName,
		rng: RandomNumberGenerator) -> void:
	group.initial_dir = direction
	var src_v = group.get("anchors", {}).get("source_visual")
	var tgt_v = group.get("anchors", {}).get("target_visual")
	group.prev_src_center = src_v.fx_center_world() if is_instance_valid(src_v) else a
	group.prev_tgt_center = tgt_v.fx_center_world() if is_instance_valid(tgt_v) else b
	group.src_blink_until = _blink_deadline(src_v)
	group.tgt_blink_until = _blink_deadline(tgt_v)
	# Set the pixel floor and world width together so distant batteries
	# retain the same separation between spinal and secondary emitters.
	var packet := int(group.anchors.get("packet_index", 0))
	var caliber: float = MAIN_BEAM_WIDTH[clampi(group.tier, 1, 5) - 1]
	if packet > 0:
		caliber = .55 * (1. - .08 * packet)
	# A stable small variation per gun keeps parallel same-class shots distinct.
	var gun := hash(Vector2i(group.anchors.get("source_id", 0), group.anchors.get("source_mount_index", packet)))
	caliber *= lerpf(.96, 1.04, float(gun & 255) / 255.)
	# The salvo clock already offsets later barrels. Keep a common shutdown
	# duration within the battery, so the same spacing survives at the tip.
	var salvo: Dictionary = group.anchors.get("laser_salvo", {})
	if packet == 0:
		salvo.interval = .050 + .015 * float((gun >> 8) & 255) / 255.
		salvo.cutoff = .455 + .012 * float((gun >> 16) & 255) / 255.
		salvo.lag = 0.
	# A neighbour's lead gun can coincide with our second or third barrel.
	# Separate those cutoffs too, staying inside the blink shutter deadline.
	var closing: Array[float] = []
	for prior in _fx:
		if not prior.has("cut_at") or prior.t >= .20 or prior.initial_dir.dot(direction) <= .90: continue
		if packet == 0 and prior.lag == 0. and prior.t < .045:
			salvo.lag = salvo.interval
		closing.append(prior.cut_at - prior.t)
	var lag: float = salvo.get("lag", 0.)
	group.lag = lag
	var cut_at: float = lag + salvo.get("cutoff", .46)
	closing.sort()
	for i in range(closing.size() - 1, -1, -1):
		if absf(cut_at - closing[i]) < .020:
			cut_at = closing[i] - .026
	var cutoff := maxf(.375, cut_at - lag)
	group.cut_at = lag + cutoff
	var travel := lerpf(.178, .211, float(gun & 255) / 255.)
	var beam_size := size * caliber
	if live_combat:
		beam_size = 1.34 * group.caliber
	var exposure := _exposure(a)
	# Both scattering widths use the same gated shader as the filament.
	# Otherwise their full-length glow gives away the target before arrival.
	group.life = maxf(group.life, 1.00)
	for i in 4:
		var wake := i == 3
		var mat := _material(LASER_WAKE if wake else LASER_BODY, group, .23 if wake else cutoff, lag)
		var width: float = [1.45, 3.8, .66, .90][i] * beam_size
		mat.set_shader_parameter("point_a", a)
		mat.set_shader_parameter("point_b", b)
		mat.set_shader_parameter("width", width)
		mat.set_shader_parameter("tint", tint)
		mat.set_shader_parameter("miss_fraction", group.get("miss_fraction", 1.))
		mat.set_shader_parameter("travel_time", travel)
		mat.set_shader_parameter("cutoff", cutoff)
		mat.set_shader_parameter("lead", group.lead)
		if wake:
			mat.set_shader_parameter("energy", 1.)
			mat.set_shader_parameter("effect_scale", beam_size)
			mat.set_shader_parameter("seed", rng.randf_range(0., 100.))
		else:
			mat.set_shader_parameter("scatter", i < 2)
			mat.set_shader_parameter("screen_min_px", maxf(18., 30. * beam_size) if i == 2 else maxf(28., width * 12.))
			mat.set_shader_parameter("energy", [.086 * exposure, .029 * exposure, 1.12][i])
		var ribbon := MeshInstance3D.new()
		ribbon.mesh = _ribbon_mesh
		ribbon.material_override = mat
		ribbon.custom_aabb = AABB(a.min(b), a.max(b) - a.min(b)).grow(width * SCREEN_MAX_SCALE)
		ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		group.node.add_child(ribbon)
		_bind_path(group, ribbon, mat, true, group.cut_at if wake else -1.)
	group.path_stage = false
	_muzzle(group, a, direction, size * (.58 + .48 * caliber), tint, rng, lag)
	if not hit:
		return
	group.contact_cue = {"delay":lag + travel, "tint":tint, "size":size, "quality":quality, "layer":layer, "rng":rng}

func _miss_endpoint(group: Dictionary, a: Vector3, target: Node3D) -> Vector3:
	var center: Vector3 = target.fx_center_world()
	var direction := (center-a).normalized()
	var basis := _basis_for(direction)
	if not group.has("miss_side"):
		var camera := get_viewport().get_camera_3d()
		var view_side := direction.cross((camera.global_position-center).normalized()) if camera!=null else basis.x
		group.miss_side = view_side.normalized() if view_side.length_squared()>0.001 else basis.x
	# Choose a readable side at emission, then retain that world-space direction
	# through the shot. Turning the camera does not swivel a flying miss around.
	var side: Vector3 = (group.miss_side-direction*group.miss_side.dot(direction)).normalized()
	var up := side.cross(direction).normalized()
	var clearance: float = target.fx_transverse_extent(side) + group.miss_margin
	var graze: Vector3 = center + side*clearance*group.miss_sign + up*group.miss_height
	# A near silhouette pass must stay a miss even as the hull turns. The
	# inexpensive native query checks the entire ray, not an estimated ellipsoid.
	for i in range(5):
		if target._fx_ray_surface(a,graze).is_empty():
			break
		clearance *= 1.25
		graze = center + side*clearance*group.miss_sign + up*group.miss_height
	var ray := (graze-a).normalized()
	var extension := clampf(a.distance_to(graze) * .45, 3.5, 9.5)
	group.miss_fraction = a.distance_to(graze)/(a.distance_to(graze)+extension)
	group.miss_offset = graze-center
	return graze + ray*extension


func spawn_weapon(weapon: StringName, from_meters: Vector3, to_meters: Vector3,
		hit: bool, quality: int = 3, tier: int = 3, star: int = 1,
		logistics: bool = false, layer: StringName = &"armor",
		visual_seed: int = 0, anchors: Dictionary = {}) -> void:
	if not fx_enabled or not Profiles.WEAPONS.has(weapon): return
	if weapon == &"missile":
		_spawn_weapon_packet(weapon, from_meters, to_meters, hit, quality, tier, star, logistics, layer, visual_seed, anchors)
		return
	if from_meters.distance_squared_to(to_meters) < .001: return
	var count := Profiles.cannon_mount_count(tier)
	var salvo := {"weapon":weapon, "from":from_meters, "to":to_meters,
		"hit":hit, "quality":quality, "tier":tier, "star":star, "logistics":logistics,
		"layer":layer, "seed":visual_seed, "anchors":anchors.duplicate(),
		"count":count, "next":1, "t":0.0, "fresh":true, "mounts":[]}
	var source = anchors.get("source_visual")
	if is_instance_valid(source):
		salvo.mounts = source.fx_mount_frames_world(to_meters / METERS_PER_UNIT, count, true)
		# Hulls with fewer authored hardpoints (e.g. Brutix) use every
		# available base. Unarmed logistics models use the surface locator.
		salvo.count = maxi(1,salvo.mounts.size())
	stats[String(weapon)] = int(stats[String(weapon)]) + 1
	_emit_cannon_packet(salvo, 0)
	_cannon_salvos.append(salvo)


func _emit_cannon_packet(salvo: Dictionary, index: int) -> void:
	var anchors: Dictionary = salvo.anchors.duplicate()
	# A later hardpoint must not relight a shuttered volley across the arena.
	if salvo.weapon == &"laser":
		anchors.laser_salvo = salvo
	var from_meters: Vector3 = salvo["from"]
	var to_meters: Vector3 = salvo["to"]
	var source = anchors.get("source_visual")
	var target = anchors.get("target_visual")
	if is_instance_valid(source):
		var aim: Vector3 = target.fx_center_world() if is_instance_valid(target) else to_meters / METERS_PER_UNIT
		if not salvo.mounts.is_empty():
			anchors.source_mount_index = int(salvo.mounts[index].mount_index)
			# A staggered gun can bank between reservation and ignition.
			var frame: Dictionary = source._fx_mount_frame_world(anchors.source_mount_index)
			anchors.mount_normal = frame.normal
			from_meters = frame.origin * METERS_PER_UNIT
		else:
			from_meters = source.fx_mount_world(aim) * METERS_PER_UNIT
	else:
		anchors["source_visual"] = null
	if is_instance_valid(target) and bool(salvo.hit):
		to_meters = target.fx_contact_world(from_meters / METERS_PER_UNIT,
			salvo.layer == &"shield", Vector2.ZERO, int(anchors.get("shield_slot", -1))) * METERS_PER_UNIT
	elif not is_instance_valid(target):
		anchors["target_visual"] = null
	anchors["packet_index"] = index
	_spawn_weapon_packet(salvo.weapon, from_meters, to_meters, salvo.hit, salvo.quality,
		salvo.tier, salvo.star, salvo.logistics, salvo.layer, int(salvo.seed) + index, anchors)


func _process_cannon_salvos(dt: float) -> void:
	for i in range(_cannon_salvos.size() - 1, -1, -1):
		var salvo := _cannon_salvos[i]
		if salvo.get("shuttered", false):
			_cannon_salvos.remove_at(i)
			continue
		if salvo.fresh:
			salvo.fresh = false
		else:
			salvo.t = float(salvo.t) + dt
		var interval: float = salvo.get("interval", Profiles.CANNON_MOUNT_STAGGER)
		while int(salvo.next) < int(salvo.count) and float(salvo.t) + .000001 >= float(salvo.next) * interval:
			_emit_cannon_packet(salvo, int(salvo.next))
			salvo.next = int(salvo.next) + 1
		if int(salvo.next) >= int(salvo.count): _cannon_salvos.remove_at(i)


# Grade once at launch. A long shot coming toward the camera must keep
# its caliber all the way to the near hull, including its delayed contact.
func _set_grade(group: Dictionary, tier: int, packet: int, a: Vector3, b: Vector3) -> void:
	group.gain = 1.
	group.caliber = 1.
	group.lead = 0.
	if not live_combat: return
	var near := maxf(_near_weight(a), _near_weight(b))
	var weight := smoothstep(.14, .63, near)
	var minor := tier <= 2 or packet > 0
	var lead := weight if tier >= 4 and packet == 0 else 0.
	group.lead = lead
	group.gain = lerpf(.32, .42 if minor else .48, weight)
	group.gain = lerpf(group.gain, lerpf(.88, 1.12, near), lead)
	group.caliber = lerpf(.74, 2.02, lead)


func _grade_weapon(group: Dictionary, first := 0) -> void:
	if not live_combat: return
	for i in range(first, group.materials.size()):
		var mat: ShaderMaterial = group.materials[i]
		var energy = mat.get_shader_parameter("energy")
		if energy is float:
			mat.set_shader_parameter("energy", energy * group.gain)


func _spawn_weapon_packet(weapon: StringName, from_meters: Vector3, to_meters: Vector3,
		hit: bool, quality: int = 3, tier: int = 3, star: int = 1,
		logistics: bool = false, layer: StringName = &"armor",
		visual_seed: int = 0, anchors: Dictionary = {}) -> void:
	if not fx_enabled or not Profiles.WEAPONS.has(weapon):
		return
	if weapon == &"missile":
		_serial += 1
		var missile_event := {"flight_id": -_serial, "from": from_meters, "to": to_meters,
			"tier": tier, "star": star, "logistics": logistics, "hit": hit,
			"duration": EveCombatCore.missile_flight_duration(from_meters.distance_to(to_meters)),
			"visual_seed": visual_seed, "preview": true, "quality": quality, "layer": layer}
		missile_event.merge(anchors)
		launch_missile(missile_event)
		return
	var a := from_meters / METERS_PER_UNIT
	var b := to_meters / METERS_PER_UNIT
	var span := a.distance_to(b)
	if span < 0.001:
		return
	_serial += 1
	var rng := RandomNumberGenerator.new()
	rng.seed = visual_seed if visual_seed != 0 else _serial * 179 + 7919
	var direction := (b - a).normalized()
	var basis := _basis_for(direction)
	var scale_factor := Profiles.scale_of(tier, star, logistics)
	var tint := Profiles.color_of(weapon)
	if live_combat and weapon == &"hybrid":
		tint = Color(.22, .83, 1.)
	if weapon == &"laser":
		tint = laser_tint
	var group := _group(0.76, "Weapon_" + String(weapon))
	group.weapon = weapon
	group.tier = 1 if anchors.get("packet_index", 0) > 0 else tier
	group.hit = hit
	group.shield = layer == &"shield"
	group.anchors = anchors
	_set_grade(group, tier, anchors.get("packet_index", 0), a, b)
	group.path_stage = true
	var target: Node3D = anchors.get("target_visual")
	if hit and group.shield and is_instance_valid(target):
		group.shield_slot=int(anchors.get("shield_slot",-1))
		if group.shield_slot<0: group.shield_slot=target.fx_shield_slot(a)
		b=target.fx_contact_world(a,true,Vector2.ZERO,group.shield_slot)
	if not hit:
		if is_instance_valid(target):
			group.miss_sign = -1.0 if rng.randf()<0.5 else 1.0
			group.miss_margin = rng.randf_range(0.12,0.24)*scale_factor
			group.miss_height = rng.randf_range(-0.12,0.12)*scale_factor
			group.pattern_reference = a.distance_to(target.fx_center_world())
			b = _miss_endpoint(group,a,target)
		else:
			b += basis.x * rng.randf_range(1.7, 2.8) * scale_factor
			b += basis.y * rng.randf_range(-1.0, 1.0)
	group.a = a
	group.b = b
	if not group.has("miss_fraction"):
		group.miss_offset = b - target.fx_center_world() if is_instance_valid(target) else Vector3.ZERO
	direction = (b-a).normalized()
	ensure_weapon_audio().fire(weapon, tier, visual_seed, int(anchors.get("source_id", -1)))
	if weapon == &"laser":
		_laser(group, a, b, direction, scale_factor, tint, hit, quality, layer, rng)
		_grade_weapon(group)
		return
	# Release the round from a fixed point. Its gun can continue to bank.
	group.launch_point = a
	var hybrid := weapon == &"hybrid"
	var travel := Profiles.HYBRID_ARRIVAL_TIME if hybrid else a.distance_to(b) / 48.
	group.propagation_time = travel
	group.life = travel + IMPACT_END
	var caliber := lerpf(.82, 1.16, (clampi(tier, 1, 5) - 1) * .25)
	if anchors.get("packet_index", 0) > 0: caliber *= .74
	var size := scale_factor * caliber * rng.randf_range(.91, 1.09)
	_heavy_round(group, a, b, size, tint, hybrid)
	if hybrid or group.lead > .05:
		_rail_charge(group, a, a.lerp(b, group.get("miss_fraction", 1.)), size, tint, rng)
	_muzzle(group, a, direction, size * (.90 if hybrid else 1.12), tint, rng)
	group.path_stage = false
	if hit:
		group.contact_cue = {"delay":travel, "tint":tint, "size":size, "quality":quality, "layer":layer, "rng":rng}
	_grade_weapon(group)

func _drone_projectile(group: Dictionary, a: Vector3, b: Vector3, size: float, tint: Color) -> void:
	var life := (a.distance_to(b) + Profiles.DRONE_PACKET_LENGTH) / Profiles.DRONE_PACKET_SPEED
	var band := _band(group, a, b, 2, 0.23 * size, tint, life, 1.4)
	band.set_shader_parameter("packet_core", Vector3(1.05, 0.92, 1.22))
	var halo := _aura(group, a, b, size, tint, life, 0.20, 2)
	for mat in [band, halo]:
		mat.set_shader_parameter("finite_packet", true)
		mat.set_shader_parameter("packet_length", Profiles.DRONE_PACKET_LENGTH)
		mat.set_shader_parameter("packet_speed", Profiles.DRONE_PACKET_SPEED)

func _heavy_round(group: Dictionary, a: Vector3, b: Vector3, size: float,
		tint: Color, hybrid: bool) -> void:
	var mat := _material(KINETIC_ROUND, group, group.propagation_time)
	var width: float = (.22 if hybrid else .26) * size
	var length := (3.75 if hybrid else 2.95) * size
	if live_combat:
		width = (.22 if hybrid else .26) * 1.34 * group.caliber
		length = lerpf(.68 * length, maxf(length * 2.8, a.distance_to(b) * .94), group.lead)
		mat.set_shader_parameter("screen_min_px", 5.5 * group.caliber)
	for pair in [["point_a",a],["point_b",b],["width", width],
		["round_length", length], ["tint",tint],
		["core", Color(.78, 1., .94) if hybrid else Color(1., .92, .72)], ["energy",2.65]]:
		mat.set_shader_parameter(pair[0],pair[1])
	var mi := MeshInstance3D.new()
	mi.mesh = _ribbon_mesh
	mi.material_override = mat
	mi.custom_aabb = AABB(a.min(b),a.max(b)-a.min(b)).grow(size*3.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	group.node.add_child(mi)
	_bind_path(group, mi, mat, true, group.propagation_time)


# Sample only the struck patch, once on arrival. The shield is an ellipsoid
# in hull-local coordinates. Armor uses the cached hull triangle normals.
func _contact_normal(visual: Node3D, at: Vector3, direction: Vector3, shield: bool) -> Vector3:
	if direction.is_zero_approx(): return Vector3.UP
	if not visual is EveShipVisual: return -direction
	var hull := visual as EveShipVisual
	if shield and is_instance_valid(hull._shield_fx):
		var axes: Vector3 = hull._shield_fx.axes
		var local := hull._shield_fx.to_local(at) / (axes * axes)
		if not local.is_zero_approx():
			return (hull._shield_fx.global_basis.inverse().transposed() * local).normalized()
	var step := direction * .018
	for surface: Dictionary in hull._fx_surfaces:
		if not is_instance_valid(surface.node) or not surface.node.is_inside_tree() or not surface.node.mesh: continue
		var mesh: MeshInstance3D = surface.node
		if not mesh.visible: continue
		var triangles: TriangleMesh = surface.data.triangles
		var hit := triangles.intersect_segment(mesh.to_local(at - step), mesh.to_local(at + step))
		if not hit.is_empty():
			var n: Vector3 = (mesh.global_basis.inverse().transposed() * hit.normal).normalized()
			return n if n.dot(direction) <= 0. else -n
	return -direction


# Bias the reflected ray away from the eye when a head-on strike would
# project every velocity onto the same pixel. Lock the fan at release.
func spall_axis(normal: Vector3, reflected: Vector3, at: Vector3) -> Vector3:
	var axis := (normal + reflected * .76).normalized()
	# 无头验收 / 节点已离树时没有 viewport/camera，不能空引用报脚本错。
	var vp := get_viewport() if is_inside_tree() else null
	var camera := vp.get_camera_3d() if vp != null else null
	if camera:
		var eye := at.direction_to(camera.global_position)
		var along := axis.slide(eye)
		if along.length_squared() < .30:
			var bias := reflected.slide(eye)
			if bias.length_squared() < .01:
				bias = camera.global_basis.y
			axis = (axis + bias.normalized() * .92).normalized()
	return axis


static func _spall_ray(frame: Basis, fraction: float, rng: RandomNumberGenerator) -> Vector3:
	var spread := lerpf(-.84, .84, fraction) + rng.randf_range(-.13, .13)
	return (frame.z + frame.x * spread + frame.y * rng.randf_range(-.55, .55)).normalized()


# A heavier splinter tumbles independently once it clears the armor.
class DebrisMotion:
	var node: Node3D
	var origin: Vector3
	var velocity: Vector3
	var delay: float
	var drag: float
	var spin: Vector3
	var rotation: Quaternion
	var spin_delay: float
	var last_time := -1.

	func _init(piece: Node3D, speed: Vector3, start: float, damping: float,
			angular := Vector3.ZERO, hold := 0.) -> void:
		node = piece
		origin = piece.position
		velocity = speed
		delay = start
		drag = damping
		spin = angular
		spin_delay = hold
		if spin != Vector3.ZERO: rotation = piece.quaternion

	func sample(age: float) -> void:
		var t := maxf(0.,age-delay)
		if t == last_time: return
		var travel := (1.-exp(-drag*t))/drag if drag > 0. else t
		node.position = origin+velocity*travel
		if spin != Vector3.ZERO and (last_time < 0. or t > spin_delay or last_time > spin_delay):
			node.quaternion = Quaternion.from_euler(spin*maxf(0.,t-spin_delay))*rotation
		last_time = t


func _plate_chip(group: Dictionary, at: Vector3, velocity: Vector3, start: float, size: float,
		rng: RandomNumberGenerator) -> void:
	if not _spall_mesh:
		_spall_mesh = PrismMesh.new()
		_spall_mesh.size = Vector3.ONE
	var shard := MeshInstance3D.new()
	shard.mesh = _spall_mesh
	shard.material_override = _material(DEBRIS, group, .305, start)
	shard.material_override.set_shader_parameter("seed", rng.randf() * 91.)
	shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shard.position = at
	shard.scale = Vector3(rng.randf_range(.11, .21), .043, .085) * size
	shard.rotation = Vector3(rng.randf(), rng.randf(), rng.randf()) * TAU
	group.node.add_child(shard)
	var spin := Vector3(rng.randf_range(-9., 9.), rng.randf_range(4., 14.), -5.)
	group.moving.append(DebrisMotion.new(shard,velocity,start,1.2,spin))


func _grazing_hit(group: Dictionary, at: Vector3, direction: Vector3, target: Node3D,
		shield: bool, tint: Color, size: float, quality: int, rng: RandomNumberGenerator,
		delay := 0.) -> void:
	var normal := _contact_normal(target, at, direction, shield)
	var incoming_normal := -direction.normalized() if not direction.is_zero_approx() else normal
	var face := (normal + incoming_normal * .86).normalized()
	var fan := _basis_for(spall_axis(face, direction.bounce(normal), at))
	var tangent := incoming_normal.slide(normal)
	if tangent.length_squared() < .01:
		tangent = fan.x.slide(normal)
	tangent = tangent.normalized()
	var cross_axis := normal.cross(tangent).normalized()
	var color := _weapon_color(group.get("weapon", &""), tint)
	# A shield hit can sit well clear of a narrow hull. Keep the impact on
	# the shield, but relay its light to the actual plate behind it.
	var plate := at
	if target is EveShipVisual:
		if shield and group.gain > .26:
			plate = target.fx_contact_world(at + incoming_normal * target.fx_hull_span())
		size = minf(size, target.fx_hull_span() * .29)
		_start_roll(group, target, plate, normal, incoming_normal, color, delay)
	_armor_light(plate, normal, color, group.get("tier", 3), target,
			group.node.get_instance_id(), group.t - delay, .285, group.gain, incoming_normal)
	size = clampf(size, .12, 1.15)
	if live_combat:
		size *= lerpf(.51, 1., group.lead)
	var origin := at + normal * .018
	var mat := _material(ARMOR_SHEAR, group, .180, delay)
	mat.set_shader_parameter("seed", rng.randf_range(0., 100.))
	mat.set_shader_parameter("tint", color)
	mat.set_shader_parameter("energy", 1.55)
	var skim := MeshInstance3D.new()
	skim.mesh = _quad_mesh
	skim.material_override = mat
	skim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	group.node.add_child(skim)
	var cut := Basis(tangent, cross_axis, normal) * Basis.from_scale(Vector3(1.25, .32, 1.) * size)
	skim.global_transform = Transform3D(cut, origin)
	if target is EveShipVisual and is_instance_valid(target.hull_root):
		group.skim = skim
		group.skim_anchor = target.hull_root
		group.skim_local = target.hull_root.global_transform.affine_inverse() * skim.global_transform
	# Contact is fixed to the plate, including when it turns edge-on.
	var primary: bool = group.lead > .35
	var pin := _burst(group, origin, size * (1.48 if primary else .92), 0, color,
			.098 if primary else CONTACT_TIME, 6. if primary else 8., delay)
	if primary:
		# A grazing splash cuts across the axis, then collapses into the plate.
		pin.material_override.set_shader_parameter("firing_axis", face)
		pin.scale *= Vector3(.61, 1.38, 1.)
	pin.material_override.set_shader_parameter("hold_fraction", .46 if primary else .36)
	pin.reparent(skim, true)
	if primary and shield:
		var relay := _burst(group, plate + face * .035, size * 1.82, 3, color, .125, 2.7, delay)
		relay.reparent(skim, true)

	var count := 6 + 2 * int(quality >= 5) + 2 * int(group.get("weapon") == &"missile")
	if live_combat:
		if group.gain <= .26: return
		count = 9 if primary else 3
	var ember := color.lerp(Color(1., .29, .055), .68 if not shield else .15)
	for i in count:
		var heavy := i % 2 == 1
		var release := rng.randf_range(.060, .085) if heavy else rng.randf_range(SPALL_START, .053)
		var life := (SPALL_END if heavy else .215) - release - rng.randf_range(0., .012)
		var ray := _spall_ray(fan, float(i) / (count - 1), rng)
		var speed := (rng.randf_range(7.5, 15.) if heavy else rng.randf_range(21., 35.)) * maxf(.72, size)
		if primary and heavy:
			_plate_chip(group, origin, ray * speed, delay + release, size, rng)
		var chip := _material(STREAK, group, life, delay + release)
		chip.set_shader_parameter("tint", ember if heavy else color)
		chip.set_shader_parameter("energy", 2.25 if heavy else 1.9)
		chip.set_shader_parameter("width", (.26 if heavy else .12) * size)
		chip.set_shader_parameter("screen_min_px", 8. if heavy else 4.)
		chip.set_shader_parameter("streak_length", speed * (.055 if heavy else .029))
		var spark := MeshInstance3D.new()
		spark.mesh = _quad_mesh
		spark.material_override = chip
		spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spark.custom_aabb = AABB(-Vector3.ONE, Vector3.ONE * 2.)
		spark.position = origin
		spark.quaternion = Quaternion(Vector3.BACK, -ray)
		group.node.add_child(spark)
		group.moving.append(DebrisMotion.new(spark,ray*speed,delay+release,1.2))

	# Only cool, low-density flow survives the last chips.
	var start := origin + incoming_normal * size * .21
	var mist := _impact_particle(group, start, size * 1.65, IMPACT_END - MIST_START,
			delay + MIST_START, rng, false, .58)
	mist.material_override.set_shader_parameter("mist_tint", ember)
	group.moving.append(DebrisMotion.new(mist,incoming_normal*size*3.4,delay+MIST_START,7.))


func _weapon_impact(group: Dictionary, cue: Dictionary) -> void:
	var at: Vector3 = group.b
	var direction: Vector3 = group.get("launch_point", group.a).direction_to(at)
	var size: float = cue.size
	var quality: int = cue.quality
	var layer: StringName = cue.layer
	var tint: Color = cue.tint
	var target = group.anchors.get("target_visual")
	var first_mat: int = group.materials.size()
	var impact_tint := tint
	if layer == &"shield":
		impact_tint = tint.lerp(Color(0.20, 0.65, 1.0), 0.40)
	elif layer == &"hull":
		impact_tint = tint.lerp(Color(1.0, 0.30, 0.035), 0.45)
	_grazing_hit(group, at, direction, target if is_instance_valid(target) else null,
			group.shield, impact_tint, size, quality, cue.rng, cue.delay)
	_grade_weapon(group, first_mat)


func _motor_streak(seed_value: float, nozzle_z: float) -> MeshInstance3D:
	_mesh_setup()
	var plume := MeshInstance3D.new()
	plume.name = "ExhaustPressureJet"
	plume.mesh = _ribbon_mesh
	plume.custom_aabb = AABB(Vector3(-.5, -.5, 0.), Vector3(1., 1., 5.))
	plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# One axial ribbon combines the nozzle, pressure cells and optical bloom.
	# The three original lateral jets used to silhouette a bright triangle.
	var plume_mat := _take_material(_beam_shader(STREAK))
	plume_mat.set_shader_parameter("nozzle_z", nozzle_z)
	plume_mat.set_shader_parameter("seed", seed_value)
	plume_mat.set_shader_parameter("turbulence", EXHAUST_NOISE)
	plume_mat.set_shader_parameter("screen_compensation", screen_compensation)
	plume_mat.set_shader_parameter("screen_min_px", 4.)
	plume_mat.set_shader_parameter("motor", true)
	plume.material_override = plume_mat
	return plume


const BODY_SCALE := 0.48
var _metal: StandardMaterial3D
var _body: CylinderMesh
var _nose: CylinderMesh
var _fin: BoxMesh


func _missile_geometry() -> void:
	if _metal: return
	_metal = StandardMaterial3D.new()
	_metal.albedo_color = Color(0.54, 0.62, 0.70)
	_metal.metallic = 0.65
	_metal.roughness = 0.32
	_body = CylinderMesh.new()
	_body.top_radius = 0.060 * BODY_SCALE
	_body.bottom_radius = 0.060 * BODY_SCALE
	_body.height = 0.42 * BODY_SCALE
	_body.radial_segments = 8
	_nose = CylinderMesh.new()
	_nose.top_radius = 0.0
	_nose.bottom_radius = 0.060 * BODY_SCALE
	_nose.height = 0.15 * BODY_SCALE
	_nose.radial_segments = 8
	_fin = BoxMesh.new()
	_fin.size = Vector3(0.23, 0.016, 0.16) * BODY_SCALE


func _missile_body(scale_factor: float, seed_value: float) -> Dictionary:
	_missile_geometry()
	var root := Node3D.new()
	root.name = "HeavyMissileBody"
	add_child(root)
	root.scale = Vector3.ONE * scale_factor
	for i in 2:
		var mi := MeshInstance3D.new()
		mi.mesh = _body if i == 0 else _nose
		mi.material_override = _metal
		mi.rotation.x = -PI * 0.5
		mi.position.z = 0. if i == 0 else -0.285 * BODY_SCALE
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	for i in 2:
		var fin := MeshInstance3D.new()
		fin.mesh = _fin
		fin.material_override = _metal
		fin.position.z = 0.13 * BODY_SCALE
		fin.rotation.z = i * PI * 0.5
		fin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(fin)
	var plume := _motor_streak(seed_value, .21 * BODY_SCALE)
	root.add_child(plume)
	var trail := MeshInstance3D.new()
	trail.name = "SpentExhaustTrail"
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var trail_mat := _take_material(_beam_shader(TRAIL))
	trail_mat.set_shader_parameter("screen_compensation", screen_compensation)
	trail_mat.set_shader_parameter("screen_min_px", 3.)
	trail.material_override = trail_mat
	add_child(trail)
	root.hide()
	return {"node": root, "plume": plume.material_override, "trail": trail, "history": [], "times": [],
		"motion": {}, "delay": 0., "launched": false, "ignited": false, "phase": &"waiting",
		"focus": -INF, "display_phase": -INF, "thrust": -INF, "brightness": -INF,
		"trail_width": -INF, "trail_opacity": -INF}


# Change only the optical footprint. Coast, thrust and sound use the same
# physical clocks even when the camera moves while playback is paused.
func _missile_display(round: Dictionary, size: float, t: float, focus: float, eye: Vector3) -> float:
	var body: Node3D = round.node
	var near_weight := smoothstep(.80,1.24,focus/maxf(.01,eye.distance_to(body.global_position))) if eye.is_finite() else .5
	var burn := maxf(0., t - float(round.coast_time))
	var phase := clampf(burn / maxf(.01, round.arrival - round.delay - round.coast_time), 0., 1.)
	var display := size * lerpf(.64, 1.02, near_weight)
	var scale_factor := Vector3.ONE * display
	if body.scale != scale_factor: body.scale = scale_factor
	var plume: ShaderMaterial = round.plume
	if focus != round.focus:
		plume.set_shader_parameter(&"focus_distance",focus)
		round.focus = focus
	if phase != round.display_phase:
		plume.set_shader_parameter(&"phase",phase)
		round.display_phase = phase
	var trail: ShaderMaterial = round.trail.material_override
	var width := display * lerpf(.15,.26,phase)
	var opacity := lerpf(.60,1.15,near_weight) * smoothstep(0.,.26,burn)
	if width != round.trail_width:
		trail.set_shader_parameter(&"width",width)
		round.trail_width = width
	if opacity != round.trail_opacity:
		trail.set_shader_parameter(&"opacity",opacity)
		round.trail_opacity = opacity
	round.tail_length = display * lerpf(.48, 3.8, near_weight) * lerpf(.4, 1., phase)
	return display


func _missile_launch_frames(event: Dictionary, fallback: Vector3, aim: Vector3) -> Array[Dictionary]:
	var direction := (aim - fallback).normalized()
	var side := direction.cross(Vector3.UP).normalized()
	if side.length_squared() < 0.01: side = Vector3.RIGHT
	var inherited: Vector3 = event.get("source_velocity", Vector3.ZERO) / METERS_PER_UNIT
	var frames: Array[Dictionary] = []
	var source: Node3D = event.get("source_visual")
	if is_instance_valid(source) and source.visible:
		inherited = source.ship.body.velocity / METERS_PER_UNIT
		for mount in source.fx_mount_frames_world(aim, 3):
			frames.append({"origin": mount.origin, "outward": mount.normal, "inherited": inherited,
				"local_origin": source.to_local(mount.origin),
				"local_normal": source.global_basis.inverse() * mount.normal,
				"mount_index": mount.mount_index})
	if frames.is_empty():
		frames.append({"origin": fallback, "outward": side, "inherited": inherited, "mount_index": -1})
	return frames


func launch_missile(event: Dictionary) -> void:
	if not fx_enabled:
		return
	_mesh_setup()
	var a: Vector3 = event["from"] / METERS_PER_UNIT
	var b: Vector3 = event["to"] / METERS_PER_UNIT
	if not bool(event.hit):
		b += Vector3(1.4, 0.7, 0.0)
	if a.distance_squared_to(b) < 0.0001:
		return
	var id := int(event.flight_id)
	cancel_missile(id)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(event.get("visual_seed", 7919))
	var size := Profiles.scale_of(int(event.tier), int(event.star), bool(event.logistics))
	var flight := {"t": 0.0, "fresh": true, "life": float(event.duration), "a": a, "b": b,
		"size": size, "rounds": [], "event": event, "rng": rng,
		"resolved": false, "hit": bool(event.hit), "quality": 3, "layer": &"shield","shield_slot":-1}
	# Three sequential releases. The first arrival owns the existing one damage
	# settlement; the other two remain presentation rounds with later contacts.
	var launch_frames := _missile_launch_frames(event, a, b)
	for i in range(3):
		var round := _missile_body(size, rng.randf() * 100.0)
		round.launch_frame = launch_frames[i % launch_frames.size()]
		round.index = i
		round.delay = float(i) * MISSILE_BURST_INTERVAL
		round.arrival = float(event.duration) + float(round.delay)
		round.coast_time = minf(MISSILE_COAST_TIME, float(event.duration) * 0.46)
		round.origin = round.launch_frame.origin
		round.eject = round.launch_frame.outward
		round.drift_velocity = round.launch_frame.inherited + round.eject * size * 0.9
		round.patch = [Vector2.ZERO, Vector2(-0.14, 0.08), Vector2(0.12, -0.09)][i]
		round.landed = false
		round.node.position = round.origin
		round.node.quaternion = Quaternion(Vector3.FORWARD, (b - round.origin).normalized())
		flight.rounds.append(round)
	_flights[id] = flight
	stats.missile = int(stats.missile) + 1


func _begin_missile_round(flight: Dictionary, round: Dictionary) -> void:
	var source: Node3D = flight.event.get("source_visual")
	var frame: Dictionary = round.launch_frame
	var inherited: Vector3 = frame.inherited
	if is_instance_valid(source) and source.visible and frame.has("local_origin"):
		# Each release keeps its own native mount and follows the source's
		# current pose instead of reselecting between shots.
		round.origin = source.to_global(frame.local_origin)
		round.eject = (source.global_basis * frame.local_normal).normalized()
		inherited = source.ship.body.velocity / METERS_PER_UNIT
	else:
		round.origin = frame.origin + frame.inherited * float(round.delay)
		round.eject = frame.outward
	round.drift_velocity = inherited + round.eject * float(flight.size) * 0.9
	round.launched = true
	round.phase = &"coast"
	ensure_weapon_audio()
	# Cold ejection is silent; powered flight and contact retain their own cues.
	var release := _group(0.10, "MissileColdEjection")
	_burst(release, round.origin, float(flight.size) * .24, 3, Color(.55, .70, .85), .07, .35 * _exposure(round.origin))
	_flash(round.origin, round.eject, Color(.55, .76, 1.), .46 * float(flight.size), 2.8,
			source if is_instance_valid(source) else null)


func _missile_motion(round: Dictionary, endpoint: Vector3, age: float) -> Dictionary:
	var motion: Dictionary = round.motion
	var coast: float = round.coast_time
	var drift: Vector3 = round.drift_velocity
	if age <= coast:
		motion.p = round.origin + drift * maxf(0.0, age)
		motion.v = drift
		return motion
	var duration := maxf(0.01, float(round.arrival) - float(round.delay) - coast)
	var s := clampf((age - coast) / duration, 0.0, 1.0)
	var start: Vector3 = round.origin + drift * coast
	# Integrate the inherited transverse velocity while progressively replacing
	# it with engine thrust. Position, velocity and acceleration match at ignition.
	var displacement: Vector3 = endpoint - start - drift * duration * 0.5
	var inertia_travel := s - s * s * s + 0.5 * s * s * s * s
	motion.p = start + drift * duration * inertia_travel + displacement * s * s * s
	motion.v = drift * (1.0 - 3.0 * s * s + 2.0 * s * s * s) + displacement * (3.0 * s * s / duration)
	return motion


func _round_endpoint(flight: Dictionary, round: Dictionary) -> Vector3:
	var event: Dictionary = flight.event
	var target: Node3D = event.get("target_visual")
	if is_instance_valid(target):
		if bool(event.hit):
			var shield:bool=flight.layer==&"shield" if flight.resolved else (
				float(target.ship.hp.get(&"shield",0.0))>0.0 and not bool(event.get("pierced",false)))
			if round.index > 0 and float(target.ship.hp.get(&"shield", 0.0)) <= 0.0: shield = false
			round.shield = shield
			if shield and flight.shield_slot<0: flight.shield_slot=target.fx_shield_slot(flight.a)
			return target.fx_contact_world(flight.a,shield,round.patch,flight.shield_slot if shield else -1)
		return target.fx_center_world() + Vector3(1.4, 0.7, 0.0)
	var basis := _basis_for((flight.b - flight.a).normalized())
	return flight.b + (basis.x * round.patch.x + basis.y * round.patch.y) * float(flight.size) * 0.40


var _flight_ids: Array[int] = []


func _process_flights(dt: float) -> void:
	if _flights.is_empty(): return
	var camera := get_viewport().get_camera_3d()
	var eye := camera.global_position if camera else Vector3.INF
	var focus := _focus_distance()
	# Landing and cancellation can erase entries during the pass.
	_flight_ids.clear()
	for id: int in _flights: _flight_ids.append(id)
	for id in _flight_ids:
		if not _flights.has(id):
			continue
		var flight: Dictionary = _flights[id]
		if flight.fresh:
			flight.fresh = false
		else:
			flight.t = float(flight.t) + dt
		var event: Dictionary = flight.event
		var target_ship: EveShip = event.get("target_ship")
		if target_ship != null and not target_ship.alive:
			cancel_missile(int(id))
			continue
		var target: Node3D = event.get("target_visual")
		if is_instance_valid(target):
			var ship: EveShip = target.get("ship")
			if ship != null and not ship.alive:
				cancel_missile(int(id))
				continue
		# Preview uses the same cold launch and lead/secondary arrivals as combat.
		if not bool(flight.resolved) and float(flight.t) >= float(flight.life) and bool(event.get("preview", false)):
			resolve_missile(int(id), flight.b * METERS_PER_UNIT, bool(event.hit),
				int(event.get("quality", 3)), StringName(event.get("layer", &"shield")))
		var all_landed := true
		for round in flight.rounds:
			if bool(round.landed):
				continue
			all_landed = false
			var t := float(flight.t) - float(round.delay)
			if t < 0.0: continue
			if not bool(round.launched):
				round.node.show()
				_begin_missile_round(flight, round)
			var endpoint := _round_endpoint(flight, round)
			if bool(flight.resolved) and float(flight.t) >= float(round.arrival):
				_land_missile(flight, round, endpoint)
				continue
			var motion := _missile_motion(round, endpoint, t)
			var p: Vector3 = motion.p
			var tangent: Vector3 = motion.v.normalized()
			if tangent.length_squared() < 0.01: tangent = (endpoint - round.origin).normalized()
			var burn_age := t - float(round.coast_time)
			# The rack ejects the body sideways with its nose already facing the
			# attack direction. Engine thrust then overtakes the transverse drift.
			var engine_axis: Vector3 = (endpoint - round.origin).normalized()
			var facing_axis := engine_axis.slerp(tangent, smoothstep(0.16, 0.38, burn_age)).normalized()
			round.node.position = p
			round.node.quaternion = Quaternion(Vector3.FORWARD, facing_axis)
			var display_scale := _missile_display(round,flight.size,t,focus,eye)
			var thrust := smoothstep(0.0, EveCombatCore.MISSILE_IGNITION_TIME, burn_age) * (0.55 + smoothstep(0.10, 0.58, burn_age) * 1.35)
			var glow_rise := smoothstep(0.0, MISSILE_GLOW_RISE_TIME, burn_age)
			var brightness := smoothstep(0.0, 0.12, burn_age) * lerpf(0.025, 1.0, glow_rise * glow_rise)
			var plume: ShaderMaterial = round.plume
			plume.set_shader_parameter(&"age",t)
			if round.thrust != thrust:
				plume.set_shader_parameter(&"power",thrust)
				round.thrust = thrust
			if round.brightness != brightness:
				plume.set_shader_parameter(&"brightness",brightness)
				round.brightness = brightness
			if burn_age <= 0.0: continue
			round.phase = &"boost"
			if not bool(round.ignited) and thrust >= MISSILE_AUDIO_IGNITION_POWER and brightness >= MISSILE_AUDIO_IGNITION_BRIGHTNESS:
				round.ignited = true
				# The optical jet must be visibly lit, not merely producing low thrust.
				var seed_value := int(event.get("visual_seed", 0)) + int(round.index)
				var source_id := int(event.get("source_id", -1))
				weapon_audio.fire(&"missile", int(event.tier), seed_value, source_id)
				round.engine_voice = weapon_audio.start_engine(int(event.tier), seed_value, source_id)
			var history: Array = round.history
			var times: Array = round.times
			history.append(p - facing_axis * .1008 * display_scale)
			times.append(float(flight.t))
			while history.size() > 2 and (float(flight.t) - float(times[0]) > .135
					or p.distance_to(history[0]) > float(round.tail_length)):
				history.pop_front()
				times.pop_front()
			if history.size() >= 2:
				var trail: MeshInstance3D = round.trail
				var mesh := _polyline_mesh(history, trail.mesh as ArrayMesh)
				if trail.mesh == null: trail.mesh = mesh
				trail.custom_aabb = mesh.get_aabb().grow(8.0)
		if all_landed:
			_flights.erase(id)


func _land_missile(flight: Dictionary, round: Dictionary, at: Vector3) -> void:
	if bool(round.landed):
		return
	round.landed = true
	round.phase = &"landed"
	if weapon_audio != null:
		weapon_audio.stop_engine(round.get("engine_voice"))
		round.engine_voice = null
	if bool(flight.hit):
		var motion := _missile_motion(round, at, float(round.arrival) - float(round.delay))
		var target = flight.event.get("target_visual")
		var blast := _missile_detonation(at, motion.v.normalized(), float(flight.size) * float(round.get("impact_scale",1.0)),
				flight.rng, target if is_instance_valid(target) else null, round.get("shield", flight.layer == &"shield"),
				flight.event.tier, round.index, round.origin)
		if weapon_audio != null:
			var tier := int(flight.event.tier)
			var seed_value := int(flight.event.get("visual_seed", 0)) + int(round.index)
			var source_id := int(flight.event.get("source_id", -1))
			if WEAPON_AUDIO.size_for(tier) == "large":
				# Preserve the heavy audio cue at peak ejecta, on the pausable FX clock.
				blast.audio_cue = {"family": &"missile_hit", "tier": tier, "seed": seed_value, "source": source_id,
					"delay": .100}
			else:
				weapon_audio.fire(&"missile_hit", tier, seed_value, source_id)
	if is_instance_valid(round.node):
		round.node.queue_free()
	round.node = null
	if is_instance_valid(round.trail):
		if round.trail.mesh != null:
			var tail := _group(0.14, "ExhaustRelease")
			round.trail.reparent(tail.node, true)
			var mat: ShaderMaterial = round.trail.material_override
			mat.set_shader_parameter("age", 0.0)
			mat.set_shader_parameter("lifetime", 0.14)
			tail.materials.append(mat)
		else:
			round.trail.queue_free()
	round.trail = null


func _impact_particle(group: Dictionary, at: Vector3, size: float,
		life: float, delay: float, rng: RandomNumberGenerator, splash: bool = false,
		energy: float = 2.4, temperature: float = 1.2) -> MeshInstance3D:
	var mat := _eve_sprite(group, at, size, EVE_IMPACT, life, delay)
	mat.set_shader_parameter("atlas", IMPACT_SPLASH if splash else IMPACT_FIRE)
	mat.set_shader_parameter("flow_atlas", IMPACT_SPLASH_FLOW if splash else IMPACT_FIRE_FLOW)
	mat.set_shader_parameter("color_ramp", IMPACT_ORANGE_RAMP)
	mat.set_shader_parameter("heat_ramp", IMPACT_HEAT_RAMP)
	mat.set_shader_parameter("rotation", rng.randf() * TAU)
	mat.set_shader_parameter("energy", energy)
	mat.set_shader_parameter("temperature", temperature)
	mat.set_shader_parameter("first_frame", 1.0 if splash else 8.0)
	mat.set_shader_parameter("last_frame", 32.0 if splash else 38.0)
	return group.node.get_child(group.node.get_child_count() - 1) as MeshInstance3D


func _missile_detonation(at: Vector3, direction: Vector3, size: float, rng: RandomNumberGenerator,
		target: Node3D = null, shield := false, tier := 3, packet := 0, launch := Vector3.INF) -> Dictionary:
	# The resolved contact owns the whole blast. A second, long-lived white
	# compression sprite would reignite over both following presentation rounds.
	var group := _group(IMPACT_END, "HeavyMissileMainBlast")
	group.tier = tier
	group.weapon = &"missile"
	_set_grade(group, tier, packet, launch if launch.is_finite() else at, at)
	_grazing_hit(group, at, direction, target, shield, _weapon_color(&"missile"), size, 5, rng)
	_grade_weapon(group)
	return group


func cancel_missile(id: int) -> void:
	if not _flights.has(id):
		return
	for round in _flights[id].rounds:
		if weapon_audio != null: weapon_audio.stop_engine(round.get("engine_voice"))
		if is_instance_valid(round.node):
			round.node.queue_free()
		if is_instance_valid(round.trail):
			round.trail.queue_free()
	_flights.erase(id)


func resolve_missile(id: int, at_meters: Vector3, hit: bool, quality: int, layer: StringName,
		shield_slot:int=-1) -> void:
	if not _flights.has(id):
		return
	var flight: Dictionary = _flights[id]
	if bool(flight.resolved):
		return
	flight.resolved = true
	flight.hit = hit
	flight.quality = quality
	flight.layer = layer
	if shield_slot>=0: flight.shield_slot=shield_slot
	flight.b = at_meters / METERS_PER_UNIT
	var contact:=_round_endpoint(flight, flight.rounds[0])
	_land_missile(flight, flight.rounds[0],contact)
	var target=flight.event.get("target_visual")
	if bool(flight.event.get("preview",false)) and hit and is_instance_valid(target):
		present_impact({"hit":true,"layer":layer,"layers":{layer:1.0},"breaks":[]},target,flight.a,contact)

# Older callers use the same new family renderer; no legacy material path remains.
func spawn_tracer(from_meters: Vector3, to_meters: Vector3, hit: bool, quality: int = 3) -> void:
	spawn_weapon(&"proj", from_meters, to_meters, hit, quality)

func spawn_artillery(from_meters: Vector3, to_meters: Vector3, quality: int = 3) -> void:
	spawn_weapon(&"laser", from_meters, to_meters, true, quality)

func set_artillery_colors(_core: Color, edge: Color) -> void:
	laser_tint = edge

func spawn_hit(pos_meters: Vector3, quality: int, layer: StringName = &"") -> void:
	if not fx_enabled:
		return
	var group := _group(IMPACT_END, "Contact")
	var tint := Color(0.25, 0.65, 1.0) if layer == &"shield" else Color(1.0, 0.42, 0.10)
	_set_grade(group, 3, 0, pos_meters / METERS_PER_UNIT, pos_meters / METERS_PER_UNIT)
	_grazing_hit(group, pos_meters / METERS_PER_UNIT, Vector3.DOWN, null,
			layer == &"shield", tint, .65, quality, RandomNumberGenerator.new())
	_grade_weapon(group)

func spawn_boom(pos_meters: Vector3) -> void:
	if not fx_enabled:
		return
	var at := pos_meters / METERS_PER_UNIT
	var group := _group(0.85, "Reactor")
	_burst(group, at, 3.2, 2, Color(1.0, 0.28, 0.04), 0.42, 5.0)
	_burst(group, at, 5.0, 1, Color(1.0, 0.55, 0.12), 0.58, 2.0)


func present_impact(event: Dictionary, visual: Node3D, source: Vector3, contact: Vector3) -> void:
	if not fx_enabled or not event.hit or not is_instance_valid(visual):
		return
	if live_combat and visual is EveShipVisual:
		# Keep hit bookkeeping and the persistent overlay registered on the
		# hull. Only the directional pass should contribute light this hit.
		visual.flash_hit(event.layer)
		if visual._flash_mat:
			visual._flash_mat.albedo_color.a = 0.
			visual._flash_peak = 0.
	else:
		visual.receive_impact(event,contact,source)
	# Skill projectiles bypass spawn_weapon. Use the resolved point (including
	# secondary targets) and the same empire spectrum as the bow discharge.
	var serial := int(event.get("skill_serial", 0))
	if serial > 0 and event.get("damage", 0.) > 0.:
		var id := Vector2i(event.source_id, serial)
		var group := _group(IMPACT_END, "SkillContact")
		var tint := Color(.94, .72, .45)
		group.tier = int(event.get("tier", 3))
		if live_skills.has(id):
			var caster: EveShipVisual = live_skills[id].combat.source
			if is_instance_valid(caster) and caster.ship:
				if visual is EveShipVisual and visual.ship.team != caster.ship.team:
					_skill_contacts.get_or_add(id, {})[visual.ship.id] = true
				tint = CastProfiles.equip_proc(caster.ship.ship_key).ink
				group.tier = caster.ship.cost
		var rng := RandomNumberGenerator.new()
		rng.seed = int(event.get("visual_seed", 1))
		_set_grade(group, group.tier, 0, source, contact)
		_grazing_hit(group, contact, source.direction_to(contact), visual, event.layer == &"shield",
				tint, Profiles.scale_of(group.tier), int(event.get("quality", 3)), rng)
		_grade_weapon(group)
	var breaks:Array=event.get("breaks",[])
	if breaks.has(&"shield"):
		var shield:Node3D=visual.get("_shield_fx")
		if shield!=null:
			shield.collapse()
	if breaks.has(&"armor"):
		var group:=_group(IMPACT_END,"ArmorFracture")
		var incoming := contact.direction_to(source)
		var basis := _basis_for(Vector3.UP if incoming.is_zero_approx() else incoming)
		var rng:=RandomNumberGenerator.new()
		rng.seed=int(event.get("visual_seed",1))*17+41
		var size:float=clampf(visual.fx_hull_span()*0.16,0.16,0.75)
		if not _spall_mesh:
			_spall_mesh = PrismMesh.new()
			_spall_mesh.size = Vector3.ONE
		for i in range(7):
			var mi:=MeshInstance3D.new()
			mi.mesh=_spall_mesh
			mi.material_override=_material(DEBRIS,group,IMPACT_END - SPALL_START,SPALL_START)
			mi.material_override.set_shader_parameter("seed",float(i)*2.71)
			mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			group.node.add_child(mi)
			mi.position=contact
			mi.scale=Vector3(0.14,0.04,0.09)*size
			mi.rotation=Vector3(rng.randf()*TAU,rng.randf()*TAU,rng.randf()*TAU)
			var velocity := _spall_ray(basis, i / 6., rng) * rng.randf_range(1.8, 4.2) * size
			group.moving.append(DebrisMotion.new(mi,velocity,SPALL_START,4.,Vector3(1,2,1)))


func spawn_ship_destruction(visual: Node3D, tier: int = 3, seed_value: int = 1,
		velocity_meters := Vector3.ZERO) -> void:
	if not fx_enabled or not is_instance_valid(visual) or not visual.is_inside_tree() \
			or not is_instance_valid(visual.hull_root) or not visual.hull_root.is_inside_tree():
		return
	if visual.has_meta(WarpIn.ACTIVE):
		visual.get_meta(WarpIn.ACTIVE).finish()
	stats.destruction = int(stats.destruction) + 1
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 15485863 + 71
	var group := _group(2.6, "HullDestruction")
	var snapshot:=Node3D.new()
	snapshot.name="DestroyedHull"
	# Copy geometry and attached engines, without duplicating the live shield's
	# script, atlas pool or per-hit material state into the wreck.
	for child in visual.hull_root.get_children():
		if child.name!=&"ShieldImpacts":
			snapshot.add_child(child.duplicate())
	group.node.add_child(snapshot)
	snapshot.global_transform = visual.hull_root.global_transform
	var drift := (velocity_meters / METERS_PER_UNIT).limit_length(0.9) * 0.18
	group.moving.append(DebrisMotion.new(snapshot,drift,0.,0.,Vector3(.025,.012,.07),.20))
	# A mesh/material snapshot owns its death clock. No shared live-hull material
	# or business alive flag is changed, and the real ship labels disappear now.
	var crack_seed := float(seed_value % 997) * 0.13
	for mi in visual._all_meshes(snapshot):
		if mi.mesh == null: continue
		for surface in mi.mesh.get_surface_count():
			var original: Material = mi.get_active_material(surface)
			if original is ShaderMaterial:
				var material: ShaderMaterial = original.duplicate()
				material.set_shader_parameter("death_active", true)
				material.set_shader_parameter("death_seed", crack_seed)
				material.set_shader_parameter("death_center", mi.mesh.get_aabb().get_center())
				material.set_shader_parameter("death_extent", mi.mesh.get_aabb().size)
				material.set_shader_parameter("age", 0.0)
				mi.set_surface_override_material(surface, material)
				group.materials.append(material)
		if mi.material_overlay is StandardMaterial3D:
			# The dummy renderer has no StandardMaterial3D shader instance
			# for a cloned overlay. The original ship still owns hit feedback.
			if DisplayServer.get_name() == "headless":
				mi.material_overlay = null
				continue
			mi.material_overlay=mi.material_overlay.duplicate()
			if not group.has("overlays"):
				group.overlays=[]
			group.overlays.append({"material":mi.material_overlay,"peak":mi.material_overlay.albedo_color.a})
	var center: Vector3 = visual.fx_center_world()
	var span: float = visual.fx_hull_span()
	var size := clampf(span * 0.40, 0.45, 2.3)
	var sites: Array = visual.fx_destruction_sites()
	var bow: Vector3 = (visual.global_basis * visual.get("_bow_local")).normalized()
	sites.sort_custom(func(a: Vector3,b: Vector3) -> bool: return (a-center).dot(bow) > (b-center).dot(bow))
	var count := 4 + clampi(tier,1,5)
	for i in range(count):
		var delay := 0.10 + float(i) * (0.043 + float(tier) * 0.003)
		var site_index := clampi(int(float(i)/float(count-1)*float(sites.size()-1)) + rng.randi_range(-1,1),0,maxi(0,sites.size()-1))
		var at: Vector3 = sites[site_index] if not sites.is_empty() else center
		at += drift * delay
		_impact_particle(group, at, size * rng.randf_range(0.55,0.90), 0.60, delay, rng, false, 3.0, 1.2)
		_burst(group, at, size * 0.52, 0, Color(1.0,0.82,0.40), 0.14, 2.5, delay)
	var main_time := 0.30 + float(tier) * 0.026
	group.shake = {"at": main_time, "strength": 0.18 + 0.12 * clampi(tier, 1, 5)}
	# Retire the expensive explosion group on its usual schedule. Only the
	# charred fragment and one spark batch live through the cooling phase.
	var wreck := Wreck.new()
	_group(Wreck.DELAY + Wreck.DURATION, "BurningWreck", wreck)
	wreck.configure(visual, drift, seed_value)
	_burst(group, center, size * 1.2, 0, Color(1.0,0.88,0.62), 0.19, 4.0, main_time)
	_burst(group, center, size * 3.3, 1, Color(1.0,0.55,0.15), 0.66, 1.0, main_time)
	for i in range(3):
		var offset := Vector3(rng.randf_range(-0.3,0.3),rng.randf_range(-0.25,0.25),rng.randf_range(-0.3,0.3))*size
		_impact_particle(group, center + offset, size * (1.4 + float(i)*0.22),
			0.86 + float(i)*0.13, main_time+float(i)*0.055, rng, false, 3.5, 1.2)
	# A restrained count of solid, tumbling plate fragments carries the silhouette
	# after the hot gas fades. They do not affect collision, loot or the simulator.
	var shard_mesh := BoxMesh.new()
	shard_mesh.size = Vector3.ONE
	for i in range(10 + tier * 2):
		var shard := MeshInstance3D.new()
		shard.mesh = shard_mesh
		shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var material := _material(DEBRIS, group, 1.8+rng.randf()*0.35, main_time)
		material.set_shader_parameter("seed", rng.randf()*100.0)
		shard.material_override = material
		group.node.add_child(shard)
		var origin: Vector3 = sites[rng.randi_range(0,sites.size()-1)] if not sites.is_empty() else center
		shard.position = origin
		shard.rotation = Vector3(rng.randf()*TAU,rng.randf()*TAU,rng.randf()*TAU)
		shard.scale = Vector3(rng.randf_range(0.04,0.11),rng.randf_range(0.012,0.025),rng.randf_range(0.02,0.06))*size
		var direction := (origin-center).normalized()
		if direction.length_squared()<0.001:
			direction=Vector3.RIGHT
		group.moving.append(DebrisMotion.new(shard,direction*rng.randf_range(0.35,0.85)*size+drift,
			main_time,.8,Vector3(rng.randf_range(-1.6,1.6),rng.randf_range(-1.6,1.6),rng.randf_range(-1.6,1.6))))


## Visual choreography only; gameplay owns deployment, targeting and damage.
func deploy_drone_squadron(source: Node3D, target: Node3D, model_index: int = 0) -> Node3D:
	if not fx_enabled or not is_instance_valid(source) or not is_instance_valid(target):
		return null
	var script := _drone_squadron()
	# DURATION 走常量表而不是 `script.DURATION`：load() 回来的是 GDScript 资源，
	# 运行时访问脚本常量只能通过 get_script_constant_map()。
	var duration := float(script.get_script_constant_map().get("DURATION", 1.0))
	var group := _group(duration, "DroneSquadron")
	var squadron: Variant = script.new()
	group.node.add_child(squadron)
	squadron.configure(self, source, target, model_index)
	group.drone_squadron = squadron
	stats.drone += 1
	return squadron


func spawn_drone_round(from: Vector3, target: Node3D) -> void:
	if not is_instance_valid(target):
		return
	var shield := float(target.ship.hp[&"shield"]) > 0.0
	var slot: int = target.fx_shield_slot(from) if shield else -1
	var contact: Vector3 = target.fx_contact_world(from, shield, Vector2.ZERO, slot)
	var flight:=from.distance_to(contact)/Profiles.DRONE_PACKET_SPEED
	var group := _group(flight + IMPACT_END, "DroneRound")
	group.weapon=&"drone"
	group.hit=true
	group.shield=shield
	group.shield_slot=slot
	group.a=from
	group.b=contact
	group.path_stage=true
	group.anchors={"target_visual":target}
	_set_grade(group, 1, 0, from, contact)
	var tint:=Color(0.65,0.30,1.0)
	_drone_projectile(group, from, contact, Profiles.drone_round_scale(), tint)
	group.launch_point = from
	group.propagation_time = flight
	group.contact_cue = {"delay":flight, "tint":tint, "size":.52, "quality":3,
		"layer":&"shield" if shield else &"armor", "rng":RandomNumberGenerator.new()}
	_serial += 1
	group.path_stage=false
	group.drone_round = {"target": weakref(target), "from": from, "shield": shield,
		"slot": slot, "material": group.paths[0].material,"flight":flight,"landed":false}
	_grade_weapon(group)


func _advance_drone_round(group: Dictionary) -> void:
	var round: Dictionary = group.drone_round
	var target: Node3D = round.target.get_ref()
	if not is_instance_valid(target):
		group.node.hide()
		return
	# Launch positions stay in world space; only the receiving shield follows.
	if not round.landed and float(group.t)>=float(round.flight):
		round.landed=true
		if round.shield:
			target._ensure_shield_fx()
			target.get("_shield_fx").fire_slot(round.slot, live_combat)


func clear_flights() -> void:
	for id in _flights.keys():
		cancel_missile(int(id))

func clear() -> void:
	for lamp in _flashes:
		lamp.release()
	if is_instance_valid(_orbit):
		_orbit.clear_shake()
	for child in get_children():
		if child is WarpIn:
			child.finish()
	clear_skills()
	_cannon_salvos.clear()
	clear_flights()
	if weapon_audio != null: weapon_audio.clear()
	if electronic != null: electronic.clear()
	_electronic_relations.clear()
	for ref in _electronic_visuals:
		var visual = ref.get_ref()
		if is_instance_valid(visual): visual.set_electronic_status(0.0, 0.0)
	_electronic_visuals.clear()
	for group in _fx:
		if is_instance_valid(group.node):
			group.node.queue_free()
	_fx.clear()

func _process(delta: float) -> void:
	if weapon_audio != null: weapon_audio.set_timing(paused, playback_rate)
	if not fx_enabled:
		clear()
		return
	if electronic != null: electronic.advance(0.0 if paused else delta * playback_rate)
	sync_attachments()
	for group in _fx:
		if group.has("skim"):
			if is_instance_valid(group.skim) and group.skim.is_inside_tree() \
					and is_instance_valid(group.skim_anchor) and group.skim_anchor.is_inside_tree():
				var skim: Node3D = group.skim
				var pose: Transform3D = group.skim_anchor.global_transform * group.skim_local
				if skim.global_transform != pose: skim.global_transform = pose
			else:
				group.erase("skim")
		if paused and group.has("roll"): _sync_roll(group)
		if group.has("drone_squadron"):
			group.drone_squadron.sync_display()
	if paused:
		# Camera changes still affect display size while simulation is frozen.
		if _flights.is_empty(): return
		var camera := get_viewport().get_camera_3d()
		var eye := camera.global_position if camera else Vector3.INF
		var focus := _focus_distance()
		for id in _flights:
			var flight: Dictionary = _flights[id]
			for round in flight.rounds:
				if is_instance_valid(round.node):
					_missile_display(round,flight.size,float(flight.t)-float(round.delay),focus,eye)
		return
	var dt := delta * playback_rate
	_clock += dt
	for lamp in _flashes:
		if lamp.visible: lamp.advance(dt)
	_process_cannon_salvos(dt)
	_process_flights(dt)
	# Impact callbacks may spawn new groups. Append freely, then evict after traversal.
	_advancing_fx = true
	for i in range(_fx.size() - 1, -1, -1):
		var group := _fx[i]
		if not is_instance_valid(group.node):
			_fx.remove_at(i)
			continue
		if group.fresh:
			group.fresh = false
		else:
			group.t = float(group.t) + dt
		var age: float = group.t
		if age >= float(group.life):
			group.node.queue_free()
			_fx.remove_at(i)
			continue
		if group.has("shake") and group.t >= group.shake.at:
			if is_instance_valid(_orbit):
				_orbit.add_shake(group.shake.strength)
			group.erase("shake")
		if group.node is Wreck:
			group.node.advance(group.t)
		if group.has("audio_cue") and float(group.t) + 0.00001 >= float(group.audio_cue.delay):
			var cue: Dictionary = group.audio_cue
			if weapon_audio != null: weapon_audio.fire(cue.family, int(cue.tier), int(cue.seed), int(cue.source))
			group.erase("audio_cue")
		if group.has("contact_cue") and group.t >= group.contact_cue.delay:
			_weapon_impact(group, group.contact_cue)
			group.erase("contact_cue")
		elif group.has("roll"):
			_sync_roll(group)
		# All fresh materials are initialized at age zero. Impacts added to
		# older groups still receive their parent's exact clock on this tick.
		var materials: Array = group.materials
		if age != 0. and not materials.is_empty():
			var material_age := age * float(group.get("material_time_scale", 1.0))
			if material_age != group.get("last_age",0.) or materials.size() != group.get("last_count",0):
				for mat: ShaderMaterial in materials:
					mat.set_shader_parameter(&"age",material_age)
				group.last_age = material_age
				group.last_count = materials.size()
		if group.has("drone_squadron"):
			group.drone_squadron.advance(float(group.t))
		if group.has("drone_round"):
			_advance_drone_round(group)
		if group.has("overlays"):
			var fade := pow(maxf(0.0, 1.0 - float(group.t) / .18), 2.0)
			for overlay in group.overlays:
				overlay.material.albedo_color.a = overlay.peak * fade
			if fade == 0.: group.erase("overlays")
		for mover: DebrisMotion in group.moving:
			mover.sample(age)
	_advancing_fx = false
	_trim_fx()
