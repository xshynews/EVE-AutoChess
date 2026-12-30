extends Node3D

## 艾玛皇权战场纪念碑：艾玛舰船在场时立于己方棋盘左侧，头顶金圈显示当前皇权等级。
## 整体绕 Y 逆时针旋转 90°（+90° 右手系绕 +Y，俯视即逆时针），宽轴与舰船长轴（世界 Z / FORWARD）平齐。
const TOWER_GLB_PATH := "res://assets/models/amarr_small_control_tower/amarr_small_control_tower.glb"
const BOARD_SCRIPT := preload("res://scripts/scene/eve_board.gd")
const TOWER_YAW_DEG := 90.0

var _board: Node3D = null
var _pivot: Node3D = null
var _holder: Node3D = null
var _badge: Sprite3D = null
var _label: Label3D = null
var _tower_h := 20.4
var _badge_d := 4.32
var _cell := 6.0
var _last_level := -999999
var _last_board_pos := Vector3(INF, INF, INF)


func setup(board_node: Node3D) -> void:
	_board = board_node
	_cell = float(_board.cell)
	_tower_h = _cell * 2.0
	_badge_d = _tower_h * 0.29
	name = &"AmarrRoyaltyMonument"

	_pivot = Node3D.new()
	_pivot.name = &"TowerPivot"
	add_child(_pivot)
	_holder = Node3D.new()
	_holder.name = &"TowerHolder"
	_pivot.add_child(_holder)
	var ps: PackedScene = load(TOWER_GLB_PATH) as PackedScene
	if ps == null:
		# 脚本热更不含素材时优雅降级（不显示纪念碑，绝不拖垮战斗场景解析）
		visible = false
		return
	var model: Node3D = ps.instantiate()
	_holder.add_child(model)
	var raw_aabb := AABB()
	var first := true
	for c in model.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.mesh == null: continue
		var rel: Transform3D = _holder.global_transform.affine_inverse() * mi.global_transform if is_inside_tree() else mi.transform
		var box: AABB = rel * mi.get_aabb()
		raw_aabb = box if first else raw_aabb.merge(box)
		first = false
	if raw_aabb.size.y < 1.0: raw_aabb = AABB(Vector3(-1379, -3336, -1038), Vector3(2758, 6807, 1868))
	var s := _tower_h / maxf(1.0, raw_aabb.size.y)
	_holder.scale = Vector3.ONE * s
	var c0 := raw_aabb.get_center()
	# 在旋转前把塔体中心平移到枢轴原点，旋转后底座中心仍在纪念碑原点且贴地 y=0
	_holder.position = Vector3(-c0.x * s, -raw_aabb.position.y * s, -c0.z * s)
	# 俯视逆时针 90°：原宽轴 +X 转到 -Z（即舰船朝向 Vector3.FORWARD），轴向与舰船平齐
	_pivot.rotation_degrees = Vector3(0.0, TOWER_YAW_DEG, 0.0)

	# 头顶圆圈与等级数字（不摆底座黄圈）
	_badge = Sprite3D.new()
	_badge.texture = _make_badge_texture()
	_badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_badge.shaded = false
	_badge.transparent = true
	_badge.no_depth_test = true
	_badge.render_priority = 20
	_badge.pixel_size = _badge_d / 256.0
	add_child(_badge)
	_badge.position = Vector3(0, _tower_h + _badge_d * 0.55, 0)

	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.render_priority = 21
	_label.font_size = 64
	_label.outline_size = 12
	_label.pixel_size = _badge_d * 0.0082
	_label.modulate = Color(1.0, 0.91, 0.64)
	_label.outline_modulate = Color(0.08, 0.05, 0.02, 0.96)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.text = "0"
	add_child(_label)
	_label.position = _badge.position
	visible = false


func _make_badge_texture() -> ImageTexture:
	const N := 256
	var img := Image.create_empty(N, N, false, Image.FORMAT_RGBA8)
	for y in N:
		for x in N:
			var d := Vector2(float(x) - 127.5, float(y) - 127.5).length()
			var col := Color(0, 0, 0, 0)
			if d <= 124.0:
				var fill_a := clampf(118.0 - d, 0.0, 1.0)
				col = Color(0.07, 0.055, 0.04, 0.90 * fill_a)
				var ring_a := clampf(minf(d - 111.5, 120.5 - d), 0.0, 1.0)
				if ring_a > 0.0:
					col = _blend(col, Color(1.0, 0.80, 0.34, 1.0), ring_a)
				var rim_a := clampf(minf(d - 122.0, 124.5 - d), 0.0, 1.0) * 0.55
				if rim_a > 0.0: col = _blend(col, Color(1.0, 0.90, 0.62, 1.0), rim_a)
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


static func _blend(dst: Color, src: Color, t: float) -> Color:
	return dst.lerp(src, clampf(t, 0.0, 1.0))


func crown_world() -> Vector3:
	if _badge != null and is_instance_valid(_badge) and is_inside_tree():
		return _badge.global_position
	return global_position + Vector3(0.0, _tower_h, 0.0)


func sync_display(show_it: bool, level: int) -> void:
	if visible != show_it: visible = show_it
	if not show_it or _label == null: return
	if level != _last_level:
		_last_level = level
		_label.text = str(level)
		var n := _label.text.length()
		_label.pixel_size = _badge_d * (0.0082 if n <= 2 else (0.0065 if n == 3 else 0.0048))
	var bpos: Vector3 = _board.global_position if _board.is_inside_tree() else _board.position
	if bpos != _last_board_pos or position == Vector3.ZERO:
		_last_board_pos = bpos
		_reposition()


func _reposition() -> void:
	if _board == null: return
	var left_x: float = float(_board.call("col_x0", 0)) - 0.9 * _cell
	var own_r0: int = BOARD_SCRIPT.own_zone_row0()
	var z_local: float = float(_board.call("row_z0", own_r0)) + 0.67 * _cell
	var local_target := Vector3(left_x, 0.0, z_local)
	var gpos: Vector3 = _board.to_global(local_target) if _board.is_inside_tree() else (_board.position + local_target)
	if get_parent() is Node3D and is_inside_tree():
		global_position = gpos
	else:
		position = gpos
