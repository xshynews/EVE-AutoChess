extends "res://scripts/starchess/sc_surface.gd"

## 星舰万象棋 ·「舰队构成」页面（P2：三页签列表 + 详情 + 收藏/应用 + 导入/分享基础链路）
## [WHY] 不写 class_name / autoload（热更铁律）；大厅通过 open_overlay(self) 挂载；
##        P4 局内左上入口也可复用 open_overlay。
## [口径] 全部文案叫「舰队构成 / 构成」，不出现「阵容 / 羁绊」；
##        我的构成每个指挥官一块 10 槽菜单板；收藏/导入/新建占所属指挥官槽位；
##        玩家推荐按热度降序（服务端排序，本地只做搜索/筛选过滤）；
##        应用 = 设为当前使用构成；官方/玩家条目先复制入板（满 10 提示先删）再设为当前。

## 应用构成成功（设为当前使用构成）时发出；局内 HUD 监听后按新 follows 重建关注栏与追踪条。
signal plan_applied(plan: Dictionary)

const SCENE_PATH := "res://scenes/starchess/sc_fleet_page.tscn"
const LOBBY_PATH := "res://scenes/starchess/sc_lobby.tscn"
const EDITOR_SCRIPT := "res://scripts/starchess/sc_fleet_editor.gd"
const Schema := preload("res://scripts/starchess/sc_fleet_schema.gd")
const Holo := preload("res://scripts/starchess/sc_fleet_holo.gd")
const Store := preload("res://scripts/starchess/sc_fleet_plans_store.gd")
const Share := preload("res://scripts/starchess/sc_fleet_share.gd")
const Api := preload("res://scripts/starchess/sc_fleet_api.gd")
const Official := preload("res://scripts/data/sc_fleet_plan_table.gd")
const KITS := preload("res://scripts/starchess/sc_commander_kits.gd")
const CONTEXT := preload("res://scripts/starchess/sc_context.gd")
const ShipTable := preload("res://scripts/data/eve_ship_table.gd")
const SupportTable := preload("res://scripts/data/sc_support_table.gd")
const EffectTable := preload("res://scripts/data/sc_effect_card_table.gd")
const HARDWARE := preload("res://scripts/starchess/sc_hardware_icons.gd")

const FRAME_SIZE := Vector2(1780, 980)
const TAB_NAMES := ["官方推荐", "玩家推荐", "我的构成"]
const EMPIRES := ["", "艾玛", "加达里", "盖伦特", "米玛塔尔"]
const DIM_MUTED := Color("63798c")
const CARD_BG := Color(0.035, 0.065, 0.105, 0.92)
const CARD_BG_HOVER := Color(0.055, 0.105, 0.155, 0.96)
const PANEL_BG := Color(0.015, 0.032, 0.055, 0.97)
const BAR_BG := Color(0.03, 0.055, 0.085, 0.95)

var _api: Node
var _store: RefCounted
var _commanders: Array = []
var _commander_by_id: Dictionary = {}
var _ship_names: Dictionary = {}

var _tab: int = 0
var _commander_id: String = ""
var _search_query: String = ""
var _filter_open: bool = false
var _filter_empire: String = ""
var _filter_ship: String = ""

var _official_entries: Array = []
var _player_entries: Array = []
var _player_loaded_for: String = ""
var _player_loading: bool = false
var _player_error: String = ""
var _player_req: int = 0

var _frame: Control
var _header_account: Label
var _tab_buttons: Array[Button] = []
var _commander_box: VBoxContainer
var _commander_title: Label
var _commander_desc: Label
var _toolbar: HBoxContainer
var _search_edit: LineEdit
var _filter_btn: Button
var _refresh_btn: Button
var _filter_row: HBoxContainer
var _filter_empire_opt: OptionButton
var _filter_ship_opt: OptionButton
var _filter_clear_btn: Button
var _status_label: Label
var _list_scroll: ScrollContainer
var _list_box: VBoxContainer
var _empty_label: Label
var _mine_footer: HBoxContainer
var _import_btn: Button
var _new_btn: Button

var _modal_holder: Control
var _modal_shade: ColorRect
var _modal_panel: PanelContainer
var _modal_kind: String = ""
var _detail_entry: Dictionary = {}
var _detail_phase_idx: int = 2
var _detail_scroll: ScrollContainer = null
var _detail_keep_scroll: bool = false
var _detail_keep_scroll_restore: int = -1
var _pending_import: Dictionary = {}
var _sharing := false
var _importing := false

var _toast_panel: PanelContainer
var _toast_label: Label
var _toast_tween: Tween
var _host_suspended := false
var _host_focus_policy := FOCUS_BEHAVIOR_INHERITED


## opts 可带 commander_id（局内打开时锁定本局指挥官，只显示/应用该指挥官的构成）。
static func open_overlay(parent: Node, opts: Dictionary = {}) -> Control:
	var screen := (load(SCENE_PATH) as PackedScene).instantiate() as Control
	screen.name = "ScFleetPage"
	screen.set_meta(&"embedded", true)
	var battle_cid := str(opts.get("commander_id", "")).strip_edges()
	if not battle_cid.is_empty():
		screen.set_meta(&"battle_commander_id", battle_cid)
	screen.set_meta(&"guide_only", bool(opts.get("guide_only", false)))
	screen.z_index = 40
	parent.add_child(screen)
	screen.move_to_front()
	return screen


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	mouse_force_pass_scroll_events = false
	focus_behavior_recursive = FOCUS_BEHAVIOR_ENABLED
	FONT.load_from_settings()
	if has_meta(&"embedded"):
		_suspend_host()
	_commanders = KITS.playable_commanders()
	for row_v in _commanders:
		var row: Dictionary = row_v
		_commander_by_id[str(row.get("id", ""))] = row
	for row_v in ShipTable.rows_as_dicts():
		var row: Dictionary = row_v
		_ship_names[str(row.get("id", ""))] = str(row.get("name", ""))
	_store = Store.new()
	_api = Api.new()
	_api.name = "FleetApi"
	add_child(_api)
	var active_ref: Dictionary = _store.get_active_ref()
	_commander_id = str(active_ref.get("commander_id", ""))
	if _commander_id.is_empty() or not _commander_by_id.has(_commander_id):
		_commander_id = str(_commanders[0].get("id", "")) if not _commanders.is_empty() else ""
	var last_tab := str(_store.get_last_tab())
	_tab = Schema.TABS.find(last_tab)
	if _tab < 0:
		_tab = 0
	# 2027-01-02：官方/玩家页签是“浏览处”，默认看全部；否则当前指挥官筛选下会只看到自己那一套。
	# 只有「我的构成」页签按本局/当前指挥官定位（局内锁定本局指挥官；应用时仍只允许本局指挥官）。
	if _tab != 2:
		_commander_id = ""
	elif has_meta(&"battle_commander_id"):
		var battle_cid := str(get_meta(&"battle_commander_id", ""))
		if _commander_by_id.has(battle_cid):
			_commander_id = battle_cid
	_build_ui()
	_layout()
	resized.connect(_layout)
	if get_meta(&"guide_only", false):
		_frame.hide()
		return
	_rebuild_commander_col()
	_select_tab(_tab, true)
	if _tab == 1:
		_load_player_plans.call_deferred()
	if not _tab_buttons.is_empty():
		_focus_current_tab.call_deferred()


func _focus_current_tab() -> void:
	if is_inside_tree() and not is_queued_for_deletion() and not _modal_holder.visible:
		_tab_buttons[_tab].grab_focus()


func _suspend_host() -> void:
	var host := get_parent()
	if host == null:
		return
	var suspend: bool = host.scene_file_path == LOBBY_PATH and host.is_processing()
	if suspend:
		host.set_process(false)
		_host_suspended = true
	if host is Control:
		_host_focus_policy = (host as Control).focus_behavior_recursive
		(host as Control).focus_behavior_recursive = FOCUS_BEHAVIOR_DISABLED
	tree_exiting.connect(func() -> void:
		if is_instance_valid(host):
			if _host_suspended:
				host.set_process(true)
			if host is Control:
				(host as Control).focus_behavior_recursive = _host_focus_policy
	)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	# 编辑器（P3）盖在本页之上时由编辑器自己处理 Esc，页面不能跟着关闭
	if get_node_or_null("ScFleetEditor") != null:
		return
	if event.is_action_pressed("ui_cancel") or (
			event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE):
		get_viewport().set_input_as_handled()
		if _modal_holder != null and _modal_holder.visible:
			_close_modal()
		else:
			_back()


func _back() -> void:
	if has_meta(&"embedded"):
		queue_free()
	else:
		get_tree().change_scene_to_file(LOBBY_PATH)


# ───────────────────────── 样式 / 控件工具 ─────────────────────────

static func _box(fill: Color, stroke: Color, pad: int = 0, radius: int = 4, border: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = stroke
	sb.set_border_width_all(border)
	# [视觉纪律] 舰队构成全界面统一锐角全息语言，不再出现圆角灰框
	sb.set_corner_radius_all(0)
	if pad > 0:
		sb.content_margin_left = pad
		sb.content_margin_right = pad
		sb.content_margin_top = pad
		sb.content_margin_bottom = pad
	return sb


func _label(text: String, px: int, ink: Color, bold := false, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", BOLD if bold else REGULAR)
	FONT.fs(l, px)
	l.add_theme_color_override("font_color", ink)
	l.mouse_filter = MOUSE_FILTER_IGNORE
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = SIZE_EXPAND_FILL
	return l


func _btn(text: String, cb: Callable, min_size := Vector2(92, 36), primary := false, px := 15) -> Button:
	var b := Holo.HoloBtn.new()
	b.configure(text, px, primary, min_size)
	b.size_flags_vertical = SIZE_SHRINK_CENTER
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


static func _clear_children(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


func _hsep(ink: Color = EDGE, h := 1) -> ColorRect:
	var r := ColorRect.new()
	r.color = ink
	r.custom_minimum_size.y = h
	r.mouse_filter = MOUSE_FILTER_IGNORE
	return r


func _vsep(ink: Color = EDGE, w := 1) -> ColorRect:
	var r := ColorRect.new()
	r.color = ink
	r.custom_minimum_size.x = w
	r.mouse_filter = MOUSE_FILTER_IGNORE
	return r


# ───────────────────────── 页面骨架 ─────────────────────────

func _build_ui() -> void:
	_frame = Control.new()
	_frame.name = "Frame"
	add_child(_frame)
	var bg := Holo.HoloBox.new()
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	bg.mouse_filter = MOUSE_FILTER_IGNORE
	bg.fill = Color(0.012, 0.025, 0.046, 0.97)
	bg.edge = Color(0.62, 0.8, 0.94, 0.42)
	bg.accent = ACCENT
	bg.cut = 14.0
	bg.light_pipe = true
	bg.dot_matrix = true
	bg.grid_bg = true
	_frame.add_child(bg)

	var main := VBoxContainer.new()
	main.name = "Main"
	main.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	main.offset_left = 26
	main.offset_right = -26
	main.offset_top = 18
	main.offset_bottom = -18
	main.add_theme_constant_override("separation", 12)
	_frame.add_child(main)

	# 顶栏
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	main.add_child(header)
	var back := _btn("‹  返回  Esc", _back, Vector2(124, 42), false, 16)
	header.add_child(back)
	var title := _label("舰队构成", 30, HOLO_ICE, true)
	title.add_theme_color_override("font_outline_color", Color(ETCH_INK, .76))
	title.add_theme_constant_override("outline_size", 1)
	header.add_child(title)
	header.add_child(_label("每个指挥官一块构成板 · 最多 10 套", 14, DIM))
	var term_tag := _label("   //   TACTICAL REGISTRY", 12, Color(ACCENT, 0.65))
	term_tag.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	header.add_child(term_tag)
	var spacer := Control.new()
	spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(spacer)
	_header_account = _label("", 14, DIM)
	header.add_child(_header_account)
	main.add_child(_hsep())

	# 主体：左页签 / 指挥官列 / 内容区
	var body := HBoxContainer.new()
	body.size_flags_vertical = SIZE_EXPAND_FILL
	body.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 0)
	main.add_child(body)

	var tab_col := VBoxContainer.new()
	tab_col.custom_minimum_size.x = 152
	tab_col.add_theme_constant_override("separation", 10)
	body.add_child(tab_col)
	tab_col.add_child(_label("分类", 13, DIM_MUTED))
	for i in TAB_NAMES.size():
		var tb := _btn(TAB_NAMES[i], _select_tab.bind(i, false), Vector2(136, 46), false, 17)
		tb.toggle_mode = false
		tab_col.add_child(tb)
		_tab_buttons.append(tb)
	body.add_child(_vsep(EDGE, 1))

	var cmd_scroll := ScrollContainer.new()
	cmd_scroll.custom_minimum_size.x = 196
	cmd_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cmd_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_child(cmd_scroll)
	var cmd_margin := MarginContainer.new()
	cmd_margin.size_flags_horizontal = SIZE_EXPAND_FILL
	cmd_margin.add_theme_constant_override("margin_left", 10)
	cmd_margin.add_theme_constant_override("margin_right", 10)
	cmd_margin.add_theme_constant_override("margin_top", 4)
	cmd_margin.add_theme_constant_override("margin_bottom", 4)
	cmd_scroll.add_child(cmd_margin)
	_commander_box = VBoxContainer.new()
	_commander_box.size_flags_horizontal = SIZE_EXPAND_FILL
	_commander_box.add_theme_constant_override("separation", 8)
	cmd_margin.add_child(_commander_box)
	body.add_child(_vsep(EDGE, 1))

	var content := VBoxContainer.new()
	content.size_flags_horizontal = SIZE_EXPAND_FILL
	content.size_flags_vertical = SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 8)
	body.add_child(content)
	var content_pad := MarginContainer.new()
	content_pad.size_flags_horizontal = SIZE_EXPAND_FILL
	content_pad.size_flags_vertical = SIZE_EXPAND_FILL
	content_pad.add_theme_constant_override("margin_left", 18)
	content_pad.add_theme_constant_override("margin_top", 0)
	body.remove_child(content)
	content_pad.add_child(content)
	body.add_child(content_pad)

	var head := VBoxContainer.new()
	head.add_theme_constant_override("separation", 2)
	content.add_child(head)
	_commander_title = _label("", 24, HOLO_ICE, true)
	head.add_child(_commander_title)
	_commander_desc = _label("", 14, DIM, false, true)
	head.add_child(_commander_desc)
	content.add_child(_hsep(Color(0.72, 0.84, 0.93, 0.14)))

	_toolbar = HBoxContainer.new()
	_toolbar.add_theme_constant_override("separation", 10)
	content.add_child(_toolbar)
	_search_edit = LineEdit.new()
	_search_edit.name = "Search"
	_search_edit.placeholder_text = "请输入舰队构成名称"
	_search_edit.custom_minimum_size = Vector2(300, 38)
	_search_edit.size_flags_horizontal = SIZE_EXPAND_FILL
	_search_edit.add_theme_font_override("font", REGULAR)
	FONT.fs(_search_edit, 16)
	_search_edit.add_theme_stylebox_override("normal", _box(Color("07111d"), Color(0.65, 0.78, 0.88, 0.38), 8, 4, 1))
	_search_edit.add_theme_stylebox_override("focus", _box(Color("07111d"), ACCENT, 8, 4, 1))
	_search_edit.add_theme_color_override("font_color", TEXT)
	_search_edit.add_theme_color_override("font_placeholder_color", DIM_MUTED)
	_search_edit.add_theme_color_override("caret_color", ACCENT)
	_search_edit.text_changed.connect(_on_search_changed)
	_toolbar.add_child(_search_edit)
	_filter_btn = _btn("筛选", _toggle_filter, Vector2(76, 38))
	_toolbar.add_child(_filter_btn)
	_refresh_btn = _btn("刷新", _load_player_plans, Vector2(76, 38))
	_toolbar.add_child(_refresh_btn)

	_filter_row = HBoxContainer.new()
	_filter_row.add_theme_constant_override("separation", 8)
	content.add_child(_filter_row)
	_filter_row.add_child(_label("势力", 13, DIM))
	_filter_empire_opt = _make_option(Vector2(120, 34))
	for e in EMPIRES:
		_filter_empire_opt.add_item("全部势力" if e.is_empty() else e)
	_filter_empire_opt.item_selected.connect(_on_empire_selected)
	_filter_row.add_child(_filter_empire_opt)
	_filter_row.add_child(_label("舰船", 13, DIM))
	_filter_ship_opt = _make_option(Vector2(180, 34))
	_filter_ship_opt.add_item("全部舰船")
	_filter_ship_opt.set_item_metadata(0, "")
	for row_v in ShipTable.rows_as_dicts():
		var row: Dictionary = row_v
		var idx := _filter_ship_opt.item_count
		_filter_ship_opt.add_item("%s  %s" % [str(row.get("name", "")), str(row.get("id", ""))])
		_filter_ship_opt.set_item_metadata(idx, str(row.get("id", "")))
	_filter_ship_opt.item_selected.connect(_on_ship_selected)
	_filter_row.add_child(_filter_ship_opt)
	_filter_clear_btn = _btn("清除筛选", _clear_filters, Vector2(88, 34), false, 13)
	_filter_row.add_child(_filter_clear_btn)

	_status_label = _label("", 14, DIM, false, true)
	content.add_child(_status_label)

	_empty_label = _label("", 18, DIM, false, false)
	_empty_label.horizontal_alignment = CENTER
	_empty_label.size_flags_vertical = SIZE_EXPAND_FILL
	content.add_child(_empty_label)

	_list_scroll = ScrollContainer.new()
	_list_scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	_list_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list_scroll.follow_focus = true
	content.add_child(_list_scroll)
	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 10)
	_list_scroll.add_child(_list_box)

	_mine_footer = HBoxContainer.new()
	_mine_footer.add_theme_constant_override("separation", 10)
	content.add_child(_mine_footer)
	var foot_spacer := Control.new()
	foot_spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	_mine_footer.add_child(foot_spacer)
	_import_btn = _btn("导入构成", _import_from_clipboard, Vector2(128, 42), false, 16)
	_import_btn.tooltip_text = "读取剪贴板里的舰队构成分享码并导入"
	_mine_footer.add_child(_import_btn)
	_new_btn = _btn("新建指挥官构成", _on_new_pressed, Vector2(170, 42), true, 16)
	_mine_footer.add_child(_new_btn)

	# 弹窗层（详情 / 导入确认）
	_modal_holder = Control.new()
	_modal_holder.name = "ModalHolder"
	_modal_holder.mouse_filter = MOUSE_FILTER_IGNORE
	_modal_holder.hide()
	add_child(_modal_holder)
	_modal_shade = ColorRect.new()
	_modal_shade.color = Color(0.005, 0.015, 0.03, 0.78)
	_modal_shade.mouse_filter = MOUSE_FILTER_STOP
	_modal_shade.gui_input.connect(_on_shade_input)
	_modal_holder.add_child(_modal_shade)
	_modal_panel = PanelContainer.new()
	_modal_panel.add_theme_stylebox_override("panel", _box(Color(0.02, 0.042, 0.072, 0.985), Color(0.62, 0.8, 0.92, 0.42), 18, 6, 1))
	_modal_panel.mouse_filter = MOUSE_FILTER_STOP
	_modal_holder.add_child(_modal_panel)

	# Toast
	_toast_panel = PanelContainer.new()
	_toast_panel.name = "Toast"
	_toast_panel.mouse_filter = MOUSE_FILTER_IGNORE
	_toast_panel.anchor_left = 0.5
	_toast_panel.anchor_right = 0.5
	_toast_panel.anchor_top = 1.0
	_toast_panel.anchor_bottom = 1.0
	_toast_panel.offset_left = -320
	_toast_panel.offset_right = 320
	_toast_panel.offset_top = -116
	_toast_panel.offset_bottom = -66
	_toast_panel.add_theme_stylebox_override("panel", _box(Color(0.01, 0.02, 0.035, 0.94), ACCENT, 8, 12, 1))
	add_child(_toast_panel)
	_toast_label = _label("", 16, HOLO_ICE)
	_toast_label.horizontal_alignment = CENTER
	_toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast_panel.add_child(_toast_label)
	_toast_panel.hide()
	_update_account_label()


func _make_option(min_size: Vector2) -> OptionButton:
	var opt := OptionButton.new()
	opt.custom_minimum_size = min_size
	opt.add_theme_font_override("font", REGULAR)
	FONT.fs(opt, 14)
	opt.add_theme_color_override("font_color", TEXT)
	opt.add_theme_color_override("font_hover_color", Color.WHITE)
	opt.add_theme_stylebox_override("normal", _box(Color("07111d"), Color(0.65, 0.78, 0.88, 0.38), 8, 4, 1))
	opt.add_theme_stylebox_override("hover", _box(Color(0.085, 0.155, 0.215, 0.98), Color(0.82, 0.92, 1.0, 0.7), 8, 4, 1))
	opt.add_theme_stylebox_override("pressed", _box(Color(0.05, 0.11, 0.16, 0.98), ACCENT, 8, 4, 1))
	var popup := opt.get_popup()
	if popup != null:
		popup.add_theme_stylebox_override("panel", _box(Color("07111d"), Color(0.65, 0.78, 0.88, 0.42), 6, 4, 1))
		popup.add_theme_color_override("font_color", TEXT)
		popup.add_theme_color_override("font_hover_color", Color.WHITE)
	return opt


func _layout() -> void:
	if size.x <= 0.0 or size.y <= 0.0 or _frame == null:
		return
	var factor := minf(1.0, minf(size.x / 1860.0, size.y / 1015.0))
	_frame.size = FRAME_SIZE
	_frame.scale = Vector2.ONE * factor
	_frame.position = ((size - FRAME_SIZE * factor) * 0.5).round()
	if _modal_holder != null:
		_modal_holder.size = FRAME_SIZE
		_modal_holder.scale = Vector2.ONE * factor
		_modal_holder.position = _frame.position
		_modal_shade.position = Vector2.ZERO
		_modal_shade.size = FRAME_SIZE
		_place_modal_panel()
	queue_redraw()


func _place_modal_panel() -> void:
	if _modal_panel == null:
		return
	var panel_size := Vector2(1600, 920) if _modal_kind == "detail" else Vector2(640, 430)
	_modal_panel.size = panel_size
	_modal_panel.position = ((FRAME_SIZE - panel_size) * 0.5).round()


func _draw() -> void:
	backdrop()
	draw_rect(Rect2(Vector2.ZERO, size), Color("030913d8"))


func _update_account_label() -> void:
	if _header_account == null:
		return
	if CONTEXT.account_token.is_empty():
		_header_account.text = "未登录 · 仅浏览与本地构成"
	else:
		_header_account.text = "已登录：%s" % str(CONTEXT.account_user.get("display_id", "玩家"))


# ───────────────────────── 页签 / 指挥官列 ─────────────────────────

func _select_tab(index: int, initial: bool = false) -> void:
	_tab = clampi(index, 0, 2)
	var bcid := _battle_cid()
	if _tab != 2:
		# 官方/玩家推荐是全局浏览页，默认落回“全部指挥官”，不被当前/本局指挥官过滤成空列表。
		_commander_id = ""
	if _tab == 2 and not bcid.is_empty() and _commander_by_id.has(bcid):
		# 局内“我的构成”只管理本局指挥官的构成板。
		_commander_id = bcid
	if _tab == 2 and _commander_id.is_empty():
		_commander_id = str(_store.get_active_ref().get("commander_id", ""))
		if not _commander_by_id.has(_commander_id) and not _commanders.is_empty():
			_commander_id = str(_commanders[0].get("id", ""))
	if not _store.set_last_tab(str(Schema.TABS[_tab])):
		_toast("无法保存上次浏览的页签，请检查本地存档", true)
	for i in _tab_buttons.size():
		var b := _tab_buttons[i]
		var selected := i == _tab
		if b is Holo.HoloBtn:
			(b as Holo.HoloBtn).set_selected(selected)
	var show_player := _tab == 1
	_toolbar.visible = show_player
	_filter_row.visible = show_player and _filter_open
	_mine_footer.visible = _tab == 2
	_rebuild_commander_col()
	_refresh_list()
	if _tab == 1 and not initial:
		_load_player_plans()


func _rebuild_commander_col() -> void:
	if _commander_box == null:
		return
	_clear_children(_commander_box)
	if _tab != 2:
		var sub_all := "全部官方构成" if _tab == 0 else "查看全部投稿"
		_commander_box.add_child(_make_commander_btn("", "全部指挥官", sub_all, _commander_id.is_empty(), true))
	for row_v in _commanders:
		var row: Dictionary = row_v
		var cid := str(row.get("id", ""))
		var sub := "%s · %s" % [str(row.get("empire_cn", "")), str(row.get("bias", ""))]
		_commander_box.add_child(_make_commander_btn(cid, str(row.get("name", "")), sub, cid == _commander_id))
	if _tab == 2:
		var limit_n: int = int(_store.slot_limit())
		var n: int = int(_store.slot_count(_commander_id)) if not _commander_id.is_empty() else 0
		_commander_box.add_child(_hsep())
		var info := _label("当前构成板：%d / %d" % [n, limit_n], 13, AMBER, true)
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_commander_box.add_child(info)
		# 10 格槽位指示条：已用=冰蓝实心，当前应用=琥珀，空槽=暗描边
		var active_lid := ""
		var aref: Dictionary = _store.get_active_ref()
		if str(aref.get("commander_id", "")) == _commander_id:
			active_lid = str(aref.get("local_id", ""))
		var pips := HBoxContainer.new()
		pips.add_theme_constant_override("separation", 4)
		_commander_box.add_child(pips)
		for i in limit_n:
			var pip := Holo.HoloBox.new()
			pip.custom_minimum_size = Vector2(11, 16)
			pip.light_pipe = false
			pip.cut = 2.0
			if i < n:
				pip.fill = AMBER if not active_lid.is_empty() and i == 0 else ACCENT
				pip.edge = pip.fill
			else:
				pip.fill = Color(0.04, 0.08, 0.12, 0.6)
				pip.edge = Color(ACCENT, 0.25)
			pips.add_child(pip)
		var hint := _label("点击底部虚线槽位可快速新建", 11, DIM)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_commander_box.add_child(hint)


func _make_commander_btn(cid: String, title: String, subtitle: String, selected: bool, all_mode := false) -> Button:
	var b := Holo.CommanderBtn.new()
	var face := Holo.commander_face_index(cid, _commanders) if not all_mode else 0
	var emp := ""
	if not cid.is_empty():
		var row: Dictionary = _commander_by_id.get(cid, {})
		emp = str(row.get("empire_cn", ""))
	b.setup(title, subtitle, face, emp, selected, all_mode)
	# 仅局内「我的构成」锁定本局指挥官；官方/玩家推荐允许浏览全部指挥官筛查。
	b.disabled = _tab == 2 and not _battle_cid().is_empty() and cid != _commander_id
	b.pressed.connect(_select_commander.bind(cid))
	return b


func _select_commander(cid: String) -> void:
	if _tab == 2 and (not _battle_cid().is_empty() or cid.is_empty()):
		return
	_commander_id = cid
	_rebuild_commander_col()
	_refresh_list()
	if _tab == 1:
		_load_player_plans()


func _update_head() -> void:
	var row: Dictionary = _commander_by_id.get(_commander_id, {}) if not _commander_id.is_empty() else {}
	if _tab == 1 and _commander_id.is_empty():
		_commander_title.text = "全部指挥官 · 玩家推荐"
		_commander_desc.text = "按热度从高到低排序（同热度按发布时间倒序）；左侧可切换单个指挥官。"
	elif row.is_empty():
		_commander_title.text = "未选择指挥官" if _tab == 2 else "全部指挥官"
		if _tab == 0:
			_commander_desc.text = "官方内置推荐构成（只读，应用自动入板）；点击左侧指挥官可单独筛选。"
		elif _tab == 1:
			_commander_desc.text = "玩家分享的舰队构成；按热度从高到低排序（同热度按发布时间倒序）。"
		else:
			_commander_desc.text = "选择左侧指挥官，查看并管理这块 10 槽构成板。"
	else:
		var suffix := "官方推荐" if _tab == 0 else ("我的构成" if _tab == 2 else "玩家推荐")
		_commander_title.text = "%s ｜ %s" % [str(row.get("name", "")), suffix]
		_commander_desc.text = "%s · %s ｜ %s" % [str(row.get("empire_cn", "")), str(row.get("bias", "")), str(row.get("desc", ""))]


# ───────────────────────── 数据装载 / 列表 ─────────────────────────

func _refresh_list() -> void:
	if _list_box == null:
		return
	_update_head()
	_clear_children(_list_box)
	_empty_label.hide()
	_status_label.text = ""
	_status_label.add_theme_color_override("font_color", DIM)
	var count := 0
	match _tab:
		0:
			_official_entries = _load_official_entries()
			for entry in _visible_official_entries():
				_list_box.add_child(_make_entry_card(entry))
				count += 1
			if count == 0:
				_empty_label.text = "该指挥官暂无官方推荐构成" if not _commander_id.is_empty() else "暂无官方推荐构成"
				_empty_label.show()
		1:
			if _player_loading:
				_status_label.text = "正在加载玩家推荐…"
				_status_label.add_theme_color_override("font_color", AMBER)
			elif not _player_error.is_empty():
				_status_label.text = "加载失败：%s（点「刷新」重试）" % _player_error
				_status_label.add_theme_color_override("font_color", Color("e9a9a1"))
			for entry in _visible_player_entries():
				_list_box.add_child(_make_entry_card(entry))
				count += 1
			if count == 0 and not _player_loading and _player_error.is_empty():
				_empty_label.text = "没有符合条件的玩家推荐构成" if (_filter_active() or not _search_query.strip_edges().is_empty()) else "暂无玩家推荐构成，快来投稿第一套吧"
				_empty_label.show()
		2:
			for entry in _mine_entries_marked():
				_list_box.add_child(_make_entry_card(entry))
				count += 1
			if not _commander_id.is_empty() and _store.slot_count(_commander_id) < _store.slot_limit():
				_list_box.add_child(_make_empty_slot_card())
	if _list_scroll != null:
		_list_scroll.scroll_vertical = 0


func _load_official_entries() -> Array:
	var out: Array = []
	var raw_list: Array = Official.all()
	for i in raw_list.size():
		var raw_v: Variant = raw_list[i]
		if typeof(raw_v) != TYPE_DICTIONARY:
			continue
		var raw: Dictionary = raw_v
		var plan: Dictionary = Schema.normalize_plan(raw)
		plan["source"] = "official"
		var pid := str(raw.get("id", raw.get("plan_id", ""))).strip_edges()
		if pid.is_empty():
			pid = "official_%03d" % i
		out.append({"source": "official", "id": pid, "author": "官方推荐", "uses": 0, "plan": plan})
	return out


func _visible_official_entries() -> Array:
	if _commander_id.is_empty():
		return _official_entries
	var out: Array = []
	for entry_v in _official_entries:
		var entry: Dictionary = entry_v
		if str(_entry_plan(entry).get("commander_id", "")) == _commander_id:
			out.append(entry)
	return out


func _load_player_plans() -> void:
	if _tab != 1:
		return
	_player_req += 1
	var req := _player_req
	_player_loading = true
	_player_error = ""
	_refresh_list()
	var query := {}
	if not _commander_id.is_empty():
		query["commander"] = _commander_id
	var res: Dictionary = await _api.list_plans(query)
	if req != _player_req or not is_inside_tree():
		return
	_player_loading = false
	if not bool(res.get("ok", false)):
		_player_error = str(res.get("error", "网络异常，请稍后重试"))
		_player_entries = []
		_refresh_list()
		return
	var data_v: Variant = res.get("data", {})
	var data: Dictionary = data_v if typeof(data_v) == TYPE_DICTIONARY else {}
	var plans_v: Variant = data.get("plans", [])
	var arr: Array = plans_v if typeof(plans_v) == TYPE_ARRAY else []
	var out: Array = []
	for raw_v in arr:
		if typeof(raw_v) != TYPE_DICTIONARY:
			continue
		var raw: Dictionary = raw_v
		var plan_v: Variant = raw.get("plan", {})
		if typeof(plan_v) != TYPE_DICTIONARY:
			continue
		out.append({
			"source": "player",
			"code": str(raw.get("code", "")),
			"author": str(raw.get("author", "玩家")),
			"uses": int(raw.get("uses", 0)),
			"local_id": str(raw.get("local_id", "")),
			"created_at": str(raw.get("created_at", "")),
			"plan": (plan_v as Dictionary).duplicate(true),
		})
	_player_entries = out
	_player_loaded_for = _commander_id
	_refresh_list()


func _filter_active() -> bool:
	return not _filter_empire.is_empty() or not _filter_ship.is_empty()


func _plan_ship_ids(plan: Dictionary) -> Array:
	var out: Array = []
	for ph_v in (plan.get("phases", []) if typeof(plan.get("phases", [])) == TYPE_ARRAY else []):
		if typeof(ph_v) != TYPE_DICTIONARY:
			continue
		var ph: Dictionary = ph_v
		var board_v: Variant = ph.get("board", [])
		if typeof(board_v) == TYPE_ARRAY:
			for item_v in (board_v as Array):
				if typeof(item_v) == TYPE_DICTIONARY:
					var sid := str((item_v as Dictionary).get("ship", ""))
					if not sid.is_empty() and not out.has(sid):
						out.append(sid)
		var bench_v: Variant = ph.get("bench", [])
		if typeof(bench_v) == TYPE_ARRAY:
			for raw in (bench_v as Array):
				var sid := str(raw)
				if not sid.is_empty() and not out.has(sid):
					out.append(sid)
	return out


func _visible_player_entries() -> Array:
	var out: Array = []
	var q := _search_query.strip_edges().to_lower()
	for entry_v in _player_entries:
		var entry: Dictionary = entry_v
		var plan := _entry_plan(entry)
		var cid := str(plan.get("commander_id", ""))
		if not _commander_id.is_empty() and cid != _commander_id:
			continue
		if not q.is_empty():
			var nm := str(plan.get("name", "")).to_lower()
			if nm.find(q) < 0:
				continue
		if not _filter_empire.is_empty():
			var ok_empire := false
			var crow: Dictionary = _commander_by_id.get(cid, {})
			if str(crow.get("empire_cn", "")) == _filter_empire:
				ok_empire = true
			if not ok_empire:
				for sid in _plan_ship_ids(plan):
					var srow: Dictionary = ShipTable.find_row(str(sid))
					if str(srow.get("faction", "")) == _filter_empire:
						ok_empire = true
						break
			if not ok_empire:
				continue
		if not _filter_ship.is_empty() and not _plan_ship_ids(plan).has(_filter_ship):
			continue
		out.append(entry)
	return out


func _mine_entries_marked() -> Array:
	var out: Array = []
	if _commander_id.is_empty():
		return out
	var arr: Array = _store.my_plans(_commander_id)
	var active_lid := ""
	var ref: Dictionary = _store.get_active_ref()
	if str(ref.get("commander_id", "")) == _commander_id:
		active_lid = str(ref.get("local_id", ""))
	var active_entry := {}
	var rest: Array = []
	for raw_v in arr:
		if typeof(raw_v) != TYPE_DICTIONARY:
			continue
		var raw: Dictionary = raw_v
		var plan_v: Variant = raw.get("plan", {})
		if typeof(plan_v) != TYPE_DICTIONARY:
			continue
		var entry := {
			"source": "mine", "local_id": str(raw.get("local_id", "")),
			"kind": str(raw.get("kind", "mine_new")), "source_ref": str(raw.get("source_ref", "")),
			"saved_at": int(raw.get("saved_at", 0)),
			"plan": (plan_v as Dictionary).duplicate(true),
		}
		if str(entry["local_id"]) == active_lid:
			active_entry = entry
		else:
			rest.append(entry)
	rest.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("saved_at", 0)) > int(b.get("saved_at", 0)))
	if not active_entry.is_empty():
		out.append(active_entry)
	out.append_array(rest)
	return out


# ───────────────────────── 卡片 ─────────────────────────

func _battle_cid() -> String:
	return str(get_meta(&"battle_commander_id", "")) if has_meta(&"battle_commander_id") else ""


func _entry_plan(entry: Dictionary) -> Dictionary:
	var pv: Variant = entry.get("plan", {})
	return pv if typeof(pv) == TYPE_DICTIONARY else {}


func _entry_author(entry: Dictionary) -> String:
	var src := str(entry.get("source", ""))
	if src == "official":
		return "官方推荐"
	if src == "mine":
		return "我的构成"
	return str(entry.get("author", "玩家"))


func _entry_title(entry: Dictionary) -> String:
	var plan := _entry_plan(entry)
	return str(plan.get("name", "未命名构成"))


func _heat_text(uses: int) -> String:
	if uses >= 10000:
		return "热度 %.1f万" % (float(uses) / 10000.0)
	return "热度 %d" % maxi(0, uses)


func _cover_ship(plan: Dictionary) -> String:
	var cover := str(plan.get("cover", "")).strip_edges()
	if not cover.is_empty() and ShipTable.find_row(cover).size() > 0:
		return cover
	var phases_v: Variant = plan.get("phases", [])
	if typeof(phases_v) == TYPE_ARRAY and (phases_v as Array).size() >= 3 and typeof((phases_v as Array)[2]) == TYPE_DICTIONARY:
		var board_v: Variant = ((phases_v as Array)[2] as Dictionary).get("board", [])
		if typeof(board_v) == TYPE_ARRAY and not (board_v as Array).is_empty():
			var first: Variant = (board_v as Array)[0]
			if typeof(first) == TYPE_DICTIONARY:
				return str((first as Dictionary).get("ship", ""))
	var ids := _plan_ship_ids(plan)
	return str(ids[0]) if not ids.is_empty() else ""


func _late_board_ships(plan: Dictionary) -> Array:
	var out: Array = []
	var phases_v: Variant = plan.get("phases", [])
	if typeof(phases_v) != TYPE_ARRAY or (phases_v as Array).size() < 3:
		return out
	var late_v: Variant = (phases_v as Array)[2]
	if typeof(late_v) != TYPE_DICTIONARY:
		return out
	var board_v: Variant = (late_v as Dictionary).get("board", [])
	if typeof(board_v) == TYPE_ARRAY:
		for item_v in (board_v as Array):
			if typeof(item_v) == TYPE_DICTIONARY:
				var sid := str((item_v as Dictionary).get("ship", ""))
				if not sid.is_empty():
					out.append(sid)
	return out


func _ship_name(sid: String) -> String:
	if sid.is_empty():
		return "—"
	if _ship_names.has(sid):
		return str(_ship_names[sid])
	var row: Dictionary = ShipTable.find_row(sid)
	return str(row.get("name", sid)) if not row.is_empty() else sid


func _ship_tex(sid: String) -> Texture2D:
	return ship_thumb(sid, 160)


func _ship_icon_rect(tex: Texture2D, sz: float, h: float = -1.0, dim := false) -> TextureRect:
	var tr := TextureRect.new()
	tr.custom_minimum_size = Vector2(sz, sz if h <= 0.0 else h)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	tr.texture = tex
	tr.mouse_filter = MOUSE_FILTER_IGNORE
	if dim:
		tr.modulate = Color(0.62, 0.68, 0.72, 1)
	return tr


func _make_entry_card(entry: Dictionary) -> Control:
	var plan := _entry_plan(entry)
	var source := str(entry.get("source", "official"))
	var core_sid := _cover_ship(plan)
	var fac := Holo.ship_faction(core_sid)
	var ec := Holo.empire_color(fac) if not fac.is_empty() else ACCENT
	var cid := str(plan.get("commander_id", ""))
	var applying: bool = source == "mine" and bool(_store.is_active(cid, str(entry.get("local_id", ""))))

	var root := Control.new()
	root.custom_minimum_size = Vector2(0, 168)
	root.size_flags_horizontal = SIZE_EXPAND_FILL
	root.mouse_filter = MOUSE_FILTER_IGNORE

	var bg := Holo.HoloBox.new()
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	bg.fill = Color(0.016, 0.034, 0.06, 0.93)
	bg.edge = Color(ec.r, ec.g, ec.b, 0.38)
	bg.accent = ec
	bg.cut = 10.0
	bg.light_pipe = true
	bg.left_bar = true
	bg.left_color = ec
	root.add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	margin.mouse_filter = MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	root.add_child(margin)

	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 18)
	margin.add_child(row)

	# 1. 封面立绘块
	var cover := Holo.CoverArt.new(core_sid)
	cover.faction = fac
	cover.custom_minimum_size = Vector2(188, 144)
	cover.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(cover)

	# 2. 中间信息：名称 + 徽章 / 简介 / 元信息 / 三阶段上阵规模
	var center := VBoxContainer.new()
	center.size_flags_horizontal = SIZE_EXPAND_FILL
	center.mouse_filter = MOUSE_FILTER_IGNORE
	center.add_theme_constant_override("separation", 6)
	row.add_child(center)

	var title_row := HBoxContainer.new()
	title_row.mouse_filter = MOUSE_FILTER_IGNORE
	title_row.add_theme_constant_override("separation", 10)
	center.add_child(title_row)
	var title := _label(_entry_title(entry), 21, HOLO_ICE, true)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.clip_text = true
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.custom_minimum_size.y = 28
	title_row.add_child(title)
	if applying:
		title_row.add_child(Holo.TagBadge.new("当前使用", AMBER))
	elif source == "official":
		title_row.add_child(Holo.TagBadge.new("官方推荐", ec))
	elif source == "player":
		title_row.add_child(Holo.TagBadge.new("玩家推荐", ec))

	var summary_text := str(plan.get("summary", "")).strip_edges()
	var sub := _label(summary_text if not summary_text.is_empty() else "暂无一句话简介", 14, TEXT if not summary_text.is_empty() else DIM_MUTED)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.max_lines_visible = 2
	center.add_child(sub)
	var vsp := Control.new()
	vsp.mouse_filter = MOUSE_FILTER_IGNORE
	vsp.size_flags_vertical = SIZE_EXPAND_FILL
	center.add_child(vsp)

	var cmd_row: Dictionary = _commander_by_id.get(cid, {})
	var cmd_name := str(cmd_row.get("name", cid))
	var meta_txt := ""
	if source == "player":
		meta_txt = "作者：" + _entry_author(entry)
	elif source == "official":
		meta_txt = "官方内置 · 只读"
	else:
		match str(entry.get("kind", "")):
			"mine_import": meta_txt = "导入构成"
			"copy_official": meta_txt = "官方收藏入板"
			"copy_share": meta_txt = "玩家收藏入板"
			_: meta_txt = "自建构成"
	var meta := _label("指挥官：%s ｜ %s ｜ 核心：%s" % [cmd_name, fac if not fac.is_empty() else "混合", _ship_name(core_sid)], 12, DIM)
	meta.clip_text = true
	center.add_child(meta)

	# 三阶段规模小指标（前排/后排分布一目了然）
	var phase_strip := HBoxContainer.new()
	phase_strip.mouse_filter = MOUSE_FILTER_IGNORE
	phase_strip.add_theme_constant_override("separation", 14)
	center.add_child(phase_strip)
	var phases_v: Variant = plan.get("phases", [])
	var pk: Array = Schema.PHASE_KEYS
	for i in 3:
		var cnt := 0
		if typeof(phases_v) == TYPE_ARRAY and i < (phases_v as Array).size() and typeof((phases_v as Array)[i]) == TYPE_DICTIONARY:
			var bv: Variant = ((phases_v as Array)[i] as Dictionary).get("board", [])
			if typeof(bv) == TYPE_ARRAY:
				cnt = (bv as Array).size()
		var plabel := str(Schema.PHASE_LABELS[str(pk[i])])
		phase_strip.add_child(_label("%s  %d 舰" % [plabel, cnt], 11, ACCENT if i == 2 else DIM))

	# 3. 迷你 4×11 真实阵型预览（后期站位，悬停每艘舰显示名称/舰级）
	var form_col := VBoxContainer.new()
	form_col.custom_minimum_size.x = 352
	form_col.size_flags_vertical = SIZE_SHRINK_CENTER
	form_col.mouse_filter = MOUSE_FILTER_IGNORE
	form_col.add_theme_constant_override("separation", 5)
	row.add_child(form_col)
	var late_n: int = _late_board_ships(plan).size()
	form_col.add_child(_label("阵型预览 · 后期上阵 %d 艘（4 排 × 11 列）" % late_n, 11, DIM))
	var mini := Holo.FormationBoard.new()
	mini.setup(plan, 2, Vector2(29, 21), true, false)
	mini.size_flags_horizontal = SIZE_SHRINK_CENTER
	form_col.add_child(mini)

	# 4. 右侧操作区
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 256
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.mouse_filter = MOUSE_FILTER_IGNORE
	right.add_theme_constant_override("separation", 8)
	row.add_child(right)
	var side_txt := ""
	if source == "player":
		side_txt = _heat_text(int(entry.get("uses", 0)))
	elif source == "official":
		side_txt = "官方内置 · 只读"
	else:
		side_txt = meta_txt
	var sl := _label(side_txt, 12, AMBER if source == "player" else DIM, source == "player")
	sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(sl)

	match source:
		"official", "player":
			var bcid_apply := _battle_cid()
			var locked_other := not bcid_apply.is_empty() and cid != bcid_apply
			var b1 := HBoxContainer.new()
			b1.alignment = BoxContainer.ALIGNMENT_END
			b1.add_theme_constant_override("separation", 8)
			right.add_child(b1)
			b1.add_child(_btn("详情", _open_detail.bind(entry), Vector2(68, 36), false, 13))
			b1.add_child(_btn("收藏", _favorite_entry.bind(entry), Vector2(68, 36), false, 13))
			var apply_btn := _btn("仅查看" if locked_other else "应用", _apply_entry.bind(entry), Vector2(92, 36), not locked_other, 13)
			apply_btn.disabled = locked_other
			b1.add_child(apply_btn)
			var hint_text := "查看完整站位与三阶段运营"
			if locked_other:
				hint_text = "本局指挥官：%s · 其他指挥官仅可查看" % str((_commander_by_id.get(bcid_apply, {}) as Dictionary).get("name", bcid_apply))
			var hint := _label(hint_text, 10, DIM_MUTED)
			hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			right.add_child(hint)
		"mine":
			var b1 := HBoxContainer.new()
			b1.alignment = BoxContainer.ALIGNMENT_END
			b1.add_theme_constant_override("separation", 8)
			right.add_child(b1)
			var ab := _btn("当前使用" if applying else "应用", _apply_entry.bind(entry), Vector2(110, 36), not applying, 13)
			ab.disabled = applying
			b1.add_child(ab)
			b1.add_child(_btn("详情", _open_detail.bind(entry), Vector2(72, 36), false, 13))
			var b2 := HBoxContainer.new()
			b2.alignment = BoxContainer.ALIGNMENT_END
			b2.add_theme_constant_override("separation", 8)
			right.add_child(b2)
			b2.add_child(_btn("编辑", _on_edit_pressed.bind(entry), Vector2(66, 34), false, 13))
			b2.add_child(_btn("分享", _share_mine.bind(entry), Vector2(66, 34), false, 13))
			var del_btn := _btn("删除", _request_delete.bind(entry), Vector2(66, 34), false, 13)
			if del_btn is Holo.HoloBtn:
				(del_btn as Holo.HoloBtn).danger = true
			b2.add_child(del_btn)
	return root


func _request_delete(entry: Dictionary) -> void:
	var plan := _entry_plan(entry)
	var cid := str(plan.get("commander_id", ""))
	var lid := str(entry.get("local_id", ""))
	if cid.is_empty() or lid.is_empty():
		_toast("找不到该构成的本地槽位", true)
		return
	_modal_kind = "delete"
	_build_modal_shell()
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	_modal_panel.add_child(root)
	root.add_child(_label("删除舰队构成", 24, HOLO_ICE, true))
	root.add_child(_hsep())
	root.add_child(_label("确定从我的构成板删除「%s」吗？" % _entry_title(entry), 18, TEXT, false, true))
	root.add_child(_label("删除后释放 1 个槽位；仅删除本机这份构成，不影响已发布到服务器的投稿。", 14, DIM, false, true))
	if _store.is_active(cid, lid):
		root.add_child(_label("注意：该构成当前正在使用，删除后将清空默认使用构成。", 14, AMBER, false, true))
	var sp := Control.new()
	sp.size_flags_vertical = SIZE_EXPAND_FILL
	root.add_child(sp)
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_END
	btns.add_theme_constant_override("separation", 12)
	root.add_child(btns)
	btns.add_child(_btn("取消", _close_modal, Vector2(108, 42), false, 16))
	var ok_btn := _btn("确认删除", _confirm_delete.bind(cid, lid), Vector2(128, 42), false, 16) as Holo.HoloBtn
	ok_btn.danger = true
	btns.add_child(ok_btn)
	_modal_holder.show()
	_place_modal_panel()
	_reflow_modal_panel.call_deferred()


func _confirm_delete(cid: String, lid: String) -> void:
	var name_txt := _entry_title(_entry_for_local(lid))
	if _store.delete_plan(cid, lid).ok:
		_close_modal()
		_rebuild_commander_col()
		_refresh_list()
		_toast("已删除构成（当前构成板 %d/%d）" % [int(_store.slot_count(cid)), _store.slot_limit()])
	else:
		_toast("删除失败，请检查本地存档", true)


func _entry_for_local(lid: String) -> Dictionary:
	for e_v in _mine_entries_marked():
		var e: Dictionary = e_v
		if str(e.get("local_id", "")) == lid:
			return e
	return {}


func _make_empty_slot_card() -> Control:
	var n: int = int(_store.slot_count(_commander_id))
	var limit_n: int = int(_store.slot_limit())
	var remain: int = maxi(0, limit_n - n)
	var wrap := VBoxContainer.new()
	wrap.size_flags_horizontal = SIZE_EXPAND_FILL
	wrap.add_theme_constant_override("separation", 8)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	wrap.add_child(head)
	head.add_child(_label("空槽位 · 还剩 %d 个位置（当前 %d / %d）" % [remain, n, limit_n], 13, DIM))
	wrap.custom_minimum_size.y = 32 + int(ceil(remain / 4.0)) * 74.0
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	wrap.add_child(grid)
	for i in range(n + 1, limit_n + 1):
		var sb := Holo.SlotBtn.new(i)
		grid.add_child(sb)
		sb.pressed.connect(_on_new_pressed)
	return wrap


func _favorite_entry(entry: Dictionary) -> void:
	var source := str(entry.get("source", ""))
	if source == "mine":
		return
	var plan := _entry_plan(entry)
	var cid := str(plan.get("commander_id", ""))
	var kind := "copy_official" if source == "official" else "copy_share"
	var ref := str(entry.get("id", "")) if source == "official" else str(entry.get("code", ""))
	var cmd_name := str((_commander_by_id.get(cid, {}) as Dictionary).get("name", cid))
	# 同一来源已经收藏过：不重复占槽，直接提示
	for raw_v in _store.my_plans(cid):
		if typeof(raw_v) != TYPE_DICTIONARY:
			continue
		var raw: Dictionary = raw_v
		if _matches_copy(raw, kind, ref, plan):
			_toast("已收藏在「%s」的构成板（%d/%d）" % [cmd_name, int(_store.slot_count(cid)), _store.slot_limit()])
			return
	var res: Dictionary = _store.add_plan(cid, plan, kind, ref)
	if not bool(res.get("ok", false)):
		if str(res.get("reason", "")) == "slots_full":
			_toast("该指挥官的构成板已满（%d/%d），请先删除一个" % [_store.slot_limit(), _store.slot_limit()], true)
		else:
			_toast("收藏失败，请检查构成数据和存储空间", true)
		return
	_toast("已收藏到「%s」的构成板（%d/%d）" % [cmd_name, int(res.get("slot_count", 0)), _store.slot_limit()])
	if _tab == 2:
		_refresh_list()
		_rebuild_commander_col()


func _matches_copy(raw: Dictionary, kind: String, ref: String, plan: Dictionary) -> bool:
	if raw.get("kind") != kind or raw.get("source_ref") != ref:
		return false
	var original := Schema.normalize_plan(plan)
	original["source"] = "mine"
	return Schema.normalize_plan(raw.get("plan", {})) == original


func _apply_entry(entry: Dictionary) -> void:
	var source := str(entry.get("source", ""))
	var plan := _entry_plan(entry)
	var cid := str(plan.get("commander_id", ""))
	var bcid_here := _battle_cid()
	if not bcid_here.is_empty() and cid != bcid_here:
		var cmd_other := str((_commander_by_id.get(cid, {}) as Dictionary).get("name", cid))
		var cmd_mine := str((_commander_by_id.get(bcid_here, {}) as Dictionary).get("name", bcid_here))
		_toast("本局指挥官是「%s」，只能应用该指挥官的构成（这套属于「%s」）" % [cmd_mine, cmd_other], true)
		return
	var pname := str(plan.get("name", "未命名构成"))
	if source == "mine":
		var lid := str(entry.get("local_id", ""))
		if _store.set_active(cid, lid):
			plan_applied.emit(plan)
			_toast("已应用构成「%s」" % pname)
			_refresh_list()
			_rebuild_commander_col()
			if _modal_holder.visible and _modal_kind == "detail":
				_open_detail(entry)
		else:
			_toast("应用失败，请检查本地存档", true)
		return

	# 官方 / 玩家：先找板上是否已有同一来源收藏，没有则复制入板（占 1 槽）
	var kind := "copy_official" if source == "official" else "copy_share"
	var ref := str(entry.get("id", "")) if source == "official" else str(entry.get("code", ""))
	var existing_lid := ""
	for raw_v in _store.my_plans(cid):
		if typeof(raw_v) != TYPE_DICTIONARY:
			continue
		var raw: Dictionary = raw_v
		if _matches_copy(raw, kind, ref, plan):
			existing_lid = str(raw.get("local_id", ""))
			break
	if existing_lid.is_empty():
		var res: Dictionary = _store.add_plan(cid, plan, kind, ref)
		if not bool(res.get("ok", false)):
			if str(res.get("reason", "")) == "slots_full":
				_toast("该指挥官的构成板已满（%d/%d），请先删除一个再应用" % [_store.slot_limit(), _store.slot_limit()], true)
			else:
				_toast("应用失败，请检查构成数据和存储空间", true)
			return
		existing_lid = str(res.get("local_id", ""))
	if not _store.set_active(cid, existing_lid):
		_toast("应用失败，无法写入本地存档", true)
		return
	plan_applied.emit(_store.find_plan(cid, existing_lid))
	_commander_id = cid
	_rebuild_commander_col()
	_refresh_list()
	if source != "player":
		_toast("已应用构成「%s」" % pname)
		if _modal_holder.visible and _modal_kind == "detail":
			_open_detail(entry)
		return

	# 玩家推荐：本地应用成功后调用 apply 尝试计 1 次热度（失败不阻断）
	var code := str(entry.get("code", ""))
	var res2: Dictionary = await _api.apply_code(code)
	if not is_inside_tree():
		return
	if not bool(res2.get("ok", false)):
		_toast("已应用构成「%s」（热度未计入：%s）" % [pname, str(res2.get("error", "网络异常"))])
	else:
		var d_v: Variant = res2.get("data", {})
		var d: Dictionary = d_v if typeof(d_v) == TYPE_DICTIONARY else {}
		entry["uses"] = int(d.get("uses", entry.get("uses", 0)))
		var reason := str(d.get("reason", ""))
		if bool(d.get("counted", false)):
			_toast("已应用「%s」，热度 +1（今日还可贡献 %d 次）" % [pname, int(d.get("remaining", 0))])
		elif reason == "login_required":
			_toast("已应用「%s」；未登录，本次不计热度" % pname)
		elif reason == "daily_limit":
			_toast("已应用「%s」；今日热度贡献已达上限（10 次）" % pname)
		elif reason == "self":
			_toast("已应用「%s」（自己的投稿不计热度）" % pname)
		else:
			_toast("已应用构成「%s」" % pname)
	_refresh_list()
	if _modal_holder.visible and _modal_kind == "detail" and is_same(_detail_entry, entry):
		_open_detail(entry)


func _share_mine(entry: Dictionary) -> void:
	if _sharing:
		return
	if CONTEXT.account_token.is_empty():
		_toast("请先登录游戏账号后再分享", true)
		return
	var plan := _entry_plan(entry).duplicate(true)
	if str(plan.get("commander_note", "")).strip_edges().is_empty():
		_toast("分享前请先填写指挥官描述（我的构成 → 编辑 → 进阶编辑 → 编辑构成说明）", true)
		return
	var lid := str(entry.get("local_id", ""))
	_sharing = true
	var res: Dictionary = await _api.submit_plan(lid, plan)
	_sharing = false
	if not is_inside_tree():
		return
	if not bool(res.get("ok", false)):
		_toast("分享失败：%s" % str(res.get("error", "网络异常")), true)
		return
	var data_v: Variant = res.get("data", {})
	var data: Dictionary = data_v if typeof(data_v) == TYPE_DICTIONARY else {}
	var code := str(data.get("code", ""))
	var author := str(CONTEXT.account_user.get("display_id", "玩家"))
	var text := Share.format_share_text(author, str(plan.get("name", "")), code)
	DisplayServer.clipboard_set(text)
	_toast("分享码已复制：%s" % code)


func _on_edit_pressed(entry: Dictionary) -> void:
	var lid := str(entry.get("local_id", ""))
	if lid.is_empty():
		_toast("编辑失败：找不到该本地构成", true)
		return
	_open_editor({
		"commander_id": str(_entry_plan(entry).get("commander_id", _commander_id)),
		"local_id": lid,
		"plan": _entry_plan(entry).duplicate(true),
	})


func _on_new_pressed() -> void:
	if _commander_id.is_empty():
		_toast("请先在左侧选择一位指挥官", true)
		return
	if not _store.can_add(_commander_id):
		_toast("该指挥官的构成板已满（10/10），请先删除一个", true)
		return
	_open_editor({"commander_id": _commander_id, "local_id": "", "plan": {}})


## 打开 P3 编辑器（挂在构成页之上）；保存/关闭后重读本地存档刷新列表与槽位。
func _open_editor(opts: Dictionary) -> void:
	if get_node_or_null("ScFleetEditor") != null:
		return
	var script := load(EDITOR_SCRIPT)
	if script == null:
		_toast("编辑器资源缺失，无法打开", true)
		return
	opts["on_saved"] = Callable(self, "_on_editor_saved")
	opts["on_closed"] = Callable(self, "_on_editor_closed")
	script.call("open_overlay", self, opts)


func _on_editor_saved(cid: String, _lid: String) -> void:
	_store.reload()
	if not cid.is_empty():
		_commander_id = cid
	if _tab != 2:
		_select_tab(2, true)
	else:
		_rebuild_commander_col()
		_refresh_list()
	if _modal_holder != null and _modal_holder.visible:
		_close_modal()


func _on_editor_closed() -> void:
	_store.reload()
	_rebuild_commander_col()
	_refresh_list()


func _import_from_clipboard() -> void:
	if _importing:
		return
	var clip := DisplayServer.clipboard_get()
	var parsed := Share.parse_share_text(clip)
	if not bool(parsed.get("ok", false)):
		if str(parsed.get("reason", "")) == "other_game":
			_toast("这是王者万象棋的分享码，无法导入", true)
		else:
			_toast("构成导入失败，请确认是否复制了正确的构成码", true)
		return
	var code := str(parsed.get("code", ""))
	_importing = true
	var res: Dictionary = await _api.get_by_code(code)
	_importing = false
	if not is_inside_tree():
		return
	if not bool(res.get("ok", false)):
		if int(res.get("status", 0)) == 404:
			_toast("构成导入失败，请确认是否复制了正确的构成码", true)
		else:
			_toast("构成导入失败：%s" % str(res.get("error", "网络异常")), true)
		return
	_hide_toast()
	var data_v: Variant = res.get("data", {})
	var data: Dictionary = data_v if typeof(data_v) == TYPE_DICTIONARY else {}
	var view_v: Variant = data.get("plan", {})
	if typeof(view_v) != TYPE_DICTIONARY:
		_toast("构成导入失败，请确认是否复制了正确的构成码", true)
		return
	var view: Dictionary = view_v
	var plan_v: Variant = view.get("plan", {})
	if typeof(plan_v) != TYPE_DICTIONARY:
		_toast("构成导入失败，请确认是否复制了正确的构成码", true)
		return
	_open_import_confirm(code, view, plan_v)


func _open_import_confirm(code: String, view: Dictionary, plan: Dictionary) -> void:
	_pending_import = {"code": code, "view": view, "plan": plan}
	_modal_kind = "confirm"
	_build_modal_shell()
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	_modal_panel.add_child(root)
	root.add_child(_label("导入舰队构成", 24, HOLO_ICE, true))
	root.add_child(_hsep())
	var cid := str(plan.get("commander_id", ""))
	var cmd_name := str((_commander_by_id.get(cid, {}) as Dictionary).get("name", cid if not cid.is_empty() else "未知指挥官"))
	root.add_child(_label("构成名：%s" % str(plan.get("name", "未命名构成")), 18, TEXT, true))
	root.add_child(_label("作者：%s　｜　指挥官：%s" % [str(view.get("author", "玩家")), cmd_name], 15, DIM))
	var summary := str(plan.get("summary", "")).strip_edges()
	var sl := _label("简介：%s" % (summary if not summary.is_empty() else "暂无简介"), 15, DIM, false, true)
	root.add_child(sl)
	var n: int = int(_store.slot_count(cid))
	root.add_child(_label("导入后存入该指挥官的构成板（当前 %d / %d，占 1 槽）" % [n, _store.slot_limit()], 14, AMBER, false, true))
	var sp := Control.new()
	sp.size_flags_vertical = SIZE_EXPAND_FILL
	root.add_child(sp)
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 12)
	btns.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(btns)
	btns.add_child(_btn("取消", _close_modal, Vector2(104, 42), false, 16))
	btns.add_child(_btn("确认导入", _confirm_import, Vector2(132, 42), true, 16))
	_modal_holder.show()
	_place_modal_panel()
	# 自动换行 Label 的 min 高度依赖首次布局后的实际宽度：等布局稳定后再按设计尺寸收一次
	_reflow_modal_panel.call_deferred()


## 首帧布局稳定后再把弹窗收回设计尺寸（防止 autowrap Label 在宽度 0 时撑高 min）。
func _reflow_modal_panel() -> void:
	if _modal_panel == null or _modal_holder == null or not _modal_holder.visible:
		return
	_place_modal_panel()
	_place_modal_panel.call_deferred()


func _confirm_import() -> void:
	if _pending_import.is_empty():
		return
	var plan_v: Variant = _pending_import.get("plan", {})
	var plan: Dictionary = plan_v if typeof(plan_v) == TYPE_DICTIONARY else {}
	var view_v: Variant = _pending_import.get("view", {})
	var view: Dictionary = view_v if typeof(view_v) == TYPE_DICTIONARY else {}
	var cid := str(plan.get("commander_id", ""))
	if cid != str(get_meta(&"battle_commander_id", cid)):
		_close_modal()
		_toast("对局中只能导入当前指挥官的构成", true)
		return
	if not Schema.is_valid_commander_id(cid):
		_close_modal()
		_toast("构成导入失败：所属指挥官不存在", true)
		return
	var code := str(_pending_import.get("code", ""))
	var res: Dictionary = _store.add_plan(cid, plan, "mine_import", code)
	if not bool(res.get("ok", false)):
		_close_modal()
		if str(res.get("reason", "")) == "slots_full":
			_toast("该指挥官的构成板已满（10/10），请先删除一个", true)
		else:
			_toast("构成导入失败，请确认是否复制了正确的构成码", true)
		return
	_close_modal()
	var cmd_name := str((_commander_by_id.get(cid, {}) as Dictionary).get("name", cid))
	_toast("已导入「%s」到「%s」的构成板（%d/%d）" % [str(plan.get("name", "构成")), cmd_name, int(res.get("slot_count", 0)), _store.slot_limit()])
	_tab = 2
	_store.set_last_tab("mine")
	_commander_id = cid
	_select_tab(2, false)


# ───────────────────────── 弹窗：详情 ─────────────────────────

func _build_modal_shell() -> void:
	_clear_children(_modal_panel)
	_place_modal_panel()


func _on_shade_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_close_modal()


func _close_modal() -> void:
	if get_meta(&"guide_only", false):
		_back()
		return
	_modal_holder.hide()
	_modal_kind = ""
	_detail_entry = {}
	_pending_import = {}
	_clear_children(_modal_panel)


func open_plan_detail(entry: Dictionary) -> void:
	_open_detail(entry)


func _open_detail(entry: Dictionary) -> void:
	_detail_entry = entry
	_modal_kind = "detail"
	if not _detail_keep_scroll:
		_detail_phase_idx = 2
		_detail_scroll = null
	_build_modal_shell()
	_detail_keep_scroll = false
	var plan := _entry_plan(entry)
	var source := str(entry.get("source", ""))
	var cid_detail := str(plan.get("commander_id", ""))
	var cmd_row: Dictionary = _commander_by_id.get(cid_detail, {}) if _commander_by_id.has(cid_detail) else {}
	var core_sid := _cover_ship(plan)
	var fac := Holo.ship_faction(core_sid)
	var ec := Holo.empire_color(fac) if not fac.is_empty() else ACCENT

	_modal_panel.add_theme_stylebox_override("panel", _box(Color(0.012, 0.026, 0.046, 0.985), Color(ec.r, ec.g, ec.b, 0.45), 22, 0, 1))

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	_modal_panel.add_child(root)

	# 顶部标题栏：圆形指挥官头像 + 名称徽章 + 势力/核心信息 + 简介 + 关闭
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	root.add_child(top)
	var avatar_frame := PanelContainer.new()
	avatar_frame.custom_minimum_size = Vector2(76, 76)
	avatar_frame.add_theme_stylebox_override("panel", _box(Color(0.03, 0.06, 0.1, 0.95), Color(ec, 0.8), 3, 0, 1))
	avatar_frame.size_flags_vertical = SIZE_SHRINK_CENTER
	top.add_child(avatar_frame)
	var avatar_tex := TextureRect.new()
	avatar_tex.texture = commander_face_tex(Holo.commander_face_index(cid_detail, _commanders))
	avatar_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	avatar_tex.mouse_filter = MOUSE_FILTER_IGNORE
	avatar_frame.add_child(avatar_tex)

	var head_v := VBoxContainer.new()
	head_v.size_flags_horizontal = SIZE_EXPAND_FILL
	head_v.add_theme_constant_override("separation", 4)
	top.add_child(head_v)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 12)
	head_v.add_child(title_row)
	var ttl := _label(_entry_title(entry), 27, HOLO_ICE, true)
	ttl.size_flags_horizontal = SIZE_EXPAND_FILL
	ttl.clip_text = true
	title_row.add_child(ttl)
	if source == "player":
		title_row.add_child(Holo.TagBadge.new(_heat_text(int(entry.get("uses", 0))), AMBER))
	elif source == "official":
		title_row.add_child(Holo.TagBadge.new("官方推荐 · 只读", ec))
	else:
		title_row.add_child(Holo.TagBadge.new("我的构成", ec))

	var meta_parts: Array = []
	if not cmd_row.is_empty():
		meta_parts.append("指挥官：%s · %s" % [str(cmd_row.get("name", cid_detail)), str(cmd_row.get("empire_cn", ""))])
	if source == "player":
		meta_parts.append("作者：%s" % _entry_author(entry))
	meta_parts.append("核心舰：%s" % _ship_name(core_sid))
	head_v.add_child(_label("   ｜   ".join(meta_parts), 14, ACCENT))
	var summary := str(plan.get("summary", "")).strip_edges()
	if not summary.is_empty():
		head_v.add_child(_label(summary, 14, DIM, false, true))

	top.add_child(_btn("×", _close_modal, Vector2(46, 38), false, 20))
	root.add_child(_hsep(Color(ec, 0.35)))

	# 中部滚动区
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	_detail_scroll = scroll

	var body := HBoxContainer.new()
	body.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 20)
	scroll.add_child(body)

	# ── 左列：阶段时间轴 + 对应阶段大棋盘 + 舰名图例 + 备选 + 该阶段运营说明 ──
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 722
	left.add_theme_constant_override("separation", 10)
	body.add_child(left)
	var lhead := HBoxContainer.new()
	lhead.add_theme_constant_override("separation", 12)
	left.add_child(lhead)
	lhead.add_child(_label("战术阵型与运营节奏", 18, HOLO_ICE, true))
	lhead.add_child(_label("点击阶段标签切换站位（我方半场 4 排 × 11 列）", 12, DIM))

	var pk: Array = Schema.PHASE_KEYS
	var pbounds: Variant = Schema.safe_phase_bounds(plan.get("phase_bounds"))
	var phases_v: Variant = plan.get("phases", [])
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 8)
	left.add_child(tab_row)
	for i in 3:
		var ph: Dictionary = (phases_v as Array)[i] if typeof(phases_v) == TYPE_ARRAY and i < (phases_v as Array).size() and typeof((phases_v as Array)[i]) == TYPE_DICTIONARY else {}
		var label := str(ph.get("label", str(Schema.PHASE_LABELS[str(pk[i])])))
		var rounds := str(ph.get("rounds", Schema.phase_rounds_text(pbounds, str(pk[i]))))
		var tb := _btn("%s  ·  %s" % [label, rounds], _on_detail_phase_picked.bind(entry, i), Vector2(0, 46), false, 15) as Holo.HoloBtn
		tb.size_flags_horizontal = SIZE_EXPAND_FILL
		tb.size_flags_vertical = Control.SIZE_FILL
		tb.selected = (i == _detail_phase_idx)
		tab_row.add_child(tb)

	var cur_ph: Dictionary = (phases_v as Array)[_detail_phase_idx] if typeof(phases_v) == TYPE_ARRAY and _detail_phase_idx < (phases_v as Array).size() and typeof((phases_v as Array)[_detail_phase_idx]) == TYPE_DICTIONARY else {}
	var cur_label := str(cur_ph.get("label", str(Schema.PHASE_LABELS[str(pk[_detail_phase_idx])])))

	var board_bg := PanelContainer.new()
	board_bg.size_flags_horizontal = SIZE_EXPAND_FILL
	board_bg.add_theme_stylebox_override("panel", _box(Color(0.014, 0.03, 0.052, 0.94), Color(ec.r, ec.g, ec.b, 0.36), 10, 0, 1))
	left.add_child(board_bg)
	var bc := CenterContainer.new()
	board_bg.add_child(bc)
	var board := Holo.FormationBoard.new()
	board.setup(plan, _detail_phase_idx, Vector2(57, 50), false, false)
	bc.add_child(board)

	# 上阵舰船图例（舰级色边小方块 + 舰名，一次认全棋子）
	var cur_board_v: Variant = cur_ph.get("board", [])
	var legend := HFlowContainer.new()
	legend.add_theme_constant_override("h_separation", 6)
	legend.add_theme_constant_override("v_separation", 6)
	left.add_child(legend)
	if typeof(cur_board_v) == TYPE_ARRAY:
		for item_v in (cur_board_v as Array):
			if typeof(item_v) != TYPE_DICTIONARY:
				continue
			var sid := str((item_v as Dictionary).get("ship", ""))
			if sid.is_empty():
				continue
			var tc := Holo.ship_tier_color(sid)
			var chip := PanelContainer.new()
			chip.tooltip_text = Holo.ShipChip.ship_tip(sid)
			chip.add_theme_stylebox_override("panel", _box(Color(tc.r, tc.g, tc.b, 0.10), Color(tc.r, tc.g, tc.b, 0.42), 5, 0, 1))
			var ch := HBoxContainer.new()
			ch.add_theme_constant_override("separation", 4)
			chip.add_child(ch)
			ch.add_child(_ship_icon_rect(_ship_tex(sid), 24, 20))
			ch.add_child(_label(_ship_name(sid), 11, TEXT))
			legend.add_child(chip)

	left.add_child(_bench_row("本阶段备选：", _phase_bench(plan, _detail_phase_idx)))

	var note_box := PanelContainer.new()
	note_box.size_flags_horizontal = SIZE_EXPAND_FILL
	note_box.add_theme_stylebox_override("panel", _box(Color(0.028, 0.065, 0.10, 0.88), Color(ec.r, ec.g, ec.b, 0.40), 12, 0, 1))
	left.add_child(note_box)
	var nv := VBoxContainer.new()
	nv.add_theme_constant_override("separation", 5)
	note_box.add_child(nv)
	nv.add_child(_label("%s · 运营要点（%s）" % [cur_label, str(cur_ph.get("rounds", Schema.phase_rounds_text(pbounds, str(pk[_detail_phase_idx]))))], 14, ec, true))
	var pnote := str(cur_ph.get("note", "")).strip_edges()
	nv.add_child(_label(pnote if not pnote.is_empty() else "本阶段暂无运营说明。", 13, TEXT if not pnote.is_empty() else DIM_MUTED, false, true))

	# ── 右列：2×2 解读卡 + 支援牌 / 效应牌 / 指挥官描述 ──
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 680
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 9)
	body.add_child(right)

	right.add_child(_label("舰队思路与解读", 18, HOLO_ICE, true))
	var th_v: Variant = plan.get("thoughts", {})
	var th: Dictionary = th_v if typeof(th_v) == TYPE_DICTIONARY else {}
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	right.add_child(grid)
	var any_th := false
	for pair in [["idea", "舰队思路"], ["position", "站位解读"], ["equip", "装备解读"], ["counter", "克制关系"]]:
		var txt := str(th.get(pair[0], "")).strip_edges()
		if txt.is_empty():
			continue
		any_th = true
		var tcard := PanelContainer.new()
		tcard.size_flags_horizontal = SIZE_EXPAND_FILL
		tcard.add_theme_stylebox_override("panel", _box(Color(0.022, 0.048, 0.082, 0.92), Color(ec.r, ec.g, ec.b, 0.28), 12, 0, 1))
		var tv := VBoxContainer.new()
		tv.add_theme_constant_override("separation", 6)
		tcard.add_child(tv)
		tv.add_child(_label(str(pair[1]), 14, ec, true))
		tv.add_child(_label(txt, 13, TEXT, false, true))
		grid.add_child(tcard)
	if not any_th:
		right.add_child(_label("暂无解读文本", 14, DIM_MUTED))

	var supports_v: Variant = plan.get("supports", [])
	var supports: Array = supports_v if typeof(supports_v) == TYPE_ARRAY else []
	if not supports.is_empty():
		right.add_child(_hsep(Color(ec.r, ec.g, ec.b, 0.2)))
		right.add_child(_label("推荐支援牌", 17, HOLO_ICE, true))
		right.add_child(_recommend_row(supports, "support"))
		var snote := str(plan.get("supports_note", "")).strip_edges()
		if not snote.is_empty():
			right.add_child(_label(snote, 13, DIM, false, true))
	var effects_v: Variant = plan.get("effects", [])
	var effects: Array = effects_v if typeof(effects_v) == TYPE_ARRAY else []
	if not effects.is_empty():
		right.add_child(_hsep(Color(ec.r, ec.g, ec.b, 0.2)))
		right.add_child(_label("推荐效应牌", 17, HOLO_ICE, true))
		right.add_child(_recommend_row(effects, "effect"))
		var enote := str(plan.get("effects_note", "")).strip_edges()
		if not enote.is_empty():
			right.add_child(_label(enote, 13, DIM, false, true))
	var cnote := str(plan.get("commander_note", "")).strip_edges()
	if not cnote.is_empty():
		right.add_child(_hsep(Color(ec.r, ec.g, ec.b, 0.2)))
		right.add_child(_label("指挥官描述", 17, HOLO_ICE, true))
		right.add_child(_label(cnote, 13, DIM, false, true))

	# 底部固定操作栏（不随滚动区滚动）
	root.add_child(_hsep(Color(ec.r, ec.g, ec.b, 0.3)))
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 10)
	root.add_child(bottom)
	if get_meta(&"guide_only", false):
		bottom.add_child(_btn("关闭攻略", _close_modal, Vector2(150, 44), true, 16))
	elif source == "official" or source == "player":
		bottom.add_child(_btn("收藏到构成板", _favorite_entry.bind(entry), Vector2(150, 44), false, 15))
	elif source == "mine":
		bottom.add_child(_btn("编辑", _on_edit_pressed.bind(entry), Vector2(100, 44), false, 15))
		bottom.add_child(_btn("分享构成码", _share_mine.bind(entry), Vector2(132, 44), false, 15))
		var del_b := _btn("删除", _request_delete.bind(entry), Vector2(100, 44), false, 15)
		if del_b is Holo.HoloBtn:
			(del_b as Holo.HoloBtn).danger = true
		bottom.add_child(del_b)
	var sp := Control.new()
	sp.size_flags_horizontal = SIZE_EXPAND_FILL
	bottom.add_child(sp)
	if not get_meta(&"guide_only", false):
		var applying: bool = source == "mine" and bool(_store.is_active(cid_detail, str(entry.get("local_id", ""))))
		var apply_btn := _btn("当前使用中" if applying else "应用构成", _apply_entry.bind(entry), Vector2(150, 44), true, 16)
		apply_btn.disabled = applying
		bottom.add_child(apply_btn)
	_modal_holder.show()
	_place_modal_panel()
	_reflow_modal_panel.call_deferred()
	if _detail_keep_scroll_restore >= 0:
		var target_v := _detail_keep_scroll_restore
		_detail_keep_scroll_restore = -1
		scroll.set_deferred("scroll_vertical", target_v)


func _on_detail_phase_picked(entry: Dictionary, idx: int) -> void:
	if _detail_scroll != null and is_instance_valid(_detail_scroll):
		_detail_keep_scroll_restore = _detail_scroll.scroll_vertical
	_detail_phase_idx = clampi(idx, 0, 2)
	_detail_keep_scroll = true
	_open_detail(entry)


func _phase_bench(plan: Dictionary, phase_idx: int) -> Array:
	var out: Array = []
	var phases_v: Variant = plan.get("phases", [])
	if typeof(phases_v) == TYPE_ARRAY and phase_idx >= 0 and phase_idx < (phases_v as Array).size() and typeof((phases_v as Array)[phase_idx]) == TYPE_DICTIONARY:
		var bv: Variant = ((phases_v as Array)[phase_idx] as Dictionary).get("bench", [])
		if typeof(bv) == TYPE_ARRAY:
			for raw in (bv as Array):
				var sid := str(raw).strip_edges()
				if not sid.is_empty():
					out.append(sid)
	return out


func _bench_row(prefix: String, bench: Array) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.add_child(_label(prefix, 14, DIM))
	if bench.is_empty():
		h.add_child(_label("无", 14, DIM_MUTED))
	else:
		for sid_v in bench:
			var sid := str(sid_v)
			var chip := PanelContainer.new()
			chip.add_theme_stylebox_override("panel", _box(Color(0.035, 0.07, 0.11, 0.9), Color(0.65, 0.78, 0.88, 0.3), 4, 3, 1))
			var ch := HBoxContainer.new()
			ch.add_theme_constant_override("separation", 4)
			chip.add_child(ch)
			ch.add_child(_ship_icon_rect(_ship_tex(sid), 30, 24))
			ch.add_child(_label(_ship_name(sid), 13, TEXT))
			h.add_child(chip)
	return h


func _recommend_name(id: String, kind: String) -> String:
	if kind == "support":
		var row: Dictionary = SupportTable.find(id)
		return str(row.get("name", id)) if not row.is_empty() else id
	var erow: Dictionary = EffectTable.find(id)
	return str(erow.get("name", id)) if not erow.is_empty() else id


func _recommend_row(ids: Array, kind: String) -> Control:
	var wrap := HFlowContainer.new()
	wrap.add_theme_constant_override("h_separation", 12)
	wrap.add_theme_constant_override("v_separation", 8)
	for id_v in ids:
		var id := str(id_v)
		var chip := PanelContainer.new()
		chip.add_theme_stylebox_override("panel", _box(Color(0.04, 0.085, 0.13, 0.95), Color(ACCENT if kind == "support" else AMBER, 0.5), 6, 6, 1))
		var ch := HBoxContainer.new()
		ch.add_theme_constant_override("separation", 8)
		chip.add_child(ch)
		var icon := TextureRect.new()
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		icon.custom_minimum_size = Vector2(40, 40)
		icon.mouse_filter = MOUSE_FILTER_IGNORE
		var tip := _recommend_name(id, kind)
		if kind == "support":
			var srow: Dictionary = SupportTable.find(id)
			if not srow.is_empty():
				icon.texture = HARDWARE.display_texture(HARDWARE.support_texture(srow))
				tip += "\n" + str(srow.get("desc", srow.get("text", "")))
		else:
			var erow: Dictionary = EffectTable.find(id)
			if not erow.is_empty():
				icon.texture = HARDWARE.tactic_texture(erow)
				tip += "\n" + str(erow.get("text", ""))
		chip.tooltip_text = tip
		ch.add_child(icon)
		var nv := VBoxContainer.new()
		nv.alignment = BoxContainer.ALIGNMENT_CENTER
		nv.add_theme_constant_override("separation", 1)
		nv.add_child(_label(_recommend_name(id, kind), 14, TEXT, true))
		if kind == "effect":
			var er: Dictionary = EffectTable.find(id)
			if not er.is_empty():
				nv.add_child(_label("T%s 效应牌" % str(er.get("tier", 1)), 11, AMBER))
		ch.add_child(nv)
		wrap.add_child(chip)
	return wrap


# ───────────────────────── 搜索 / 筛选 / Toast ─────────────────────────

func _on_search_changed(text: String) -> void:
	_search_query = text
	if _tab == 1:
		_refresh_list()


func _toggle_filter() -> void:
	_filter_open = not _filter_open
	_filter_row.visible = _tab == 1 and _filter_open


func _on_empire_selected(index: int) -> void:
	_filter_empire = str(EMPIRES[index]) if index >= 0 and index < EMPIRES.size() else ""
	if _tab == 1:
		_refresh_list()


func _on_ship_selected(index: int) -> void:
	var md: Variant = _filter_ship_opt.get_item_metadata(index)
	_filter_ship = str(md) if md != null else ""
	if _tab == 1:
		_refresh_list()


func _clear_filters() -> void:
	_filter_empire = ""
	_filter_ship = ""
	_filter_empire_opt.select(0)
	_filter_ship_opt.select(0)
	if _tab == 1:
		_refresh_list()


func _hide_toast() -> void:
	if _toast_panel == null:
		return
	if _toast_tween != null:
		_toast_tween.kill()
	_toast_panel.hide()


func _toast(text: String, error := false) -> void:
	if _toast_panel == null:
		return
	_toast_label.text = text
	_toast_panel.add_theme_stylebox_override("panel", _box(Color(0.16, 0.035, 0.045, 0.95) if error else Color(0.01, 0.02, 0.035, 0.94), RED if error else ACCENT, 10, 12, 1))
	_toast_panel.modulate.a = 1.0
	_toast_panel.show()
	if _toast_tween != null:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(2.6)
	_toast_tween.tween_property(_toast_panel, "modulate:a", 0.0, 0.35)
	_toast_tween.tween_callback(func() -> void: _toast_panel.hide())
