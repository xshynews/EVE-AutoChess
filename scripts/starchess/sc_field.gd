extends "res://scripts/starchess/sc_surface.gd"

## The field owns projection, placement and framing. Cards retain grid
## coordinates between rounds. Only simulator bodies move during combat.
const SC_ICONS := UI_ICONS
const HUD := preload("res://scripts/starchess/sc_instruments.gd")
const ADAPTER := preload("res://scripts/starchess/sc_ship_adapter.gd")
const SYSTEMS := preload("res://scripts/starchess/sc_match_systems.gd")
const LEVEL_FX := preload("res://scripts/starchess/sc_level_fx.gd")
const SHIELD_FX := preload("res://scripts/visual/eve_shield_impact.gd")
const WARP_IN := preload("res://scripts/visual/eve_warp_in_fx.gd")
const MOTHERHIVE_PNG := "res://assets/ships/drone_nest.png"
const COMMAND_PROBES := preload("res://scripts/starchess/sc_command_probe.gd")
const FORMATION := [Vector2i(7,5), Vector2i(8,3), Vector2i(8,7), Vector2i(7,1),
		Vector2i(7,9), Vector2i(10,5), Vector2i(9,1), Vector2i(9,9)]
const PREP_FOCUS := Vector3(0, 0, 12.0)
# 参考《王者万象棋》实拍实测（1898×1064 截图：盘面约 59.5% 宽 × 63.9% 高、中心约 y=49.4%；中央圆盘椭圆比 0.71~0.74 → 俯仰约 46~48°）：
# 备战镜头不再 70.5° 高俯视小盘面，改为 47° 俯仰 + 更近的 zoom，使我方 11×11 盘面实拍约 59.4% 宽 × 58.1% 高、中心 y=49.3%。
const PREP_PITCH := 0.82          # 47.0°，原 1.23 rad = 70.5°
const PREP_ZOOM := 2.00           # 备战拉近一档，仍保留足够盘面用于落格
const PUSH_TIME := .65
# 参考 EVE 自走棋默认缩放 DEFAULT_ZOOM=3.320117；星舰 max_range=83 固定，
# 直接照搬会把 6v6 开局上下舰队裁出屏。2.6 是能完整框住双方开局的等效近景档。
const COMBAT_DISTANCE := 0.384615 # 1 / 2.6
const COMBAT_PITCH := 0.82       # 与备战同 47°，原 1.08 rad = 61.9°（对齐参考俯仰）
# 远端上翘角：只抬视觉（棋盘 + 舰船层竖向剪切），远端坐标越高抬得越多，近端保持贴地。
const PLAYFIELD_TILT_DEG := 10.0
# 手动/运镜缩放上限：需容纳战斗对齐自走棋的 DEFAULT_ZOOM=3.320117，并留余量。
const MAX_ZOOM := 4.6
const DRAG_DISTANCE := 7.
const CONTACT := .82
const IMPACT_DURATION := .54
const RESERVES_PER_CASTER := 2

@onready var game = owner
@onready var arena: EveBattleArena = owner.get_node("Arena")
var allies: Array[EveShip] = []
var hostiles: Array[EveShip] = []
var skip: Button
var speed: Button
var _pointed := -1
var _held := -1
var _start := Vector2.INF
var _pressed_ship: EveShip
var _range: MeshInstance3D
var _range_age := 0.
var _occupied := PackedInt32Array()
var _legal := false
var _landings: Node3D
var _swap: Tween
var _match := -1
var _pulse := 0.
var _launches: Array[Vector3] = []
var _destination := Vector2.ZERO
var _flight := 0.
var _dragging := false
var _exchange := false
var _preview := -1
var _cursor := Vector2.ZERO
var _rejection := ""
var _warning: Timer
var _survivors: Control
var _motherhive_art: Texture2D
var _controls_in := false
var _controls_t := 0.
static var _font_num: FontVariation
var _push_age := PUSH_TIME
var _push_from := Vector3.ZERO
var _push_to := Vector3.ZERO
var _push_pitch := 0.
var _push_zoom := 1.
var _impact_age := 1.
var _equip_checks: Array[Dictionary] = []
var _preview_rc := Vector2i(-1, -1)
var _cell_lock_age := 1.
var _selling_preview := false
var _calibrations: Array[Dictionary] = []
var _extractions: Array[Dictionary] = []
var _swap_hud := {}
var _flights := {}
var _flight_traces: Array[Dictionary] = []
var _enemy_reveal_offsets: Dictionary = {}
var _enemy_reveal_last: Dictionary = {}
var _enemy_reveal_applied: Dictionary = {}
var _enemy_reveal_t := 1.0
var _probes: Control
var _probes_homed := false
var _volley_seat := -1
# Keep idle hulls in the arena but outside the live ships layer and HUD map.
var _visual_holder: Node3D
var _visual_pool: Dictionary[StringName, Array] = {}
var _retired_summons: Dictionary[StringName, int] = {}
var _summon_reserves: Array[EveShip] = []
var _launch_tweens: Array[Tween] = []


# The same local shield geometry is built for every copy, even on a scene
# reload. Share only immutable results of the original builders. Materials,
# slot timers, hit vertices and all scene nodes still belong to each ship.
class FieldShield extends SHIELD_FX:
	static var _coverage_samples: Dictionary[Array, float] = {}
	static var _layouts: Dictionary[Array, Array] = {}
	static var _patches: Dictionary[Array, ArrayMesh] = {}

	func _measure_coverage(ru: float, rv: float) -> float:
		var key := [ru, rv]
		if not _coverage_samples.has(key):
			_coverage_samples[key] = super._measure_coverage(ru, rv)
		return _coverage_samples[key]

	func _layout_dirs(count: int, vertical: bool) -> Array:
		var key := [_bow, count, vertical]
		if not _layouts.has(key):
			_layouts[key] = super._layout_dirs(count, vertical)
		return _layouts[key]

	func _build_patch(unit: Vector3) -> ArrayMesh:
		var key := [axes, unit, radius_u, radius_v]
		if not _patches.has(key):
			_patches[key] = super._build_patch(unit)
		return _patches[key]


class FieldVisual extends EveShipVisual:
	var previous_id := -1
	var previous_team := -1
	var hull_class: int
	var hull_faction: int
	var model_pose := Transform3D.IDENTITY
	var players: Array[AnimationPlayer] = []

	func _ensure_shield_fx() -> void:
		if is_instance_valid(_shield_fx) or not hull_root:
			return
		var shield := FieldShield.new()
		_shield_fx = shield
		shield.name = "ShieldImpacts"
		hull_root.add_child(shield)
		shield.setup(_hull_local_bounds(), tier_level(ship.ship_class), _hull_bow_dir(), ship.ship_key)
		shield.set_process(not feedback_managed)


func _ready() -> void:
	# This mode reserves the top bar and bottom dock during deployment.
	# Drive the same orbit rig with framing for that smaller usable area.
	arena.set_process(false)
	arena.orion_cam.shake_enabled = false
	arena.orion_cam.clear_shake()
	arena.orion_cam.set_max_zoom(MAX_ZOOM)
	arena.board.set_process(false)
	arena.board_ship_length_limit = arena.board.cell * 1.06
	arena.set_playfield_tilt(PLAYFIELD_TILT_DEG)
	_visual_holder = Node3D.new()
	_visual_holder.name = "IdleShipVisuals"
	_visual_holder.visible = false
	_visual_holder.process_mode = Node.PROCESS_MODE_DISABLED
	arena.add_child(_visual_holder)
	arena.get_node("UnitOverlay").layer = -1
	# The battle host has a legacy _input shortcut keyed on hover == Field.
	# Let a child own hover and bubble actual GUI hits to this field instead.
	var board_input := Control.new()
	board_input.name = "BoardInput"
	board_input.mouse_filter = MOUSE_FILTER_PASS
	add_child(board_input)
	board_input.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	skip = button("Skip", Rect2(1792, 985, 80, 60), "跳过战斗", game.finish_battle)
	skip.set_meta(&"hover_label", "跳过战斗")
	# Legacy UI probes still read this button and its caption.
	speed = Button.new()
	speed.name = &"Speed"
	speed.text = "1×"
	speed.disabled = true
	speed.hide()
	add_child(speed)
	# sc_battle still queries this handle when collecting visible UI obstacles.
	_survivors = Control.new()
	_survivors.mouse_filter = MOUSE_FILTER_IGNORE
	_survivors.hide()
	add_child(_survivors)
	_pose_controls()
	_warning = Timer.new()
	_warning.one_shot = true
	_warning.timeout.connect(queue_redraw)
	add_child(_warning)
	_range = _range_disc()
	arena.board.add_child(_range)
	_landings = Node3D.new()
	arena.board.add_child(_landings)
	_probes = COMMAND_PROBES.new()
	_probes.name = "CommandProbesOverlay"
	add_child(_probes)
	_probes.setup(game, arena)
	mouse_filter = MOUSE_FILTER_STOP
	mouse_exited.connect(_focus.bind(-1))
	if get_window() != null:
		get_window().focus_exited.connect(cancel_drag)


func _exit_tree() -> void:
	_stop_launches()
	_summon_reserves.clear()
	_visual_pool.clear() # The arena owns the holder and its entire subtree.
	_flights.clear()
	_flight_traces.clear()
	_swap_hud.clear()
	# 静态护盾网格/覆盖采样缓存跨场景保留会随不同舰船持续增长；离开战场时清空。
	_clear_shield_static_caches()
	EveSofCatalog.clear_texture_cache()


func _clear_shield_static_caches() -> void:
	FieldShield._coverage_samples.clear()
	FieldShield._layouts.clear()
	FieldShield._patches.clear()


func shield_cache_count() -> int:
	return FieldShield._patches.size()


func prepare_round(seed_value: int) -> void:
	_clear_placement()
	leave_combat()
	# Results hold the last combat shot until the next deployment.
	frame_view()
	_warning.stop()
	cancel_drag()
	_retire_fleet()
	arena.set_ships_board_mode(true)
	if not _exchange:
		arena.background.apply_system(seed_value)
		arena.board.project_grid(true)
	stage()
	if is_instance_valid(_probes) and not game.commanders.is_empty():
		_probes.sync_round(not _probes_homed)
		_probes_homed = true


func _stop_launches() -> void:
	for flight in _launch_tweens:
		if flight.is_valid():
			flight.kill()
	_launch_tweens.clear()


func _retire_fleet() -> void:
	_stop_launches()
	# [WHY] 每回合换对手都会加载新舰船贴图；这里先丢掉贴图/旧材质缓存引用，
	#       已停放的舰船视觉仍持有自己的材质与贴图，未被本回合复用的旧船释放后
	#       贴图才会真正回收，避免单机后期纹理显存累积到约 1GB 触发原生闪退。
	EveSofCatalog.clear_texture_cache()
	EveShipMaterial.clear_cache()
	_clear_shield_static_caches()
	for child in get_children():
		if child is LEVEL_FX:
			child.set_process(false)
			child._dismiss_visuals()
			child.queue_free()
	# Keep the dictionary shared by the HUD and FX. Remove only reusable nodes
	# before the normal arena reset clears HUD, damage numbers and battle glow.
	_summon_reserves.clear()
	var nodes := arena.fx_ship_nodes()
	if not nodes.is_empty():
		_retired_summons.clear()
	for id: int in nodes.keys():
		var visual := nodes[id] as FieldVisual
		if not is_instance_valid(visual) or visual.is_queued_for_deletion():
			continue
		_finish_warp(visual)
		nodes.erase(id)
		visual.previous_id = id
		visual.previous_team = visual.ship.team
		if visual.ship.has_meta(&"sc_summon"):
			var key := visual.ship.ship_key
			_retired_summons[key] = int(_retired_summons.get(key, 0)) + 1
			visual.previous_team = -1
		visual.reparent(_visual_holder, false)
		_park_visual(visual)
	arena.clear_ships()
	# Keep pending deletions parented too, without occupying live names/slots.
	for child in arena.ships_layer.get_children():
		if child is EveShipVisual and child.is_queued_for_deletion():
			child.reparent(_visual_holder, false)


func _park_visual(visual: FieldVisual) -> void:
	var key := visual.ship.ship_key
	visual.ship = null # Do not retain the last simulation through skill_memory.
	if not _visual_pool.has(key):
		_visual_pool[key] = []
	_visual_pool[key].append(visual)


func _take_visual(ship: EveShip, present: Dictionary[int, StringName]) -> FieldVisual:
	if not _visual_pool.has(ship.ship_key):
		return null
	var bucket: Array = _visual_pool[ship.ship_key]
	var match_index := -1
	for i in bucket.size():
		var visual := bucket[i] as FieldVisual
		if not is_instance_valid(visual) or visual.is_queued_for_deletion():
			continue
		if visual.hull_class != ship.ship_class or visual.hull_faction != ship.faction:
			continue
		if visual.previous_id == ship.id:
			return bucket.pop_at(i) as FieldVisual
		# An incoming mirror match can still need this exact node on the other side.
		if present.get(visual.previous_id) != ship.ship_key:
			match_index = i
	return bucket.pop_at(match_index) as FieldVisual if match_index >= 0 else null


func _finish_warp(visual: EveShipVisual) -> void:
	if visual.has_meta(WARP_IN.ACTIVE):
		var warp := visual.get_meta(WARP_IN.ACTIVE) as WARP_IN
		if is_instance_valid(warp):
			warp.finish()


func _reset_feedback(visual: EveShipVisual) -> void:
	visual.feedback_managed = true
	visual.set_process(false)
	visual.set_electronic_status(0., 0.)
	visual._fx_active_mount = -1
	for serial: int in visual._skill_gains.keys():
		visual.fx_set_skill_gain(serial, 1.)
	visual._flash_t = 0.
	visual._flash_life = 0.
	visual._flash_peak = 0.
	visual._flash_count = 0
	visual._flash_meshes.clear()
	visual._flash_mat = null
	for surface in visual._fx_surfaces:
		var mesh: MeshInstance3D = surface.node
		mesh.transparency = 0.
		mesh.material_overlay = null # _light_fleet_ship restores the prep grazing pass.
	var shield := visual._shield_fx as SHIELD_FX
	shield.set_process(false)
	shield.visible = true
	shield.set_shell_visible(false)
	shield.set_markers_visible(false)
	shield.set_decal_colors(SHIELD_FX.decal_mid_color, SHIELD_FX.decal_high_color, SHIELD_FX.decal_core_color)
	shield.total_hits = 0
	shield.snap_reuse = 0
	shield.rejected = 0
	for slot: Dictionary in shield._slots:
		slot.node.visible = false
		slot.t = shield.lifetime
		slot.erase("collapse_age")
		slot.intensity = 60.
		slot.mat.set_shader_parameter("frame", 0)
		slot.mat.set_shader_parameter("intensity", slot.intensity)


func _build_visual(ship: EveShip, parent: Node3D) -> FieldVisual:
	var visual := FieldVisual.new()
	visual.name = "Ship_%d" % ship.id
	parent.add_child(visual)
	visual.feedback_managed = true
	visual.setup(ship)
	visual.add_team_ring()
	visual.set_process(false)
	visual.hull_class = ship.ship_class
	visual.hull_faction = ship.faction
	visual._rest_rotation = visual.hull_root.quaternion
	if visual.model_root:
		visual.model_pose = visual.model_root.transform
	for node in visual.find_children("*", "AnimationPlayer", true, false):
		visual.players.append(node as AnimationPlayer)
	return visual


func _restore_visual(visual: FieldVisual, ship: EveShip) -> void:
	# A fresh simulator ship owns all HP, armor, shield and capacitor state.
	visual.ship = ship
	visual.transform = Transform3D.IDENTITY
	visual._last_pos = ship.body.position
	visual.position = ship.body.position / EveShipVisual.METERS_PER_UNIT
	visual._facing_quat = Quaternion.IDENTITY
	visual.contact_offset = Vector3.ZERO
	visual.contact_velocity = Vector3.ZERO
	visual.visible = true
	visual.hull_root.visible = true
	visual.hull_root.transform = Transform3D(Basis(visual._rest_rotation), Vector3.ZERO)
	if visual.model_root:
		visual.model_root.visible = true
		visual.model_root.transform = visual.model_pose
	visual.label_root.visible = true
	visual.label_root.transform = Transform3D.IDENTITY
	visual._label_offset = 0.
	visual._label_offset_want = 0.
	visual.team_ring.visible = false
	visual.team_ring.transform = Transform3D.IDENTITY
	var ring := visual.team_ring.material_override as ShaderMaterial
	visual._set_empire_ring(ring)
	ring.set_shader_parameter("attention", 0.)
	ring.set_shader_parameter("expansion", 1.)
	visual._attention = 0.
	visual._breath = fposmod(ship.id * 2.4, TAU)
	_clear_flight_motion(visual)
	if visual._engine:
		visual._engine.transform = Transform3D.IDENTITY
		visual._engine.visible = arena.ships_board_mode
		visual._engine.material_override.set_shader_parameter("tint", Color("53cbff"))
	if visual.previous_id >= 0:
		_reset_feedback(visual)
	visual.reparent(arena.ships_layer, false)
	visual.name = "Ship_%d" % ship.id
	for player in visual.players:
		player.stop()
		if not player.autoplay.is_empty():
			player.play(player.autoplay)


func _place_visual(ship: EveShip, present: Dictionary[int, StringName]) -> EveShipVisual:
	var visual := _take_visual(ship, present)
	var same_slot := false
	if visual:
		# Only unchanged allied board slots suppress the arrival warp.
		same_slot = not _exchange and arena.ships_board_mode and not ship.has_meta(&"sc_summon") \
				and ship.team == 0 and visual.previous_team == 0 \
				and visual.position.is_equal_approx(ship.body.position / EveShipVisual.METERS_PER_UNIT)
		_restore_visual(visual, ship)
	else:
		visual = _build_visual(ship, arena.ships_layer)

	# Match arena.spawn_ship_visual both before bind_combat and during a cast.
	visual.board_mode = false
	if arena.ships_board_mode:
		var had_engine := is_instance_valid(visual._engine)
		visual.set_board_mode(true, arena.board_ship_length_limit)
		if had_engine:
			visual._sync_engine(.65)
	else:
		visual._sync_label_transform()
	visual.live_combat = arena.battle_fx.live_combat
	arena._light_fleet_ship(visual)
	var nodes := arena.fx_ship_nodes()
	nodes[ship.id] = visual
	arena.ship_visual_ready.emit(ship.id, visual)
	if same_slot:
		_finish_warp(visual)
	return visual


func register_summon(ship: EveShip) -> void:
	var visual := _place_visual(ship, {})
	visual.snap_facing(ship.body, ship.alive)
	var fleet := allies if ship.team == 0 else hostiles
	fleet.append(ship)


func _plan_summon_reserves(fleet: Array[EveShip]) -> void:
	# These skills spawn their own hull. A fresh scene has no retired ships,
	# so fill only the shortfall, one visual per prep/intro frame.
	_summon_reserves.clear()
	var wanted: Dictionary[StringName, int] = {}
	for ship in fleet:
		var key := ship.ship_key
		if key == &"tristan":
			if ship.has_meta(&"sc_motherhive"):
				continue
		elif key not in [&"dominix", &"inquisitor"] or int(ship.get_meta(EveShipVisual.LEVEL.META, 0)) < 10:
			continue
		var available := _visual_pool[key].size() if _visual_pool.has(key) else 0
		var prior := int(wanted.get(key, 0))
		wanted[key] = prior + RESERVES_PER_CASTER
		for i in range(maxi(prior, available), wanted[key]):
			_summon_reserves.append(ship)
	# Keep the previous fight's equipment/support summons through all prep
	# edits and the final combat stage. Never suppress a later arrival warp.
	for key: StringName in _visual_pool.keys():
		var bucket: Array = _visual_pool[key]
		var recent := mini(int(_retired_summons.get(key, 0)), RESERVES_PER_CASTER * 2)
		var keep := maxi(int(wanted.get(key, 0)), recent)
		while bucket.size() > keep:
			var excess := bucket.pop_front() as FieldVisual
			if is_instance_valid(excess):
				excess.queue_free()
		for visual: FieldVisual in bucket:
			if is_instance_valid(visual):
				visual.previous_team = -1
		if bucket.is_empty():
			_visual_pool.erase(key)


func frame_view(reset_pose := true) -> void:
	if not is_node_ready():
		return
	arena.unit_hud.top_margin = get_global_transform().origin.y + 124. * get_global_transform().get_scale().y
	if _exchange:
		return
	var orbit := arena.orion_cam
	var area := get_viewport_rect().size
	var fit := area.y / maxf(1., BASE.y * get_global_transform().get_scale().y)
	# At 1080p the grid spans y=172..736, clear of the closed shop's
	# drag-to-sell strip (ends at 168.5) and the hand dock (starts at 759).
	orbit.set_max_range(83. * fit)
	if reset_pose:
		_push_age = PUSH_TIME
		orbit.drive_pose(0., PREP_PITCH, PREP_ZOOM, PREP_FOCUS)
	else:
		orbit.apply_to_camera()


func _hold_camera() -> void:
	_push_age = PUSH_TIME
	var orbit := arena.orion_cam as EveOrbitCamera
	orbit.end_drag()
	orbit.drive_pose(orbit.yaw, orbit.pitch, orbit.zoom, orbit.get_focus())


func _begin_push() -> void:
	_hold_camera()
	var orbit := arena.orion_cam as EveOrbitCamera
	_push_from = orbit.get_focus()
	_push_pitch = orbit.pitch
	_push_zoom = orbit.zoom
	# Sample once, before the enemy reveal offset settles. Never chase a ship.
	var center := arena.board.global_position
	var sum := Vector3.ZERO
	var count := 0
	for ship: EveShip in allies + hostiles:
		if ship.alive:
			sum += arena.vec_to_world(ship.body.position)
			count += 1
	# Leave room for the near rank above the combat hand at the lower pitch.
	var limit := Vector3(1., 0., .2) * arena.board.cell
	var centroid := sum / count if count else center
	_push_to = centroid.clamp(center - limit, center + limit) + Vector3.BACK * (.6 * arena.board.cell)
	_push_age = 0.


func _advance_push(delta: float) -> void:
	var orbit := arena.orion_cam as EveOrbitCamera
	_push_age = minf(PUSH_TIME, _push_age + delta)
	var t := smoothstep(0., PUSH_TIME, _push_age)
	# Orbit distance is inversely proportional to zoom. Keep a closer manual view.
	var zoom := lerpf(_push_zoom, maxf(_push_zoom, 1. / COMBAT_DISTANCE), t)
	orbit.drive_pose(orbit.yaw, lerpf(_push_pitch, COMBAT_PITCH, t), zoom, _push_from.lerp(_push_to, t))


func set_exchange(on: bool) -> void:
	if _exchange == on:
		return
	_exchange = on
	if on:
		_push_age = PUSH_TIME
		_clear_placement()
		_retire_fleet()
		cancel_drag()
	arena.ships_layer.visible = not on
	arena.unit_hud.visible = not on
	if is_instance_valid(_probes):
		_probes.set_exchange_hidden(on)
	arena.board.project_grid(not on, on)
	arena.background.get_node("CombatField").hide()
	frame_view()


func assign_cell(card: Dictionary, formation: Array) -> void:
	var occupied := formation.map(func(c): return c.cell)
	if card.has("cell") and not occupied.has(card.cell):
		return
	for cell in FORMATION:
		if not occupied.has(cell):
			card.cell = cell
			return
	# Support cards may extend the fleet beyond the eight default berths.
	for row in range(7, EveBoard.ROWS):
		for col in [5,4,6,3,7,2,8,1,9,0,10]:
			var cell := Vector2i(row, col)
			if not occupied.has(cell) and arena.board.is_placeable(row, col):
				card.cell = cell
				return


static func enemy_prep_cell(index: int, total: int) -> Vector2i:
	var count := maxi(1, total)
	var per_row := count if count <= 5 else (ceili(count * .5) if count <= 10 else 5)
	var row_band := mini(2, index / maxi(1, per_row))
	var row_start := row_band * per_row
	var in_row := mini(per_row, count - row_start) if row_band < 2 else (count - row_start)
	var slot := index - row_start
	var step := 2 if in_row <= 5 else 1
	var col := clampi(5 - ((in_row - 1) * step) / 2 + slot * step, 0, EveBoard.COLS - 1)
	return Vector2i(2 - row_band, col)


func clear_enemy_reveal() -> void:
	if is_instance_valid(arena):
		for raw_id in _enemy_reveal_applied.keys():
			var visual := arena.get_ship_visual(int(raw_id)) as EveShipVisual
			if visual and _enemy_reveal_last.has(raw_id):
				var last_p: Vector3 = _enemy_reveal_last[raw_id]
				if visual.position.distance_squared_to(last_p) < 0.0004:
					visual.position -= _enemy_reveal_applied[raw_id] as Vector3
	_enemy_reveal_offsets.clear()
	_enemy_reveal_last.clear()
	_enemy_reveal_applied.clear()
	_enemy_reveal_t = 1.0


func sync_enemy_reveal(delta: float) -> void:
	if _enemy_reveal_offsets.is_empty():
		return
	_enemy_reveal_t = minf(1.0, _enemy_reveal_t + maxf(0.0, delta) / 0.34)
	var k := 1.0 - smoothstep(0.0, 1.0, _enemy_reveal_t)
	if k <= 0.001:
		clear_enemy_reveal()
		return
	for raw_id in _enemy_reveal_offsets.keys():
		var visual := arena.get_ship_visual(int(raw_id)) as EveShipVisual
		if visual and visual.visible:
			if _enemy_reveal_last.has(raw_id) and _enemy_reveal_applied.has(raw_id):
				var last_p: Vector3 = _enemy_reveal_last[raw_id]
				if visual.position.distance_squared_to(last_p) < 0.0004:
					visual.position -= _enemy_reveal_applied[raw_id] as Vector3
			var shift := (_enemy_reveal_offsets[raw_id] as Vector3) * k
			visual.position += shift
			_enemy_reveal_applied[raw_id] = shift
			_enemy_reveal_last[raw_id] = visual.position


func stage(own: Array = game._units, enemy: Array = game.enemies) -> void:
	if _held >= 0 or _dragging:
		cancel_drag()
	_warning.stop()
	var prev_enemy_visuals: Dictionary = {}
	if game.fighting:
		for prev_foe in hostiles:
			var prev_vis := arena.get_ship_visual(prev_foe.id) as EveShipVisual
			if prev_vis and prev_vis.is_inside_tree():
				prev_enemy_visuals[prev_foe.id] = prev_vis.position
	clear_enemy_reveal()
	_occupied.resize(EveBoard.ROWS)
	_occupied.fill(0)
	allies = SYSTEMS.build_board_fleet(own, 0)
	hostiles = SYSTEMS.build_board_fleet(enemy, 1)
	var fleet: Array[EveShip] = []
	fleet.append_array(allies)
	fleet.append_array(hostiles)
	var present: Dictionary[int, StringName] = {}
	var score: EveAudio = game._score
	var audio := score.skills
	var requested := false
	for ship: EveShip in fleet:
		present[ship.id] = ship.ship_key
		if audio.use_v4:
			if audio._prefetched.has(String(ship.ship_key)):
				continue
		else:
			var current := arena.get_ship_visual(ship.id) as EveShipVisual
			if current and current.ship.ship_key == ship.ship_key:
				continue
		audio.prefetch(ship.ship_key)
		requested = true
	for team in 2:
		var cards: Array = own if team == 0 else enemy
		var ships: Array[EveShip] = allies if team == 0 else hostiles
		for i in ships.size():
			var ship := ships[i]
			var card: Dictionary = cards[i]
			ship.set_meta(&"sc_equips", card.get("equips", []))
			if not card.has("cell"):
				assign_cell(card, cards.slice(0, i))
			var rc: Vector2i = card.cell
			if team == 1:
				rc = Vector2i(EveBoard.ROWS - 1 - rc.x, rc.y) if game.fighting else enemy_prep_cell(i, ships.size())
			_occupied[rc.x] |= 1 << rc.y
			ship.body.position = arena.board_cell_to_meters(rc.x, rc.y)
			ship.body.previous_position = ship.body.position
			ship.body.aim_dir = Vector3.FORWARD if team == 0 else Vector3.BACK
			var visual := arena.get_ship_visual(ship.id) as EveShipVisual
			if visual and visual.ship.ship_key == ship.ship_key:
				visual.ship = ship
			else:
				if visual:
					arena.free_ship_visual(ship.id)
				_place_visual(ship, present)
		arena.snap_ships(ships)
	_plan_summon_reserves(fleet)
	if requested:
		audio.finish_prefetch()
	if game.fighting and not prev_enemy_visuals.is_empty():
		for foe in hostiles:
			if not prev_enemy_visuals.has(foe.id):
				continue
			var vis := arena.get_ship_visual(foe.id) as EveShipVisual
			if not vis:
				continue
			var diff: Vector3 = (prev_enemy_visuals[foe.id] as Vector3) - vis.position
			diff.y = 0.0
			if diff.length() > 0.05:
				_enemy_reveal_offsets[foe.id] = diff
		if not _enemy_reveal_offsets.is_empty():
			_enemy_reveal_t = 0.0
			sync_enemy_reveal(0.0)
	arena.board.set_formation(_occupied)
	for id in arena.fx_ship_nodes().keys():
		if not present.has(id):
			arena.free_ship_visual(id)
	for raw_id in _flights.keys():
		var fid := int(raw_id)
		if not present.has(fid):
			_flights.erase(fid)
			continue
		var f_vis := arena.get_ship_visual(fid) as EveShipVisual
		if not f_vis:
			_flights.erase(fid)
			continue
		var f_data: Dictionary = _flights[fid]
		var cur_dst: Vector3 = f_vis.global_position if f_vis.is_inside_tree() else f_vis.position
		var f_dst: Vector3 = f_data["dst_xz"]
		if Vector2(cur_dst.x - f_dst.x, cur_dst.z - f_dst.z).length() > 0.05:
			_reset_flight_pose(f_vis)
			_flights.erase(fid)
		else:
			_apply_flight_pose(f_vis, f_data, 0., false, false)
	_focus(-1)
	queue_redraw()


func enter_combat() -> void:
	_clear_placement()
	cancel_drag()
	_controls_in = true
	_pose_controls()
	arena.board.project_grid(false)
	# _leave_formation creates local tweens. Capture just this synchronous
	# batch so an immediate skip cannot resize or hide the next fleet.
	var before := get_tree().get_processed_tweens()
	arena.set_ships_board_mode(false, true)
	for flight in get_tree().get_processed_tweens():
		if not before.has(flight):
			_launch_tweens.append(flight)
	_begin_push()
	queue_redraw()


func leave_combat() -> void:
	if not _exchange:
		_hold_camera()
	_controls_in = false
	_pose_controls()


func _pose_controls() -> void:
	skip.disabled = bool(game.get("_online_active"))
	if skip.disabled:
		skip.hide()
	else:
		_place_control(skip, 1792., 84., .12)
	queue_redraw()


func _place_control(control: Control, x: float, travel: float, delay: float) -> void:
	var t := smoothstep(delay, delay + .82, _controls_t)
	control.position = Vector2(x, 985.) + Vector2(travel, 102.) * (1. - t)
	control.modulate.a = t
	control.visible = t > 0.
	control.mouse_behavior_recursive = MOUSE_BEHAVIOR_INHERITED if _controls_in else MOUSE_BEHAVIOR_DISABLED
	if control is Button:
		control.focus_mode = FOCUS_ALL if _controls_in else FOCUS_NONE


func surge(unit: Dictionary, previous: int) -> void:
	var idx: int = game._units.find(unit)
	if idx < 0 or idx >= allies.size():
		return
	var ship := allies[idx]
	if previous == unit.level:
		_settle(ship, unit.cell, true)
	var effect := LEVEL_FX.new()
	add_child(effect)
	effect.play(previous, unit.level, arena, arena.get_ship_visual(ship.id))
	if unit.level > previous:
		if effect.milestone:
			EveUiAudio.play("fleet.level%d" % effect.milestone)
		elif previous < ADAPTER.ELITE_LEVEL and unit.level >= ADAPTER.ELITE_LEVEL:
			EveUiAudio.play("fleet.elite")
		else:
			EveUiAudio.play("fleet.merge")


func _process(delta: float) -> void:
	if _controls_t != float(_controls_in):
		_controls_t = move_toward(_controls_t, float(_controls_in), delta / (.68 if _controls_in else .48))
		_pose_controls()
	if _exchange:
		return
	if not _summon_reserves.is_empty() and (not game.fighting or game._combat_intro > 0.):
		var source := _summon_reserves.pop_back() as EveShip
		_park_visual(_build_visual(source, _visual_holder))
	if not game.fighting:
		_advance_prep(delta)
		return
	if _push_age < PUSH_TIME:
		_advance_push(delta)


func _advance_prep(delta: float) -> void:
	var redraw := false
	if _dragging or _preview >= 0:
		var center := arena.board.advance_magnet(delta)
		if _range.visible:
			_range.position = center + Vector3.UP * .06
			_range_age = minf(1., _range_age + delta / .24)
			_expand_range()
		_cell_lock_age = minf(1., _cell_lock_age + delta / .22)
		_pulse = fposmod(_pulse + delta, 1.)
		redraw = true
	elif not _warning.is_stopped():
		redraw = true
	if _tick_flights(delta):
		redraw = true
	if _tick_field_fx(delta):
		redraw = true
	if redraw:
		queue_redraw()
	var nodes := arena.fx_ship_nodes()
	for key in nodes:
		var visual: EveShipVisual = nodes[key]
		var id := visual.ship.id
		var picked: bool = _held >= 0 and _held < allies.size() and id == allies[_held].id
		var focused: bool = id == _pointed or id == game._inspector.selected
		if _flights.has(id):
			_apply_flight_pose(visual, _flights[id], delta, picked, focused)
			continue
		visual.advance_formation(delta, arena.board.cell, picked, focused)


func _tick_field_fx(delta: float) -> bool:
	var active := false
	for i in range(_calibrations.size() - 1, -1, -1):
		var cal: Dictionary = _calibrations[i]
		var delay_left: float = float(cal["delay"])
		if delay_left > 0.:
			delay_left -= delta
			if delay_left <= 0.:
				cal["age"] = float(cal["age"]) - delay_left
				cal["delay"] = 0.
				active = true
			else:
				cal["delay"] = delay_left
		else:
			var next_age: float = float(cal["age"]) + delta
			cal["age"] = next_age
			active = true
			if next_age >= float(cal["duration"]):
				_calibrations.remove_at(i)
	for i in range(_extractions.size() - 1, -1, -1):
		var ext: Dictionary = _extractions[i]
		var next_age: float = float(ext["age"]) + delta
		ext["age"] = next_age
		active = true
		if next_age >= float(ext["duration"]):
			_extractions.remove_at(i)
	for i in range(_flight_traces.size() - 1, -1, -1):
		var tr: Dictionary = _flight_traces[i]
		active = true
		if bool(tr["settling"]):
			var tsa: float = float(tr["settle_age"]) + delta / .20
			if tsa >= 1.:
				_flight_traces.remove_at(i)
			else:
				tr["settle_age"] = tsa
		else:
			var tel: float = float(tr["elapsed"]) + delta
			var tdur: float = maxf(.01, float(tr["duration"]))
			tr["elapsed"] = tel
			tr["t"] = clampf(tel / tdur, 0., 1.)
			if tel >= tdur:
				tr["t"] = 1.
				tr["settling"] = true
	if not _swap_hud.is_empty():
		active = true
		if bool(_swap_hud.get("settling", false)):
			var sa: float = float(_swap_hud["settle_age"]) + delta / .24
			if sa >= 1.:
				_swap_hud.clear()
			else:
				_swap_hud["settle_age"] = sa
		else:
			var sel: float = float(_swap_hud.get("elapsed", 0.)) + delta
			var sdur: float = maxf(.01, float(_swap_hud.get("duration", .34)))
			_swap_hud["elapsed"] = sel
			_swap_hud["t"] = clampf(sel / sdur, 0., 1.)
			if sel >= sdur:
				_swap_hud["t"] = 1.
				_swap_hud["settling"] = true
	return active


func _project_world(world_pos: Vector3) -> Vector2:
	if not arena or not arena.camera or arena.camera.is_position_behind(world_pos):
		return Vector2.INF
	return get_global_transform().affine_inverse() * arena.world_unit_to_screen(world_pos)


func _project_board(local_pos: Vector3) -> Vector2:
	if not arena or not arena.board:
		return Vector2.INF
	var w := arena.board.to_global(local_pos) if arena.board.is_inside_tree() else arena.board.position + local_pos
	return _project_world(w)


func _project_cell_quad(cell: Vector2i, inset := 0.) -> PackedVector2Array:
	var pts := PackedVector2Array()
	if not arena or not arena.board or cell.x < 0 or cell.x >= EveBoard.ROWS or cell.y < 0 or cell.y >= EveBoard.COLS:
		return pts
	var pad := inset * arena.board.cell
	var x0 := arena.board.col_x0(cell.y) + pad
	var x1 := arena.board.col_x1(cell.y) - pad
	var z0 := arena.board.row_z0(cell.x) + pad
	var z1 := arena.board.row_z1(cell.x) - pad
	for corner: Vector3 in [Vector3(x0, 0., z0), Vector3(x1, 0., z0), Vector3(x1, 0., z1), Vector3(x0, 0., z1)]:
		var p := _project_board(corner)
		if not p.is_finite():
			return PackedVector2Array()
		pts.append(p)
	return pts


func _draw_projected_brackets(quad: PackedVector2Array, arm_frac: float, ink: Color,
		width := 1.1, _nodes := false) -> void:
	if quad.size() != 4:
		return
	var w := minf(width, 1.25)
	for i in 4:
		var prev_pt := quad[(i + 3) % 4]
		var curr_pt := quad[i]
		var next_pt := quad[(i + 1) % 4]
		var a := curr_pt.lerp(prev_pt, arm_frac)
		var b := curr_pt.lerp(next_pt, arm_frac)
		draw_polyline(PackedVector2Array([a, curr_pt, b]), ink, w, true)


func _focus(idx: int) -> void:
	_pointed = idx
	mouse_default_cursor_shape = CURSOR_POINTING_HAND if idx >= 0 else CURSOR_ARROW
	if not game.fighting:
		queue_redraw()


func _bounds(idx: int, hostile: bool) -> Rect2:
	var ship := hostiles[idx] if hostile else allies[idx]
	var visual := arena.get_ship_visual(ship.id) as EveShipVisual
	return get_global_transform().affine_inverse() * visual.hud_screen_bounds(arena.camera)


func _pick(pos: Vector2) -> EveShip:
	var nearest := INF
	var target: EveShip
	var hud := arena.unit_hud
	var pixel := get_global_transform() * pos
	var hud_pixel := pixel / hud.scale
	var reuse := hud.bounds_current()
	for i in allies.size() + hostiles.size():
		var ship := allies[i] if i < allies.size() else hostiles[i - allies.size()]
		if not ship.alive:
			continue
		var visual := arena.get_ship_visual(ship.id) as EveShipVisual
		if not visual or not visual.is_visible_in_tree() or arena.camera.is_position_behind(visual.global_position):
			continue
		var rect := hud.pick_bounds(visual, reuse).grow(9)
		var distance := rect.get_center().distance_squared_to(pixel)
		if distance < nearest and (rect.has_point(pixel) or (hud.rows.has(ship.id) and hud.rows[ship.id].bar_rect.has_point(hud_pixel))):
			nearest = distance
			target = ship
	if target == null and not game.fighting and not _flights.is_empty():
		var rc := arena.screen_to_cell(pixel)
		if rc.x >= 0:
			for i in allies.size():
				if i < game._units.size() and game._units[i].cell == rc and _flights.has(allies[i].id):
					return allies[i]
	return target


# A world-space disc stays circular on the deployment plane under orbit/zoom.
# Crisp 1px cold silver-ice perimeter line — zero radar sweep wedge, zero dial clutter, zero wave bloom.
func _range_disc() -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 2.12
	mesh.mesh = plane
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform float radius = 1.0;
uniform float landing = -1.0;
uniform bool denied = false;
void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * 1.06;
	float r = length(p) / max(radius, 0.001);
	float px = max(fwidth(r), 0.0001);
	if (landing >= 0.0) {
		float u = clamp(landing, 0.0, 1.0);
		float inv_u = 1.0 - u;
		float ease_u = 1.0 - inv_u * inv_u * inv_u * inv_u * inv_u;
		float clamp_r = mix(0.66, 0.50, ease_u);
		float line = 1.0 - smoothstep(0.0, 1.2 * px, abs(r - clamp_r));
		float env = 1.0 - smoothstep(0.06, 1.0, u);
		ALBEDO = denied ? vec3(0.52, 0.14, 0.18) : vec3(0.38, 0.53, 0.65);
		ALPHA = env * line * 0.34;
	} else {
		float inside = 1.0 - smoothstep(1.0 - px, 1.0 + px, r);
		float rim = 1.0 - smoothstep(0.15, 1.2, abs(r - 1.0) / px);
		float ang = (dot(p, p) > 0.00000001) ? atan(p.y, p.x) : 0.0;
		float bearing = (1.0 - smoothstep(0.0, 0.038, abs(sin(ang * 2.0))))
				* smoothstep(0.935, 0.948, r) * (1.0 - smoothstep(0.995, 1.005, r)) * 0.85;
		float stroke = max(rim, bearing);
		ALBEDO = mix(vec3(0.006, 0.012, 0.020), vec3(0.40, 0.56, 0.69), clamp(stroke, 0.0, 1.0));
		ALPHA = inside * 0.008 + stroke * 0.38;
	}
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	material.render_priority = 2
	mesh.material_override = material
	mesh.hide()
	return mesh


func _preview_cell(cell: Vector2i, reach: float, vacancies_only: bool) -> void:
	if cell != _preview_rc:
		_preview_rc = cell
		_cell_lock_age = 0.
	var full: bool = vacancies_only and allies.size() >= game._cap()
	_legal = arena.board.is_mine_zone(cell.x) and not full and (
			not vacancies_only or (_occupied[cell.x] & (1 << cell.y)) == 0)
	arena.board.preview_placement(cell, vacancies_only, full, _legal)
	if not _legal:
		_range.hide()
		return
	if not _range.visible:
		_range.position = arena.board.advance_magnet(0.) + Vector3.UP * .06
		_range_age = 0.
		_expand_range()
	_range.scale = Vector3.ONE * arena.board.cell * reach
	_range.show()


func _expand_range() -> void:
	_range.material_override.set_shader_parameter("radius", 1. - .76 * pow(1. - _range_age, 5.))


func _settle(ship: EveShip, cell: Vector2i, from_hand := false, offset := Vector3.ZERO) -> void:
	var visual := arena.get_ship_visual(ship.id) as EveShipVisual
	var delay := visual.settle_formation(from_hand, offset / arena.board.cell)
	_land(cell, false, delay)


func _land(cell: Vector2i, denied := false, delay := 0.) -> void:
	# Reuse the calibrated ground plane, with an independent clock for each drop.
	var ripple := MeshInstance3D.new()
	ripple.mesh = _range.mesh
	ripple.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := _range.material_override.duplicate() as ShaderMaterial
	mat.set_shader_parameter("radius", 1.)
	mat.set_shader_parameter("landing", 0.)
	mat.set_shader_parameter("denied", denied)
	ripple.material_override = mat
	ripple.position = arena.board.cell_center(cell.x, cell.y) + Vector3.UP*.08
	ripple.scale = Vector3.ONE * arena.board.cell * 1.3
	_landings.add_child(ripple)
	var wave := ripple.create_tween().set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	if delay > 0.:
		ripple.hide()
		wave.tween_callback(ripple.show).set_delay(delay)
	wave.tween_property(mat, "shader_parameter/landing", 1., .34 if denied else .56)
	wave.tween_callback(ripple.queue_free)
	_calibrations.append({
		"cell": cell,
		"denied": denied,
		"delay": delay,
		"age": 0.,
		"duration": .36 if denied else .42,
	})
	queue_redraw()


func _clear_placement() -> void:
	_finish_swap()
	_calibrations.clear()
	_extractions.clear()
	for ripple in _landings.get_children():
		ripple.queue_free()


func _finish_swap() -> void:
	_swap_hud.clear()
	_flight_traces.clear()
	if _swap and _swap.is_running():
		_swap.kill()
	for raw_id in _flights.keys():
		var fid := int(raw_id)
		var vis := arena.get_ship_visual(fid) as EveShipVisual
		if vis:
			_reset_flight_pose(vis)
	_flights.clear()


func _cancel_flight(ship_id: int) -> void:
	if not _flights.has(ship_id):
		return
	var vis := arena.get_ship_visual(ship_id) as EveShipVisual
	if vis:
		_reset_flight_pose(vis)
	_flights.erase(ship_id)


func _reset_flight_pose(visual: EveShipVisual) -> void:
	if not visual:
		return
	if visual.hull_root:
		visual.hull_root.position = Vector3.ZERO
		visual.hull_root.quaternion = visual._rest_rotation
	if visual.team_ring:
		visual.team_ring.position = Vector3.ZERO
		visual.team_ring.quaternion = Quaternion.IDENTITY
	_clear_flight_motion(visual)
	if visual._engine:
		visual._sync_engine(.73 + .21 * sin(visual._breath))


func _clear_flight_motion(visual: EveShipVisual) -> void:
	visual._lift = 0.
	visual._drop_height = 0.
	visual._travel = Vector3.ZERO
	visual._travel_time = 0.
	visual._landing_age = 1.


func _cell_world(rc: Vector2i) -> Vector3:
	return arena.board_cell_to_meters(rc.x, rc.y) / maxf(1., arena.world_unit_in_meters)


func _sample_hull_flight_start(ship_id: int, fallback_cell: Vector2i) -> Dictionary:
	if _flights.has(ship_id):
		var active: Dictionary = _flights[ship_id]
		return {
			"pos": active["current_pos"],
			"yaw": wrapf(float(active["current_yaw"]), -PI, PI),
			"bank": float(active["current_bank"]),
		}
	var vis := arena.get_ship_visual(ship_id) as EveShipVisual
	var base := _cell_world(fallback_cell)
	var y_now := base.y
	if vis and vis.hull_root:
		var gp: Vector3 = vis.hull_root.global_position if vis.hull_root.is_inside_tree() \
				else (vis.position + vis.quaternion * vis.hull_root.position)
		base.x = gp.x
		base.z = gp.z
		y_now = gp.y
	return {
		"pos": Vector3(base.x, y_now, base.z),
		"yaw": 0.,
		"bank": 0.,
	}


func _launch_single_cruise(ally_idx: int, start_snap: Dictionary, src_cell: Vector2i, dst_cell: Vector2i) -> void:
	if ally_idx < 0 or ally_idx >= allies.size():
		return
	var ship_id := allies[ally_idx].id
	var duration := _start_cruise_flight(ship_id, start_snap, dst_cell, 0., -1.)
	if duration <= 0.:
		return
	var src_p: Vector3 = start_snap["pos"]
	var dst_p := _cell_world(dst_cell)
	_flight_traces.append({
		"src_cell": src_cell,
		"dst_cell": dst_cell,
		"src_xz": Vector3(src_p.x, 0., src_p.z),
		"dst_xz": Vector3(dst_p.x, 0., dst_p.z),
		"duration": duration,
		"elapsed": 0.,
		"t": 0.,
		"settling": false,
		"settle_age": 0.,
	})
	queue_redraw()


func _launch_swap_cruise(first: int, second: int, snap_a: Dictionary, snap_b: Dictionary) -> void:
	if first < 0 or first >= allies.size() or second < 0 or second >= allies.size():
		return
	var cell_dst_a: Vector2i = game._units[first].cell
	var cell_dst_b: Vector2i = game._units[second].cell
	var world_dst_a := _cell_world(cell_dst_a)
	var world_dst_b := _cell_world(cell_dst_b)
	var c_len := maxf(.001, arena.board.cell)
	var span := Vector2(world_dst_a.x - world_dst_b.x, world_dst_a.z - world_dst_b.z).length()
	var duration := clampf(.285 + .016 * (span / c_len), .30, .41)
	var clearance := clampf(minf(.44 * c_len, .34 * span), .28 * c_len, .50 * c_len)
	_start_cruise_flight(allies[first].id, snap_a, cell_dst_a, clearance, duration)
	_start_cruise_flight(allies[second].id, snap_b, cell_dst_b, clearance, duration)
	var pos_a: Vector3 = snap_a["pos"]
	var pos_b: Vector3 = snap_b["pos"]
	var src_a := Vector3(pos_a.x, 0., pos_a.z)
	var src_b := Vector3(pos_b.x, 0., pos_b.z)
	var dst_a := Vector3(world_dst_a.x, 0., world_dst_a.z)
	var dst_b := Vector3(world_dst_b.x, 0., world_dst_b.z)
	var dir_a := (dst_a - src_a).normalized()
	var dir_b := (dst_b - src_b).normalized()
	_swap_hud = {
		"cell_a": cell_dst_a,
		"cell_b": cell_dst_b,
		"src_a": src_a,
		"dst_a": dst_a,
		"src_b": src_b,
		"dst_b": dst_b,
		"side_a": dir_a.cross(Vector3.UP).normalized() * clearance,
		"side_b": dir_b.cross(Vector3.UP).normalized() * clearance,
		"duration": duration,
		"elapsed": 0.,
		"t": 0.,
		"settling": false,
		"settle_age": 0.,
	}
	queue_redraw()


func _start_cruise_flight(ship_id: int, start_snap: Dictionary, dst_cell: Vector2i,
		lateral_clearance: float, shared_duration: float) -> float:
	var visual := arena.get_ship_visual(ship_id) as EveShipVisual
	if not visual:
		return 0.
	var dst_pos: Vector3 = visual.global_position if visual.is_inside_tree() else visual.position
	var src_pos: Vector3 = start_snap["pos"]
	var src_xz := Vector3(src_pos.x, 0., src_pos.z)
	var dst_xz := Vector3(dst_pos.x, 0., dst_pos.z)
	var delta_xz := dst_xz - src_xz
	var dist := delta_xz.length()
	if dist < .05:
		_flights.erase(ship_id)
		_reset_flight_pose(visual)
		_land(dst_cell, false, 0.)
		return 0.
	var c_len := maxf(.001, arena.board.cell)
	var duration := shared_duration if shared_duration > 0. else clampf(.285 + .016 * (dist / c_len), .30, .41)
	var dir_xz := delta_xz / dist
	var starboard := dir_xz.cross(Vector3.UP).normalized()
	# Allied rest attitude has world bow = Vector3.FORWARD (0, 0, -1).
	# Rotating (0, 0, -1) by yaw around Vector3.UP produces (-sin(yaw), 0, -cos(yaw)).
	var base_travel_yaw := atan2(-dir_xz.x, -dir_xz.z)
	if absf(dir_xz.x) < .015 and dir_xz.z > 0.:
		base_travel_yaw = -PI if src_pos.x <= 0. else PI
	var start_yaw := float(start_snap.get("yaw", 0.))
	var start_bank := float(start_snap.get("bank", 0.))
	var turn_in := wrapf(base_travel_yaw - start_yaw, -PI, PI)
	if absf(absf(turn_in) - PI) < .02:
		turn_in = -PI if src_pos.x <= 0. else PI
	var nom_cruise_yaw := start_yaw + turn_in
	var turn_out := wrapf(0. - nom_cruise_yaw, -PI, PI)
	if absf(absf(turn_out) - PI) < .02:
		turn_out = (-1. if turn_in >= 0. else 1.) * PI
	var end_yaw := nom_cruise_yaw + turn_out
	var peel_angle := atan2(lateral_clearance * PI * .52, dist) if lateral_clearance > .001 else 0.
	var eff_turn_in := turn_in - peel_angle
	var mag_in := clampf(absf(eff_turn_in) / (PI * .52), 0., 1.)
	var peak_bank_in := -signf(eff_turn_in) * deg_to_rad(lerpf(10., 15.5, mag_in)) * smoothstep(0., .16, mag_in)
	var mag_out := clampf(absf(turn_out) / (PI * .55), 0., 1.)
	var peak_bank_out := -signf(turn_out) * deg_to_rad(lerpf(6., 10.5, mag_out)) * smoothstep(0., .18, mag_out)
	var flight := {
		"src_xz": src_xz,
		"dst_xz": dst_xz,
		"delta_xz": delta_xz,
		"starboard": starboard,
		"clearance": lateral_clearance,
		"start_y": src_pos.y,
		"dst_y": dst_pos.y,
		"cruise_y": dst_pos.y + .024 * c_len,
		"start_yaw": start_yaw,
		"base_travel_yaw": base_travel_yaw,
		"nom_cruise_yaw": nom_cruise_yaw,
		"end_yaw": end_yaw,
		"start_bank": start_bank,
		"peak_bank_in": peak_bank_in,
		"peak_bank_out": peak_bank_out,
		"duration": duration,
		"elapsed": 0.,
		"current_pos": src_pos,
		"current_yaw": start_yaw,
		"current_bank": start_bank,
	}
	_flights[ship_id] = flight
	_apply_flight_pose(visual, flight, 0., false, false)
	_land(dst_cell, false, duration * .66)
	return duration


func _tick_flights(delta: float) -> bool:
	if _flights.is_empty():
		return false
	for raw_id in _flights.keys():
		var fid := int(raw_id)
		var flight: Dictionary = _flights[fid]
		var next_el := float(flight["elapsed"]) + delta
		var dur := maxf(.01, float(flight["duration"]))
		if next_el >= dur:
			var vis := arena.get_ship_visual(fid) as EveShipVisual
			if vis:
				_reset_flight_pose(vis)
			_flights.erase(fid)
		else:
			flight["elapsed"] = next_el
	return true


func _apply_flight_pose(visual: EveShipVisual, flight: Dictionary, delta: float,
		picked: bool, focused: bool) -> void:
	if not visual or not visual.hull_root:
		return
	var id := visual.ship.id
	if delta > 0.:
		visual._breath = fposmod(visual._breath + delta * (1.18 + .06 * (id % 7)), TAU)
		visual._attention = move_toward(visual._attention, float(focused or picked), delta * 7.)
	var c_len := maxf(.001, arena.board.cell)
	var dur := maxf(.01, float(flight["duration"]))
	var t := clampf(float(flight["elapsed"]) / dur, 0., 1.)

	# Asymmetric cubic/quintic S-curve: RCS bow turn spools first, then main level cruise, then retro-brake.
	var x_m := pow(t, 1.15)
	var s3 := x_m * x_m * (3. - 2. * x_m)
	var s5 := x_m * x_m * x_m * (x_m * (x_m * 6. - 15.) + 10.)
	var u_pos := lerpf(s3, s5, .55)

	var src_xz: Vector3 = flight["src_xz"]
	var dst_xz: Vector3 = flight["dst_xz"]
	var starboard: Vector3 = flight["starboard"]
	var clr := float(flight["clearance"])
	var world_xz := src_xz.lerp(dst_xz, u_pos) + starboard * (clr * sin(PI * u_pos))

	# Level horizontal flight deck (zero chess-knight parabolic jump).
	var idle_alt := .013 * sin(visual._breath) * c_len
	var idle_pitch := .009 * cos(visual._breath)
	var y_trim := lerpf(float(flight["start_y"]), float(flight["cruise_y"]), smoothstep(0., .26, t))
	var world_y := lerpf(y_trim, float(flight["dst_y"]) + idle_alt, smoothstep(.74, 1., t))
	var world_pos := Vector3(world_xz.x, world_y, world_xz.z)

	# 3-phase overlapping attitude kinematics: Phase A turn-in -> Phase B cruise -> Phase C combat heading align.
	var p_a := clampf(t / .28, 0., 1.)
	var u_turn := smoothstep(0., 1., 1. - pow(1. - p_a, 2.2))
	var p_c := clampf((t - .68) / .32, 0., 1.)
	var u_align := p_c * p_c * p_c * (p_c * (p_c * 6. - 15.) + 10.)

	var lane_yaw := 0.
	if clr > .001:
		var delta_xz: Vector3 = flight["delta_xz"]
		var tang := delta_xz + starboard * (clr * PI * .52 * cos(PI * u_pos))
		if tang.length_squared() > 1e-6:
			lane_yaw = wrapf(atan2(-tang.x, -tang.z) - float(flight["base_travel_yaw"]), -PI, PI)

	var start_yaw := float(flight["start_yaw"])
	var nom_cruise := float(flight["nom_cruise_yaw"])
	var cruise_yaw := nom_cruise + lane_yaw * u_turn * (1. - u_align)
	var heading_ab := lerpf(start_yaw, cruise_yaw, u_turn)
	var yaw := lerpf(heading_ab, float(flight["end_yaw"]), u_align)

	var env_in := sin(PI * pow(clampf(t / .58, 0., 1.), .72))
	var env_out := sin(PI * p_c) * (1. - .35 * p_c)
	var res_bank := float(flight["start_bank"]) * (1. - smoothstep(0., .22, t))
	var bank := res_bank + float(flight["peak_bank_in"]) * env_in * (1. - u_align) + float(flight["peak_bank_out"]) * env_out

	var burn_pitch := -.015 * sin(PI * clampf(t / .55, 0., 1.)) + .020 * sin(PI * clampf((t - .58) / .42, 0., 1.))
	var pitch := lerpf(burn_pitch, idle_pitch, u_align)

	flight["current_pos"] = world_pos
	flight["current_yaw"] = yaw
	flight["current_bank"] = bank

	var anchor_pos: Vector3 = visual.global_position if visual.is_inside_tree() else visual.position
	var world_offset := world_pos - anchor_pos
	var q_vis: Quaternion = visual.quaternion.normalized() if visual.quaternion.length_squared() > .5 else Quaternion.IDENTITY
	var q_vis_inv := q_vis.inverse()
	var q_yaw := Quaternion(Vector3.UP, yaw)
	var q_bank := Quaternion(Vector3.FORWARD, bank)
	var q_pitch := Quaternion(Vector3.RIGHT, pitch)
	var q_world := (q_yaw * q_bank * q_pitch).normalized()

	visual.hull_root.position = q_vis_inv * world_offset
	visual.hull_root.quaternion = (q_vis_inv * q_world * q_vis * visual._rest_rotation).normalized()

	if visual.team_ring:
		var ground_off := Vector3(world_offset.x, 0., world_offset.z)
		visual.team_ring.position = q_vis_inv * ground_off
		visual.team_ring.quaternion = (q_vis_inv * q_yaw * q_vis).normalized()
		var ring_mat := visual.team_ring.material_override as ShaderMaterial
		if ring_mat:
			var dock_pulse := exp(-pow((t - .86) / .10, 2.)) * .72
			ring_mat.set_shader_parameter("attention", maxf(dock_pulse, visual._attention))

	if visual._engine:
		var burn := sin(PI * pow(clampf(t / .88, 0., 1.), .68))
		visual._sync_engine(.73 + .21 * sin(visual._breath) + 1.12 * burn)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if _held >= 0 or _dragging or _preview >= 0:
			cancel_drag()


func cancel_drag() -> void:
	accessibility_description = ""
	_equip_checks.clear()
	game._deck.cancel_sale()
	_preview = -1
	_preview_rc = Vector2i(-1, -1)
	_cell_lock_age = 1.
	_selling_preview = false
	_match = -1
	_target_ally = -1
	_range.hide()
	_pressed_ship = null
	_start = Vector2.INF
	_held = -1
	_dragging = false
	_legal = false
	arena.board.clear_highlight()
	arena.orion_cam.end_drag()
	_focus(-1)


func _input(event: InputEvent) -> void:
	var cancel: bool = event.is_action_pressed("ui_cancel") or (
			event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT)
	if not cancel or HUD.modal_blocks_input(game, self):
		return
	if _held >= 0 or _preview >= 0 or not _equip_checks.is_empty() or game._deck.sale_zone.visible or game._armed_hand_index >= 0:
		game.cancel_card_target()
		cancel_drag()
		EveUiAudio.play("ui.cancel")
		get_viewport().set_input_as_handled()


var _target_ally := -1


func _pick_ally_near(local_pos: Vector2, radius := 82.) -> int:
	var direct := _pick(local_pos)
	if direct:
		return allies.find(direct)
	var screen_pt := get_global_transform() * local_pos
	var best := -1
	var best_d := radius
	for i in allies.size():
		var visual := arena.get_ship_visual(allies[i].id) as EveShipVisual
		if i >= game._units.size() or not allies[i].alive or not is_instance_valid(visual) or not visual.is_visible_in_tree() or arena.camera.is_position_behind(visual.global_position):
			continue
		var bounds := visual.hud_screen_bounds(arena.camera)
		if bounds.grow(18.).has_point(screen_pt):
			var d := bounds.get_center().distance_to(screen_pt)
			if d < best_d:
				best_d = d
				best = i
	return best


func _finish_sale_drop(index: int, from_hand: bool, point: Vector2) -> void:
	var deck = game._deck
	if not deck.sale_ready():
		var reason: String = deck._sale_reason
		cancel_drag()
		if not reason.is_empty():
			game._reject(reason)
		return
	if from_hand:
		deck.stage_hand_salvage(index, point)
	else:
		_cancel_flight(allies[index].id)
		_extractions.append({"cell":game._units[index].cell, "age":0., "duration":.38})
		deck.stage_board_salvage(index, point)
	cancel_drag()
	game.salvage(index, from_hand)


func drag_from_hand(index: int, point: Vector2, released: bool, origin: Vector2) -> void:
	if game.fighting or game._desk or _exchange:
		return
	var cards: Array = game.hand_cards()
	if index < 0 or index >= cards.size():
		cancel_drag()
		return
	var card: Dictionary = cards[index]
	var kind := str(card.get("card_kind", "ship"))
	var selling: bool = game._deck.show_sale(card, point, origin)
	_cursor = get_global_transform().affine_inverse() * point
	var on_field: bool = _cursor.y < game._deck.position.y + game._deck.DOCK.position.y
	var cell := arena.screen_to_cell(point)
	accessibility_description = ""
	_equip_checks.clear()
	if kind != "ship":
		if kind == "equip":
			for unit in game._units:
				_equip_checks.append(game._match.equipment_target_info(unit, card))
			for obstacle: Rect2 in game._collect_ui_occluders(game._telemetry_ui, false, true):
				if obstacle.has_point(point):
					on_field = false
					break
		var ally_hit := _pick_ally_near(_cursor) if on_field else -1
		_target_ally = ally_hit
		_focus(allies[ally_hit].id if ally_hit >= 0 else -1)
		if ally_hit >= 0 and ally_hit < _equip_checks.size():
			accessibility_description = str(_equip_checks[ally_hit].get("reason", ""))
		if released:
			cancel_drag()
			if on_field:
				game.play_hand_card(index, cell, ally_hit, point)
			else:
				EveUiAudio.play("ui.cancel")
			return
		_selling_preview = false
		_preview = index if on_field else -1
		_match = -1
		_preview_rc = Vector2i(-1, -1)
		_range.hide()
		arena.board.clear_highlight()
		queue_redraw()
		return
	_target_ally = -1
	if released:
		if selling:
			_finish_sale_drop(index, true, point)
			return
		cancel_drag()
		if on_field:
			if game.deployed(card.id):
				game.play_hand_card(index, Vector2i(-1, -1), -1, point)
			elif cell.x >= 0:
				game.play_hand_card(index, cell, -1, point)
			else:
				EveUiAudio.play("fleet.invalid")
		else:
			EveUiAudio.play("ui.cancel")
		return
	_selling_preview = selling
	_preview = index if on_field else -1
	_match = -1
	if _preview >= 0 and not selling:
		_match = game._units.find_custom(func(unit): return unit.id == card.id)
		_preview_cell(cell, int(card.get("range", 1)), _match < 0)
	else:
		_preview_rc = Vector2i(-1, -1)
		_range.hide()
		arena.board.clear_highlight()
	queue_redraw()


func _play_armed_cell(pos: Vector2) -> bool:
	var card: Dictionary = game._armed_hand_ref
	if card.get("id") not in game.CELL_TACTICS:
		return false
	var point := get_global_transform() * pos
	var cell := arena.screen_to_cell(point)
	if cell.x < 0:
		return false
	var index: int = game._ref_index(game.hand_cards(), card)
	if index < 0:
		game.cancel_card_target()
		return false
	_start = Vector2.INF
	_pressed_ship = null
	game.play_hand_card(index, cell, -1, point)
	return true


func _gui_input(event: InputEvent) -> void:
	if _exchange or not (event is InputEventMouse or event is InputEventScreenTouch):
		return
	var touch := event is InputEventScreenTouch
	if touch and (event.index != 0 or not event.pressed):
		return
	if (touch or event is InputEventMouseButton) and HUD.modal_blocks_input(game, self):
		if _start.is_finite():
			cancel_drag()
		return
	var pos: Vector2 = event.position
	var left: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT
	if (touch or (left and event.pressed)) and _held < 0 and not game.fighting:
		# GUI dispatch has already excluded cards, buttons and modal backdrops.
		if game._deck.shop_open and _pick(pos) == null:
			game._deck.close_shop_on_blank_press()
		if _play_armed_cell(pos):
			accept_event()
			return
	if touch:
		# Camera and ship gestures use Godot's emulated mouse stream.
		return
	if left and event.pressed and event.double_click:
		cancel_drag()
		frame_view()
		return
	if _held >= 0:
		_move_ally(pos, left and not event.pressed)
		return
	if left and not event.pressed:
		# Let a genuine orbit finish without changing the inspector.
		if not arena.handle_camera_input(event) and pos.distance_to(_start) <= DRAG_DISTANCE:
			game._inspector.inspect(_pressed_ship)
		_start = Vector2.INF
		_pressed_ship = null
		return
	var ship := _pick(pos)
	var id := ship.id if ship else -1
	if id != _pointed:
		_focus(id)
	if event is InputEventMouseButton and event.pressed:
		var ally := allies.find(ship) if ship and not game.fighting else -1
		if event.button_index == MOUSE_BUTTON_RIGHT and ally >= 0:
			game._deck.stage_board_salvage(ally, get_global_transform() * pos)
			game.salvage(ally, false)
			accept_event()
			return
		if event.button_index == MOUSE_BUTTON_RIGHT:
			cancel_drag()
			if is_instance_valid(_probes) and _probes.command_ally_to_screen(get_global_transform() * pos):
				if is_instance_valid(game.get("_commander_hud")) and game._commander_hud.has_method("react"):
					game._commander_hud.react("order")
				accept_event()
				return
		if left:
			if ally >= 0 and game.has_method("try_apply_tactical_target") and game.try_apply_tactical_target(ally):
				_start = Vector2.INF
				_pressed_ship = null
				accept_event()
				return
			_start = pos
			_pressed_ship = ship
			if ally >= 0:
				_held = ally
				return
	if arena.handle_camera_input(event) and _push_age < PUSH_TIME:
		# A click inside the drag dead zone still belongs to the inspector.
		var orbit := arena.orion_cam as EveOrbitCamera
		if not is_nan(orbit.get_target_yaw()) or not is_nan(orbit.get_target_pitch()) \
				or (event is InputEventMouseButton and event.button_index != MOUSE_BUTTON_LEFT):
			_push_age = PUSH_TIME


func _move_ally(pos: Vector2, released: bool) -> void:
	if _held < 0 or _held >= game._units.size() or _held >= allies.size():
		cancel_drag()
		return
	var point := get_global_transform() * pos
	var cell := arena.screen_to_cell(point)
	_dragging = _dragging or pos.distance_to(_start) > DRAG_DISTANCE
	if _dragging:
		accessibility_description = ""
		_cursor = pos
		queue_redraw()
		if game._deck.show_sale(game._units[_held], point, get_global_transform() * _start):
			_selling_preview = true
			_preview_rc = Vector2i(-1, -1)
			_range.hide()
			arena.board.clear_highlight()
			if released:
				_finish_sale_drop(_held, false, point)
			return
		_selling_preview = false
		_preview_cell(cell, game._units[_held].range, false)
	if not released:
		return
	if not _dragging:
		game._inspector.inspect(allies[_held])
	elif arena.board.is_mine_zone(cell.x):
		var held_idx := _held
		var unit: Dictionary = game._units[held_idx]
		var old_cell: Vector2i = unit.cell
		var other: int = game._units.find_custom(func(u): return u.cell == cell)
		if other == held_idx:
			EveUiAudio.play("ui.cancel")
			stage()
			if not _flights.has(allies[held_idx].id):
				_settle(allies[held_idx], cell, false, Vector3.ZERO)
		elif other >= 0:
			var id_a := allies[held_idx].id
			var id_b := allies[other].id
			var snap_a := _sample_hull_flight_start(id_a, old_cell)
			var snap_b := _sample_hull_flight_start(id_b, cell)
			game._units[other].cell = old_cell
			unit.cell = cell
			EveUiAudio.play("fleet.swap")
			stage()
			_launch_swap_cruise(held_idx, other, snap_a, snap_b)
		else:
			var moved_id := allies[held_idx].id
			var snap_m := _sample_hull_flight_start(moved_id, old_cell)
			unit.cell = cell
			EveUiAudio.play("fleet.move")
			stage()
			_launch_single_cruise(held_idx, snap_m, old_cell, cell)
		game._sync_rail()
	elif cell.x >= 0:
		cancel_drag()
		game._reject("仅可在我方区域部署", cell, "fleet.invalid")
		return
	else:
		EveUiAudio.play("ui.cancel")
	cancel_drag()


func reject(message: String, cell := Vector2i(-1, -1)) -> void:
	if cell.x >= 0:
		_land(cell, true)
	if not message.is_empty():
		accessibility_description = message
	_rejection = message
	_warning.start(1.4)
	queue_redraw()


func recall_flash(index: int) -> void:
	_cancel_flight(allies[index].id)
	var visual := arena.get_ship_visual(allies[index].id) as EveShipVisual
	if visual:
		var rc: Vector2i = game._units[index].cell
		LEVEL_FX.recall(_landings, visual, arena.board.cell)
		_land(rc)
		_extractions.append({"cell": rc, "age": 0., "duration": .44})
		queue_redraw()


func probe_screen_point(seat: int) -> Vector2:
	if is_instance_valid(_probes):
		return _probes.probe_screen_point(seat)
	return Vector2(356, 440) if seat == 0 else Vector2(1470, 185)


func impact_probe(seat: int, loss: int) -> void:
	if is_instance_valid(_probes):
		_probes.impact_seat(seat, loss)


func probe_occluder_rects() -> Array[Rect2]:
	if is_instance_valid(_probes):
		return _probes.get_occluder_rects()
	return []


func launch_volley(survivors: Array, destination: Vector2, target_seat := -1) -> void:
	_destination = destination
	_volley_seat = target_seat
	_impact_age = 1.
	_flight = 0.
	_launches.clear()
	for ship: EveShip in survivors:
		var visual := arena.get_ship_visual(ship.id) as EveShipVisual
		var origin := visual.fx_center_world() if visual else arena.vec_to_world(ship.body.position)
		_launches.append(origin)
	queue_redraw()


func clear_volley() -> void:
	_launches.clear()
	_volley_seat = -1
	_impact_age = 1.
	queue_redraw()


func advance_volley(delta: float) -> bool:
	if _volley_seat >= 0 and is_instance_valid(_probes):
		_destination = probe_screen_point(_volley_seat)
	if _launches.is_empty():
		if _impact_age < 1.:
			_impact_age = minf(1., _impact_age+delta/IMPACT_DURATION)
			queue_redraw()
		return false
	_flight += delta
	queue_redraw()
	if _flight < CONTACT:
		return false
	_launches.clear()
	_impact_age = minf(1., (_flight-CONTACT)/IMPACT_DURATION)
	return true


static func _ensure_field_fonts() -> void:
	if not _font_num:
		_font_num = FontVariation.new()
		_font_num.base_font = BOLD
		_font_num.opentype_features = {"tnum": 1, "kern": 0}
		_font_num.spacing_glyph = 1


static func _etch_on(canvas: CanvasItem, font: Font, pos: Vector2, s: String,
		px: int, ink: Color, width := -1.0, align := LEFT) -> void:
	var fs := FONT.s(px)
	var measured := font.get_string_size(s, LEFT, -1, fs).x
	if width > 0. and measured > width:
		fs = maxi(9, floori(fs * width / measured))
	var base := Vector2(roundf(pos.x), roundf(pos.y + (font.get_ascent(fs) - font.get_descent(fs)) * 0.5))
	var etch := Color(0.012, 0.022, 0.038, 0.88 * ink.a)
	canvas.draw_string_outline(font, base + Vector2.DOWN, s, align, width, fs, 2, etch)
	canvas.draw_string(font, base, s, align, width, fs, ink)


func _draw_cad_displacement(from_pt: Vector2, to_pt: Vector2, ink: Color, alpha := .68) -> void:
	var span_v := to_pt - from_pt
	var total := span_v.length()
	if total < 12.:
		return
	var dir := span_v / total
	var n := Vector2(-dir.y, dir.x)
	var c_line := Color(ink.lerp(HOLO_ICE, .24), alpha)
	var c_tick := Color(HOLO_ICE, minf(.90, alpha * 1.18))
	# Origin hollow datum square + perpendicular start/end coordinate ticks.
	draw_rect(Rect2(from_pt - Vector2(2., 2.), Vector2(4., 4.)), c_tick, false, 1.0)
	draw_line(from_pt - n * 4.5, from_pt + n * 4.5, Color(ink, alpha * .75), 1.0, true)
	draw_line(to_pt - n * 4.5, to_pt + n * 4.5, Color(ink, alpha * .75), 1.0, true)
	# Steady precision-spaced architectural dashes (zero looping conduit pulse).
	var cursor_d := 6.
	var end_d := maxf(6., total - 7.)
	var dash_len := 8.
	var gap_len := 5.
	while cursor_d < end_d:
		var seg_end := minf(end_d, cursor_d + dash_len)
		draw_line(from_pt + dir * cursor_d, from_pt + dir * seg_end, c_line, 1.1, true)
		cursor_d += dash_len + gap_len
	# Mid-span range datum tick.
	if total > 44.:
		var mid := from_pt + dir * (total * .5)
		draw_line(mid - n * 3., mid + n * 3., c_tick, 1.0, true)
	# Destination directional miter chevron.
	var tip := to_pt - dir * 2.
	draw_polyline(PackedVector2Array([
		tip - dir * 5. + n * 3.2, tip, tip - dir * 5. - n * 3.2
	]), c_tick, 1.2, true)


func _volley() -> void:
	# EVE Tactical Telemetry Strike Vectors: diamond launch-lock apertures, dual-layer tapered ballistic arcs
	# with perpendicular range-tick notches, and a chamfered octagonal caliper impact shutter.
	var win: bool = is_instance_valid(game._sim) and game._sim.winner_team == 0
	var ink := ACCENT if win else RED
	var tip_ink := HOLO_ICE if win else RED.lerp(HOLO_ICE, .46)
	if _impact_age < 1.:
		var fade_out := 1. - smoothstep(.04, 1., _impact_age)
		var clamp_u := 1. - pow(1. - minf(1., _impact_age * 3.2), 5.)
		var ring_u := 1. - pow(1. - _impact_age, 4.)
		var oct_r := lerpf(42., 33., clamp_u)
		var oct_box := Rect2(_destination - Vector2.ONE * oct_r, Vector2.ONE * (oct_r * 2.))
		var oct_poly := chamfer_path(oct_box, oct_r * .42)
		oct_poly.append(oct_poly[0])
		draw_polyline(oct_poly, Color(ink.lerp(HOLO_ICE, .30), .78 * fade_out), 1.35, true)
		var cal_box := oct_box.grow(5.)
		holo_brackets(self, cal_box, Color(HOLO_ICE if win else ink, .72 * fade_out), 9., false, 1.2, false)
		for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			draw_line(_destination + d * (oct_r + 3.), _destination + d * (oct_r + 11.),
					Color(ink, .54 * fade_out), 1.0, false)
		var wave_r := 33. + 21. * ring_u
		var wave_poly := chamfer_path(Rect2(_destination - Vector2.ONE * wave_r, Vector2.ONE * (wave_r * 2.)), wave_r * .42)
		wave_poly.append(wave_poly[0])
		draw_polyline(wave_poly, Color(ink, .38 * fade_out), 1.0, true)

	for i in _launches.size():
		var delay := .08 + i * .26 / maxi(1, _launches.size() - 1)
		var t := (_flight - delay) / (CONTACT - delay)
		var start := _project_world(_launches[i])
		if not start.is_finite():
			continue
		var control := start.lerp(_destination, .5) + Vector2(-50. + i * 17., -minf(280., start.y * .54) - i * 7.)
		control.x = minf(control.x, 1340. + i * 12.)
		control.y = maxf(control.y, 44.)
		var tangent := start.lerp(control, .63)

		# Precision diamond launch-lock aperture + azimuth tick on each surviving ship.
		var lock_p := clampf(_flight / maxf(.05, delay), 0., 1.)
		var lock_fade := 1. - smoothstep(0., .32, maxf(0., t))
		if lock_fade > .01:
			var ease_lk := 1. - pow(1. - lock_p, 5.)
			var r_lk := lerpf(18., 11., ease_lk)
			var d_pts := PackedVector2Array([
				start + Vector2(0., -r_lk), start + Vector2(r_lk, 0.),
				start + Vector2(0., r_lk), start + Vector2(-r_lk, 0.), start + Vector2(0., -r_lk),
			])
			draw_polyline(d_pts, Color(ink.lerp(HOLO_ICE, .30), .72 * lock_fade), 1.2, true)
			draw_rect(Rect2(start - Vector2(1.5, 1.5), Vector2(3., 3.)),
					Color(HOLO_ICE, .80 * lock_fade), true)
			var az := (tangent - start).normalized()
			if az.is_finite() and az.length_squared() > .1:
				draw_line(start + az * (r_lk + 2.), start + az * (r_lk + 8.),
						Color(HOLO_ICE, .68 * lock_fade), 1.1, true)
		if t <= 0.:
			continue

		# Etched trajectory guide curve + 5 calibrated perpendicular range-tick notches.
		var guide := PackedVector2Array()
		for g in 17:
			var gu := g / 16.
			guide.append(start.bezier_interpolate(tangent, control, _destination, gu * gu * .55 + gu * .45))
		var guide_a := .28 * (1. - smoothstep(.38, 1., t))
		var guide_prog := minf(1., t * 1.55)
		cad_polyline(self, guide, guide_prog, Color(ink.lerp(DIM, .45), guide_a), 1.0, false, false)
		if guide_a > .02:
			for notch_u: float in [.20, .35, .50, .65, .80]:
				if notch_u > guide_prog:
					break
				var bu := notch_u * notch_u * .55 + notch_u * .45
				var bu_next := minf(1., bu + .02)
				var pt_n := start.bezier_interpolate(tangent, control, _destination, bu)
				var pt_f := start.bezier_interpolate(tangent, control, _destination, bu_next)
				var tang_n := (pt_f - pt_n).normalized()
				var perp := Vector2(-tang_n.y, tang_n.x)
				draw_line(pt_n - perp * 3.2, pt_n + perp * 3.2,
						Color(ink.lerp(HOLO_ICE, .35), guide_a * 1.35), 1.0, true)

		# Dual-layer tapered ballistic strike vector (anti-halation sheath + accent body + ice-white high-velocity core).
		var path := PackedVector2Array()
		var sheath_cols := PackedColorArray()
		var body_cols := PackedColorArray()
		var core_path := PackedVector2Array()
		var core_cols := PackedColorArray()
		var entry_a := smoothstep(0., .12, t)
		var tail_span := .28
		for j in 19:
			var f := j / 18.
			var u := lerpf(maxf(0., t - tail_span), t, f)
			var pt := start.bezier_interpolate(tangent, control, _destination, u * u * .55 + u * .45)
			path.append(pt)
			var w_a := (.06 + .86 * f * f) * entry_a
			sheath_cols.append(Color(0.012, 0.024, 0.042, .56 * w_a))
			body_cols.append(Color(ink.lerp(HOLO_ICE, .26 * f), w_a))
			if j >= 10:
				var cf := float(j - 10) / 8.
				core_path.append(pt)
				core_cols.append(Color(HOLO_ICE, (.18 + .76 * cf * cf) * entry_a))
		draw_polyline_colors(path, sheath_cols, 2.8, true)
		draw_polyline_colors(path, body_cols, 1.9, true)
		if core_path.size() >= 2:
			draw_polyline_colors(core_path, core_cols, 1.1, true)

		# Precision concave mitered kinetic dart head + wake cross-tick.
		var tip := path[-1]
		var heading := (tip - path[-2]).angle()
		draw_set_transform(tip, heading)
		solid(self, Vector2.ZERO, [-8.2, -3.0, 6.4, 0., -8.2, 3.0, -4.8, 0.], Color(tip_ink, .94 * entry_a))
		draw_line(Vector2(-4.4, 0.), Vector2(5.6, 0.), Color(HOLO_ICE, .96 * entry_a), 1.1, true)
		draw_line(Vector2(-7.5, -4.2), Vector2(-7.5, 4.2), Color(ink.lerp(HOLO_ICE, .4), .62 * entry_a), 1.0, true)
		draw_set_transform(Vector2.ZERO)


func _draw() -> void:
	var sky := sky_bounds()
	fade(Rect2(sky.position, Vector2(sky.size.x, 148-sky.position.y)), .30, 0.)
	fade(Rect2(1440, sky.position.y, sky.end.x-1440, sky.size.y), 0., .34, true)
	if _controls_t > 0.:
		fade(Rect2(sky.position.x, 940, sky.size.x, sky.end.y-940), 0., .32 * _controls_t)
	if game.fighting:
		if game.result != "":
			_volley()
		return
	_draw_calibrations()
	_draw_extractions()
	_draw_flight_traces()
	_draw_swap_hud()
	if not _warning.is_stopped() and not _rejection.is_empty():
		var elapsed := maxf(0., _warning.wait_time - _warning.time_left)
		var enter_w := 1. - pow(1. - clampf(elapsed / .20, 0., 1.), 5.)
		var exit_w := smoothstep(0., .26, _warning.time_left)
		var a := enter_w * exit_w
		var warning := _cue_rect(Vector2(960., 726. + (1. - enter_w) * 6.), Vector2(36., 32.))
		SC_ICONS.draw_t3(self, Rect2(warning.get_center() - Vector2(11, 11), Vector2(22, 22)), &"warning", Color(RED, a))
	# Carry a cursor proxy so both deployed hulls can start their arcs at their own cells.
	var cards_hand: Array = game.hand_cards()
	if _dragging or (_preview >= 0 and _preview < cards_hand.size()):
		_draw_tactical_preview()


func _motherhive_portrait() -> Texture2D:
	if _motherhive_art != null:
		return _motherhive_art
	_motherhive_art = EveShipArt.portrait(&"drone_nest")
	if _motherhive_art == null and ResourceLoader.exists(MOTHERHIVE_PNG):
		_motherhive_art = load(MOTHERHIVE_PNG) as Texture2D
	# The source PNG can be present before its first import.
	if _motherhive_art == null and FileAccess.file_exists(MOTHERHIVE_PNG):
		var image: Image = Image.load_from_file(MOTHERHIVE_PNG)
		if image != null and not image.is_empty():
			_motherhive_art = ImageTexture.create_from_image(image)
	return _motherhive_art


func _cue_bounds() -> Rect2:
	var extent := size.min(BASE) if size.x > 0. and size.y > 0. else BASE
	return Rect2(Vector2.ZERO, extent).grow(-8.)


func _cue_rect(center: Vector2, extent: Vector2) -> Rect2:
	var safe := _cue_bounds()
	var at := (center - extent * .5).round()
	return Rect2(at.clamp(safe.position, safe.end - extent), extent)


func _target_cue(target: Vector2, action: StringName, state: StringName, ink: Color, count: String) -> void:
	var top := _cue_bounds().position.y
	var center := target - Vector2(0, 44)
	if center.y - 16. < top or _cursor.y < top + 60.:
		center = _cursor + Vector2(0, 44)
	var width := 96. if state == &"lock" else (68. if count.is_empty() else 116.)
	var pill := _cue_rect(center, Vector2(width, 32))
	draw_colored_polygon(chamfer_path(pill, 4.), Color("040912", .88))
	holo_brackets(self, pill, Color(ink, .84), 6., false, 1.1, false)
	SC_ICONS.draw_t3(self, Rect2(pill.position + Vector2(9, 5), Vector2(22, 22)), action, HOLO_ICE)
	var marker := Rect2(pill.position + Vector2(37, 5), Vector2(22, 22))
	if state == &"lock":
		SC_ICONS.draw_t2(self, marker, &"lock", ink)
		SC_ICONS.draw_t3(self, Rect2(pill.position + Vector2(65, 5), Vector2(22, 22)), &"warning", ink)
	else:
		SC_ICONS.draw_t3(self, marker, state, ink)
	if not count.is_empty():
		_etch_on(self, _font_num, pill.position + Vector2(62, 16), count, 13, ink, 46., CENTER)


func _draw_tactical_preview() -> void:
	_ensure_field_fonts()
	var cards_hand: Array = game.hand_cards()
	if _dragging and (_held < 0 or _held >= game._units.size()):
		cancel_drag()
		return
	if not _dragging and (_preview < 0 or _preview >= cards_hand.size()):
		return
	var card: Dictionary = game._units[_held] if _dragging else cards_hand[_preview]
	var kind := str(card.get("card_kind", "ship"))
	if _selling_preview:
		return
	if not _dragging and kind != "ship":
		var accent_c := ACCENT
		var target_pt := _cursor
		var action := &"skill"
		var state := &"check"
		var count := ""
		if kind == "equip":
			action = &"equip_slot"
			state = &"target"
			accent_c = STEEL
			for i in mini(allies.size(), _equip_checks.size()):
				var visual := arena.get_ship_visual(allies[i].id) as EveShipVisual
				if not visual or not allies[i].alive or not visual.is_visible_in_tree() or arena.camera.is_position_behind(visual.global_position):
					continue
				var info := _equip_checks[i]
				var ink_color := (Color("f2cb7a") if info.forge else Color("56dbad")) if info.ok else RED
				var hot := i == _target_ally
				var rect := _bounds(i, false)
				var frame := rect.grow(10. if hot else 5.).intersection(_cue_bounds())
				if frame.size.x >= 24. and frame.size.y >= 24.:
					holo_brackets(self, frame, Color(ink_color, .98 if hot else .52), 12., false, 2.2 if hot else 1.15, false)
				if hot:
					accent_c = ink_color
					target_pt = Vector2(rect.get_center().x, rect.position.y)
					if not info.ok:
						state = &"lock"
					elif info.forge:
						state = &"merge"
						count = "%d/%d" % [info.valid_count, info.total]
					else:
						state = &"check"
		elif _target_ally >= 0 and _target_ally < allies.size():
			var vis := arena.get_ship_visual(allies[_target_ally].id) as EveShipVisual
			if is_instance_valid(vis):
				var b := get_global_transform().affine_inverse() * vis.hud_screen_bounds(arena.camera).get_center()
				target_pt = b
				holo_brackets(self, _cue_rect(b, Vector2(72., 56.)), Color(accent_c, .92), 11., false, 1.35, false)
		elif str(card.get("target_mode", "none")) == "ally_ship":
			accent_c = STEEL
			state = &"target"
		_target_cue(target_pt, action, state, accent_c, count)
		return
	var ink := (AMBER if (_match >= 0 and not _dragging) else ACCENT) if _legal else RED
	var reach_cells := int(card.get("range", 1))
	var cell_2d := Vector2.INF
	if not _selling_preview and _preview_rc.x >= 0:
		# Precision perspective berth caliper + diamond datum cross + coordinate telemetry strip.
		var lock_u := 1. - pow(1. - _cell_lock_age, 4.)
		var quad := _project_cell_quad(_preview_rc, .015)
		if quad.size() == 4:
			var center_q := (quad[0] + quad[1] + quad[2] + quad[3]) * .25
			cell_2d = center_q
			var clamped := PackedVector2Array()
			var offset_px := lerpf(8., 0., lock_u)
			for pt: Vector2 in quad:
				clamped.append(pt + (pt - center_q).normalized() * offset_px)
			_draw_projected_brackets(clamped, .30, Color(ink.lerp(HOLO_ICE, .22), .88), 1.25, false)
			var cell_rad := clampf(quad[0].distance_to(quad[2]) * .28, 16., 40.)
			if not _legal:
				var inner_q := _project_cell_quad(_preview_rc, .26)
				if inner_q.size() == 4:
					draw_line(inner_q[0], inner_q[2], Color(RED, .80), 1.25, true)
					draw_line(inner_q[1], inner_q[3], Color(RED, .80), 1.25, true)
			else:
				var dr := lerpf(11., 6.5, lock_u)
				draw_polyline(PackedVector2Array([
					center_q + Vector2(0., -dr), center_q + Vector2(dr, 0.),
					center_q + Vector2(0., dr), center_q + Vector2(-dr, 0.), center_q + Vector2(0., -dr)
				]), Color(HOLO_ICE, .74 * lock_u), 1.05, true)
				var strip_w := 148.
				var strip_y := minf(734., center_q.y + cell_rad + 8.)
				var strip_r := _cue_rect(Vector2(center_q.x, strip_y + 10.), Vector2(strip_w, 20.))
				var s_poly := chamfer_path(strip_r, 3.5)
				draw_colored_polygon(s_poly, Color(HOLO_GLASS, .42 * lock_u))
				var s_loop := s_poly.duplicate()
				s_loop.append(s_poly[0])
				draw_polyline(s_loop, Color(ink.lerp(HOLO_ICE, .38), .36 * lock_u), 1.0, true)
				draw_rect(Rect2(strip_r.position.x + 1., strip_r.position.y + 4., 1.5, strip_r.size.y - 8.),
						Color(ink, .84 * lock_u), true)
				draw_rect(Rect2(strip_r.end.x - 2.5, strip_r.position.y + 4., 1.5, strip_r.size.y - 8.),
						Color(ink, .84 * lock_u), true)
				var strip_ink := Color(HOLO_ICE, .94 * lock_u)
				SC_ICONS.draw_t3(self, Rect2(strip_r.position + Vector2(8, 1), Vector2(18, 18)), &"target", strip_ink)
				_etch_on(self, _font_num, strip_r.position + Vector2(28, 10),
						"%02d · %02d" % [_preview_rc.x + 1, _preview_rc.y + 1], 11, strip_ink, 58., CENTER)
				SC_ICONS.draw_t3(self, Rect2(strip_r.position + Vector2(94, 1), Vector2(18, 18)), &"range", strip_ink)
				_etch_on(self, _font_num, strip_r.position + Vector2(112, 10), str(reach_cells), 11, strip_ink, 26., CENTER)

		if _dragging and _held >= 0 and _held < game._units.size():
			var orig_rc: Vector2i = game._units[_held].cell
			var orig_quad := _project_cell_quad(orig_rc, .04)
			if orig_quad.size() == 4:
				_draw_projected_brackets(orig_quad, .24, Color(ACCENT, .42), 1.0, false)
			if orig_rc != _preview_rc:
				var orig_2d := _project_board(arena.board.cell_center(orig_rc.x, orig_rc.y) + Vector3.UP * .04)
				var dest_2d := _project_board(arena.board.cell_center(_preview_rc.x, _preview_rc.y) + Vector3.UP * .04)
				if orig_2d.is_finite() and dest_2d.is_finite():
					_draw_cad_displacement(orig_2d, dest_2d, ink, .74)

	# Cold smoked-slate chamfered hull proxy card + 45-deg architectural CAD elbow callout.
	var right_side := _cursor.x < 1420.
	var side_sign := 1. if right_side else -1.
	var above := _cursor.y >= _cue_bounds().position.y + 78.
	var proxy := _cursor + Vector2(side_sign * 112., -46. if above else 46.)
	var tag_box := _cue_rect(proxy, Vector2(164., 64.))
	var anchor := Vector2(tag_box.position.x if right_side else tag_box.end.x, tag_box.get_center().y)
	var aim_pt := cell_2d if cell_2d.is_finite() else _cursor

	# 2-segment architectural elbow leader + precision cursor reticle.
	var dx := anchor.x - aim_pt.x
	var dy := anchor.y - aim_pt.y
	var bend_d := minf(absf(dx) * .45, absf(dy))
	var knee := Vector2(aim_pt.x + signf(dx) * bend_d, aim_pt.y + signf(dy) * bend_d)
	draw_polyline(PackedVector2Array([aim_pt, knee, anchor]), Color(ink.lerp(HOLO_ICE, .25), .48), 1.1, true)
	draw_rect(Rect2(_cursor - Vector2(2.5, 2.5), Vector2(5., 5.)), Color(HOLO_ICE, .82), false, 1.0)
	draw_line(_cursor + Vector2(-6., 0.), _cursor + Vector2(-3., 0.), Color(ink, .68), 1.0, false)
	draw_line(_cursor + Vector2(3., 0.), _cursor + Vector2(6., 0.), Color(ink, .68), 1.0, false)

	holo_glass(self, tag_box, ink, .42, 5., true, .66)
	var key_x := tag_box.position.x + 1. if right_side else tag_box.end.x - 3.
	draw_rect(Rect2(key_x, tag_box.position.y + 7., 2., tag_box.size.y - 14.), Color(ink, .92), true)

	# Left hull portrait well.
	var well := Rect2(tag_box.position.x + 7., tag_box.position.y + 6., 60., 52.)
	draw_rect(well, Color(HOLO_GLASS, .30), true)
	draw_rect(well, Color(0.74, 0.85, 0.94, .14), false, 1.0)
	if SYSTEMS.is_motherhive(card):
		# The simulation hull ID is shared with another ship.
		EveShipArt.draw_portrait(self, well.grow(-2.), _motherhive_portrait(),
				Color.WHITE, EveShipArt.used_rect(&"drone_nest"))
	else:
		portrait(SYSTEMS.hull_id(card), well.grow(-2.))

	# The proxy is a placement cue. Card faces and the ship dossier retain the name.
	var lv := int(card.get("level", 1))
	var tier_n := int(card.get("tier", 1))
	var lv_rank := ADAPTER.LEVEL.tier(lv)
	var lv_col: Color = AMBER if (lv >= ADAPTER.ELITE_LEVEL and lv_rank == 0) else Color(ADAPTER.LEVEL.INK[lv_rank])
	var col_x := well.end.x + 8.
	var col_w := tag_box.end.x - col_x - 8.
	SC_ICONS.draw_t3(self, Rect2(Vector2(col_x, tag_box.position.y + 8.), Vector2(20, 20)), &"level", lv_col)
	_etch_on(self, _font_num, Vector2(col_x + 24., tag_box.position.y + 18.), str(lv), 14, lv_col, col_w - 24., CENTER)
	SC_ICONS.draw_t2(self, Rect2(Vector2(col_x, tag_box.position.y + 34.), Vector2(22, 22)), &"upgrade", STEEL)
	_etch_on(self, _font_num, Vector2(col_x + 24., tag_box.position.y + 45.), str(tier_n), 14, HOLO_ICE, col_w - 24., CENTER)

	if _match >= 0:
		_merge_target(_bounds(_match, false))


func _draw_calibrations() -> void:
	for cal: Dictionary in _calibrations:
		if float(cal["delay"]) > 0.:
			continue
		var cell: Vector2i = cal["cell"]
		var denied: bool = bool(cal["denied"])
		var t := clampf(float(cal["age"]) / maxf(.01, float(cal["duration"])), 0., 1.)
		var fade_c := smoothstep(0., .05, t) * (1. - smoothstep(.24, 1., t))
		var ink := RED if denied else ACCENT
		var clamp_u := 1. - pow(1. - minf(1., t / .24), 4.)
		var quad := _project_cell_quad(cell, .015)
		if quad.size() == 4:
			var center_q := (quad[0] + quad[1] + quad[2] + quad[3]) * .25
			var clamped := PackedVector2Array()
			var offset_px := lerpf(10., 0., clamp_u)
			for pt: Vector2 in quad:
				clamped.append(pt + (pt - center_q).normalized() * offset_px)
			_draw_projected_brackets(clamped, .30, Color(ink, .84 * fade_c), 1.25, false)
			var dr := lerpf(13., 6.5, clamp_u)
			draw_polyline(PackedVector2Array([
				center_q + Vector2(0., -dr), center_q + Vector2(dr, 0.),
				center_q + Vector2(0., dr), center_q + Vector2(-dr, 0.), center_q + Vector2(0., -dr)
			]), Color(ink.lerp(HOLO_ICE, .35), .72 * fade_c), 1.05, true)


func _draw_extractions() -> void:
	for ext: Dictionary in _extractions:
		var cell: Vector2i = ext["cell"]
		var t := clampf(float(ext["age"]) / maxf(.01, float(ext["duration"])), 0., 1.)
		var ease_e := 1. - pow(1. - t, 4.)
		var fade_e := 1. - smoothstep(.10, 1., t)
		var quad := _project_cell_quad(cell, lerpf(.015, .18, ease_e))
		if quad.size() == 4:
			_draw_projected_brackets(quad, .26, Color(ACCENT, .52 * fade_e), 1.0, false)


func _draw_flight_traces() -> void:
	for tr: Dictionary in _flight_traces:
		var t := float(tr["t"])
		var settling := bool(tr["settling"])
		var settle_age := float(tr["settle_age"])
		var env := (1. - smoothstep(0., 1., settle_age)) if settling else smoothstep(0., .12, t + .04)
		if env <= .01:
			continue
		var src_xz: Vector3 = tr["src_xz"]
		var dst_xz: Vector3 = tr["dst_xz"]
		var p0 := _project_world(arena.playfield_lift(src_xz) + Vector3.UP * .04)
		var p1 := _project_world(arena.playfield_lift(dst_xz) + Vector3.UP * .04)
		if not p0.is_finite() or not p1.is_finite() or p0.distance_to(p1) < 10.:
			continue
		var prog := 1. if settling else minf(1., t * 1.18)
		var tail_u := smoothstep(.18, 1., t) * .55 if not settling else (.55 + .35 * settle_age)
		var seg_start := p0.lerp(p1, tail_u)
		var seg_end := p0.lerp(p1, prog)
		if seg_start.distance_to(seg_end) >= 4.:
			cad_polyline(self, PackedVector2Array([seg_start, seg_end]), 1.,
					Color(ACCENT.lerp(HOLO_ICE, .26), .42 * env), 1.05, false, true)
		draw_rect(Rect2(p0 - Vector2(1.5, 1.5), Vector2(3., 3.)),
				Color(ACCENT.lerp(HOLO_ICE, .35), .44 * env * (1. - tail_u)), false, 1.0)


func _draw_swap_hud() -> void:
	if _swap_hud.is_empty():
		return
	var cell_a: Vector2i = _swap_hud["cell_a"]
	var cell_b: Vector2i = _swap_hud["cell_b"]
	var src_a: Vector3 = _swap_hud["src_a"]
	var dst_a: Vector3 = _swap_hud["dst_a"]
	var src_b: Vector3 = _swap_hud["src_b"]
	var dst_b: Vector3 = _swap_hud["dst_b"]
	var side_a: Vector3 = _swap_hud["side_a"]
	var side_b: Vector3 = _swap_hud["side_b"]
	var t: float = float(_swap_hud["t"])
	var settling: bool = bool(_swap_hud.get("settling", false))
	var settle_age: float = float(_swap_hud.get("settle_age", 0.))
	var env := (1. - smoothstep(0., 1., settle_age)) if settling else smoothstep(0., .10, t + .04)
	if env <= .01:
		return

	var clamp_u := 1. - pow(1. - minf(1., t * 2.8), 5.)
	for pair in [[cell_a, ACCENT], [cell_b, AMBER]]:
		var quad := _project_cell_quad(pair[0], .015)
		if quad.size() == 4:
			var center_q := (quad[0] + quad[1] + quad[2] + quad[3]) * .25
			var clamped := PackedVector2Array()
			var off := lerpf(5., 0., clamp_u)
			for pt: Vector2 in quad:
				clamped.append(pt + (pt - center_q).normalized() * off)
			_draw_projected_brackets(clamped, .26, Color(pair[1], .54 * env), 1.0, false)

	# Level horizontal starboard-deconflicted passing lanes on the tactical deck plane.
	var lane_a := PackedVector2Array()
	var lane_b := PackedVector2Array()
	for i in 21:
		var u := i / 20.
		var s := sin(PI * u)
		var pa := _project_world(arena.playfield_lift(src_a.lerp(dst_a, u) + side_a * s) + Vector3.UP * .04)
		var pb := _project_world(arena.playfield_lift(src_b.lerp(dst_b, u) + side_b * s) + Vector3.UP * .04)
		if pa.is_finite():
			lane_a.append(pa)
		if pb.is_finite():
			lane_b.append(pb)
	var lane_prog := 1. if settling else minf(1., t * 1.15)
	if lane_a.size() >= 2:
		cad_polyline(self, lane_a, lane_prog, Color(ACCENT, .46 * env), 1.15, false, true)
		var pt0 := lane_a[0]
		draw_rect(Rect2(pt0 - Vector2(2., 2.), Vector2(4., 4.)), Color(ACCENT.lerp(HOLO_ICE, .4), .68 * env), false, 1.0)
	if lane_b.size() >= 2:
		cad_polyline(self, lane_b, lane_prog, Color(AMBER, .42 * env), 1.15, false, true)
		var pt1 := lane_b[0]
		draw_rect(Rect2(pt1 - Vector2(2., 2.), Vector2(4., 4.)), Color(AMBER.lerp(HOLO_ICE, .4), .64 * env), false, 1.0)


func _merge_target(rect: Rect2) -> void:
	_ensure_field_fonts()
	var c := rect.get_center()
	var rx := clampf(maxf(rect.size.x * .58, 44.), 44., 86.)
	var ry := clampf(maxf(rect.size.y * .52, 30.), 30., 58.)
	var clamp_u := 1. - pow(1. - _cell_lock_age, 4.)
	var spread := lerpf(1.18, 1.0, clamp_u)
	var jx := rx * spread
	var jy := ry * spread
	var cut := clampf(jy * .34, 8., 16.)
	var brass_hi := AMBER.lerp(HOLO_ICE, .32)

	# Champagne-brass chamfered octagonal caliper jaws locking around the merge candidate hull.
	for sx: float in [-1., 1.]:
		draw_polyline(PackedVector2Array([
			c + Vector2(sx * (jx - cut * 1.15), -jy),
			c + Vector2(sx * (jx - cut * .35), -jy),
			c + Vector2(sx * jx, -jy + cut),
			c + Vector2(sx * jx, jy - cut),
			c + Vector2(sx * (jx - cut * .35), jy),
			c + Vector2(sx * (jx - cut * 1.15), jy),
		]), Color(brass_hi, .88), 1.3, true)
		draw_line(c + Vector2(sx * (jx + 3.), 0.), c + Vector2(sx * (jx + 11.), 0.), Color(AMBER, .74), 1.05, false)
	for sy: float in [-1., 1.]:
		var vy := c.y + sy * (jy + 2.)
		draw_polyline(PackedVector2Array([
			Vector2(c.x - 4.5, vy + sy * 3.), Vector2(c.x, vy), Vector2(c.x + 4.5, vy + sy * 3.)
		]), Color(HOLO_ICE, .82), 1.15, true)

	# Steady CAD vector alignment trace from cursor to caliper perimeter (zero pulsing conduit beam).
	if not _selling_preview and _cursor.distance_to(c) > jx + 14.:
		var dir := (c - _cursor).normalized()
		var edge_pt := c - Vector2(dir.x * (jx + 4.), dir.y * (jy + 4.))
		_draw_cad_displacement(_cursor + dir * 7., edge_pt, AMBER, .72)

	var p := c - Vector2(0., jy + 22.)
	if p.y < 84. or p.distance_to(_cursor) < 76.:
		p = c + Vector2(0., jy + 22.)
	var badge := _cue_rect(p, Vector2(88., 26.))
	holo_glass(self, badge, AMBER, .46, 4., true, .76)
	draw_rect(Rect2(badge.position.x + 1., badge.position.y + 5., 2., badge.size.y - 10.), Color(AMBER, .94), true)
	draw_rect(Rect2(badge.end.x - 3., badge.position.y + 5., 2., badge.size.y - 10.), Color(AMBER, .94), true)
	SC_ICONS.draw_t3(self, Rect2(badge.position + Vector2(10, 3), Vector2(20, 20)), &"merge", AMBER)
	_etch_on(self, _font_num, badge.position + Vector2(32, 13),
			"+%02d" % ADAPTER.MERGE_BONUS, 13, brass_hi, 46., CENTER)
