extends Control

## 图鉴专用的独立舞台。只有本控件推进时间，不创建战斗、回合或全局计时器。
const Catalog := preload("res://scripts/data/eve_skill_preview_catalog.gd")
const SkillStats := preload("res://scripts/data/eve_skill_preview_stats.gd")
const Field := preload("res://scripts/visual/skill_proto/field.gd")
const SkillAudio := preload("res://scripts/core/eve_skill_audio.gd")
const FontStyle := preload("res://scripts/ui/eve_font.gd")
const SHOWCASES := {
	"v1": "res://scripts/visual/skill_proto/stages/showcase.gd",
	"batch1": "res://scripts/visual/skill_proto/stages/batch1.gd",
	"batch2": "res://scripts/visual/skill_proto/stages/batch2.gd",
	"batch3": "res://scripts/visual/skill_proto/stages/batch3.gd",
	"batch4": "res://scripts/visual/skill_proto/stages/batch4.gd",
	"batch5": "res://scripts/visual/skill_proto/stages/batch5.gd",
	"batch6": "res://scripts/visual/skill_proto/stages/batch6.gd",
	"batch7": "res://scripts/visual/skill_proto/stages/batch7.gd",
}
# Uniform scale and depth offset in board units. Offset asymmetric formations
# as a whole, preserving paths, collision clearances and the local effect clock.
const LAYOUTS := {
	"apocalypse": Vector2(.92, -1.55), "typhoon": Vector2(1.04, -3.65),
	"raven": Vector2(1., -.9), "rokh": Vector2(1., -1.53),
	"hurricane": Vector2(1., -1.36), "thrasher": Vector2(1.12, -2.91),
	"scythe": Vector2(.91, -3.63), "scorpion": Vector2(1.14, -2.26),
	"abaddon": Vector2(.91, -1.98), "dominix": Vector2(1.12, -1.32),
	"armageddon": Vector2(1.18, 1.92), "stabber": Vector2(1.17, 6.37),
	"caracal": Vector2(1.74, -1.82), "ferox": Vector2(1.46, -2.43),
	"drake": Vector2(1.47, 0), "tristan": Vector2(1.43, 0),
	"maller": Vector2(1.25, -1.42), "vexor": Vector2(1.39, -.83),
	"prophecy": Vector2(1.29, -2.94), "inquisitor": Vector2(1.28, -.96),
	"algos": Vector2(1.12, 3.34), "burst": Vector2(1.23, .61),
	"exequror": Vector2(1., -3.55), "augoror": Vector2(.68, 6.49),
	"myrmidon": Vector2(1.35, 5.86), "bantam": Vector2(1.07, 6.54),
	"hyperion": Vector2(1.04, 5.16), "rupture": Vector2(1.38, 5.03),
	# Leave headroom for the high, incoming orbital volleys.
	"brutix": Vector2(.68, .58), "maelstrom": Vector2(.78, -1.08),
	"megathron": Vector2(1., .34), "talwar": Vector2(1., 0),
	"dragoon": Vector2(1., .16), "navitas": Vector2(1., .17),
	"incursus": Vector2(1., -.68), "rifter": Vector2(1., -.37),
	"slasher": Vector2(1.4, .8), "harbinger": Vector2(1.39, .68),
	"omen": Vector2(1.36, .93), "osprey": Vector2(1.38, 1.55),
	"catalyst": Vector2(1.29, 1.03), "thorax": Vector2(1., -.51),
}
const WIDE_FORMATIONS := ["typhoon", "scythe", "prophecy", "ferox", "exequror"]
# Swivel the surrounding targets about the caster, preserving their ranges.
const FAN_OFFSETS := {"harbinger": 56., "omen": 46., "osprey": 46., "catalyst": 54., "slasher": 54.}
const SETTLE := 0.6
const BRIGHT := Color("effaff")
const CYAN := Color("8be5f4")
const MUTED := Color("b1c9d7")
const GOLD := Color("f1cf8e")


# 只构建竞技场的取景、星云和棋盘。保留原型自己的 ACES、灯光和全部特效。
class BoardView extends EveBattleArena:
	var home_camera: Transform3D

	static func preview_yaw(id: String) -> float:
		return deg_to_rad(32.0) if id in WIDE_FORMATIONS else deg_to_rad(28.0)

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_DISABLED
		_build_camera()
		_build_background()
		background.bind_camera(camera)
		background.apply_id(background_id)
		# 保留实战天球的方位和地平线，压暗星云与网格，给高亮光束留出对比度。
		background.set_intensity(0.265)
		board = EveBoard.new()
		# 原型一格 2.5 单位，实战一格 6 单位。只换算取景单位，不缩放特效和挂点。
		world_unit_in_meters = EveShipDatabase.CELL_METERS / Field.CELL
		board.configure(EveShipDatabase.CELL_METERS, world_unit_in_meters)
		board_focus_lift = Field.CELL * 1.22
		board.position.y = Field.FLOOR_Y
		add_child(board)
		board.get_node("BoardMesh").transparency = 0.89
		# Deployment aligns row 8 to zero. Preview combat straddles row 5.
		set_board_visible(true, 1)
		orion_cam.drive_pose(BOARD_VIEW_YAW, BOARD_VIEW_PITCH,
				EveOrbitCamera.DEFAULT_ZOOM, board.position + Vector3.BACK * board_focus_lift)
		home_camera = camera.transform

	func frame_stage(id: String, skill: bool) -> void:
		# Map local +X toward the upper right. Apply the inverse to the grid and eye as
		# a pair so world-space hull shaders, hardpoints and ribbons all stay
		# in their original coordinate system. Pivot at the floor.
		var layout: Vector2 = LAYOUTS.get(id, Vector2(1.14, 0.0)) if skill else Vector2(1, 0)
		var rotation := Basis(Vector3.UP, preview_yaw(id)) if skill else Basis.IDENTITY
		var floor_center := Vector3.UP * Field.FLOOR_Y
		var pivot := floor_center + Vector3.BACK * layout.y
		if skill and FAN_OFFSETS.has(id):
			pivot.x -= Field.CELL * .4
		var stage_to_board := Transform3D(rotation.scaled(Vector3.ONE * layout.x),
				pivot - floor_center * layout.x)
		var inverse := stage_to_board.affine_inverse()
		board.transform = inverse * Transform3D(Basis.IDENTITY, floor_center)
		camera.transform = Transform3D(rotation.inverse() * home_camera.basis, inverse * home_camera.origin)


class BasicAttack extends Field:
	const Fx := preload("res://scripts/visual/eve_battle_fx.gd")
	const Profiles := preload("res://scripts/visual/eve_weapon_fx_profiles.gd")
	var fx := Fx.new()
	var source: EveShipVisual
	var target: EveShipVisual
	var stats: Dictionary

	func setup(id: String) -> void:
		build_field()
		stats = EveShipDatabase.by_id(id)
		var heading := Vector3.RIGHT.rotated(Vector3.UP, BoardView.preview_yaw(id))
		source = _ship_visual(id, 0, -heading * 7.5, heading)
		target = _ship_visual("brutix" if id != "brutix" else "drake", 1,
				heading * 7.5, -heading)
		add_child(fx)
		fx.set_process(false)

	func _ship_visual(id: String, team: int, at: Vector3, heading: Vector3) -> EveShipVisual:
		var ship := EveShipDatabase.instantiate_by_id(id, team, team + 1)
		ship.body.position = at * Fx.METERS_PER_UNIT
		ship.body.aim_dir = heading
		var visual := EveShipVisual.new()
		fleet.add_child(visual)
		visual.setup(ship)
		visual.snap_facing(ship.body)
		visual.label_root.hide()
		# 与棋盘舰体的放大比例一致，并换算到演示场地的单位。
		visual.set_board_mode(true)
		visual.hull_root.scale *= CELL * Fx.METERS_PER_UNIT / EveShipDatabase.CELL_METERS
		return visual

	func restart() -> void:
		t = 0.0
		fx.clear()
		target.advance_hit_feedback(1.0)
		var aim := target.fx_center_world()
		var origin := source.fx_mount_world(aim)
		var contact := target.fx_contact_world(origin)
		var anchors := {"target_visual": target}
		# 个别模型没有足够的独立炮座时，仍可由实战驱动器从默认挂点发射。
		var count := Profiles.cannon_mount_count(stats.cost)
		if stats.weapon_id == &"missile" or source.fx_cannon_mount_frames_world(aim, count).size() == count:
			anchors.source_visual = source
		fx.spawn_weapon(stats.weapon_id, origin * Fx.METERS_PER_UNIT, contact * Fx.METERS_PER_UNIT,
				true, 3, stats.cost, 1, stats.is_logistics, &"armor", 7919, anchors)

	func advance(delta: float) -> void:
		t += delta
		fx._process(delta)


var _view := SubViewport.new()
var _board := BoardView.new()
var _stage: Field
var _id: String
var _entry: Dictionary
var _controller: GDScript
var _skill_mode := false
var _rest := 0.0
var _duration := 0.0
var play_skill_audio := true  # The multi-track mixer supplies its own audition players.
var _sounds: SkillAudio
var _matched := false

var _info := VBoxContainer.new()
var _links := VBoxContainer.new()
var _badge := Label.new()
var _regular := SystemFont.new()
var _basic: Button
var _skill: Button


func open(id: String) -> void:
	_id = Catalog.game_id(id)
	_entry = Catalog.PREVIEWS.get(_id, {})
	# 有些导出预设会排除 tools。缺少原型时仍能打开图鉴并播放实战普攻。
	if not _entry.is_empty():
		var path: String = SHOWCASES[_entry.batch]
		if ResourceLoader.exists(path):
			_controller = load(path)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_2X
	_view.gui_disable_input = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_view)
	_view.add_child(_board)
	_fill_texture(_view.get_texture())
	_build_ui(Catalog.ship_data(id))
	resized.connect(_layout)
	get_viewport().size_changed.connect(_size_viewport)
	visibility_changed.connect(_on_visibility_changed)
	_layout()
	_switch_mode(_controller != null)


func _switch_mode(skill: bool) -> void:
	if skill and not _controller:
		return
	if _stage and skill == _skill_mode:
		replay()
		return
	_dispose_stage()
	_skill_mode = skill
	if skill:
		_stage = _controller.new()
		_stage.board_preview = true
		_view.add_child(_stage)
		if _stage.skill != _entry.index:
			_stage.select_skill(_entry.index)
		_layout_formation()
		_duration = _controller.LENGTHS[_entry.index]
	else:
		_stage = BasicAttack.new()
		_view.add_child(_stage)
		_stage.setup(_id)

	# 演示脚本有各自的时钟、按键、背景和近景镜头。只保留舰队及演出层。
	_stage.set_process(false)
	_stage.set_process_unhandled_key_input(false)
	for child in _stage.get_children():
		if child is MeshInstance3D and child.material_override is ShaderMaterial:
			if child.material_override.shader in [Field.SPACE, Field.PLOT]:
				child.hide()
	_board.frame_stage(_id, skill)
	_board.camera.make_current()
	_stage.neutral_camera = _board.camera.transform
	_stage.camera.transform = _stage.neutral_camera
	if skill and _entry.batch == "batch2":
		# 第二批在布阵时缓存朝向镜头的粒子基向量。
		_stage.effect.eye = _stage.neutral_camera.basis
	_update_links()
	replay()


func _layout_formation() -> void:
	if _id == "exequror":
		# Keep the three repair recipients below the crossing hostile's initial path.
		var allies := [Vector3(-11.1, .3, 3.6), Vector3(-2.4, .05, 3.4), Vector3(-4.9, .12, 8.7)]
		for i in allies.size():
			_stage.enemies[i] = allies[i]
			_stage.hulls[i+1].origin = allies[i]
		return
	if not FAN_OFFSETS.has(_id):
		return
	var hulls := _stage.fleet.get_children()
	if _id == "slasher":
		for shield in _stage.effect.shields:
			hulls.erase(shield)
	var turn := Basis(Vector3.UP, deg_to_rad(FAN_OFFSETS[_id]))
	for i in _stage.enemies.size():
		var p := _stage.enemies[i] - _stage.caster
		var offset := turn * p - p
		_stage.enemies[i] += offset
		hulls[i+1].position += offset
		# Keep cached impact anchors and attached shields on the translated hulls.
		if _id == "harbinger":
			_stage.effect.marks[i] += offset
		elif _id == "slasher":
			_stage.effect.positions[i] += offset
			_stage.effect.shields[i].position += offset


func replay() -> void:
	_rest = 0.0
	if _skill_mode:
		_stage.select_skill(_entry.index)
		if play_skill_audio:
			if not _sounds:
				_sounds = SkillAudio.new()
				_sounds.ducking = false
				add_child(_sounds)
			_sounds.stop_all()
			var v4 := _sounds.use_v4
			if v4:
				_sounds.replay_seed += 1
			_sounds.gain_db = float(_sounds.cues[_id].trim_db) if v4 and _matched else 0.0
			_badge.text = "技能预览   V%d  [B]   %s [L]   重播 [Space]" % [
				4 if v4 else 1, "等响" if _matched else "原响"]
			var origin := SkillAudio.screen_u(_board.camera, _stage.caster)
			var target := .5
			if not _stage.enemies.is_empty():
				target = SkillAudio.screen_u(_board.camera, _stage.enemies[0])
			_sounds.begin_cast(_id, 0, 0, origin, target)
			_sounds.advance(0)
	else:
		_stage.restart()


func _process(delta: float) -> void:
	if not _stage:
		return
	if _rest > 0.0:
		if _sounds:
			_sounds.advance(delta)
		_rest -= delta
		if _rest <= 0.0:
			replay()
		return
	if _skill_mode:
		var step := minf(delta, _duration - _stage.t)
		_stage.advance(step)
		if _sounds:
			_sounds.advance(step)
		if _stage.t >= _duration:
			_rest = SETTLE
	else:
		_stage.advance(delta)
		if _stage.fx.active_count() == 0 and _stage.t >= _stage.stats.weapon_cycle:
			_rest = SETTLE


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventKey:
		return
	# 避免回车和方向键穿透到主菜单，或再次触发背后仍有焦点的预览按钮。
	get_viewport().set_input_as_handled()
	if event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE: close()
			KEY_SPACE: replay()
			KEY_B, KEY_L:
				if _skill_mode and _sounds and _sounds.cues.has(_id):
					if event.keycode == KEY_B:
						_sounds.use_v4 = not _sounds.use_v4
					else:
						_matched = not _matched
					replay()


func _dispose_stage() -> void:
	if _sounds:
		_sounds.stop_all()
	if _stage:
		if _stage is BasicAttack:
			_stage.fx.clear()
		_view.remove_child(_stage)
		_stage.queue_free()
		_stage = null


func _on_visibility_changed() -> void:
	if is_inside_tree() and not is_visible_in_tree():
		close()


func close() -> void:
	if is_queued_for_deletion():
		return
	set_process(false)
	set_process_input(false)
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_dispose_stage()
	queue_free()
	hide()


func _fill_texture(texture: Texture2D) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return rect


func _build_ui(data: Dictionary) -> void:
	_regular.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei",
			"Noto Sans CJK SC", "Noto Sans SC", "sans-serif"])
	var shade := GradientTexture2D.new()
	shade.width = 512
	shade.height = 1
	shade.gradient = Gradient.new()
	shade.gradient.offsets = PackedFloat32Array([0.0, 0.37, 1.0])
	shade.gradient.colors = PackedColorArray([Color("03060ac7"), Color("03060aab"), Color("03060a00")])
	_fill_texture(shade).anchor_right = 0.39

	_info.add_theme_constant_override("separation", 0)
	_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_info)
	_info.minimum_size_changed.connect(_position_info)
	_badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_badge.add_theme_font_override("font", _regular)
	_badge.add_theme_color_override("font_color", CYAN)
	var badge_style := StyleBoxFlat.new()
	badge_style.bg_color = Color("6ad9f21a")
	badge_style.border_color = CYAN
	badge_style.border_width_left = 2
	badge_style.content_margin_left = 10
	badge_style.content_margin_right = 10
	badge_style.content_margin_top = 3
	badge_style.content_margin_bottom = 3
	_badge.add_theme_stylebox_override("normal", badge_style)
	_info.add_child(_badge)
	_space(_info, 14)
	_label(data.name, 40, BRIGHT, true)
	_space(_info, 4)
	_label("%s  ·  %d费  ·  %s" % [data.faction, data.cost, data.tier_name], 16, MUTED)
	_space(_info, 44)
	var title: String = data.skill_name.replace("I型", "一型").replace("/", "／")
	_label(title, 22 if title.length() > 9 else 24, GOLD, true)
	var st := SkillStats.get_stats(_id)
	if not st.is_empty():
		_space(_info, 6)
		var param_parts: Array[String] = []
		param_parts.append("⚡ 电容 %d/%d" % [int(st.cap_init), int(st.cap_max)])
		if String(st.range) != "":
			param_parts.append("射程 %s格" % String(st.range))
		if String(st.atk_speed) != "":
			param_parts.append("攻速 %s" % String(st.atk_speed))
		_label("  ·  ".join(param_parts), 13, Color("8fb4c4"))
	_space(_info, 11)
	var copy: String = data.skill_text.replace("EMP", "电磁脉冲").replace("mm", "毫米")
	copy = copy.replace("自己自己", "自己").replace("乙方", "己方").trim_suffix(".")
	if not copy.ends_with("。"):
		copy += "。"
	_rich_copy(copy, 17)

	_links.add_theme_constant_override("separation", 0)
	add_child(_links)
	_basic = _link("Basic", "普攻预览", _switch_mode.bind(false), true)
	var unavailable := "技能制作中" if _entry.is_empty() else "技能暂不可用"
	_skill = _link("Skill", "技能预览" if _controller else unavailable,
			_switch_mode.bind(true), true)
	_skill.disabled = _controller == null
	_space(_links, 22)
	_link("Replay", "重播", replay, false)
	_link("Back", "返回图鉴", close, false)


func _rich_copy(value: String, points: int) -> void:
	var rtl := RichTextLabel.new()
	rtl.bbcode_enabled = true
	rtl.fit_content = true
	rtl.scroll_active = false
	rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rtl.add_theme_color_override("default_color", Color("dce9ef"))
	rtl.add_theme_font_override("normal_font", _regular)
	rtl.add_theme_font_override("bold_font", FontStyle.heavy())
	rtl.add_theme_font_size_override("normal_font_size", points)
	rtl.add_theme_font_size_override("bold_font_size", points)
	rtl.add_theme_constant_override("line_separation", 4)
	rtl.text = _format_skill_bbcode(value)
	_info.add_child(rtl)


static func _format_skill_bbcode(text: String) -> String:
	var shield_c := "#62ccff"
	var armor_c := "#f4b94c"
	var heal_c := "#4be0a0"
	var cap_c := "#7fb4ff"
	var hp_c := "#ff9b82"
	var cc_c := "#ff7262"
	var num_c := "#f4f8fc"

	var s := text
	# 先高亮「数值+类型」组合，并明确写出百分比对应的属性名。
	var re_shield := RegEx.new()
	re_shield.compile("(\\d+(?:\\.\\d+)?(?:\\+\\d+(?:\\.\\d+)?%?)?%?)(?:的)?(对盾伤害|护盾伤害|护盾值伤害|护盾值|护盾回复效果|护盾回复|护盾抗性|护盾)")
	s = re_shield.sub(s, "[color=%s][b]◈ $1[/b] $2[/color]" % shield_c, true)
	s = s.replace("对盾伤害[/color]", "自身对盾伤害[/color]")
	s = s.replace("护盾伤害[/color]", "自身对盾伤害[/color]")

	var re_armor := RegEx.new()
	re_armor.compile("(\\d+(?:\\.\\d+)?(?:\\+\\d+(?:\\.\\d+)?%?)?%?)(?:的)?(对甲伤害|装甲伤害|装甲值|装甲回复效果|最大装甲值|装甲)")
	s = re_armor.sub(s, "[color=%s][b]⬡ $1[/b] $2[/color]" % armor_c, true)
	s = s.replace("对甲伤害[/color]", "自身对甲伤害[/color]")
	s = s.replace("装甲伤害[/color]", "自身对甲伤害[/color]")

	var re_hp := RegEx.new()
	re_hp.compile("(\\d+(?:\\.\\d+)?%?)(?:的)?(最大总血量|总血量|总生命值)")
	s = re_hp.sub(s, "[color=%s][b]♥ $1[/b]$2[/color]" % hp_c, true)

	var re_cap := RegEx.new()
	re_cap.compile("(\\d+(?:\\.\\d+)?点?)(电容值|电容量|电容)")
	s = re_cap.sub(s, "[color=%s][b]⚡ $1[/b]$2[/color]" % cap_c, true)

	# 再补关键词小符号（不带数字前置的单独术语）。
	var re_sec := RegEx.new()
	re_sec.compile("(?<![\\d+])(\\d+(?:\\.\\d+)?)(秒|格|次|架|枚|层)")
	s = re_sec.sub(s, "[color=%s][b]$1[/b][/color]$2" % num_c, true)

	s = s.replace("瘫痪", "[color=%s][b]瘫痪[/b][/color]" % cc_c)
	s = s.replace("降低", "[color=%s]降低[/color]" % cc_c)
	s = s.replace("电子战免疫", "[color=%s][b]电子战免疫[/b][/color]" % cap_c)
	s = s.replace("不可选中", "[color=%s][b]不可选中[/b][/color]" % cap_c)
	s = s.replace("回复", "[color=%s]✚回复[/color]" % heal_c)
	s = s.replace("恢复", "[color=%s]✚恢复[/color]" % heal_c)
	s = s.replace("维修", "[color=%s]✚维修[/color]" % heal_c)
	# 清理已包裹在护盾/装甲颜色里的重复回复高亮（保持色彩干净）。
	s = s.replace("护盾[color=%s]✚回复[/color]" % heal_c, "护盾回复")
	s = s.replace("装甲[color=%s]✚回复[/color]" % heal_c, "装甲回复")
	return s


func _label(value: String, points: int, tint: Color, bold := false) -> void:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", tint)
	label.add_theme_font_override("font", FontStyle.heavy() if bold else _regular)
	label.add_theme_color_override("font_shadow_color", Color("00070e99"))
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.set_meta("points", points)
	_info.add_child(label)


func _space(parent: Control, height: int) -> void:
	var gap := Control.new()
	gap.set_meta("gap", height)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(gap)


func _link(id: String, title: String, action: Callable, primary: bool) -> Button:
	var button := Button.new()
	button.name = id
	button.text = title
	button.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.set_meta("points", 22 if primary else 17)
	button.add_theme_font_override("font", FontStyle.heavy() if primary else _regular)
	button.add_theme_color_override("font_color", MUTED)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", CYAN)
	button.add_theme_color_override("font_disabled_color", Color("758a97"))
	var flat := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		button.add_theme_stylebox_override(state, flat)
	button.pressed.connect(action)
	button.draw.connect(_draw_link.bind(button))
	_links.add_child(button)
	return button


func _update_links() -> void:
	_badge.text = "技能预览" if _skill_mode else "普攻预览"
	var current := _skill if _skill_mode else _basic
	for button in [_basic, _skill]:
		button.add_theme_color_override("font_color", CYAN if button == current else MUTED)
		button.queue_redraw()


func _draw_link(button: Button) -> void:
	var unit := button.size.y / 44.0
	var right := Vector2(button.size.x, button.size.y * 0.5)
	var ink := Color.WHITE if button.is_hovered() else MUTED
	if button == _skill or button == _basic:
		if button != (_skill if _skill_mode else _basic):
			return
		button.draw_circle(right + Vector2.RIGHT * 12 * unit, 2.6 * unit, CYAN, true, -1, true)
		var end := right + Vector2.DOWN * 17 * unit
		button.draw_line(end - Vector2.RIGHT * 70 * unit, end, Color("8be5f499"), unit, true)
		return
	var font := button.get_theme_font("font")
	var width := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			button.get_theme_font_size("font_size")).x
	var center := right - Vector2.RIGHT * (width + 18 * unit)
	button.draw_set_transform(center, 0, Vector2.ONE * unit)
	if button.name == "Replay":
		button.draw_arc(Vector2.ZERO, 6, -PI * 0.7, PI * 0.99, 24, ink, 1.5, true)
		button.draw_polyline(PackedVector2Array([Vector2(-2,-10), Vector2(-5,-5),
				Vector2(0,-3)]), ink, 1.5, true)
	else:
		button.draw_line(Vector2(-7,0), Vector2(7,0), ink, 1.5, true)
		button.draw_polyline(PackedVector2Array([Vector2(-1,-6), Vector2(-7,0),
				Vector2(-1,6)]), ink, 1.5, true)


func _size_viewport() -> void:
	# canvas_items 模式下逻辑坐标和渲染像素可能不同。
	var canvas := get_viewport().get_final_transform() * get_global_transform_with_canvas()
	_view.size = Vector2i((size * canvas.get_scale()).round()).maxi(2)


func _position_info() -> void:
	_info.size.y = _info.get_combined_minimum_size().y
	_info.position.x = roundf(size.x * 0.04)
	_info.position.y = roundf(maxf(0, minf(size.y * 0.34, size.y * 0.94 - _info.size.y)))


func _layout() -> void:
	_size_viewport()
	var factor := minf(size.x / 1280.0, size.y / 720.0)
	FontStyle.fs(_badge, roundi(14 * factor))
	for column in [_info, _links]:
		for item in column.get_children():
			if item.has_meta("gap"):
				item.custom_minimum_size.y = item.get_meta("gap") * factor
			if item.has_meta("points"):
				var points := roundi(item.get_meta("points") * factor)
				item.add_theme_font_size_override("font_size", mini(FontStyle.s(points), roundi(points * 1.1)))
			if item is Label:
				item.add_theme_constant_override("line_spacing", roundi(5 * factor))
			if item is Button:
				item.custom_minimum_size.y = (54 if item == _basic or item == _skill else 42) * factor
	_info.size = Vector2(size.x * 0.218, 0)
	_position_info()
	_links.size = Vector2(145, 214) * factor
	_links.position = Vector2(size.x * 0.943 - _links.size.x, size.y * 0.53).round()
