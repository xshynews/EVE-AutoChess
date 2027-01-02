extends "res://scripts/starchess/sc_surface.gd"

signal card_pressed(index: int)
signal hand_dragged(index: int, point: Vector2, released: bool, origin: Vector2)

const SKILLS := preload("res://scripts/data/eve_skill_preview_catalog.gd")
const CARD_EFFECTS := preload("res://scripts/data/eve_card_effects.gd")
const ADAPTER := preload("res://scripts/starchess/sc_ship_adapter.gd")
const SYSTEMS := preload("res://scripts/starchess/sc_match_systems.gd")
const HARDWARE := preload("res://scripts/starchess/sc_hardware_icons.gd")
const SC_ICONS := preload("res://scripts/starchess/sc_icons.gd")
const RANK_CREST := preload("res://scripts/starchess/sc_rank_crest.gd")
const TIMINGS := {
	"入场": "舰船加入编队时触发", "预备": "备战阶段开始时触发", "合流": "合流或打出对应舰船时触发",
	"接敌": "战斗开始接敌时触发", "殉爆": "舰船被击毁时触发", "突击": "开战突进接敌时触发",
	"共振": "满足共振条件时触发", "谐波": "满足共鸣条件时触发", "特性": "舰船固有精锐特性",
	"复生": "舰船重新投入战斗时", "战胜": "战斗胜利结算时", "战败": "战斗失败结算时",
	"释放": "电容充满且有可选目标时", "击毁": "击毁敌舰时",
	"撤退": "舰船撤回编队时",
}
# Stable keyword identifiers used by the interface verifier. Card faces print the tag itself.
const SYMBOLS := {
	"入场":"deploy", "预备":"prep", "合流":"upgrade", "接敌":"start",
	"殉爆":"death", "突击":"kill", "共振":"link", "谐波":"link", "特性":"cast",
	"复生":"revive", "战胜":"victory", "战败":"defeat", "撤退":"salvage",
	"释放":"cast", "击毁":"kill",
}

const SURFACE := preload("res://scripts/starchess/sc_card_surface.gdshader")
const INK_CLIP := preload("res://scripts/starchess/sc_card_ink_clip.gdshader")
const METALS := {
	"amarr": [Color("5a4932"), Color("d2b578")],
	"caldari": [Color("27465c"), Color("6bb7d6")],
	"gallente": [Color("234a43"), Color("62b09e")],
	"minmatar": [Color("5c372a"), Color("c97e5a")],
	"tactic": [Color("1c4760"), Color("74cbed")],
	"equip": [Color("493d2d"), Color("d5b784")],
}
const EMPIRE_CODE := {
	"caldari": "CAL", "amarr": "AMR", "gallente": "GAL", "minmatar": "MIN",
	"tactic": "TAC", "equip": "EQP",
}
const MARKS := {
	"caldari": "M2 3H29V30L22 23V10H9Z M5 10L22 27H5Z",
	"amarr": "M2 27L16 2L30 27L19 21L25 22L16 10L7 22L13 21Z M16 13L19 20L16 30L13 20Z",
	"gallente": "M29 12A13.5 13.5 0 1 0 29 20H24A9 9 0 1 1 24 12Z M10 13H29L27 18H19V22H14V18H10Z",
	"minmatar": "M2 3L14 16L2 29Z M30 3L30 29L18 16Z M26 16A10 10 0 1 1 6 16A10 10 0 1 1 26 16Z M23 16A7 7 0 1 0 9 16A7 7 0 1 0 23 16Z",
	"tactic": "M16 2L29 16L16 30L3 16Z M16 8L23 16L16 24L9 16Z",
	"equip": "M8 3H24L30 16L24 29H8L2 16Z M11 9H21L24 16L21 23H11L8 16Z",
}
static var _marks := {}
static var _hull_font: FontVariation
const LEVEL := preload("res://scripts/ui/eve_level_badge.gd")
const GOLD := Color("ffda91")
const CHAMPAGNE := Color("f2dfb8")
const KEYWORD_INK := Color("c3eaff")
const NUMBER_INK := Color("9fe4ff")
const EFFECT_INK := Color("ffe3a2")
const STENCIL_INK := Color("dce8f2")
const PIP_INK := {0: STEEL, 1: LEVEL.ICE, 2: LEVEL.ICE, 3: Color("c4b99e"), 5: HOLO_ICE}
const ROLE_INK := {
	"weapon": Color("86bace"), "defense": Color("bbc7cf"),
	"electronics": Color("bda57c"), "": Color("394957"),
}
const MILESTONE_ICE := Color("88bed2")
const MILESTONE_PLATINUM := Color("d6cfbc")
const MILESTONE_LOCKED := Color("3c4d5b")
const THRESHOLDS: Array[int] = [10, 40, 100]
const SILVER_TICK := Color("c8dce9")
const MIST_META := Color("95aab9")
const FACE := Vector2(225, 300)
# Both lines of keyword prose must fit even before the shop card gets focus.
const SHOP_FACE := FACE
const DEAL_TRAVEL := 138.
const LIFT := 10.
const PRESS_LIFT := 88.
const MOTHERHIVE_PNG := "res://assets/ships/drone_nest.png"
static var _nest_texture: Texture2D
static var _nest_crop := Rect2()
const ROMAN := ["I", "II", "III", "IV", "V"]
const ART_Y := 121.
const ART_FRAME := Rect2(31., ART_Y - 66., 178., 132.)
const STRIP_ART := Rect2(31., ART_Y - 66., 98., 132.)
const TITLE_RIGHT := 205.
const LEVEL_WIDTH := 86.
const HAND_NAMEPLATE_Y := 193.
const TITLE_H := 24.
const NAMEPLATE_Y := 213.
const PURPOSE_Y := 244.5
const CAPTION_MARGIN := 10.
const PURPOSE_H := 17.
const PURPOSE_PX := 14
const CAPTION_HEIGHT := 17.
# Keep the public layout keys for callers that enumerate the face regions.
const MILESTONES: Array[Rect2] = []
const NOTCHES: Array[Rect2] = []
# Centre on the nameplate rule so each diamond covers one, three, then one pixel.
const SOCKETS: Array[Rect2] = [Rect2(188, 212, 3, 3), Rect2(194, 212, 3, 3), Rect2(200, 212, 3, 3)]

const META := preload("res://scripts/starchess/sc_card_meta_view.gd")
const EMPHASIS := preload("res://scripts/starchess/sc_text_emphasis.gd")
const COPY_X := 22.
const COPY_W := TITLE_RIGHT - COPY_X
const STRIP_W := 105.
const CAPTION_PX := 13
static var _numeric := RegEx.create_from_string("[+−-]?[0-9]+(?:[.×][0-9]+)*%?")
static var _caption_token := RegEx.create_from_string(
		r"[+−×-]?\d+(?:[.×+/~-]\d+)*%?(?:星币|[级点次艘阶层格秒张个件枚架舰])?|【[^】]+】|[A-Za-z]+|\X")

var _surface: Node2D
var _finish := ShaderMaterial.new()
var _ink: Node2D
var _ink_mat := ShaderMaterial.new()
var _ink_pose := Transform2D.IDENTITY
var _occ_poses := [Transform2D.IDENTITY, Transform2D.IDENTITY]
var _occ_weights := [0., 0.]
var exposed_right := TITLE_RIGHT
var _header_right := TITLE_RIGHT
var _covered_left := 0.
var _hand_layout := {}

var ship: Dictionary
var index: int
var cost: int
var auction := false
var elite := false
var _upgraded := false
var _tag: String
var _lines: Array[String]
var _caption_runs: Array = []
var _caption_fs := [0, 0]
var _caption_scale := -1.
var _layouts: Array[Dictionary] = [{}, {}]
var _title_sizes: Array[int] = [0, 0]
var _sockets: Array[Dictionary] = []
var _metadata_only := false
var _pending_details := ""
var _designation := ""
var _seal := ""
var _effective_level := 1
var _temporary := 0
var in_hand := false
var selected_in_hand := false:
	set(value):
		if selected_in_hand != value:
			selected_in_hand = value
			queue_redraw()
var reserve_tuck := 0.
var _tuck := 0.
var _shop_idle := 0.
var slate_back := 0.:
	set(value):
		if slate_back != value:
			slate_back = value
			_finish.set_shader_parameter("slate_back", value)
var dock_lift := 0.:
	set(value):
		if dock_lift != value:
			dock_lift = value
			queue_redraw()
var overlapped := false
var fan := 0.
var _fan_target := 0.
var _fan_velocity := 0.
var _snapshot := false
var _snapshot_pose := Transform2D.IDENTITY
var affordable := true
var sold_out := false
var merge := false
var _offset := 0.
var _part_target := 0.
var _velocity := 0.
var _pointer := Vector2.ZERO
var _mouse := Vector2.INF
var _pressure := 0.
var _reject_age := 1.
var _credit_age := 1.
var _dissolve := 0.
var _dissolve_mode := 0


func set_dissolve(t: float) -> void:
	_dissolve = clampf(t, 0., 1.)
	queue_redraw()


func set_dissolve_mode(mode: int) -> void:
	_dissolve_mode = mode
	queue_redraw()


func set_shutdown(t: float) -> void:
	_shutdown = clampf(t, 0., 1.)
	queue_redraw()


func pulse_trace(col := ACCENT) -> void:
	_trace = 0.001
	_trace_col = col
	set_process(true)
	queue_redraw()


var _locked := false
var _frost := 0.
var _frost_delay := 0.
var _scan := 1.
var _burst := 1.
var _glitch_active := false
var _glitch_t := 0.
var _boot := 1.:
	set(value):
		var reveal_changed: bool = (_boot >= 1.) != (value >= 1.)
		_boot = value
		if reveal_changed:
			sync_offer_input()
		queue_redraw()
var _boot_dir := 0
var _boot_delay := 0.
var _shutdown := 0.
var _extract_blank := 0.:
	set(value):
		_extract_blank = value
		queue_redraw()
var _req_lock := 0.:
	set(value):
		_req_lock = value
		queue_redraw()
var _req_arrive_t := 1.:
	set(value):
		_req_arrive_t = value
		queue_redraw()
var _decode_u := 1.:
	set(value):
		_decode_u = value
		queue_redraw()
var _merge_sync := 0.:
	set(value):
		_merge_sync = value
		queue_redraw()
var _req_arriving := false
var _req_tw: Tween
var _hover_zoom := 0.
var _trace := 1.
var _trace_col := ACCENT
var _hovered := false
var _celebrating := false
var _deal: Tween
var _deal_x := 0.:
	set(value):
		_deal_x = value
		queue_redraw()
var _deal_y := 0.:
	set(value):
		_deal_y = value
		queue_redraw()
var _press := Vector2.INF
var _dragging := false
var _raised_left: Control
var _shadow: Node2D
var _carry := 0.
var _release := 0.
var _drag_center := FACE * .5
var _drag_target := FACE * .5
var _drag_zoom := 1.
var _target_zoom := 1.
var _bank := 0.
var _magnetic := false


func _ready() -> void:
	if in_hand and not _snapshot:
		_shadow = Node2D.new()
		_shadow.show_behind_parent = true
		_shadow.hide()
		_shadow.draw.connect(_draw_shadow)
		add_child(_shadow, false, INTERNAL_MODE_BACK)
	# Keep the material off the text and the deck's attached level FX.
	_surface = Node2D.new()
	_surface.show_behind_parent = true
	_finish.shader = SURFACE
	_finish.set_shader_parameter("slate_back", slate_back)
	_finish.set_shader_parameter("gold", GOLD)
	_surface.material = _finish
	_surface.draw.connect(_draw_surface)
	# The deck expects the level burst to be the first public child.
	add_child(_surface, false, INTERNAL_MODE_BACK)
	_ink = Node2D.new()
	_ink_mat.shader = INK_CLIP
	_ink_mat.set_shader_parameter("face", FACE)
	_ink.material = _ink_mat
	_ink.draw.connect(_draw_ink)
	add_child(_ink, false, INTERNAL_MODE_BACK)
	_bind_surface()
	if auction or _snapshot:
		mouse_filter = MOUSE_FILTER_IGNORE
		return
	if not in_hand:
		size = SHOP_FACE
		slate_back = 1.
		focus_entered.connect(_sync_focus)
		focus_exited.connect(_sync_focus)
	mouse_filter = MOUSE_FILTER_STOP
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	sync_offer_input()
	mouse_entered.connect(_hover.bind(true))
	mouse_exited.connect(_hover.bind(false))
	gui_input.connect(_track_pointer)


func _exit_tree() -> void:
	if _deal and _deal.is_valid():
		_deal.kill()
	if _req_tw and _req_tw.is_valid():
		_req_tw.kill()


func _track_pointer(event: InputEvent) -> void:
	if event is InputEventMouse:
		_mouse = get_global_transform() * event.position


func _hover(on: bool) -> void:
	_mouse = Vector2.INF
	_hovered = on
	_sync_focus()


func _sync_focus() -> void:
	var on := (_hovered or has_focus()) and (in_hand or _offer_active())
	# A mouse press can transfer keyboard focus without changing the hover.
	if not in_hand and on == (z_index == 1):
		return
	hover_lift(on)
	z_index = 3 if _dragging or _carry > 0. else (1 if on else 0)
	if on:
		_scan = 0.
		EveUiAudio.play("ui.hover")
	set_process(true)
	queue_redraw()


# Only translate the paint. The mouse target stays steady below a lifted card.
func part(dx: float, raised_left: Control = null) -> void:
	_raised_left = raised_left
	_part_target = dx


# Transfer a ship's on-screen position and momentum when its slot changes.
func fan_state() -> Vector4:
	return Vector4(position.x + _offset, _velocity, fan, _fan_velocity)


# Keep the hit rectangle at the destination. Only the printed face springs.
func place_in_fan(at: Vector2, tilt: float, strip: bool, previous := Vector4.INF) -> void:
	position = at
	overlapped = strip
	_fan_target = tilt
	if previous.is_finite():
		_offset = previous.x - at.x
		_velocity = previous.y
		fan = previous.z
		_fan_velocity = previous.w
	else:
		_offset = 0.
		_velocity = 0.
		fan = tilt
		_fan_velocity = 0.
	queue_redraw()


func _advance_fan(delta: float) -> void:
	# Exact damped spring. Retargets keep velocity even on a fast direction change.
	var displacement := _offset - _part_target
	var decay := exp(-17. * delta)
	var c := cos(14. * delta)
	var s := sin(14. * delta) / 14.
	_offset = _part_target + decay * (displacement * c + (_velocity + 17. * displacement) * s)
	_velocity = decay * (_velocity * c - (17. * _velocity + 485. * displacement) * s)
	if absf(_velocity) < .7 and absf(_offset - _part_target) < .06:
		_offset = _part_target
		_velocity = 0.
	var turn := fan - _fan_target
	fan = _fan_target + decay * (turn * c + (_fan_velocity + 17. * turn) * s)
	_fan_velocity = decay * (_fan_velocity * c - (17. * _fan_velocity + 485. * turn) * s)
	if absf(_fan_velocity) < .001 and absf(fan - _fan_target) < .0001:
		fan = _fan_target
		_fan_velocity = 0.


func set_locked(on: bool, delay: float) -> void:
	if _locked == on:
		return
	_locked = on
	_frost_delay = delay
	set_process(true)
	queue_redraw()


func reveal_complete() -> bool:
	return _boot >= 1. and modulate.a > 0. and _extract_blank <= 0.


func _offer_active() -> bool:
	# Reversing a drawer close can uncover the ink without another deal.
	return not sold_out and reveal_complete() and _ink.self_modulate.a >= 1.


func sync_offer_input() -> void:
	if in_hand or auction or _snapshot or not _ink:
		return
	# Keep STOP so a blocked press cannot reach a ship on the board below.
	var active := _offer_active()
	focus_mode = FOCUS_ALL if active else FOCUS_NONE
	mouse_default_cursor_shape = CURSOR_POINTING_HAND if active else CURSOR_ARROW
	if _hovered:
		_sync_focus()


func reset_deal() -> void:
	if _deal:
		_deal.kill()
		_deal = null
	if _req_tw:
		_req_tw.kill()
		_req_tw = null
	_deal_x = 0.
	_deal_y = 0.
	_boot_dir = 0
	_boot_delay = 0.
	_shutdown = 0.
	_extract_blank = 0.
	_req_lock = 0.
	_req_arrive_t = 1.
	_decode_u = 1.
	_merge_sync = 0.
	_req_arriving = false
	modulate.a = 1.
	_boot = 1.


func deal(delay: float) -> void:
	reset_deal()
	# V8 Holographic Blueprint -> Top-to-Bottom Cold-Cyan Laser-Curtain Materialization + Staggered Rise.
	var d := maxf(0., delay)
	_boot = 0.
	_boot_delay = d
	_deal_y = 26. if auction else 32.
	modulate.a = 0.
	_scan = -d / (.46 if auction else .48)
	if is_inside_tree():
		_deal = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_deal.tween_property(self, "modulate:a", 1., .24).set_delay(d)
		_deal.tween_property(self, "_deal_y", 0., .26).set_delay(d)
		_deal.tween_property(self, "_boot", 1., .28).set_delay(d)
	set_process(true)
	queue_redraw()


func page_in(direction: int, order: int) -> void:
	reset_deal()
	var d := .025 + .022 * order
	_boot = 0.
	_boot_delay = d
	_deal_x = direction * 78.
	_scan = -d / .48
	if is_inside_tree():
		_deal = create_tween().set_parallel().set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		_deal.tween_property(self, "_boot", 1., .28).set_delay(d)
		_deal.tween_property(self, "_deal_x", 0., .30).set_delay(d)
	set_process(true)
	queue_redraw()


func home_pose() -> Transform2D:
	if auction:
		return Transform2D.IDENTITY
	var center := size * .5
	var at := center + Vector2(_offset, 3000. * fan * fan)
	return Transform2D(fan, Vector2.ONE, 0., at).translated_local(-center)


func snapshot_home(source: Control) -> void:
	snapshot(source, true)


# A painted copy has no hover, drag, tooltip or input connections. Freeze the
# exact transform, including a partially dealt or lifted face, before reuse.
func snapshot(source: Control, use_home := false) -> void:
	_snapshot = true
	mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED
	set_process(false)
	in_hand = source.in_hand
	reserve_tuck = source.reserve_tuck
	slate_back = source.slate_back
	cost = source.cost
	if use_home:
		overlapped = false
		_snapshot_pose = source.home_pose()
		lift = 0.
		_pointer = Vector2.ZERO
		_scan = 1.
		_burst = 1.
		_frost = 0.
		_boot = 1.
		_boot_dir = 0
		_boot_delay = 0.
		_hover_zoom = 0.
		modulate = Color.WHITE
	else:
		overlapped = source.overlapped and source.z_index == 0
		_snapshot_pose = source._face_transform()
		lift = source.lift
		_pointer = source._pointer
		_scan = source._scan
		_burst = source._burst
		_frost = source._frost
		_boot = 1. if source._boot >= .35 else source._boot
		_boot_dir = source._boot_dir
		_boot_delay = 0.
		_hover_zoom = source._hover_zoom
		modulate = source.modulate
	configure(source.ship.duplicate(), cost if source.affordable else 0, source.merge, not source.sold_out)
	tooltip_text = ""


func requisition_extract() -> void:
	# Expose the empty shop bay during foreground extraction.
	# while preserving synchronous visible/modulate/_deal_y & click target; re-index standby hull after lock.
	if _req_tw and _req_tw.is_valid():
		_req_tw.kill()
	_extract_blank = 1.
	_boot_dir = 0
	if get_parent() is CanvasItem:
		(get_parent() as CanvasItem).queue_redraw()
	if not is_inside_tree():
		return
	_req_tw = create_tween()
	_req_tw.tween_interval(.34)
	_req_tw.tween_callback(func():
		_extract_blank = 0.
		_boot = 0.
		_boot_dir = 0
		if get_parent() is CanvasItem:
			(get_parent() as CanvasItem).queue_redraw()
		pulse_trace(ACCENT))
	_req_tw.tween_property(self, "_boot", 1., .20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func arrive_requisition() -> void:
	# V10 3-Beat Mechanical Hand Dock Arrival (< 0.36s total, _deal_y settles <= 0.28s, zero rubber bounce).
	reset_deal()
	_req_arriving = true
	_boot_dir = 1
	_boot = 0.
	_deal_y = 30.
	_req_arrive_t = 0.
	_decode_u = 0.
	_merge_sync = 1. if merge else 0.
	modulate.a = 1.
	if not is_inside_tree():
		reset_deal()
		return
	_deal = create_tween().set_parallel()
	_deal.tween_property(self, "_req_arrive_t", 1., .35).set_trans(Tween.TRANS_LINEAR)
	_deal.tween_property(self, "_deal_y", 0., .20).set_delay(.08).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_deal.tween_property(self, "_boot", 1., .22).set_delay(.07).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_deal.tween_property(self, "_decode_u", 1., .22).set_delay(.10).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if merge:
		pulse_trace(GOLD)
		_deal.tween_property(self, "_merge_sync", 0., .30).set_delay(.06).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		pulse_trace(ACCENT)
	_deal.chain().tween_callback(func():
		_deal_y = 0.
		_boot = 1.
		_boot_dir = 0
		_decode_u = 1.
		_req_arrive_t = 1.
		_merge_sync = 0.
		_req_arriving = false)
	set_process(true)
	queue_redraw()


func acquire(celebrate := false) -> void:
	_celebrating = celebrate
	_burst = 0.
	_scan = 0.
	pulse_trace(GOLD if celebrate else ACCENT)


# The field owns the actual pointer and the cell preview. Only the painted
# face trails it, shrinking below the aim point as it crosses onto the board.
func drag_to(point: Vector2, field: float, magnet: Vector2) -> void:
	_magnetic = magnet.is_finite()
	_drag_target = point + Vector2(0, lerpf(-44., 120., field))
	_target_zoom = lerpf(.89, .39, field)
	if _magnetic:
		_drag_target = point.lerp(magnet, .76)
		_target_zoom = .59


func _advance_drag(delta: float) -> void:
	get_parent().queue_redraw()
	if not _dragging:
		# Keep the actual release pose fixed while blending back to the moving fan.
		_carry = maxf(0., _carry - delta / .32)
		if _carry == 0.:
			_reset_drag()
		else:
			_shadow.queue_redraw()
		return
	var follow := 1. - exp(-23. * delta)
	var travel := (_drag_target - _drag_center) * follow
	var velocity := travel / maxf(.0001, delta)
	_drag_center += travel
	_bank = lerpf(_bank, clampf(velocity.x * .00016, -.22, .22), 1. - exp(-16. * delta))
	_drag_zoom = lerpf(_drag_zoom, _target_zoom, follow)
	_carry = minf(1., _carry + delta * 9.)
	_shadow.show()
	_shadow.queue_redraw()


func _reset_drag() -> void:
	_carry = 0.
	_release = 0.
	_drag_center = FACE * .5
	_drag_zoom = 1.
	_bank = 0.
	if _shadow and _shadow.visible:
		get_parent().queue_redraw()
		_shadow.hide()
	if z_index == 3:
		z_index = 1 if get_viewport().gui_get_hovered_control() == self else 0


func draw_slot(layer: Control) -> void:
	# Sheer smoked-glass placeholder slot below the hand fan (zero heavy black fill).
	var alpha := smoothstep(.12, .88, _carry)
	var home := size * .5
	layer.draw_set_transform(position + home + Vector2(_offset, 3000.*fan*fan), fan)
	var slot := Rect2(-home, size).grow(-5)
	holo_glass(layer, slot, STEEL, .26 * alpha, 6., false, .38 * alpha)
	SC_ICONS.draw_t3(layer, Rect2(-11., -11., 22., 22.), &"empty_slot", Color(MIST_META, .55 * alpha))
	holo_brackets(layer, slot.grow(-1.), Color(0.78, 0.86, 0.93, .26 * alpha), 8., false, 1.0, false)
	layer.draw_set_transform(Vector2.ZERO)


func _draw_shadow() -> void:
	# Soft sheer smoked contact shadow (zero _radial glow textures).
	var pose := _face_transform()
	var drop := pose.translated(Vector2(0., 10. + 14. * _carry))
	var poly := chamfer_path(Rect2(Vector2.ZERO, size), 12.)
	var xformed := PackedVector2Array()
	for pt in poly:
		xformed.append(drop * pt)
	_shadow.draw_colored_polygon(xformed, Color("04080e", .32 * _carry))
	if _magnetic and xformed.size() >= 3:
		var loop := xformed.duplicate()
		loop.append(loop[0])
		_shadow.draw_polyline(loop, Color(RED, .54 * _carry), 1.0, false)


func _pointer_target() -> Vector2:
	if lift <= 0. or _dragging or not is_visible_in_tree():
		return Vector2.ZERO
	# Auction cards are hovered through a separate readout. For direct GUI
	# input use the dispatched pointer, including emulated or replayed events.
	var point := _mouse if _mouse.is_finite() else get_global_mouse_position()
	var local := (get_global_transform() * _face_transform()).affine_inverse() * point
	return (local * 2. / FACE - Vector2.ONE).clampf(-1., 1.) * minf(1., lift)


func _scan_duration() -> float:
	return .64 if auction else .52


func _process(delta: float) -> void:
	var aim := _pointer_target()
	var pressing := 1. if (_press.is_finite() or selected_in_hand) and not _dragging else 0.
	var moving := _offset != _part_target or _velocity != 0. or fan != _fan_target or _fan_velocity != 0.
	var zoom_target := 1. if (_hovered or lift > .5) else 0.
	var holo_fx := _boot < 1. or _boot_delay > 0. or _trace < 1. or _hover_zoom != zoom_target or _req_arriving
	var shop_fx := is_visible_in_tree() and (_credit_age < 1. or _frost != float(_locked))
	var glitch_fx := _glitch_active and is_visible_in_tree() and _dissolve < .5 and _shutdown < .5
	if moving:
		_advance_fan(delta)
	if _dragging or _carry > 0.:
		_advance_drag(delta)
	elif not moving and not shop_fx and not holo_fx and _scan >= 1. and _burst >= 1. and _reject_age >= 1. \
			and _pointer == aim and _pressure == pressing and not glitch_fx:
		return
	_pointer = _pointer.lerp(aim, 1. - exp(-23. * delta))
	if _pointer.distance_squared_to(aim) < .000004:
		_pointer = aim
	_pressure = move_toward(_pressure, pressing, delta * (15. if pressing else 9.))
	_reject_age = minf(1., _reject_age + delta / .23)
	# Ease the portrait in over 0.45s and settle back over 0.20s.
	_hover_zoom = move_toward(_hover_zoom, zoom_target, delta / (.45 if zoom_target > _hover_zoom else .20))
	if _boot_delay > 0.:
		_boot_delay = maxf(0., _boot_delay - delta)
	elif _boot < 1. and (not _deal or not _deal.is_valid()):
		_boot = minf(1., _boot + delta / .24)
		var q_out := 1. - pow(1. - _boot, 3.)
		_deal_y = lerpf(_deal_y, 0., q_out)
		_deal_x = lerpf(_deal_x, 0., q_out)
		modulate.a = lerpf(modulate.a, 1., q_out)
		if _boot >= 1.:
			_deal_y = 0.
			_deal_x = 0.
			modulate.a = 1.
	if _trace < 1.:
		_trace = minf(1., _trace + delta / .34)
	if shop_fx:
		_credit_age = minf(1., _credit_age + delta / .48)
		_frost_delay = maxf(0., _frost_delay-delta)
		if _frost_delay == 0.:
			_frost = move_toward(_frost, float(_locked), delta / (.43 if _locked else .29))
	_scan = minf(1., _scan + delta / _scan_duration())
	_burst = minf(1., _burst+delta/.57)
	if glitch_fx:
		_glitch_t += delta
	queue_redraw()


func _has_point(point: Vector2) -> bool:
	# Godot dispatches GUI input in sibling order even when z_index changes.
	# Yield the overlap to the face currently painted above this card.
	if _raised_left and _raised_left.on_face(point + position - _raised_left.position):
		return false
	return Rect2(Vector2.ZERO, size).has_point(point) or on_face(point)


func on_face(point: Vector2) -> bool:
	if _carry > 0.:
		return false
	return Rect2(Vector2.ZERO, size).has_point(_face_transform().affine_inverse() * point)


func _face_transform() -> Transform2D:
	if _snapshot:
		return _snapshot_pose
	if auction:
		# Keep the frame aligned with the bidder rows. Only the art lifts.
		return Transform2D(0., Vector2(0, _deal_y))
	var angle := fan * (1. - lift)
	var k := 1. if in_hand else 1. - .045 * _pressure
	var dy := _deal_y + 3000. * angle * angle
	if in_hand:
		var parent_s := 1.
		var host := get_parent()
		if host is CanvasItem:
			parent_s = maxf(.35, (host as Control).scale.x) if host is Control else 1.
		# Enlarge hovered hand cards to ~1.05x real card size so prose reads clearly in both prep and combat.
		var hover_zoom := clampf(1.05 / parent_s, 1., 1.85)
		var hover_k := lerpf(1., hover_zoom, lift)
		k = lerpf(hover_k, 1., smoothstep(0., .25, _carry))
		var base_lift := lift * (LIFT + (hover_zoom - 1.) * size.y * .5 + 145.)
		dy -= lerpf(base_lift, maxf(PRESS_LIFT, base_lift - 8.), _pressure)
	else:
		dy += 6. * _pressure
	angle += .018 * _pointer.x
	if in_hand and not _celebrating and _burst < 1.:
		var impact := sin(TAU * _burst) * (1. - _burst)
		k += .075 * impact
		dy -= 13. * impact
	var center := size*.5
	var stretch := Vector2.ONE * k
	var shake := 5. * sin(2. * TAU * _reject_age) * (1. - _reject_age)
	var at := center + Vector2(_offset + _deal_x + shake, dy)
	var weight := smoothstep(0., 1., _carry)
	var arc := 0.
	if _release > 0.:
		var remaining := _carry / _release
		var curve := sin(PI * remaining)
		arc = minf(64., _drag_center.distance_to(at)*.16) * curve * curve * _release
		weight -= .14 * curve * (1. - remaining) * _release
	var pose := Transform2D(lerpf(angle, _bank, weight),
			stretch.lerp(Vector2.ONE * _drag_zoom, weight), -.18 * _bank * weight,
			at.lerp(_drag_center, weight) - Vector2(0, arc))
	return pose.translated_local(-center)


func cancel_press() -> void:
	_press = Vector2.INF
	_dragging = false
	_magnetic = false
	if _carry > 0. and _release == 0.:
		_release = _carry
	elif _carry == 0. and z_index == 3:
		_reset_drag()


func _gui_input(event: InputEvent) -> void:
	if not in_hand and has_focus():
		if event.is_action_pressed("ui_cancel"):
			release_focus()
			accept_event()
			return
		if event.is_action_pressed("ui_accept"):
			_buy()
			return
	if in_hand and event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		# Measure the drag threshold in board pixels even when the hand is scaled.
		if not _press.is_finite():
			return
		var transform_to_board := get_global_transform()
		var origin := transform_to_board * _press
		var point: Vector2 = transform_to_board * event.position
		if _dragging or origin.distance_to(point) > 7.:
			_dragging = true
			z_index = 3
			hand_dragged.emit(index, point, false, origin)
		return
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if in_hand and event.pressed:
		_press = event.position
		_release = 0.
		_dragging = false
	elif in_hand and _press.is_finite():
		# Deployment can synchronously recycle this slot. Emit exactly one action.
		var origin := get_global_transform() * _press
		_press = Vector2.INF
		if _dragging:
			_dragging = false
			hand_dragged.emit(index, get_global_transform() * event.position, true, origin)
		elif _has_point(event.position):
			card_pressed.emit(index)
		accept_event()
	elif not in_hand and event.pressed:
		if has_focus():
			release_focus()
		_buy()


func _buy() -> void:
	if not is_visible_in_tree() or not _offer_active():
		accept_event()
		return
	_pressure = .82
	if not affordable:
		_reject_age = 0.
	card_pressed.emit(index)
	accept_event()


static func _card_kind(data: Dictionary) -> String:
	return str(data.get("card_kind", "ship"))


static func _mirror_glitch_active(data: Dictionary) -> bool:
	return bool(data.get("_mirror_copy", false)) and not bool(data.get("_mirror_consumed", false))


static func _split_aux_desc(raw: String) -> Array[String]:
	var clean := raw.replace("\n", " ").strip_edges()
	if clean.is_empty():
		return ["", ""]
	if clean.length() <= 13:
		return [clean, ""]
	for sep in ["，", "。", "；", " · "]:
		var pos := clean.find(sep)
		if pos >= 4 and pos <= 15:
			var l1 := clean.left(pos).strip_edges()
			var l2 := clean.substr(pos + sep.length()).trim_suffix("。").strip_edges()
			if l2.length() > 16:
				l2 = l2.left(15) + "…"
			return [l1, l2]
	var mid := mini(13, clean.length())
	var tail := clean.substr(mid).trim_suffix("。").strip_edges()
	if tail.length() > 16:
		tail = tail.left(15) + "…"
	return [clean.left(mid), tail]


func configure(data: Dictionary, energy: int, matching: bool, in_stock: bool = true) -> void:
	# A deploy or sale can recycle the slot on the release frame.
	if not is_same(ship, data):
		cancel_press()
		_reset_drag()
		_pressure = 0.
		_reject_age = 1.
		_credit_age = 1.
		_burst = 1.
	elif not affordable and energy >= cost:
		_credit_age = 0.
	ship = data
	var kind := _card_kind(data)
	_glitch_active = kind == "ship" and _mirror_glitch_active(data)
	sold_out = kind == "ship" and not in_hand and not auction and not in_stock
	sync_offer_input()
	if kind != "ship":
		merge = false
		affordable = true
		_sockets = []
		_temporary = 0
		_designation = str(data.get("name", "战术卡"))
		if kind == "tactic":
			var cat := str(data.get("category", "strategy"))
			_tag = "核心" if cat == "core" else ("秘藏" if cat == "secret" else "策略")
			_tag = str(data.get("commander_tag", _tag))
			_upgraded = str(data.get("id", "")).ends_with("_adv") or cat in ["support_token", "secret"]
			elite = _upgraded
			_effective_level = int(data.get("cost", 0))
			_seal = "%d费" % _effective_level
			_lines = _split_aux_desc(str(data.get("desc", HARDWARE.short_tactic_tag(data))))
			var hint := "拖至我方舰船施放" if str(data.get("target_mode", "none")) == "ally_ship" else "拖入战场或点击立即生效"
			if str(data.get("id", "")) == "copy_ship":
				hint = "等待手动打出一张舰船牌，自动变为其复制形态"
			if data.get("id") == "protocol" and data.has("commander_id"):
				hint = "打出后选择一项协议，取消保留此牌"
			if cat == "effect" or data.get("is_effect_card", false):
				# 网站效应牌：商店印章显示购买星币价，入手牌后印章显示品阶（打出不再耗能）。
				var type_cn := str(data.get("type_cn", data.get("type", "通用")))
				_tag = "效应牌" if type_cn == "通用" else ("效应·" + type_cn)
				_upgraded = false
				elite = false
				affordable = true if in_hand else (energy >= int(data.get("cost", data.get("buy_cost", 0))))
				_seal = ("%d阶" % clampi(int(data.get("tier", 1)), 1, 6)) if (in_hand or auction) else ("%d币" % int(data.get("cost", data.get("buy_cost", 0))))
				if in_hand:
					hint = ("点击/拖至我方舰船施放（不耗能量）" if str(data.get("target_mode", "none")) == "ally_ship" else "点击立即生效（不耗能量）")
					hint += "\n右键手牌或拖至商店、底部回收区出售（回收 0 能量，仅清理手牌）"
					tooltip_text = "%s    %s\n%s\n%s" % [_designation, _tag, str(data.get("desc", "")), hint]
				else:
					tooltip_text = "%s    %d阶效应牌 · 售价 %d 星币\n%s" % [_designation, clampi(int(data.get("tier", 1)), 1, 6), int(data.get("cost", data.get("buy_cost", 0))), str(data.get("desc", ""))]
			else:
				tooltip_text = "%s    %d 费 · %s\n%s\n%s" % [_designation, _effective_level, _tag, str(data.get("desc", "")), hint]
		else:
			var sage := META.is_sage_guard(data)
			var item: Dictionary = META.SAGE_GUARD_COPY if sage else data
			_designation = str(item.get("name", _designation))
			var q := clampi(int(data.get("quality", 1)), 1, 5)
			var forgeable := not preload("res://scripts/data/sc_equip_table.gd").forge_options(str(data.get("id", ""))).is_empty()
			_tag = str(data.get("commander_tag", "锻造核心" if forgeable else "装备"))
			if sage:
				_tag = HARDWARE.short_equip_tag(item)
			_upgraded = q >= 3
			elite = q >= 3
			_seal = "%s阶" % ROMAN[q - 1]
			_effective_level = q
			var desc := str(item.get("desc", data.get("summary", HARDWARE.short_equip_tag(data))))
			_lines = _split_aux_desc(str(item.summary).replace("并恢复", "，并恢复") if sage else desc)
			var hint := "拖至我方舰船，选择锻造分支后立即装配" if forgeable else "拖至我方舰船直接装配，或先选择舰船再点击装备"
			tooltip_text = "%s    %s 阶装备\n%s\n%s" % [_designation, ROMAN[q - 1], desc, hint]
		_caption_scale = -1.
		_caption_runs = [caption_runs(_lines[0]), caption_runs(_lines[1])]
		_metadata_only = false
		accessibility_name = "%s %s %s %s" % [_designation, _seal, _tag, "，".join(_lines)]
		if _surface:
			_bind_surface()
		queue_redraw()
		return
	merge = matching
	affordable = not sold_out and (in_hand or auction or energy >= cost)
	if not affordable:
		_credit_age = 1.
	# Level promotion controls polish only. Some snapshots arrive before the
	# keyword engine stamps the fourth copy. Complete the presentation data
	# without replacing the deck's live ship reference or mutating its stats.
	elite = ship.get("elite", int(ship.get("level", 1)) >= 1 + ADAPTER.MERGE_BONUS)
	if not META.upgraded(data) and (int(data.get("copies", 1)) >= 4 or data.get("tech_upgraded", false)):
		data = data.duplicate()
		data.break_type = META.ship(data.id).get("break_type", data.get("break_type", "T2"))
		data.tech_upgraded = true
		data.t2 = data.break_type != "REFIT"
	_upgraded = META.upgraded(data)
	_tag = trigger(data)
	_lines = effect_lines(data)
	_caption_scale = -1.
	_caption_runs = [caption_runs(_lines[0]), caption_runs(_lines[1])]
	_sockets = META.loadout(data)
	_designation = META.title(data)
	_seal = "突破" if META.refitted(data) else ("T2" if data.get("t2", false) else "")
	_effective_level = ADAPTER.effective_level(data)
	_temporary = maxi(0, int(data.get("temp_level", 0)))
	_metadata_only = false
	tooltip_text = details(data)
	if merge:
		tooltip_text += "\n合流  +%d 级" % _merge_gain()
	if ship.has("module"):
		tooltip_text += "\n" + str(ship.module)
	if in_hand and SYSTEMS.is_motherhive(data):
		tooltip_text += "\n点击或拖入我方空格上阵 · 不可出售"
	elif in_hand:
		tooltip_text += "\n合流不消耗能量" if merge else "\n免费上阵，点击或拖入我方空格，右键场上舰船直接出售"
		tooltip_text += "\n右键手牌或拖至商店、底部回收区出售"
	elif not auction:
		accessibility_description = "已售罄" if sold_out else ("购买    %d 能量" % cost if affordable else "能量不足")
		tooltip_text += "\n" + accessibility_description
	if _glitch_active:
		tooltip_text += "\n数据复制形态：打出后本牌消耗，所有复制牌回到未复制形态"
	accessibility_name = "%s %s  Lv.%d  %s  %s" % [_designation, _seal, _effective_level, _tag, "，".join(_lines)]
	# The deck suppresses the viewport tooltip in favor of the dossier. Keep
	# the complete text accessible to readers of a live, interactive slot.
	if not _snapshot and not auction and card_pressed.has_connections():
		if _pending_details.is_empty():
			_keep_details.call_deferred()
		_pending_details = tooltip_text
	if _surface:
		_bind_surface()
	queue_redraw()


func _keep_details() -> void:
	var description := _pending_details
	_pending_details = ""
	if ship.is_empty() or _snapshot or mouse_filter == MOUSE_FILTER_IGNORE:
		return
	if "read_only" in self and get("read_only"):
		return
	var short_title := "%s  Lv.%d" % [ship.name, ship.get("level", 1)]
	if tooltip_text.is_empty() or tooltip_text == short_title:
		_metadata_only = true
		tooltip_text = description


func _get_tooltip(_at_position: Vector2) -> String:
	return "" if _metadata_only else tooltip_text


func _merge_gain() -> int:
	return int(ship.get("level", 1)) - 1 + ADAPTER.MERGE_BONUS


func _make_custom_tooltip(description: String) -> Object:
	return Readout.make_tip(description)


static func hull_key(data: Dictionary) -> String:
	if SYSTEMS.is_motherhive(data):
		return "drone_nest"
	return META.canonical_id(SYSTEMS.hull_id(data))


# Keyword-only units can arrive before the simulation has attached their
# hull stats. Merge with the adapter row without altering the live dictionary.
static func with_hull_stats(data: Dictionary) -> Dictionary:
	if data.has_all(["atk", "armor", "shield", "range", "speed", "atk_interval", "weapon", "defense", "role"]):
		return data
	# Motherhive has its own portrait but inherits its simulation hull's stats.
	var hull := ADAPTER.find_card(META.canonical_id(SYSTEMS.hull_id(data)))
	hull.merge(data, true)
	return hull


static func details(data: Dictionary) -> String:
	var card := with_hull_stats(data)
	var skill := SKILLS.ship_data(META.canonical_id(card.id))
	var level := int(card.get("level", 1))
	var title := "%s    %s  ·  %s" % [card.name, card.faction_cn, TIER.label(card.tier)]
	title += "    Lv.%d" % level
	if META.upgraded(card):
		title += "    舾装突破" if META.refitted(card) else "    T2 " + META.title(card)
	if int(card.get("temp_level", 0)) > 0:
		title += "    临时 +%d" % card.temp_level
	var values := META.telemetry(card, ADAPTER.mounted(card))
	var attack := "%s / %s" % [String.num(values.atk, 1), String.num(values.atk_armor, 1)]
	var stats := "%s  ·  %s  ·  %s\n对盾 / 对甲 %s    护盾 %d    装甲 %d    结构 %d\n射程 %d    航速 %.2f    周期 %.2f 秒" % [
			card.role, card.weapon, card.defense, attack, values.shield, values.armor, values.hull,
			card.range, values.speed, values.cycle]
	var p := META.protocols(card)
	if not p.effect.is_empty():
		stats += "\n【%s】%s" % [p.tag, p.effect]
	if not p.listener.is_empty():
		stats += "\n【共振·%s】%s" % [p.res_kw, p.listener]
	if not skill.is_empty() or not META.skill_text(card).is_empty():
		var skill_name := META.skill_name(card)
		var skill_body := META.skill_text(card)
		if skill_name.is_empty():
			skill_name = str(skill.get("skill_name", ""))
		if skill_body.is_empty():
			skill_body = str(skill.get("skill_text", ""))
		var cap_hint := "  （电容 %d/%d）" % [values.cap_init, values.cap_max]
		stats += "\n战斗技能 · %s%s\n%s" % [skill_name, cap_hint, skill_body]
	return title + "\n" + stats


static func trigger(data: Dictionary, matching := false) -> String:
	if matching:
		return "合流"
	if data.get("trigger", "") in TIMINGS and not META.upgraded(data):
		return data.trigger
	var row := META.ship(str(data.get("id", "")))
	if not row.is_empty():
		var tag := str(row.t2_tag if META.upgraded(data) else row.tag)
		if tag.is_empty() or row.get("face_listener", false):
			return "共振"
		return tag
	return str(CARD_EFFECTS.get_effect(str(data.get("id", ""))).get("tag", "入场"))


static func effect_lines(data: Dictionary) -> Array[String]:
	if SYSTEMS.is_motherhive(data):
		return ["每回合 +2 级", "上轮获胜额外 +4 级"]
	if not META.ship(data.id).is_empty():
		return META.captions(data)
	var ce := CARD_EFFECTS.get_effect(str(data.id))
	var rows: Array = ce.get("elite_lines" if META.upgraded(data) else "lines", [])
	if rows.is_empty() or (str(rows[0]).is_empty() and (rows.size() < 2 or str(rows[1]).is_empty())):
		var prose := str(data.get("effect", ce.get("text", "")))
		return _split_aux_desc(prose.trim_prefix("【" + trigger(data) + "】"))
	return [str(rows[0]), str(rows[1]) if rows.size() > 1 else ""]


# Shape numbers, keywords and effect terms separately for tabular advances and
# bold/bright emphasis. Drawing and QA use these exact runs: [text, lit, kind].
static func caption_runs(line: String) -> Array:
	var runs := []
	var start := 0
	for token in EMPHASIS.combined().search_all(line):
		if token.get_start() > start:
			runs.append([line.substr(start, token.get_start() - start), false, 0])
		var piece: String = token.get_string()
		runs.append([piece, true, 1 if EMPHASIS.is_numeric(piece) else 2])
		start = token.get_end()
	if start < line.length():
		runs.append([line.substr(start), false, 0])
	return runs


static func _run_font(run: Array) -> Font:
	var kind := int(run[2]) if run.size() > 2 else (1 if run[1] else 0)
	if kind == 2:
		return BOLD
	return _figures if run[1] else _font_body


static func _caption_extent(runs: Array, fs: int) -> Vector2:
	_ensure_fonts()
	var extent := Vector2(0., CAPTION_HEIGHT)
	for run in runs:
		var font: Font = _run_font(run)
		# A fallback ideograph can be taller than the primary font at the same size.
		var size_px := font.get_string_size(run[0], LEFT, -1, fs)
		extent.x += size_px.x
		extent.y = maxf(extent.y, size_px.y)
	return extent


static func caption_width(runs: Array, fs: int) -> float:
	return _caption_extent(runs, fs).x


func _phone_shop_face() -> bool:
	return UI_SCALE.is_mobile() and not in_hand and not auction


func caption_size(strip := false) -> int:
	if _caption_scale != FONT.scale:
		_caption_scale = FONT.scale
		_caption_fs.fill(0)
		_layouts = [{}, {}]
		_hand_layout = {}
	if _caption_fs[int(strip)] > 0:
		return _caption_fs[int(strip)]
	var phone_shop := _phone_shop_face()
	var fs := mini(FONT.s(10 if strip else CAPTION_PX), 11 if strip else (18 if phone_shop else 15))
	var budget := STRIP_W if strip else (205. if phone_shop else COPY_W)
	var available_h := FACE.y - CAPTION_MARGIN - (PURPOSE_Y + PURPOSE_H * .5)
	if phone_shop:
		available_h = FACE.y - 3. - 244.
	while fs > 8:
		var first := _caption_extent(_caption_runs[0], fs)
		var second := _caption_extent(_caption_runs[1], fs)
		if maxf(first.x, second.x) <= budget and first.y + second.y <= available_h:
			break
		fs -= 1
	_caption_fs[int(strip)] = fs
	return fs


func _draw_surface() -> void:
	_surface.draw_rect(Rect2(Vector2.ZERO, FACE).grow(30), Color.WHITE)


func _bind_surface() -> void:
	_surface.visible = not ship.is_empty()
	if ship.is_empty():
		return
	var kind := _card_kind(ship)
	var empire: String = str(ship.get("empire", "caldari")) if kind == "ship" else kind
	if not METALS.has(empire):
		empire = "caldari"
	if not _marks.has(empire):
		var mask := Image.new()
		var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32"><path fill="white" d="%s"/></svg>'
		mask.load_svg_from_string(svg % MARKS[empire], 8.)
		mask.generate_mipmaps()
		_marks[empire] = ImageTexture.create_from_image(mask)
	if kind == "ship":
		var art_id := StringName(hull_key(ship))
		var portrait_tex := EveShipArt.portrait(art_id)
		var crop := EveShipArt.used_rect(art_id)
		if art_id == &"drone_nest" and not portrait_tex:
			# A newly copied source PNG can precede the editor's texture import.
			if not _nest_texture and FileAccess.file_exists(MOTHERHIVE_PNG):
				var source := Image.load_from_file(MOTHERHIVE_PNG)
				if source and not source.is_empty():
					_nest_texture = ImageTexture.create_from_image(source)
					_nest_crop = Rect2(source.get_used_rect())
			portrait_tex = _nest_texture
			crop = _nest_crop
		_finish.set_shader_parameter("portrait", portrait_tex)
		_finish.set_shader_parameter("crop", Vector4(crop.position.x, crop.position.y, crop.size.x, crop.size.y))
	else:
		var hw_tex := HARDWARE.tactic_texture(ship) if kind == "tactic" else HARDWARE.equip_texture(ship)
		var disp := HARDWARE.display_texture(hw_tex)
		_finish.set_shader_parameter("portrait", disp)
		var ts := disp.get_size() if disp else Vector2(256., 256.)
		var pad := ts * 0.10
		_finish.set_shader_parameter("crop", Vector4(-pad.x, -pad.y, ts.x + pad.x * 2., ts.y + pad.y * 2.))
	_finish.set_shader_parameter("insignia", _marks[empire])
	_finish.set_shader_parameter("tint", METALS[empire][0])
	_finish.set_shader_parameter("silver", METALS[empire][1])
	_finish.set_shader_parameter("seed", float(hash(str(ship.get("id", ship.get("name", "")))) % 997) / 97.)
	var tier_val := int(ship.get("tier", 1)) if kind == "ship" else clampi(int(ship.get("quality", 2 if _upgraded else 1)), 1, 5)
	_finish.set_shader_parameter("tier", tier_val)
	_finish.set_shader_parameter("promoted", elite)
	_finish.set_shader_parameter("tech_t2", float(_upgraded))
	# The shader's progress channel and level slits stay neutral on ship faces.
	var rank := 0 if kind == "ship" else (100 if _upgraded else 10)
	_finish.set_shader_parameter("milestone_rank", float(rank))
	_finish.set_shader_parameter("index_ink", LEVEL.index_ink(rank))
	_finish.set_shader_parameter("copies", 1.0 if kind == "ship" or not _upgraded else 4.0)
	_finish.set_shader_parameter("matching", false)
	_finish.set_shader_parameter("affordable", affordable)


static func _cryo_ink(c: Color, f: float) -> Color:
	if f <= .001:
		return c
	var luma := c.r * .299 + c.g * .587 + c.b * .114
	var slate := Color(.36, .54, .70, c.a) * (.36 + .64 * luma)
	var rgb := c.lerp(Color(slate.r, slate.g, slate.b, c.a), .62 * f)
	var dim_k := lerpf(1., .54, f)
	return Color(rgb.r * dim_k, rgb.g * dim_k, rgb.b * dim_k, c.a * lerpf(1., .64, f))


func occluder_weight() -> float:
	return (1. - clampf(_dissolve, 0., 1.)) * clampf(_boot, 0., 1.) * (1. - _extract_blank)


func set_exposure(right: float, header: float, covered_left := 0.) -> void:
	if exposed_right == right and _header_right == header and _covered_left == covered_left:
		return
	_covered_left = covered_left
	exposed_right = right
	_header_right = header
	_hand_layout = {}
	_sync_portrait()
	_ink.queue_redraw()


func _sync_portrait() -> void:
	var frame := STRIP_ART if overlapped and z_index == 0 else ART_FRAME
	if in_hand and z_index == 0:
		# Leave room before the next spine, including its tilt and the optical gap.
		if _header_right < TITLE_RIGHT:
			frame.end.x = clampf(_header_right - 6., 92., frame.end.x)
		frame.size.y -= dock_lift
	if _tuck > 0.:
		# Centre the hull under the badge, clear of the bottom of the viewport.
		frame.position = frame.position.lerp(Vector2(23.5, 44.), _tuck)
		frame.size.y = lerpf(frame.size.y, 128., _tuck)
	_finish.set_shader_parameter("center", frame.get_center())
	_finish.set_shader_parameter("art_size", frame.size)
	var plate_y := HAND_NAMEPLATE_Y if in_hand else NAMEPLATE_Y
	_finish.set_shader_parameter("nameplate_y", plate_y - dock_lift)


func _clearance(x: float) -> float:
	return smoothstep(5., 17., x - _covered_left)


func sync_ink_pose(pose: Transform2D) -> void:
	if pose != _ink_pose:
		_ink_pose = pose
		var inv := pose.affine_inverse()
		_ink_mat.set_shader_parameter("canvas_xy", Vector4(inv.x.x, inv.x.y, inv.y.x, inv.y.y))
		_ink_mat.set_shader_parameter("canvas_o", inv.origin)


func set_occluder(slot: int, pose := Transform2D.IDENTITY, weight := 0.) -> void:
	# Stationary fans need no uniform uploads. Clearing a slot only changes its weight.
	var moved: bool = weight > .001 and (_occ_weights[slot] <= .001 or pose != _occ_poses[slot])
	if not moved and weight == _occ_weights[slot]:
		return
	var prefix := "occ0_" if slot == 0 else "occ1_"
	if moved:
		var basis := Vector4(pose.x.x, pose.x.y, pose.y.x, pose.y.y)
		for mat in [_finish, _ink_mat]:
			mat.set_shader_parameter(prefix + "xy", basis)
			mat.set_shader_parameter(prefix + "o", pose.origin)
		_occ_poses[slot] = pose
	if weight != _occ_weights[slot]:
		_finish.set_shader_parameter(prefix + "weight", weight)
		_ink_mat.set_shader_parameter(prefix + "weight", weight)
		_occ_weights[slot] = weight


func _draw() -> void:
	_ink.queue_redraw()
	if ship.is_empty():
		return
	var pose := _face_transform()
	var eff_boot := clampf(_boot, 0., 1.)
	var frost_k := clampf(_frost, 0., 1.) if (not in_hand and not auction) else 0.
	_surface.transform = pose
	_ink.transform = pose
	_shop_idle = 1. - smoothstep(.05, .90, lift) if not in_hand and not auction else 0.
	_tuck = reserve_tuck * (1. - clampf(maxf(lift, _carry), 0., 1.))
	_finish.set_shader_parameter("shop_idle", _shop_idle)
	_finish.set_shader_parameter("reserve_tuck", _tuck)
	_finish.set_shader_parameter("face", size if not in_hand and not auction else FACE)
	_sync_portrait()
	_finish.set_shader_parameter("scan", _scan)
	_finish.set_shader_parameter("scan_duration", _scan_duration())
	_finish.set_shader_parameter("flash", 1. - _burst)
	_finish.set_shader_parameter("power", clampf(lift + 1. - _burst, 0., 1.))
	_finish.set_shader_parameter("pointer", _pointer)
	_finish.set_shader_parameter("lift", clampf(lift - .55*_pressure, 0., 1.))
	_finish.set_shader_parameter("hover_zoom", _hover_zoom)
	_finish.set_shader_parameter("frost", frost_k)
	_finish.set_shader_parameter("credit", sin(PI * _credit_age))
	_finish.set_shader_parameter("dissolve", _dissolve)
	_finish.set_shader_parameter("dissolve_mode", _dissolve_mode)
	_finish.set_shader_parameter("materialize", eff_boot)
	_finish.set_shader_parameter("materialize_dir", _boot_dir)
	_finish.set_shader_parameter("blank_face", _extract_blank)
	_finish.set_shader_parameter("shutdown", _shutdown)
	_finish.set_shader_parameter("trace", 0. if _trace >= .999 else _trace)
	_finish.set_shader_parameter("trace_color", _trace_col)


func _draw_ink() -> void:
	if ship.is_empty():
		return
	var strip := overlapped and z_index == 0
	var eff_boot := clampf(_boot, 0., 1.)
	var frost_k := clampf(_frost, 0., 1.) if not in_hand and not auction else 0.
	if _extract_blank >= .995:
		return
	if eff_boot <= .001 and _req_arrive_t >= .999:
		return
	var tick_col := GOLD if merge else SILVER_TICK
	var card_rect := Rect2(Vector2.ZERO, size if not in_hand and not auction else FACE)
	if _req_arrive_t < .999 and not strip:
		# Beat 3a: Crisp cold-cyan / champagne-cyan arrival caliper brackets right at destination slot.
		var arr_u := clampf(_req_arrive_t / .34, 0., 1.)
		var arr_ease := 1. - pow(1. - arr_u, 3.)
		var arr_fade := 1. - smoothstep(.52, 1., _req_arrive_t)
		var arr_col := GOLD.lerp(ACCENT, .35) if merge else ACCENT.lerp(HOLO_ICE, .40)
		holo_brackets(_ink, card_rect.grow(lerpf(9., 0., arr_ease)),
				Color(arr_col, .88 * arr_fade), 13., false, 1.2, false)
		# Beat 3c: 1px top-rail specular lock sweep + merge-ready champagne-cyan dual-bracket sync pulse.
		if _req_arrive_t > .48:
			var lock_u := clampf((_req_arrive_t - .48) / .48, 0., 1.)
			var top_rail := Rect2(16., 1., FACE.x - 24., 10.)
			eve_probe_swipe(_ink, top_rail, lock_u, GOLD if merge else HOLO_ICE, true, false)
		if _merge_sync > .01:
			var ms_ease := 1. - pow(1. - clampf(1. - _merge_sync, 0., 1.), 3.)
			holo_brackets(_ink, card_rect.grow(lerpf(2., 7., ms_ease)),
					Color(GOLD.lerp(HOLO_ICE, .30), .84 * _merge_sync), 15., false, 1.25, false)
			var sync_span := (FACE.x - 34.) * ms_ease
			var scx := FACE.x * .5 + 2.
			_ink.draw_line(Vector2(scx - sync_span * .5, NAMEPLATE_Y), Vector2(scx + sync_span * .5, NAMEPLATE_Y),
					Color(GOLD, .82 * _merge_sync), 1.2, false)
	if eff_boot <= .001:
		return
	var vis_alpha := clampf(1. - _extract_blank, 0., 1.)
	# Wavefront-synchronized typography slicing (matches GPU materialize / shutdown / dissolve planes).
	var hdr_a := vis_alpha
	var ttl_a := vis_alpha
	var eff_a := vis_alpha
	var hdr_flash := 0.
	var ttl_flash := 0.
	var eff_flash := 0.
	if eff_boot < .999:
		var boot_front := lerpf(-.06, 1.08, smoothstep(.04, .96, eff_boot))
		var yh := .92 if _boot_dir == 1 else .08
		var yt := .23 if _boot_dir == 1 else .77
		var ye := .12 if _boot_dir == 1 else .88
		hdr_a *= 1. - smoothstep(boot_front - .05, boot_front + .01, yh)
		ttl_a *= 1. - smoothstep(boot_front - .06, boot_front + .01, yt)
		eff_a *= 1. - smoothstep(boot_front - .06, boot_front + .01, ye)
		hdr_flash = maxf(hdr_flash, exp(-pow((yh - boot_front) / .055, 2.)))
		ttl_flash = maxf(ttl_flash, exp(-pow((yt - boot_front) / .055, 2.)))
		eff_flash = maxf(eff_flash, exp(-pow((ye - boot_front) / .055, 2.)))
	if _shutdown > .001:
		var deindex_y := lerpf(1.05, -.08, smoothstep(0., .88, _shutdown))
		var louver_fade := 1. - smoothstep(.10, .74, _shutdown)
		hdr_a *= louver_fade * (1. - smoothstep(deindex_y - .05, deindex_y + .01, .08))
		ttl_a *= louver_fade * (1. - smoothstep(deindex_y - .05, deindex_y + .01, .77))
		eff_a *= louver_fade * (1. - smoothstep(deindex_y - .05, deindex_y + .01, .88))
	if _dissolve > .001:
		if _dissolve_mode == 1 or _dissolve_mode == 2:
			# Top-to-bottom salvage kerf (mode 1) or shop requisition extraction wipe (mode 2).
			var end_s := .92 if _dissolve_mode == 1 else .93
			var cut_y := lerpf(-.04, 1.06, smoothstep(0., end_s, _dissolve))
			hdr_a *= smoothstep(cut_y - .01, cut_y + .05, .08)
			ttl_a *= smoothstep(cut_y - .01, cut_y + .05, .77)
			eff_a *= smoothstep(cut_y - .01, cut_y + .05, .88)
			hdr_flash = exp(-pow((.08 - cut_y) / .048, 2.))
			ttl_flash = exp(-pow((.77 - cut_y) / .048, 2.))
			eff_flash = exp(-pow((.88 - cut_y) / .048, 2.))
		else:
			# V8 Zero-dead-zone bottom-to-top deploy laser curtain: effect & title slice off immediately from frame 1!
			var front_y := lerpf(1.01, -.14, smoothstep(0., .88, _dissolve))
			hdr_a *= 1. - smoothstep(front_y - .05, front_y + .01, .08)
			ttl_a *= 1. - smoothstep(front_y - .05, front_y + .01, .77)
			eff_a *= 1. - smoothstep(front_y - .05, front_y + .01, .88)
			hdr_flash = exp(-pow((.08 - front_y) / .048, 2.))
			ttl_flash = exp(-pow((.77 - front_y) / .048, 2.))
			eff_flash = exp(-pow((.88 - front_y) / .048, 2.))
	if _tuck > 0.:
		var detail := 1. - smoothstep(.10, .63, _tuck) * (1. - lift)
		ttl_a *= detail
		eff_a *= detail
	var scan_hi := Color(1.0, 0.76, 0.34) if (_dissolve > .001 and _dissolve_mode == 1) else HOLO_ICE
	var layout := _layout(strip)
	if in_hand and not strip and z_index == 0 and _header_right < TITLE_RIGHT:
		layout = _exposed_layout(layout)
	# Reveal the full effect block when hovering, pressing, or dragging a hand card.
	if in_hand and not _snapshot:
		eff_a *= smoothstep(.10, .65, maxf(lift, maxf(_pressure, _carry)))
	if _covered_left > 0.:
		hdr_a *= _clearance(layout.tier.position.x)
		eff_a *= _clearance(22.)
	if hdr_a > .01:
		_header(layout, strip, hdr_a, scan_hi, hdr_flash, frost_k)
	var live_dock_lift := dock_lift * (1. - lift) if in_hand else dock_lift
	if live_dock_lift > 0.:
		_ink.draw_set_transform(Vector2.UP * live_dock_lift)
	if ttl_a > .01:
		_title(layout, strip, ttl_a, ttl_flash, frost_k)
	if eff_a > .01:
		_effect(layout, strip, eff_a, scan_hi, eff_flash, frost_k)
	if live_dock_lift > 0.:
		_ink.draw_set_transform(Vector2.ZERO)
	var booting := eff_boot < .999 and _dissolve < .05 and _shutdown < .05
	if booting and not strip:
		var boot_norm := lerpf(-.06, 1.08, smoothstep(.04, .96, eff_boot))
		var boot_y := (1. - boot_norm if _boot_dir == 1 else boot_norm) * card_rect.size.y
		if boot_y >= -2. and boot_y <= card_rect.end.y + 2.:
			var kn_a := sin(PI * clampf((eff_boot - .02) / .96, 0., 1.)) * .84
			var kn_col := GOLD.lerp(HOLO_ICE, .55) if (_boot_dir == 1 and merge) else ACCENT.lerp(HOLO_ICE, .55)
			_ink.draw_line(Vector2(-5., boot_y), Vector2(FACE.x + 5., boot_y), Color(kn_col, kn_a), 1.15, false)
			var tick_dy := 2.5 if _boot_dir == 1 else -2.5
			_ink.draw_line(Vector2(-7., boot_y + tick_dy), Vector2(-2., boot_y + tick_dy), Color(HOLO_ICE, kn_a * .72), 1.0, false)
			_ink.draw_line(Vector2(FACE.x + 2., boot_y + tick_dy), Vector2(FACE.x + 7., boot_y + tick_dy), Color(HOLO_ICE, kn_a * .72), 1.0, false)
		if eff_boot > .10:
			var u_settle := smoothstep(.10, 1., eff_boot)
			_fading_brackets(card_rect.grow(lerpf(5., 0., u_settle)), ACCENT.lerp(tick_col, u_settle), sin(PI * u_settle) * .64, 10., 1.0)
	if _req_lock > .01 and not strip:
		var lk_ease := 1. - pow(1. - clampf(_req_lock, 0., 1.), 3.)
		var lk_col := GOLD.lerp(HOLO_ICE, .45) if (elite or merge) else ACCENT.lerp(HOLO_ICE, .55)
		var lk_fade := 1. - smoothstep(.35, 1., _dissolve)
		holo_brackets(_ink, card_rect.grow(lerpf(8., 0., lk_ease)), Color(lk_col, .94 * lk_fade), 14., false, 1.25, false)
	if _shutdown > .01 and not strip:
		var de_y := clampf(lerpf(1.05, -.08, smoothstep(0., .88, _shutdown)), 0., 1.) * card_rect.size.y
		if de_y > 14.:
			var sh_rect := Rect2(Vector2.ZERO, Vector2(lerpf(FACE.x, 14.5, smoothstep(.08, .88, _shutdown)), de_y))
			_fading_brackets(sh_rect, ACCENT.lerp(SILVER_TICK, .4), (1. - _shutdown) * .68, minf(9., de_y * .35), 1.0)
	# The lock travels above the rail during the freeze, outside the printed face.
	if frost_k > .02 and not strip and _shutdown < .35 and _dissolve < .10:
		if frost_k < 1.:
			var pulse := sin(PI * frost_k)
			SC_ICONS.draw_t2(_ink, Rect2(100., -32., 24., 24.), &"lock", Color(HOLO_ICE, pulse))
		_fading_brackets(card_rect.grow(lerpf(3., 0., frost_k)), Color(0.46, 0.68, 0.84), .68 * frost_k, 10., 1.0)
	if _dissolve > .01 and _dissolve < .98:
		_draw_deconstruct_vectors(card_rect, tick_col, scan_hi)
	if _glitch_active and _dissolve < .5 and _shutdown < .5 and not strip:
		_draw_mirror_glitch(card_rect, vis_alpha)
	if not auction and _celebrating and _burst < 1.:
		_promotion_latch()


## 威洛普复制舰船牌的“数据故障”边框：青/品红错位角标 + 边缘撕裂条，
## 只画在卡框与边沿，不遮挡船名与效果文字。
func _draw_mirror_glitch(card_rect: Rect2, alpha: float) -> void:
	var seed_f := float(hash(str(ship.get("id", ""))) % 9973)
	var t := _glitch_t
	var tick := int(t * 11.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(seed_f) * 131 + tick * 7919
	var flick := .82 + .18 * sin(t * 9.0 + seed_f * .17)
	var a := clampf(alpha * flick, 0., 1.)
	if a <= .01:
		return
	var cyan := Color(.22, 1.0, .94, .82 * a)
	var magenta := Color(1.0, .22, .72, .78 * a)
	var ice := Color(.82, .97, 1.0, .62 * a)
	var warm := Color(1.0, .72, .24, .66 * a)
	var rect := card_rect.grow(3.0)
	_glitch_corners(rect, cyan, Vector2(-1.8, -.7), 12.0, 1.35)
	_glitch_corners(rect, magenta, Vector2(1.8, .7), 12.0, 1.35)
	_glitch_corners(rect, ice, Vector2.ZERO, 9.0, 1.0)
	# Faint chromatic split outline around the whole card (the eye reads it as a broken frame).
	_ink.draw_rect(Rect2(rect.position + Vector2(-1.7, 0.), rect.size), Color(cyan.r, cyan.g, cyan.b, .34 * a), false, 1.0)
	_ink.draw_rect(Rect2(rect.position + Vector2(1.7, 0.), rect.size), Color(magenta.r, magenta.g, magenta.b, .32 * a), false, 1.0)
	# Offset edge slices kept on the outer margins so the card text stays readable.
	for i in 8:
		var col: Color = cyan if i % 4 == 0 else (magenta if i % 4 == 1 else (ice if i % 4 == 2 else warm))
		var edge: int = rng.randi_range(0, 3)
		var length: float = rng.randf_range(10.0, 34.0)
		var thick: float = rng.randf_range(1.0, 2.4)
		var span: float = (rect.size.x if edge < 2 else rect.size.y) - 28.0
		var along: float = rng.randf_range(0.0, maxf(1.0, span))
		if edge == 0:
			_ink.draw_rect(Rect2(rect.position.x + along, rect.position.y + rng.randf_range(-1.5, 1.0), length, thick), col, true)
		elif edge == 1:
			_ink.draw_rect(Rect2(rect.position.x + along, rect.end.y + rng.randf_range(-1.0, 1.5), length, thick), col, true)
		elif edge == 2:
			_ink.draw_rect(Rect2(rect.position.x + rng.randf_range(-1.5, 1.0), rect.position.y + along, thick, length), col, true)
		else:
			_ink.draw_rect(Rect2(rect.end.x + rng.randf_range(-1.0, 1.5), rect.position.y + along, thick, length), col, true)
	for corner in [Vector2(rect.position.x - 2.0, rect.position.y + 18.0), Vector2(rect.end.x - 5.0, rect.position.y + 22.0),
			Vector2(rect.position.x + 16.0, rect.end.y - 3.0), Vector2(rect.end.x - 26.0, rect.end.y - 3.0)]:
		_ink.draw_rect(Rect2(corner.x, corner.y, rng.randf_range(5.0, 11.0), 1.4), warm if rng.randf() < .35 else cyan, true)
		_ink.draw_rect(Rect2(corner.x + rng.randf_range(-2.0, 2.0), corner.y + 2.0, rng.randf_range(3.0, 7.0), 1.0), magenta, true)


func _glitch_corners(rect: Rect2, col: Color, off: Vector2, arm: float, width: float) -> void:
	var x0 := rect.position.x + off.x
	var y0 := rect.position.y + off.y
	var x1 := rect.end.x + off.x
	var y1 := rect.end.y + off.y
	for seg: Array in [
		[Vector2(x0, y0 + arm), Vector2(x0, y0), Vector2(x0 + arm, y0)],
		[Vector2(x1 - arm, y0), Vector2(x1, y0), Vector2(x1, y0 + arm)],
		[Vector2(x0, y1 - arm), Vector2(x0, y1), Vector2(x0 + arm, y1)],
		[Vector2(x1 - arm, y1), Vector2(x1, y1), Vector2(x1, y1 - arm)],
	]:
		_ink.draw_polyline(PackedVector2Array(seg), col, width, false)


# Delicate 1px non-glowing translucent optical corner ticks (ZERO outer echo ring, ZERO glowing corner dots).
func _fading_brackets(rect: Rect2, ink: Color, alpha: float, arm := 9., weight := 1.0) -> void:
	var a := clampf(alpha, 0., 1.)
	if a <= .01:
		return
	var x0 := rect.position.x
	var y0 := rect.position.y
	var x1 := rect.end.x
	var y1 := rect.end.y
	var c_main := Color(ink.r, ink.g, ink.b, .80 * a)
	var w := minf(weight, 1.05)
	for pts: PackedVector2Array in [
		PackedVector2Array([Vector2(x0, y0 + arm), Vector2(x0, y0), Vector2(x0 + arm, y0)]),
		PackedVector2Array([Vector2(x1 - arm, y0), Vector2(x1, y0), Vector2(x1, y0 + arm)]),
		PackedVector2Array([Vector2(x1, y1 - arm), Vector2(x1, y1), Vector2(x1 - arm, y1)]),
		PackedVector2Array([Vector2(x0 + arm, y1), Vector2(x0, y1), Vector2(x0, y1 - arm)]),
	]:
		_ink.draw_polyline(pts, c_main, w, false)


func _draw_deconstruct_vectors(card_rect: Rect2, tick_col: Color, scan_hi: Color) -> void:
	var d := clampf(_dissolve, 0., 1.)
	if _dissolve_mode == 1:
		# Industrial Salvage: top-to-bottom caliper clamp + white-hot tungsten thermal kerf ticks.
		var cut_y := lerpf(-.04, 1.08, smoothstep(0., .92, d)) * FACE.y
		if cut_y >= -4. and cut_y <= FACE.y + 4.:
			var beam_a := sin(PI * clampf((d - .01) / .95, 0., 1.)) * .90
			var kerf_amber := Color(0.94, 0.54, 0.14, beam_a * .85)
			var kerf_core := Color(1.0, 0.90, 0.62, beam_a)
			_ink.draw_line(Vector2(-12., cut_y), Vector2(FACE.x + 12., cut_y), kerf_amber, 2.2, false)
			_ink.draw_line(Vector2(-10., cut_y), Vector2(FACE.x + 10., cut_y), kerf_core, 1.15, false)
			_ink.draw_line(Vector2(-14., cut_y - 3.5), Vector2(-4., cut_y - 3.5), kerf_amber, 1.0, false)
			_ink.draw_line(Vector2(FACE.x + 4., cut_y - 3.5), Vector2(FACE.x + 14., cut_y - 3.5), kerf_amber, 1.0, false)
		var rem_rect := Rect2(Vector2(0., clampf(cut_y, 0., FACE.y)), Vector2(FACE.x, maxf(0., FACE.y - clampf(cut_y, 0., FACE.y))))
		if rem_rect.size.y > 14.:
			_fading_brackets(rem_rect, scan_hi, (1. - d) * .76, minf(10., rem_rect.size.y * .35), 1.0)
	elif _dissolve_mode == 2:
		# V10 Shop Requisition Extraction: descending cold-cyan optical caliper bar + collapsing lower berth brackets.
		var cut_y := lerpf(-.04, 1.06, smoothstep(0., .93, d)) * card_rect.size.y
		if cut_y >= -4. and cut_y <= card_rect.end.y + 4.:
			var beam_a := sin(PI * clampf((d - .01) / .96, 0., 1.)) * .94
			var ext_cyan := Color(ACCENT.lerp(tick_col, .35), beam_a * .86)
			var ext_ice := Color(HOLO_ICE, beam_a)
			_ink.draw_line(Vector2(-10., cut_y), Vector2(FACE.x + 10., cut_y), ext_cyan, 2.2, false)
			_ink.draw_line(Vector2(-8., cut_y), Vector2(FACE.x + 8., cut_y), ext_ice, 1.2, false)
			for sx: float in [-10., FACE.x + 8.]:
				_ink.draw_rect(Rect2(sx, roundf(cut_y) - 4., 2., 8.), ext_ice)
		var clamp_top := clampf(cut_y, 0., card_rect.end.y)
		var rem_h := card_rect.end.y - clamp_top
		if rem_h > 14.:
			var rem_r := Rect2(Vector2(0., clamp_top), Vector2(FACE.x, rem_h))
			_fading_brackets(rem_r, ACCENT.lerp(HOLO_ICE, .5), (1. - d * .85) * .84, minf(11., rem_h * .35), 1.05)
	else:
		# V8 Zero-Dead-Zone Deploy Laser Curtain: shrinking tactical bounding calipers + ascending warp filaments.
		var front_y := lerpf(1.01, -.14, smoothstep(0., .88, d)) * FACE.y
		var clamp_y := clampf(front_y, 0., FACE.y)
		if clamp_y > 16.:
			var rem := Rect2(Vector2.ZERO, Vector2(FACE.x, clamp_y))
			_fading_brackets(rem, tick_col.lerp(scan_hi, .55), (1. - d * .82) * .78, minf(10., clamp_y * .35), 1.0)
		if front_y >= -8. and front_y <= FACE.y + 8.:
			var hor_a := sin(PI * clampf(d / .94, 0., 1.)) * .84
			_ink.draw_line(Vector2(12., front_y), Vector2(FACE.x - 3., front_y), Color(scan_hi, hor_a), 1.2, false)
			for i in 7:
				var h_seed := fposmod(sin(float(i) * 19.37 + float(hash(ship.get("id", "")) % 97)) * 43758.54, 1.)
				var fx_x := 26. + float(i) * 28. + (h_seed - .5) * 14.
				var lag := fposmod(d * 2.2 + h_seed, 1.)
				var fy0 := front_y - lag * (24. + 20. * h_seed)
				var flen := 8. + 12. * (1. - lag)
				var fa := hor_a * (1. - lag) * .76
				if fa > .03:
					_ink.draw_line(Vector2(fx_x, fy0), Vector2(fx_x, fy0 - flen), Color(scan_hi, fa), 1.0, false)
	_fading_brackets(card_rect.grow(lerpf(0., 5., smoothstep(0., .32, d))), tick_col, (1. - smoothstep(.12, .62, d)) * .46, 8., 1.0)


func _promotion_latch() -> void:
	# Keep the promotion flash on the frame and the nameplate, clear of the portrait.
	var t := clampf(_burst, 0., 1.)
	var ease_k := 1. - pow(1. - minf(1., t / .36), 3.)
	_fading_brackets(Rect2(Vector2.ZERO, FACE).grow(lerpf(10., 0., ease_k)), GOLD, (1. - t) * .90, 14., 1.35)
	var span := (FACE.x - 32.) * (1. - pow(1. - minf(1., t / .24), 4.))
	var cx := FACE.x * .5 + 2.
	_ink.draw_line(Vector2(cx - span * .5, NAMEPLATE_Y), Vector2(cx + span * .5, NAMEPLATE_Y), Color(GOLD, (1. - t) * .88), 1.35, false)


func _fit_type(font: Font, value: String, width: float, fs: int, height := INF) -> int:
	while fs > 8 and (font.get_height(fs) > height or font.get_string_size(value, LEFT, -1, fs).x > width):
		fs -= 1
	return fs


# Oversample rotated and enlarged type without scaling the drawing coordinates.
func _lettering(font: Font, x: float, y: float, width: float, value: String, fs: int,
		ink: Color, align := LEFT, etched := true) -> void:
	if value.is_empty() or ink.a <= .004:
		return
	var baseline := roundf(y + (font.get_ascent(fs) - font.get_descent(fs)) * .5)
	# 手机横屏商店卡整体放大 1.8× 时，字形按 2× 过采样栅格化再缩放，避免整张卡发虚。
	var sampling := 2. if in_hand or auction or fan != 0. or scale.x > 1.001 or scale.y > 1.001 else 0.
	if etched:
		var etch_drop := Color(ETCH_INK, .74 * ink.a)
		var etch_rim := Color(ETCH_INK, .68 * ink.a)
		_ink.draw_string(font, Vector2(x, baseline + 1.), value, align, width, fs, etch_drop,
				TextServer.JUSTIFICATION_NONE, TextServer.DIRECTION_AUTO, TextServer.ORIENTATION_HORIZONTAL, sampling)
		_ink.draw_string_outline(font, Vector2(x, baseline), value, align, width, fs, 1, etch_rim,
				TextServer.JUSTIFICATION_NONE, TextServer.DIRECTION_AUTO, TextServer.ORIENTATION_HORIZONTAL, sampling)
	_ink.draw_string(font, Vector2(x, baseline), value, align, width, fs, ink,
			TextServer.JUSTIFICATION_NONE, TextServer.DIRECTION_AUTO, TextServer.ORIENTATION_HORIZONTAL, sampling)


# Cache each of the two real print layouts until the ship or font scale changes.
# The strip includes the 11 px lost when adjacent cards part on hover.
func _layout(strip: bool) -> Dictionary:
	var fs := caption_size(strip)
	var variant_index := int(strip)
	var boxes: Dictionary = _layouts[variant_index]
	if not boxes.is_empty():
		return boxes
	var phone_shop := _phone_shop_face()
	var left := 18. if phone_shop else COPY_X
	var right := left + STRIP_W if strip else (216. if phone_shop else TITLE_RIGHT)
	var tag_h := 22. if phone_shop else PURPOSE_H
	var row_y := 222. if phone_shop else PURPOSE_Y - PURPOSE_H * .5
	var title_h := 34. if phone_shop else TITLE_H
	var title_y := HAND_NAMEPLATE_Y if in_hand else (row_y - title_h if phone_shop else row_y - TITLE_H)
	var available := right - left
	var font := hull_font()
	var title_fs := _fit_type(font, _designation, available, mini(25 if phone_shop else 20, FONT.s(20)), title_h)
	_title_sizes[variant_index] = title_fs
	var title_width := ceilf(font.get_string_size(_designation, LEFT, -1, title_fs).x)
	var first := Rect2(Vector2(left, row_y + tag_h), _caption_extent(_caption_runs[0], fs))
	var second := Rect2(Vector2(left, first.end.y), _caption_extent(_caption_runs[1], fs))
	var tag_width := 48. if _tag in ["指挥官", "锻造核心"] else 34.
	if phone_shop:
		tag_width = 56. if _tag in ["指挥官", "锻造核心"] else 40.
	if _tag == META.SAGE_GUARD_COPY.tag:
		tag_width = 90.
	# Keep empty legacy regions for clients that enumerate face_layout().
	boxes.assign({
		"level": Rect2(), "level_text": "", "temporary": Rect2(), "bonus_text": "",
		"milestones": MILESTONES, "notches": NOTCHES, "seal": Rect2(),
		"tier": Rect2(right - 56., 10., 56., 38.),
		"emblem": Rect2(left, 14., 30., 30.),
		"price": Rect2(), "code": Rect2(), "sockets": [],
		"art": STRIP_ART if strip else ART_FRAME,
		"merge": Rect2(), "module": Rect2(),
		"title": Rect2(left, title_y, title_width, title_h),
		"tag": Rect2(left, row_y, tag_width, tag_h),
		"line1": first, "line2": second,
	})
	return boxes


func face_layout(strip := false) -> Dictionary:
	var layout := _layout(strip).duplicate(true)
	layout.stasis = Rect2()
	return layout


# Keep numeric units and bracketed names intact. Measure the exact shaped
# prefix with its ellipsis, including the change of font at each number.
static func _short_caption(line: String, width: float, fs: int) -> Array:
	var fit := caption_runs("…")
	for token in _caption_token.search_all(line):
		var candidate := caption_runs(line.left(token.get_end()) + "…")
		if caption_width(candidate, fs) > width:
			break
		fit = candidate
	return fit


# Only the live print reflows. The public full face, strip, portrait and
# blueprint geometry remain fixed, as do the rest and lifted hit targets.
func _exposed_layout(full: Dictionary) -> Dictionary:
	if not _hand_layout.is_empty():
		return _hand_layout
	var boxes := full.duplicate(true)
	boxes.tier.position.x = maxf(boxes.emblem.end.x + 4., _header_right - 56.)
	var available := exposed_right - COPY_X
	var font := hull_font()
	var stacked := exposed_right < 196.
	var fs := maxi(12, _fit_type(font, _designation, available, mini(18 if stacked else 20, FONT.s(20)), TITLE_H))
	boxes.title.size.x = available
	boxes.title_fs = fs
	var budget := available - 2.
	boxes.line1.size.x = budget
	boxes.line2.size.x = budget
	fs = clampi(caption_size(), 10, 13 if stacked else 15)
	for runs in _caption_runs:
		while fs > 10 and caption_width(runs, fs) > budget:
			fs -= 1
	boxes.caption_fs = fs
	boxes.runs = _caption_runs.duplicate()
	for i in 2:
		if caption_width(_caption_runs[i], fs) > budget:
			boxes.runs[i] = _short_caption(_lines[i], budget, fs)
	_hand_layout = boxes
	return boxes


func _label(box: Rect2, text: String, px: int, ink: Color, font: Font, align := LEFT) -> void:
	var fs := _fit_type(font, text, box.size.x, FONT.s(px), box.size.y)
	_lettering(font, box.position.x, box.get_center().y, box.size.x, text, fs, ink, align)


func _header(layout: Dictionary, _strip: bool, alpha: float, scan_hi: Color,
		scan_flash: float, frost: float) -> void:
	var kind := _card_kind(ship)
	var emp_key: String = str(ship.get("empire", "caldari")) if kind == "ship" else kind
	if not METALS.has(emp_key):
		emp_key = "caldari"
	var tier := clampi(int(ship.get("tier", 1)) if kind == "ship" else int(ship.get("quality", 1)), 1, 5)
	var silver: Color = METALS[emp_key][1]
	var mark := CHAMPAGNE if _upgraded else silver.lerp(Color("cfd9e2"), .45)
	_ink.draw_texture_rect(_marks[emp_key], layout.emblem, false,
			_cryo_ink(Color(mark.lerp(scan_hi, scan_flash * .75), alpha), frost))
	var meter: Rect2 = layout.tier
	if sold_out:
		var left: float = layout.emblem.end.x + 6.
		var badge_box := Rect2(left, meter.position.y, meter.position.x - left - 6., meter.size.y)
		_ink.draw_rect(badge_box, Color("07121f", .96 * alpha))
		_label(badge_box, "已售罄", 18, Color(CHAMPAGNE, alpha), BOLD, CENTER)
	var rim := GOLD if tier >= 4 else HOLO_ICE
	var badge := chamfer_path(meter, 6.)
	if kind == "tactic":
		var right_tag: String = "%d费" % _effective_level
		if ship.get("is_effect_card", false) or str(ship.get("category", "")) == "effect":
			right_tag = ("%d阶" % clampi(int(ship.get("tier", 1)), 1, 6)) if (in_hand or auction) else ("%d币" % int(ship.get("cost", ship.get("buy_cost", 0))))
		_ink.draw_colored_polygon(badge, Color("07121f", .96 * alpha))
		badge.append(badge[0])
		_ink.draw_polyline(badge, Color(rim, .94 * alpha), 2., true)
		_label(meter.grow(-3.), right_tag, 24 if right_tag.length() >= 2 and not right_tag.ends_with("费") else 26, Color(rim.lerp(Color.WHITE, .48), alpha), BOLD, CENTER)
		return
	RANK_CREST.draw_centered(_ink, meter.get_center(), 36., tier, 5, true, false, alpha)


static func _diamond(canvas: CanvasItem, at: Vector2, ink: Color, a: float, radius: float) -> void:
	canvas.draw_colored_polygon(PackedVector2Array([
		at + Vector2.UP * radius, at + Vector2.RIGHT * radius,
		at + Vector2.DOWN * radius, at + Vector2.LEFT * radius,
	]), Color(ink, a))
	if ink == ROLE_INK[""] and radius >= 2.:
		canvas.draw_rect(Rect2(at - Vector2(.5, .5), Vector2.ONE), Color(HOLO_GLASS, a))


static func draw_socket(canvas: CanvasItem, at: Vector2, quality: int, a: float, radius := 1.75) -> void:
	_diamond(canvas, at, PIP_INK.get(quality, STEEL), a, radius)


static func draw_role_socket(canvas: CanvasItem, at: Vector2, item: Dictionary, a: float, radius := 2.5) -> void:
	_diamond(canvas, at, ROLE_INK[META.equipment_role(item)], a, radius)


func socket_colors() -> Array[Color]:
	var colors: Array[Color] = []
	for i in SOCKETS.size():
		var role := META.equipment_role(_sockets[i]) if i < _sockets.size() else ""
		colors.append(ROLE_INK[role])
	return colors


func milestone_colors() -> Array[Color]:
	var colors: Array[Color] = []
	for threshold in THRESHOLDS:
		var active := MILESTONE_PLATINUM if threshold == 100 else MILESTONE_ICE
		colors.append(active if _effective_level >= threshold else MILESTONE_LOCKED)
	return colors


# Retain the measurement API for card diagnostics without printing level metadata.
func level_size() -> int:
	var value := "Lv.%03d" % _effective_level
	if _temporary > 0:
		value += " +%d" % _temporary
	return _fit_type(_figures, value, LEVEL_WIDTH, FONT.s(PURPOSE_PX), PURPOSE_H)


# 星舰黑体（思源黑体 SC 2.005 子集，OFL 1.1）随包分发；Regular 作为缺字兜底，不再依赖系统字体。
static func hull_font() -> FontVariation:
	if _hull_font == null:
		_ensure_fonts()
		_hull_font = _font_header.duplicate()
		_hull_font.fallbacks = [REGULAR]
	return _hull_font


func _title(layout: Dictionary, strip: bool, alpha: float, scan_flash: float, frost: float) -> void:
	var name_ink := CHAMPAGNE if _upgraded else Color("f0f5fa")
	var base_ink := _cryo_ink(name_ink, frost)
	if scan_flash > .02:
		var flash_col := Color(1.0, 0.76, 0.38) if (_dissolve > .001 and _dissolve_mode == 1) else HOLO_ICE
		base_ink = base_ink.lerp(flash_col, clampf(scan_flash * .85, 0., 1.))
	var title: Rect2 = layout.title
	var face_font := hull_font()
	var fs: int = layout.get("title_fs", _title_sizes[int(strip)])
	var title_str := _designation
	if _decode_u < .999:
		title_str = sci_decode(title_str, _decode_u, int(hash(ship.id) % 97))
		fs = _fit_type(face_font, title_str, title.size.x, fs)
	var title_ink := Color(base_ink, base_ink.a * alpha * _clearance(title.position.x))
	var measured := face_font.get_string_size(title_str, LEFT, -1, fs).x
	if measured > title.size.x:
		# Preserve long upgraded names at the 12px floor.
		var live_dock_lift := dock_lift * (1. - lift) if in_hand else dock_lift
		_ink.draw_set_transform(title.position + Vector2.UP * live_dock_lift, 0., Vector2(title.size.x / measured, 1.))
		_lettering(face_font, 0., title.size.y * .5, -1., title_str, fs, title_ink)
		_ink.draw_set_transform(Vector2.UP * live_dock_lift)
	else:
		_lettering(face_font, title.position.x, title.get_center().y, title.size.x, title_str, fs, title_ink)


func _effect(layout: Dictionary, strip: bool, alpha: float, scan_hi: Color, scan_flash: float, frost: float) -> void:
	var tag_ink := KEYWORD_INK
	match ship.get("commander_tag", ""):
		"指挥官": tag_ink = HOLO_ICE
		"秘技": tag_ink = Color("b7bcff")
		"专属": tag_ink = CHAMPAGNE
	var tag := _cryo_ink(Color(tag_ink, alpha), frost)
	var label: Rect2 = layout.tag
	_ink.draw_rect(Rect2(label.position.x - 5., label.get_center().y - 5., 2., 10.), tag)
	_label(label, _tag, PURPOSE_PX, tag, _font_header)
	_draw_prose(layout, strip, alpha, scan_hi, scan_flash, frost)


func _draw_prose(layout: Dictionary, strip: bool, alpha: float, scan_hi: Color, scan_flash: float, frost: float) -> void:
	var body := _cryo_ink(Color("e4eff8" if affordable else "98abbd"), frost)
	var number := _cryo_ink(NUMBER_INK, frost)
	var keyword := _cryo_ink(EFFECT_INK, frost)
	if scan_flash > .02:
		body = body.lerp(scan_hi, scan_flash * .80)
	var fs: int = layout.get("caption_fs", caption_size(strip))
	var lines: Array = layout.get("runs", _caption_runs)
	for i in 2:
		var row: Rect2 = layout.line1 if i == 0 else layout.line2
		var opacity := alpha
		var pen := row.position.x
		for run: Array in lines[i]:
			var font: Font = _run_font(run)
			var kind := int(run[2]) if run.size() > 2 else (1 if run[1] else 0)
			var col := number if kind == 1 else (keyword if kind == 2 else body)
			_lettering(font, pen, row.get_center().y, -1., run[0], fs, Color(col, col.a * opacity))
			pen += font.get_string_size(run[0], LEFT, -1, fs).x
