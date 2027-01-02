extends CanvasLayer

## 星舰万象棋 · 游戏账号面板（P1）
## [WHY] 不注册 autoload / class_name：热更 pck 改不了引擎全局表。
##   调用方一律 preload 本脚本路径；会话存在 CONTEXT 的 static var 里。
## [SRC] 服务器接口在 /design/api/game/*（与设计台账号完全独立）。

signal changed
signal closed

const CONTEXT := preload("res://scripts/starchess/sc_context.gd")
const TOUCH := preload("res://scripts/mobile/eve_touch_ui.gd")
const FONT := preload("res://scripts/ui/eve_font.gd")
const REGULAR_FONT := preload("res://assets/fonts/XingjianSansSC-Regular.otf")
const BOLD_FONT := preload("res://assets/fonts/XingjianSansSC-Bold.otf")
const DEFAULT_API_BASE := "https://xshy.top/design/api/game"
const REGISTER_PAGE_URL := "https://xshy.top/design/game_register.html"
const SESSION_FILE := "user://starchess_account.json"
const CARD_W := 820.0
const TIME_OUT_S := 12.0
const C_INK := Color("eef5fa")
const C_DIM := Color("93aabe")
const C_MUTED := Color("63798c")
const C_ACCENT := Color("68b5d6")
const C_OK := Color("a9d6ae")
const C_ERR := Color("e9a9a1")
const C_WARN := Color("e2be78")

var _shade: ColorRect
var _card: PanelContainer
var _root: VBoxContainer
var _auth_page: VBoxContainer
var _profile_page: VBoxContainer
var _login_fields: VBoxContainer
var _reg_fields: VBoxContainer
var _tab_login: Button
var _tab_register: Button
var _auth_submit: Button
var _login_account: LineEdit
var _login_password: LineEdit
var _invite_edit: LineEdit
var _reg_account: LineEdit
var _reg_display: LineEdit
var _reg_password: LineEdit
var _reg_confirm: LineEdit
var _login_show: LineEdit
var _display_edit: LineEdit
var _save_id_btn: Button
var _invite_code_show: LineEdit
var _copy_invite_code_btn: Button
var _copy_invite_link_btn: Button
var _regen_invite_btn: Button
var _invite_stats_label: Label
var _old_pwd: LineEdit
var _new_pwd: LineEdit
var _confirm_pwd: LineEdit
var _change_pwd_btn: Button
var _logout_btn: Button
var _close_btn: Button
var _msg_label: Label
var _cooldown_label: Label
var _http: HTTPRequest
var _verify_http: HTTPRequest
var _invite_http: HTTPRequest
var _regen_timer: Timer
var _busy := false
var _invite_busy := false
var _regen_armed := false
var _mode := "login"
var _page := "auth"


func _ready() -> void:
	name = "StarChessAccount"
	layer = 86
	FONT.load_from_settings()
	_build_ui()
	_http = HTTPRequest.new()
	_http.timeout = TIME_OUT_S
	add_child(_http)
	_verify_http = HTTPRequest.new()
	_verify_http.timeout = 8.0
	add_child(_verify_http)
	_invite_http = HTTPRequest.new()
	_invite_http.timeout = TIME_OUT_S
	add_child(_invite_http)
	_regen_timer = Timer.new()
	_regen_timer.one_shot = true
	_regen_timer.wait_time = 4.0
	add_child(_regen_timer)
	_regen_timer.timeout.connect(_disarm_regen)
	hide()
	restore_session()
	if not CONTEXT.account_token.is_empty():
		_render_profile()
	get_viewport().size_changed.connect(_on_viewport_resized)
	verify_session.call_deferred()


# ───────────────────────── 会话持久化 / 静态辅助 ─────────────────────────

static func api_base() -> String:
	var env := OS.get_environment("STAR_CHESS_API_BASE").strip_edges()
	if env.is_empty():
		return DEFAULT_API_BASE
	return env.trim_suffix("/")


static func _session_path() -> String:
	# 测试钩子：无头验收时避免写到真实玩家的 user:// 存档。
	var env := OS.get_environment("STAR_CHESS_SESSION_PATH").strip_edges()
	return env if not env.is_empty() else SESSION_FILE


static func _parse_json_quiet(raw: String) -> Variant:
	var j := JSON.new()
	return j.data if j.parse(raw) == OK else null


static func _read_session_file() -> Dictionary:
	var path := _session_path()
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = _parse_json_quiet(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed as Dictionary


static func save_session(token: String, user: Dictionary) -> void:
	CONTEXT.account_token = token
	CONTEXT.account_user = user.duplicate(true)
	var f := FileAccess.open(_session_path(), FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"token": token, "user": CONTEXT.account_user}))
	f.close()


static func clear_session() -> void:
	CONTEXT.account_token = ""
	CONTEXT.account_user = {}
	var path := _session_path()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


static func restore_session() -> bool:
	if not CONTEXT.account_token.is_empty():
		return true
	var d := _read_session_file()
	var token := str(d.get("token", ""))
	var u: Variant = d.get("user", {})
	if token.is_empty() or typeof(u) != TYPE_DICTIONARY or (u as Dictionary).is_empty():
		return false
	CONTEXT.account_token = token
	CONTEXT.account_user = (u as Dictionary).duplicate(true)
	return true


static func is_logged_in() -> bool:
	return not CONTEXT.account_token.is_empty() and not CONTEXT.account_user.is_empty()


## 进入大厅时调用：读取本地会话，并向服务器 /me 复核（401 才清空；断网保留缓存）。
func verify_session() -> void:
	if not restore_session():
		return
	var token := CONTEXT.account_token
	var headers := PackedStringArray(["Authorization: Bearer " + token])
	var err := _verify_http.request(api_base() + "/me", headers, HTTPClient.METHOD_GET)
	if err != OK:
		return
	var res: Array = await _verify_http.request_completed
	if CONTEXT.account_token != token:
		return
	var result := int(res[0])
	var code := int(res[1])
	if result != HTTPRequest.RESULT_SUCCESS:
		return
	if code == 200:
		var data: Variant = _parse_json_quiet((res[3] as PackedByteArray).get_string_from_utf8())
		if typeof(data) == TYPE_DICTIONARY:
			var user: Variant = (data as Dictionary).get("user", {})
			if typeof(user) == TYPE_DICTIONARY and not (user as Dictionary).is_empty():
				save_session(token, user as Dictionary)
				if visible and _page == "profile":
					_render_profile()
				changed.emit()
	elif code == 401 or code == 403:
		clear_session()
		if visible:
			_expire_session()
		else:
			changed.emit()


# ───────────────────────── 对外开关 ─────────────────────────

func open_panel() -> void:
	if visible:
		return
	if is_logged_in():
		_render_profile()
		_show_page("profile")
	else:
		_login_password.text = ""
		_show_page("auth")
		_set_mode("login")
		_set_busy(false)
	var parent_control := get_parent() as Control
	if parent_control != null:
		parent_control.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	show()
	_place()
	if _page == "auth":
		_login_account.grab_focus.call_deferred()
	elif _page == "profile":
		_refresh_invite()


func close() -> void:
	if not visible:
		return
	hide()
	var parent_control := get_parent() as Control
	if parent_control != null:
		parent_control.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	get_viewport().gui_release_focus()
	closed.emit()


# ───────────────────────── 网络 ─────────────────────────

func _call(method: String, path: String, body: Variant = null, token := "") -> Dictionary:
	if _busy:
		return {"ok": false, "status": 0, "error": "请稍候，上一个请求还在处理中"}
	_set_busy(true)
	var headers := PackedStringArray(["Content-Type: application/json"])
	if not token.is_empty():
		headers.append("Authorization: Bearer " + token)
	var payload := ""
	if body != null:
		payload = JSON.stringify(body)
	var m := HTTPClient.METHOD_GET if method == "GET" else HTTPClient.METHOD_POST
	var err := _http.request(api_base() + path, headers, m, payload)
	if err != OK:
		_set_busy(false)
		return {"ok": false, "status": 0, "error": "无法发起网络请求，请稍后重试"}
	var res: Array = await _http.request_completed
	_set_busy(false)
	var result := int(res[0])
	var code := int(res[1])
	var raw := (res[3] as PackedByteArray).get_string_from_utf8()
	if result != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "status": 0, "error": _net_error(result)}
	var parsed: Variant = _parse_json_quiet(raw)
	var data: Dictionary = parsed as Dictionary if typeof(parsed) == TYPE_DICTIONARY else {}
	if code >= 200 and code < 300:
		return {"ok": true, "status": code, "data": data}
	var msg := str(data.get("error", ""))
	if msg.is_empty():
		msg = _http_error(code)
	return {"ok": false, "status": code, "error": msg, "data": data}


func _invite_call(method: String, path: String, body: Variant = null, token := "") -> Dictionary:
	if _invite_busy:
		return {"ok": false, "status": 0, "error": "请稍候，邀请码请求还在处理中"}
	_invite_busy = true
	_update_invite_buttons()
	var headers := PackedStringArray(["Content-Type: application/json"])
	if not token.is_empty():
		headers.append("Authorization: Bearer " + token)
	var payload := ""
	if body != null:
		payload = JSON.stringify(body)
	var m := HTTPClient.METHOD_GET if method == "GET" else HTTPClient.METHOD_POST
	var err := _invite_http.request(api_base() + path, headers, m, payload)
	if err != OK:
		_invite_busy = false
		_update_invite_buttons()
		return {"ok": false, "status": 0, "error": "无法发起网络请求，请稍后重试"}
	var res: Array = await _invite_http.request_completed
	_invite_busy = false
	_update_invite_buttons()
	var result := int(res[0])
	var code := int(res[1])
	var raw := (res[3] as PackedByteArray).get_string_from_utf8()
	if result != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "status": 0, "error": _net_error(result)}
	var parsed: Variant = _parse_json_quiet(raw)
	var data: Dictionary = parsed as Dictionary if typeof(parsed) == TYPE_DICTIONARY else {}
	if code >= 200 and code < 300:
		return {"ok": true, "status": code, "data": data}
	var msg := str(data.get("error", ""))
	if msg.is_empty():
		msg = _http_error(code)
	return {"ok": false, "status": code, "error": msg, "data": data}


func _net_error(result: int) -> String:
	match result:
		HTTPRequest.RESULT_TIMEOUT:
			return "连接服务器超时，请检查网络后重试"
		HTTPRequest.RESULT_CANT_RESOLVE, HTTPRequest.RESULT_CANT_CONNECT:
			return "无法连接账号服务器，请检查网络"
		HTTPRequest.RESULT_NO_RESPONSE:
			return "账号服务器没有响应，请稍后重试"
		_:
			return "网络异常，请稍后重试（%d）" % result


func _http_error(code: int) -> String:
	match code:
		401:
			return "登录已失效，请重新登录"
		403:
			return "没有权限或账号已被禁用"
		429:
			return "操作过于频繁，请稍后重试"
		500, 502, 503:
			return "账号服务器暂时不可用，请稍后再试"
		_:
			return "请求失败（%d）" % code


# ───────────────────────── 工具 ─────────────────────────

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
	sb.content_margin_left = 12.
	sb.content_margin_right = 12.
	sb.content_margin_top = 6.
	sb.content_margin_bottom = 6.
	return sb


func _make_edit(placeholder: String, secret := false, max_len := 64) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.secret = secret
	e.max_length = max_len
	e.custom_minimum_size = Vector2(0., 42.)
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.add_theme_font_override("font", REGULAR_FONT)
	e.add_theme_color_override("font_color", C_INK)
	e.add_theme_color_override("font_uneditable_color", Color("a9c0d2"))
	e.add_theme_color_override("font_placeholder_color", Color("5d7386"))
	e.add_theme_color_override("caret_color", C_ACCENT)
	e.add_theme_color_override("selection_color", Color(0.41, 0.71, 0.84, 0.35))
	e.add_theme_stylebox_override("normal", _input_box(false))
	e.add_theme_stylebox_override("focus", _input_box(true))
	e.add_theme_stylebox_override("read_only", _input_box(false))
	FONT.fs(e, 17)
	return e


func _btn_box(primary: bool, hover: bool, pressed := false, disabled := false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(2)
	sb.set_border_width_all(1)
	sb.content_margin_left = 14.
	sb.content_margin_right = 14.
	sb.content_margin_top = 7.
	sb.content_margin_bottom = 7.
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
	b.custom_minimum_size = Vector2(0., 38. if small else 44.)
	TOUCH.min_button(b)
	b.add_theme_font_override("font", BOLD_FONT)
	FONT.fs(b, 14 if small else 17)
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


func _card_box() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("07121ceb")
	sb.border_color = Color(0.41, 0.71, 0.84, 0.55)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.shadow_color = Color(0., 0., 0., 0.55)
	sb.shadow_size = 24
	sb.content_margin_left = 34.
	sb.content_margin_right = 34.
	sb.content_margin_top = 26.
	sb.content_margin_bottom = 26.
	return sb


func _field(label_text: String, edit: LineEdit) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	var lab := _make_label(label_text, 14, Color("9bb4c8"))
	box.add_child(lab)
	box.add_child(edit)
	return box


func _section(text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var bar := ColorRect.new()
	bar.color = C_ACCENT
	bar.custom_minimum_size = Vector2(3., 16.)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(bar)
	row.add_child(_make_label(text, 17, C_ACCENT, true))
	return row


func _separator() -> ColorRect:
	var sep := ColorRect.new()
	sep.color = Color(0.41, 0.71, 0.84, 0.18)
	sep.custom_minimum_size = Vector2(0., 1.)
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return sep


# ───────────────────────── 界面搭建 ─────────────────────────

func _build_ui() -> void:
	_shade = ColorRect.new()
	_shade.color = Color("020710d6")
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", _card_box())
	_card.custom_minimum_size = Vector2(CARD_W, 0.)
	add_child(_card)
	_root = VBoxContainer.new()
	_root.add_theme_constant_override("separation", 9)
	_card.add_child(_root)
	# 标题行
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 0)
	titles.add_child(_make_label("星舰账号", 28, C_INK, true))
	titles.add_child(_make_label("STAR CHESS  ·  ACCOUNT TERMINAL", 11, C_ACCENT))
	head.add_child(titles)
	head.add_spacer(false)
	_close_btn = _make_button("关闭  Esc", false, true)
	_close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_close_btn.pressed.connect(close)
	head.add_child(_close_btn)
	_root.add_child(head)
	_root.add_child(_separator())
	_build_auth_page()
	_build_profile_page()
	_msg_label = _make_label("", 14, Color("9bd0e0"))
	_msg_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_msg_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_root.add_child(_msg_label)
	_show_page("auth")
	_set_mode("login")


func _build_auth_page() -> void:
	_auth_page = VBoxContainer.new()
	_auth_page.add_theme_constant_override("separation", 9)
	_root.add_child(_auth_page)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	_tab_login = _make_button("登录", false, false)
	_tab_login.custom_minimum_size = Vector2(130., 40.)
	_tab_login.pressed.connect(_set_mode.bind("login"))
	tabs.add_child(_tab_login)
	_tab_register = _make_button("使用邀请码注册", false, false)
	_tab_register.custom_minimum_size = Vector2(190., 40.)
	_tab_register.pressed.connect(_set_mode.bind("register"))
	tabs.add_child(_tab_register)
	tabs.add_spacer(false)
	var tag := _make_label("邀请制 · 独立游戏账号", 12, C_MUTED)
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tabs.add_child(tag)
	_auth_page.add_child(tabs)
	# 登录字段
	_login_fields = VBoxContainer.new()
	_login_fields.add_theme_constant_override("separation", 9)
	_auth_page.add_child(_login_fields)
	_login_account = _make_edit("3~20 位字母、数字或下划线", false, 20)
	_login_password = _make_edit("登录密码", true, 128)
	_login_fields.add_child(_field("登录账号", _login_account))
	_login_fields.add_child(_field("密码", _login_password))
	_login_account.text_submitted.connect(func(_t): _login_password.grab_focus())
	_login_password.text_submitted.connect(func(_t): _on_login_submit())
	# 注册字段
	_reg_fields = VBoxContainer.new()
	_reg_fields.add_theme_constant_override("separation", 9)
	_auth_page.add_child(_reg_fields)
	_invite_edit = _make_edit("好友的专属邀请码 / 管理员 8 位邀请码", false, 32)
	_reg_account = _make_edit("3~20 位字母、数字或下划线，注册后不可修改", false, 20)
	_reg_display = _make_edit("2~12 位中文、字母、数字、下划线或短横线", false, 12)
	_reg_password = _make_edit("8~128 位", true, 128)
	_reg_confirm = _make_edit("再次输入密码", true, 128)
	_reg_fields.add_child(_field("邀请码", _invite_edit))
	_reg_fields.add_child(_field("登录账号（不可修改）", _reg_account))
	_reg_fields.add_child(_field("玩家 ID（可随时在资料页修改）", _reg_display))
	_reg_fields.add_child(_field("密码", _reg_password))
	_reg_fields.add_child(_field("确认密码", _reg_confirm))
	_reg_confirm.text_submitted.connect(func(_t): _on_register_submit())
	_auth_submit = _make_button("登录", true)
	_auth_submit.pressed.connect(_on_auth_submit)
	_auth_page.add_child(_auth_submit)
	var hint := _make_label("忘记密码请联系管理员重置。登录账号不可修改，游戏内玩家 ID 可随时在资料页修改。邀请码可填好友的专属邀请码，或加群获取；只用于游戏注册，与设计台账号无关。", 13, C_MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_auth_page.add_child(hint)


func _build_profile_page() -> void:
	_profile_page = VBoxContainer.new()
	_profile_page.add_theme_constant_override("separation", 9)
	_root.add_child(_profile_page)
	_profile_page.add_child(_section("个人资料"))
	_login_show = _make_edit("", false, 32)
	_login_show.editable = false
	_profile_page.add_child(_field("登录账号（不可修改）", _login_show))
	_display_edit = _make_edit("2~12 位中文、字母、数字、下划线或短横线", false, 12)
	var id_row := HBoxContainer.new()
	id_row.add_theme_constant_override("separation", 8)
	id_row.add_child(_display_edit)
	_save_id_btn = _make_button("保存修改", false, false)
	_save_id_btn.custom_minimum_size = Vector2(120., 42.)
	_save_id_btn.pressed.connect(_on_save_display)
	id_row.add_child(_save_id_btn)
	_display_edit.text_submitted.connect(func(_t): _on_save_display())
	var id_box := VBoxContainer.new()
	id_box.add_theme_constant_override("separation", 4)
	id_box.add_child(_make_label("玩家 ID（可修改）", 14, Color("9bb4c8")))
	id_box.add_child(id_row)
	_profile_page.add_child(id_box)
	_cooldown_label = _make_label("首次修改免费；之后每 24 小时可修改一次。玩家 ID 必须唯一，不能冒充官方或管理员。", 12, C_MUTED)
	_cooldown_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cooldown_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_profile_page.add_child(_cooldown_label)
	_profile_page.add_child(_separator())
	_profile_page.add_child(_section("我的邀请码"))
	var inv_row := HBoxContainer.new()
	inv_row.add_theme_constant_override("separation", 8)
	_invite_code_show = _make_edit("登录后自动生成", false, 16)
	_invite_code_show.editable = false
	_invite_code_show.custom_minimum_size = Vector2(170., 42.)
	_invite_code_show.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_invite_code_show.add_theme_font_override("font", BOLD_FONT)
	FONT.fs(_invite_code_show, 19)
	inv_row.add_child(_invite_code_show)
	_copy_invite_code_btn = _make_button("复制邀请码", false, true)
	_copy_invite_code_btn.custom_minimum_size = Vector2(108., 42.)
	_copy_invite_code_btn.pressed.connect(_on_copy_invite_code)
	inv_row.add_child(_copy_invite_code_btn)
	_copy_invite_link_btn = _make_button("复制邀请链接", false, true)
	_copy_invite_link_btn.custom_minimum_size = Vector2(124., 42.)
	_copy_invite_link_btn.pressed.connect(_on_copy_invite_link)
	inv_row.add_child(_copy_invite_link_btn)
	_regen_invite_btn = _make_button("换一个", false, true)
	_regen_invite_btn.custom_minimum_size = Vector2(86., 42.)
	_regen_invite_btn.pressed.connect(_on_regen_invite)
	inv_row.add_child(_regen_invite_btn)
	_profile_page.add_child(inv_row)
	_invite_stats_label = _make_label("", 13, Color("9bb4c8"))
	_invite_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_invite_stats_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_profile_page.add_child(_invite_stats_label)
	var invite_hint := _make_label("好友用你的邀请码注册并完成 2 局联机对局，才算 1 次有效邀请（+1 积分）。重新生成后旧码失效，已绑定好友不受影响。", 12, C_MUTED)
	invite_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	invite_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_profile_page.add_child(invite_hint)
	_profile_page.add_child(_separator())
	_profile_page.add_child(_section("修改密码"))
	_old_pwd = _make_edit("当前密码", true, 128)
	_new_pwd = _make_edit("新密码 8~128 位", true, 128)
	_confirm_pwd = _make_edit("再次输入新密码", true, 128)
	_profile_page.add_child(_field("当前密码", _old_pwd))
	var pwd_cols := HBoxContainer.new()
	pwd_cols.add_theme_constant_override("separation", 10)
	var col_a := _field("新密码", _new_pwd)
	col_a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col_b := _field("确认新密码", _confirm_pwd)
	col_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pwd_cols.add_child(col_a)
	pwd_cols.add_child(col_b)
	_profile_page.add_child(pwd_cols)
	_confirm_pwd.text_submitted.connect(func(_t): _on_change_password())
	_change_pwd_btn = _make_button("修改密码", false)
	_change_pwd_btn.pressed.connect(_on_change_password)
	_profile_page.add_child(_change_pwd_btn)
	var pwd_hint := _make_label("修改成功后，其他设备上的旧登录会立即失效。", 12, C_MUTED)
	pwd_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pwd_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_profile_page.add_child(pwd_hint)
	_profile_page.add_child(_separator())
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	_logout_btn = _make_button("退出登录", false, false)
	_logout_btn.custom_minimum_size = Vector2(150., 42.)
	_logout_btn.pressed.connect(_on_logout)
	foot.add_child(_logout_btn)
	foot.add_spacer(false)
	_profile_page.add_child(foot)


# ───────────────────────── 样式/布局 ─────────────────────────

func _place() -> void:
	if _card == null:
		return
	var vp := get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(1920., 1080.)
	var w := minf(CARD_W, maxf(360., vp.x - 24.))
	if not is_equal_approx(_card.size.x, w):
		_card.size.x = w
	var fit := _card.get_combined_minimum_size()
	_card.size = Vector2(w, maxf(fit.y, _card.size.y))
	_card.position = ((vp - _card.size) * 0.5).round()


func _relayout() -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if not is_instance_valid(_card):
		return
	var w := minf(CARD_W, maxf(360., get_viewport().get_visible_rect().size.x - 24.))
	_card.size = Vector2(w, _card.get_combined_minimum_size().y)
	_place()


func _on_viewport_resized() -> void:
	if visible:
		_place()


func _style_tab(btn: Button, active: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.41, 0.71, 0.84, 0.16) if active else Color(0., 0., 0., 0.)
	sb.border_color = C_ACCENT if active else Color(0., 0., 0., 0.)
	sb.border_width_bottom = 2
	sb.content_margin_left = 14.
	sb.content_margin_right = 14.
	sb.content_margin_top = 7.
	sb.content_margin_bottom = 7.
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)
	btn.add_theme_stylebox_override("focus", sb)
	var col := C_INK if active else C_DIM
	btn.add_theme_color_override("font_color", col)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_focus_color", col)
	btn.add_theme_color_override("font_pressed_color", col)


func _show_page(page: String) -> void:
	_page = page
	_auth_page.visible = page == "auth"
	_profile_page.visible = page == "profile"
	_relayout.call_deferred()


func _set_mode(mode: String) -> void:
	_mode = mode
	_login_fields.visible = mode == "login"
	_reg_fields.visible = mode == "register"
	_auth_submit.text = "登录" if mode == "login" else "创建账号"
	_style_tab(_tab_login, mode == "login")
	_style_tab(_tab_register, mode == "register")
	_clear_msg()
	_relayout.call_deferred()
	if visible and _page == "auth":
		(_login_account if mode == "login" else _invite_edit).grab_focus.call_deferred()


func _set_busy(b: bool) -> void:
	_busy = b
	for btn in [_auth_submit, _save_id_btn, _change_pwd_btn, _logout_btn]:
		if btn != null:
			btn.disabled = b


func _say(text: String, kind := "info") -> void:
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
	_relayout.call_deferred()


func _clear_msg() -> void:
	if _msg_label != null:
		_msg_label.text = ""


# ───────────────────────── 校验 ─────────────────────────

static func _valid_login_id(s: String) -> bool:
	if s.length() < 3 or s.length() > 20:
		return false
	for i in s.length():
		var c := s.unicode_at(i)
		if not ((c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 95):
			return false
	return true


static func _valid_display_id(s: String) -> bool:
	if s.length() < 2 or s.length() > 12:
		return false
	for i in s.length():
		var c := s.unicode_at(i)
		if not ((c >= 0x4E00 and c <= 0x9FFF) or (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 95 or c == 45):
			return false
	return true


# ───────────────────────── 资料页渲染 ─────────────────────────

func _render_profile() -> void:
	if _login_show == null:
		return
	_login_show.text = str(CONTEXT.account_user.get("login_id", ""))
	_display_edit.text = str(CONTEXT.account_user.get("display_id", ""))
	var code := str(CONTEXT.account_user.get("my_invite_code", ""))
	_invite_code_show.text = code
	_invite_code_show.placeholder_text = "登录后自动生成" if code.is_empty() else ""
	var registered := int(CONTEXT.account_user.get("invite_registered_count", 0))
	var effective := int(CONTEXT.account_user.get("invite_effective_count", 0))
	var points := int(CONTEXT.account_user.get("invite_points", 0))
	_invite_stats_label.text = "已邀请 %d 人  ·  有效邀请 %d 人  ·  邀请积分 %d" % [registered, effective, points]
	_update_invite_buttons()


func _update_invite_buttons() -> void:
	var has_code := _invite_code_show != null and not _invite_code_show.text.strip_edges().is_empty()
	if _copy_invite_code_btn != null:
		_copy_invite_code_btn.disabled = _invite_busy or not has_code
	if _copy_invite_link_btn != null:
		_copy_invite_link_btn.disabled = _invite_busy or not has_code
	if _regen_invite_btn != null:
		_regen_invite_btn.disabled = _invite_busy or not has_code
		if not _regen_armed:
			_regen_invite_btn.text = "换一个"


static func invite_link_for_code(code: String) -> String:
	return REGISTER_PAGE_URL + "?invite=" + code.uri_encode()


func _apply_invite_summary(d: Dictionary) -> void:
	if typeof(CONTEXT.account_user) != TYPE_DICTIONARY:
		CONTEXT.account_user = {}
	var u: Dictionary = CONTEXT.account_user
	if d.has("code"):
		u["my_invite_code"] = str(d.get("code", u.get("my_invite_code", "")))
	if d.has("registered_count"):
		u["invite_registered_count"] = int(d.get("registered_count", 0))
	if d.has("effective_count"):
		u["invite_effective_count"] = int(d.get("effective_count", 0))
	if d.has("points"):
		u["invite_points"] = int(d.get("points", 0))
	if d.has("required_matches"):
		u["invite_required_matches"] = int(d.get("required_matches", 2))
	CONTEXT.account_user = u


func _refresh_invite() -> void:
	if not is_logged_in():
		return
	var token := CONTEXT.account_token
	var res: Dictionary = await _invite_call("GET", "/me/invite", null, token)
	if CONTEXT.account_token != token:
		return
	if bool(res.get("ok", false)):
		_apply_invite_summary(res.get("data", {}) as Dictionary)
		save_session(token, CONTEXT.account_user)
		_render_profile()
	elif int(res.get("status", 0)) == 401:
		_expire_session()


func _disarm_regen() -> void:
	_regen_armed = false
	if _regen_invite_btn != null:
		_regen_invite_btn.text = "换一个"


func _on_copy_invite_code() -> void:
	var code := _invite_code_show.text.strip_edges()
	if code.is_empty():
		_say("邀请码还没加载出来，请稍后再试", "warn")
		return
	DisplayServer.clipboard_set(code)
	_say("专属邀请码 %s 已复制" % code, "ok")


func _on_copy_invite_link() -> void:
	var code := _invite_code_show.text.strip_edges()
	if code.is_empty():
		_say("邀请码还没加载出来，请稍后再试", "warn")
		return
	var link := invite_link_for_code(code)
	DisplayServer.clipboard_set(link)
	_say("邀请链接已复制，发给好友注册即可", "ok")


func _on_regen_invite() -> void:
	if _invite_busy:
		return
	if not is_logged_in():
		_expire_session()
		return
	if _invite_code_show.text.strip_edges().is_empty():
		_say("邀请码还没加载出来，请稍后再试", "warn")
		return
	if not _regen_armed:
		_regen_armed = true
		_regen_invite_btn.text = "确认作废旧码？"
		_regen_timer.start(4.0)
		_say("再次点击「确认作废旧码」将生成新码；旧码立即失效，已绑定好友不受影响。", "warn")
		return
	_regen_timer.stop()
	_disarm_regen()
	_do_regenerate_invite()


func _do_regenerate_invite() -> void:
	var token := CONTEXT.account_token
	_say("正在生成新的专属邀请码…", "info")
	var res: Dictionary = await _invite_call("POST", "/me/invite/regenerate", {}, token)
	if CONTEXT.account_token != token:
		return
	if bool(res.get("ok", false)):
		_apply_invite_summary(res.get("data", {}) as Dictionary)
		save_session(token, CONTEXT.account_user)
		_render_profile()
		changed.emit()
		_say("已生成新的专属邀请码，旧码已作废", "ok")
		return
	if int(res.get("status", 0)) == 401:
		_expire_session()
		return
	_say(str(res.get("error", "生成新的邀请码失败")), "error")


func _apply_session(token: String, user: Variant) -> void:
	if typeof(user) != TYPE_DICTIONARY:
		return
	save_session(token, user as Dictionary)
	changed.emit()


func _expire_session() -> void:
	clear_session()
	_login_password.text = ""
	_reg_password.text = ""
	_reg_confirm.text = ""
	_old_pwd.text = ""
	_new_pwd.text = ""
	_confirm_pwd.text = ""
	_show_page("auth")
	_set_mode("login")
	_say("登录已失效，请重新登录", "error")
	changed.emit()


# ───────────────────────── 登录 / 注册 ─────────────────────────

func _on_auth_submit() -> void:
	if _mode == "login":
		_on_login_submit()
	else:
		_on_register_submit()


func _on_login_submit() -> void:
	if _busy:
		return
	var login_id := _login_account.text.strip_edges()
	var pwd := _login_password.text
	if login_id.is_empty() or pwd.is_empty():
		_say("请输入登录账号和密码", "error")
		return
	_say("正在登录…", "info")
	var res: Dictionary = await _call("POST", "/login", {"login_id": login_id, "password": pwd})
	if not bool(res.get("ok", false)):
		_say(str(res.get("error", "登录失败")), "error")
		return
	var d: Dictionary = res.get("data", {}) as Dictionary
	_apply_session(str(d.get("token", "")), d.get("user", {}))
	_login_password.text = ""
	_render_profile()
	_show_page("profile")
	_say("登录成功，欢迎回来，%s" % str(CONTEXT.account_user.get("display_id", "")), "ok")


func _on_register_submit() -> void:
	if _busy:
		return
	var invite := _invite_edit.text.strip_edges().to_upper()
	var login_id := _reg_account.text.strip_edges()
	var display_id := _reg_display.text.strip_edges()
	var pwd := _reg_password.text
	var confirm := _reg_confirm.text
	if invite.is_empty():
		_say("请输入邀请码（可填好友的专属邀请码，或加群获取）", "error")
		return
	if not _valid_login_id(login_id):
		_say("登录账号需为 3~20 位字母、数字或下划线", "error")
		return
	if not _valid_display_id(display_id):
		_say("玩家 ID 需为 2~12 位中文、字母、数字、下划线或短横线", "error")
		return
	if pwd.length() < 8 or pwd.length() > 128:
		_say("密码需为 8~128 位", "error")
		return
	if pwd != confirm:
		_say("两次输入的密码不一致", "error")
		return
	_say("正在创建账号…", "info")
	var res: Dictionary = await _call("POST", "/register", {"invite": invite, "login_id": login_id, "display_id": display_id, "password": pwd})
	if not bool(res.get("ok", false)):
		_say(str(res.get("error", "注册失败")), "error")
		return
	var d: Dictionary = res.get("data", {}) as Dictionary
	_apply_session(str(d.get("token", "")), d.get("user", {}))
	_reg_password.text = ""
	_reg_confirm.text = ""
	_invite_edit.text = ""
	_render_profile()
	_show_page("profile")
	_say("注册成功，已自动登录。欢迎，%s" % str(CONTEXT.account_user.get("display_id", "")), "ok")


# ───────────────────────── 资料页动作 ─────────────────────────

func _on_save_display() -> void:
	if _busy:
		return
	if not is_logged_in():
		_expire_session()
		return
	var new_id := _display_edit.text.strip_edges()
	var current := str(CONTEXT.account_user.get("display_id", ""))
	if new_id == current:
		_display_edit.text = current
		_say("新玩家 ID 与当前相同", "info")
		return
	if not _valid_display_id(new_id):
		_say("玩家 ID 需为 2~12 位中文、字母、数字、下划线或短横线（不能以官方、管理员等开头）", "error")
		return
	_say("正在保存玩家 ID…", "info")
	var token := CONTEXT.account_token
	var res: Dictionary = await _call("POST", "/profile", {"display_id": new_id}, token)
	if not is_inside_tree() or token != CONTEXT.account_token:
		return
	if bool(res.get("ok", false)):
		var d: Dictionary = res.get("data", {}) as Dictionary
		var user: Variant = d.get("user", {})
		if user is Dictionary and not user.is_empty():
			save_session(token, user as Dictionary)
		_render_profile()
		changed.emit()
		_say("玩家 ID 已更新为「%s」" % str(CONTEXT.account_user.get("display_id", "")), "ok")
		return
	if int(res.get("status", 0)) == 401:
		_expire_session()
		return
	_display_edit.text = current
	_say(str(res.get("error", "修改玩家 ID 失败")), "error")


func _on_change_password() -> void:
	if _busy:
		return
	if not is_logged_in():
		_expire_session()
		return
	var old_pwd := _old_pwd.text
	var new_pwd := _new_pwd.text
	var confirm := _confirm_pwd.text
	if old_pwd.is_empty():
		_say("请输入当前密码", "error")
		return
	if new_pwd.length() < 8 or new_pwd.length() > 128:
		_say("新密码需为 8~128 位", "error")
		return
	if new_pwd != confirm:
		_say("两次输入的新密码不一致", "error")
		return
	_say("正在修改密码…", "info")
	var token := CONTEXT.account_token
	var res: Dictionary = await _call("POST", "/password", {"old_password": old_pwd, "new_password": new_pwd}, token)
	if not is_inside_tree() or token != CONTEXT.account_token:
		return
	if bool(res.get("ok", false)):
		var d: Dictionary = res.get("data", {}) as Dictionary
		var user: Variant = d.get("user", {})
		var next_user: Dictionary = user if user is Dictionary and not user.is_empty() else CONTEXT.account_user
		var next_token := str(d.get("token", ""))
		save_session(token if next_token.is_empty() else next_token, next_user)
		_old_pwd.text = ""
		_new_pwd.text = ""
		_confirm_pwd.text = ""
		_render_profile()
		changed.emit()
		_say("密码已修改，其他设备上的旧登录已失效", "ok")
		return
	if int(res.get("status", 0)) == 401:
		_expire_session()
		return
	_say(str(res.get("error", "修改密码失败")), "error")


func _on_logout() -> void:
	if _busy:
		return
	var token := CONTEXT.account_token
	if not token.is_empty():
		_say("正在退出登录…", "info")
		await _call("POST", "/logout", null, token)
		if not is_inside_tree() or token != CONTEXT.account_token:
			return
	clear_session()
	_regen_timer.stop()
	_disarm_regen()
	_login_password.text = ""
	_reg_password.text = ""
	_reg_confirm.text = ""
	_old_pwd.text = ""
	_new_pwd.text = ""
	_confirm_pwd.text = ""
	_show_page("auth")
	_set_mode("login")
	_set_busy(false)
	_say("已退出登录，本地登录信息已清除", "info")
	changed.emit()
