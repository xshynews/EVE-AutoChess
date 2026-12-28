extends Node3D
class_name EveBoard

## 11 × 11 tactical plane. All picking and placement stay in board-local
## world units. Allow a little overscan for the antialiased border.
const GRID := preload("res://scripts/visual/space/holo_grid.gdshader")
const FIELD := preload("res://scripts/visual/space/combat_field.gdshader")
const MARGIN := .06
const FADE_SECONDS := .55
const COLS := 11
const ROWS := 11
const ENEMY_ROWS := 4
const ISOLATION_ROWS := 3

signal cell_picked(row: int, col: int)

## 一格的世界边长（由 configure 决定）
var cell := 6.0
var half := 33.0

var _mesh: MeshInstance3D
var _material := ShaderMaterial.new()
var _occupied := PackedInt32Array()
var _target := Vector2i(-1, -1)
var _hover := Vector2i(-1, -1)
var _ships: Node3D
var _field: MeshInstance3D
var _fade: Tween
var _projection: Tween
var _magnet := Vector2(-1, -1)
var _placing := false
var _lock_age := 1.0
var _lock_cell := Vector2i(-1, -1)


func _ready() -> void:
	visible = false
	_material.shader = GRID
	_material.render_priority = -64
	_mesh = MeshInstance3D.new()
	_mesh.name = "BoardMesh"
	_mesh.material_override = _material
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)
	_ships = get_parent().get_node_or_null("Ships") as Node3D
	_resize()


func configure(cell_meters: float, meters_per_unit: float) -> void:
	cell = cell_meters / maxf(1.0, meters_per_unit)
	half = .5 * COLS * cell
	if is_inside_tree():
		_resize()


func _resize() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * (COLS + MARGIN * 2.0) * cell
	plane.subdivide_width = 96
	plane.subdivide_depth = 96
	_mesh.mesh = plane
	_material.set_shader_parameter("span", COLS + MARGIN * 2.0)
	_material.set_shader_parameter("grav_cell_size", cell)
	if is_instance_valid(_field):
		_field.mesh = plane


## Battle takes place around the arena origin. Its dim depth cues live in the
## environment, independent of the shifted (and then hidden) deployment grid.
func bind_battle_field(environment: Node3D) -> void:
	var material := ShaderMaterial.new()
	material.shader = FIELD
	material.render_priority = _material.render_priority
	material.set_shader_parameter("span", COLS + MARGIN * 2.0)
	_field = MeshInstance3D.new()
	_field.name = "CombatField"
	_field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_field.mesh = _mesh.mesh
	_field.material_override = material
	_field.position.y = -.2
	environment.add_child(_field)
	visibility_changed.connect(_sync_field)
	_sync_field()


func _sync_field() -> void:
	if _fade:
		_fade.kill()
	_field.visible = not visible
	var material := _field.material_override as ShaderMaterial
	if _projection:
		# Projection shutter already transitioned the chart; avoid flashing the wash back.
		material.set_shader_parameter("transition", 0.)
		return
	if visible:
		material.set_shader_parameter("transition", 1.)
	elif material.get_shader_parameter("transition") == 1.:
		_fade = create_tween().set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
		_fade.tween_property(material, "shader_parameter/transition", 0., FADE_SECONDS)


# ------------------------------------------------------------------ 坐标

## 行 r 的 z 区间。r=0 是最远（敌方侧，z 最负），r=10 是最近（我方侧）
func row_z0(r: int) -> float:
	return -half + float(r) * cell


func row_z1(r: int) -> float:
	return row_z0(r) + cell


func col_x0(c: int) -> float:
	return -half + float(c) * cell


func col_x1(c: int) -> float:
	return col_x0(c) + cell


## 格中心（世界坐标，y=0 平面）
func cell_center(row: int, col: int) -> Vector3:
	return Vector3(col_x0(col) + cell * 0.5, 0.0, row_z0(row) + cell * 0.5)


func zone_of_row(r: int) -> int:
	if r < ENEMY_ROWS:
		return 0          # 敌方出现区
	if r < ENEMY_ROWS + ISOLATION_ROWS:
		return 1          # 隔离区
	return 2              # 我方部署区


## 该格能不能放船（隔离区不能）
func is_placeable(row: int, col: int) -> bool:
	if row < 0 or row >= ROWS or col < 0 or col >= COLS:
		return false
	return zone_of_row(row) != 1


## 我方部署区的第一行（= 敌方区 + 隔离区之后）
static func own_zone_row0() -> int:
	return ENEMY_ROWS + ISOLATION_ROWS


## 这一行是不是我方部署区
##
## ⚠️ 与 is_placeable() 的区别：is_placeable 排除的是「隔离区」，
##    而玩家只许放在【自己的 4 行】里 —— 敌方的出现区同样不许放。
##    拖放落点的判定用这个，别用 is_placeable（否则玩家能把船丢进敌区）。
func is_mine_zone(row: int) -> bool:
	return row >= own_zone_row0() and row < ROWS


## 世界坐标 → 格（越界返回 Vector2i(-1, -1)）
func world_to_cell(p: Vector3) -> Vector2i:
	var c := int(floor((p.x + half) / cell))
	var r := int(floor((p.z + half) / cell))
	if r < 0 or r >= ROWS or c < 0 or c >= COLS:
		return Vector2i(-1, -1)
	return Vector2i(r, c)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if _lock_age < 1.0:
		_lock_age = minf(1.0, _lock_age + delta / 0.22)
		_material.set_shader_parameter("lock_age", _lock_age)
	# Passive cursor brackets never imply that a drag can be dropped here.
	var arena := get_parent()
	if arena.has_method("screen_to_cell"):
		var hover: Vector2i = arena.screen_to_cell(get_viewport().get_mouse_position())
		if hover != _hover:
			_hover = hover
			_material.set_shader_parameter("hover", Vector2(hover.y, hover.x))
	if not is_instance_valid(_ships):
		return
	var rows := PackedInt32Array()
	rows.resize(ROWS)
	for ship in _ships.get_children():
		if ship is Node3D and ship.is_visible_in_tree() and not ship.is_queued_for_deletion():
			var rc := world_to_cell(to_local(ship.global_position))
			if rc.x >= 0:
				rows[rc.x] |= 1 << rc.y
	if rows != _occupied:
		_occupied = rows
		_material.set_shader_parameter("occupied", rows)


## The deployment controller is authoritative for affordability, swaps and
## legal cells. Only it (or an explicit showcase call) lights the target.
func highlight(row: int, col: int) -> void:
	var rc := Vector2i(row, col) if is_mine_zone(row) and col >= 0 and col < COLS else Vector2i(-1, -1)
	if rc != _target:
		_target = rc
		_material.set_shader_parameter("target", Vector2(rc.y, rc.x))
		if rc.x >= 0:
			_lock_age = 0.0
			_material.set_shader_parameter("lock_age", 0.0)


func clear_highlight() -> void:
	highlight(-1, -1)
	_lock_cell = Vector2i(-1, -1)
	_lock_age = 1.0
	_material.set_shader_parameter("lock_age", 1.0)
	if _placing:
		_placing = false
		_magnet = Vector2(-1, -1)
		_material.set_shader_parameter("placing", false)


## Star Chess drives placement from committed cells, independent of in-flight hulls.
func set_formation(rows: PackedInt32Array) -> void:
	_occupied = rows.duplicate()
	_material.set_shader_parameter("occupied", _occupied)


func preview_placement(rc: Vector2i, vacancies_only: bool, full: bool, legal: bool) -> void:
	_placing = true
	_material.set_shader_parameter("placing", true)
	_material.set_shader_parameter("vacancies_only", vacancies_only)
	_material.set_shader_parameter("at_capacity", full)
	_material.set_shader_parameter("legal", legal)
	if rc != _lock_cell:
		_lock_cell = rc
		if rc.x >= 0:
			_lock_age = 0.0
			_material.set_shader_parameter("lock_age", 0.0)
	if rc.x < 0 or _magnet.x < 0:
		_magnet = Vector2(rc.y, rc.x)
		_material.set_shader_parameter("magnet", _magnet)
	_target = rc


func advance_magnet(delta: float) -> Vector3:
	if _lock_age < 1.0:
		_lock_age = minf(1.0, _lock_age + delta / 0.22)
		_material.set_shader_parameter("lock_age", _lock_age)
	var goal := Vector2(_target.y, _target.x)
	if _magnet != goal:
		_magnet = _magnet.lerp(goal, 1. - exp(-26. * delta))
		if _magnet.distance_squared_to(goal) < .00001:
			_magnet = goal
		_material.set_shader_parameter("magnet", _magnet)
	return cell_center(0, 0) + Vector3(_magnet.x, 0., _magnet.y) * cell


## Silky exponential cross-dissolve for the sheer silver-ice survey grid (zero radial wave).
func project_grid(on: bool, immediate := false) -> void:
	if _projection:
		_projection.kill()
	clear_highlight()
	if immediate:
		_projection = null
		if not on and is_instance_valid(_field):
			(_field.material_override as ShaderMaterial).set_shader_parameter("transition", 0.)
		_material.set_shader_parameter("dissolve", 0. if on else 1.)
		_material.set_shader_parameter("reveal", 1. if on else 0.)
		visible = on
		return
	_projection = create_tween().set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	if on:
		_material.set_shader_parameter("dissolve", 0.)
		_material.set_shader_parameter("reveal", 0.)
		show()
		_projection.tween_property(_material, "shader_parameter/reveal", 1., .26)
	else:
		_projection.tween_property(_material, "shader_parameter/dissolve", 1., .22)
		_projection.tween_callback(hide)


func set_board_visible(on: bool) -> void:
	if on:
		_material.set_shader_parameter("dissolve", 0.)
		_material.set_shader_parameter("reveal", 1.)
	visible = on
	if not on:
		clear_highlight()


func set_gravity_distortion(active: bool, origin_cells := Vector2.ZERO,
		well_depth := 0.0, well_r0 := 1.85, wave_r := 0.0, wave_w := 1.80, wave_amp := 0.0) -> void:
	if not active:
		_material.set_shader_parameter("grav_well_depth", 0.0)
		_material.set_shader_parameter("grav_wave_amp", 0.0)
		return
	_material.set_shader_parameter("grav_cell_size", cell)
	_material.set_shader_parameter("grav_origin", origin_cells)
	_material.set_shader_parameter("grav_well_depth", well_depth)
	_material.set_shader_parameter("grav_well_r0", well_r0)
	_material.set_shader_parameter("grav_wave_r", wave_r)
	_material.set_shader_parameter("grav_wave_w", wave_w)
	_material.set_shader_parameter("grav_wave_amp", wave_amp)
