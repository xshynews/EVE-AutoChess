extends "res://scripts/starchess/sc_surface.gd"

const CONTEXT := preload("res://scripts/starchess/sc_context.gd")
const KITS := preload("res://scripts/starchess/sc_commander_kits.gd")
const STAGE_3D := preload("res://scripts/starchess/sc_commander_stage.gd")
const HARDWARE := preload("res://scripts/starchess/sc_hardware_icons.gd")
const ACCOUNT := preload("res://scripts/starchess/sc_account_panel.gd")
const SEAT_PROFILE_PANEL := preload("res://scripts/starchess/sc_seat_profile_panel.gd")
const MP := preload("res://scripts/starchess/sc_multiplayer_panel.gd")
const CODEX_SCRIPT := "res://scripts/starchess/sc_codex.gd"
const CODEX_SCENE := "res://scenes/starchess/sc_codex.tscn"
const FLEET_PAGE_SCRIPT := "res://scripts/starchess/sc_fleet_page.gd"
const FLEET_PAGE_SCENE := "res://scenes/starchess/sc_fleet_page.tscn"
const PICK_SECONDS := 60.0
const LAUNCH_TIME := .54
const SWAP_TIME := .24
const CHOICE_BOOT_TIME := .26
const CHOICE_STAGGER := .028
const INDEX_RAIL := Rect2(96, 893, 1424, 112)
const PORTRAIT_WIDTH := 66.
const RAIL_GAP := 8.
const LAUNCH_PLATE := Rect2(1552, 922, 260, 62) # 开始游戏保持在右下原位（⛔ 不要再动）
## 右侧竖排三个大按钮（2026-12-30）：上「注册账号」，中「联机大厅」，下「编辑本地ID」，位于红框区域（右对齐开始按钮右缘）。
const ACCOUNT_PLATE := Rect2(1600, 552, 212, 84)
const MULTIPLAYER_PLATE := Rect2(1600, 648, 212, 84)
const LOCAL_ID_PLATE := Rect2(1600, 744, 212, 84)
const MENU_PLATE := Rect2(1500, 166, 100, 38)
const CODEX_PLATE := Rect2(1612, 166, 100, 38)
const FLEET_PLATE := Rect2(1612, 214, 100, 38) # 「舰队构成」入口：图鉴正下方/同列
const SETTINGS_PLATE := Rect2(1724, 166, 100, 38)
const MULLION_SLOPE := 0.253 # tan(0.248), horizontal run per pixel of rise
const SHELF_Y := 862.
const DOSSIER_WIDTH := 462.
const VEIL_BOUNDS := Rect2(882., 292., 666., 580.)
const DOSSIER_VEIL := """
shader_type canvas_item;
void fragment() {
	vec2 d = min(UV, 1.0 - UV);
	vec2 feather = smoothstep(vec2(0.0), vec2(0.159, 0.21), d);
	COLOR = vec4(0.012, 0.024, 0.043, 0.82 * feather.x * feather.y);
}
"""
const RAIL_PORTRAIT := """
shader_type canvas_item;
instance uniform float emphasis = 0.0;
uniform float cant;
uniform float bay_width;
varying float opacity;

void vertex() {
	opacity = COLOR.a;
}

void fragment() {
	// Selection changes the grade only. Keep the baked eye line and sill fixed.
	vec4 subject = texture(TEXTURE, UV);
	float luma = dot(subject.rgb, vec3(0.2126, 0.7152, 0.0722));
	// The brightest seams are subpixel after downsampling. Compress their
	// highlights together so no single collar outshines the face above it.
	float peak = max(luma - 0.30, 0.0);
	float compression = smoothstep(0.60, 0.74, UV.y) * (peak - peak / (1.0 + 3.1 * peak));
	subject.rgb *= 1.0 - compression / max(0.001, luma);
	luma -= compression;
	vec3 slate = mix(vec3(0.88, 0.98, 1.09) * luma, subject.rgb, 0.78);
	// Leave the busts free on the shelf with an organic curved chest dissolve so
	// unselected busts never terminate on a uniform horizontal cut line.
	float shoulder = smoothstep(0.48, 0.78, UV.y);
	float arch_y = UV.y + 0.11 * pow(abs(UV.x - 0.48) * 2.0, 1.5);
	float hem_fade = mix(1.0 - smoothstep(0.73, 0.99, arch_y), 1.0, emphasis);
	// Match the bridge's exact warm-amber right / cool-blue left directional contour lighting.
	float out_ur = texture(TEXTURE, clamp(UV + vec2(2.0, -1.5) * TEXTURE_PIXEL_SIZE, vec2(0.0), vec2(1.0))).a;
	float out_ur2 = texture(TEXTURE, clamp(UV + vec2(3.8, -2.7) * TEXTURE_PIXEL_SIZE, vec2(0.0), vec2(1.0))).a;
	float rim_warm = clamp(subject.a - 0.58 * out_ur - 0.42 * out_ur2, 0.0, 1.0) * smoothstep(0.08, 0.45, subject.a);
	float out_ul = texture(TEXTURE, clamp(UV + vec2(-2.0, -1.2) * TEXTURE_PIXEL_SIZE, vec2(0.0), vec2(1.0))).a;
	float out_ul2 = texture(TEXTURE, clamp(UV + vec2(-3.6, -2.2) * TEXTURE_PIXEL_SIZE, vec2(0.0), vec2(1.0))).a;
	float rim_cool = clamp(subject.a - 0.58 * out_ul - 0.42 * out_ul2, 0.0, 1.0) * smoothstep(0.08, 0.45, subject.a);
	float dark_cloth = shoulder * (1.0 - smoothstep(0.03, 0.16, luma));
	vec3 split_grade = mix(vec3(0.92, 1.02, 1.14), vec3(1.08, 1.00, 0.90), smoothstep(0.28, 0.72, UV.x));
	vec3 rim_tint = vec3(0.74, 0.55, 0.34) * rim_warm * (0.46 + 0.42 * shoulder + 0.22 * emphasis)
			+ vec3(0.28, 0.54, 0.80) * rim_cool * (0.42 + 0.38 * shoulder + 0.18 * emphasis)
			+ vec3(0.020, 0.034, 0.052) * dark_cloth;
	float free_edge = mix(1.0, smoothstep(0.0, 0.105, min(UV.x, 1.5 * (1.0 - UV.x))), shoulder) * hem_fade;
	float x = UV.x - (1.0 - UV.y) * cant;
	float edge = smoothstep(0.0, fwidth(x), min(x, bay_width - x));
	vec3 graded = mix(slate * split_grade * 0.90, subject.rgb * mix(vec3(1.0), split_grade, 0.45), emphasis) + rim_tint;
	COLOR = vec4(graded, opacity * subject.a * mix(free_edge, edge, emphasis));
}
"""
const ICE_STEEL := Color("80bfdb")
const CHAMPAGNE_BRASS := Color("e2be78")
const SIGNAL_CRIMSON := Color("df5460")
const ICE_WHITE := Color("eef5fa")
const MIST_SLATE := Color("a3b7c7")
const OBSIDIAN_ETCH := Color(0.012, 0.024, 0.043, 0.78)
const EMPIRE_CODES := {"caldari": "CAL", "gallente": "GAL", "amarr": "AMA", "minmatar": "MIN"}
const FLAGSHIP_HULL_CN := {
	&"rokh": "鹏鲲级战列舰", &"typhoon": "台风级战列舰",
	&"raven": "乌鸦级战列舰", &"megathron": "万王宝座级战列舰", &"apocalypse": "灾难级战列舰",
	&"maelstrom": "死亡漩涡级战列舰", &"dominix": "多米尼克斯级战列舰", &"abaddon": "地狱天使级战列舰",
}

static var _lob_display: FontVariation
static var _font_micro: FontVariation
static var _lob_body: FontVariation


static func _ensure_lobby_fonts() -> void:
	if _lob_display != null:
		return
	_lob_display = FontVariation.new()
	_lob_display.base_font = BOLD
	# The packaged bold subset lacks characters in several proper names.
	_lob_display.fallbacks = [FONT.heavy()]
	_lob_display.variation_transform = Transform2D(Vector2(0.93, 0.0), Vector2(0.0, 1.0), Vector2.ZERO)
	_lob_display.spacing_glyph = 1
	_lob_display.opentype_features = {"tnum": 1}

	_font_micro = FontVariation.new()
	_font_micro.base_font = BOLD
	_font_micro.fallbacks = [FONT.heavy()]
	_font_micro.spacing_glyph = 2
	_font_micro.opentype_features = {"tnum": 1, "kern": 0}

	_lob_body = FontVariation.new()
	_lob_body.base_font = REGULAR
	_lob_body.opentype_features = {"tnum": 1}


static func _etched(canvas: CanvasItem, font: Font, x: float, cy: float, width: float,
		s: String, px: int, ink: Color, align := LEFT) -> void:
	if ink.a <= .004 or s.is_empty():
		return
	var fs := FONT.s(px)
	var measured := font.get_string_size(s, LEFT, -1, fs).x
	if width > 0. and measured > width:
		fs = maxi(9, floori(float(fs) * width / measured))
	var baseline := cy + (font.get_ascent(fs) - font.get_descent(fs)) * .5
	var at := Vector2(roundf(x), roundf(baseline))
	canvas.draw_string_outline(font, at + Vector2.DOWN, s, align, width, fs, 1,
			Color(OBSIDIAN_ETCH, OBSIDIAN_ETCH.a * ink.a))
	canvas.draw_string(font, at, s, align, width, fs, ink)


var _roster := KITS.playable_commanders()
var _picked: Array = []
var _time_left := PICK_SECONDS
var _choices: Array[Button] = []
var _faces: Array[TextureRect] = []
var _go: Button
var _account
var _account_button: Button
var _mp
var _mp_button: Button
var _local_id_button: Button
var _reopen_mp_after_login := false
var _back: Button
var _codex_button: Button
var _fleet_button: Button
var _settings_button: Button
var _settings: SettingsMenu
var _v_launch := LAUNCH_PLATE
var _v_account := ACCOUNT_PLATE
var _v_mp := MULTIPLAYER_PLATE
var _v_local := LOCAL_ID_PLATE
var _v_menu := MENU_PLATE
var _v_codex := CODEX_PLATE
var _v_fleet := FLEET_PLATE
var _v_settings := SETTINGS_PLATE
var _age := 0.
var _preview := 0
var _swap_age := 1.
var _swap_dir := 1.
var _weights: Array[float] = []
var _sweeps: Array[float] = []
var _locks: Array[float] = []
var _kit_lines := {}
var _payoff := RegEx.create_from_string("[+−-]?[0-9]+%?")
var _launching := false
var _launch_age := 0.
var _stage_3d: STAGE_3D
var _veil: ColorRect


func _ready() -> void:
	FONT.load_from_settings()
	_ensure_lobby_fonts()
	_settings = SettingsMenu.new(EveAudio.for_music(self, "draft"))
	add_child(_settings)
	_account = ACCOUNT.new()
	add_child(_account)
	_account.changed.connect(_on_account_changed)
	_account.closed.connect(_on_account_panel_closed)
	_mp = MP.new()
	add_child(_mp)
	_mp.closed.connect(_on_mp_closed)
	_mp.session_changed.connect(_on_account_changed)
	_mp.request_login.connect(_on_mp_request_login)
	_mp.match_started.connect(_on_mp_match_started)
	_stage_3d = STAGE_3D.new()
	_stage_3d.name = "CommanderStage3D"
	_stage_3d.show_behind_parent = true
	add_child(_stage_3d)
	_stage_3d.portraits_updated.connect(_sync_rail_portraits)
	_veil = ColorRect.new()
	_veil.name = "DossierVeil"
	_veil.show_behind_parent = true
	_veil.mouse_filter = MOUSE_FILTER_IGNORE
	var veil_mat := ShaderMaterial.new()
	veil_mat.shader = Shader.new()
	veil_mat.shader.code = DOSSIER_VEIL
	_veil.material = veil_mat
	mount(_veil, VEIL_BOUNDS)
	_picked.resize(CONTEXT.PLAYER_NAMES.size())
	_picked.fill(-1)
	var portrait_mat := ShaderMaterial.new()
	portrait_mat.shader = Shader.new()
	portrait_mat.shader.code = RAIL_PORTRAIT
	var span := INDEX_RAIL.size.y - 8.
	portrait_mat.set_shader_parameter("cant", MULLION_SLOPE)
	portrait_mat.set_shader_parameter("bay_width", PORTRAIT_WIDTH / span)
	var slot_width := (INDEX_RAIL.size.x - RAIL_GAP * (_roster.size() - 1)) / _roster.size()
	for i in _roster.size():
		_weights.append(float(i == _preview))
		_sweeps.append(1.)
		_locks.append(0.)
		var c := _roster[i]
		var pick := button("Pick%d" % i, Rect2(0, 0, slot_width, INDEX_RAIL.size.y), "", _on_pick.bind(i))
		# Keep the whole strip readable on hover. The dossier is the only preview.
		pick.accessibility_name = "%s，%s，%s，%s，%s" % [
				c.name, c.empire_cn, c.skill.name, c.secret.card_name, c.exclusive.name]
		pick.mouse_entered.connect(_inspect.bind(i))
		pick.mouse_exited.connect(_clear_preview.bind(i))
		pick.focus_entered.connect(_inspect.bind(i))
		pick.focus_exited.connect(_clear_preview.bind(i))
		_choices.append(pick)
		var face := TextureRect.new()
		face.mouse_filter = MOUSE_FILTER_IGNORE
		face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		face.texture_filter = TEXTURE_FILTER_LINEAR
		# Keep the original eye height and scale, exposing the full square at the sill.
		face.size = Vector2(span, span)
		face.position = Vector2((PORTRAIT_WIDTH - span) * .5, INDEX_RAIL.size.y - span)
		face.material = portrait_mat
		pick.add_child(face)
		_faces.append(face)
	_sync_rail_portraits()
	_go = button("Start", LAUNCH_PLATE, "进入对局", _enter_battle, "", ICE_STEEL)
	_go.disabled = true
	_go.modulate.a = 0.
	_account_button = _portal_button("Account", ACCOUNT_PLATE, "注册账号", "注册账号 / 登录与账号资料", _open_account, false)
	_mp_button = _portal_button("Multiplayer", MULTIPLAYER_PLATE, "联机大厅", "联机大厅", _open_multiplayer, true)
	_local_id_button = _portal_button("LocalId", LOCAL_ID_PLATE, "编辑本地ID", "编辑本地席位 ID（仅本地）", _open_seat_profile, false)
	_back = button("MainMenu", MENU_PLATE, "返回主菜单", _settings.back_to_menu, "", ICE_STEEL)
	_codex_button = button("Codex", CODEX_PLATE, "图鉴", _open_codex, "", ICE_STEEL)
	_fleet_button = button("Fleet", FLEET_PLATE, "舰队构成", _open_fleet, "", ICE_STEEL)
	_settings_button = button("Settings", SETTINGS_PLATE, "设置  [Esc]", _settings.toggle, "", ICE_WHITE)
	_settings_button.set_meta(&"lobby_settings", true)
	_settings_button.process_mode = Node.PROCESS_MODE_ALWAYS
	resized.connect(_layout)
	_layout()
	_sync_account_button()


func _portal_button(id: String, rect: Rect2, label: String, description: String, action: Callable, primary := false) -> Button:
	var b := Button.new()
	b.name = id
	b.text = label
	b.accessibility_name = description
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.focus_mode = Control.FOCUS_ALL
	b.position = rect.position
	b.size = rect.size
	if _lob_display != null:
		b.add_theme_font_override("font", _lob_display)
	FONT.fs(b, roundi(28. * mobile_ui_k()))
	b.add_theme_constant_override("outline_size", 0)
	var ink := ICE_WHITE if primary else Color("f4e7cd")
	b.add_theme_color_override("font_color", ink)
	b.add_theme_color_override("font_focus_color", ink)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
	for state in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(state, _portal_style(primary, state))
	var stripe := ColorRect.new()
	stripe.color = Color("68b5d6") if primary else Color("c9a96a")
	stripe.position = Vector2.ZERO
	stripe.size = Vector2(rect.size.x, 2.)
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(stripe)
	b.pressed.connect(action)
	add_child(b)
	return b


func _portal_style(primary: bool, state: String) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(3)
	sb.set_border_width_all(1)
	sb.content_margin_left = 16.
	sb.content_margin_right = 16.
	sb.content_margin_top = 10.
	sb.content_margin_bottom = 8.
	var hot := state == "hover" or state == "focus"
	var down := state == "pressed"
	if primary:
		sb.bg_color = Color(0.07, 0.21, 0.28, 0.94) if not hot else Color(0.10, 0.30, 0.39, 0.97)
		if down:
			sb.bg_color = Color(0.04, 0.15, 0.21, 0.96)
		sb.border_color = Color("9fdcf2") if not hot else Color("e6f7ff")
	else:
		sb.bg_color = Color(0.035, 0.075, 0.115, 0.92) if not hot else Color(0.08, 0.155, 0.215, 0.95)
		if down:
			sb.bg_color = Color(0.025, 0.06, 0.095, 0.95)
		sb.border_color = Color(0.74, 0.63, 0.43, 0.88) if not hot else Color("f4e7cd")
	return sb


func _open_account() -> void:
	if _launching or _settings.visible or _account == null:
		return
	if _mp != null and _mp.visible:
		return
	_reopen_mp_after_login = false
	_account.open_panel()


func _open_multiplayer() -> void:
	if _launching or _settings.visible or _account.visible or _mp == null:
		return
	_mp.open_panel()


func _open_seat_profile() -> void:
	if _launching or _settings.visible or (_account != null and _account.visible) or (_mp != null and _mp.visible):
		return
	SEAT_PROFILE_PANEL.open_for(get_tree(), 0)


func _on_mp_closed() -> void:
	queue_redraw()


func _on_mp_match_started(room: Dictionary) -> void:
	if _launching or room.is_empty() or not bool(room.get("started", false)):
		return
	if not ACCOUNT.is_logged_in():
		return
	var members: Array = room.get("members", []) as Array if typeof(room.get("members", [])) == TYPE_ARRAY else []
	var uid := str(CONTEXT.account_user.get("id", ""))
	var my_slot := -1
	for i in members.size():
		if typeof(members[i]) == TYPE_DICTIONARY and str((members[i] as Dictionary).get("user_id", "")) == uid:
			my_slot = int(members[i].get("slot", i))
			if room.get("match_slots") is Dictionary:
				my_slot = int(room.match_slots.get(uid, my_slot))
			break
	if my_slot < 0 or my_slot >= 6:
		return
	_launching = true
	CONTEXT.online_mode = true
	var is_host := uid == str(room.host_id) if room.has("host_id") else my_slot == 0
	CONTEXT.online_role = "host" if is_host else "guest"
	CONTEXT.online_human_count = room.match_slots.size() if room.get("match_slots") is Dictionary else members.size()
	if not _picked.is_empty() and int(_picked[0]) >= 0:
		CONTEXT.commander_index = int(_picked[0])
	CONTEXT.online_slot = my_slot
	CONTEXT.online_room_code = str(room.get("code", ""))
	CONTEXT.online_room_mode = str(room.get("mode", "casual"))
	CONTEXT.online_ai_fill = bool(room.get("ai_fill", true))
	CONTEXT.online_members = members.duplicate(true)
	CONTEXT.online_user_id = uid
	var rank: Dictionary = CONTEXT.account_user.get("rank", {}) as Dictionary if typeof(CONTEXT.account_user.get("rank", {})) == TYPE_DICTIONARY else {}
	CONTEXT.online_rank_label = str(rank.get("label", ""))
	CONTEXT.player_picks = []
	var sd := int(room.get("created_at", 0)) % 2000000011
	CONTEXT.seed_value = 20261101 + sd if sd > 0 else 20261101 + int(room.get("started_at", 0)) % 2000000011
	_mp.close_for_match()
	EveUiAudio.play("menu.start")
	CONTEXT.transition(self, CONTEXT.BATTLE, 0.3)


func _on_mp_request_login() -> void:
	_reopen_mp_after_login = true
	if _mp != null and _mp.visible:
		_mp.close()
	if not _launching and not _settings.visible and not _account.visible:
		_account.open_panel()


func _on_account_panel_closed() -> void:
	var reopen := _reopen_mp_after_login
	_reopen_mp_after_login = false
	if reopen and ACCOUNT.is_logged_in() and not _launching and not _settings.visible:
		if _mp != null and not _mp.visible:
			_mp.open_panel()
			return
	_on_account_closed()


func _on_account_changed() -> void:
	_sync_account_button()
	if _mp != null:
		_mp.on_account_changed()
	queue_redraw()


func _on_account_closed() -> void:
	queue_redraw()


func _sync_account_button() -> void:
	if _account_button == null:
		return
	var state := "未登录"
	if ACCOUNT.is_logged_in():
		state = "已登录 · %s" % str(CONTEXT.account_user.get("display_id", ""))
	_account_button.accessibility_name = "注册账号（%s）" % state
	_account_button.tooltip_text = "注册账号 / 账号资料（%s）" % state


func _open_codex() -> void:
	if SEAT_PROFILE_PANEL.is_open() or get_node_or_null("ScCodex") != null or get_node_or_null("ScFleetPage") != null:
		return
	if _launching or _settings.visible or (_account != null and _account.visible) or (_mp != null and _mp.visible):
		return
	if not ResourceLoader.exists(CODEX_SCENE):
		push_warning("Missing codex scene: " + CODEX_SCENE)
		return
	if ResourceLoader.exists(CODEX_SCRIPT):
		var codex := ResourceLoader.load(CODEX_SCRIPT) as Script
		if codex != null and codex.has_method(&"open_overlay"):
			codex.call(&"open_overlay", self)
			return
	var error := get_tree().change_scene_to_file(CODEX_SCENE)
	if error != OK:
		push_warning("Unable to open codex: " + error_string(error))


## 打开「舰队构成」页（overlay 方式挂在大厅上，暂停大厅选人倒计时）。
func _open_fleet() -> void:
	if SEAT_PROFILE_PANEL.is_open() or get_node_or_null("ScCodex") != null or get_node_or_null("ScFleetPage") != null:
		return
	if _launching or _settings.visible or (_account != null and _account.visible) or (_mp != null and _mp.visible):
		return
	if not ResourceLoader.exists(FLEET_PAGE_SCENE):
		push_warning("Missing fleet page scene: " + FLEET_PAGE_SCENE)
		return
	var script: Script = ResourceLoader.load(FLEET_PAGE_SCRIPT) as Script
	if script != null and script.has_method(&"open_overlay"):
		script.call(&"open_overlay", self)
		return
	var error := get_tree().change_scene_to_file(FLEET_PAGE_SCENE)
	if error != OK:
		push_warning("Unable to open fleet page: " + error_string(error))


func _sync_rail_portraits() -> void:
	for i in _faces.size():
		_faces[i].texture = STAGE_3D.cached_portraits[i]
	queue_redraw()


## 转场加载幕布（sc_context.Transit）轮询：全部真实头像/3D 指挥官就绪前不揭开大厅。
func is_entry_ready() -> bool:
	return _stage_3d != null and _stage_3d.is_stage_ready()


func get_entry_progress() -> float:
	return _stage_3d.entry_progress() if _stage_3d != null else 0.0


func _layout() -> void:
	var origin := ((size - BASE) * .5).round()
	var k := mobile_ui_k()
	var lk := (MOBILE_LAUNCH_K if k > 1.001 else 1.0)
	var launch_rect := LAUNCH_PLATE
	if k > 1.001:
		launch_rect = Rect2(LAUNCH_PLATE.end.x - LAUNCH_PLATE.size.x * lk,
				LAUNCH_PLATE.end.y - LAUNCH_PLATE.size.y * lk,
				LAUNCH_PLATE.size.x * lk, LAUNCH_PLATE.size.y * lk)
	_v_launch = launch_rect
	_stage_3d.size = size
	_veil.position = origin + VEIL_BOUNDS.position
	_go.position = origin + launch_rect.position
	_go.size = launch_rect.size
	var account_r := ACCOUNT_PLATE
	var mp_r := MULTIPLAYER_PLATE
	var local_r := LOCAL_ID_PLATE
	if k > 1.001:
		# 手机横屏：三枚竖排大钮比 1.3× 档再收 10%，底边落在下方横栏顶线（逻辑 y=840）上。
		var btn_k := k * .9
		var pw := ACCOUNT_PLATE.size.x * btn_k
		var ph := ACCOUNT_PLATE.size.y * btn_k
		var gap := (MULTIPLAYER_PLATE.position.y - ACCOUNT_PLATE.end.y) * btn_k
		var right := ACCOUNT_PLATE.end.x
		var bottom := 840.0
		var y3 := bottom - ph
		var y2 := y3 - gap - ph
		var y1 := y2 - gap - ph
		account_r = Rect2(right - pw, y1, pw, ph)
		mp_r = Rect2(right - pw, y2, pw, ph)
		local_r = Rect2(right - pw, y3, pw, ph)
		FONT.fs(_account_button, roundi(28.0 * btn_k))
		FONT.fs(_mp_button, roundi(28.0 * btn_k))
		FONT.fs(_local_id_button, roundi(28.0 * btn_k))
	_v_account = account_r
	_v_mp = mp_r
	_v_local = local_r
	_account_button.position = origin + account_r.position
	_account_button.size = account_r.size
	_mp_button.position = origin + mp_r.position
	_mp_button.size = mp_r.size
	_local_id_button.position = origin + local_r.position
	_local_id_button.size = local_r.size
	# 顶部四枚图标钮：放大 1.3×，右对齐保持在同一列。
	var menu_r := MENU_PLATE
	var codex_r := CODEX_PLATE
	var fleet_r := FLEET_PLATE
	var settings_r := SETTINGS_PLATE
	if k > 1.001:
		var bw := MENU_PLATE.size.x * k
		var bh := MENU_PLATE.size.y * k
		var gx := (CODEX_PLATE.position.x - MENU_PLATE.end.x) * k
		var gy := (FLEET_PLATE.position.y - CODEX_PLATE.end.y) * k
		var right := SETTINGS_PLATE.end.x
		var x_set := right - bw
		var x_mid := x_set - gx - bw
		var x_back := x_mid - gx - bw
		menu_r = Rect2(x_back, MENU_PLATE.position.y, bw, bh)
		codex_r = Rect2(x_mid, CODEX_PLATE.position.y, bw, bh)
		settings_r = Rect2(x_set, SETTINGS_PLATE.position.y, bw, bh)
		fleet_r = Rect2(x_mid, CODEX_PLATE.end.y + gy, bw, bh)
	_v_menu = menu_r
	_v_codex = codex_r
	_v_fleet = fleet_r
	_v_settings = settings_r
	_back.position = origin + menu_r.position
	_back.size = menu_r.size
	_codex_button.position = origin + codex_r.position
	_codex_button.size = codex_r.size
	_fleet_button.position = origin + fleet_r.position
	_fleet_button.size = fleet_r.size
	_settings_button.position = origin + settings_r.position
	_settings_button.size = settings_r.size
	var pitch := (INDEX_RAIL.size.x - _choices[0].size.x) / maxi(1, _choices.size() - 1)
	for i in _choices.size():
		_choices[i].position = origin + INDEX_RAIL.position + Vector2(roundf(i * pitch), 0.)
	_stage_3d.set_commander(_preview, int(_picked[0]) == _preview, 1., _faction_cold(_preview))
	queue_redraw()


static func _quint_out(t: float) -> float:
	var c := clampf(t, 0., 1.)
	return 1. - pow(1. - c, 5.)


func _exit_progress(delay: float, duration: float) -> float:
	return _quint_out((_launch_age - delay) / maxf(.001, duration))


func _faction_cold(idx: int) -> Color:
	return STAGE_3D.empire_accent(_roster[idx].empire).lerp(ICE_STEEL, .14)


func _input(event: InputEvent) -> void:
	if get_node_or_null("ScCodex") != null:
		return
	if get_node_or_null("ScFleetPage") != null:
		return
	if SEAT_PROFILE_PANEL.is_open():
		return
	if _account != null and _account.visible:
		if SettingsMenu.is_cancel(event):
			get_viewport().set_input_as_handled()
			_account.close()
		return
	if _mp != null and _mp.visible:
		if SettingsMenu.is_cancel(event):
			get_viewport().set_input_as_handled()
			_mp.close()
		return
	if not _launching and SettingsMenu.is_cancel(event):
		get_viewport().set_input_as_handled()
		_settings.toggle()


func _process(delta: float) -> void:
	if SEAT_PROFILE_PANEL.is_open():
		return
	if _settings.visible or (_account != null and _account.visible) or (_mp != null and _mp.visible):
		return
	if _launching:
		_launch_age = minf(LAUNCH_TIME, _launch_age + delta)
	_age += delta
	_swap_age = minf(1., _swap_age + delta / SWAP_TIME)
	for i in _choices.size():
		_weights[i] = move_toward(_weights[i], float(i == _preview), delta / .15)
		_sweeps[i] = minf(1., _sweeps[i] + delta / .24)
		_locks[i] = move_toward(_locks[i], float(i == _picked[0]), delta / .20)
		_faces[i].set_instance_shader_parameter("emphasis", _weights[i])
		_faces[i].modulate.a = _choice_alpha(i)
	for i: int in range(1, _picked.size()):
		if _picked[i] < 0 and _age >= .8 * i:
			_ai_pick(i)
	var prior := ceili(_time_left)
	_time_left = maxf(0., _time_left - delta)
	var left := ceili(_time_left)
	if not _launching and left > 0 and left <= 3 and left < prior:
		EveUiAudio.play("round.urgent")
	var go_progress := (_age - .12) / .24
	var go_out := _exit_progress(.04, .20)
	_go.modulate.a = _quint_out(go_progress) * (1. - go_out)
	_go.disabled = _launching or go_progress < 1.
	_stage_3d.stage_reveal = _quint_out((_age - .01) / .26) * (1. - _exit_progress(.04, .22))
	_go.queue_redraw()
	queue_redraw()
	if _time_left <= 0.:
		_enter_battle()


func _inspect(idx: int) -> void:
	if _launching or idx < -1 or idx >= _roster.size():
		return
	# 锁定指挥官后预览锁死在该指挥官上：鼠标划过/焦点落到其他指挥官都不再切换展示，
	# 避免玩家把鼠标移向「开始游戏」时半路划到别的指挥官；重新点击其他指挥官仍可改选。
	var locked: int = int(_picked[0])
	if locked >= 0 and idx != locked:
		return
	var next := idx if idx >= 0 else maxi(0, locked)
	if next != _preview:
		_swap_dir = 1. if next > _preview else -1.
		_preview = next
		_swap_age = 0.
		_sweeps[next] = 0.
	_stage_3d.set_commander(next, int(_picked[0]) == next, _swap_dir, _faction_cold(next))


func _clear_preview(idx: int) -> void:
	# Focus can leave a different card after the pointer has already moved.
	if _preview != idx:
		return
	var focus := get_viewport().gui_get_focus_owner()
	var focused := _choices.find(focus) if focus is Button else -1
	_inspect(focused if focused != idx else -1)


func _select(idx: int) -> void:
	_on_pick(idx)


func _on_pick(idx: int) -> void:
	if _launching or idx < 0 or idx >= _roster.size():
		return
	if _account != null and _account.visible:
		return
	if _mp != null and _mp.visible:
		return
	_picked[0] = idx
	_sweeps[idx] = 0.
	_inspect(idx)
	EveUiAudio.play("commander.select")
	queue_redraw()


func _draw() -> void:
	if not is_node_ready():
		return
	var origin := ((size - BASE) * .5).round()
	var flank := origin.x + 612.
	fade(Rect2(0., 0., flank, size.y), .98, 0., true)
	fade(Rect2(size.x - flank, 0., flank, size.y), 0., .98, true)
	fade(Rect2(0., 0., size.x, origin.y + 176.), .43, 0.)
	var vis := _quint_out(_age / .28) * (1. - _exit_progress(.02, .20))
	draw_set_transform(origin)
	_draw_transom(origin, vis)
	_draw_top_header(origin, vis)
	_showcase(vis)
	draw_set_transform(Vector2.ZERO)
	for i in _choices.size():
		_choice(i)


static func _mullion(rise: float) -> Vector2:
	return Vector2(rise * MULLION_SLOPE, -rise)


func _draw_transom(origin: Vector2, a: float) -> void:
	var left := -origin.x
	var right := size.x - origin.x
	var bottom := size.y - origin.y
	var y := SHELF_Y + .5
	# A shallow return in the same extrusion carries the launch bay.
	# Keep both ends on the viewport edges even on wider displays.
	fade(Rect2(left, SHELF_Y - 52., size.x, 52.), 0., .54)
	var bay := Vector2(_v_launch.position.x - 72., y - 22.)
	var rim := PackedVector2Array([Vector2(left, y), bay - _mullion(22.), bay, Vector2(right, bay.y)])
	var lip := Color("131f29")
	var inset := Color("0b121a")
	var shelf := rim.duplicate()
	shelf.append(Vector2(right, y + 45.))
	shelf.append(Vector2(left, y + 45.))
	draw_polygon(shelf, PackedColorArray([lip, lip, lip, lip, inset, inset]))
	draw_rect(Rect2(left, y + 45., size.x, bottom - y - 45.), inset)
	fade(Rect2(left, y + 45., size.x, bottom - y - 45.), 0., .55)
	draw_polyline(rim, Color(MIST_SLATE, .23 * a), 1., true)
	draw_line(bay, bay - _mullion(INDEX_RAIL.end.y + 14.5 - bay.y), Color(MIST_SLATE, .10 * a), 1., true)
	draw_line(Vector2(left, INDEX_RAIL.end.y + 14.5), Vector2(right, INDEX_RAIL.end.y + 14.5),
			Color(STEEL, .16 * a))


func _draw_top_header(origin: Vector2, a: float) -> void:
	var ready := _picked.size() - _picked.count(-1)
	var seconds := ceili(_time_left)
	var ink := SIGNAL_CRIMSON if seconds <= 5 else ICE_STEEL
	var k := mobile_ui_k()
	var base := origin
	if k > 1.001:
		# 倒计时/进度线/人数整组以右下角为锚放大 1.3×（坐标按锚点归一化后统一缩放）。
		var anchor := Vector2(1824., 145.)
		draw_set_transform(origin + anchor, 0., Vector2(k, k))
		base = anchor
	UI_ICONS.draw_t2(self, Rect2(Vector2(1500., 80.) - base, Vector2(32., 32.)), &"ready", Color(ICE_STEEL, a))
	_etched(self, _figures, 1538. - base.x, 96. - base.y, 110., "%02d / %02d" % [ready, _picked.size()], 21,
			Color(ICE_WHITE, a))
	_etched(self, _figures, 1634. - base.x, 96. - base.y, 190., "%02d:%02d" % [floori(seconds / 60.), seconds % 60],
			41, Color(ink if seconds <= 5 else ICE_WHITE, a), RIGHT)
	draw_line(Vector2(1500., 145.) - base, Vector2(1824., 145.) - base, Color(MIST_SLATE, .27 * a))
	draw_line(Vector2(1500., 145.) - base, Vector2(1500., 145.) - base + Vector2(324. * _time_left / PICK_SECONDS, 0.),
			Color(ink, a), 2.)
	if k > 1.001:
		draw_set_transform(origin)
	# 悬停/聚焦在右上角三个图标按钮时，在按钮正下方显示对应标题。
	if _settings == null or not _settings.visible:
		_hover_caption(_back, _v_menu, "返回主标题", a)
		_hover_caption(_codex_button, _v_codex, "查看图鉴", a)
		_hover_caption(_fleet_button, _v_fleet, "舰队构成", a)
		_hover_caption(_settings_button, _v_settings, "设置", a)


func _hover_caption(b: Button, plate: Rect2, label: String, a: float) -> void:
	if b == null or not is_instance_valid(b):
		return
	var hot := _quint_out(clampf((b as Instrument).heat, 0., 1.)) if b is Instrument else (1. if b.is_hovered() else 0.)
	if hot <= .01:
		return
	var alpha := a * hot
	var k := mobile_ui_k()
	var box := Rect2(plate.position.x + 2., plate.end.y + 6. * k, plate.size.x - 4., 24. * k)
	draw_rect(box, Color("050b12", .84 * alpha), true)
	draw_line(Vector2(box.position.x + 10., box.position.y + .5),
			Vector2(box.end.x - 10., box.position.y + .5), Color(ICE_STEEL, .62 * alpha), 1.)
	_etched(self, _lob_display, plate.position.x, plate.end.y + 18. * k, plate.size.x,
			label, roundi(15. * k), Color(ICE_WHITE, alpha), CENTER)


func _launch(b: Instrument, p: Vector2, _ink: Color) -> void:
	var hot := _quint_out(b.heat)
	var face := Rect2(Vector2.ZERO, b.size).grow(-1.5 if b.button_pressed else -.5)
	var cant := _mullion(face.size.y)
	var foot := Vector2(face.position.x, face.end.y)
	var crown := Vector2(face.end.x, face.position.y)
	var plate := PackedVector2Array([foot, foot + cant, crown, crown - cant])
	b.draw_colored_polygon(plate, Color("0a121d").lerp(ICE_STEEL, .10 + .10 * hot))
	plate.append(foot)
	b.draw_polyline(plate, Color(ICE_STEEL, .66 + .30 * hot), 1., true)
	b.draw_line(foot, foot + cant, ICE_STEEL.lerp(ICE_WHITE, .26 + .50 * hot), 2., true)
	# 剑标前置，与标题「开始游戏」同一水平中线；悬停时两者一起轻微前移/提亮，按下同步下沉。
	var lead := 2. * hot
	var drop := b._weight
	var lk := (MOBILE_LAUNCH_K if mobile_ui_k() > 1.001 else 1.0)
	var launch_ink := MIST_SLATE.lerp(ICE_WHITE, .80 + .20 * hot)
	_action_icon(b, Vector2(46. * lk + lead, p.y + drop), &"engage", launch_ink, 38. * lk)
	_etched(b, _lob_display, 78. * lk + lead, p.y + drop, 128. * lk, "开始游戏", roundi(22. * lk), launch_ink)
	var tip := Vector2(face.end.x - 34. * lk + 3. * hot, p.y)
	b.draw_polyline(PackedVector2Array([tip + Vector2(-7., -7.) * lk, tip, tip + Vector2(-7., 7.) * lk]),
			ICE_STEEL.lerp(ICE_WHITE, hot), 1.6 * lk, true)


func _showcase(vis: float) -> void:
	var c := _roster[_preview]
	var chosen := int(_picked[0]) == _preview
	var accent := _faction_cold(_preview)
	var k := _quint_out(_swap_age)
	var alpha := vis * (.54 + .46 * k)
	var x := 998. + roundf(_swap_dir * (1. - k) * 7.)
	const W := DOSSIER_WIDTH
	var ink := Color(accent.lerp(ICE_WHITE, .28), alpha)
	var text_ink := Color(ICE_WHITE, alpha)
	var muted := Color(MIST_SLATE, alpha)
	var hull: String = FLAGSHIP_HULL_CN[STAGE_3D.FLAGSHIP_IDS[c.id]]
	_etched(self, _font_micro, x, 339., W, "%s   ·   %s" % [c.empire_cn, "MIX" if c.id == KITS.MIMIC else EMPIRE_CODES[c.empire]], 14, ink)
	UI_ICONS.draw_t3(self, Rect2(x + W - 22., 328., 22., 22.), &"check" if chosen else &"target",
			Color(CHAMPAGNE_BRASS, alpha) if chosen else muted)
	_etched(self, _lob_display, x - 2., 385., W, c.name, 34, text_ink)
	_etched(self, _lob_body, x, 425., W, "%s     ·     旗舰  %s" % [str(c.bias).replace(" / ", "与"), hull],
			15, muted)
	draw_line(Vector2(x, 451.5), Vector2(x + W, 451.5), Color(accent, .39 * alpha))
	draw_line(Vector2(x, 451.5), Vector2(x + 64. * k, 451.5), ink, 2.)
	var white := Color(1., 1., 1., alpha)
	var y := _kit_entry(x, 480., W, HARDWARE.tactic_texture(c.skill), white,
			"主动技能", str(c.skill.name), str(c.skill.desc), ink, alpha)
	var secret: Dictionary = c.secret
	var card := "%s  ·  %s" % [secret.name, secret.card_name]
	var secret_body := "%s\n%s" % [str(secret.desc), str(secret.card_desc).replace("\n", "")]
	y = _kit_entry(x, y, W, HARDWARE.tactic_texture(secret), white,
			"秘技", card, secret_body, ink, alpha)
	var awaken_ink := Color(CHAMPAGNE_BRASS, alpha)
	_kit_entry(x, y, W, UI_ICONS.t2_texture(&"awakened"),
			Color(CHAMPAGNE_BRASS.lerp(ICE_WHITE, .24), alpha),
			"Lv.%d 科技升级" % c.exclusive.level, str(c.exclusive.name),
			str(c.exclusive.desc), awaken_ink, alpha)


# Each equally spaced station marks one card award.
func _threshold_axis(x: float, y: float, w: float, c: Dictionary, ink: Color) -> void:
	var metric: String = KITS.TRACKS[c.id][0]
	var thresholds: Array = c.secret.thresholds
	if c.id == KITS.GATE:
		metric += "艘次"
	elif c.id == KITS.WARP:
		metric += "次数"
	if thresholds.is_empty():
		metric = "每 3 " + metric
		thresholds = ["R3", "R6", "R9+"]
	var caption := Color(MIST_SLATE.lerp(ICE_WHITE, .24), ink.a)
	_etched(self, _lob_body, x, y, 76., metric, 15, caption)
	_etched(self, _lob_body, x + w - 85., y, 85., "各获 1 张", 15, caption, RIGHT)
	var rail := y + 17.5
	var first := x + 107.
	var pitch := (w - 224.) * .5
	var rule := Color(ICE_STEEL, .53 * ink.a)
	draw_line(Vector2(first - 30., rail), Vector2(first + 2. * pitch + 30., rail), rule)
	for i in thresholds.size():
		var px := first + pitch * (1 if thresholds.size() == 1 else i)
		_etched(self, _figures, px - 40., y - 2., 80., str(thresholds[i]), 22, Color(ICE_WHITE, ink.a), CENTER)
		var node := Vector2(px, rail)
		draw_colored_polygon(PackedVector2Array([node + Vector2.UP * 4.5, node + Vector2.RIGHT * 4.5,
				node + Vector2.DOWN * 4.5, node + Vector2.LEFT * 4.5]), ink)
		if i < thresholds.size() - 1:
			for tick in range(1, 6):
				var mark := node + Vector2.RIGHT * roundf(pitch * tick / 6.)
				var rise := Vector2.UP * (3. if tick == 3 else 1.5)
				draw_line(mark - rise, mark + rise, rule)


# Measure the same tabular runs we draw. Keep signs and percentages attached
# when wrapping, and cache the line breaks and pen positions across frames.
func _kit_runs(line: String, fs: int) -> Array:
	var runs := []
	var start := 0
	var pen := 0.
	for number in _payoff.search_all(line):
		var prose := line.substr(start, number.get_start() - start)
		if not prose.is_empty():
			runs.append([pen, prose, false])
			pen += _lob_body.get_string_size(prose, LEFT, -1, fs).x
		var value := number.get_string()
		runs.append([pen, value, true])
		pen += _figures.get_string_size(value, LEFT, -1, fs + 1).x
		start = number.get_end()
	if start < line.length():
		var tail := line.substr(start)
		runs.append([pen, tail, false])
		pen += _lob_body.get_string_size(tail, LEFT, -1, fs).x
	return [pen, runs]


func _wrap_clauses(text: String, width: float, fs: int) -> Array:
	var lines := []
	for paragraph in text.split("\n", false):
		var rest := paragraph.strip_edges()
		while _kit_runs(rest, fs)[0] > width and rest.length() > 1:
			var split := 1
			var best := -INF
			for i in range(1, rest.length()):
				var line := rest.left(i).strip_edges()
				var used: float = _kit_runs(line, fs)[0]
				if used > width:
					break
				var tail := rest.substr(i).strip_edges()
				if tail.is_empty() or tail[0] in "。；，、%】" or line.right(1) in ["+", "-", "−"]:
					continue
				var score := used / width
				if line.ends_with("。") or line.ends_with("；"):
					score += 3.
				elif line.ends_with("，") or line.ends_with("、"):
					score += 2.
				elif rest[i - 1].is_valid_int() and rest[i].is_valid_int():
					continue
				if tail.replace(" ", "").trim_suffix("。").length() <= 5:
					score -= 5.
				if score > best:
					best = score
					split = i
			lines.append(_kit_runs(rest.left(split).strip_edges(), fs)[1])
			rest = rest.substr(split).strip_edges()
		lines.append(_kit_runs(rest, fs)[1])
	return lines


	# 技能 / 秘技 / 觉醒三段简介：左侧图标置于细框内，右侧为类别与标题，正文占满整列。
func _kit_entry(x: float, y: float, w: float, icon_tex: Texture2D, icon_tint: Color,
		category: String, title: String, body: String, ink: Color, a: float) -> float:
	var icon_rect := Rect2(x, y, 42., 42.)
	draw_rect(icon_rect, Color("08131f", .78 * a), true)
	draw_rect(icon_rect.grow(-.5), Color(ink, .46 * a), false, 1.)
	if icon_tex != null:
		var size := Vector2(icon_tex.get_size())
		var fit := icon_rect.grow(-5.)
		var k := minf(fit.size.x / maxf(size.x, 1.), fit.size.y / maxf(size.y, 1.))
		var extent := size * k
		draw_texture_rect(icon_tex, Rect2((icon_rect.get_center() - extent * .5).round(), extent), false, icon_tint)
	var tx := x + 56.
	var tw := w - 56.
	_etched(self, _font_micro, tx, y + 10., tw, category, 13, Color(ink.lerp(ICE_WHITE, .18), a))
	_etched(self, _lob_display, tx, y + 28., tw, title, 20, Color(ICE_WHITE, a))
	var body_top := y + 48.
	var fs := clampi(FONT.s(16), 15, 17)
	var baseline := body_top + _lob_body.get_ascent(fs)
	var key := [body, w, fs]
	if not _kit_lines.has(key):
		_kit_lines[key] = _wrap_clauses(body, w, fs)
	var lines: Array = _kit_lines[key]
	var prose := Color(MIST_SLATE.lerp(ICE_WHITE, .18), a)
	var payoff := Color(CHAMPAGNE_BRASS.lerp(ICE_WHITE, .38), a)
	var leading := float(fs + 6)
	for line in lines:
		for run in line:
			var at := Vector2(x + run[0], baseline).round()
			draw_string(_figures if run[2] else _lob_body, at, run[1], LEFT, -1,
					fs + 1 if run[2] else fs, payoff if run[2] else prose)
		baseline += leading
	return body_top + leading * lines.size() + 6.


func _draw_lock(at: Vector2, ink: Color) -> void:
	draw_arc(at + Vector2.UP * 2., 4., PI, TAU, 12, ink, 1.8, true)
	draw_rect(Rect2(at + Vector2(-6., -2.), Vector2(12., 9.)), ink)
	draw_line(at + Vector2.DOWN, at + Vector2.DOWN * 4., Color(SHADOW, ink.a), 1.5)


func _choice_alpha(i: int) -> float:
	return _quint_out((_age - .04 - CHOICE_STAGGER * i) / CHOICE_BOOT_TIME) * (1. - _exit_progress(.02 * i, .16))


func _choice(i: int) -> void:
	var a := _choice_alpha(i)
	if a <= .001:
		return
	var c := _roster[i]
	var slot := _choices[i].get_rect()
	var active := _weights[i]
	var ink := MIST_SLATE.lerp(ICE_WHITE, .56)
	var start := Vector2(slot.position.x + _faces[i].position.x, slot.end.y)
	var corner := start + _mullion(_faces[i].size.y)
	var x := slot.position.x + PORTRAIT_WIDTH + 8.
	var w := slot.end.x - x
	var cy := slot.get_center().y
	var tag := "%s  ·  %s" % [c.empire_cn, str(c.bias).get_slice(" / ", 0)]
	_etched(self, _lob_display, x, cy - 12., w, c.name, 15, Color(MIST_SLATE.lerp(ICE_WHITE, active), a))
	_etched(self, _lob_body, x, cy + 16., w, tag, 12, Color(MIST_SLATE.lerp(ink, active), a * (.76 + .24 * active)))
	var sill_end := slot.end - Vector2(8., 0.)
	if i == _picked[0]:
		var brass := Color(CHAMPAGNE_BRASS, a)
		var lock := Vector2(x + 6., corner.y + 12.)
		_draw_lock(lock, brass)
		draw_line(lock + Vector2(12., .5), lock + Vector2(12. + 36. * _locks[i], .5), brass)
	if i == _preview:
		var reach := _quint_out(_sweeps[i])
		var end := corner - _mullion((44. + 30. * _locks[i]) * reach)
		draw_polyline(PackedVector2Array([end, corner, corner + Vector2(29. * reach, 0.)]),
				Color(ICE_WHITE, a), 2., true)
		var finish := start.lerp(sill_end, reach)
		var rule := PackedVector2Array([start + _mullion(14. * reach), start, finish])
		draw_polyline(rule, Color(ICE_STEEL.lerp(ICE_WHITE, .54), a), 2., true)


func _ai_pick(idx: int) -> void:
	if idx <= 0 or idx >= _picked.size():
		return
	_picked[idx] = idx % _roster.size()


func _enter_battle() -> void:
	if _launching or _settings.visible or SEAT_PROFILE_PANEL.is_open() \
			or get_node_or_null("ScCodex") != null or get_node_or_null("ScFleetPage") != null \
			or (_account != null and _account.visible):
		return
	if _mp != null and _mp.visible:
		return
	_launching = true
	mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED
	focus_behavior_recursive = FOCUS_BEHAVIOR_DISABLED
	# Freeze the lineup immediately, including an early start before AI picks.
	for i in _picked.size():
		if _picked[i] < 0:
			_picked[i] = i % _roster.size()
	CONTEXT.commander_index = int(_picked[0])
	CONTEXT.player_picks = _picked.duplicate()
	EveUiAudio.play("menu.start")
	var departure := create_tween()
	departure.tween_interval(.20)
	departure.tween_callback(CONTEXT.transition.bind(self, CONTEXT.BATTLE, LAUNCH_TIME - .20))


# The fitted StarChess surface has no mobile HUD scale. Keep desktop resolution and
# both platforms' font controls, and replace the lounge's card-table help text.
class StarChessPanel extends "res://scripts/ui/panels/eve_settings.gd":
	func _sec_display(t: VBoxContainer) -> void:
		if RESOLUTION_SCRIPT.is_enabled():
			super._sec_display(t)

	func _sec_hint(t: VBoxContainer) -> void:
		t.add_child(make_section("设置即时生效。关闭设置后继续计时。"))


# Shared by both StarChess scenes. Keep the modal outside the fitted battle surface.
class SettingsMenu extends CanvasLayer:
	const Surface := preload("res://scripts/starchess/sc_surface.gd")
	var _panel := StarChessPanel.new()
	var _shade := ColorRect.new()
	var _audio: EveAudio
	## 可选离开拦截（联机战场用：先把离场上报服务器，再切回主菜单）。
	## 返回 true 表示调用方已接管后续场景切换。
	var exit_intercept: Callable

	func _init(audio: EveAudio) -> void:
		_audio = audio
		name = "StarChessSettings"
		layer = 80
		process_mode = Node.PROCESS_MODE_ALWAYS
		hide()

	func _ready() -> void:
		_shade.color = Color("03091499")
		_shade.mouse_filter = Control.MOUSE_FILTER_STOP
		_shade.mouse_force_pass_scroll_events = false
		_shade.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_ENABLED
		add_child(_shade)
		_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		# Lounge keeps the menu footer without the campaign controls or pause switch.
		_panel.profile = StarChessPanel.PROFILE_LOUNGE
		_panel.layout_key = "starchess_settings"
		_panel.show_status_text = false
		_shade.add_child(_panel)
		# The panel persists both values. EveAudio updates the shared UI buses too.
		_panel.volume_changed.connect(_audio.set_volume)
		_panel.mute_toggled.connect(_audio.set_muted)
		_panel.back_to_menu_requested.connect(back_to_menu)
		_panel.closed.connect(_close)
		_panel.resolution_changed.connect(_place.unbind(1))
		_shade.resized.connect(_place)
		_place()

	static func is_cancel(event: InputEvent) -> bool:
		return event.is_action_pressed("ui_cancel") or (
				event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE)

	func _input(event: InputEvent) -> void:
		if not visible or get_node_or_null("/root/BugFeedbackDialog") != null:
			return
		if is_cancel(event):
			get_viewport().set_input_as_handled()
			_close()

	func _place() -> void:
		var origin := ((_shade.size - Surface.BASE) * .5).round()
		var width := clampf(Surface.BASE.x * .5, 420., 1000.)
		_panel.set_window_rect(origin.x + (Surface.BASE.x - width) * .5, origin.y + 70., width, 560.)

	func toggle() -> void:
		if visible:
			_close()
			return
		get_viewport().gui_release_focus()
		(get_parent() as Control).focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
		_panel.set_collapsed(false)
		_place()
		_panel.set_state({
			"volumes": _audio.volumes(), "muted": _audio.muted, "font_scale": Surface.FONT.scale,
		})
		show()

	func _close() -> void:
		hide()
		(get_parent() as Control).focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED

	func back_to_menu() -> void:
		if exit_intercept.is_valid() and bool(exit_intercept.call()):
			return
		_audio.stop_all()
		CONTEXT.reset()
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
