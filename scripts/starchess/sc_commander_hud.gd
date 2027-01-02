extends Control

## The portrait reports kit state. Only a played protocol opens the chooser.
signal protocol_requested(card: Dictionary, branch_id: String)
signal selector_opened()
signal selector_changed(open: bool)
signal upgrade_requested()

const HUD := Rect2(28, 918, 208, 126)
const STANDALONE := HUD
const PROTOCOLS := Rect2(356, 134, 1208, 408)
const PORTRAIT_CENTER := Vector2(62, 54)
const PORTRAIT_RADIUS := 52.0
const VISOR_BOX := Rect2(10, 2, 104, 104)
const UPGRADE_RECT := Rect2(-6, -52, 184, 44)
const XP_PLATE_RECT := Rect2(16, 96, 92, 24)
const RESOURCE_HIT_RECT := Rect2(124, 22, 70, 40)
const SECRET_HIT_RECT := Rect2(124, 66, 80, 48)
const INK := Color("eef5fa")
const STEEL := Color("8fa5b6")
const ICE := Color("68b5d6")
const TICK := Color("c8ad78")
const EDGE := Color(.78, .86, .93, .22)
const HUD_RIM := Color("5a8ca6", .32)
const DARK := Color("040911")
const FEATHER := 90
const BOOT := [.08, .22, .32, .46, .60, .74, .88, 1.]
const LEFT := HORIZONTAL_ALIGNMENT_LEFT
const RIGHT := HORIZONTAL_ALIGNMENT_RIGHT
const REGULAR := preload("res://assets/fonts/XingjianSansSC-Regular.otf")
const BOLD := preload("res://assets/fonts/XingjianSansSC-Bold.otf")
const OPTICS := preload("res://scripts/starchess/sc_tactical_card_surface.gdshader")
const SC_ICONS := preload("res://scripts/starchess/sc_icons.gd")
const RANK_CREST := preload("res://scripts/starchess/sc_rank_crest.gd")
const HARDWARE := preload("res://scripts/starchess/sc_hardware_icons.gd")
const VISOR_3D := preload("res://scripts/starchess/sc_commander_visor.gd")
const SURFACE := preload("res://scripts/starchess/sc_surface.gd")
const LEVEL_FX := preload("res://scripts/starchess/sc_level_fx.gd")
const KITS := preload("res://scripts/starchess/sc_commander_kits.gd")
const ART := {
	"intercept": "mod_mwd_thruster", "explode": "mod_damage_control",
	"overclock": "mod_heat_sink", "mirror": "mod_drone_array", "armor": "mod_reactive_armor",
}

var _state: Dictionary = {}
var _branches: Array = []
var _locked := false
var _buttons: Array[BaseButton] = []
var _protocol_card: Dictionary = {}
var _popup: Control
var _scrim := ColorRect.new()
var _veil := NinePatchRect.new()
var _plates: Dictionary[BaseButton, ShaderMaterial] = {}
var _close: BaseButton
var _heading := FontVariation.new()
var _body := FontVariation.new()
var _clock := 0.0
var _step := BOOT.size() - 1
var _visor: Control
var _promotion: LEVEL_FX.CommanderPulse
var _cap_delta := 0
var _upgrade_button: Button
var _upgrade_offer: Dictionary = {}
var _upgrade_ready := false
var _upgrade_tween: Tween
var _upgrade_time := 0.0
var _upgrade_pop := 0.0
var _xp_plate: Control
var _ring_layer: Control
var _resource_hit: Control
var _secret_hit: Control
var _backdrop: GradientTexture2D
var life_provider: Callable
const MAX_LIFE := 60.0


func _init() -> void:
	position = STANDALONE.position
	size = STANDALONE.size
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_heading.base_font = BOLD
	_heading.fallbacks = [REGULAR]
	_heading.spacing_glyph = 1
	_heading.opentype_features = {"tnum": 1, "kern": 0}
	_body.base_font = REGULAR
	_body.opentype_features = {"tnum": 1}
	_body.spacing_bottom = 3
	_backdrop = GradientTexture2D.new()
	_backdrop.width = 256
	_backdrop.height = 256
	_backdrop.fill = GradientTexture2D.FILL_RADIAL
	_backdrop.fill_from = Vector2(.5, .5)
	_backdrop.fill_to = Vector2(1., .5)
	var bg_fade := Gradient.new()
	bg_fade.offsets = PackedFloat32Array([0., .46, .76, 1.])
	bg_fade.colors = PackedColorArray([Color(DARK, .78), Color(DARK, .56), Color(DARK, .22), Color(DARK, 0.)])
	_backdrop.gradient = bg_fade
	_visor = VISOR_3D.new()
	_visor.name = "CommanderVisor3D"
	_visor.position = VISOR_BOX.position
	_visor.size = VISOR_BOX.size
	_visor.set_circle_mode(true)
	add_child(_visor)
	_ring_layer = Control.new()
	_ring_layer.name = "PortraitRing"
	_ring_layer.position = Vector2.ZERO
	_ring_layer.size = size
	_ring_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring_layer.draw.connect(_draw_ring_layer)
	add_child(_ring_layer)
	_popup = Control.new()
	_popup.name = "SelectorPanel"
	_popup.show_behind_parent = true
	_popup.hide()
	add_child(_popup)
	_scrim.name = "ProtocolScrim"
	_scrim.color = Color("060a10", .90)
	_scrim.mouse_filter = MOUSE_FILTER_STOP
	_scrim.mouse_force_pass_scroll_events = false
	_popup.add_child(_scrim)
	_make_veil()
	_close = _button(_popup, "Close", Rect2(0, 0, 94, 34), set_selector_open.bind(false))
	_close.accessibility_name = "取消协议选择"
	_close.set_meta(&"hover_label", "取消")
	for i in 5:
		_buttons.append(_button(_popup, "Branch%d" % i,
				Rect2(i * 244, 46, 232, 362), _choose.bind(i)))
	_make_upgrade_button()
	_make_xp_plate()
	_make_stat_hits()
	mouse_filter = MOUSE_FILTER_IGNORE
	set_process(true)
	_refresh()


func _ready() -> void:
	# A standalone commander keeps the lower dock. In battle the tactical rail
	# supplies the shared spine and the dark falloff behind both sections.
	for sibling in get_parent().get_children():
		if sibling.has_method(&"try_apply_armed_to_unit"):
			position = HUD.position
			size = HUD.size
			_refresh()
			break


	# 手机横屏：指挥官头像整组放大 20% 并贴到左下角。
	if SURFACE.mobile_ui_k() > 1.001:
		var mk := 1.7
		scale = Vector2(mk, mk)
		position = Vector2(0.0, 1080.0 - STANDALONE.size.y * mk)
		_refresh()


func _make_veil() -> void:
	# Stretch just the center to preserve the soft edge.
	var fade := GradientTexture2D.new()
	fade.width = 256
	fade.height = 256
	fade.fill = GradientTexture2D.FILL_RADIAL
	fade.fill_from = Vector2(.5, .5)
	fade.fill_to = Vector2(1., .5)
	fade.gradient = Gradient.new()
	fade.gradient.offsets = PackedFloat32Array([0., .35, .52, .75, 1.])
	fade.gradient.colors = PackedColorArray([Color(DARK, .85), Color(DARK, .79),
			Color(DARK, .63), Color(DARK, .17), Color(DARK, 0.)])
	fade.gradient.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
	_veil.name = "Veil"
	_veil.texture = fade
	_veil.position = -Vector2.ONE * FEATHER
	_veil.mouse_filter = MOUSE_FILTER_IGNORE
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		_veil.set_patch_margin(side, FEATHER)
	_popup.add_child(_veil)


func _button(host: Control, key: String, box: Rect2, action: Callable) -> BaseButton:
	var button := BaseButton.new()
	button.name = key
	button.position = box.position
	button.size = box.size
	button.pressed.connect(action)
	button.mouse_entered.connect(queue_redraw)
	button.mouse_exited.connect(queue_redraw)
	button.focus_entered.connect(queue_redraw)
	button.focus_exited.connect(queue_redraw)
	host.add_child(button)
	if key != "Close":
		_plates[button] = mount_plate(button, false)
	return button


# 可升级提示牌：挂在 HUD 上沿外侧，仅在可升级时由 sc_battle 打开。
func _make_upgrade_button() -> void:
	var b := Button.new()
	b.name = "UpgradePrompt"
	b.text = ""
	b.flat = true
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(state, empty)
	b.position = UPGRADE_RECT.position
	b.size = UPGRADE_RECT.size
	b.pivot_offset = Vector2(UPGRADE_RECT.size.x * .5, UPGRADE_RECT.size.y)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.accessibility_name = "升级商店"
	b.set_meta(&"hover_label", "升级商店")
	b.set_meta(&"hover_place", "above")
	b.pressed.connect(func() -> void: upgrade_requested.emit())
	b.mouse_entered.connect(func() -> void: b.queue_redraw())
	b.mouse_exited.connect(func() -> void: b.queue_redraw())
	b.draw.connect(_draw_upgrade_prompt)
	add_child(b)
	b.hide()
	_upgrade_button = b


func set_upgrade_offer(offer: Dictionary) -> void:
	if offer == _upgrade_offer:
		_upgrade_ready = bool(offer.get("show", false))
		_sync_upgrade_button()
		_sync_xp_plate()
		return
	_upgrade_offer = offer.duplicate(true)
	_upgrade_ready = bool(_upgrade_offer.get("show", false))
	_update_upgrade_copy()
	_sync_upgrade_button()
	_sync_xp_plate()
	queue_redraw()


func _update_upgrade_copy() -> void:
	if _upgrade_button == null:
		return
	var level := int(_upgrade_offer.get("level", 1))
	var next := int(_upgrade_offer.get("next", mini(level + 1, 6)))
	var cost := int(_upgrade_offer.get("cost", 0))
	var xp := int(_upgrade_offer.get("xp", 0))
	var need := int(_upgrade_offer.get("need", 0))
	var cap := int(_upgrade_offer.get("cap_delta", 0))
	var text := ""
	if need <= 0:
		text = "升级商店  ·  Lv.%d（已满级）\n指挥官已达最高等级" % level
	else:
		var fee := "免费" if cost <= 0 else "%d 能量" % cost
		text = "升级商店  ·  Lv.%d → Lv.%d\n升级费用：%s" % [level, next, fee]
		if xp > 0:
			text += "（经验抵扣后）"
		text += "\n升级经验：%d / %d（每回合结束 +1）" % [xp, need]
		if cap > 0:
			text += "\n上阵上限 +%d" % cap
		text += "\n每次升级可免费三选一支援牌"
	_upgrade_button.tooltip_text = text
	_upgrade_button.accessibility_name = text.replace("\n", "  ·  ")
	if _xp_plate != null:
		_xp_plate.tooltip_text = text
		_xp_plate.accessibility_name = text.replace("\n", "  ·  ")
		_xp_plate.queue_redraw()


func _sync_upgrade_button() -> void:
	if _upgrade_button == null:
		return
	var show_it := _upgrade_ready and not _locked and not is_selector_open() \
			and not _state.is_empty() and is_visible_in_tree()
	if show_it:
		var was := _upgrade_button.visible and _upgrade_button.modulate.a > .05
		if _upgrade_tween:
			_upgrade_tween.kill()
			_upgrade_tween = null
		_upgrade_button.visible = true
		_upgrade_button.disabled = false
		if not was:
			_upgrade_pop = 1.
			_upgrade_time = 0.
			_upgrade_button.modulate.a = 0.
			_upgrade_button.scale = Vector2(.92, .92)
			if is_inside_tree():
				_upgrade_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
				_upgrade_tween.tween_property(_upgrade_button, "modulate:a", 1., .16)
				_upgrade_tween.tween_property(_upgrade_button, "scale", Vector2.ONE, .22)
			else:
				_upgrade_button.modulate.a = 1.
				_upgrade_button.scale = Vector2.ONE
		_upgrade_button.queue_redraw()
		return
	if not _upgrade_button.visible:
		return
	if _upgrade_tween:
		_upgrade_tween.kill()
		_upgrade_tween = null
	if is_inside_tree():
		_upgrade_button.modulate.a = maxf(0., _upgrade_button.modulate.a)
		_upgrade_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_upgrade_tween.tween_property(_upgrade_button, "modulate:a", 0., .12)
		_upgrade_tween.tween_property(_upgrade_button, "scale", Vector2(.94, .94), .12)
		_upgrade_tween.chain().tween_callback(_finish_hide_upgrade)
	else:
		_finish_hide_upgrade()


func _finish_hide_upgrade() -> void:
	if _upgrade_button == null:
		return
	if _upgrade_ready and not _locked and not is_selector_open() \
			and not _state.is_empty() and is_visible_in_tree():
		return
	_upgrade_button.hide()
	_upgrade_button.modulate.a = 1.
	_upgrade_button.scale = Vector2.ONE


func _draw_upgrade_prompt() -> void:
	var b := _upgrade_button
	if b == null:
		return
	var face := Rect2(Vector2.ZERO, b.size).grow(-1.)
	var hot := not b.disabled and (b.is_hovered() or b.has_focus())
	var heat := 1.0 if hot else 0.0
	var pulse := .5 + .5 * sin(_upgrade_time * 3.2)
	var flash := clampf(_upgrade_pop, 0., 1.)
	var ink := Color("f2d69c").lerp(Color.WHITE, .12 * heat)
	var fill := .26 + .10 * heat + .06 * flash
	var border := .66 + .18 * heat + .14 * pulse + .14 * flash
	SURFACE.holo_glass(b, face, ink, fill, 6., hot or flash > .3, border)
	# 下方小尖角指向圆形头像（局部 x=68 对应头像圆心 x=62）。
	b.draw_colored_polygon(PackedVector2Array([Vector2(61., 43.), Vector2(75., 43.), Vector2(68., 50.)]),
			Color(ink, .86))
	SC_ICONS.draw_t2(b, Rect2(12., 12., 22., 22.), &"arrow_up", ink)
	var fs := 17
	var baseline := roundf(b.size.y * .5 + (_heading.get_ascent(fs) - _heading.get_descent(fs)) * .5)
	var label := "升级 Lv.%d" % int(_upgrade_offer.get("next", 2))
	b.draw_string_outline(_heading, Vector2(39., baseline), label, LEFT, -1, fs, 2, Color(DARK, .86))
	b.draw_string(_heading, Vector2(39., baseline), label, LEFT, -1, fs, INK)
	var cost := int(_upgrade_offer.get("cost", 0))
	if cost <= 0:
		var free_fs := 15
		var fw := _heading.get_string_size("免费", LEFT, -1, free_fs).x
		var fx := b.size.x - 12. - fw
		var fy := roundf(b.size.y * .5 + (_heading.get_ascent(free_fs) - _heading.get_descent(free_fs)) * .5)
		b.draw_string_outline(_heading, Vector2(fx, fy), "免费", LEFT, -1, free_fs, 2, Color(DARK, .86))
		b.draw_string(_heading, Vector2(fx, fy), "免费", LEFT, -1, free_fs, ink)
	else:
		var num := str(cost)
		var nw := maxf(16., _heading.get_string_size(num, LEFT, -1, fs).x)
		var nx := b.size.x - 12. - nw
		b.draw_string_outline(_heading, Vector2(nx, baseline), num, LEFT, -1, fs, 2, Color(DARK, .86))
		b.draw_string(_heading, Vector2(nx, baseline), num, LEFT, -1, fs, ink)
		SC_ICONS.draw_t2(b, Rect2(nx - 23., 13., 20., 20.), &"energy", ink)

func _make_xp_plate() -> void:
	var plate := Control.new()
	plate.name = "XpPlate"
	plate.position = XP_PLATE_RECT.position
	plate.size = XP_PLATE_RECT.size
	plate.mouse_filter = Control.MOUSE_FILTER_STOP
	plate.mouse_default_cursor_shape = Control.CURSOR_HELP
	plate.tooltip_text = ""
	plate.set_meta(&"hover_label", "商店等级与经验")
	plate.set_meta(&"hover_place", "right")
	plate.draw.connect(_draw_xp_plate)
	add_child(plate)
	plate.hide()
	_xp_plate = plate


func _sync_xp_plate() -> void:
	if _xp_plate == null:
		return
	var show_it := not _state.is_empty() and not is_selector_open() and _upgrade_offer.has("level") and is_visible_in_tree()
	_xp_plate.visible = show_it
	if show_it:
		_xp_plate.queue_redraw()
	if _ring_layer != null:
		_ring_layer.visible = not _state.is_empty() and not is_selector_open() and is_visible_in_tree()
		_ring_layer.queue_redraw()
	var stats_visible := not _state.is_empty() and not is_selector_open() and is_visible_in_tree()
	if _resource_hit != null:
		_resource_hit.visible = stats_visible
		_resource_hit.queue_redraw()
	if _secret_hit != null:
		_secret_hit.visible = stats_visible
		_secret_hit.queue_redraw()
	queue_redraw()


func _make_stat_hits() -> void:
	_resource_hit = Control.new()
	_resource_hit.name = "ResourceTip"
	_resource_hit.position = RESOURCE_HIT_RECT.position
	_resource_hit.size = RESOURCE_HIT_RECT.size
	_resource_hit.mouse_filter = Control.MOUSE_FILTER_STOP
	_resource_hit.mouse_default_cursor_shape = Control.CURSOR_HELP
	_resource_hit.tooltip_text = ""
	_resource_hit.set_meta(&"hover_place", "right")
	_resource_hit.draw.connect(_draw_resource_item)
	add_child(_resource_hit)
	_resource_hit.hide()
	_secret_hit = Control.new()
	_secret_hit.name = "SecretTip"
	_secret_hit.position = SECRET_HIT_RECT.position
	_secret_hit.size = SECRET_HIT_RECT.size
	_secret_hit.mouse_filter = Control.MOUSE_FILTER_STOP
	_secret_hit.mouse_default_cursor_shape = Control.CURSOR_HELP
	_secret_hit.tooltip_text = ""
	_secret_hit.set_meta(&"hover_place", "right")
	_secret_hit.draw.connect(_draw_secret_item)
	add_child(_secret_hit)
	_secret_hit.hide()


# 在子控件画布上画垂直居中单行文字（_text 只画在 HUD 根节点上，不能用于子控件）。
func _draw_text_on(ctrl: Control, box: Rect2, value: String, px: int, color: Color,
		alignment: HorizontalAlignment = RIGHT) -> void:
	while px > 10 and _heading.get_string_size(value, LEFT, -1, px).x > box.size.x:
		px -= 1
	var y := box.get_center().y + (_heading.get_ascent(px) - _heading.get_descent(px)) * .5
	var at := Vector2(box.position.x, roundf(y))
	ctrl.draw_string_outline(_heading, at, value, alignment, box.size.x, px, 2, Color(DARK, .88))
	ctrl.draw_string(_heading, at, value, alignment, box.size.x, px, color)


# 圆形头像外圈：金属环 + 顶部起顺时针的商店经验弧（经验弧替代旧等级牌，不再遮挡脸部）。
func _draw_ring_layer() -> void:
	var c := PORTRAIT_CENTER
	var r := PORTRAIT_RADIUS
	_ring_layer.draw_arc(c, r + 1.5, 0., TAU, 96, Color("08121d", .96), 6., true)
	_ring_layer.draw_arc(c, r + 1.5, 0., TAU, 96, Color("3d647c", .95), 2.6, true)
	_ring_layer.draw_arc(c, r - 1.2, 0., TAU, 96, Color(ICE, .26), 1., true)
	if not _upgrade_offer.is_empty():
		var need := int(_upgrade_offer.get("need", 0))
		var xp := int(_upgrade_offer.get("xp", 0))
		var ratio := 1.0 if need <= 0 else clampf(float(xp) / float(maxi(1, need)), 0., 1.)
		if ratio > 0.:
			var arc_ink := TICK if need <= 0 or xp >= need else ICE
			_ring_layer.draw_arc(c, r + 1.5, -PI * .5, -PI * .5 + TAU * ratio, 96, arc_ink, 3.8, true)
	# 顶部 12 点钟方向小刻度，标明经验弧起点。
	_ring_layer.draw_line(c + Vector2(0., -r - 6.), c + Vector2(0., -r - 2.), Color(ICE, .8), 1.5, true)
	if _upgrade_ready and not _locked and not is_selector_open():
		var pulse := .42 + .38 * (.5 + .5 * sin(_upgrade_time * 3.2))
		_ring_layer.draw_arc(c, r + 6., 0., TAU, 96, Color(TICK, pulse), 1.8, true)


# 右侧第 1 行：核心资源图标 + 数值（文字说明收进悬浮标签与 tooltip）。
func _draw_resource_item() -> void:
	if _state.is_empty():
		return
	var id: String = str(_state.get("id", ""))
	var hive := id == KITS.MOTHERHIVE
	_resource_hit.draw_colored_polygon(SURFACE.chamfer_path(Rect2(0., 6., 28., 28.), 4.), Color("060d16", .78))
	var icon_rim := SURFACE.chamfer_path(Rect2(.5, 6.5, 27., 27.), 4.)
	icon_rim.append(icon_rim[0])
	_resource_hit.draw_polyline(icon_rim, Color(HUD_RIM, .7), 1.)
	var icon := Rect2(3., 9., 22., 22.)
	var value := ""
	var vcolor := INK
	if hive:
		var portrait := EveShipArt.portrait(&"drone_nest")
		if portrait != null:
			EveShipArt.draw_portrait(_resource_hit, icon, portrait, Color.WHITE, EveShipArt.used_rect(&"drone_nest"))
		else:
			SC_ICONS.draw_t2(_resource_hit, icon, &"hive", ICE)
		value = str(int(_state.get("hive_level", 0)))
	elif id == KITS.EMPRESS:
		SC_ICONS.draw_t3(_resource_hit, icon, &"arrow_up", ICE)
		value = "+%d" % int(_state.get("boost", 0))
		vcolor = ICE
	elif id == KITS.MERCHANT:
		SC_ICONS.draw_t2(_resource_hit, icon, &"coin", TICK)
		value = "%d/4" % int(_state.get("investment", 0))
		vcolor = TICK
	elif id == KITS.MIMIC:
		SC_ICONS.draw_t2(_resource_hit, icon, &"coin", TICK)
		value = str(int(_state.get("active_cost", 0)))
		vcolor = TICK
	else:
		SC_ICONS.draw_t2(_resource_hit, icon, &"protocol", ICE)
		var honours: Array = _state.get("honours", [])
		var thresholds: Array = _state.get("thresholds", [])
		value = "%d/%d" % [honours.size(), thresholds.size()]
		vcolor = ICE
	_draw_text_on(_resource_hit, Rect2(32., 0., 44., 40.), value, 20, vcolor, LEFT)


# 右侧第 2 行：秘技图标牌（可发牌时金色呼吸）+ 进度 + 微缩三段条。
func _draw_secret_item() -> void:
	if _state.is_empty():
		return
	var id: String = str(_state.get("id", ""))
	var hive := id == KITS.MOTHERHIVE
	var goal := int(_state.get("goal", 0))
	var progress := int(_state.get("progress", 0))
	var cards := int(_state.get("cards", 0))
	var ready := bool(_state.get("secret_ready", false))
	var chip := Rect2(0., 7., 36., 36.)
	_secret_hit.draw_colored_polygon(SURFACE.chamfer_path(chip, 5.), Color("081522", .90))
	var rim_col := Color(STEEL, .38)
	if ready or cards > 0:
		var pulse := .55 + .35 * (.5 + .5 * sin(Time.get_ticks_msec() * .004))
		rim_col = Color(TICK, pulse)
	var chip_rim := SURFACE.chamfer_path(chip.grow(-.5), 5.)
	chip_rim.append(chip_rim[0])
	_secret_hit.draw_polyline(chip_rim, rim_col, 1.2, false)
	var secret_icon := Rect2(6., 13., 24., 24.)
	match id:
		KITS.MOTHERHIVE: SC_ICONS.draw_t2(_secret_hit, secret_icon, &"protocol", INK if ready else STEEL)
		KITS.COMMAND: SC_ICONS.draw_t2(_secret_hit, secret_icon, &"victory", ICE)
		KITS.GATE: SC_ICONS.draw_t3(_secret_hit, secret_icon, &"shield", ICE)
		KITS.MERCHANT, KITS.MIMIC, KITS.WARP: SC_ICONS.draw_t3(_secret_hit, secret_icon, &"skill", ICE)
		_: SC_ICONS.draw_t3(_secret_hit, secret_icon, &"level", ICE)
	if cards > 0:
		_secret_hit.draw_rect(Rect2(21., 3., 20., 15.), Color("1c1505", .95), true)
		_secret_hit.draw_rect(Rect2(21., 3., 20., 15.), Color(TICK, .65), false, 1.)
		_draw_text_on(_secret_hit, Rect2(21., 3., 20., 15.), str(cards), 10, TICK, HORIZONTAL_ALIGNMENT_CENTER)
	if hive:
		_draw_text_on(_secret_hit, Rect2(40., 2., 40., 28.), "%d/3" % progress, 15, ICE, RIGHT)
	elif goal > 0:
		_draw_text_on(_secret_hit, Rect2(40., 2., 40., 28.), "%d/%d" % [progress, goal], 15, ICE, RIGHT)
	else:
		_draw_text_on(_secret_hit, Rect2(40., 2., 40., 28.), "完成", 12, STEEL, RIGHT)
	var thresholds: Array = _state.get("thresholds", [])
	var honours: Array = _state.get("honours", [])
	if not hive and thresholds.size() == 1:
		var ratio := 1.0 if goal <= 0 else clampf(float(progress) / float(maxi(1, goal)), 0., 1.)
		_secret_hit.draw_colored_polygon(SURFACE.chamfer_path(Rect2(40., 34., 40., 4.), 1.5), Color("233746", .85))
		if ratio > 0.:
			_secret_hit.draw_colored_polygon(SURFACE.chamfer_path(Rect2(40., 34., maxf(3., 40. * ratio), 4.), 1.5), ICE)
		return
	for i in 3:
		var reached: bool = (progress > i if hive else (goal == 0 or (i < thresholds.size() and thresholds[i] in honours)))
		var segment := Rect2(40. + i * 14., 34., 12., 4.)
		_secret_hit.draw_colored_polygon(SURFACE.chamfer_path(segment, 1.5), ICE if reached else Color("233746", .85))


func _update_hud_tooltips() -> void:
	if _resource_hit == null or _secret_hit == null:
		return
	if _state.is_empty():
		_resource_hit.tooltip_text = ""
		_secret_hit.tooltip_text = ""
		return
	var id: String = str(_state.get("id", ""))
	var resource_label := "已获秘技"
	var resource_text := ""
	var secret_text := ""
	var goal := int(_state.get("goal", 0))
	var progress := int(_state.get("progress", 0))
	if id == KITS.MOTHERHIVE:
		resource_label = "母巢等级"
		resource_text = "母巢等级 %d\n每回合自然 +2 级，上轮战斗胜利额外 +4 级；协议、超频等效果可继续加级。" % int(_state.get("hive_level", 0))
		var branches: Array = _state.get("branches", [])
		secret_text = "自动升级设施（秘技）\n每 3 回合获得 1 张【协议升级】牌；当前进度 %d/3 回合，满 3 回合发牌后重置。\n可在 %d 个协议中选择 1 个装载。" % [progress, branches.size()]
	elif id == KITS.EMPRESS:
		resource_label = "晋升加成"
		resource_text = "晋升加成 +%d\n当前【王之财富】为随机友舰提供的永久等级加成；本局每次封爵使下次提升多 1 级。" % int(_state.get("boost", 0))
	elif id == KITS.MERCHANT:
		resource_label = "投资进度"
		resource_text = "投资进度 %d / 4\n每次合流或主动使用【小额回报】计数 +1，满 4 次获得一张【小额投资】。" % int(_state.get("investment", 0))
	elif id == KITS.MIMIC:
		resource_label = "复制费用"
		resource_text = "复制费用 %d 能量\n主动施放【复制手操】获得【复制】牌；之后手动打出一张舰船牌，复制牌变为该舰船的【瞬消】复制形态，打出一张后其余复制牌回到未复制状态。每施放 4 次，费用 +1。" % int(_state.get("active_cost", 0))
	else:
		var honours: Array = _state.get("honours", [])
		var thresholds: Array = _state.get("thresholds", [])
		resource_text = "已获秘技 %d / %d\n完成对应的秘技任务目标后获得秘技牌。" % [honours.size(), thresholds.size()]
	if secret_text.is_empty():
		var secret_name := str(_state.get("secret_name", "秘技"))
		var secret_desc := str(_state.get("secret_desc", ""))
		var label := str(_state.get("progress_label", "进度"))
		if goal > 0:
			secret_text = "%s（秘技）\n%s\n当前进度：%s %d / %d，达到目标获得秘技牌。" % [secret_name, secret_desc, label, progress, goal]
		else:
			secret_text = "%s（秘技）\n%s\n当前进度：%s %d / %d（本局秘技目标已全部完成）。" % [secret_name, secret_desc, label, progress, goal]
	_resource_hit.tooltip_text = resource_text
	_resource_hit.accessibility_name = resource_text.replace("\n", "  ·  ")
	_resource_hit.set_meta(&"hover_label", resource_label)
	_secret_hit.tooltip_text = secret_text
	_secret_hit.accessibility_name = secret_text.replace("\n", "  ·  ")
	_secret_hit.set_meta(&"hover_label", str(_state.get("secret_name", "秘技")))


func _draw_xp_plate() -> void:
	var plate := _xp_plate
	if plate == null or _upgrade_offer.is_empty():
		return
	var level := clampi(int(_upgrade_offer.get("level", _state.get("level", 1))), 1, 6)
	var need := int(_upgrade_offer.get("need", 0))
	var xp := int(_upgrade_offer.get("xp", 0))
	var maxed := need <= 0
	var label := ("Lv.%d  满级" % level) if maxed else ("Lv.%d  %d/%d" % [level, xp, need])
	var hot := _upgrade_ready and not _locked and not is_selector_open()
	var ink := TICK if (maxed or hot) else ICE
	var face := Rect2(Vector2.ZERO, plate.size).grow(-.5)
	plate.draw_colored_polygon(SURFACE.chamfer_path(face, 6.), Color("050c14", .93))
	var rim := SURFACE.chamfer_path(face, 6.)
	rim.append(rim[0])
	plate.draw_polyline(rim, Color(ink, .72 if hot else .46), 1., false)
	var text_w := plate.size.x - (14. if hot else 0.)
	var fs := 13
	var baseline := roundf(plate.size.y * .5 + (_heading.get_ascent(fs) - _heading.get_descent(fs)) * .5)
	plate.draw_string_outline(_heading, Vector2(0., baseline), label, HORIZONTAL_ALIGNMENT_CENTER, text_w, fs, 2, Color(DARK, .88))
	plate.draw_string(_heading, Vector2(0., baseline), label, HORIZONTAL_ALIGNMENT_CENTER, text_w, fs, TICK if maxed else INK)
	if hot:
		var pulse := .58 + .42 * (.5 + .5 * sin(_upgrade_time * 3.2))
		SC_ICONS.draw_t2(plate, Rect2(plate.size.x - 19., (plate.size.y - 14.) * .5, 14., 14.), &"arrow_up", Color(TICK, pulse))


# The selector cards share the scan clock and pointer glint.
static func mount_plate(button: BaseButton, compact := true) -> ShaderMaterial:
	var plate := ColorRect.new()
	plate.name = "Plate"
	plate.size = button.size
	plate.mouse_filter = MOUSE_FILTER_IGNORE
	plate.show_behind_parent = true
	var finish := ShaderMaterial.new()
	finish.shader = OPTICS
	finish.set_shader_parameter("plate_size", plate.size)
	finish.set_shader_parameter("compact_strip", compact)
	finish.set_shader_parameter("glass_alpha", .12 if compact else .18)
	finish.set_shader_parameter("pointer_uv", Vector2(.5, .5))
	if not compact:
		finish.set_shader_parameter("reticle_center", _art_center(plate.size))
	plate.material = finish
	button.add_child(plate)
	button.gui_input.connect(_pointer.bind(button, finish))
	return finish


static func _art_center(face: Vector2) -> Vector2:
	return Vector2(face.x * .5 + 5., 121.)


static func _pointer(event: InputEvent, button: BaseButton, finish: ShaderMaterial) -> void:
	if event is InputEventMouseMotion and not button.disabled:
		var uv: Vector2 = event.position / button.size
		finish.set_shader_parameter("pointer_uv", uv.clampf(0., 1.))


static func _enable(button: BaseButton, enabled: bool) -> void:
	button.disabled = not enabled
	button.focus_mode = FOCUS_ALL if enabled else FOCUS_NONE
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND if enabled else CURSOR_ARROW


func sync_state(snapshot: Dictionary) -> void:
	if _state == snapshot:
		return
	var changed: bool = _state.get("id") != snapshot.get("id")
	var became_awake: bool = not bool(_state.get("awakened", false)) and bool(snapshot.get("awakened", false))
	if changed or not snapshot.get("secret_ready", false):
		set_selector_open(false)
	_state = snapshot.duplicate(true)
	accessibility_name = str(_state.get("name", ""))
	_branches = _state.get("branches", [])
	if is_instance_valid(_visor) and _state.has("id"):
		var roster := KITS.playable_commanders()
		var idx := roster.find_custom(func(c): return c.id == _state.id)
		if idx >= 0:
			_visor.set_commander(idx, ICE)
		if became_awake:
			_visor.react("awaken")
	mouse_filter = MOUSE_FILTER_IGNORE if _state.is_empty() else MOUSE_FILTER_STOP
	_refresh()
	if changed:
		_boot()


func react(kind: String) -> void:
	if is_instance_valid(_visor) and _visor.has_method("react"):
		_visor.react(kind)


func level_up_fx(tier: int, awakening: bool, cap_delta: int) -> void:
	if not is_inside_tree():
		return
	_promotion = LEVEL_FX.CommanderPulse.new(tier, awakening)
	_cap_delta = cap_delta
	if not awakening:
		# sync_state drives the visor's awakening when the kit snapshot arrives.
		react("order")
	queue_redraw()


func set_combat_locked(locked: bool) -> void:
	_locked = locked
	if locked:
		set_selector_open(false)
	_refresh()


func is_selector_open() -> bool:
	return _popup.visible


func open_protocol(card: Dictionary) -> void:
	if _locked or _branches.is_empty() or not _state.get("secret_ready", false):
		return
	_protocol_card = card
	set_selector_open(true)


func set_selector_open(open: bool) -> void:
	if open == _popup.visible or (open and _protocol_card.is_empty()):
		return
	_popup.visible = open
	_visor.visible = not open
	z_index = 16 if open else 0
	if open:
		if is_inside_tree():
			move_to_front()
			_fit_scrim()
			_close.grab_focus()
		selector_opened.emit()
		_boot()
	else:
		_protocol_card = {}
	_sync_upgrade_button()
	_sync_xp_plate()
	selector_changed.emit(open)
	queue_redraw()


func _fit_scrim() -> void:
	# The selector is offset from the commander dock on the scaled battle surface.
	var bounds := _popup.get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()
	_scrim.position = bounds.position
	_scrim.size = bounds.size


func get_occluder_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	if not is_visible_in_tree() or _state.is_empty():
		return rects
	var xf := get_global_transform_with_canvas()
	rects.append(xf * Rect2(Vector2.ZERO, size))
	if _upgrade_button != null and _upgrade_button.visible:
		rects.append(xf * _upgrade_button.get_rect())
	if is_selector_open():
		rects.append(xf * _popup.get_rect())
	return rects


func _refresh() -> void:
	var popup_rect := PROTOCOLS
	var inv := Vector2.ONE / scale
	_popup.scale = inv
	_popup.position = (popup_rect.position - position) * inv
	_popup.size = popup_rect.size
	_veil.size = popup_rect.size + Vector2.ONE * FEATHER * 2.
	_close.position.x = popup_rect.size.x - _close.size.x
	_enable(_close, true)
	var available := not _locked and bool(_state.get("secret_ready", int(_state.get("cards", 0)) > 0))
	for i in _buttons.size():
		var button := _buttons[i]
		button.visible = i < _branches.size()
		var branch: Dictionary = _branches[i] if button.visible else {}
		button.accessibility_name = str(branch.get("name", ""))
		_enable(button, available and button.visible and not bool(branch.get("owned", false)))
	_update_hud_tooltips()
	_sync_upgrade_button()
	_sync_xp_plate()
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not is_selector_open() or not is_visible_in_tree():
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var point: Vector2 = _popup.get_global_transform_with_canvas().affine_inverse() * event.position
		if not Rect2(Vector2.ZERO, _popup.size).has_point(point):
			get_viewport().set_input_as_handled()
			set_selector_open(false)
		return
	if event is InputEventKey and event.keycode == KEY_S:
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") or (
			event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT):
		get_viewport().set_input_as_handled()
		set_selector_open(false)


func _choose(index: int) -> void:
	if not is_selector_open() or _buttons[index].disabled:
		return
	var card := _protocol_card
	set_selector_open(false)
	protocol_requested.emit(card, str(_branches[index].id))


func _boot() -> void:
	_clock = 0.0
	_step = 0
	queue_redraw()


func _process(delta: float) -> void:
	if is_selector_open():
		_fit_scrim()
	if _promotion and not _promotion.advance(delta):
		_promotion = null
	if _step < BOOT.size() - 1:
		_clock += delta
		var step := mini(BOOT.size() - 1, floori(_clock * 30.0 + .0001))
		if _step != step:
			_step = step
	if _upgrade_ready:
		_upgrade_time += delta
	if _upgrade_pop > 0.:
		_upgrade_pop = maxf(0., _upgrade_pop - delta / .55)
	if _upgrade_button != null and _upgrade_button.visible:
		_upgrade_button.queue_redraw()
	if not _state.is_empty():
		if _ring_layer != null and _ring_layer.visible:
			_ring_layer.queue_redraw()
		if _resource_hit != null and _resource_hit.visible:
			_resource_hit.queue_redraw()
		if _secret_hit != null and _secret_hit.visible:
			_secret_hit.queue_redraw()
		queue_redraw()


static func _hot(button: BaseButton) -> bool:
	return not button.disabled and (button.is_hovered() or button.has_focus())


func _plate(button: BaseButton, accent: Color, hot: bool, phase: float) -> void:
	var finish := _plates[button]
	finish.set_shader_parameter("accent", accent)
	finish.set_shader_parameter("boot_phase", phase)
	finish.set_shader_parameter("hover", float(hot))


func _hairline(x: float, y: float, width: float, ink: Color) -> void:
	var end := Color(ink, 0.)
	draw_polygon(PackedVector2Array([Vector2(x, y), Vector2(x + width, y),
			Vector2(x + width, y + 1.), Vector2(x, y + 1.)]), PackedColorArray([ink, end, end, ink]))


func _text(box: Rect2, value: String, px: int, color: Color,
		alignment: HorizontalAlignment = LEFT) -> void:
	while px > 10 and _heading.get_string_size(value, LEFT, -1, px).x > box.size.x:
		px -= 1
	var y := box.get_center().y + (_heading.get_ascent(px) - _heading.get_descent(px)) * .5
	var at := Vector2(box.position.x, roundf(y))
	draw_string_outline(_heading, at + Vector2.DOWN, value, alignment, box.size.x, px, 1, Color(DARK, .75 * color.a))
	draw_string(_heading, at, value, alignment, box.size.x, px, color)


func _description(box: Rect2, value: String) -> void:
	var px := 16
	# Keep short effects on one line when a single size step is sufficient.
	if not value.contains("\n") and _body.get_string_size(value, LEFT, -1, px).x > box.size.x \
			and _body.get_string_size(value, LEFT, -1, px - 1).x <= box.size.x:
		px -= 1
	var paragraph := TextParagraph.new()
	paragraph.width = box.size.x
	paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	while true:
		paragraph.clear()
		paragraph.add_string(value, _body, px, "zh")
		if (paragraph.get_line_count() <= 2 and paragraph.get_size().y <= box.size.y) or px <= 11:
			break
		px -= 1
	# Balance the rows without introducing a stranded numeral or punctuation.
	var count := paragraph.get_line_count()
	if count > 1 and not value.contains("\n"):
		var natural := _body.get_string_size(value, LEFT, -1, px).x
		paragraph.width = minf(box.size.x, ceilf(natural / count))
		while paragraph.width < box.size.x and paragraph.get_line_count() > count:
			paragraph.width = minf(box.size.x, paragraph.width + 4.)
	paragraph.draw_outline(get_canvas_item(), box.position + Vector2.DOWN, 1, Color(DARK, .7))
	paragraph.draw(get_canvas_item(), box.position, Color(INK, .93))


func _draw() -> void:
	if _state.is_empty():
		return
	if is_selector_open():
		draw_set_transform(_popup.position)
		_draw_popup()
		draw_set_transform(Vector2.ZERO)
		return
	# 无硬边大面板：只在整组读数背后垫一层柔和暗色径向渐隐，保证星云背景下可读。
	if _backdrop != null:
		draw_texture_rect(_backdrop, Rect2(-24., -16., 248., 160.), false)
	if SURFACE.mobile_ui_k() > 1.001:
		_draw_life_bar()
	if _promotion:
		_draw_promotion(_promotion)


# 手机横屏：指挥官头像左侧竖条显示我方指挥官血量，条下方标数字。
func _draw_life_bar() -> void:
	var hp := MAX_LIFE
	if life_provider.is_valid():
		hp = clampf(float(life_provider.call()), 0., MAX_LIFE)
	var ratio := hp / MAX_LIFE
	var bar := Rect2(-31., 4., 18., 96.)
	var track := SURFACE.chamfer_path(bar, 4.)
	draw_colored_polygon(track, Color("050c15", .90))
	var rim := SURFACE.chamfer_path(bar.grow(-.5), 4.)
	rim.append(rim[0])
	draw_polyline(rim, Color(EDGE, .48), 1.1, true)
	# 低饱和暗色，作为常驻读数不抢头像与卡面的视觉焦点。
	var ink := Color("6f9a92")
	if ratio <= .25:
		var beat := .5 + .5 * sin(Time.get_ticks_msec() * .008)
		ink = Color("b55c65").lerp(Color("c98188"), .30 * beat)
	elif ratio <= .5:
		ink = Color("b09a70")
	var inner := Rect2(bar.position.x + 3., bar.position.y + 3., bar.size.x - 6., bar.size.y - 6.)
	var fh := maxf(0., inner.size.y * ratio)
	if fh > .5:
		var fill := Rect2(inner.position.x, inner.position.y + inner.size.y - fh, inner.size.x, fh)
		draw_colored_polygon(SURFACE.chamfer_path(fill, 2.), Color(ink, .82))
		draw_rect(Rect2(fill.position.x, fill.position.y, fill.size.x, 1.5), Color(ink.lerp(Color.WHITE, .18), .26))
	draw_rect(Rect2(inner.position.x, inner.position.y + inner.size.y / 3. * 2. - .5, inner.size.x, 1.), Color(DARK, .45))
	draw_rect(Rect2(inner.position.x, inner.position.y + inner.size.y / 3. - .5, inner.size.x, 1.), Color(DARK, .45))
	var num := str(int(roundf(hp)))
	_text(Rect2(bar.position.x - 12., bar.end.y + 2., bar.size.x + 24., 22.), num, 21,
			Color(ink.lerp(STEEL, .25), .86), HORIZONTAL_ALIGNMENT_CENTER)


func _draw_panel(box: Rect2, cut: float, fill: Color, border: Color) -> void:
	draw_colored_polygon(SURFACE.chamfer_path(box, cut), fill)
	var rim := SURFACE.chamfer_path(box.grow(-.5), cut)
	rim.append(rim[0])
	draw_polyline(rim, border, 1., false)


func _draw_promotion(pulse: LEVEL_FX.CommanderPulse) -> void:
	var alpha := pulse.envelope()
	if alpha <= .001:
		return
	var ink := pulse.ink
	var rim := Color(ink.lerp(INK, pulse.flare()), alpha)
	var frame := Rect2(Vector2.ZERO, size).grow(3.)
	SURFACE.cad_chamfer_rect(self, frame, 8., pulse.age / .54, rim, 1.35)
	SURFACE.holo_brackets(self, frame.grow(3.), Color(ink, alpha), 14., false)

	# Float beside the level row, below the three choices and clear of the armory.
	var lift := 14. * (1. - smoothstep(0., .25, pulse.age)) - 8. * smoothstep(.71, LEVEL_FX.CommanderPulse.LIFETIME, pulse.age)
	var strip := Rect2(size.x + 16., 18. + roundf(lift), 240. if _cap_delta > 0 else 168., 54.)
	var at := strip.position
	var halo := SURFACE.chamfer_path(strip.grow(.5), 6.)
	halo.append(halo[0])
	draw_polyline(halo, Color(ink, .12 * alpha), 3., true)
	_draw_panel(strip, 6., Color(DARK, .94 * alpha), rim)
	RANK_CREST.draw_centered(self, at + Vector2(36, 27), 30., maxi(1, pulse.tier - 1),
			6, true, false, .55 * alpha)
	var tip := at + Vector2(92, 27)
	draw_line(tip - Vector2(28, 0), tip, Color(ink, alpha), 1.5, true)
	draw_polyline(PackedVector2Array([tip - Vector2(7, 6), tip, tip - Vector2(7, -6)]),
			Color(ink, alpha), 1.5, true)
	var pop := 1. + .16 * pulse.flare()
	RANK_CREST.draw_centered(self, at + Vector2(128, 27), 46. * pop, clampi(pulse.tier, 1, 6),
			6, true, false, alpha)
	if _cap_delta > 0:
		draw_rect(Rect2(at + Vector2(164, 10), Vector2(1, 34)), Color(ink, .32 * alpha))
		SC_ICONS.draw_t2(self, Rect2(at + Vector2(174, 16), Vector2(22, 22)), &"fleet", rim)
		_text(Rect2(at + Vector2(200, 0), Vector2(34, 54)), "+%d" % _cap_delta, 16, rim)

	# Only the outermost few pixels of the actual viewport receive the sweep.
	var xf := get_global_transform_with_canvas()
	if is_zero_approx(xf.determinant()):
		return
	var view := xf.affine_inverse() * get_viewport_rect()
	var y := lerpf(view.end.y, view.position.y, smoothstep(0., LEVEL_FX.CommanderPulse.LIFETIME, pulse.age))
	for side: float in [-1., 1.]:
		var x := view.get_center().x + side * (view.size.x * .5 - 5.)
		var head := Vector2(x, y)
		draw_line(head, head + Vector2.DOWN * 106., Color(ink, .36 * alpha), 1.5)
		SURFACE.vernier_scale(self, head, Vector2.DOWN, 84., 12., 4, ink, .32 * alpha, 4., side)


func _draw_popup() -> void:
	var width := _popup.size.x
	SC_ICONS.draw_t2(self, Rect2(0, 3, 28, 28), &"protocol", ICE)
	_text(Rect2(36, 0, 80, 34), "×%02d" % int(_state.cards), 16, ICE)
	SC_ICONS.draw_t2(self, Rect2(122, 3, 28, 28), &"hive", STEEL)
	_text(Rect2(158, 0, 74, 34), str(int(_state.hive_level)), 16, INK)
	SC_ICONS.draw_t2(self, Rect2(240, 3, 28, 28), &"victory", TICK)
	_text(Rect2(276, 0, 74, 34), "%02d" % int(_state.wins), 16, INK)
	if _state.awakened:
		SC_ICONS.draw_t2(self, Rect2(358, 3, 28, 28), &"awakened", TICK)
	_hairline(0, 36, width, Color(ICE, .55))
	SC_ICONS.draw_t3(self, Rect2(_close.get_rect().get_center() - Vector2(11, 11), Vector2(22, 22)),
			&"arrow_down", INK if _hot(_close) else ICE)
	for i in _buttons.size():
		if not _buttons[i].visible:
			continue
		var branch: Dictionary = _branches[i]
		_card(_buttons[i], i, str(branch.name), str(branch.desc), bool(branch.owned))


func _card(button: BaseButton, index: int, title: String, desc: String, owned: bool) -> void:
	var rect := button.get_rect()
	var hot := _hot(button)
	var accent := ICE
	if button.disabled:
		accent = STEEL
	var phase: float = BOOT[_step]
	_plate(button, accent, hot, phase)
	if phase < .30:
		return
	var x := rect.position.x + 24.
	var y := rect.position.y
	var width := rect.size.x - 42.
	SC_ICONS.draw_t2(self, Rect2(x + width - 56, y + 17, 24, 24), &"protocol", accent)
	_text(Rect2(x + width - 30, y + 15, 24, 28), "%02d" % (index + 1), 12, accent, RIGHT)
	_draw_hardware(rect, index, hot, owned, phase)
	if phase < .74:
		return
	_text(Rect2(x, y + 204., width, 34.), title, 22, STEEL if owned else INK)
	if phase < .88:
		return
	_description(Rect2(x, y + 244., width, 54.), desc)
	if phase < 1.:
		return
	var foot := Rect2(x, rect.end.y - 52., width, 36.)
	_hairline(x, foot.position.y - 4., width, Color(accent, .92 if hot else .48))
	if owned:
		SC_ICONS.draw_t3(self, Rect2(x, foot.position.y + 8, 20, 20), &"check", accent)
	elif button.disabled:
		SC_ICONS.draw_t2(self, Rect2(x, foot.position.y + 5, 26, 26),
				&"hand" if int(_state.cards) == 0 else &"deploy", accent)
		SC_ICONS.draw_t2(self, Rect2(x + 34, foot.position.y + 6, 24, 24), &"lock", accent)
	else:
		SC_ICONS.draw_t3(self, Rect2(x, foot.position.y + 7, 22, 22), &"plus", INK if hot else accent)


func _draw_hardware(rect: Rect2, index: int, hot: bool, owned: bool, phase: float) -> void:
	var key: String = ART.get(_branches[index].id, "mod_drone_array")
	var texture: Texture2D = HARDWARE.TEXTURES[key]
	texture = HARDWARE.display_texture(texture)
	var span := Vector2.ONE * (116. if hot else 108.)
	var face := Rect2(rect.position + _art_center(rect.size) - span * .5, span)
	# Keep the image clipped to the same scan row as the glass.
	var shown := clampf((floorf(rect.size.y * phase) + rect.position.y - face.position.y) / span.y, 0., 1.)
	face.size.y *= shown
	var crop := Rect2(Vector2.ZERO, texture.get_size() * Vector2(1., shown))
	draw_texture_rect_region(texture, face, crop, Color(1., 1., 1., .50 if owned else 1.))
