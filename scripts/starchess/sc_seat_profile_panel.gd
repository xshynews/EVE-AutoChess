extends CanvasLayer

## 星舰万象棋 · 席位 ID 与本地头像编辑面板。
## [WHY] 玩家反映默认席位 ID「星舰V小鱼」认不出自己，也希望能改电脑席位名字、上传本地头像。
## [安全] 全程只读写 user://（JSON 与 PNG 文件），不发起任何网络请求、不上传服务器。
##   不注册 autoload / class_name（热更 pck 安全），使用方通过 preload 本路径调用 open_for()。

signal changed

const CONTEXT := preload("res://scripts/starchess/sc_context.gd")
const FONT := preload("res://scripts/ui/eve_font.gd")
const BOLD := preload("res://assets/fonts/XingjianSansSC-Bold.otf")
const REGULAR := preload("res://assets/fonts/XingjianSansSC-Regular.otf")

const C_INK := Color("e6f1f8")
const C_DIM := Color("9bb2c5")
const C_MUTED := Color("6c8498")
const C_ACCENT := Color("68b5d6")
const C_BG := Color("0b1622", .98)
const C_ROW := Color("111f2e", .92)
const C_LINE := Color("68b5d6", .32)
const C_ERR := Color("e9a9a1")
const C_OK := Color("a9d6ae")

static var _active: CanvasLayer = null

var _shade: ColorRect
var _center: CenterContainer
var _card: PanelContainer
var _game: Node = null
var _edits: Array[LineEdit] = []
var _previews: Array[Control] = []
var _msg_label: Label
var _file_dialog: FileDialog
var _picking_seat := 0


static func is_open() -> bool:
	return _active != null and is_instance_valid(_active) and _active.is_inside_tree() and _active.visible


static func open_for(tree: SceneTree, focus_seat := 0, game: Node = null) -> CanvasLayer:
	if is_open():
		if game != null:
			(_active as Object).set("_game", game)
			(_active as Object).call("_refresh_previews")
		(_active as Object).call("focus_row", focus_seat)
		return _active
	var panel := new()
	tree.root.add_child(panel)
	panel._game = game
	panel.open_panel(focus_seat)
	return panel


func _ready() -> void:
	name = "StarChessSeatProfiles"
	layer = 96
	_active = self
	get_tree().scene_changed.connect(close_panel, CONNECT_ONE_SHOT)
	_build_ui()


func _exit_tree() -> void:
	if _active == self:
		_active = null


func _input(event: InputEvent) -> void:
	if _file_dialog.visible or is_queued_for_deletion():
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close_panel()


func _on_shade_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_shade.accept_event()
		close_panel()


func _build_ui() -> void:
	_shade = ColorRect.new()
	_shade.color = Color("020811", .68)
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_shade.gui_input.connect(_on_shade_input)
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_center = CenterContainer.new()
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_center)
	_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_card = PanelContainer.new()
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = C_BG
	sb.border_color = C_LINE
	sb.set_border_width_all(1)
	sb.corner_radius_top_left = 6
	sb.corner_radius_top_right = 6
	sb.content_margin_left = 26
	sb.content_margin_right = 26
	sb.content_margin_top = 20
	sb.content_margin_bottom = 18
	_card.add_theme_stylebox_override("panel", sb)
	_card.custom_minimum_size = Vector2(800, 0)
	_center.add_child(_card)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 9)
	_card.add_child(col)

	# 标题行
	var head := HBoxContainer.new()
	col.add_child(head)
	var title := Label.new()
	title.text = "席位 ID 与头像"
	title.add_theme_font_override("font", BOLD)
	title.add_theme_font_size_override("font_size", 23)
	title.add_theme_color_override("font_color", C_INK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close_top := _make_button("关闭  [Esc]", 110, 36, _on_close_pressed)
	head.add_child(close_top)

	var note := Label.new()
	note.text = "仅保存在这台电脑本地，不上传服务器。ID 留空恢复默认名字；点击右侧席位列表对应行也可直接打开。联机对局统一显示默认指挥官头像，不读取本地头像。"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(740, 0)
	note.add_theme_font_override("font", REGULAR)
	note.add_theme_font_size_override("font_size", 13)
	note.add_theme_color_override("font_color", C_DIM)
	col.add_child(note)

	# 6 个席位行
	for seat in 6:
		var row_box := PanelContainer.new()
		var rsb := StyleBoxFlat.new()
		rsb.bg_color = C_ROW
		rsb.border_color = Color("68b5d6", .16)
		rsb.set_border_width_all(1)
		rsb.set_corner_radius_all(4)
		rsb.content_margin_left = 12
		rsb.content_margin_right = 12
		rsb.content_margin_top = 6
		rsb.content_margin_bottom = 6
		row_box.add_theme_stylebox_override("panel", rsb)
		col.add_child(row_box)

		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 12)
		row_box.add_child(hb)

		var tag := Label.new()
		tag.text = "%02d · 我的席位" % (seat + 1) if seat == 0 else "%02d · 电脑席位" % (seat + 1)
		tag.custom_minimum_size = Vector2(124, 0)
		tag.add_theme_font_override("font", BOLD)
		tag.add_theme_font_size_override("font_size", 14)
		tag.add_theme_color_override("font_color", C_ACCENT if seat == 0 else C_DIM)
		hb.add_child(tag)

		var preview := _AvatarPreview.new()
		preview.custom_minimum_size = Vector2(46, 46)
		preview.seat = seat
		preview.default_index = _seat_default_index(seat)
		hb.add_child(preview)
		_previews.append(preview)

		var edit := LineEdit.new()
		edit.custom_minimum_size = Vector2(220, 38)
		edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		edit.max_length = 16
		edit.placeholder_text = "输入显示 ID（1–16 字符）"
		edit.add_theme_font_override("font", REGULAR)
		edit.add_theme_font_size_override("font_size", 16)
		edit.text = CONTEXT.seat_name(seat)
		edit.text_changed.connect(_on_name_changed.bind(seat))
		edit.text_submitted.connect(func(_t: String) -> void: CONTEXT.set_seat_name(seat, edit.text))
		hb.add_child(edit)
		_edits.append(edit)

		hb.add_child(_make_button("上传头像", 96, 38, _on_pick_avatar.bind(seat)))
		hb.add_child(_make_button("恢复默认", 96, 38, _on_reset_row.bind(seat)))

	_msg_label = Label.new()
	_msg_label.text = "头像支持 PNG / JPG / WebP，源图不超过 2MB；会自动居中裁切为正方形并缩放到 128×128 保存在本地。"
	_msg_label.add_theme_font_override("font", REGULAR)
	_msg_label.add_theme_font_size_override("font_size", 12)
	_msg_label.add_theme_color_override("font_color", C_MUTED)
	col.add_child(_msg_label)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 14)
	col.add_child(foot)
	foot.add_child(_make_button("全部恢复默认", 156, 40, _on_reset_all))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(spacer)
	foot.add_child(_make_button("完成", 156, 40, _on_close_pressed, true))

	# 选图对话框（Godot 内置窗口，跨平台稳定，支持访问本机任意目录）
	_file_dialog = FileDialog.new()
	_file_dialog.use_native_dialog = true
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; 图片文件（PNG/JPG/WebP，≤2MB）"])
	_file_dialog.title = "选择头像图片（仅本地使用，≤2MB，自动裁切缩放）"
	_file_dialog.min_size = Vector2i(840, 560)
	_file_dialog.file_selected.connect(_on_avatar_selected)
	add_child(_file_dialog)


func _make_button(text: String, w: float, h: float, cb: Callable, primary := false) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(w, h)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_override("font", BOLD)
	btn.add_theme_font_size_override("font_size", 15)
	btn.add_theme_color_override("font_color", Color("07131d") if primary else C_INK)
	var normal := StyleBoxFlat.new()
	normal.bg_color = C_ACCENT if primary else Color("14283b")
	normal.border_color = C_ACCENT
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(4)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color("89d3f2") if primary else Color("1d3b56")
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color("4d9cc0") if primary else Color("0e1f30")
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)
	btn.pressed.connect(cb)
	return btn


func open_panel(focus_seat := 0) -> void:
	for seat in 6:
		_edits[seat].text = CONTEXT.seat_name(seat)
	_refresh_previews()
	show()
	focus_row(focus_seat)


func _refresh_previews() -> void:
	for seat in _previews.size():
		_previews[seat].default_index = _seat_default_index(seat)
		_previews[seat].queue_redraw()


# 未上传自定义头像时预览的默认头像：优先取实时对局里该席位的指挥官，其次按大厅阵容/兜底序号。
func _seat_default_index(seat: int) -> int:
	if _game != null and is_instance_valid(_game) and _game.has_method("commander_portrait"):
		return int(_game.commander_portrait(seat))
	if seat < CONTEXT.player_picks.size() and int(CONTEXT.player_picks[seat]) >= 0:
		return int(CONTEXT.player_picks[seat])
	if seat == 0:
		return int(CONTEXT.commander_index)
	return seat


func focus_row(seat: int) -> void:
	var idx := clampi(seat, 0, _edits.size() - 1)
	if idx >= 0 and idx < _edits.size():
		var edit := _edits[idx]
		edit.grab_focus()
		edit.select_all()


func _on_name_changed(new_text: String, seat: int) -> void:
	CONTEXT.set_seat_name(seat, new_text)
	changed.emit()


func _on_pick_avatar(seat: int) -> void:
	_picking_seat = seat
	_file_dialog.popup_centered(Vector2i(840, 560))


func _on_avatar_selected(path: String) -> void:
	var res: Dictionary = CONTEXT.save_seat_avatar_from_file(_picking_seat, path)
	if res.get("ok", false):
		if CONTEXT.online_mode:
			_msg_label.text = "已保存本地头像；联机对局中仍显示默认指挥官头像（不读取本地头像）。"
		else:
			_msg_label.text = "已保存本地席位 %02d 的头像（居中裁成正方形并缩为 128×128，未上传服务器）。" % (_picking_seat + 1)
		_msg_label.add_theme_color_override("font_color", C_OK)
		_refresh_previews()
		changed.emit()
	else:
		_msg_label.text = str(res.get("error", "头像保存失败"))
		_msg_label.add_theme_color_override("font_color", C_ERR)


func _on_reset_row(seat: int) -> void:
	CONTEXT.reset_seat_profile(seat)
	_edits[seat].text = CONTEXT.seat_name(seat)
	_refresh_previews()
	_msg_label.text = "席位 %02d 已恢复默认名字与默认头像。" % (seat + 1)
	_msg_label.add_theme_color_override("font_color", C_DIM)
	changed.emit()


func _on_reset_all() -> void:
	CONTEXT.reset_all_seat_profiles()
	for i in 6:
		_edits[i].text = CONTEXT.seat_name(i)
	_refresh_previews()
	_msg_label.text = "全部席位已恢复默认名字与头像。"
	_msg_label.add_theme_color_override("font_color", C_DIM)
	changed.emit()


func _on_close_pressed() -> void:
	close_panel()


func close_panel() -> void:
	if is_queued_for_deletion():
		return
	# text_changed 已保存用户修改，不能把展示中的默认名写为覆盖值。
	if _active == self:
		_active = null
	hide()
	queue_free()
	changed.emit()


class _AvatarPreview extends Control:
	const CTX := preload("res://scripts/starchess/sc_context.gd")
	const SURFACE := preload("res://scripts/starchess/sc_surface.gd")
	var seat := 0
	var default_index := 0

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(SURFACE.HOLO_GLASS, .48))
		var tex: Texture2D = CTX.seat_avatar_texture(seat)
		if tex != null:
			# 自定义头像：居中正方裁切，与右侧席位绘制一致。
			var tw := float(tex.get_width())
			var th := float(tex.get_height())
			var side := minf(tw, th)
			var src := Rect2((tw - side) * .5, (th - side) * .5, side, side)
			draw_texture_rect_region(tex, r, src, Color(1., 1., 1.))
		else:
			# 未设置自定义头像 -> 直接画该席位指挥官的默认头像（与右侧席位列表同源）。
			var face := posmod(default_index, SURFACE.FACES.size())
			var baked: Texture2D = SURFACE.commander_portraits[face] if face < SURFACE.commander_portraits.size() else null
			if baked != null:
				draw_texture_rect(baked, r, false, Color(0.96, 0.98, 1.0))
			else:
				draw_texture_rect_region(SURFACE.FACES[face], r, SURFACE.CROPS[face], Color(0.96, 0.98, 1.0))
		draw_rect(r, Color(Color(0.78, 0.86, 0.93).lerp(Color("8fa5b6"), .45), .38), false, 1.)
