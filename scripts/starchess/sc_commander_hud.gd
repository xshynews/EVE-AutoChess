extends Control

## The portrait reports kit state. Only a played protocol opens the chooser.
signal protocol_requested(card: Dictionary, branch_id: String)
signal selector_opened()

const HUD := Rect2(28, 910, 276, 134)
const STANDALONE := HUD
const PROTOCOLS := Rect2(356, 134, 1208, 408)
const VISOR_BOX := Rect2(4, 13, 92, 108)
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
const REGULAR := preload("res://assets/fonts/NotoSansSC-Regular.ttf")
const BOLD := preload("res://assets/fonts/NotoSansSC-Bold.ttf")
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


func _init() -> void:
	position = STANDALONE.position
	size = STANDALONE.size
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var fallback := SystemFont.new()
	fallback.font_names = ["Noto Sans CJK SC", "Microsoft YaHei UI", "PingFang SC", "sans-serif"]
	fallback.font_weight = 700
	_heading.base_font = BOLD
	_heading.fallbacks = [fallback]
	_heading.spacing_glyph = 1
	_heading.opentype_features = {"tnum": 1, "kern": 0}
	_body.base_font = REGULAR
	_body.opentype_features = {"tnum": 1}
	_body.spacing_bottom = 3
	_visor = VISOR_3D.new()
	_visor.name = "CommanderVisor3D"
	_visor.position = VISOR_BOX.position
	_visor.size = VISOR_BOX.size
	add_child(_visor)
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
	for i in 5:
		_buttons.append(_button(_popup, "Branch%d" % i,
				Rect2(i * 244, 46, 232, 362), _choose.bind(i)))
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
	if is_selector_open():
		rects.append(xf * _popup.get_rect())
	return rects


func _refresh() -> void:
	var popup_rect := PROTOCOLS
	_popup.position = popup_rect.position - position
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
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not is_selector_open() or not is_visible_in_tree():
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var point: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
		if not _popup.get_rect().has_point(point):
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
	if not _state.is_empty():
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
	_draw_frame()
	_draw_level_badge()
	_draw_progress()
	if _promotion:
		_draw_promotion(_promotion)


func _draw_panel(box: Rect2, cut: float, fill: Color, border: Color) -> void:
	draw_colored_polygon(SURFACE.chamfer_path(box, cut), fill)
	var rim := SURFACE.chamfer_path(box.grow(-.5), cut)
	rim.append(rim[0])
	draw_polyline(rim, border, 1., false)


func _draw_frame() -> void:
	_draw_panel(Rect2(Vector2.ZERO, size), 8., Color("060d16", .88), HUD_RIM)
	draw_rect(Rect2(9, 1, size.x - 18., 2), Color(ICE, .46))
	draw_rect(Rect2(100, 12, 1, size.y - 24.), HUD_RIM)
	draw_rect(Rect2(108, 60, 156, 1), Color(HUD_RIM, .25))


func _draw_level_badge() -> void:
	var level := int(_state.level)
	var awake := bool(_state.awakened)
	var color := TICK if awake else INK
	var center := Vector2(130, 33)
	var crest_size := 42.
	if _promotion:
		var strength := _promotion.envelope()
		var flash := _promotion.flare() * strength
		crest_size *= 1. + .12 * flash
		color = color.lerp(_promotion.ink, strength).lerp(INK, flash)
		draw_circle(center, crest_size * .5, Color(_promotion.ink, .18 * flash), true, -1., true)
	RANK_CREST.draw_centered(self, center, crest_size, clampi(level, 1, 6), 6, true, false, 1.)
	var numeral := Rect2(156, 10, 24, 46)
	if awake:
		draw_circle(numeral.get_center(), 16., Color(TICK, .06), true, -1., true)
		draw_circle(numeral.get_center(), 11., Color(TICK, .09), true, -1., true)
	_text(numeral, str(level), 24, color, HORIZONTAL_ALIGNMENT_CENTER)
	# Preserve the two unique awakened-only readouts inside the header row.
	if awake and _state.id == KITS.EMPRESS:
		SC_ICONS.draw_t2(self, Rect2(190, 24, 18, 18), &"coin", TICK)
		_text(Rect2(210, 10, 54, 46), "%d/65" % int(_state.wealth), 12, TICK, RIGHT)
	elif awake and _state.id == KITS.MIMIC:
		var copied := bool(_state.remote_used)
		SC_ICONS.draw_t3(self, Rect2(246, 27, 14, 14), &"used" if copied else &"ready_pip",
				STEEL if copied else TICK)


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


func _draw_progress() -> void:
	var hive := not _branches.is_empty()
	var honours: Array = _state.honours
	var thresholds: Array = _state.thresholds
	var primary := Rect2(108, 67, 22, 22)
	var value: String
	if hive:
		var portrait := EveShipArt.portrait(&"drone_nest")
		if portrait != null:
			EveShipArt.draw_portrait(self, primary, portrait, Color.WHITE, EveShipArt.used_rect(&"drone_nest"))
		else:
			SC_ICONS.draw_t2(self, primary, &"hive", ICE)
		value = str(int(_state.hive_level))
	elif int(_state.boost) > 0:
		SC_ICONS.draw_t3(self, primary, &"arrow_up", ICE)
		value = "+%d" % int(_state.boost)
	elif _state.id == KITS.MERCHANT:
		SC_ICONS.draw_t2(self, primary, &"coin", TICK)
		value = "%d / 4" % int(_state.investment)
	elif _state.id == KITS.MIMIC:
		SC_ICONS.draw_t2(self, primary, &"coin", TICK)
		value = str(int(_state.active_cost))
	else:
		SC_ICONS.draw_t2(self, primary, &"protocol", ICE)
		value = "%d / %d" % [honours.size(), thresholds.size()]
	_text(Rect2(134, 66, 130, 24), value, 16, INK if hive else ICE, RIGHT)

	var goal := int(_state.goal)
	var progress := int(_state.progress)
	var secret := Rect2(110, 102, 16, 16)
	match _state.id:
		KITS.MOTHERHIVE: SC_ICONS.draw_t2(self, secret, &"protocol", STEEL)
		KITS.COMMAND: SC_ICONS.draw_t2(self, secret, &"victory", STEEL)
		KITS.GATE: SC_ICONS.draw_t3(self, secret, &"shield", STEEL)
		KITS.MERCHANT, KITS.MIMIC, KITS.WARP: SC_ICONS.draw_t3(self, secret, &"skill", STEEL)
		_: SC_ICONS.draw_t3(self, secret, &"level", STEEL)
	var bar := Rect2(130, 107, 92, 5)
	if goal > 0:
		var readout := "%d / %d" % [progress, goal]
		# Leave space for three-digit objectives without shrinking the numerals.
		var width := ceilf(_heading.get_string_size(readout, LEFT, -1, 13).x)
		bar.size.x = minf(bar.size.x, 264. - width - 5. - bar.position.x)
		_text(Rect2(134, 95, 130, 29), readout, 13, STEEL, RIGHT)
	else:
		SC_ICONS.draw_t3(self, Rect2(248, 102, 16, 16), &"check", ICE)
	if thresholds.size() == 1:
		var ratio := clampf(float(progress) / float(thresholds[0]), 0., 1.)
		draw_colored_polygon(SURFACE.chamfer_path(bar, 2.), EDGE)
		bar.size.x = roundf(bar.size.x * ratio)
		if bar.size.x > 0.:
			draw_colored_polygon(SURFACE.chamfer_path(bar, 2.), ICE)
		return
	var segment_width := floorf((bar.size.x - 8.) / 3.)
	for i in 3:
		var reached: bool = goal == 0 or (progress > i if hive else thresholds[i] in honours)
		var segment := Rect2(bar.position + Vector2(i * (segment_width + 4.), 0), Vector2(segment_width, 5))
		draw_colored_polygon(SURFACE.chamfer_path(segment, 2.), ICE if reached else EDGE)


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
