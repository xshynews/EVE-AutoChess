extends CanvasLayer

## 星舰万象棋 · 联机大厅面板（P2）
## [WHY] 不新增 autoload / class_name：大厅与账号面板都走 preload 路径，热更安全。
## 功能：在线玩家、房间列表、创建/加入/离开房间、快速匹配（休闲 2 人成局+AI 补位，排位 6 人真人）、
##       世界/房间聊天、段位与排行榜。轮询 GET /lobby/state 与 GET /chat。对局同步在 P3。
## [2027-01-01] 6 席满桌规则：休闲房 AI 补位开 ⇒ 空位算 AI 席；关 ⇒ 必须 6 真人。
##   满 6 席后仍由房主亲手点「开始对局」（不自动开局）；房间码改为「一键复制 + 从剪贴板自动填入」。

signal closed
signal request_login
signal session_changed
signal match_started(room: Dictionary)

const CONTEXT := preload("res://scripts/starchess/sc_context.gd")
const ACCOUNT := preload("res://scripts/starchess/sc_account_panel.gd")
const TOUCH := preload("res://scripts/mobile/eve_touch_ui.gd")
const FONT := preload("res://scripts/ui/eve_font.gd")
const REGULAR_FONT := preload("res://assets/fonts/XingjianSansSC-Regular.otf")
const BOLD_FONT := preload("res://assets/fonts/XingjianSansSC-Bold.otf")
const CARD_W := 1180.0
const POLL_INTERVAL := 2.5
const REQUEST_TIMEOUT := 12.0
const C_INK := Color("eef5fa")
const C_DIM := Color("93aabe")
const C_MUTED := Color("63798c")
const C_ACCENT := Color("68b5d6")
const C_OK := Color("a9d6ae")
const C_WARN := Color("e2be78")
const C_ERR := Color("e9a9a1")
const CHAT_CHANNEL_NAMES := {"world": "世界", "room": "房间"}

var _shade: ColorRect
var _card: PanelContainer
var _root: VBoxContainer
var _me_label: Label
var _close_btn: Button
# 登录提示页
var _login_page: VBoxContainer
var _login_msg: Label
var _go_login_btn: Button
# 主页面
var _main_page: HBoxContainer
var _left_holder: Control
var _lobby_view: VBoxContainer
var _room_view: VBoxContainer
var _status_label: Label
var _refresh_btn: Button
var _room_name_edit: LineEdit
var _mode_casual_btn: Button
var _mode_ranked_btn: Button
var _ai_toggle_btn: Button
var _create_btn: Button
var _rooms_scroll: ScrollContainer
var _rooms_box: VBoxContainer
var _join_code_edit: LineEdit
var _join_btn: Button
var _clip_join_btn: Button
var _queue_label: Label
var _quick_casual_btn: Button
var _quick_ranked_btn: Button
var _cancel_queue_btn: Button
var _top_label: Label
var _online_header: HBoxContainer
var _online_scroll: ScrollContainer
var _online_box: VBoxContainer
var _msg_label: Label
# 房间视图
var _room_title: Label
var _room_info: Label
var _room_code_label: Label
var _copy_code_btn: Button
var _leave_room_btn: Button
var _dissolve_btn: Button
var _start_btn: Button
var _room_ai_btn: Button
var _room_members_scroll: ScrollContainer
var _room_members_box: VBoxContainer
var _room_note: Label
var _room_phase_note: Label
# 聊天列
var _chat_col: VBoxContainer
var _chat_world_btn: Button
var _chat_room_btn: Button
var _chat_scroll: ScrollContainer
var _chat_box: VBoxContainer
var _chat_edit: LineEdit
var _chat_send_btn: Button
var _chat_hint: Label
# HTTP
var _state_http: HTTPRequest
var _chat_http: HTTPRequest
var _act_http: HTTPRequest
var _chat_send_http: HTTPRequest
var _leave_http: HTTPRequest
# 状态
var _page := "login"
var _state: Dictionary = {}
var _self_id := ""
var _in_room := false
var _was_in_room := false
var _queued := ""
var _room_mode := "casual"
var _ai_fill := true
var _chat_channel := "world"
var _chat_cache := {"world": [], "room": []}
var _chat_sig := {"world": "", "room": ""}
var _rooms_sig := ""
var _online_sig := ""
var _top_sig := ""
var _members_sig := ""
var _chat_busy := false
var _state_busy := false
var _act_busy := false
var _starting_room_code := ""
var _chat_sending := false
var _chat_refresh_pending := false
var _chat_room_code := ""
var _state_generation := 0
var _poll_accum := 0.0
var _muted_until := 0
var _chat_error_until := 0
var _match_launch_emitted := false
var _current_room: Dictionary = {}
var _dissolve_armed_until := 0


func _ready() -> void:
	name = "StarChessMultiplayer"
	layer = 84
	FONT.load_from_settings()
	_build_ui()
	_state_http = _make_http()
	_chat_http = _make_http()
	_act_http = _make_http()
	_chat_send_http = _make_http()
	_leave_http = _make_http()
	hide()
	get_viewport().size_changed.connect(_on_vp_resized)


func _make_http() -> HTTPRequest:
	var h := HTTPRequest.new()
	h.timeout = REQUEST_TIMEOUT
	add_child(h)
	return h


# ───────────────────────── 样式工具 ─────────────────────────

func _make_label(text: String, fs: int, color: Color, bold := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", BOLD_FONT if bold else REGULAR_FONT)
	l.add_theme_color_override("font_color", color)
	FONT.fs(l, fs)
	return l


func _input_box(focused: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("07101a")
	sb.border_color = C_ACCENT if focused else Color("2e4659")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	sb.content_margin_left = 10.
	sb.content_margin_right = 10.
	sb.content_margin_top = 5.
	sb.content_margin_bottom = 5.
	return sb


func _make_edit(placeholder: String, secret := false, max_len := 64) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.secret = secret
	e.max_length = max_len
	e.custom_minimum_size = Vector2(0., 40.)
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.add_theme_font_override("font", REGULAR_FONT)
	e.add_theme_color_override("font_color", C_INK)
	e.add_theme_color_override("font_placeholder_color", Color("63798c"))
	e.add_theme_color_override("caret_color", C_ACCENT)
	e.add_theme_color_override("selection_color", Color(0.41, 0.71, 0.84, 0.35))
	e.add_theme_stylebox_override("normal", _input_box(false))
	e.add_theme_stylebox_override("focus", _input_box(true))
	e.add_theme_stylebox_override("read_only", _input_box(false))
	FONT.fs(e, 15)
	return e


func _btn_box(primary: bool, hover: bool, pressed := false, disabled := false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(2)
	sb.set_border_width_all(1)
	sb.content_margin_left = 12.
	sb.content_margin_right = 12.
	sb.content_margin_top = 6.
	sb.content_margin_bottom = 6.
	if disabled:
		sb.bg_color = Color("0d1822")
		sb.border_color = Color("223646")
	elif primary:
		sb.bg_color = Color("4d9fbe") if pressed else (Color("9ad9f0") if hover else Color("68b5d6"))
		sb.border_color = Color("d8f4ff") if hover else Color("9fdff6")
	else:
		if pressed:
			sb.bg_color = Color(0.16, 0.30, 0.40, 0.75)
		elif hover:
			sb.bg_color = Color(0.14, 0.25, 0.34, 0.55)
		else:
			sb.bg_color = Color(0.05, 0.10, 0.15, 0.8)
		sb.border_color = C_ACCENT if hover else Color("38566b")
	return sb


func _make_button(text: String, primary := false, small := false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.custom_minimum_size = Vector2(0., 34. if small else 42.)
	b.add_theme_font_override("font", BOLD_FONT)
	FONT.fs(b, 13 if small else 16)
	b.add_theme_stylebox_override("normal", _btn_box(primary, false))
	b.add_theme_stylebox_override("hover", _btn_box(primary, true))
	b.add_theme_stylebox_override("pressed", _btn_box(primary, true, true))
	b.add_theme_stylebox_override("focus", _btn_box(primary, true))
	b.add_theme_stylebox_override("disabled", _btn_box(primary, false, false, true))
	var fg := Color("06131d") if primary else Color("dcecf7")
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", fg)
	b.add_theme_color_override("font_pressed_color", fg)
	b.add_theme_color_override("font_focus_color", fg)
	b.add_theme_color_override("font_hover_pressed_color", fg)
	b.add_theme_color_override("font_disabled_color", Color("587085"))
	return b


func _style_toggle(btn: Button, active: bool) -> void:
	if btn == null:
		return
	var sb := _btn_box(false, active)
	if active:
		sb.bg_color = Color(0.41, 0.71, 0.84, 0.24)
		sb.border_color = C_ACCENT
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("focus", sb)
	btn.add_theme_stylebox_override("pressed", sb)
	btn.add_theme_color_override("font_color", C_ACCENT if active else C_DIM)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_focus_color", C_ACCENT if active else C_DIM)
	btn.add_theme_color_override("font_pressed_color", C_ACCENT if active else C_DIM)


func _card_box() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("07121ceb")
	sb.border_color = Color(0.41, 0.71, 0.84, 0.55)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.shadow_color = Color(0., 0., 0., 0.55)
	sb.shadow_size = 24
	sb.content_margin_left = 30.
	sb.content_margin_right = 30.
	sb.content_margin_top = 22.
	sb.content_margin_bottom = 22.
	return sb


func _row_box() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.09, 0.14, 0.85)
	sb.border_color = Color(0.41, 0.71, 0.84, 0.16)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	sb.content_margin_left = 10.
	sb.content_margin_right = 10.
	sb.content_margin_top = 5.
	sb.content_margin_bottom = 5.
	return sb


func _section(text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	var bar := ColorRect.new()
	bar.color = C_ACCENT
	bar.custom_minimum_size = Vector2(3., 15.)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(bar)
	var lab := _make_label(text, 16, C_ACCENT, true)
	row.add_child(lab)
	return row


func _separator() -> ColorRect:
	var sep := ColorRect.new()
	sep.color = Color(0.41, 0.71, 0.84, 0.18)
	sep.custom_minimum_size = Vector2(0., 1.)
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return sep


func _make_scroll(min_h: float) -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0., min_h)
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = false
	return sc


func _clear_children(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


# ───────────────────────── 界面搭建 ─────────────────────────

func _build_ui() -> void:
	_shade = ColorRect.new()
	_shade.color = Color("020710d9")
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", _card_box())
	_card.custom_minimum_size = Vector2(0., 0.)
	add_child(_card)
	_root = VBoxContainer.new()
	_root.add_theme_constant_override("separation", 8)
	_card.add_child(_root)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 0)
	titles.add_child(_make_label("联机大厅", 28, C_INK, true))
	titles.add_child(_make_label("STAR CHESS  ·  MULTIPLAYER LOBBY", 11, C_ACCENT))
	head.add_child(titles)
	head.add_spacer(false)
	_me_label = _make_label("", 15, C_WARN, true)
	_me_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_me_label)
	_close_btn = _make_button("关闭  Esc", false, true)
	_close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_close_btn.pressed.connect(close)
	head.add_child(_close_btn)
	_root.add_child(head)
	_root.add_child(_separator())
	_build_login_page()
	_build_main_page()
	_show_login_page("")


func _build_login_page() -> void:
	_login_page = VBoxContainer.new()
	_login_page.add_theme_constant_override("separation", 14)
	_login_page.custom_minimum_size = Vector2(0., 300.)
	_root.add_child(_login_page)
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(0., 24.)
	_login_page.add_child(pad)
	var title := _make_label("联机大厅需要先登录游戏账号", 23, C_INK, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_login_page.add_child(title)
	var desc := _make_label("登录后可以查看在线玩家、创建或加入房间、快速匹配、在世界与房间公屏聊天，并记录段位。\n还没有账号？在账号面板中用管理员发放的游戏邀请码注册即可。", 15, C_DIM)
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_login_page.add_child(desc)
	_login_msg = _make_label("", 14, C_ERR)
	_login_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_login_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_login_msg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_login_page.add_child(_login_msg)
	var center := HBoxContainer.new()
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	_go_login_btn = _make_button("去登录 / 注册", true)
	_go_login_btn.custom_minimum_size = Vector2(260., 46.)
	_go_login_btn.pressed.connect(func(): request_login.emit())
	center.add_child(_go_login_btn)
	_login_page.add_child(center)


func _build_main_page() -> void:
	_main_page = HBoxContainer.new()
	_main_page.add_theme_constant_override("separation", 14)
	_root.add_child(_main_page)
	_left_holder = Control.new()
	_left_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_left_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_left_holder.size_flags_stretch_ratio = 1.55
	_main_page.add_child(_left_holder)
	_build_lobby_view()
	_build_room_view()
	_build_chat_col()
	_lobby_view.visible = true
	_room_view.visible = false
	_msg_label = _make_label("", 14, Color("9bd0e0"))
	_msg_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_msg_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_root.add_child(_msg_label)


func _build_lobby_view() -> void:
	_lobby_view = VBoxContainer.new()
	_lobby_view.add_theme_constant_override("separation", 8)
	_left_holder.add_child(_lobby_view)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	_status_label = _make_label("正在连接大厅…", 14, C_ACCENT)
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_status_label)
	_refresh_btn = _make_button("刷新", false, true)
	_refresh_btn.custom_minimum_size = Vector2(64., 30.)
	TOUCH.min_button(_refresh_btn)
	_refresh_btn.pressed.connect(_manual_refresh)
	top.add_child(_refresh_btn)
	_lobby_view.add_child(top)
	# 房间列表 + 创建
	_lobby_view.add_child(_section("房间列表"))
	var create_row := HBoxContainer.new()
	create_row.add_theme_constant_override("separation", 6)
	_room_name_edit = _make_edit("房间名（可选）", false, 20)
	_room_name_edit.custom_minimum_size = Vector2(120., 36.)
	create_row.add_child(_room_name_edit)
	_mode_casual_btn = _make_button("休闲", false, true)
	_mode_casual_btn.custom_minimum_size = Vector2(58., 36.)
	_mode_casual_btn.pressed.connect(_on_mode_pick.bind("casual"))
	create_row.add_child(_mode_casual_btn)
	_mode_ranked_btn = _make_button("排位", false, true)
	_mode_ranked_btn.custom_minimum_size = Vector2(58., 36.)
	_mode_ranked_btn.pressed.connect(_on_mode_pick.bind("ranked"))
	create_row.add_child(_mode_ranked_btn)
	_ai_toggle_btn = _make_button("空位 AI 补位：开", false, true)
	_ai_toggle_btn.pressed.connect(_on_ai_toggle)
	create_row.add_child(_ai_toggle_btn)
	_create_btn = _make_button("创建房间", true, true)
	_create_btn.custom_minimum_size = Vector2(92., 36.)
	_create_btn.pressed.connect(_on_create_room)
	create_row.add_child(_create_btn)
	_lobby_view.add_child(create_row)
	_rooms_scroll = _make_scroll(128.)
	_lobby_view.add_child(_rooms_scroll)
	_rooms_box = VBoxContainer.new()
	_rooms_box.add_theme_constant_override("separation", 5)
	_rooms_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rooms_scroll.add_child(_rooms_box)
	# 免手输房间码：房主一键复制邀请码，其他人点「从剪贴板加入」自动识别并进房。
	# [WHY] 房间码仍是服务端房间 key + WSS 中继房间名，无法完全省略，
	#       所以把「手动输入」换成「自动读取剪贴板」，玩家不用抄也不用敲。
	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 8)
	var jl := _make_label("邀请加入", 15, C_ACCENT, true)
	jl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	join_row.add_child(jl)
	_clip_join_btn = _make_button("从剪贴板自动加入", false, true)
	_clip_join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clip_join_btn.custom_minimum_size = Vector2(160., 36.)
	TOUCH.min_button(_clip_join_btn)
	_clip_join_btn.pressed.connect(_on_join_from_clipboard)
	join_row.add_child(_clip_join_btn)
	# 隐藏的备用输入框：自动填入后走同一条 join 通道；无障碍/调试也能直接调 _on_join_by_code()
	_join_code_edit = _make_edit("", false, 8)
	_join_code_edit.visible = false
	join_row.add_child(_join_code_edit)
	_join_btn = _make_button("", false, true)
	_join_btn.visible = false
	_join_btn.pressed.connect(_on_join_by_code)
	join_row.add_child(_join_btn)
	_lobby_view.add_child(join_row)
	# 快速匹配
	_lobby_view.add_child(_section("快速匹配"))
	_queue_label = _make_label("", 13, C_DIM)
	_queue_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_queue_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lobby_view.add_child(_queue_label)
	var qrow := HBoxContainer.new()
	qrow.add_theme_constant_override("separation", 8)
	_quick_casual_btn = _make_button("休闲快速匹配（2 人成局，AI 补位）", false, true)
	_quick_casual_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quick_casual_btn.pressed.connect(_on_queue_join.bind("casual"))
	qrow.add_child(_quick_casual_btn)
	_quick_ranked_btn = _make_button("排位匹配（6 真人成局）", false, true)
	_quick_ranked_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quick_ranked_btn.pressed.connect(_on_queue_join.bind("ranked"))
	qrow.add_child(_quick_ranked_btn)
	_cancel_queue_btn = _make_button("取消匹配", false, true)
	_cancel_queue_btn.custom_minimum_size = Vector2(92., 34.)
	TOUCH.min_button(_cancel_queue_btn)
	_cancel_queue_btn.disabled = true
	_cancel_queue_btn.pressed.connect(_on_queue_leave)
	qrow.add_child(_cancel_queue_btn)
	_lobby_view.add_child(qrow)
	_top_label = _make_label("", 13, C_WARN)
	_top_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_top_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top_label.visible = false
	_lobby_view.add_child(_top_label)
	# 在线玩家
	_online_header = _section("在线玩家（0）")
	_lobby_view.add_child(_online_header)
	_online_scroll = _make_scroll(118.)
	_lobby_view.add_child(_online_scroll)
	_online_box = VBoxContainer.new()
	_online_box.add_theme_constant_override("separation", 3)
	_online_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_online_scroll.add_child(_online_box)
	_refresh_mode_controls()


func _build_room_view() -> void:
	_room_view = VBoxContainer.new()
	_room_view.add_theme_constant_override("separation", 8)
	_room_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_left_holder.add_child(_room_view)
	_room_title = _make_label("", 24, C_INK, true)
	_room_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_room_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_view.add_child(_room_title)
	_room_info = _make_label("", 14, C_DIM)
	_room_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_room_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_view.add_child(_room_info)
	var code_row := HBoxContainer.new()
	code_row.add_theme_constant_override("separation", 10)
	var cl := _make_label("房间码", 14, C_MUTED)
	cl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	code_row.add_child(cl)
	_room_code_label = _make_label("", 22, C_WARN, true)
	_room_code_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	code_row.add_child(_room_code_label)
	_copy_code_btn = _make_button("复制邀请码", false, true)
	TOUCH.min_button(_copy_code_btn)
	_copy_code_btn.pressed.connect(_on_copy_code)
	code_row.add_child(_copy_code_btn)
	_room_ai_btn = _make_button("机器人补位：开", false, true)
	TOUCH.min_button(_room_ai_btn)
	_room_ai_btn.pressed.connect(_on_room_ai_toggle)
	code_row.add_child(_room_ai_btn)
	_start_btn = _make_button("开始对局", true, true)
	_start_btn.pressed.connect(_on_start_match)
	code_row.add_child(_start_btn)
	code_row.add_spacer(false)
	_leave_room_btn = _make_button("离开房间", false, true)
	TOUCH.min_button(_leave_room_btn)
	_leave_room_btn.pressed.connect(_on_leave_room)
	code_row.add_child(_leave_room_btn)
	_dissolve_btn = _make_button("解散房间", false, true)
	_dissolve_btn.tooltip_text = "解散当前房间，所有成员退出后可重新建房"
	TOUCH.min_button(_dissolve_btn)
	_dissolve_btn.pressed.connect(_on_dissolve_room)
	code_row.add_child(_dissolve_btn)
	_room_view.add_child(code_row)
	_room_view.add_child(_separator())
	_room_view.add_child(_section("房间成员"))
	_room_members_scroll = _make_scroll(196.)
	_room_view.add_child(_room_members_scroll)
	_room_members_box = VBoxContainer.new()
	_room_members_box.add_theme_constant_override("separation", 5)
	_room_members_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_members_scroll.add_child(_room_members_box)
	_room_note = _make_label("", 14, C_DIM)
	_room_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_room_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_view.add_child(_room_note)
	_room_phase_note = _make_label("联机对局由房主统一配对和结算血量；对手是其他玩家或空位 AI 的镜像阵容（镜像不扣对方血）；联机暂不开启抢头彩拍卖。", 13, C_MUTED)
	_room_phase_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_room_phase_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_view.add_child(_room_phase_note)


func _build_chat_col() -> void:
	_chat_col = VBoxContainer.new()
	_chat_col.add_theme_constant_override("separation", 8)
	_chat_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chat_col.size_flags_stretch_ratio = 1.0
	_main_page.add_child(_chat_col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	var sec := _section("公屏聊天")
	sec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sec)
	_chat_world_btn = _make_button("世界", false, true)
	_chat_world_btn.custom_minimum_size = Vector2(62., 30.)
	_chat_world_btn.pressed.connect(_set_chat_channel.bind("world"))
	head.add_child(_chat_world_btn)
	_chat_room_btn = _make_button("房间（未加入）", false, true)
	_chat_room_btn.custom_minimum_size = Vector2(118., 30.)
	_chat_room_btn.disabled = true
	_chat_room_btn.pressed.connect(_set_chat_channel.bind("room"))
	head.add_child(_chat_room_btn)
	_chat_col.add_child(head)
	_chat_scroll = _make_scroll(430.)
	_chat_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chat_col.add_child(_chat_scroll)
	_chat_box = VBoxContainer.new()
	_chat_box.add_theme_constant_override("separation", 5)
	_chat_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_scroll.add_child(_chat_box)
	var input_row := HBoxContainer.new()
	input_row.add_theme_constant_override("separation", 6)
	_chat_edit = _make_edit("说点什么（最多 100 字）", false, 100)
	_chat_edit.text_submitted.connect(func(_t): _send_chat())
	input_row.add_child(_chat_edit)
	_chat_send_btn = _make_button("发送", true, true)
	_chat_send_btn.custom_minimum_size = Vector2(68., 40.)
	_chat_send_btn.pressed.connect(_send_chat)
	input_row.add_child(_chat_send_btn)
	_chat_col.add_child(input_row)
	_chat_hint = _make_label("消息公开可见，请文明发言。每 1.5 秒最多发送 1 条。", 12, C_MUTED)
	_chat_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_chat_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_col.add_child(_chat_hint)
	_refresh_chat_tabs()


# ───────────────────────── 页面开关 ─────────────────────────

func open_panel() -> void:
	if visible:
		return
	var parent_control := get_parent() as Control
	if parent_control != null:
		parent_control.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	show()
	if ACCOUNT.is_logged_in():
		_enter_main()
	else:
		_show_login_page("")
	_place()


func close_for_match() -> void:
	if not visible:
		return
	_state_generation += 1
	hide()
	_in_room = false
	_was_in_room = false
	_queued = ""
	_state = {}
	_current_room = {}
	var parent_control := get_parent() as Control
	if parent_control != null:
		parent_control.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	get_viewport().gui_release_focus()
	closed.emit()


func close() -> void:
	if not visible:
		return
	if _in_room:
		# Leaving a started room forfeits the match. Wait for a pending start to resolve.
		if not bool(_current_room.get("started", false)) and _starting_room_code.is_empty():
			_send_background_leave(_chat_room_code)
	elif not _queued.is_empty():
		_send_background_leave(_chat_room_code, true)
	close_for_match()


func _send_background_leave(code: String, queue := false) -> void:
	if CONTEXT.account_token.is_empty() or (not queue and code.is_empty()):
		return
	var path := "/lobby/queue/leave" if queue else "/lobby/rooms/leave"
	_leave_http.cancel_request()
	_leave_http.request(ACCOUNT.api_base() + path, _auth_headers(true), HTTPClient.METHOD_POST,
			JSON.stringify({"code": code}))


func _enter_main() -> void:
	_page = "main"
	_login_page.visible = false
	_main_page.visible = true
	_state = {}
	_in_room = false
	_was_in_room = false
	_queued = ""
	_chat_channel = "world"
	_chat_room_code = ""
	_disarm_dissolve()
	_chat_cache = {"world": [], "room": []}
	_chat_sig = {"world": "", "room": ""}
	_rooms_sig = ""
	_online_sig = ""
	_top_sig = ""
	_members_sig = ""
	_msg_label.text = ""
	_msg_label.visible = true
	_status_label.text = "正在连接大厅…"
	_room_mode = "casual"
	_ai_fill = true
	_match_launch_emitted = false
	_current_room = {}
	_refresh_mode_controls()
	_refresh_chat_tabs()
	_render_chat()
	_lobby_view.visible = true
	_room_view.visible = false
	_poll_accum = 0.0
	_relayout.call_deferred()
	_poll_once()


func _show_login_page(msg: String) -> void:
	_page = "login"
	_main_page.visible = false
	_login_page.visible = true
	_login_msg.text = msg
	_me_label.text = ""
	if _msg_label != null:
		_msg_label.visible = false
	_in_room = false
	_queued = ""
	_state = {}
	if visible:
		_relayout.call_deferred()


func on_account_changed() -> void:
	if not visible:
		return
	if ACCOUNT.is_logged_in():
		if _page == "login":
			_enter_main()
	else:
		_show_login_page("请先登录游戏账号")


func _on_unauthorized() -> void:
	ACCOUNT.clear_session()
	_show_login_page("登录已失效，请重新登录。")
	_relayout.call_deferred()
	session_changed.emit()


func _on_vp_resized() -> void:
	if visible:
		_place()


func _place() -> void:
	if _card == null:
		return
	var vp := get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(1920., 1080.)
	var w := minf(CARD_W, maxf(320., vp.x - 24.))
	_card.custom_minimum_size = Vector2(w, 0.)
	var fit := _card.get_combined_minimum_size()
	var final_w := minf(maxf(w, fit.x), maxf(320., vp.x - 16.))
	_card.custom_minimum_size = Vector2(final_w, 0.)
	_card.size = Vector2(final_w, maxf(fit.y, _card.size.y))
	_card.position = ((vp - _card.size) * 0.5).round()


func _relayout() -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(_card) or not visible:
		return
	var w := minf(CARD_W, maxf(320., get_viewport().get_visible_rect().size.x - 24.))
	_card.custom_minimum_size = Vector2(w, 0.)
	_card.size = Vector2(w, _card.get_combined_minimum_size().y)
	_place()


func _is_main_active() -> bool:
	return visible and _page == "main" and ACCOUNT.is_logged_in()


# ───────────────────────── 轮询 ─────────────────────────

func _disarm_dissolve() -> void:
	_dissolve_armed_until = 0
	if is_instance_valid(_dissolve_btn):
		_dissolve_btn.text = "解散房间"
	if is_instance_valid(_msg_label) and _msg_label.text.begins_with("再点一次"):
		_msg_label.text = ""


func _process(delta: float) -> void:
	if visible and _page == "main" and not ACCOUNT.is_logged_in():
		_show_login_page("请先登录游戏账号")
	if _dissolve_armed_until > 0 and Time.get_ticks_msec() >= _dissolve_armed_until:
		_disarm_dissolve()
	if not _is_main_active():
		return
	_poll_accum += delta
	if _poll_accum >= POLL_INTERVAL:
		_poll_accum = 0.0
		_poll_once()


func _manual_refresh() -> void:
	if not _is_main_active():
		return
	_poll_accum = 0.0
	_msg_label.text = ""
	_poll_once()


func _poll_once() -> void:
	if not _is_main_active():
		return
	_request_state()
	if not _chat_busy:
		_pull_chat()


func _auth_headers(with_json := false) -> PackedStringArray:
	var h := PackedStringArray(["Authorization: Bearer " + CONTEXT.account_token])
	if with_json:
		h.append("Content-Type: application/json")
	return h


func _request_state() -> void:
	if _state_busy or not _is_main_active():
		return
	_state_busy = true
	var generation := _state_generation
	var token := CONTEXT.account_token
	var err := _state_http.request(ACCOUNT.api_base() + "/lobby/state", _auth_headers(), HTTPClient.METHOD_GET)
	if err != OK:
		_state_busy = false
		_status_label.text = "无法发起大厅请求，请稍后重试"
		return
	var res: Array = await _state_http.request_completed
	_state_busy = false
	if not is_inside_tree() or generation != _state_generation or token != CONTEXT.account_token:
		return
	var result := int(res[0])
	var code := int(res[1])
	if result != HTTPRequest.RESULT_SUCCESS:
		if _page == "main":
			_status_label.text = "连接失败：" + _net_error(result)
		return
	var parsed: Variant = JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())
	var data: Dictionary = parsed as Dictionary if typeof(parsed) == TYPE_DICTIONARY else {}
	if code == 401:
		_on_unauthorized()
		return
	if code != 200:
		if _page == "main":
			_status_label.text = "大厅返回错误：" + str(data.get("error", str(code)))
		return
	if not _is_main_active():
		return
	_apply_state(data)


func _net_error(result: int) -> String:
	match result:
		HTTPRequest.RESULT_TIMEOUT:
			return "连接服务器超时，请检查网络后重试"
		HTTPRequest.RESULT_CANT_RESOLVE, HTTPRequest.RESULT_CANT_CONNECT:
			return "无法连接服务器，请检查网络"
		HTTPRequest.RESULT_NO_RESPONSE:
			return "服务器没有响应，请稍后重试"
		_:
			return "网络异常，请稍后重试（%d）" % result


# ───────────────────────── 状态应用 ─────────────────────────

func _apply_state(data: Dictionary) -> void:
	if not visible or _page != "main":
		return
	_state = data
	var me: Dictionary = data.get("me", {}) as Dictionary
	_self_id = str(me.get("user_id", ""))
	var rank: Dictionary = me.get("rank", {}) as Dictionary
	_me_label.text = "%s  ·  %s" % [str(me.get("display_id", "")), str(rank.get("label", ""))]
	var code := str(me.get("room_code", ""))
	var in_room := not code.is_empty()
	if code != _chat_room_code:
		_disarm_dissolve()
		_match_launch_emitted = false
		_current_room = {}
		_chat_room_code = code
		_chat_cache.room = []
		_chat_sig.room = ""
		if _chat_channel == "room":
			_render_chat()
			if in_room:
				_pull_chat.call_deferred()
	var qval: Variant = me.get("queued", null)
	_queued = str(qval) if qval != null and str(qval) != "null" else ""
	_in_room = in_room
	_update_mute(int(me.get("muted_until", 0)))
	if in_room != _was_in_room:
		_was_in_room = in_room
		_lobby_view.visible = not in_room
		_room_view.visible = in_room
		if in_room:
			_chat_channel = "world"
			_set_chat_channel("room")
		else:
			_set_chat_channel("world")
		_relayout.call_deferred()
	else:
		_lobby_view.visible = not in_room
		_room_view.visible = in_room
	if in_room:
		_render_room(data, me)
	else:
		_current_room = {}
		_match_launch_emitted = false
		_render_lobby(data, me)
	_refresh_mode_controls()
	_refresh_chat_tabs()
	_set_act_busy(_act_busy)
	_refresh_chat_send_state()
	# 列表/提示文案变化会改变左侧最小高度：重新贴合面板高度，避免内容被卡片底部裁切。
	if visible:
		_relayout.call_deferred()
	if in_room:
		_launch_started_room(_current_room)


func _launch_started_room(room: Dictionary) -> void:
	if _match_launch_emitted or not bool(room.get("started", false)):
		return
	_match_launch_emitted = true
	match_started.emit(room.duplicate(true))


func _render_lobby(data: Dictionary, _me: Dictionary) -> void:
	var rooms: Array = data.get("rooms", []) as Array if typeof(data.get("rooms", [])) == TYPE_ARRAY else []
	var online: Array = data.get("online", []) as Array if typeof(data.get("online", [])) == TYPE_ARRAY else []
	var queue: Dictionary = data.get("queue", {}) as Dictionary
	var top: Array = data.get("top", []) as Array if typeof(data.get("top", [])) == TYPE_ARRAY else []
	_status_label.text = "在线 %d 人 · 开放房间 %d 个 · 每 %.1f 秒自动刷新" % [int(data.get("online_count", online.size())), rooms.size(), POLL_INTERVAL]
	var qsig := JSON.stringify(rooms)
	if qsig != _rooms_sig or rooms.is_empty():
		_rooms_sig = qsig
		_rebuild_rooms(rooms)
	var osig := JSON.stringify(online)
	if osig != _online_sig or online.is_empty():
		_online_sig = osig
		_rebuild_online(online)
	var tsig := JSON.stringify(top)
	if tsig != _top_sig:
		_top_sig = tsig
		_update_top(top)
	var qtext := ""
	if _queued == "casual":
		qtext = "当前状态：正在休闲匹配中…\n"
	elif _queued == "ranked":
		qtext = "当前状态：正在排位匹配中…\n"
	qtext += "休闲队列 %d / 满 %d 人成局（空位 AI 补位，满 6 席后房主点开始）    排位队列 %d / 满 %d 人成局（仅真人）" % [int(queue.get("casual", 0)), int(queue.get("casual_need", 2)), int(queue.get("ranked", 0)), int(queue.get("ranked_need", 6))]
	_queue_label.text = qtext


func _rebuild_rooms(rooms: Array) -> void:
	_clear_children(_rooms_box)
	if rooms.is_empty():
		var empty := _make_label("当前没有开放的房间。点「创建房间」开一桌，或试试快速匹配。", 14, C_MUTED)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_rooms_box.add_child(empty)
		return
	for item in rooms:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var r: Dictionary = item as Dictionary
		var code := str(r.get("code", ""))
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", _row_box())
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		pc.add_child(row)
		var name_l := _make_label(str(r.get("name", "未命名房间")), 15, C_INK, true)
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.add_child(name_l)
		var mode := str(r.get("mode", "casual"))
		row.add_child(_make_label("休闲" if mode == "casual" else "排位", 13, C_ACCENT if mode == "casual" else C_WARN, true))
		row.add_child(_make_label("房主 %s" % str(r.get("host_name", "")), 13, C_DIM))
		var cnt := int(r.get("member_count", 1))
		var mx := int(r.get("max_players", 6))
		var ai_seats := int(r.get("ai_seats", 0))
		var started_room := bool(r.get("started", false))
		# 6 席满桌：AI 补位时显示「真人+AI/6」，真人仍可进房顶掉 AI 席；
		# 关 AI 补位时显示「真人/6」，满 6 真人才不可加入。
		var seat_txt := "%d+%dAI/%d" % [cnt, ai_seats, mx] if ai_seats > 0 else "%d/%d" % [cnt, mx]
		row.add_child(_make_label(seat_txt, 14, C_INK, true))
		if mode == "casual":
			row.add_child(_make_label("AI补位" if bool(r.get("ai_fill", false)) else "仅真人", 12, C_MUTED))
		var jb := _make_button("加入", true, true)
		jb.custom_minimum_size = Vector2(66., 30.)
		TOUCH.min_button(jb)
		if started_room:
			jb.text = "已开局"
			jb.disabled = true
		elif cnt >= mx:
			jb.text = "已满"
			jb.disabled = true
		else:
			jb.pressed.connect(_on_join_room.bind(code))
		row.add_child(jb)
		_rooms_box.add_child(pc)


func _rebuild_online(online: Array) -> void:
	_clear_children(_online_box)
	_online_header.get_child(1).set("text", "在线玩家（%d）" % online.size())
	if online.is_empty():
		var empty := _make_label("当前没有其他在线玩家。", 13, C_MUTED)
		_online_box.add_child(empty)
		return
	for item in online:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var o: Dictionary = item as Dictionary
		var status := str(o.get("status", "idle"))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 7)
		var dot := ColorRect.new()
		dot.custom_minimum_size = Vector2(6., 6.)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.color = C_WARN if status == "queued" else (C_ACCENT if status == "room" else C_OK)
		row.add_child(dot)
		var st := "匹配中" if status == "queued" else ("房间中" if status == "room" else "空闲")
		var nm := str(o.get("display_id", ""))
		if str(o.get("user_id", "")) == _self_id:
			nm += "（我）"
		var line := _make_label("%s  ·  %s  ·  %s" % [nm, str(o.get("rank_label", "")), st], 14, C_INK if status == "idle" else C_DIM)
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(line)
		_online_box.add_child(row)


func _update_top(top: Array) -> void:
	if top.is_empty():
		_top_label.visible = false
		_top_label.text = ""
		return
	var parts: Array = []
	for i in mini(3, top.size()):
		var t: Dictionary = top[i] as Dictionary if typeof(top[i]) == TYPE_DICTIONARY else {}
		parts.append("%d. %s  %s" % [i + 1, str(t.get("display_id", "")), str(t.get("rank_label", ""))])
	_top_label.visible = true
	_top_label.text = "段位榜前 3：" + "    ".join(parts)


func _filled_seats(room: Dictionary) -> int:
	return int(room.get("filled_seats", int(room.get("member_count", 0)) + int(room.get("ai_seats", 0))))


func _render_room(data: Dictionary, me: Dictionary) -> void:
	var code := str(me.get("room_code", ""))
	var rooms: Array = data.get("rooms", []) as Array if typeof(data.get("rooms", [])) == TYPE_ARRAY else []
	var r: Dictionary = {}
	for item in rooms:
		if typeof(item) == TYPE_DICTIONARY and str((item as Dictionary).get("code", "")) == code:
			r = item as Dictionary
			break
	if r.is_empty():
		return
	_current_room = r.duplicate(true)
	var started_room := bool(r.get("started", false))
	var mode := str(r.get("mode", "casual"))
	var ai := bool(r.get("ai_fill", false))
	var cnt := int(r.get("member_count", 0))
	var mx := int(r.get("max_players", 6))
	var ai_seats := int(r.get("ai_seats", 0))
	var filled := _filled_seats(r)
	_room_title.text = str(r.get("name", "房间"))
	var mode_text := "休闲房" if mode == "casual" else "排位房"
	var fill_text := ("机器人补位（空位记 AI）" if ai else "仅真人（无 AI）") if mode == "casual" else "排位 · 仅真人"
	var seat_txt := "%d 真人 + %d AI = %d/%d 席" % [cnt, ai_seats, filled, mx] if ai_seats > 0 else "%d/%d 席" % [cnt, mx]
	_room_info.text = "%s  ·  房主 %s  ·  %s  ·  %s" % [mode_text, str(r.get("host_name", "")), seat_txt, fill_text]
	_room_code_label.text = code
	var members: Array = r.get("members", []) as Array if typeof(r.get("members", [])) == TYPE_ARRAY else []
	var msig := JSON.stringify(members)
	if msig != _members_sig or members.is_empty():
		_members_sig = msig
		_clear_children(_room_members_box)
		for i in members.size():
			if typeof(members[i]) != TYPE_DICTIONARY:
				continue
			var m: Dictionary = members[i] as Dictionary
			var pc := PanelContainer.new()
			pc.add_theme_stylebox_override("panel", _row_box())
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			pc.add_child(row)
			row.add_child(_make_label("%d" % (i + 1), 14, C_MUTED, true))
			var nm := str(m.get("display_id", ""))
			if str(m.get("user_id", "")) == _self_id:
				nm += "（我）"
			var nl := _make_label(nm, 15, C_INK, true)
			nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(nl)
			if bool(m.get("is_host", false)):
				row.add_child(_make_label("房主", 13, C_WARN, true))
			row.add_child(_make_label(str(m.get("rank_label", "")), 13, C_DIM))
			var online := bool(m.get("online", false))
			row.add_child(_make_label("在线" if online else "离线", 12, C_OK if online else C_ERR))
			_room_members_box.add_child(pc)
	var is_host := bool(me.get("is_host", false))
	var started_humans := (r.get("match_slots", {}) as Dictionary).size() if r.get("match_slots") is Dictionary else members.size()
	# 房主可解散未开局房间或单人休闲已开局房间；多人已开局房间服务端禁止解散。
	_dissolve_btn.visible = is_host and not (started_room and (mode == "ranked" or started_humans > 1))
	_dissolve_btn.disabled = _act_busy
	_dissolve_btn.text = "确认解散" if int(Time.get_ticks_msec()) < _dissolve_armed_until else "解散房间"
	# 房主可在房间内随时切换机器人补位（排位房禁止）
	_room_ai_btn.visible = is_host and mode == "casual" and not started_room
	_room_ai_btn.text = "机器人补位：开" if ai else "机器人补位：关"
	_start_btn.visible = is_host
	var eligible := filled >= mx
	_start_btn.text = "对局进行中…" if started_room else ("开始对局" if eligible else "还差 %d 席" % (mx - filled))
	if started_room:
		_room_note.text = "对局已开始，正在进入战场…"
	elif mode == "casual":
		_room_note.text = ("休闲房：机器人补位开时，空位自动算 AI 席（1 真人 + 5 AI 也能开）；关掉后必须 6 名真人。" +
			("你是房主：坐满 6 席后点上方「开始对局」，不会自动开局。" if is_host else "等待房主坐满 6 席并点「开始对局」。"))
	else:
		_room_note.text = "排位房：必须 6 名真人玩家，不允许 AI 补位。" + ("你是房主：6 人到齐后点上方「开始对局」。" if is_host else "等待房主开始对局。")


func _refresh_mode_controls() -> void:
	if _mode_casual_btn == null:
		return
	_style_toggle(_mode_casual_btn, _room_mode == "casual")
	_style_toggle(_mode_ranked_btn, _room_mode == "ranked")
	if _room_mode == "ranked":
		_ai_toggle_btn.text = "排位 · 仅真人（无 AI）"
		_ai_toggle_btn.disabled = true
	else:
		_ai_toggle_btn.text = "空位 AI 补位：开" if _ai_fill else "空位 AI 补位：关"
		_ai_toggle_btn.disabled = _act_busy


func _refresh_chat_tabs() -> void:
	if _chat_world_btn == null:
		return
	_style_toggle(_chat_world_btn, _chat_channel == "world")
	_style_toggle(_chat_room_btn, _chat_channel == "room")
	_chat_room_btn.disabled = not _in_room
	_chat_room_btn.text = "房间" if _in_room else "房间（未加入）"
	_chat_world_btn.disabled = false


func _refresh_chat_send_state() -> void:
	if _chat_send_btn == null:
		return
	var now_ms := int(Time.get_unix_time_from_system() * 1000.0)
	var muted := _muted_until > now_ms
	_chat_send_btn.disabled = muted or _chat_sending or not _is_main_active()
	_chat_edit.editable = not muted and not _chat_sending
	if muted:
		_chat_edit.placeholder_text = "你已被禁言，暂时不能发言"
	else:
		_chat_edit.placeholder_text = "说点什么（最多 100 字）"


func _update_mute(muted_until: int) -> void:
	_muted_until = muted_until
	if _chat_hint == null:
		return
	var now_ms := int(Time.get_unix_time_from_system() * 1000.0)
	if Time.get_ticks_msec() < _chat_error_until and not _chat_hint.text.is_empty():
		pass
	elif muted_until > now_ms:
		_chat_hint.add_theme_color_override("font_color", C_WARN)
		_chat_hint.text = "你已被禁言至 %s，期间不能发言。" % _fmt_datetime_ms(muted_until)
	else:
		_chat_hint.add_theme_color_override("font_color", C_MUTED)
		_chat_hint.text = "消息公开可见，请文明发言。每 1.5 秒最多发送 1 条。"
	_refresh_chat_send_state()


func _fmt_datetime_ms(ms: int) -> String:
	var unix := int(ms / 1000.0)
	var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var d := Time.get_datetime_dict_from_unix_time(unix + bias)
	return "%04d-%02d-%02d %02d:%02d" % [int(d.get("year", 0)), int(d.get("month", 0)), int(d.get("day", 0)), int(d.get("hour", 0)), int(d.get("minute", 0))]


func _fmt_chat_time(iso: String) -> String:
	var s := iso
	var dot := s.find(".")
	if dot > 0:
		s = s.substr(0, dot)
	s = s.trim_suffix("Z")
	if s.length() < 19:
		return ""
	var unix := Time.get_unix_time_from_datetime_string(s)
	var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var d := Time.get_time_dict_from_unix_time(unix + bias)
	return "%02d:%02d" % [int(d.get("hour", 0)), int(d.get("minute", 0))]


func _set_act_busy(b: bool) -> void:
	_act_busy = b
	if is_instance_valid(_dissolve_btn):
		_dissolve_btn.disabled = b
	if _create_btn != null:
		_create_btn.disabled = b
	if _join_btn != null:
		_join_btn.disabled = b
	if _clip_join_btn != null:
		_clip_join_btn.disabled = b
	if _leave_room_btn != null:
		_leave_room_btn.disabled = b
	if _quick_casual_btn != null:
		_quick_casual_btn.disabled = b or not _queued.is_empty()
	if _quick_ranked_btn != null:
		_quick_ranked_btn.disabled = b or not _queued.is_empty()
	if _cancel_queue_btn != null:
		_cancel_queue_btn.disabled = b or _queued.is_empty()
	if _ai_toggle_btn != null:
		_ai_toggle_btn.disabled = b or _room_mode == "ranked"
	var started := bool(_current_room.get("started", false))
	if _room_ai_btn != null:
		_room_ai_btn.disabled = b or started
	if _start_btn != null:
		var full := _filled_seats(_current_room) >= int(_current_room.get("max_players", 6))
		_start_btn.disabled = b or not _in_room or started or not full


func _set_msg(text: String, kind := "info") -> void:
	if _msg_label == null:
		return
	_msg_label.text = text
	var col := Color("9bd0e0")
	if kind == "error":
		col = C_ERR
	elif kind == "ok":
		col = C_OK
	elif kind == "warn":
		col = C_WARN
	_msg_label.add_theme_color_override("font_color", col)
	if visible:
		_relayout.call_deferred()


# ───────────────────────── 动作：房间/匹配 ─────────────────────────

func _on_mode_pick(mode: String) -> void:
	_room_mode = mode
	_refresh_mode_controls()


func _on_ai_toggle() -> void:
	if _room_mode == "ranked":
		return
	_ai_fill = not _ai_fill
	_refresh_mode_controls()


func _on_create_room() -> void:
	_leave_http.cancel_request()
	var mode := _room_mode
	var ai := _ai_fill if mode == "casual" else false
	var nm := _room_name_edit.text.strip_edges()
	_act("/lobby/rooms/create", {"mode": mode, "ai_fill": ai, "name": nm}, _on_room_state_result, "")


func _on_join_by_code() -> void:
	var code := _join_code_edit.text.strip_edges().to_upper()
	if code.length() != 8:
		_set_msg("没有可加入的房间码", "error")
		return
	_on_join_room(code)


## 从任意文本（纯房间码 / 邀请链接 / 聊天消息）里提取 8 位房间码；找不到返回空串。
static func extract_room_code(raw: String) -> String:
	var trimmed := raw.strip_edges().to_upper()
	var pattern := RegEx.new()
	pattern.compile("(?<![A-Z0-9_])[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{8}(?![A-Z0-9_])")
	var all_hits := pattern.search_all(trimmed)
	if all_hits.is_empty():
		return ""
	var digit_re := RegEx.new()
	digit_re.compile("[2-9]")
	for hit in all_hits:
		var cand := hit.get_string()
		if digit_re.search(cand) != null:
			return cand
	if all_hits.size() == 1 and trimmed.length() == 8:
		return all_hits[0].get_string()
	return all_hits[all_hits.size() - 1].get_string()


## 从剪贴板自动识别 8 位房间码/邀请链接并进房（房主点「复制邀请码」后发给朋友即可）。
func _on_join_from_clipboard() -> void:
	var code := extract_room_code(DisplayServer.clipboard_get())
	if code.is_empty():
		_set_msg("剪贴板里没有 8 位邀请码：请先在群里复制房主发的邀请码，再点这里自动加入", "error")
		return
	_join_code_edit.text = code
	_on_join_room(code)


## 房主在房间内切换机器人补位（调服务端，所有成员同步）
func _on_room_ai_toggle() -> void:
	var r: Dictionary = _current_room
	var want := not bool(r.get("ai_fill", false))
	_act("/lobby/rooms/ai", {"ai_fill": want}, _on_room_state_result, "")


func _on_join_room(code: String) -> void:
	_leave_http.cancel_request()
	_act("/lobby/rooms/join", {"code": code}, _on_room_state_result, "")


func _on_leave_room() -> void:
	if _chat_room_code.is_empty() or _act_busy:
		return
	_leave_http.cancel_request()
	_act("/lobby/rooms/leave", {"code": _chat_room_code}, _on_room_state_result, "")


func _on_dissolve_room() -> void:
	if _act_busy:
		return
	var now := int(Time.get_ticks_msec())
	if now >= _dissolve_armed_until:
		_dissolve_armed_until = now + 3000
		_dissolve_btn.text = "确认解散"
		_set_msg("再点一次「确认解散」：房间和对局会立即解散，成员都会离开房间", "warn")
		return
	_disarm_dissolve()
	_act("/lobby/rooms/dissolve", {"code": _chat_room_code}, _on_room_state_result, "房间已解散")


func _on_start_match() -> void:
	_act("/lobby/rooms/start", {}, _on_room_state_result, "")


func _on_queue_join(mode: String) -> void:
	_leave_http.cancel_request()
	_act("/lobby/queue/join", {"mode": mode}, _on_queue_state_result, "")


func _on_queue_leave() -> void:
	_leave_http.cancel_request()
	_act("/lobby/queue/leave", {"code": _chat_room_code}, _on_room_state_result, "")


func _on_room_state_result(data: Dictionary, _unused := "") -> void:
	var st: Variant = data.get("state", null)
	var was_in_room := _in_room
	var joined := false
	if typeof(st) == TYPE_DICTIONARY:
		var sd: Dictionary = st as Dictionary
		var me: Dictionary = sd.get("me", {}) as Dictionary
		joined = not str(me.get("room_code", "")).is_empty() and not _in_room
		_apply_state(sd)
	if joined:
		var me2: Dictionary = (data.get("state", {}) as Dictionary).get("me", {}) as Dictionary
		var room_obj: Dictionary = data.get("room", {}) as Dictionary
		var code := str(me2.get("room_code", ""))
		var rn := str(room_obj.get("name", "房间"))
		var ai_txt := "机器人补位开" if bool(room_obj.get("ai_fill", true)) else "仅真人"
		_set_msg("已进入「%s」· %s · 满 6 席后由房主点「开始对局」；点「复制邀请码」发给朋友即可一键加入" % [rn, ai_txt], "ok")
		_join_code_edit.text = ""
		_chat_channel = "world"
		_set_chat_channel("room")
		_pull_chat()
	elif data.has("ok") and not _in_room:
		_set_msg("已离开房间" if was_in_room else "已取消匹配", "info")
		_refresh_chat_tabs()
		_pull_chat()
		# 离开房间或取消匹配时，若当前仍在房间列表视图则刷新一次状态；排队中状态由服务端下一次 state 更新。
		if _page == "main" and not _in_room:
			_request_state()


func _on_queue_state_result(data: Dictionary) -> void:
	var st: Variant = data.get("state", null)
	if typeof(st) != TYPE_DICTIONARY:
		return
	_apply_state(st as Dictionary)
	if _in_room:
		var me: Dictionary = _state.get("me", {}) as Dictionary
		_set_msg("匹配成功！已进入房间 %s" % str(me.get("room_code", "")), "ok")
		_chat_channel = "world"
		_set_chat_channel("room")
		_pull_chat()
	else:
		var mode := str(_queued)
		var mt := "休闲" if mode == "casual" else "排位"
		_set_msg("已进入%s匹配队列，等待其他玩家加入…" % mt, "info")
		_pull_chat()


func _on_copy_code() -> void:
	var code := _room_code_label.text.strip_edges()
	if code.is_empty():
		return
	DisplayServer.clipboard_set(code)
	_set_msg("邀请码 %s 已复制：发给朋友，对方点「从剪贴板自动加入」即可进房，无需手输" % code, "info")


func _finish_closed_action(path: String, status: int, data: Dictionary, starting: String) -> void:
	if _match_launch_emitted:
		return
	if status < 200 or status >= 300:
		# Only a definite rejection makes it safe to leave after closing during start.
		if not starting.is_empty() and status >= 400 and status < 500:
			_send_background_leave(starting)
		return
	var room: Dictionary = data.room if data.get("room") is Dictionary else {}
	if path == "/lobby/rooms/start":
		_launch_started_room(room)
	elif path in ["/lobby/rooms/create", "/lobby/rooms/join"] and not bool(room.get("started", false)):
		var code := str(room.get("code", data.get("state", {}).get("me", {}).get("room_code", "")))
		_send_background_leave(code)
	elif path == "/lobby/queue/join":
		var st_me: Dictionary = data.get("state", {}).get("me", {}) if data.get("state") is Dictionary else {}
		var code := str(st_me.get("room_code", ""))
		if not code.is_empty():
			if not bool(room.get("started", false)):
				_send_background_leave(code, false)
		else:
			_send_background_leave("", true)


func _act(path: String, body: Variant, on_ok: Callable, ok_msg := "") -> void:
	if _act_busy:
		return
	if not ACCOUNT.is_logged_in():
		_on_unauthorized()
		return
	_set_act_busy(true)
	var generation := _state_generation
	var token := CONTEXT.account_token
	var payload := JSON.stringify(body) if body != null else ""
	var err := _act_http.request(ACCOUNT.api_base() + path, _auth_headers(true), HTTPClient.METHOD_POST, payload)
	if err != OK:
		_set_act_busy(false)
		_set_msg("无法发起请求，请稍后重试", "error")
		return
	if path == "/lobby/rooms/start":
		_starting_room_code = _chat_room_code
	var res: Array = await _act_http.request_completed
	if not is_inside_tree():
		return
	var starting := _starting_room_code
	_starting_room_code = ""
	_set_act_busy(false)
	if token != CONTEXT.account_token:
		return
	var stale := generation != _state_generation or not _is_main_active()
	var result := int(res[0])
	var code := int(res[1])
	var raw := (res[3] as PackedByteArray).get_string_from_utf8()
	if result != HTTPRequest.RESULT_SUCCESS:
		if not stale:
			_set_msg(_net_error(result), "error")
		return
	var parsed: Variant = JSON.parse_string(raw)
	var data: Dictionary = parsed as Dictionary if typeof(parsed) == TYPE_DICTIONARY else {}
	if stale:
		if not _is_main_active():
			_finish_closed_action(path, code, data, starting)
		elif code >= 200 and code < 300:
			_request_state()
		return
	if code >= 200 and code < 300:
		_state_generation += 1
		if on_ok.is_valid():
			on_ok.call(data)
		if not ok_msg.is_empty():
			_set_msg(ok_msg, "ok")
		return
	if code == 401:
		_on_unauthorized()
		return
	var m := str(data.get("error", ""))
	if m.is_empty():
		m = "请求失败（%d）" % code
	_set_msg(m, "error")


# ───────────────────────── 聊天 ─────────────────────────

func _set_chat_channel(ch: String) -> void:
	if ch == "room" and not _in_room:
		ch = "world"
	if ch == _chat_channel:
		_refresh_chat_tabs()
		return
	_chat_channel = ch
	_refresh_chat_tabs()
	_render_chat()
	_pull_chat()


func _pull_chat() -> void:
	if _chat_busy:
		_chat_refresh_pending = true
		return
	if not _is_main_active():
		return
	var ch := _chat_channel
	if ch == "room" and not _in_room:
		ch = "world"
		_chat_channel = "world"
		_refresh_chat_tabs()
	_chat_busy = true
	var room_code := _chat_room_code
	var token := CONTEXT.account_token
	var url := ACCOUNT.api_base() + "/chat?channel=" + ch + "&limit=50"
	var err := _chat_http.request(url, _auth_headers(), HTTPClient.METHOD_GET)
	if err != OK:
		_chat_busy = false
		return
	var res: Array = await _chat_http.request_completed
	_chat_busy = false
	if not is_inside_tree() or token != CONTEXT.account_token:
		return
	if _chat_refresh_pending:
		_chat_refresh_pending = false
		_pull_chat.call_deferred()
	if ch == "room" and room_code != _chat_room_code:
		return
	var result := int(res[0])
	var code := int(res[1])
	if result != HTTPRequest.RESULT_SUCCESS:
		return
	if code == 401:
		_on_unauthorized()
		return
	if code == 403:
		if ch == "room":
			_chat_channel = "world"
			_refresh_chat_tabs()
			_render_chat()
		return
	if code != 200:
		return
	var parsed: Variant = JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var data: Dictionary = parsed as Dictionary
	var msgs: Variant = data.get("messages", [])
	var arr: Array = msgs as Array if typeof(msgs) == TYPE_ARRAY else []
	var sig := JSON.stringify(arr)
	_chat_cache[ch] = arr
	if sig != str(_chat_sig.get(ch, "")):
		_chat_sig[ch] = sig
		if ch == _chat_channel:
			_render_chat()


func _render_chat() -> void:
	if _chat_box == null:
		return
	_clear_children(_chat_box)
	var arr: Array = _chat_cache.get(_chat_channel, []) as Array if typeof(_chat_cache.get(_chat_channel, [])) == TYPE_ARRAY else []
	if arr.is_empty():
		var empty := _make_label("还没有消息，来说第一句吧。" if _chat_channel == "world" else "这个房间还没有消息，打个招呼吧。", 13, C_MUTED)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_chat_box.add_child(empty)
		return
	for item in arr:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var m: Dictionary = item as Dictionary
		var time_s := _fmt_chat_time(str(m.get("created_at", "")))
		var who := str(m.get("display_id", ""))
		var mine := str(m.get("user_id", "")) == _self_id
		var line_text := "[%s] %s：%s" % [time_s, who, str(m.get("text", ""))]
		var l := _make_label(line_text, 14, Color("bfe6f7") if mine else C_INK)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_chat_box.add_child(l)
	_scroll_chat_to_bottom.call_deferred()


func _scroll_chat_to_bottom() -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	await get_tree().process_frame
	if _chat_scroll != null and is_instance_valid(_chat_scroll):
		_chat_scroll.scroll_vertical = int(_chat_scroll.get_v_scroll_bar().max_value)


func _flash_chat_error(m: String) -> void:
	_chat_error_until = Time.get_ticks_msec() + 3500
	_chat_hint.add_theme_color_override("font_color", C_ERR)
	_chat_hint.text = m


func _send_chat() -> void:
	if _chat_sending or not _is_main_active():
		return
	var text := _chat_edit.text.strip_edges()
	if text.is_empty():
		return
	var now_ms := int(Time.get_unix_time_from_system() * 1000.0)
	if _muted_until > now_ms:
		_update_mute(_muted_until)
		return
	if text.length() > 100:
		_flash_chat_error("消息最多 100 个字符")
		return
	var ch := _chat_channel
	if ch == "room" and not _in_room:
		ch = "world"
		_chat_channel = "world"
		_refresh_chat_tabs()
	_chat_sending = true
	_refresh_chat_send_state()
	var token := CONTEXT.account_token
	var payload := JSON.stringify({"channel": ch, "text": text})
	var err := _chat_send_http.request(ACCOUNT.api_base() + "/chat", _auth_headers(true), HTTPClient.METHOD_POST, payload)
	if err != OK:
		_chat_sending = false
		_refresh_chat_send_state()
		_flash_chat_error("无法发送消息，请稍后重试")
		return
	var res: Array = await _chat_send_http.request_completed
	_chat_sending = false
	if token != CONTEXT.account_token:
		return
	var result := int(res[0])
	var code := int(res[1])
	var raw := (res[3] as PackedByteArray).get_string_from_utf8()
	if result != HTTPRequest.RESULT_SUCCESS:
		_refresh_chat_send_state()
		_flash_chat_error(_net_error(result))
		return
	var parsed: Variant = JSON.parse_string(raw)
	var data: Dictionary = parsed as Dictionary if typeof(parsed) == TYPE_DICTIONARY else {}
	if code >= 200 and code < 300:
		_chat_edit.text = ""
		_refresh_chat_send_state()
		# 立即拉取最新消息；若轮询正在占用请求节点则等它结束再拉。
		if _chat_busy:
			_chat_refresh_pending = true
		else:
			_pull_chat()
		return
	if code == 401:
		_on_unauthorized()
		return
	if code == 403 and data.has("muted_until"):
		_update_mute(int(data.get("muted_until", 0)))
	else:
		_refresh_chat_send_state()
	var m := str(data.get("error", ""))
	if m.is_empty():
		m = "发送失败（%d）" % code
	_flash_chat_error(m)
