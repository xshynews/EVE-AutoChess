extends "res://scripts/starchess/sc_surface.gd"

## Reusable per-arena trigger bus. Coordinates are world units, except the
## tactical input, which is a viewport pixel. Each cue owns its arena branch.
const OPTICS := preload("res://scripts/starchess/sc_trigger_optics.gdshader")
const PROFILES := preload("res://scripts/starchess/sc_ship_vfx_profiles.gd")
const LEVEL_FX := preload("res://scripts/starchess/sc_level_fx.gd")
const ICE := Color("5cc4ea")
const SILVER := Color("9fd9f2")
const RECEIPT_LIMIT := 3
const INTERVAL := .065
const INJECT_HIT := .205
const LATCH := .045
const SHUTTER := .34
const SCAN := .42
const AZIMUTH := .48
const STROBE := .28
const LOCK := .32
const RETICLE_UV := .86
const CAST_RADIUS := .56
const SHAFT_HEIGHT := .26
const ARC_NEIGHBOR := 6.
const DISCHARGE_TIME := .215
const COMBAT_DISCHARGE_TIME := .200
enum Kind { UPGRADE, KEYWORD, INJECTION, CAST, EQUIP }
enum Pass { CLAMP, WAVE, GANTRY, PLATE, LIDAR, DOME = 6, SPARK, DISC, LANCE, PILLAR, FLARE, EMBER, CANOPY }
# Geometry uses its optical pass as the bucket key. Sparks also need an exact capacity.
enum Bucket { BRANCH = -3, TRACE, LENS, SPARK_BASE = 100 }
const POOL_LIMIT := 32

# Cache only cue settings owned by this bus. Animation and hull contact
# uniforms are updated separately, including by BattleFx on shared plates.
class OpticMaterial extends ShaderMaterial:
	var kind: int = -1
	var ink: Color
	var trim: Color
	var accent: Color
	var harmonic := false
	var combat := false
	var rank: int = -1
	var empire: int = -1
	var receiver := false
	var rolling := false

# Local screen copy under the HUD. The compact polynomial has zero value,
# slope and curvature at both boundaries of the advancing refractive wall.
const LENS := """
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear;
uniform float front;
uniform float strength;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = max(length(p), 0.0001);
	float x = (r - front) / 0.165;
	float k = max(1.0 - x * x, 0.0);
	float gate = k * k * k * smoothstep(0.0, 0.14, r);
	vec2 shift = (p / r) * (x * strength * 3.5) * SCREEN_PIXEL_SIZE;
	vec2 uv = clamp(SCREEN_UV - shift, SCREEN_PIXEL_SIZE, vec2(1.0) - SCREEN_PIXEL_SIZE);
	COLOR = vec4(texture(scene, uv).rgb, gate);
}
"""

static var _disc := PlaneMesh.new()
static var _quad := QuadMesh.new()
static var _shell: SphereMesh
static var _lens_shader: Shader
static var _identity_buffers: Dictionary[int, PackedFloat32Array] = {}
# Internal children keep idle entries in the tree but out of active FX counts.
var _idle_2d: Control
var _idle_3d: Node3D
var _idle: Dictionary[int, Array] = {}
var _plate_materials: Array[OpticMaterial] = []
var arena: EveBattleArena
var manual_clock := false
var _events: Array[Dictionary] = []
var _slots: Array[Rect2] = []
var _readout_alpha := 1.


func _in_combat() -> bool:
	return is_instance_valid(arena.unit_hud) and arena.unit_hud.combat


static func _prelock(age: float) -> float:
	return 1. - smoothstep(.012, LATCH, age)


static func _prepare_shaders() -> void:
	if _lens_shader != null:
		return
	_lens_shader = Shader.new()
	_lens_shader.code = LENS
	if DisplayServer.get_name() != "headless":
		OPTICS.get_rid()
		_lens_shader.get_rid()


func _ready() -> void:
	_prepare_shaders()
	mouse_filter = MOUSE_FILTER_IGNORE
	z_index = -1 # Keep traces and lens passes behind the unit meters.
	process_priority = 55
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	if not arena:
		var parent := get_parent()
		while parent and not arena:
			arena = parent as EveBattleArena
			parent = parent.get_parent()
		if not arena and owner:
			arena = owner.get_node_or_null("Arena") as EveBattleArena
	_watch_arena_exit()
	set_process(not manual_clock and not _events.is_empty())


func setup(host: EveBattleArena) -> void:
	if host != arena:
		_unbind_combat()
		_discard_effects()
	arena = host
	_watch_arena_exit()
	if is_instance_valid(arena) and not arena.attack_presented.is_connected(_on_gear_hit):
		arena.attack_presented.connect(_on_gear_hit)
		# The arena bus is staged before the first promotion. A combat-only
		# HUD can also create a bus mid-cast, where level warmup would stall.
		if not _in_combat() and DisplayServer.get_name() != "headless":
			LEVEL_FX.prewarm_shaders()


func _watch_arena_exit() -> void:
	if is_instance_valid(arena) and not arena.tree_exiting.is_connected(_discard_effects):
		arena.tree_exiting.connect(_discard_effects)


func _unbind_combat() -> void:
	if not is_instance_valid(arena): return
	if arena.tree_exiting.is_connected(_discard_effects):
		arena.tree_exiting.disconnect(_discard_effects)
	if arena.attack_presented.is_connected(_on_gear_hit):
		arena.attack_presented.disconnect(_on_gear_hit)


func _on_gear_hit(event: Dictionary) -> void:
	# CombatSkills marks reflected, burning and detonation damage only for
	# the synchronous hit callback. A multi-target hit gets one source flash.
	if not event.get("hit", false) or int(event.get("skill_serial", 0)) <= 0: return
	var source := arena.get_ship_visual(event.source_id) as EveShipVisual
	if not _alive(source) or not source.ship or not source.ship.skill_memory.get("gear_dot", false): return
	for e in _events:
		if e.kind == Kind.EQUIP and e.hull == source and e.age >= 0. and e.age < .12:
			return
	emit_equip_proc(source.fx_center_world(), "", source)


func _nearest(pos: Vector3) -> EveShipVisual:
	var distance := arena.board.cell * .42
	var result: EveShipVisual
	for hull: EveShipVisual in arena.fx_ship_nodes().values():
		if not is_instance_valid(hull) or not hull.is_visible_in_tree() or hull.is_queued_for_deletion():
			continue
		var d := minf(hull.global_position.distance_to(pos), hull.fx_center_world().distance_to(pos))
		if d < distance:
			distance = d
			result = hull
	return result


func _take(key: int) -> Node:
	if not _idle.has(key): return null
	var bucket: Array = _idle[key]
	while not bucket.is_empty():
		var entry: Variant = bucket.pop_back()
		if is_instance_valid(entry) and not entry.is_queued_for_deletion():
			return entry as Node
	return null


static func _attach(parent: Node, node: Node) -> void:
	if node.get_parent() == null:
		parent.add_child(node)
	else:
		node.reparent(parent, false)


func _store(key: int, node: Node) -> void:
	if not is_instance_valid(node): return
	if not _idle.has(key):
		_idle[key] = []
	# A controller used off-tree will never receive _exit_tree() to drain a pool.
	if not is_inside_tree() or not _alive(arena) or node.is_queued_for_deletion() \
			or _idle[key].size() >= POOL_LIMIT:
		if node is CanvasItem or node is Node3D: node.hide()
		if not node.is_queued_for_deletion(): node.queue_free()
		return
	if node is CanvasItem:
		if not is_instance_valid(_idle_2d):
			_idle_2d = Control.new()
			_idle_2d.hide()
			_idle_2d.process_mode = Node.PROCESS_MODE_DISABLED
			_idle_2d.mouse_filter = MOUSE_FILTER_IGNORE
			add_child(_idle_2d, false, Node.INTERNAL_MODE_BACK)
		node.reparent(_idle_2d, false)
	else:
		if not is_instance_valid(_idle_3d):
			_idle_3d = Node3D.new()
			_idle_3d.hide()
			_idle_3d.process_mode = Node.PROCESS_MODE_DISABLED
			arena.add_child(_idle_3d, false, Node.INTERNAL_MODE_BACK)
		node.reparent(_idle_3d, false)
	_idle[key].append(node)


func _event(kind: Kind, pos: Vector3, title: String, ink: Color, trim: Color,
		duration: float, hull: EveShipVisual = null, delay := 0.) -> Dictionary:
	if not is_instance_valid(arena) or not arena.is_inside_tree() or not pos.is_finite():
		return {}
	if not is_instance_valid(hull):
		hull = _nearest(pos)
	var branch := _take(Bucket.BRANCH) as Node3D
	if branch == null:
		branch = Node3D.new()
	branch.name = "TriggerOptics"
	_attach(arena.fx_layer, branch)
	branch.top_level = true
	branch.visible = delay <= 0.
	var e := {"kind":kind, "root":branch, "world":pos, "hull":hull, "tracking":hull != null,
			"combat":_in_combat(),
			"title":title, "ink":ink, "trim":trim, "duration":duration, "age":-delay,
			"radius":arena.board.cell * .43, "height":arena.board.cell * .14, "links":[],
			"rings":[], "plates":[], "lens":null, "wave":null, "shafts":null, "rank":0,
			"dome":null, "sparks":null, "flare":null, "accent":trim,
			"harmonic":false, "detail":""}
	_events.append(e)
	_locate(e)
	set_process(not manual_clock)
	return e


func _locate(e: Dictionary) -> void:
	if e.tracking:
		var h: EveShipVisual = e.hull
		e.world = h.fx_center_world()
		e.radius = maxf(.025, h.fx_hull_span() * .54)
		e.height = maxf(e.radius * .18, h.fx_transverse_extent(Vector3.UP))
	e.root.global_position = e.world


static func _new_material(mode: Pass) -> OpticMaterial:
	var m := OpticMaterial.new()
	m.shader = OPTICS
	m.render_priority = 3 + mode
	m.set_shader_parameter(&"optic", mode)
	if mode == Pass.LIDAR:
		m.set_shader_parameter(&"lift", 0.)
	return m


static func _configure_material(m: OpticMaterial, e: Dictionary, receiver := false) -> void:
	var kind: int = e.kind
	var fresh := m.kind == -1
	if fresh or m.ink != e.ink:
		m.ink = e.ink
		m.set_shader_parameter(&"ink", m.ink)
	if fresh or m.trim != e.trim:
		m.trim = e.trim
		m.set_shader_parameter(&"trim", m.trim)
	if fresh or m.accent != e.accent:
		m.accent = e.accent
		m.set_shader_parameter(&"accent", m.accent)
	if m.kind != kind:
		if m.kind == Kind.UPGRADE or kind == Kind.UPGRADE:
			m.set_shader_parameter(&"welding", kind == Kind.UPGRADE)
		if m.kind == Kind.KEYWORD or kind == Kind.KEYWORD:
			m.set_shader_parameter(&"telemetry", kind == Kind.KEYWORD)
		if m.kind == Kind.CAST or kind == Kind.CAST:
			m.set_shader_parameter(&"casting", kind == Kind.CAST)
		m.kind = kind
	if fresh or m.harmonic != e.harmonic:
		m.harmonic = e.harmonic
		m.set_shader_parameter(&"harmonic", m.harmonic)
	if fresh or m.combat != e.combat:
		m.combat = e.combat
		m.set_shader_parameter(&"combat", m.combat)
	if m.receiver != receiver:
		m.receiver = receiver
		m.set_shader_parameter(&"receiver", receiver)
	if m.rank != e.rank:
		m.rank = e.rank
		m.set_shader_parameter(&"rank", m.rank)
	var empire: int = e.profile.empire_id if e.has("profile") else PROFILES.Empire.NEUTRAL
	if m.empire != empire:
		m.empire = empire
		m.set_shader_parameter(&"empire", empire)


func _mesh(e: Dictionary, mesh: Mesh, mode: Pass, receiver := false) -> MeshInstance3D:
	var mi := _take(mode) as MeshInstance3D
	if mi == null:
		mi = MeshInstance3D.new()
		mi.material_override = _new_material(mode)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if mi.mesh != mesh:
		mi.mesh = mesh
	_configure_material(mi.material_override as OpticMaterial, e, receiver)
	mi.show()
	_attach(e.root, mi)
	return mi


static func _identity_buffer(count: int) -> PackedFloat32Array:
	if not _identity_buffers.has(count):
		# MultiMesh 3D layout is three rows of four floats per transform.
		var buffer := PackedFloat32Array()
		buffer.resize(count * 12)
		buffer.fill(0.)
		for i in count:
			buffer[i * 12] = 1.
			buffer[i * 12 + 5] = 1.
			buffer[i * 12 + 10] = 1.
		_identity_buffers[count] = buffer
	return _identity_buffers[count]


func _batch(e: Dictionary, mesh: Mesh, mode: Pass, count: int) -> MultiMeshInstance3D:
	var key: int = Bucket.SPARK_BASE + count if mode == Pass.SPARK else mode
	var rays := _take(key) as MultiMeshInstance3D
	if rays == null:
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = mesh
		batch.instance_count = count
		batch.buffer = _identity_buffer(count)
		# Animated vertices can travel well outside the original unit mesh.
		batch.custom_aabb = AABB(Vector3.ONE * -4., Vector3.ONE * 8.)
		rays = MultiMeshInstance3D.new()
		rays.multimesh = batch
		rays.material_override = _new_material(mode)
		rays.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_configure_material(rays.material_override as OpticMaterial, e)
	rays.show()
	_attach(e.root, rays)
	return rays


func _dome(e: Dictionary) -> MeshInstance3D:
	if not _shell:
		_shell = SphereMesh.new()
		_shell.radius = 1.
		_shell.height = 2.
		_shell.radial_segments = 96
		_shell.rings = 48
	return _mesh(e, _shell, Pass.DOME)


# Ship visuals include an import-axis correction and live banking below the
# root. fx_basis_world() exposes that global basis in bow/up/starboard order.
static func _fit_dome(dome: MeshInstance3D, hull: EveShipVisual, fallback: float, growth := 1.) -> void:
	var frame := Basis.IDENTITY
	var radii := Vector3(.76, .54, 1.12) * fallback
	if hull:
		var axes := hull.fx_basis_world()
		frame = Basis(axes.z, axes.y, -axes.x)
		var half_length := maxf(.001, hull.fx_transverse_extent(frame.z))
		var half_width := maxf(.001, hull.fx_transverse_extent(frame.x))
		var height := maxf(.001, hull.fx_transverse_extent(frame.y))
		# A little lateral clearance leaves a visible field around narrow
		# spines. Tall aerials and fins never set the transverse radius.
		var rx := 1.19 * half_width + .26 * half_length
		radii = Vector3(rx, minf(1.18 * height, .82 * rx), 1.25 * half_length)
	dome.global_basis = frame * Basis.from_scale(radii * growth)
	dome.material_override.set_shader_parameter("shell_ratio", radii / radii[radii.max_axis_index()])


# Each scan shares the ship's topology and uses one private material.
# Copies live under the event root, including those on other moving ships.
func _plates(e: Dictionary, recipient: Dictionary = {}) -> void:
	var state := e if recipient.is_empty() else recipient
	if not state.tracking: return
	# Match BattleFx.copy_plates, but return the surface copies independently
	# of the single material shared by this hull's scan.
	var mat: OpticMaterial
	var hull: EveShipVisual = state.hull
	for surface: Dictionary in hull._fx_surfaces:
		var source: MeshInstance3D = surface.node
		if not is_instance_valid(source) or not source.mesh: continue
		if mat == null:
			mat = _new_material(Pass.PLATE) if _plate_materials.is_empty() else _plate_materials.pop_back() as OpticMaterial
			# BattleFx writes both directions before showing an armor roll.
			# Only a switch back to scan/weld needs the zero-impact defaults.
			var rolling: bool = e.kind == Kind.CAST or e.kind == Kind.EQUIP or (e.kind == Kind.KEYWORD and e.combat)
			if mat.rolling and not rolling:
				mat.set_shader_parameter(&"impact_dir", null)
				mat.set_shader_parameter(&"incoming_dir", null)
			mat.rolling = rolling
			_configure_material(mat, e)
		var echo := _take(Pass.PLATE) as MeshInstance3D
		if echo == null:
			echo = MeshInstance3D.new()
			echo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		echo.mesh = source.mesh
		echo.material_override = mat
		echo.hide()
		_attach(e.root, echo)
		state.plates.append({"source":source, "copy":echo})


func _canopy(e: Dictionary) -> MeshInstance3D:
	var shell := _take(Pass.CANOPY) as MeshInstance3D
	if shell == null:
		return arena.battle_fx.make_canopy(e.root, e.ink)
	shell.material_override.set_shader_parameter("ink", e.ink)
	_attach(e.root, shell)
	return shell


func _update_plates(e: Dictionary, age: float, energy: float, phase: float, sweep: float = 0.) -> void:
	if e.plates.is_empty(): return
	var m: ShaderMaterial = e.plates[0].copy.material_override
	m.set_shader_parameter("origin", e.target if e.has("target") else e.world)
	m.set_shader_parameter("radius", e.radius)
	m.set_shader_parameter("sweep", sweep)
	m.set_shader_parameter("age", age)
	m.set_shader_parameter("energy", energy)
	m.set_shader_parameter("phase", phase)
	arena.battle_fx.sync_plates(e.plates, energy)


# The displaced crest sits at 88% of the plane radius. Compensate so the
# requested hull/cell multiplier is the radius actually reached on screen.
func _wave(node: MeshInstance3D, age: float, life: float, radius: float, energy: float) -> void:
	var u := clampf(age / life, 0., 1.)
	var remaining := 1. - u
	node.scale = Vector3.ONE * (radius / .88) * (1. - .77 * remaining * remaining * remaining)
	_light(node, age, energy * (1. - smoothstep(.48, 1., u)) if age >= 0. else 0., u)


func _burst(node: MultiMeshInstance3D, age: float, life: float, radius: float, energy: float = 1.) -> void:
	var u := clampf(age / life, 0., 1.)
	node.scale = Vector3.ONE * radius
	_light(node, age, energy * (1. - smoothstep(.68, 1., u)) if age >= 0. else 0., u)


func _lens() -> ColorRect:
	var rect := _take(Bucket.LENS) as ColorRect
	if rect == null:
		_prepare_shaders()
		var m := ShaderMaterial.new()
		m.shader = _lens_shader
		rect = ColorRect.new()
		rect.material = m
		rect.mouse_filter = MOUSE_FILTER_IGNORE
		rect.show_behind_parent = true
	rect.hide()
	_attach(self, rect)
	return rect


func play_t2_upgrade(world_pos: Vector3, t2_name: String, is_refit := false, ship_visual: EveShipVisual = null) -> void:
	_upgrade(world_pos, t2_name, is_refit, ship_visual, 0.)


func _upgrade(world_pos: Vector3, t2_name: String, is_refit: bool, ship_visual: EveShipVisual, delay: float) -> void:
	var title: String = "舾装突破 +40 Lv" if is_refit else "T2 TECH UPGRADE"
	if not t2_name.strip_edges().is_empty():
		title += " · " + t2_name.strip_edges()
	var ink: Color = Color(.96, .74, .34) if is_refit else Color(.34, .82, 1.)
	var e: Dictionary = _event(Kind.UPGRADE, world_pos, title, ink, Color(.64, .93, 1.), 1.42, ship_visual, delay)
	if e.is_empty(): return
	e.accent = Color(1., .24, .13) if is_refit else Color(1., .65, .22)
	for spin: float in [1., -1.25]:
		var rail := _mesh(e, _disc, Pass.CLAMP)
		rail.material_override.set_shader_parameter("spin", spin)
		e.rings.append(rail)
	e.shafts = _batch(e, _quad, Pass.GANTRY, 4)
	_plates(e)
	e.dome = _dome(e)
	e.wave = _mesh(e, _disc, Pass.WAVE)
	e.sparks = _batch(e, _quad, Pass.SPARK, 64)
	_update_event(e)


func _update_drydock(e: Dictionary, t: float, env: float) -> void:
	var r: float = e.radius
	var height: float = e.height
	var rise: float = clampf(t / 1.12, 0., 1.)
	var sweep: float = lerpf(-1.12, 1.12, rise) * height / r
	var release: float = smoothstep(1.07, 1.36, t)
	var closed: float = smoothstep(0., .23, t) * (1. - release)
	var power: float = env * smoothstep(0., .085, t)
	var ignition: float = t - .76
	var flash: float = smoothstep(-.09, 0., ignition) * (1. - smoothstep(0., .18, ignition))

	# Both tracks rise with the weld. The outer rail briefly brakes at ignition.
	var turn: float = -.54 + 1.16 * t + .26 * closed - .12 * smoothstep(.65, .87, t) + .54 * release
	var rail: float = lerpf(1.30, 1.06, closed)
	var outer: MeshInstance3D = e.rings[0]
	var inner: MeshInstance3D = e.rings[1]
	outer.position.y = sweep * r
	inner.position.y = outer.position.y - r * (.065 + .08 * (1. - closed))
	outer.rotation.y = turn
	inner.rotation.y = .34 - 1.25 * turn
	# The rail lies at UV radius .86 in clamp_light().
	outer.scale = Vector3.ONE * (r * rail / .86)
	inner.scale = Vector3.ONE * (r * (rail - .12) / .86)
	_light(outer, t, power * (.79 + .16 * flash), rise)
	_light(inner, t, power * .56, rise)

	# Pivot the lasers around the four moving rail joints. Offsetting the
	# midpoint by -lean * sweep keeps each carriage on the exact weld plane.
	var gantry: MultiMeshInstance3D = e.shafts
	var half_span: float = 1.12 * height / r + .09 + .24 * closed
	var right: Vector3 = arena.camera.global_basis.x
	gantry.scale = Vector3.ONE * r
	for i in 4:
		var radial: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, turn + i * TAU * .25)
		var lean: Vector3 = radial * (.27 * (1. - closed) - .055)
		lean += radial.cross(Vector3.UP) * (.13 * cos(t * 5. + i * PI))
		var axis: Vector3 = Vector3.UP + lean
		var side: Vector3 = right if absf(right.dot(axis)) < .96 else arena.camera.global_basis.y
		var frame := Basis(side * .18, axis * (2. * half_span), side.cross(axis))
		gantry.multimesh.set_instance_transform(i, Transform3D(frame, radial * rail - lean * sweep))
	_light(gantry, t, power * (.82 + .18 * flash), .5 + .5 * sweep / half_span)
	_update_plates(e, t, power * (.91 + .09 * flash), rise, sweep)
	_fit_dome(e.dome, e.hull, r)
	_light(e.dome, t, power * (.56 + .38 * flash), rise)
	e.wave.position.y = -height - .03 * r
	_wave(e.wave, ignition, .58, 1.85 * r, .90)
	e.sparks.position.y = .40 * height # Height of the weld at ignition.
	_burst(e.sparks, ignition, .66, r)


func play_keyword(world_pos: Vector3, tag: String, detail: String, target_positions := [], is_resonance := false) -> void:
	_keyword(world_pos, tag, detail, target_positions, is_resonance, 0.)


## Use play_keyword field names, or pass the keyword engine's indexed
## events with the matching ordered fleet (ships, visuals or world points).
func play_batch(events: Array, fleet: Array = []) -> void:
	if not is_instance_valid(arena): return
	var first := _events.size()
	var delay := 0.
	for event: Dictionary in events:
		var kind: String = event.get("kind", "keyword")
		if kind not in ["keyword", "resonance", "t2_upgrade", "equip_proc"]: continue
		var pos: Vector3 = event.get("world_pos", event.get("pos", Vector3.INF))
		if not pos.is_finite():
			pos = _fleet_point(fleet, event.get("unit_index", -1))
		if not pos.is_finite(): continue
		var tag := str(event.get("tag", ""))
		if kind == "equip_proc":
			_discharge(pos, null, 0, str(event.get("equip_name", tag)), true, delay)
		elif kind == "t2_upgrade":
			var variant_name := str(event.get("t2_name", event.get("title", ""))).trim_prefix("T2 科技升级 · ")
			_upgrade(pos, "" if tag == "REFIT" else variant_name, tag == "REFIT", null, delay)
		else:
			var targets: Array = event.get("target_positions", event.get("targets", []))
			if targets.is_empty() and event.has("target_indices"):
				targets = []
				for index in event.target_indices:
					var target := _fleet_point(fleet, index)
					if target.is_finite(): targets.append(target)
			var resonance: bool = event.get("is_resonance", event.get("resonance", kind == "resonance"))
			var detail := str(event.get("detail", ""))
			if detail.is_empty():
				if event.get("delta_level", 0): detail = "%+d Lv" % event.delta_level
				elif event.has("shield"): detail = "护盾"
			# One combat latch per batch. Staggering would relight the guides mid-volley.
			_keyword(pos, tag, detail, targets, resonance, 0. if _in_combat() else delay)
		delay += INTERVAL
	# Count accepted routes across the entire launch, including delayed sources.
	var routes := 0
	for i in range(first, _events.size()):
		routes += _events[i].links.size()
	if routes > RECEIPT_LIMIT:
		for i in range(first, _events.size()):
			_events[i].receipt = ""


func _fleet_point(fleet: Array, index: int) -> Vector3:
	if index < 0 or index >= fleet.size(): return Vector3.INF
	var item: Variant = fleet[index]
	if item is Vector3: return item
	if item is EveShip: item = arena.get_ship_visual(item.id)
	if item is EveShipVisual and _alive(item): return item.fx_center_world()
	return Vector3.INF


func _keyword(pos: Vector3, tag: String, detail: String, targets: Array, resonance: bool, delay: float) -> void:
	resonance = resonance or tag.contains("共振") or tag.contains("谐波")
	tag = tag.trim_prefix("【").trim_suffix("】")
	if resonance and not tag.begins_with("共振"):
		tag = "共振·" + tag
	tag = "【" + tag + "】"
	var ink := Color(.50, .80, 1.) if resonance else Color(.24, .72, .98)
	var trim := Color(.70, .94, 1.) if resonance else Color(.56, .88, 1.)
	var e := _event(Kind.KEYWORD, pos, tag, ink, trim, AZIMUTH, null, delay)
	if e.is_empty(): return
	e.harmonic = resonance
	e.accent = Color(.34, .76, 1.) if resonance else ink
	e.detail = detail
	_plates(e)
	e.wave = _mesh(e, _disc, Pass.CLAMP)
	for target in targets:
		if not target is Vector3 or not target.is_finite() or pos.distance_squared_to(target) < .0001:
			continue
		var end := _nearest(target)
		if end != null and end == e.hull: continue
		# One fleet latch within a 60 Hz frame, independent of range.
		var start := 0. if e.combat else minf(.003 * e.links.size(), .015)
		var datum := _mesh(e, _quad, Pass.LIDAR)
		var caliper := _mesh(e, _disc, Pass.CLAMP, true)
		var link := {"target":target, "hull":end, "tracking":end != null,
				"start":start, "hit":start + LATCH, "radius":arena.board.cell * .43,
				"mesh":datum, "clamp":caliper, "plates":[]}
		_plates(e, link)
		_hide_link(link)
		e.links.append(link)
	e.receipt = _receipt(detail) if e.links.size() <= RECEIPT_LIMIT else ""
	if e.combat and not detail.is_empty() and not detail.begins_with("-"):
		# The meter also observes real level changes. Send just one fallback
		# for scripted buffs and gains already applied before HUD binding.
		var recipient: EveShipVisual = e.hull
		if not e.links.is_empty() and not targets.has(pos):
			recipient = e.links[0].hull
		if recipient and recipient.ship:
			arena.unit_hud.notify_combat_gain(recipient.ship.id, _receipt(detail))
	_update_event(e)


func play_tactical_injection(from_screen: Vector2, to_world: Vector3, card_name: String, _category := "core") -> void:
	var e := _event(Kind.INJECTION, to_world, card_name, ICE, SILVER, .97)
	if e.is_empty(): return
	e.emitter = from_screen
	var trace := _take(Bucket.TRACE) as Line2D
	if trace == null:
		trace = Line2D.new()
		trace.antialiased = true
		trace.show_behind_parent = true
		trace.add_point(Vector2.ZERO)
		trace.add_point(Vector2.ZERO)
	trace.hide()
	_attach(self, trace)
	e.beam = trace
	e.rings.append(_mesh(e, _disc, Pass.CLAMP))
	_update_event(e)
	if _category == "equip":
		_discharge(to_world, e.hull, 0, card_name, true, INJECT_HIT)


func play_evolved_cast(world_pos: Vector3, skill_name: String, milestone: int, ship_visual: EveShipVisual = null) -> void:
	_discharge(world_pos, ship_visual, milestone, skill_name, false)


## Match equipment events to the same world-space and presentation clock as
## casts. A proc does not claim the HUD's skill lock or floating text lane.
func emit_equip_proc(world_pos: Vector3, equip_name: String, ship_visual: EveShipVisual = null) -> void:
	_discharge(world_pos, ship_visual, 0, equip_name, true)


func _discharge(pos: Vector3, hull: EveShipVisual, level: int, label: String, equipment: bool, delay: float = 0.) -> void:
	if not _alive(arena) or not pos.is_finite(): return
	if not _alive(hull):
		hull = _nearest(pos)
	var key := String(hull.ship.ship_key) if hull and hull.ship else ""
	var profile: Dictionary = PROFILES.equip_proc(key) if equipment else PROFILES.cast(key, level, label)
	if profile.is_empty(): return
	var title := ""
	if not profile.skill_name.is_empty():
		title = "Lv.%d · %s" % [profile.rank, profile.skill_name]
	var e := _event(Kind.EQUIP if equipment else Kind.CAST, pos, title,
			profile.ink, profile.trim, profile.duration, hull, delay)
	if e.is_empty(): return
	e.rank = profile.rank
	e.extent = profile.wave_scale
	e.profile = profile
	e.detail = label if equipment else ""
	e.ember = _mesh(e, _quad, Pass.EMBER)
	e.fired = false
	if not equipment:
		e.extent *= CAST_RADIUS
		e.clamp = _mesh(e, _disc, Pass.CLAMP)
	_plates(e)
	e.wave = _mesh(e, _disc, Pass.WAVE)
	e.sparks = _batch(e, _quad, Pass.SPARK, profile.sparks)
	if e.combat:
		# Preserve the profile's multimesh capacity, draw only discrete chips.
		e.sparks.multimesh.visible_instance_count = 10 if e.rank == 100 else (8 if e.rank == 40 else 6)
		if hull:
			e.port = hull.hull_root.to_local(arena.battle_fx.cast_surface(hull, arena.camera, e.world))
			if not equipment and e.rank >= 40:
				e.canopy = _canopy(e)
	if profile.shell:
		e.dome = _dome(e)
	var orbit_mesh: Mesh = _disc
	if profile.rank == 40 and profile.empire_id == PROFILES.Empire.MINMATAR:
		orbit_mesh = _mach_cone()
	for i: int in profile.discs:
		var disc := _mesh(e, orbit_mesh, Pass.DISC)
		disc.material_override.set_shader_parameter("spin", 1. if i % 2 == 0 else -1.)
		e.rings.append(disc)
	e.lances = []
	e.collars = []
	for i: int in profile.lances:
		var beam := _mesh(e, _quad, Pass.LANCE)
		if profile.empire_id == PROFILES.Empire.AMARR and i > 0:
			beam.material_override.set_shader_parameter("spin", -1.)
		e.lances.append(beam)
	if profile.collars > 0:
		e.contacts = _dorsal_contacts(hull, false, e.combat)
		for i: int in profile.collars:
			var collar := _mesh(e, _disc, Pass.DISC)
			collar.material_override.set_shader_parameter("spin", 0.)
			e.collars.append(collar)
	if not e.lances.is_empty():
		e.shafts = e.lances[0]
	elif profile.moffat:
		e.shafts = _mesh(e, _quad, Pass.PILLAR)
	if e.shafts and hull and e.collars.is_empty():
		e.contacts = PackedVector3Array([e.port]) if e.has("port") else _dorsal_contacts(hull, true)
	if profile.flare or profile.star_blade:
		e.flare = _mesh(e, _quad, Pass.FLARE)
	if profile.lens:
		e.lens = _lens()
	if not equipment and e.tracking and e.hull.ship and is_instance_valid(arena.unit_hud):
		arena.unit_hud.notify_evolved_cast(e.hull.ship.id, e.rank, profile.skill_name)
	_update_event(e)
	if not equipment:
		_refresh_cast_arcs()


# Resolve all ignitions together, including multiple arrivals on one frame.
# Each arc pays for its neighbors' remaining energy, so N fresh casts share
# one exposure and a fading neighbor releases its share continuously.
func _refresh_cast_arcs() -> void:
	var active: Array[Dictionary] = []
	for e in _events:
		if e.kind != Kind.CAST or e.age < 0. or e.age >= LATCH or not _alive(e.root) or not e.root.visible:
			continue
		e.flash = _prelock(e.age)
		active.append(e)
	for e in active:
		var exposure := 1.
		for other in active:
			if other.root != e.root and e.world.distance_squared_to(other.world) <= ARC_NEIGHBOR * ARC_NEIGHBOR:
				exposure += other.flash
		var energy: float = e.flash / exposure
		_light(e.clamp, e.age, .52 * energy)
		_update_cast_orbits(e, e.age, e.age / e.duration, e.radius * e.profile.hull_scale, energy)


func _cast_front(e: Dictionary, t: float, reach: float, age: float) -> void:
	var forward := Vector3.FORWARD
	if e.tracking:
		var bow: Vector3 = e.hull.fx_basis_world().x.slide(Vector3.UP)
		if bow.length_squared() > .001:
			forward = bow.normalized()
	var frame := Basis(forward, Vector3.UP, forward.cross(Vector3.UP))
	var keel: float = -.44 * e.height
	if t < LATCH:
		# Long gun decks need the full forward reach but much less clearance
		# abeam. Measure in the horizontal plane so roll follows the hull.
		var half_beam: float = e.hull.fx_transverse_extent(frame.z) if e.tracking else e.radius
		var breadth := clampf(half_beam + .20 * e.radius, .40 * reach, reach)
		var expansion := lerpf(.83, 1., smoothstep(0., LATCH, t)) / RETICLE_UV
		e.clamp.position.y = keel
		e.clamp.basis = frame * Basis.from_scale(Vector3(reach, reach, breadth) * expansion)
		e.clamp.material_override.set_shader_parameter("scan_axis", forward)
		for ring in e.rings:
			ring.material_override.set_shader_parameter("scan_axis", forward)
			ring.material_override.set_shader_parameter("origin", e.world)
	else:
		_light(e.clamp, t, 0.)
		for ring in e.rings:
			_light(ring, t, 0.)
	var core := smoothstep(-.065, .015, age) * (1. - smoothstep(.038, .15, age))
	e.wave.position.y = keel
	e.wave.basis = frame * Basis.from_scale(Vector3.ONE * reach)
	_light(e.wave, t, .47 * core, smoothstep(.15, .38, t))
	_discharge_contact(e, age, forward, minf(reach * .52, e.radius * .59))


# The flare, reflection and light share one banked surface point, including
# during the wind-up. Once released, the debris coasts in world space.
func _discharge_contact(e: Dictionary, age: float, bow: Vector3, radius: float) -> void:
	var contact: Vector3 = e.hull.hull_root.to_global(e.port) if e.has("port") else Vector3.INF
	if e.flare and contact.is_finite():
		e.flare.global_position = contact
	if age < 0. or age >= .40:
		e.ember.hide()
		e.sparks.hide()
		if e.has("canopy"): e.canopy.hide()
		arena.battle_fx.sync_plates(e.plates, 0.)
		return
	if not e.fired:
		e.fired = true
		if e.tracking and is_instance_valid(arena.battle_fx):
			var mount: Dictionary = arena.battle_fx.flash_cast(e.hull, e.ink, age, Vector3.INF, contact)
			if not mount.is_empty():
				var root: Node3D = e.hull.hull_root
				e.port = root.to_local(mount.origin)
				e.normal = root.global_basis.inverse() * mount.normal
	var offset: Vector3 = bow * e.radius * .56
	var axis := bow
	if e.has("normal"):
		var root: Node3D = e.hull.hull_root
		offset = root.to_global(e.port) - e.world
		axis = (root.global_basis * e.normal).normalized()
	if e.tracking:
		var intensity := .88 if e.rank == 100 else (.74 if e.rank == 40 else .56)
		var forward := (bow + axis * .45).normalized() if e.combat else Vector3.ZERO
		arena.battle_fx.roll_plates(e.plates, e.hull, e.world + offset, axis, age,
				intensity if e.kind == Kind.CAST else .44, forward)
		if e.has("canopy"):
			arena.battle_fx.sync_canopy(e.canopy, e.hull, forward, age)
	if not e.sparks.top_level:
		e.sparks.position = offset
		var direction := axis
		if e.combat and age >= .035:
			e.sparks.top_level = true
			e.sparks.global_position = e.world + offset
			direction = arena.battle_fx.spall_axis(axis, bow, e.sparks.global_position)
			var across := direction.cross(arena.camera.global_basis.z)
			if across.length_squared() < .001:
				across = arena.camera.global_basis.x
			e.sparks.material_override.set_shader_parameter("scan_axis", across.normalized())
		e.sparks.material_override.set_shader_parameter("impact_dir", direction)
	if e.kind == Kind.EQUIP:
		e.wave.material_override.set_shader_parameter("impact_dir", axis)
	if e.combat:
		_light(e.sparks, age, .96)
		e.sparks.scale = Vector3.ONE * radius
	else:
		_burst(e.sparks, age - .050, .130, radius, .64)
	var drift := smoothstep(.15, .34, age)
	e.ember.position = offset + axis * radius * drift * .42
	e.ember.basis = arena.camera.global_basis.orthonormalized() * Basis.from_scale(Vector3.ONE * radius * (1.65 + drift))
	var pin := 1. - smoothstep(.023, .060, age)
	var mist := smoothstep(.150, .19, age) * (1. - smoothstep(.205, .340, age))
	if e.combat:
		pin = (.36 + .64 * smoothstep(0., .040, age)) * (1. - smoothstep(.047, .086, age))
		mist *= .32
	_light(e.ember, age, pin + .36 * mist, drift)


func _update_discharge(e: Dictionary, t: float, center: Vector2, px: float) -> void:
	var u: float = t / e.duration
	var r: float = e.radius
	var apex: bool = e.rank == 100
	var reach: float = r * e.extent
	var ignition := .10 if e.rank >= 40 else 0.
	var age := t - ignition
	var life: float = e.duration - ignition
	var since := t - (COMBAT_DISCHARGE_TIME if e.combat else DISCHARGE_TIME)
	var core := smoothstep(-.075, .0, since) * (1. - smoothstep(.026, .112, since))
	if e.kind == Kind.CAST:
		_cast_front(e, t, reach, since)
	else:
		e.wave.position.y = -float(e.height) * .93
		_wave(e.wave, age, .18, reach, .55)
		var bow: Vector3 = e.hull.fx_basis_world().x if e.tracking else Vector3.FORWARD
		_discharge_contact(e, age, bow, reach * .50)
	if e.dome:
		_fit_dome(e.dome, e.hull, r, lerpf(.78, 1., smoothstep(0., .155, t)))
		_light(e.dome, t, (.10 + .20 * core) * (1. - smoothstep(.26, .37, t)), u)
	if e.rank < 40: return

	var flare_radius: float = r * e.profile.hull_scale
	var camera_basis := arena.camera.global_basis.orthonormalized()
	var side := Vector3(camera_basis.x.x, 0., camera_basis.x.z)
	side = side.normalized() if side.length_squared() > .0001 else Vector3.RIGHT
	var axial := Basis(side, Vector3.UP, side.cross(Vector3.UP))
	var shaft_power := smoothstep(.065, .225, t) * (1. - smoothstep(.035, .15, since))
	if apex:
		if e.combat:
			shaft_power *= .65 * (1. - smoothstep(.043, .101, since))
		var height := r * 3.2 * SHAFT_HEIGHT * (.26 + .74 * smoothstep(0., .24, t))
		var width := flare_radius * 2.8 * (1. - .55 * smoothstep(.35, .92, u))
		e.shafts.basis = axial * Basis.from_scale(Vector3(width, height, 1.))
		e.shafts.position = _shaft_base(e) + Vector3.UP * height * .424
		_light(e.shafts, t, .76 * shaft_power, u)
	elif not e.lances.is_empty():
		_update_lances(e, t, u, flare_radius, axial, shaft_power)

	var span: float = flare_radius * e.profile.flare_span
	e.flare.basis = camera_basis * Basis.from_scale(Vector3(span, span * e.profile.flare_aspect, 1.))
	if not e.combat or not e.has("port"):
		e.flare.global_position = e.sparks.global_position
	if e.combat:
		# The pin is already dark at 93 ms. Leave the expanding crescent
		# visible for a few more frames as the armor picks up the light.
		core = smoothstep(-.045, .037, since) * (1. - smoothstep(.047, .133, since))
		var normal: Vector3 = e.hull.hull_root.global_basis * e.normal if e.has("normal") else Vector3.UP
		e.flare.material_override.set_shader_parameter("impact_dir", normal.normalized())
	_light(e.flare, since, core * .68, u)
	if e.lens:
		var wave_phase := clampf(age / life, 0., 1.)
		var power := smoothstep(.0, .11, wave_phase) * (1. - smoothstep(.55, 1., wave_phase))
		var lens: ColorRect = e.lens
		lens.visible = power > .002 and px > 1.
		if lens.visible:
			var radius_px: float = px * e.extent * 1.35
			lens.size = Vector2.ONE * (radius_px * 2.)
			lens.position = center - lens.size * .5
			lens.material.set_shader_parameter("front", .14 + .68 * (1. - (1. - wave_phase) * (1. - wave_phase)))
			lens.material.set_shader_parameter("strength", minf(radius_px * .028, 6.) * power)


# A shared, open frustum keeps the disc shader's planar radial UVs. The
# narrower throat is physically above the lip, even when seen edge on.
static var _cone_mesh: ArrayMesh


static func _mach_cone() -> ArrayMesh:
	if _cone_mesh:
		return _cone_mesh
	const SEGMENTS := 72
	var points := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in SEGMENTS:
		var axis := Vector2.from_angle(TAU * i / SEGMENTS)
		for radius: float in [.32, 1.]:
			var p := axis * radius
			points.append(Vector3(p.x, (.54 - radius) * 1.12, p.y))
			uv.append((p + Vector2.ONE) * .5)
		var a := i * 2
		var b := (i + 1) % SEGMENTS * 2
		indices.append_array(PackedInt32Array([a, b, b + 1, a, b + 1, a + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	_cone_mesh = ArrayMesh.new()
	_cone_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _cone_mesh


func _update_cast_orbits(e: Dictionary, t: float, u: float, radius: float, env: float) -> void:
	var apex: bool = e.profile.moffat
	var empire: int = PROFILES.Empire.NEUTRAL if apex else e.profile.empire_id
	var sweep := -.43 + .92 * u
	var expansion := CAST_RADIUS * (.82 + .18 * smoothstep(0., LATCH, t))
	for i: int in e.rings.size():
		var ring: MeshInstance3D = e.rings[i]
		var tilt := deg_to_rad(e.profile.tilts[i])
		var size := radius * (1.91 if apex else 1.44) * (1. if i == 0 else .86)
		var offset := -.14
		var yaw := sweep
		match empire:
			PROFILES.Empire.AMARR:
				# Two co-planar prism bands with a clear gap between rims.
				yaw = .24 * u
				offset = -.065
				size *= 1. if i == 0 else .79
			PROFILES.Empire.GALLENTE:
				# All three planes precess about the same centre.
				yaw = -.83 + 2.16 * u
				size = radius * (1.52 - .09 * i)
			PROFILES.Empire.MINMATAR:
				# Stagger the two shock fronts along independently canted axes.
				yaw = -.37 + .53 * u if i == 0 else .54 - .28 * u
				offset = -.12 if i == 0 else -.26
				size *= 1.01 if i == 0 else .91
		var frame := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, tilt)
		ring.basis = frame * Basis.from_scale(Vector3.ONE * size * expansion)
		ring.position = Vector3.UP * (offset * e.radius)
		_light(ring, t, env * .38 / e.rings.size(), u)


# Sample the central discharge or paired rails once, then track in hull-local
# coordinates while the vessel banks. Separate rails along the wider screen axis.
func _dorsal_contacts(hull: EveShipVisual, single := false, combat := false) -> PackedVector3Array:
	var frame := hull.fx_basis_world()
	var side := arena.camera.global_basis.x
	var bow := frame.x * hull.fx_transverse_extent(frame.x)
	var wing := frame.z * hull.fx_transverse_extent(frame.z)
	var axis := bow if absf(side.dot(bow)) > absf(side.dot(wing)) else wing
	var span := hull.fx_hull_span()
	var center := hull.fx_center_world()
	var points := PackedVector3Array()
	for sign_x: float in ([0.] if single else [-1., 1.]):
		var offset := axis * (.38 * sign_x)
		var aim := center + offset
		if combat:
			points.append(hull.hull_root.to_local(arena.battle_fx.cast_surface(hull, arena.camera, aim)))
			continue
		var hit := hull._fx_ray_surface(aim + Vector3.UP * span, aim)
		if hit.is_empty():
			# Open spines (Condor, Caracal) can miss both rays. Pick the
			# nearest triangle under each rail on its own side of the ship.
			var best := INF
			for surface: Dictionary in hull._fx_surfaces:
				var mesh: MeshInstance3D = surface.node
				if not _alive(mesh) or not mesh.visible: continue
				for sample: Vector3 in surface.data.samples:
					var point := mesh.to_global(sample)
					var delta := point - center
					if not single and side.dot(delta) * side.dot(offset) <= 0.: continue
					var dist := (delta - offset).slide(Vector3.UP).length_squared()
					if dist < best:
						best = dist
						aim = point
			hit = hull._fx_ray_surface(aim + Vector3.UP * span, aim)
		var contact: Vector3 = hit.get("point", aim)
		points.append(hull.hull_root.to_local(contact))
	return points


func _shaft_base(e: Dictionary, index := 0) -> Vector3:
	if not e.has("contacts"): return Vector3.ZERO
	return e.hull.hull_root.to_global(e.contacts[index]) - e.world


func _update_lances(e: Dictionary, t: float, u: float, radius: float, axial: Basis, power: float) -> void:
	for i: int in e.lances.size():
		var beam: MeshInstance3D = e.lances[i]
		var height := radius * 2.1
		var width := radius * .48
		var base := _shaft_base(e, i if not e.collars.is_empty() else 0)
		var strength := power * .61
		if not e.collars.is_empty():
			var collar: MeshInstance3D = e.collars[i]
			width = radius * .31
			collar.position = base + Vector3.UP * radius * .012
			collar.scale = Vector3.ONE * radius * (.10 + .15 * smoothstep(.08, .21, t))
			_light(collar, t, power * .62, u)
		elif e.profile.empire_id == PROFILES.Empire.AMARR:
			if not e.combat:
				base = Vector3.UP * base.y
			width = radius * .61
			if i > 0:
				# Keep the prism triad close to the same deck contact.
				var angle := .14 + .11 * u + (i - 1) * TAU / 3.
				base += axial.x.rotated(Vector3.UP, angle) * (.22 * radius)
				height = radius * (.68 + .42 * smoothstep(.06, .27, t))
				width = radius * .235
				strength *= .54
		height *= SHAFT_HEIGHT
		beam.basis = axial * Basis.from_scale(Vector3(width, height, 1.))
		beam.position = base + Vector3.UP * (.5 * height)
		_light(beam, t, strength, u)


# The vertical cast lances can also cross a neighboring ship's meter.
func append_combat_vectors(points: PackedVector3Array) -> void:
	for e in _events:
		if e.kind != Kind.CAST or not e.root.is_visible_in_tree() or not e.shafts: continue
		var beams: Array = e.lances if not e.lances.is_empty() else [e.shafts]
		for beam: MeshInstance3D in beams:
			if not beam.visible: continue
			points.append(beam.global_position - beam.global_basis.y * .5)
			points.append(beam.global_position + beam.global_basis.y * .5)


func _release_plates(state: Dictionary) -> void:
	var mat: OpticMaterial
	for plate: Dictionary in state.plates:
		if not is_instance_valid(plate.copy): continue
		var echo: MeshInstance3D = plate.copy
		mat = echo.material_override as OpticMaterial
		echo.hide()
		echo.transform = Transform3D.IDENTITY
		echo.material_override = null
		echo.mesh = null
		_store(Pass.PLATE, echo)
	if mat != null and _plate_materials.size() < POOL_LIMIT:
		_plate_materials.append(mat)


func _release_branch(e: Dictionary) -> void:
	var branch: Node3D = e.root
	branch.hide()
	branch.top_level = false
	branch.transform = Transform3D.IDENTITY
	_release_plates(e)
	for link: Dictionary in e.links:
		_release_plates(link)
	while branch.get_child_count() > 0:
		var node := branch.get_child(-1) as GeometryInstance3D
		node.hide()
		var mat := node.material_override as ShaderMaterial
		var mode: int = mat.get_shader_parameter(&"optic")
		# Only reset optional overrides. _light and sync_canopy supply fresh
		# animation values before drawing, even after an interrupted cue.
		match mode:
			Pass.CLAMP:
				if e.kind == Kind.UPGRADE:
					mat.set_shader_parameter(&"spin", null)
			Pass.WAVE:
				if e.kind == Kind.EQUIP and e.fired:
					mat.set_shader_parameter(&"impact_dir", null)
			Pass.SPARK:
				if node.top_level:
					mat.set_shader_parameter(&"scan_axis", null)
				if e.get("fired", false):
					mat.set_shader_parameter(&"impact_dir", null)
			Pass.LANCE:
				if e.profile.empire_id == PROFILES.Empire.AMARR and node != e.lances[0]:
					mat.set_shader_parameter(&"spin", null)
			Pass.FLARE:
				if e.combat:
					mat.set_shader_parameter(&"impact_dir", null)
		node.top_level = false
		node.transform = Transform3D.IDENTITY
		node.custom_aabb = AABB()
		var key := mode
		if node is MultiMeshInstance3D:
			var batch: MultiMesh = node.multimesh
			batch.visible_instance_count = -1
			batch.buffer = _identity_buffer(batch.instance_count)
			if mode == Pass.SPARK:
				key = Bucket.SPARK_BASE + batch.instance_count
		_store(key, node)
	_store(Bucket.BRANCH, branch)


func _dispose(e: Dictionary) -> void:
	if is_instance_valid(e.root) and not e.root.is_queued_for_deletion():
		_release_branch(e)
	if is_instance_valid(e.lens):
		var rect: ColorRect = e.lens
		rect.hide()
		rect.position = Vector2.ZERO
		rect.size = Vector2.ZERO
		rect.rotation = 0.
		rect.scale = Vector2.ONE
		rect.color = Color.WHITE
		rect.modulate = Color.WHITE
		rect.self_modulate = Color.WHITE
		# Both lens uniforms are written together on every visible frame.
		_store(Bucket.LENS, rect)
	if is_instance_valid(e.get("beam")):
		var trace: Line2D = e.beam
		trace.hide()
		trace.transform = Transform2D.IDENTITY
		trace.modulate = Color.WHITE
		trace.self_modulate = Color.WHITE
		trace.default_color = Color.WHITE
		trace.width = 1.
		trace.set_point_position(0, Vector2.ZERO)
		trace.set_point_position(1, Vector2.ZERO)
		_store(Bucket.TRACE, trace)


func clear() -> void:
	for e in _events:
		_dispose(e)
	_events.clear()
	_slots.clear()
	set_process(false)
	queue_redraw()


func _exit_tree() -> void:
	_unbind_combat()
	_discard_effects()


func _discard_effects() -> void:
	# Do not reparent children while the scene is exiting. Live branches may
	# be on a separate arena, so retire them even if only this bus is removed.
	for e in _events:
		for node: Variant in [e.root, e.lens, e.get("beam")]:
			if is_instance_valid(node) and not node.is_queued_for_deletion():
				node.hide()
				node.queue_free()
	_events.clear()
	_slots.clear()
	set_process(false)
	# Either parent can exit first. Let each holder free its entire subtree.
	if is_instance_valid(_idle_2d):
		_idle_2d.queue_free()
	if is_instance_valid(_idle_3d):
		_idle_3d.queue_free()
	_idle_2d = null
	_idle_3d = null
	_idle.clear()
	_plate_materials.clear()
	queue_redraw()


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	if _events.is_empty(): return
	if not is_instance_valid(arena) or not arena.is_inside_tree() or arena.is_queued_for_deletion():
		clear()
		return
	for i in range(_events.size() - 1, -1, -1):
		var e := _events[i]
		e.age += delta
		if e.age >= e.duration or not is_instance_valid(e.root) or (e.tracking and not _alive(e.hull)):
			_dispose(e)
			_events.remove_at(i)
		else:
			_update_event(e)
	_refresh_cast_arcs()
	set_process(not manual_clock and not _events.is_empty())
	queue_redraw()


static func _alive(hull: Variant) -> bool:
	# Once freed, a Node can no longer be passed to a typed Node argument.
	return is_instance_valid(hull) and hull.is_inside_tree() and not hull.is_queued_for_deletion()


static func _light(node: GeometryInstance3D, age: float, energy: float, phase := 0.) -> void:
	var m := node.material_override as ShaderMaterial
	if energy <= .002:
		if node.visible:
			m.set_shader_parameter("energy", 0.)
			node.hide()
		return
	node.show()
	m.set_shader_parameter("age", age)
	m.set_shader_parameter("energy", energy)
	m.set_shader_parameter("phase", phase)


func _project(p: Vector3) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * arena.camera.unproject_position(p)


func _screen() -> Rect2:
	# A Control below the unit HUD has a Node2D parent and no layout rect.
	return get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()


func _update_event(e: Dictionary) -> void:
	var t: float = e.age
	if t < 0.: return
	_locate(e)
	var cam := arena.camera
	var shown := is_visible_in_tree() and not cam.is_position_behind(e.world)
	e.root.visible = shown
	if e.lens: e.lens.visible = false
	if e.has("beam"): e.beam.visible = false
	if not shown: return
	var c: Vector3 = e.world
	var r: float = e.radius
	var p := _project(c)
	var env := 1. - smoothstep(e.duration * .62, e.duration, t)
	match e.kind:
		Kind.UPGRADE:
			_update_drydock(e, t, env)
		Kind.KEYWORD:
			_update_links(e)
		Kind.INJECTION:
			var dt := t - INJECT_HIT
			var canvas := get_global_transform_with_canvas()
			var start: Vector2 = canvas.affine_inverse() * e.emitter
			var trace: Line2D = e.beam
			trace.visible = dt < .32
			trace.width = 1.0 / canvas.get_scale().x
			trace.set_point_position(0, start)
			trace.set_point_position(1, start.lerp(p, minf(t / INJECT_HIT, 1.)))
			trace.default_color = Color(ICE, .72 * (1. - smoothstep(.09, .32, dt)))
			var ring: MeshInstance3D = e.rings[0]
			ring.position.y = arena.playfield_surface_y(c) - c.y
			ring.scale = Vector3.ONE * r * lerpf(.60, .85, smoothstep(0., .12, dt))
			_light(ring, dt, .32 * env if dt >= 0. else 0.)
		Kind.CAST, Kind.EQUIP:
			_update_discharge(e, t, p, p.distance_to(_project(c + cam.global_basis.x * r)))
	queue_redraw()


func _scan(state: Dictionary, age: float, life: float, strength: float) -> void:
	if state.plates.is_empty(): return
	var phase := clampf(age / life, 0., 1.)
	var hull: EveShipVisual = state.hull
	var bow := hull.fx_basis_world().x
	var sweep: float = (2. * phase - 1.) * hull.fx_transverse_extent(bow) / state.radius
	state.plates[0].copy.material_override.set_shader_parameter("scan_axis", bow)
	_update_plates(state, age, strength * (1. - smoothstep(.28, 1., phase)), phase, sweep)


func _update_links(e: Dictionary) -> void:
	var age: float = e.age
	var cell: float = arena.board.cell
	var deck: float = arena.playfield_surface_y(e.world) + .012 * cell - e.world.y
	e.wave.position.y = deck
	e.wave.scale = Vector3.ONE * (1.05 * e.radius / RETICLE_UV)
	var guide := _prelock(age) if e.combat else 1. - smoothstep(.26, AZIMUTH, age)
	_light(e.wave, age, .76 * guide)
	if e.combat:
		if e.tracking:
			arena.battle_fx.roll_plates(e.plates, e.hull, e.world, e.hull.fx_basis_world().y, age, .24)
	else:
		_scan(e, age, SCAN, .92)
	for link: Dictionary in e.links:
		var dt: float = age - link.start
		var impact: float = age - link.hit
		if dt < 0. or impact >= LOCK or (link.tracking and not _alive(link.hull)):
			_hide_link(link)
			continue
		if link.tracking:
			link.target = link.hull.fx_center_world()
			link.radius = maxf(.025, link.hull.fx_hull_span() * .54)
		var reach: Vector3 = link.target - e.world
		var beam: MeshInstance3D = link.mesh
		if not e.combat or age < LATCH:
			beam.custom_aabb = AABB(Vector3.ZERO, Vector3.ZERO).expand(reach).grow(.10 * cell)
			beam.material_override.set_shader_parameter("reach", reach)
		if e.combat:
			# The caliper closes before the recipient catches the light.
			# Both ends share source age, including on a long frame.
			_light(beam, age, .70 * guide if not reach.is_zero_approx() else 0., guide)
			_relay_ring(link, age, reach, deck, guide)
			if link.tracking:
				arena.battle_fx.roll_plates(link.plates, link.hull, link.target, -reach.normalized(), impact, .36)
			continue
		# Both confirmation pulses expose the entire stationary line at once.
		var pulse := smoothstep(LATCH, .063, dt) * (1. - smoothstep(.089, .112, dt))
		pulse += smoothstep(.138, .156, dt) * (1. - smoothstep(.194, .22, dt))
		var power := .80 if dt < LATCH else .46 + .54 * pulse
		var width := 1. - smoothstep(.22, SHUTTER, dt)
		_light(beam, dt, power if width > 0. and not reach.is_zero_approx() else 0., width)
		if impact >= 0.:
			_scan(link, impact, STROBE, .72)
			_relay_ring(link, impact, reach, deck, 1. - smoothstep(.15, LOCK, impact))


func _relay_ring(link: Dictionary, age: float, reach: Vector3, deck: float, guide: float) -> void:
	var lock := smoothstep(0., .095, age)
	var ring: MeshInstance3D = link.clamp
	ring.position = Vector3(reach.x, deck, reach.z)
	ring.rotation.y = deg_to_rad(12.) * (lock - 1.)
	ring.scale = Vector3.ONE * (.92 * link.radius * lerpf(1.12, .96, lock) / RETICLE_UV)
	_light(ring, age, .68 * guide, lock)


static func _hide_link(link: Dictionary) -> void:
	link.mesh.hide()
	link.clamp.hide()
	for plate: Dictionary in link.plates:
		plate.copy.hide()


# Follow the same 140 ms hide / 200 ms reveal as EveCombatUnitHud. Clock
# each source and contact independently, including while combat is paused.
static func _fade_readout(state: Dictionary, age: float, covered: bool) -> float:
	var target := 0. if covered else 1.
	var dt := maxf(0., age - float(state.get("readout_age", age)))
	state.readout_age = age
	state.readout_alpha = move_toward(state.get("readout_alpha", target), target,
			dt / (.14 if covered else .20))
	return state.readout_alpha


func _draw() -> void:
	_slots.clear()
	if not is_instance_valid(arena) or not arena.is_inside_tree(): return
	var hud := arena.unit_hud
	var ui_panels: Array[Rect2] = []
	if is_instance_valid(hud) and hud.is_visible_in_tree():
		var inv_self := get_global_transform_with_canvas().affine_inverse()
		var transform := inv_self * hud.get_global_transform_with_canvas()
		for row in hud.rows.values():
			if float(row.get("occlusion", 1.0)) > .15:
				_slots.append((transform * row.box).grow(4.))
		if hud.ui_occluders.is_valid():
			for raw_occ in hud.ui_occluders.call():
				if raw_occ is Rect2:
					var occ_rect: Rect2 = raw_occ
					if occ_rect.has_area():
						var panel: Rect2 = (inv_self * occ_rect).grow(6.)
						ui_panels.append(panel)
						_slots.append(panel)
	var reserved := _slots.size()
	var impacts := {}
	var captions := {}
	var cast_tags_drawn := 0
	for e in _events:
		if e.age < 0. or not is_instance_valid(e.root) or not e.root.visible: continue
		if e.combat and (e.age >= LATCH or e.kind not in [Kind.CAST, Kind.KEYWORD]): continue
		var p := _project(e.world).round()
		var box := _lock_box(e, p)
		if not _screen().intersects(box): continue
		var hull_covered := false
		for panel in ui_panels:
			if panel.intersects(box) or panel.has_point(p):
				hull_covered = true
				break
		_readout_alpha = _fade_readout(e, e.age, hull_covered)
		if _readout_alpha <= .01:
			continue
		var tick := floori((e.age + .00001) * 30.)
		var ink: Color = e.ink
		if e.combat:
			_readout_alpha *= _prelock(e.age)
			_brackets(box, ink, false)
			for link in e.links:
				if link.clamp.visible and not arena.camera.is_position_behind(link.target):
					_brackets(_contact_box(link.hull, _project(link.target), e.age), ink, false, true)
			continue
		match e.kind:
			Kind.UPGRADE:
				_brackets(box.grow(6. if tick == 0 else 0.), ink, true)
				if tick >= 3:
					_tag(box, e.title, "", ink, e.accent, true)
			Kind.KEYWORD:
				# Simultaneous casts can pulse one listener several times.
				# Keep all vectors but label identical pulses just once.
				_readout_alpha *= 1. - smoothstep(.38, AZIMUTH, e.age)
				var source: Variant = e.hull if e.tracking else e.world
				var caption := [source, e.title, e.detail]
				if tick >= 2 and not captions.has(caption):
					captions[caption] = true
					_tag(box, e.title, e.detail, e.trim if e.harmonic else ink, ink if e.harmonic else e.trim)
				for link in e.links:
					var age: float = e.age - link.hit
					if age < 0. or age >= LOCK or (link.tracking and not _alive(link.hull)): continue
					var dest: Vector3 = link.hull.fx_center_world() if link.tracking else link.target
					if arena.camera.is_position_behind(dest) or not _screen().has_point(_project(dest)): continue
					var key: Variant = link.hull if link.tracking else dest
					if not impacts.has(key) or age < impacts[key].age:
						impacts[key] = {"point":_project(dest).round(), "age":age, "ink":ink, "hull":link.hull,
								"link":link, "alpha":_readout_alpha,
								"trim":e.trim, "label":e.receipt, "detail":e.detail}
			Kind.INJECTION:
				if e.age >= INJECT_HIT:
					_brackets(box, ink, true)
					_tag(box, e.title, "", ink, e.trim, true)
			Kind.CAST:
				if e.age < LATCH:
					_readout_alpha *= _prelock(e.age)
					_brackets(box, ink, false)
				var allow_cast_tag: bool = e.rank >= 40 and e.age < .34 and (not e.tracking or not _alive(e.hull) or e.hull.ship == null or e.hull.ship.team == 0 or e.rank >= 100)
				if not e.title.is_empty() and tick >= 2 and allow_cast_tag and cast_tags_drawn < 2:
					_tag(box, e.title, "", ink, e.trim)
					cast_tags_drawn += 1
	for hit in impacts.values():
		var contact := _contact_box(hit.hull, hit.point, hit.age)
		var hit_covered := false
		for panel in ui_panels:
			if panel.intersects(contact):
				hit_covered = true
				break
		_readout_alpha = hit.alpha * _fade_readout(hit.link, hit.age, hit_covered)
		_readout_alpha *= 1. - smoothstep(.23, LOCK, hit.age)
		if _readout_alpha <= .01:
			continue
		_brackets(contact, hit.trim if hit.age < .08 else hit.ink, false, true)
		if not hit.label.is_empty():
			_tag(contact, hit.label, "", hit.trim, hit.ink, false, true)
		elif not hit.detail.is_empty():
			# Dense fleets keep the value at the caliper without a second leader.
			_compact_receipt(contact, _receipt(hit.detail), hit.trim)
	# Keep only the allocated readouts available for diagnostics.
	_readout_alpha = 1.
	if reserved: _slots = _slots.slice(reserved)


func _contact_box(hull: EveShipVisual, point: Vector2, age: float) -> Rect2:
	var tx := get_global_transform_with_canvas()
	var bounds := Rect2(tx * point - Vector2(23, 15), Vector2(46, 30))
	if _alive(hull):
		bounds = hull.hud_screen_bounds(arena.camera)
	return tx.affine_inverse() * bounds.grow(lerpf(10., 3., smoothstep(0., .095, age)))


func _compact_receipt(contact: Rect2, value: String, ink: Color) -> void:
	var w := ceilf(_font_meta.get_string_size(value, LEFT, -1, 12).x)
	var area := Rect2(contact.end + Vector2(-w - 9., 4.), Vector2(w + 8., 17.))
	if not _screen().encloses(area) or not _clear_of_readouts(area): return
	_slots.append(area)
	draw_rect(area, Color(.024, .043, .068, .84 * _readout_alpha))
	draw_string(_font_meta, (area.position + Vector2(4., 13.)).round(), value, LEFT, -1, 12, Color(ink, _readout_alpha))


static func _receipt(detail: String) -> String:
	if detail.contains("盾"): return "护盾"
	if detail.contains("Lv") or detail.contains("等级") or detail.contains("级"):
		var start := detail.find("+")
		if start >= 0:
			var gain := detail.substr(start + 1).to_int()
			if gain > 0: return "+%d Lv" % gain
		return "+Lv"
	return detail.left(9) if not detail.is_empty() else "LINK"


func _lock_box(e: Dictionary, p: Vector2) -> Rect2:
	var px := p.distance_to(_project(e.world + arena.camera.global_basis.x * e.radius))
	var half := Vector2(px * .83, px * .48)
	if e.tracking and _alive(e.hull):
		var raw: Rect2 = e.hull.hud_screen_bounds(arena.camera)
		var rect := get_global_transform_with_canvas().affine_inverse() * raw
		half = (rect.end - p).max(p - rect.position)
	half = (half + Vector2(11, 8)).max(Vector2(23, 17)).round()
	return Rect2(p - half, half * 2.)


func _clear_of_readouts(area: Rect2, own := Rect2()) -> bool:
	for slot in _slots:
		if slot != own and area.intersects(slot):
			return false
	return true


func _brackets(box: Rect2, ink: Color, large: bool, caliper := false) -> void:
	var tx := get_global_transform_with_canvas() if caliper else Transform2D.IDENTITY
	var pixel := 1. / tx.get_scale().x
	var arm := roundf(clampf(box.size.x * .065, 9., 20.)) if large else 8.
	for i in 4:
		var sx := 1. if i % 2 == 0 else -1.
		var sy := 1. if i < 2 else -1.
		var corner := box.get_center() - box.size * .5 * Vector2(sx, sy)
		var p := tx.affine_inverse() * ((tx * corner).round() + Vector2(.5, .5))
		var dx := Vector2(sx, 0)
		var dy := Vector2(0, sy)
		var reach := arm + (7. if large else 0.)
		if not _clear_of_readouts(Rect2(p, Vector2(sx * reach, sy * arm)).abs().grow(1.)):
			continue
		draw_polyline(PackedVector2Array([p + dx * arm, p, p + dy * arm]), Color(ink, (.84 if caliper else .58) * _readout_alpha), pixel)
		if large:
			draw_line(p + dx * (arm + 4.), p + dx * reach, Color(SILVER, .38 * _readout_alpha), 1.0)


func _allocate(ideal: Rect2) -> Rect2:
	var area := _screen().grow(-10.)
	if ideal.size.x > area.size.x or ideal.size.y > area.size.y: return Rect2()
	var home := ideal.position.clamp(area.position, area.end - ideal.size).round()
	# Try vertical lanes first. Never cover a previously latched caption,
	# including when a second source quantizes to the same 90px vicinity.
	for i in range(1 + 2 * ceili(area.size.y / 28.)):
		var dy := ceilf(i * .5) * 30. * (-1. if i % 2 else 1.)
		var box := Rect2(home + Vector2(0, dy), ideal.size)
		if not area.encloses(box): continue
		var free := true
		for taken in _slots:
			if box.grow(4.).intersects(taken) or (absf(box.get_center().x - taken.get_center().x) < 90.
					and absf(box.get_center().y - taken.get_center().y) < 26.):
				free = false
				break
		if free:
			_slots.append(box)
			return box
	return Rect2()


func _tag(lock: Rect2, title: String, detail: String, ink: Color, accent: Color, hero := false, receipt := false) -> void:
	var fs := 17 if hero else (12 if receipt else 14)
	var h := 26 if hero else (17 if receipt else 21)
	var text := title.left(36)
	var value := detail.left(15)
	var w := ceilf(_font_header.get_string_size(text, LEFT, -1, fs).x)
	var extra := 0. if value.is_empty() else ceilf(_font_meta.get_string_size(value, LEFT, -1, 12).x) + 10.
	var dims := Vector2(w + extra + 19., h)
	var right := receipt or lock.position.x + 22. + dims.x > _screen().end.x - 10.
	var x := lock.end.x - 22. - dims.x if right else lock.position.x + 22.
	var y := lock.end.y + 11. if receipt else lock.position.y - h - (56. if hero else 48.)
	var box := _allocate(Rect2(Vector2(x, y), dims))
	if not box.has_area(): return
	ink.a *= _readout_alpha
	accent.a *= _readout_alpha
	var tail := Vector2(box.end.x if right else box.position.x, box.end.y)
	var tip := Vector2(lock.end.x if right else lock.position.x, lock.end.y if receipt else lock.position.y)
	var elbow := Vector2(tip.x, tail.y + clampf(tip.y - tail.y, -16., 16.))
	if _clear_of_readouts(Rect2(tip, tail - tip).abs().grow(2.), box):
		draw_polyline(PackedVector2Array([tip, elbow, tail]), Color(ink, .52 * _readout_alpha), 1., true)
		draw_rect(Rect2(tip.round(), Vector2.ONE), accent)
	var at := Vector2(box.position.x + 8., roundf(box.get_center().y + (_font_header.get_ascent(fs) - _font_header.get_descent(fs)) * .5))
	draw_colored_polygon(chamfer_path(box, 4.), Color(0.024, 0.043, 0.068, .84 * _readout_alpha))
	draw_rect(Rect2(box.position + Vector2(0, 3), Vector2(1, h - 6)), ink)
	draw_rect(Rect2(Vector2(box.position.x, box.end.y - 1.), Vector2(box.size.x, 1.)), Color(ink, .42 * _readout_alpha))
	draw_string(_font_header, at, text, LEFT, -1, fs, ink.lerp(Color(SILVER, ink.a), .28))
	if extra:
		draw_string(_font_meta, at + Vector2(w + 10., 0.), value, LEFT, -1, 12, accent)

