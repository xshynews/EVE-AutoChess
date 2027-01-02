extends Control

## Shared Star Chess drawing units. Only the root surface is scaled.
const FONT := preload("res://scripts/ui/eve_font.gd")
const UI_SCALE := preload("res://scripts/ui/eve_ui_scale.gd")
const TOUCH := preload("res://scripts/mobile/eve_touch_ui.gd")
const TIER := preload("res://scripts/ui/eve_tier_icon.gd")
const UI_ICONS := preload("res://scripts/starchess/sc_icons.gd")
const REGULAR := preload("res://assets/fonts/XingjianSansSC-Regular.otf")
const BOLD := preload("res://assets/fonts/XingjianSansSC-Bold.otf")
const SKY := preload("res://assets/backgrounds/caldari-c07-menu-1920x1080.png")
# Fallback crops follow the playable roster until PaperDoll finishes baking.
const PILOTS := preload("res://scripts/starchess/pilots.webp")
const FACES := [preload("res://assets/portraits/头像_队长.png"), PILOTS,
		PILOTS, preload("res://assets/portraits/头像_玩家.png")]
const CROPS := [Rect2(137, 72, 180, 180), Rect2(531, 6, 222, 222),
		Rect2(277, 16, 224, 224), Rect2(62, 38, 354, 354)]
const FACTIONS := ["加达里", "盖伦特", "艾玛", "米玛塔尔"]
const BASE := Vector2(1920, 1080)
## 手机横屏 UI 放大档：桌面端恒 1.0，桌面一个像素都不动。
const MOBILE_UI_K := 1.3
const MOBILE_LAUNCH_K := 1.5
const MOBILE_SHOP_K := 1.8
const ACCENT := Color("68b5d6")
const HOLO_ICE := Color("eef5fa")
const HOLO_GLASS := Color("070c13")
const TEXT := Color("eef5fa")
const DIM := Color("8fa5b6")
const STEEL := Color("5a7388")
const EDGE := Color(0.72, 0.84, 0.93, 0.20)
const AMBER := Color("e2be78")
const RED := Color("df5460")
const SHADOW := Color("03060bb8")
const CENTER := HORIZONTAL_ALIGNMENT_CENTER
const RIGHT := HORIZONTAL_ALIGNMENT_RIGHT
const LEFT := HORIZONTAL_ALIGNMENT_LEFT
const TINTS := [Color("9cb0be"), Color("72a398"), Color("789db8"), Color("988cb5"), Color("cfb37c")]
const SIGNALS := [Color("7aa6be"), Color("70a894"), Color("cfb37c"), Color("c27264"), Color("9686b5"), Color("b57b90")]
const STAGGER := .042
const SCI_TEXT_SHADER := preload("res://scripts/ui/eve_sci_text.gdshader")
const ETCH_INK := Color(0.012, 0.024, 0.042, 1.0)
const TELEMETRY_GLYPHS := "01//—▪"
static var _thumbnails := {}
static var commander_portraits: Array[Texture2D] = [null, null, null, null]
static var _portraits_checked := false
static var _radial: GradientTexture2D
static var _ruler: GradientTexture1D
static var _font_display: FontVariation
static var _font_header: FontVariation
static var _font_body: FontVariation
static var _font_meta: FontVariation
static var _figures: FontVariation

var reveal := 1.
var phase_clock := false
var lift := 0.:
	set(value):
		lift = value
		queue_redraw()
var _home := Vector2.INF
var _slide: Tween
var _hover_motion: Tween


static func mobile_ui_k() -> float:
	return MOBILE_UI_K if UI_SCALE.is_mobile() else 1.0


static func _ensure_fonts() -> void:
	if _figures:
		return
	_font_display = FontVariation.new()
	_font_display.base_font = BOLD
	_font_display.variation_transform = Transform2D(Vector2(0.93, 0.0), Vector2(0.0, 1.0), Vector2.ZERO)
	_font_display.spacing_glyph = 2
	_font_display.opentype_features = {"tnum": 1}

	_font_header = FontVariation.new()
	_font_header.base_font = BOLD
	_font_header.variation_transform = Transform2D(Vector2(0.96, 0.0), Vector2(0.0, 1.0), Vector2.ZERO)
	_font_header.spacing_glyph = 1
	_font_header.opentype_features = {"tnum": 1}

	_font_body = FontVariation.new()
	_font_body.base_font = REGULAR
	_font_body.variation_embolden = -0.05
	_font_body.opentype_features = {"tnum": 1}

	_font_meta = FontVariation.new()
	_font_meta.base_font = REGULAR
	_font_meta.spacing_glyph = 1
	_font_meta.opentype_features = {"tnum": 1, "kern": 0}

	_figures = FontVariation.new()
	_figures.base_font = BOLD
	_figures.opentype_features = {"tnum": 1, "kern": 0}
	_figures.spacing_glyph = 1

	Tip._header_font = _font_header
	Tip._body_font = _font_body


static func _ensure_cached_portraits() -> void:
	if _portraits_checked or DisplayServer.get_name() == "headless":
		return
	_portraits_checked = true
	for i in commander_portraits.size():
		if commander_portraits[i] != null:
			continue
		var p := "user://sc_cmd_portrait_v10_%d.png" % i
		if FileAccess.file_exists(p):
			var img := Image.load_from_file(ProjectSettings.globalize_path(p))
			if img != null and not img.is_empty():
				img.generate_mipmaps()
				commander_portraits[i] = ImageTexture.create_from_image(img)


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_LINEAR
	_ensure_fonts()
	_ensure_cached_portraits()
	if not _ruler:
		_ruler = GradientTexture1D.new()
		_ruler.gradient = Gradient.new()
		_ruler.gradient.offsets = PackedFloat32Array([0., .17, .83, 1.])
		_ruler.gradient.colors = PackedColorArray([Color.TRANSPARENT, Color.WHITE, Color.WHITE, Color.TRANSPARENT])
		_radial = GradientTexture2D.new()
		_radial.width = 256
		_radial.height = 256
		_radial.fill = GradientTexture2D.FILL_RADIAL
		_radial.fill_from = Vector2(.5, .5)
		_radial.fill_to = Vector2(1, .5)
		_radial.gradient = Gradient.new()
		_radial.gradient.offsets = PackedFloat32Array([0., .28, .65, 1.])
		_radial.gradient.colors = PackedColorArray([Color.WHITE, Color(1,1,1,.8), Color(1,1,1,.23), Color.TRANSPARENT])


## Keep one rest position across interrupted/reversed transitions. Input locks
## immediately on exit, visibility changes only at the transparent endpoint.
func slide(on: bool, travel: Vector2, delay := 0., duration := .26, restart := false) -> void:
	if _home == Vector2.INF:
		_home = position
		if on:
			reveal = 0.
	if _slide:
		_slide.kill()
	if restart:
		reveal = 0.
	mouse_behavior_recursive = MOUSE_BEHAVIOR_INHERITED if on else MOUSE_BEHAVIOR_DISABLED
	focus_behavior_recursive = FOCUS_BEHAVIOR_INHERITED if on else FOCUS_BEHAVIOR_DISABLED
	if on:
		_place(reveal, travel)
		show()
	_slide = create_tween().set_trans(Tween.TRANS_CUBIC if on else Tween.TRANS_SINE)
	_slide.set_ease(Tween.EASE_OUT if on else Tween.EASE_IN_OUT)
	_slide.tween_method(_place.bind(travel), reveal, 1. if on else 0., duration).set_delay(delay)
	if not on:
		_slide.tween_callback(hide)


func _place(t: float, travel: Vector2) -> void:
	reveal = t
	position = _home + travel * (1. - t)
	modulate.a = smoothstep(0., .84, t)
	queue_redraw()


func hover_lift(on: bool) -> void:
	if _hover_motion:
		_hover_motion.kill()
	_hover_motion = create_tween().set_ease(Tween.EASE_OUT)
	_hover_motion.set_trans(Tween.TRANS_EXPO if on else Tween.TRANS_CUBIC)
	_hover_motion.tween_property(self, "lift", 1. if on else 0., .18 if on else .14)


# Native controls keep their names, paths and individual disabled states.
# A group only owns the common translation, opacity and input gate.
class DockGroup:
	var _homes := {}
	var _motion: Tween
	var _shown := false
	var _distance: float
	var offset := Vector2.ZERO
	var alpha := 0.

	func _init(controls: Array, distance: float) -> void:
		_distance = distance
		for control: Control in controls:
			_homes[control] = control.position
			control.hide()
		_pose(0.)

	func set_home(control: Control, at: Vector2) -> void:
		_homes[control] = at
		control.position = at + offset

	func present(host: Control, on: bool) -> void:
		if _shown == on:
			return
		_shown = on
		if _motion:
			_motion.kill()
		if not on and alpha == 0.:
			_hide()
			return
		for control: Control in _homes:
			control.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED if on else Control.MOUSE_BEHAVIOR_DISABLED
			control.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED if on else Control.FOCUS_BEHAVIOR_DISABLED
			if on:
				control.show()
		_motion = host.create_tween().set_trans(Tween.TRANS_EXPO if on else Tween.TRANS_CUBIC).set_ease(
				Tween.EASE_OUT if on else Tween.EASE_IN)
		_motion.tween_method(_pose, alpha, float(on), .30 if on else .24)
		if not on:
			_motion.tween_callback(_hide)

	func _pose(t: float) -> void:
		alpha = t
		var smooth_a := smoothstep(0., 1., t)
		offset = Vector2.DOWN * (_distance * .32) * (1. - smooth_a)
		for control: Control in _homes:
			control.position = _homes[control] + offset
			control.modulate.a = smooth_a

	func _hide() -> void:
		for control: Control in _homes:
			control.hide()


func glow(_p: Vector2, _radii: Vector2, _ink: Color) -> void:
	# Zero-glow matte industrial discipline: completely eliminate radial halo blobs across all UI surfaces.
	return


## Build an inset arc at each corner, including texture coordinates on portraits.
static func rounded_path(rect: Rect2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var inset := rect.grow(-radius)
	var corners := [inset.position, Vector2(inset.end.x, inset.position.y),
			inset.end, Vector2(inset.position.x, inset.end.y)]
	for i in 4:
		for j in 7:
			points.append(corners[i] + Vector2.from_angle(PI + (i + j/6.)*PI*.5)*radius)
	return points


static func panel(canvas: CanvasItem, rect: Rect2, fill: Color, edge: Color,
		radius := 0, border := 1) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(border)
	style.set_corner_radius_all(0)
	canvas.draw_style_box(style, rect)


static func chamfer_path(rect: Rect2, cut: float) -> PackedVector2Array:
	var c := minf(cut, minf(rect.size.x, rect.size.y) * .45)
	var x0 := rect.position.x
	var y0 := rect.position.y
	var x1 := rect.end.x
	var y1 := rect.end.y
	return PackedVector2Array([
		Vector2(x0 + c, y0), Vector2(x1 - c, y0),
		Vector2(x1, y0 + c), Vector2(x1, y1 - c),
		Vector2(x1 - c, y1), Vector2(x0 + c, y1),
		Vector2(x0, y1 - c), Vector2(x0, y0 + c),
	])


static func holo_glass(canvas: CanvasItem, rect: Rect2, ink := ACCENT,
		fill_alpha := .32, cut := 5., echo := false, border_alpha := .42) -> void:
	# EVE Photon UI WindowUnderlay: sheer dark smoked glass + crisp 1px chamfered rim + optional top SelectionIndicatorLine.
	var poly := chamfer_path(rect, cut)
	var body_a := clampf(fill_alpha, 0.0, 0.50)
	if body_a > .005:
		canvas.draw_colored_polygon(poly, Color(HOLO_GLASS, body_a))
	var loop := poly.duplicate()
	loop.append(poly[0])
	var etched := Color(0.76, 0.87, 0.95, 1.0).lerp(Color(ink.r, ink.g, ink.b, 1.0), .48)
	canvas.draw_polyline(loop, Color(etched, clampf(border_alpha * .52, .12, .56)), 1.0, true)
	if echo and rect.size.x > 24.:
		var c := minf(cut, minf(rect.size.x, rect.size.y) * .45)
		var x0 := rect.position.x + c
		var x1 := rect.end.x - c
		var y0 := rect.position.y + .5
		var line_a := clampf(border_alpha * .82, .24, .88)
		canvas.draw_line(Vector2(x0, y0), Vector2(x1, y0), Color(ink.lerp(HOLO_ICE, .35), line_a), 1.15, false)
		var cap := minf(8., (x1 - x0) * .22)
		if cap > 2.:
			var cap_c := Color(HOLO_ICE, minf(.94, line_a * 1.15))
			canvas.draw_line(Vector2(x0, y0), Vector2(x0 + cap, y0), cap_c, 1.4, false)
			canvas.draw_line(Vector2(x1 - cap, y0), Vector2(x1, y0), cap_c, 1.4, false)


## EVE CarbonUI _BlinkIn / HudActionIndication::Blink digital multi-tick ignition curve (zero fuzzy glow).
static func eve_blink_alpha(t: float, ticks := 2) -> float:
	var u := clampf(t, 0., 1.)
	if u >= .999:
		return 1.
	var gate := .36
	if u < gate:
		var local := u / gate
		var wave := .5 - .5 * cos(local * PI * float(ticks * 2 - 1))
		return clampf(lerpf(.12, .96, wave), 0., 1.)
	return lerpf(.78, 1., smoothstep(gate, 1., u))


## EVE Photon WindowUnderlay dotBG: subtle 1px technical micro-dot matrix on active headers/panels.
static func eve_dot_matrix(canvas: CanvasItem, rect: Rect2, alpha := .06, ink := HOLO_ICE, step_px := 14.) -> void:
	if alpha <= .004 or rect.size.x < step_px or rect.size.y < step_px:
		return
	var c := Color(ink, clampf(alpha, 0., .16))
	var y := rect.position.y + step_px * .5
	var max_rows := mini(36, int(rect.size.y / step_px))
	var max_cols := mini(72, int(rect.size.x / step_px))
	for _ry in max_rows:
		var x := rect.position.x + step_px * .5
		for _cx in max_cols:
			canvas.draw_rect(Rect2(x, y, 1.2, 1.2), c, true)
			x += step_px
		y += step_px


## EVE Photon / SKINR SelectionIndicatorLine + 8px corner caps + 42x2px bottom highlight notch.
static func eve_selection_line(canvas: CanvasItem, rect: Rect2, progress: float,
		ink := ACCENT, cut := 5., bottom_notch := true) -> void:
	var p := clampf(progress, 0., 1.)
	if p <= .005 or rect.size.x <= 12.:
		return
	# Overshot3 snap feel: slight crisp expansion then lock.
	var over := 1. + .08 * sin(PI * p) * (1. - p)
	var c := minf(cut, minf(rect.size.x, rect.size.y) * .45)
	var full_half := maxf(2., (rect.size.x - c * 2.) * .5)
	var half_span := minf(full_half, full_half * p * over)
	var cx := rect.get_center().x
	var y0 := rect.position.y + .5
	var x0 := cx - half_span
	var x1 := cx + half_span
	var line_col := Color(ink.lerp(HOLO_ICE, .30), .82 * p)
	canvas.draw_line(Vector2(x0, y0), Vector2(x1, y0), line_col, 1.25, false)
	var cap := minf(8., half_span * .45)
	if cap > 1.5:
		var cap_col := Color(HOLO_ICE, .92 * p)
		canvas.draw_line(Vector2(x0, y0), Vector2(x0 + cap, y0), cap_col, 1.6, false)
		canvas.draw_line(Vector2(x1 - cap, y0), Vector2(x1, y0), cap_col, 1.6, false)
	if bottom_notch:
		var nw := minf(22., rect.size.x * .18) * p
		var yb := rect.end.y - 1.5
		canvas.draw_rect(Rect2(cx - nw, yb, nw * 2., 1.6), Color(ink.lerp(HOLO_ICE, .25), .78 * p), true)


## EVE ProbeSwipeAnimator (NativeProbeSwipeAnimator.inl): asymmetric razor gradient curtain + 1px laser knife-edge.
static func eve_probe_swipe(canvas: CanvasItem, rect: Rect2, progress: float,
		ink := ACCENT, horizontal := true, reverse := false) -> void:
	var p := clampf(progress, 0., 1.)
	if p <= .004 or p >= .996 or rect.size.x <= 2. or rect.size.y <= 2.:
		return
	var env := sin(PI * p)
	var wake_col := Color(ink.lerp(HOLO_ICE, .22), .16 * env)
	var zero_col := Color(ink.r, ink.g, ink.b, 0.0)
	var knife_col := Color(ink.lerp(HOLO_ICE, .68), .90 * env)
	var tick_col := Color(HOLO_ICE, .95 * env)
	if horizontal:
		var u := (1. - p) if reverse else p
		var kx := lerpf(rect.position.x, rect.end.x, u)
		var tail_w := minf(56., rect.size.x * .28) * env
		var tx := minf(rect.end.x, kx + tail_w) if reverse else maxf(rect.position.x, kx - tail_w)
		if absf(kx - tx) > 1.:
			var pts := PackedVector2Array([
				Vector2(tx, rect.position.y + 1.), Vector2(kx, rect.position.y + 1.),
				Vector2(kx, rect.end.y - 1.), Vector2(tx, rect.end.y - 1.),
			])
			var cols := PackedColorArray([zero_col, wake_col, wake_col, zero_col])
			canvas.draw_polygon(pts, cols)
		canvas.draw_line(Vector2(kx, rect.position.y), Vector2(kx, rect.end.y), knife_col, 1.25, false)
		canvas.draw_line(Vector2(kx - 4., rect.position.y + .5), Vector2(kx + 4., rect.position.y + .5), tick_col, 1.4, false)
		canvas.draw_line(Vector2(kx - 4., rect.end.y - .5), Vector2(kx + 4., rect.end.y - .5), tick_col, 1.4, false)
	else:
		var u := (1. - p) if reverse else p
		var ky := lerpf(rect.position.y, rect.end.y, u)
		var tail_h := minf(44., rect.size.y * .28) * env
		var ty := minf(rect.end.y, ky + tail_h) if reverse else maxf(rect.position.y, ky - tail_h)
		if absf(ky - ty) > 1.:
			var pts := PackedVector2Array([
				Vector2(rect.position.x + 1., ty), Vector2(rect.end.x - 1., ty),
				Vector2(rect.end.x - 1., ky), Vector2(rect.position.x + 1., ky),
			])
			var cols := PackedColorArray([zero_col, zero_col, wake_col, wake_col])
			canvas.draw_polygon(pts, cols)
		canvas.draw_line(Vector2(rect.position.x, ky), Vector2(rect.end.x, ky), knife_col, 1.25, false)
		canvas.draw_line(Vector2(rect.position.x + .5, ky - 4.), Vector2(rect.position.x + .5, ky + 4.), tick_col, 1.4, false)
		canvas.draw_line(Vector2(rect.end.x - .5, ky - 4.), Vector2(rect.end.x - .5, ky + 4.), tick_col, 1.4, false)


## EVE Inflight TargetedIndicator / ActiveTargetIndicator (NativeBracketTargetIndicators.cpp):
## Converging/rotating 45-deg corner chevrons, dual semicircular timer arcs, and 1px cardinal crosshairs.
static func eve_target_lock(canvas: CanvasItem, center: Vector2, radius: float,
		lock_t: float, clock: float, ink := ACCENT, axis_reach := 22.) -> void:
	var p := clampf(lock_t, 0., 1.)
	if p <= .005 or radius <= 3.:
		return
	var ease_p := 1. - pow(1. - p, 3.)
	var r := radius * lerpf(1.48, 1.0, ease_p)
	var base_a := clampf(ink.a, 0., 1.) * (.35 + .65 * ease_p)
	var col_main := Color(ink.lerp(HOLO_ICE, .28), .84 * base_a)
	var col_dim := Color(ink, .24 * base_a)
	# Outer whisper circle + dual opposing timer arcs.
	canvas.draw_arc(center, radius, 0., TAU, 40, Color(ink, .16 * base_a), 1.0, true)
	var arc_span := PI * .72 * ease_p
	if arc_span > .04:
		canvas.draw_arc(center, radius + 2.5, -PI * .5 - arc_span * .5, -PI * .5 + arc_span * .5, 20, col_main, 1.25, true)
		canvas.draw_arc(center, radius + 2.5, PI * .5 - arc_span * .5, PI * .5 + arc_span * .5, 20, col_main, 1.25, true)
	# 4 rotating/converging corner chevrons (spinCorners).
	var spin := (1. - ease_p) * .42 + (clock * .55 if p >= .98 else 0.)
	var arm := clampf(radius * .28, 4.5, 11.)
	for i in 4:
		var ang := spin + PI * .25 + float(i) * PI * .5
		var dir := Vector2.from_angle(ang)
		var tang := Vector2(-dir.y, dir.x)
		var tip := center + dir * r
		var p_a := tip + dir * arm * .55 + tang * arm * .72
		var p_b := tip + dir * arm * .55 - tang * arm * .72
		canvas.draw_polyline(PackedVector2Array([p_a, tip, p_b]), col_main, 1.35, true)
	# 1px cardinal axis crosshair lines outside the lock ring.
	if axis_reach > 2.:
		var g0 := radius + 5.
		var g1 := g0 + axis_reach * ease_p
		for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			canvas.draw_line(center + d * g0, center + d * g1, col_dim, 1.0, false)


static func holo_brackets(canvas: CanvasItem, rect: Rect2, ink := ACCENT,
		arm := 16., echo := true, weight := 1.4, full_sides := false) -> void:
	var x0 := rect.position.x
	var y0 := rect.position.y
	var x1 := rect.end.x
	var y1 := rect.end.y
	var base_a := clampf(ink.a, 0., 1.)
	var c_main := Color(ink.r, ink.g, ink.b, .64 * base_a)
	var c_echo := Color(ink.r, ink.g, ink.b, .16 * base_a)
	var w := minf(weight, 1.35)
	if full_sides:
		var left_pts := PackedVector2Array([Vector2(x0 + arm, y0), Vector2(x0, y0), Vector2(x0, y1), Vector2(x0 + arm, y1)])
		var right_pts := PackedVector2Array([Vector2(x1 - arm, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x1 - arm, y1)])
		canvas.draw_polyline(left_pts, c_main, w, true)
		canvas.draw_polyline(right_pts, c_main, w, true)
		if echo:
			var e := 3.5
			canvas.draw_polyline(PackedVector2Array([Vector2(x0 + arm * .7, y0 - e), Vector2(x0 - e, y0 - e),
					Vector2(x0 - e, y1 + e), Vector2(x0 + arm * .7, y1 + e)]), c_echo, 1., true)
			canvas.draw_polyline(PackedVector2Array([Vector2(x1 - arm * .7, y0 - e), Vector2(x1 + e, y0 - e),
					Vector2(x1 + e, y1 + e), Vector2(x1 - arm * .7, y1 + e)]), c_echo, 1., true)
	else:
		var corners := [
			PackedVector2Array([Vector2(x0, y0 + arm), Vector2(x0, y0), Vector2(x0 + arm, y0)]),
			PackedVector2Array([Vector2(x1 - arm, y0), Vector2(x1, y0), Vector2(x1, y0 + arm)]),
			PackedVector2Array([Vector2(x1, y1 - arm), Vector2(x1, y1), Vector2(x1 - arm, y1)]),
			PackedVector2Array([Vector2(x0 + arm, y1), Vector2(x0, y1), Vector2(x0, y1 - arm)]),
		]
		for pts in corners:
			canvas.draw_polyline(pts, c_main, w, true)


static func holo_light_pipe(canvas: CanvasItem, rect: Rect2, ink := ACCENT, _horizontal := false) -> void:
	# Matte anodized precision architectural bar — ZERO outer neon glow halo.
	canvas.draw_rect(rect, Color(ink, minf(.78, ink.a * .82)))


static func vernier_scale(canvas: CanvasItem, start: Vector2, axis: Vector2, length: float,
		step := 8., major := 5, ink := ACCENT, alpha := .32, tick_h := 4., normal_sign := 1.) -> void:
	var dir := axis.normalized()
	var n := Vector2(-dir.y, dir.x) * normal_sign
	var count := int(floorf(length / maxf(1., step)))
	for i in count + 1:
		var p := start + dir * (i * step)
		var is_major := (i % major) == 0
		var h := tick_h * (1.75 if is_major else 1.)
		canvas.draw_line(p, p + n * h, Color(HOLO_ICE if is_major else ink, alpha * (1.45 if is_major else 1.)),
				1.1 if is_major else .9, true)


## Zero-glow precision CAD vector drafting (Star Citizen MFD / Homeworld 3 technical line plotter).
## Draws a crisp 1px unblurred vector line with a flat 3px drafting cursor tick — ZERO radial fireball or bloom halo.
static func cad_polyline(canvas: CanvasItem, pts: PackedVector2Array, progress: float,
		ink := ACCENT, width := 1.1, closed := false, show_laser := true) -> void:
	var p := clampf(progress, 0., 1.)
	if p <= .001 or pts.size() < 2:
		return
	var poly := pts.duplicate()
	if closed and not poly[0].is_equal_approx(poly[poly.size() - 1]):
		poly.append(poly[0])
	var total := 0.
	for i in poly.size() - 1:
		total += poly[i].distance_to(poly[i + 1])
	if total <= .01:
		return
	var budget := total * p
	var out := PackedVector2Array([poly[0]])
	var tip := poly[0]
	for i in poly.size() - 1:
		var a := poly[i]
		var b := poly[i + 1]
		var seg := a.distance_to(b)
		if seg <= .001:
			continue
		if budget >= seg:
			out.append(b)
			tip = b
			budget -= seg
		else:
			tip = a + (b - a) * (budget / seg)
			out.append(tip)
			break
	var w := minf(width, 1.35)
	if out.size() >= 2:
		canvas.draw_polyline(out, Color(ink.r, ink.g, ink.b, minf(.78, ink.a * .82)), w, true)
	if show_laser and p < .992:
		# Flat unblurred 3x3 CAD drafting vertex cursor (zero fuzzy radial halo).
		var c_tick := Color(HOLO_ICE, minf(.85, ink.a))
		canvas.draw_rect(Rect2(tip - Vector2(1.5, 1.5), Vector2(3., 3.)), c_tick, true)


## Dual-head symmetric CAD chamfered frame plotter (matte unblurred 1px engineering drafting).
static func cad_chamfer_rect(canvas: CanvasItem, rect: Rect2, cut: float, progress: float,
		ink := ACCENT, width := 1.1, dual_head := true) -> void:
	var p := clampf(progress, 0., 1.)
	if p <= .001:
		return
	var c := chamfer_path(rect, cut)
	if not dual_head or p >= .999:
		cad_polyline(canvas, c, p, ink, width, true, p < .995)
		return
	var half_a := PackedVector2Array([c[0], c[1], c[2], c[3], c[4]])
	var half_b := PackedVector2Array([c[4], c[5], c[6], c[7], c[0]])
	cad_polyline(canvas, half_a, p, ink, width, false, true)
	cad_polyline(canvas, half_b, p, ink, width, false, true)


## Matte Military LCD Stencil Shutter (replaces glowing radial bloom scanblocks!).
## Flat smoked-slate architectural fill + subtle 4px technical rule lines + 1px crisp caliper edge. ZERO outer bloom.
static func holo_scanblock(canvas: CanvasItem, rect: Rect2, ink := ACCENT,
		intensity := 1.0, scan_phase := 0.0, top_laser := true) -> void:
	var k := clampf(intensity, 0., 1.2)
	if k <= .01 or rect.size.x <= 1. or rect.size.y <= 1.:
		return
	var fill_c := HOLO_GLASS.lerp(ink.darkened(.35), .32)
	canvas.draw_rect(rect, Color(fill_c, clampf(.24 * k, 0., .38)), true)
	var step_y := 4.0
	var offset_y := fposmod(scan_phase * 12., step_y)
	var y := rect.position.y + offset_y
	var line_c := Color(ink.lerp(HOLO_ICE, .2), clampf(.11 * k, 0., .22))
	var max_lines := mini(90, int(rect.size.y / step_y) + 1)
	for _i in max_lines:
		if y >= rect.end.y:
			break
		canvas.draw_line(Vector2(rect.position.x + 1., y), Vector2(rect.end.x - 1., y), line_c, 1.0, false)
		y += step_y
	canvas.draw_rect(rect, Color(ink, clampf(.42 * k, 0., .64)), false, 1.0)
	if top_laser:
		var ly := rect.position.y + 0.5
		canvas.draw_line(Vector2(rect.position.x, ly), Vector2(rect.end.x, ly),
				Color(HOLO_ICE, clampf(.62 * k, 0., .80)), 1.0, false)


## Razor-thin 1px Mechanical Caliper Scan Rule (ZERO radial lens flare, ZERO glowing fog wake).
static func holo_laser_wipe(canvas: CanvasItem, rect: Rect2, t: float,
		ink := ACCENT, vertical := true) -> void:
	if t <= .005 or t >= .995:
		return
	var env := sin(PI * clampf(t, 0., 1.))
	var rule_c := Color(ink.lerp(HOLO_ICE, .35), .54 * env)
	var tick_c := Color(HOLO_ICE, .72 * env)
	if vertical:
		var sy := roundf(lerpf(rect.position.y, rect.end.y, t)) + .5
		canvas.draw_line(Vector2(rect.position.x, sy), Vector2(rect.end.x, sy), rule_c, 1.0, false)
		canvas.draw_line(Vector2(rect.position.x, sy - 3.), Vector2(rect.position.x, sy + 3.), tick_c, 1.0, false)
		canvas.draw_line(Vector2(rect.end.x, sy - 3.), Vector2(rect.end.x, sy + 3.), tick_c, 1.0, false)
	else:
		var sx := roundf(lerpf(rect.position.x, rect.end.x, t)) + .5
		canvas.draw_line(Vector2(sx, rect.position.y), Vector2(sx, rect.end.y), rule_c, 1.0, false)
		canvas.draw_line(Vector2(sx - 3., rect.position.y), Vector2(sx + 3., rect.position.y), tick_c, 1.0, false)
		canvas.draw_line(Vector2(sx - 3., rect.end.y), Vector2(sx + 3., rect.end.y), tick_c, 1.0, false)


## Restrained 1px Tactical Vector Trace + Flat 8px Data Cursor (replaces thick glowing arcade plasma lasers!).
static func holo_conduit_beam(canvas: CanvasItem, a: Vector2, b: Vector2, progress: float,
		ink := ACCENT, _width := 2.0) -> void:
	var p := clampf(progress, 0., 1.)
	if p <= .005 or p >= .995:
		return
	var env := 1. - pow(maxf(0., p - .72) / .28, 2.)
	canvas.draw_line(a, b, Color(ink, .20 * env), 1.0, true)
	var head := a.lerp(b, minf(1., p * 1.15))
	var tail := a.lerp(b, maxf(0., p * 1.15 - .22))
	canvas.draw_line(tail, head, Color(ink.lerp(HOLO_ICE, .35), .64 * env), 1.35, true)
	var dir := (b - a).normalized()
	var tick_tail := head - dir * minf(8., a.distance_to(head))
	canvas.draw_line(tick_tail, head, Color(HOLO_ICE, .86 * env), 1.8, true)
	if p > .78:
		var imp := clampf((p - .78) / .22, 0., 1.)
		var s := lerpf(3., 8., imp)
		canvas.draw_rect(Rect2(b - Vector2(s, s), Vector2(s * 2., s * 2.)),
				Color(ink.lerp(HOLO_ICE, .4), (1. - imp) * .68), false, 1.0)


## Cyberpunk 2077 Kiroshi flat matte monochrome quadtree + horizontal shear (restrained alpha, zero neon).
static func kiroshi_glitch_rect(canvas: CanvasItem, rect: Rect2, intensity: float,
		seed_step: int, primary := ACCENT, alert := RED) -> void:
	var k := clampf(intensity, 0., 1.)
	if k <= .03:
		return
	for i in 4:
		var h0 := fposmod(sin((i * 23 + seed_step * 41) * 12.9898) * 43758.5453, 1.)
		var h1 := fposmod(sin((i * 37 + seed_step * 19) * 78.233) * 24634.6345, 1.)
		if h0 > k * .80:
			continue
		var sy := rect.position.y + h1 * maxf(2., rect.size.y - 8.)
		var sh := lerpf(2., minf(12., rect.size.y * .18), h0)
		var shift := (h0 - .45) * 24. * k
		var slab := Rect2(rect.position.x + shift, sy, rect.size.x, sh)
		canvas.draw_rect(Rect2(slab.position + Vector2(2.5, 0.), slab.size), Color(alert, .28 * k), true)
		canvas.draw_rect(Rect2(slab.position - Vector2(2.5, 0.), slab.size), Color(primary, .28 * k), true)
		canvas.draw_rect(slab, Color(HOLO_GLASS, .82 * k), true)
	var sizes := [24., 12.]
	var counts := [3, 5]
	for si in sizes.size():
		var bsz: float = sizes[si]
		for bi in counts[si]:
			var hx := fposmod(sin((si * 59 + bi * 17 + seed_step * 31) * 12.9898) * 43758.5453, 1.)
			var hy := fposmod(sin((si * 73 + bi * 29 + seed_step * 47) * 78.233) * 24634.6345, 1.)
			var gate := fposmod(sin((si * 41 + bi * 43 + seed_step * 13) * 39.425) * 15731.743, 1.)
			if gate > k * .72:
				continue
			var bw := bsz * (2. if gate > .48 else 1.)
			var bx := rect.position.x + floorf(hx * maxf(1., rect.size.x - bw) / (bsz * .5)) * (bsz * .5)
			var by := rect.position.y + floorf(hy * maxf(1., rect.size.y - bsz) / (bsz * .5)) * (bsz * .5)
			var blk := Rect2(bx, by, minf(bw, rect.size.x), minf(bsz, rect.size.y))
			if hx < .45:
				canvas.draw_rect(blk, Color("03070d", .84 * k), true)
			else:
				var c := alert if (hx > .84) else primary.lerp(STEEL, .35)
				canvas.draw_rect(blk, Color(c, .26 + .28 * k), true)


func beam(p: Vector2, span: float, ink: Color, _height := 1.0) -> void:
	# Flat unblurred 1px dark-steel technical divider rule (replaces glowing _ruler gradient light-streaks).
	if span <= 1. or ink.a <= .01:
		return
	var x0 := roundf(p.x - span * .5)
	var x1 := roundf(p.x + span * .5)
	var y := roundf(p.y) + .5
	var c := Color("273442").lerp(Color(ink.r, ink.g, ink.b, 1.0), .42)
	draw_line(Vector2(x0, y), Vector2(x1, y), Color(c, minf(.54, ink.a * .62)), 1.0, false)


func flash_ring(p: Vector2, radius: float, t: float, ink := ACCENT) -> void:
	if t >= 1.:
		return
	var a := (1. - t) * .62
	var r := radius * (.35 + .65 * (1. - (1. - t) * (1. - t)))
	draw_arc(p, r, 0., TAU, 48, Color(ink, a), 1.1, true)


func orbit(p: Vector2, radii: Vector2, angle: float, span: float, ink: Color, weight := 1.2) -> void:
	var path := PackedVector2Array()
	var steps := maxi(6, ceili(span * 15))
	for i in steps+1:
		path.append(p + Vector2.from_angle(angle + span*i/steps) * radii)
	draw_polyline(path, ink, minf(weight, 1.6), true)


func scan(p: Vector2, extent: Vector2, t: float, ink: Color) -> void:
	if t <= 0. or t >= 1.:
		return
	var s := p + Vector2(0., lerpf(extent.y, -extent.y, t))
	var a := sin(PI * t) * .55
	draw_line(s - Vector2(extent.x, 0.), s + Vector2(extent.x, 0.), Color(ink.lerp(HOLO_ICE, .3), a), 1.0, false)


func mount(child: Control, rect: Rect2) -> void:
	child.position = rect.position
	child.size = rect.size
	add_child(child)


func fit(area: Vector2) -> void:
	var factor := minf(area.x / BASE.x, area.y / BASE.y)
	size = BASE
	scale = Vector2.ONE * factor
	position = ((area - BASE * factor) * 0.5).round()


func backdrop() -> void:
	var ratio := maxf(size.x/BASE.x, size.y/BASE.y)
	var sky_size := BASE * ratio
	draw_texture_rect(SKY, Rect2((size-sky_size)*.5, sky_size), false, Color(.64,.76,.83))
	fade(Rect2(Vector2.ZERO, size), .18, .54)


## Tooltips are the only surfaces that need a reading background.
func setup_tips() -> void:
	_ensure_fonts()
	var box := StyleBoxFlat.new()
	box.bg_color = Color("060b12eb")
	box.border_color = Color(0.72, 0.84, 0.93, 0.34)
	box.set_border_width_all(1)
	box.set_corner_radius_all(0)
	box.shadow_size = 0
	box.content_margin_left = 14
	box.content_margin_right = 14
	box.content_margin_top = 11
	box.content_margin_bottom = 11
	theme = Theme.new()
	theme.set_stylebox("panel", "TooltipPanel", box)
	theme.set_font("font", "TooltipLabel", _font_body)
	theme.set_font_size("font_size", "TooltipLabel", FONT.s(14))
	theme.set_color("font_color", "TooltipLabel", TEXT)
	theme.set_constant("line_spacing", "TooltipLabel", 5)


class TipRule extends Control:
	func _init() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(0., 3.)

	func _draw() -> void:
		var y := 1.5
		draw_line(Vector2(0., y), Vector2(size.x, y), Color(0.72, 0.84, 0.93, 0.22), 1.0, false)
		var cap := minf(22., size.x * .24)
		if cap > 2.:
			draw_line(Vector2(0., y), Vector2(cap, y), Color(ACCENT, 0.82), 1.2, false)


class Tip extends VBoxContainer:
	static var _header_font: Font
	static var _body_font: Font
	var _margin: MarginContainer

	func _init() -> void:
		add_theme_constant_override("separation", 0)
		_margin = MarginContainer.new()
		_margin.mouse_filter = MOUSE_FILTER_IGNORE
		_set_glide(8.)
		add_child(_margin)

	func _set_glide(px: float) -> void:
		var shift := roundi(px)
		_margin.add_theme_constant_override("margin_left", shift)
		_margin.add_theme_constant_override("margin_right", -shift)

	func _ready() -> void:
		modulate.a = 0.
		scale = Vector2.ONE
		var motion := create_tween().set_parallel().set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
		motion.tween_property(self, "modulate:a", 1., .16)
		motion.tween_method(_set_glide, 8., 0., .18)


class Readout extends Control:
	# Readouts can receive dynamic tooltip_text from the deck. Keep it off screen.
	func _get_tooltip(_at_position: Vector2) -> String:
		return ""

	static func _ensure_tip_fonts() -> void:
		if not Tip._header_font:
			var hf := FontVariation.new()
			hf.base_font = BOLD
			hf.variation_transform = Transform2D(Vector2(0.96, 0.0), Vector2(0.0, 1.0), Vector2.ZERO)
			hf.spacing_glyph = 1
			hf.opentype_features = {"tnum": 1}
			Tip._header_font = hf
		if not Tip._body_font:
			var bf := FontVariation.new()
			bf.base_font = REGULAR
			bf.variation_embolden = -0.05
			bf.opentype_features = {"tnum": 1}
			Tip._body_font = bf

	static func make_tip(description: String) -> VBoxContainer:
		var rows := description.split("\n", false, 1)
		# A hover can outlive its tooltip text during a deck transition.
		if rows.is_empty():
			return null
		_ensure_tip_fonts()
		var content := Tip.new()
		var stack := VBoxContainer.new()
		stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stack.add_theme_constant_override("separation", 6)
		content._margin.add_child(stack)
		var title := Label.new()
		title.text = rows[0]
		title.add_theme_color_override("font_color", ACCENT.lerp(HOLO_ICE, .26))
		title.add_theme_font_override("font", Tip._header_font)
		title.add_theme_color_override("font_outline_color", Color(ETCH_INK, .80))
		title.add_theme_constant_override("outline_size", 1)
		FONT.fs(title, 15)
		stack.add_child(title)
		if rows.size() > 1:
			stack.add_child(TipRule.new())
			var body := Label.new()
			body.text = rows[1]
			body.add_theme_font_override("font", Tip._body_font)
			body.add_theme_color_override("font_color", Color("dce7f0"))
			body.add_theme_color_override("font_outline_color", Color(ETCH_INK, .72))
			body.add_theme_constant_override("outline_size", 1)
			body.add_theme_constant_override("line_spacing", 5)
			body.custom_minimum_size.x = FONT.s(14) * 23
			body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			FONT.fs(body, 14)
			stack.add_child(body)
		return content


func hint(rect: Rect2, description := "") -> Control:
	var area := Readout.new()
	area.accessibility_name = description
	mount(area, rect)
	return area


class Instrument extends Button:
	var heat := 0.
	var pulse := 0.
	var phase := 0.
	var rejection := 0.
	var disabled_sound := "ui.reject"
	var _down := false
	var _weight := 0.

	func _get_tooltip(_at_position: Vector2) -> String:
		return ""

	func _ready() -> void:
		button_down.connect(func(): _down = true)
		button_up.connect(func(): _down = false)
		pressed.connect(flash)
		gui_input.connect(_check_disabled)
		visibility_changed.connect(_reset_motion)

	# A handled hotkey can play the same accent without emitting another action.
	func flash() -> void:
		if is_visible_in_tree():
			pulse = 1.
			queue_redraw()

	func _has_point(point: Vector2) -> bool:
		return Rect2(Vector2.ZERO, size).has_point(point)

	func _check_disabled(event: InputEvent) -> void:
		if disabled and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			rejection = 1.
			if not disabled_sound.is_empty():
				EveUiAudio.play(disabled_sound)

	func _reset_motion() -> void:
		if not is_visible_in_tree():
			_down = false
			_weight = 0.
			rejection = 0.
			pulse = 0.
			heat = 0.
			scale = Vector2.ONE

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		var target := 1. if not disabled and (is_hovered() or has_focus()) else 0.
		if disabled:
			_down = false
		if heat == target and pulse == 0. and rejection == 0. and not _down \
				and _weight == 0. and name != &"ShopToggle":
			return
		heat = move_toward(heat, target, delta * 9.5)
		pulse = maxf(0., pulse - delta * 2.8)
		rejection = maxf(0., rejection - delta / .24)
		_weight = move_toward(_weight, float(_down), delta * 18.)
		if scale != Vector2.ONE:
			scale = Vector2.ONE
		phase += delta * (.7 + heat * 3.)
		queue_redraw()


## Native buttons retain their keyboard, controller, audio and disabled behavior.
func button(id: String, rect: Rect2, description: String, action: Callable,
		value := "", ink := TEXT, px := 18) -> Button:
	_ensure_fonts()
	var b := Instrument.new()
	b.name = id
	b.text = value
	b.accessibility_name = description
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.add_theme_font_override("font", _font_meta if id == "ShopToggle" else _figures)
	FONT.fs(b, px)
	var style := StyleBoxEmpty.new()
	if id == "ShopToggle":
		b.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(state, style)
	# Shop and speed controllers still update Button.text as state.
	# Suppress native captions in every state, including disabled and focus.
	if id in ["ShopToggle", "Speed"] or (not value.is_empty() and not _is_numeric_token(value)):
		for c_key in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color",
				"font_hover_pressed_color", "font_disabled_color", "font_outline_color"]:
			b.add_theme_color_override(c_key, Color.TRANSPARENT)
		b.add_theme_constant_override("outline_size", 0)
	else:
		b.add_theme_color_override("font_color", ink)
		b.add_theme_color_override("font_focus_color", ink)
		for state in ["hover", "pressed", "hover_pressed"]:
			b.add_theme_color_override("font_" + state + "_color", ACCENT)
		b.add_theme_color_override("font_disabled_color", Color(DIM, .42))
		b.add_theme_color_override("font_outline_color", Color(ETCH_INK, .76))
		b.add_theme_constant_override("outline_size", 1)
	b.draw.connect(_symbol.bind(b, ink))
	# Touch overlays can forward a press after a phase change.
	b.pressed.connect(func() -> void:
		if not b.disabled and action.is_valid():
			action.call())
	mount(b, rect)
	# 手机端给小于 64×44 的原生按钮补一层透明触控热区（不改视觉与坐标，PC 端 no-op）
	if rect.size.x < 64.0 or rect.size.y < 44.0:
		TOUCH.pad_hit(b, 6.0)
	return b


static func solid(canvas: CanvasItem, p: Vector2, points: Array, ink: Color, k := 1.) -> void:
	if k < .06 or not is_finite(k) or not p.is_finite() or points.size() < 6 or points.size() % 2 != 0:
		return
	# Triangulate at design size. Offsetting the indexed mesh preserves any
	# drawing transform already in use (roster travel, button shake, etc.).
	var path := PackedVector2Array()
	for i in range(0, points.size(), 2):
		var vertex := Vector2(points[i], points[i + 1])
		if not vertex.is_finite():
			return
		path.append(vertex)
	var indices := Geometry2D.triangulate_polygon(path)
	if indices.size() != 3 * (path.size() - 2):
		return
	for i in path.size():
		path[i] = p + path[i] * k
	for i in range(0, indices.size(), 3):
		var origin := path[indices[i]]
		var area := (path[indices[i + 1]] - origin).cross(path[indices[i + 2]] - origin)
		if not is_finite(area) or is_zero_approx(area):
			return
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), indices, path, PackedColorArray([ink]))


static func solid_diamond(canvas: CanvasItem, center: Vector2, radius: float, ink: Color) -> void:
	solid(canvas, center, [0, -1, 1, 0, 0, 1, -1, 0], ink, radius)


static func _action_icon(canvas: CanvasItem, center: Vector2, id: StringName, ink: Color, side := 32.) -> void:
	# Local to avoid reserving a constant name in every Surface subclass.
	const SC_ICONS := UI_ICONS
	var span := Vector2.ONE * clampf(side, 24., 40.)
	SC_ICONS.draw_t2(canvas, Rect2((center - span * .5).round(), span), id, ink)


# Also called by the deck's ShopToggle override.
static func _button_label(b: Instrument, label: String, _fs: int, ink: Color) -> void:
	var action := &"shop_open" if label.begins_with("展开") else &"shop_close"
	_action_icon(b, b.size * .5, action, ink, b.size.y - 4.)


func _launch(b: Instrument, p: Vector2, ink: Color) -> void:
	var heat := b.heat
	var flash := b.pulse * b.pulse
	var press_k := b._weight
	var face := Rect2(Vector2.ZERO, b.size).grow(-2.)
	var edge := ink.lerp(HOLO_ICE, .18 + heat * .52 + flash * .4)
	holo_glass(b, face, edge, .24 + .18 * heat + .08 * press_k, 5., true, .62 + .36 * heat)
	if flash > .12 or press_k > .12:
		eve_selection_line(b, face, maxf(flash, press_k), edge, 5., true)
	if flash > .12:
		holo_scanblock(b, face.grow(-1.), edge, flash * .85, b.phase, true)
	if heat > .04 or flash > .04 or press_k > .04:
		var grow_br := lerpf(6., 1.2, clampf(heat * .7 + flash * .5 + press_k * .5, 0., 1.))
		holo_brackets(b, face.grow(grow_br), Color(edge, clampf(.65 * heat + flash + press_k * .45, 0., 1.)), 13., false, 1.35, false)
	holo_light_pipe(b, Rect2(face.position + Vector2(5., 6.), Vector2(3.5, face.size.y - 12.)), edge, false)
	p.x += 2.5 * heat + 1.5 * press_k
	_action_icon(b, p, &"engage", Color.WHITE if flash > .4 else edge, face.size.y - 8.)


func _symbol(b: Instrument, ink: Color) -> void:
	var p := (b.size * .5).round()
	if b.disabled:
		ink = Color(DIM,.45).lerp(RED, .62*b.rejection)
	elif b.is_hovered() or b.button_pressed:
		ink = ACCENT
	if String(b.name).begins_with("Pick"):
		return
	var shake := sin(TAU*2.*b.rejection)*4.*b.rejection
	b.draw_set_transform(Vector2(shake, 0))
	_draw_instrument(b, p, ink)
	b.draw_set_transform(Vector2.ZERO)


func _draw_instrument(b: Instrument, p: Vector2, ink: Color) -> void:
	var hot := smoothstep(0., 1., b.heat)
	var flash := b.pulse * b.pulse
	var press_k := clampf(b._weight, 0., 1.)
	var face := Rect2(Vector2.ZERO, b.size).grow(-2.)
	var is_bid := String(b.name).begins_with("Bid")
	var is_pass := b.name == &"Pass"
	var c := AMBER if is_bid else (ACCENT if b.name in [&"Upgrade",&"Refresh"] and not b.disabled else ink)
	var edge := c.lerp(HOLO_ICE, .52 * flash + .22 * hot + .18 * press_k)
	if b.name in [&"Start", &"Continue"]:
		_launch(b, p, ink)
		return
	if b.name in [&"Ranking", &"Telemetry"]:
		# Instruments animates the tab tint and a single 2 px underline between both cells.
		if hot > 0. or flash > 0.:
			b.draw_rect(face, Color(Color.WHITE, .12 * hot + .08 * flash))
		_action_icon(b, p, &"victory" if b.name == &"Ranking" else &"power", Color.WHITE, 26.)
		return
	var fill_a := .16 if b.disabled else (.22 + .18 * hot + .10 * press_k)
	var border_col := Color(STEEL, .30) if b.disabled else edge
	if b.rejection > 0.:
		border_col = border_col.lerp(RED, b.rejection)
	var border_a := .30 if b.disabled else (.52 + .42 * hot + .18 * press_k)
	if is_bid:
		holo_glass(b, face, border_col, fill_a + .06, 5., press_k > .05 or flash > .05, border_a + .14)
		if not b.disabled:
			holo_brackets(b, face.grow(lerpf(2.5, .5, maxf(press_k, flash))),
					Color(AMBER, .52 + .28 * hot + .20 * press_k), 11., false, 1.15, false)
		return
	if is_pass:
		holo_glass(b, face, HOLO_ICE.lerp(ACCENT, .45), fill_a, 5., true, .48 + .40 * hot)
		if not b.disabled and (press_k > .05 or flash > .05):
			eve_selection_line(b, face, maxf(press_k, flash), ACCENT, 5., false)
		_action_icon(b, p, &"skip", ink)
		return
	if b.name == &"Upgrade":
		if not b.disabled and (hot > .02 or press_k > .02 or flash > .02):
			var u_k := clampf(hot + press_k * .5 + flash * .5, 0., 1.)
			b.draw_rect(Rect2(0., face.end.y - 1., face.size.x, 1.), Color(ACCENT, .48 * u_k), true)
			if press_k > .04 or flash > .04:
				holo_brackets(b, Rect2(Vector2.ZERO, b.size).grow(lerpf(2., 0., maxf(press_k, flash))),
						Color(ACCENT, .54 * maxf(press_k, flash)), 5., false, 1.0, false)
		_action_icon(b, p, &"upgrade", edge, b.size.y - 6.)
		return
	if b.name == &"Refresh":
		var rf_a := .08 if b.disabled else (.16 + .18 * hot + .08 * press_k)
		holo_glass(b, face, border_col, rf_a, 4., not b.disabled and (hot > .08 or press_k > .04),
				.52 + .40 * hot if not b.disabled else .24)
		if not b.disabled and (press_k > .04 or flash > .04):
			holo_brackets(b, face.grow(lerpf(2.5, .5, maxf(press_k, flash))),
					Color(edge, .58 * maxf(press_k, flash)), 6., false, 1.0, false)
		_action_icon(b, p, &"reroll", edge, b.size.y - 6.)
		return
	if b.name == &"ShopLock":
		var closed := b.button_pressed
		var l_face := Rect2(Vector2.ZERO, b.size).grow(-1.)
		var l_col := AMBER if closed else STEEL.lerp(ACCENT, hot)
		holo_glass(b, l_face, l_col, .26 + .14 * hot + (.10 if closed else 0.) + .08 * press_k,
				2.5, closed or hot > .1, .42 + .38 * hot + (.22 if closed else 0.))
		if closed or hot > .04 or press_k > .04 or flash > .04:
			holo_brackets(b, l_face.grow(lerpf(1.5, 0., maxf(press_k, float(closed)))),
					Color(l_col, .42 + .36 * maxf(hot, maxf(press_k, float(closed)))), 4., false, 1.0, false)
		_action_icon(b, p, &"lock", AMBER if closed else DIM.lerp(HOLO_ICE, hot), b.size.y - 4.)
		return
	if b.name == &"ShopToggle":
		var t_face := Rect2(Vector2.ZERO, b.size).grow(-1.)
		var t_col := ACCENT.lerp(HOLO_ICE, .28 * hot + .35 * flash)
		holo_glass(b, t_face, STEEL.lerp(t_col, .36 + .64 * hot),
				.28 + .14 * hot + .08 * press_k, 3., hot > .06 or flash > .06, .46 + .42 * hot)
		holo_brackets(b, t_face.grow(lerpf(0., -1., press_k)),
				Color(t_col, .32 + .48 * hot + .24 * flash), 4.5, false, 1.0, false)
		_button_label(b, b.text, 0, t_col)
		return
	holo_glass(b, face, border_col, fill_a, 4., not b.disabled and (hot > .05 or flash > .05 or press_k > .05), border_a)
	if not b.disabled and flash > .22:
		holo_scanblock(b, face.grow(-1.), edge, flash * .78, b.phase, true)
	if not b.disabled and (hot > .03 or flash > .03 or press_k > .03):
		var br_g := lerpf(5.5, 1.0, clampf(hot * .7 + flash * .4 + press_k * .5, 0., 1.))
		holo_brackets(b, face.grow(br_g), Color(edge, clampf(.62 * hot + flash + press_k * .4, 0., 1.)),
				minf(11., minf(face.size.x, face.size.y) * .32), false, 1.35, false)
		holo_light_pipe(b, Rect2(face.position + Vector2(3., 5.), Vector2(2.5, face.size.y - 10.)),
				Color(edge, clampf(.85 * hot + flash, 0., 1.)), false)
	match b.name:
		"Skip":
			_action_icon(b, p, &"skip", ink)
		"Speed":
			_action_icon(b, p, &"speed_2x" if b.text.begins_with("2") else &"speed_1x", ink, 36.)
		"ViewHand":
			_action_icon(b, p, &"hand", ink)
		"Codex":
			_action_icon(b, p, &"hand", ink, 28.)
		"Fleet":
			_action_icon(b, p, &"fleet", ink, 28.)
		"Account":
			_action_icon(b, p, &"protocol", ink, 28.)
		"Multiplayer":
			_action_icon(b, p, &"fleet", ink, 28.)
		"Settings":
			# The battle canvas supplies its own gear.
			if b.has_meta(&"lobby_settings"):
				_action_icon(b, p, &"settings", ink, 28.)
		"Previous", "Next":
			var dx := 4 if b.name == &"Next" else -4
			solid(b, p, [-dx, -7, dx, 0, -dx, 7], ink)
		"Back", "MainMenu":
			_action_icon(b, p, &"back_menu", ink, 28.)


static func _is_numeric_token(s: String) -> bool:
	var trimmed := s.strip_edges()
	if trimmed.is_empty():
		return false
	var has_digit := false
	for i in trimmed.length():
		var code := trimmed.unicode_at(i)
		if code >= 48 and code <= 57:
			has_digit = true
		elif code in [32, 37, 43, 44, 45, 46, 47, 58, 215]:
			continue
		else:
			return false
	return has_digit


static func sci_decode(raw: String, u: float, seed_id := 0) -> String:
	if u >= .999 or raw.is_empty():
		return raw
	var progress := clampf(u, 0., 1.)
	var n := raw.length()
	var g_len := TELEMETRY_GLYPHS.length()
	var step := int(floorf(progress * 18.))
	var out := ""
	for i in n:
		var ch := raw.substr(i, 1)
		if ch == " " or ch == "\n":
			out += ch
			continue
		var lock_at := (float(i) + .65) / float(maxi(1, n))
		if progress >= lock_at:
			out += ch
		else:
			var idx := posmod(seed_id * 17 + i * 31 + step * 7, g_len)
			out += TELEMETRY_GLYPHS.substr(idx, 1)
	return out


static func make_sci_text_material(span_x := Vector2(0., 320.), span_y := Vector2(0., 44.)) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SCI_TEXT_SHADER
	mat.set_shader_parameter("span_x", span_x)
	mat.set_shader_parameter("span_y", span_y)
	mat.set_shader_parameter("reveal", 1.0)
	mat.set_shader_parameter("converge", 0.0)
	return mat


func txt(x: float, y: float, width: float, s: String, px := 16, ink := TEXT,
		bold := false, align := LEFT) -> void:
	if s.is_empty() or ink.a <= .004:
		return
	_ensure_fonts()
	var font: Font
	if _is_numeric_token(s):
		font = _figures
	elif bold and px >= 22:
		font = _font_display
	elif bold:
		font = _font_header
	elif px <= 12:
		font = _font_meta
	else:
		font = _font_body
	var fs := FONT.s(px)
	var measured := font.get_string_size(s, LEFT, -1, fs).x
	if measured > width and width > 0.:
		fs = maxi(9, floori(fs * width / measured))
	var baseline := y + (font.get_ascent(fs) - font.get_descent(fs)) * 0.5
	var at := Vector2(roundf(x), roundf(baseline))
	var etch := Color(ETCH_INK, 0.72 * ink.a)
	draw_string(font, at + Vector2(0., 1.), s, align, width, fs, etch)
	draw_string_outline(font, at, s, align, width, fs, 1, etch)
	draw_string(font, at, s, align, width, fs, ink)


func txt_pair(x: float, y: float, width: float, label_s: String, val_s: String,
		label_px := 11, val_px := 17, label_ink := DIM, val_ink := TEXT,
		right_align := false) -> void:
	# Salvage amounts already have an energy glyph. Hand pages need their own.
	if label_s == "手牌":
		_action_icon(self, Vector2(x + 13., y), &"hand", label_ink, 26.)
		x += 32.
		width -= 32.
	if not _is_numeric_token(label_s):
		label_s = ""
	if not _is_numeric_token(val_s):
		val_s = ""
	_ensure_fonts()
	var f_lbl: Font = _figures
	var f_val: Font = _figures
	var fs_lbl := FONT.s(label_px)
	var fs_val := FONT.s(val_px)
	var gap := 6. if (not label_s.is_empty() and not val_s.is_empty()) else 0.
	var w_lbl := f_lbl.get_string_size(label_s, LEFT, -1, fs_lbl).x if not label_s.is_empty() else 0.
	var w_val := f_val.get_string_size(val_s, LEFT, -1, fs_val).x if not val_s.is_empty() else 0.
	if w_lbl + gap + w_val > width and width > 16.:
		var scale_k := maxf(.65, (width - gap) / maxf(1., w_lbl + w_val))
		fs_val = maxi(10, floori(fs_val * scale_k))
		fs_lbl = maxi(9, floori(fs_lbl * scale_k))
		w_lbl = f_lbl.get_string_size(label_s, LEFT, -1, fs_lbl).x if not label_s.is_empty() else 0.
		w_val = f_val.get_string_size(val_s, LEFT, -1, fs_val).x if not val_s.is_empty() else 0.
	var dom_f: Font = f_lbl if fs_lbl > fs_val else f_val
	var dom_fs := maxi(fs_lbl, fs_val)
	var base_y := roundf(y + (dom_f.get_ascent(dom_fs) - dom_f.get_descent(dom_fs)) * 0.5)
	var lbl_x := roundf(x + width - w_val - gap - w_lbl) if right_align else roundf(x)
	var val_x := roundf(x + width - w_val) if right_align else roundf(x + w_lbl + gap)
	if not label_s.is_empty() and label_ink.a > .004:
		var e_lbl := Color(ETCH_INK, 0.72 * label_ink.a)
		var at_l := Vector2(lbl_x, base_y)
		draw_string(f_lbl, at_l + Vector2(0., 1.), label_s, LEFT, -1, fs_lbl, e_lbl)
		draw_string_outline(f_lbl, at_l, label_s, LEFT, -1, fs_lbl, 1, e_lbl)
		draw_string(f_lbl, at_l, label_s, LEFT, -1, fs_lbl, label_ink)
	if not val_s.is_empty() and val_ink.a > .004:
		var e_val := Color(ETCH_INK, 0.72 * val_ink.a)
		var at_v := Vector2(val_x, base_y)
		draw_string(f_val, at_v + Vector2(0., 1.), val_s, LEFT, -1, fs_val, e_val)
		draw_string_outline(f_val, at_v, val_s, LEFT, -1, fs_val, 1, e_val)
		draw_string(f_val, at_v, val_s, LEFT, -1, fs_val, val_ink)


func line(x: float, y: float, w: float, color := EDGE, h := 1.0) -> void:
	var pixel := 1.0 / get_screen_transform().x.length()
	draw_rect(Rect2(x, y, maxf(w, pixel), maxf(h, pixel)), color)


## The controls fit the 16:9 design, but the sky can extend past its edges.
func sky_bounds() -> Rect2:
	return get_global_transform().affine_inverse() * get_viewport_rect()


func fade(rect: Rect2, start_alpha: float, end_alpha: float, horizontal := false) -> void:
	var a := Color(SHADOW, start_alpha)
	var b := Color(SHADOW, end_alpha)
	draw_polygon(PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y),
			rect.end, Vector2(rect.position.x, rect.end.y)]),
			PackedColorArray([a,b,b,a] if horizontal else [a,a,b,b]))


func gauge(rect: Rect2, ratio: float, color: Color) -> void:
	holo_gauge(rect, ratio, color, 0)


func holo_gauge(rect: Rect2, ratio: float, color: Color, segments := 0, right_to_left := false) -> void:
	var r := clampf(ratio, 0., 1.)
	draw_rect(rect, Color(HOLO_GLASS, .36))
	draw_rect(rect, Color(0.76, 0.85, 0.92, .16), false, 1.)
	if segments > 0:
		var gap := 2.
		var inner := rect.grow(-1.)
		var cell_w := (inner.size.x - gap * (segments - 1)) / segments
		if cell_w < 2.:
			holo_gauge(rect, r, color, 0, right_to_left)
			return
		var filled := r * segments
		for i in segments:
			var idx := (segments - 1 - i) if right_to_left else i
			var x := inner.position.x + idx * (cell_w + gap)
			var cell := Rect2(x, inner.position.y, cell_w, inner.size.y)
			var cov := clampf(filled - i, 0., 1.)
			if cov > .02:
				var draw_cell := cell
				if cov < 1.:
					var w := cell.size.x * cov
					draw_cell = Rect2(cell.end.x - w if right_to_left else cell.position.x, cell.position.y, w, cell.size.y)
				draw_rect(draw_cell, Color(color, .82))
			else:
				draw_rect(cell, Color(0.65, 0.76, 0.85, .11))
		return
	var fill_w := roundf(rect.size.x * r)
	if fill_w > 0.:
		var fill_rect := Rect2(rect.end.x - fill_w if right_to_left else rect.position.x,
				rect.position.y, fill_w, rect.size.y)
		draw_rect(fill_rect, Color(color, .80))


func countdown(center: Vector2, left: float, duration: float, span := 370., accent := ACCENT) -> void:
	_ensure_fonts()
	var urgent := left <= 5. and left > 0.
	var beat := pow(1. - fposmod(-left, 1.), 3.) if urgent else 0.
	var ink := RED if urgent else accent
	var seconds := maxi(0, ceili(left))
	# Rock-steady tabular numerals (zero font-size jumping on second ticks!).
	var scale_px := 38 if phase_clock else (52 if span > 400. else 48)
	var value := "%02d:%02d" % [floori(seconds / 60.), seconds % 60]
	var fs := mini(FONT.s(scale_px), scale_px + 4)
	var offset := 0. if phase_clock else 5.
	var at := (center + Vector2(-120., (_figures.get_ascent(fs) - _figures.get_descent(fs)) * .5 - offset)).round()
	var digit_col := RED.lerp(HOLO_ICE, .34 * beat) if urgent else HOLO_ICE
	var etch := Color(ETCH_INK, .76)
	draw_string(_figures, at + Vector2(0., 1.), value, CENTER, 240., fs, etch)
	draw_string_outline(_figures, at, value, CENTER, 240., fs, 1, etch)
	draw_string(_figures, at, value, CENTER, 240., fs, digit_col)
	if urgent:
		var cal_h := 32. if phase_clock else 40.
		var cal_y := center.y - cal_h * .5 - (1. if phase_clock else 5.)
		var cal_box := Rect2(center.x - 68., cal_y, 136., cal_h).grow(lerpf(0., 4.5, beat))
		holo_brackets(self, cal_box, Color(RED.lerp(HOLO_ICE, .30 * beat), .46 + .48 * beat),
				7., false, 1.15, false)
		var side_x := cal_box.size.x * .5 + 5.
		for s_dir: float in [-1., 1.]:
			var tx := center.x + s_dir * side_x
			var ty := cal_box.get_center().y
			draw_line(Vector2(tx, ty - 4.), Vector2(tx, ty + 4.), Color(RED, .54 + .40 * beat), 1.2, false)
	var track_w := minf(span, 348.) if phase_clock else span
	var rail_y := center.y + (26. if phase_clock else 40.)
	var rail := Rect2(center.x - track_w * .5, rail_y, track_w, 6. if phase_clock else 4.)
	var ratio := clampf(left / maxf(.001, duration), 0., 1.)
	var tip_col := RED.lerp(HOLO_ICE, .55) if urgent else HOLO_ICE
	var tip_a := (.74 + .24 * beat) if urgent else .78
	if phase_clock:
		var frame := rail.grow_individual(8., 2., 8., 2.)
		holo_glass(self, frame, ink, .32, 3., urgent and beat > .15, .42 + .36 * beat)
		holo_gauge(rail, ratio, ink, 16)
	else:
		holo_gauge(rail, ratio, ink, 14)
	var tip_x := rail.position.x + rail.size.x * ratio
	var tip_ext := (2.5 + 1.5 * beat) if urgent else 1.0
	draw_line(Vector2(tip_x, rail.position.y - tip_ext), Vector2(tip_x, rail.end.y + tip_ext),
			Color(tip_col, tip_a), 1.2 if urgent else 1.0, false)
	if urgent:
		draw_line(Vector2(tip_x - 3., rail.position.y - tip_ext), Vector2(tip_x + 3., rail.position.y - tip_ext),
				Color(tip_col, .78 * beat), 1.0, false)
		draw_line(Vector2(tip_x - 3., rail.end.y + tip_ext), Vector2(tip_x + 3., rail.end.y + tip_ext),
				Color(tip_col, .78 * beat), 1.0, false)


func crystal(p: Vector2, k := 1., ink := AMBER) -> void:
	_action_icon(self, p, &"energy", ink, 28. * k)


func icon(p: Vector2, points: Array, ink: Color, k := 1.0) -> void:
	trace(self, p, points, ink, k)


static func trace(canvas: CanvasItem, p: Vector2, points: Array, ink: Color, k := 1.0) -> void:
	var path := PackedVector2Array()
	for i in range(0, points.size(), 2):
		path.append(p + Vector2(points[i], points[i + 1]) * k)
	canvas.draw_polyline(path, SHADOW, 3.2, true)
	canvas.draw_polyline(path, ink, 1.65, true)


func emblem(p: Vector2, id: int, ink: Color, k := 1.0) -> void:
	match id % 6:
		0:
			solid(self,p,[-14,-12, 12,-12, 12,14, 5,7, 5,-5, -7,-5],ink,k)
			solid(self,p,[-11,-5, 6,12, -11,12],ink,k)
		1:
			draw_arc(p,11*k,.32,TAU-.32,48,ink,4*k,true)
			solid(self,p,[-6,-3, 12,-3, 10,2, 3,2, 3,6, -2,6, -2,2, -6,2],ink,k)
		2:
			solid(self,p,[-14,11, 0,-14, 14,11, 3,5, 9,6, 0,-6, -9,6, -3,5],ink,k)
			solid(self,p,[0,-3, 3,4, 0,14, -3,4],ink,k)
		3:
			solid(self,p,[-13,-12, -2,0, -13,12],ink,k)
			solid(self,p,[13,-12, 2,0, 13,12],ink,k)
			draw_arc(p,8*k,0,TAU,32,ink,2.6*k,true)
		4:
			for j in [-7, 0, 7]:
				solid(self,p+Vector2(0,j*k),[-12,-5, 0,0, 12,-5, 12,-1, 0,5, -12,-1],ink,k)
		5:
			solid(self,p,[-10,-11, 6,-11, 0,-2, 13,-2, -6,14, -1,4, -13,4],ink,k)


func avatar(p: Vector2, id: int, width: float, ink: Color, alpha := 1., custom_tex: Texture2D = null) -> void:
	var rect := Rect2((p - Vector2.ONE * width * .5).round(), Vector2.ONE * roundf(width))
	draw_rect(rect, Color(HOLO_GLASS, .48 * alpha))
	if custom_tex != null:
		# 本地自定义头像：按中心正方形裁切绘制，保留同样的玻璃底与边框。
		var tw := float(custom_tex.get_width())
		var th := float(custom_tex.get_height())
		var side := minf(tw, th)
		var src := Rect2((tw - side) * .5, (th - side) * .5, side, side)
		draw_texture_rect_region(custom_tex, rect, src, Color(1., 1., 1., alpha))
	else:
		var face := posmod(id, FACES.size())
		var baked: Texture2D = commander_portraits[face] if face < commander_portraits.size() else null
		if baked != null:
			draw_texture_rect(baked, rect, false, Color(0.96, 0.98, 1.0, alpha))
		else:
			var tex: Texture2D = FACES[face]
			var source: Rect2 = CROPS[face]
			draw_texture_rect_region(tex, rect, source, Color(0.96, 0.98, 1.0, alpha))
	draw_rect(rect, Color(Color(0.78, 0.86, 0.93).lerp(ink, .45), .38 * alpha), false, 1.0)


func portrait(key: StringName, r: Rect2, dim := false) -> void:
	var tint := Color(0.96, 0.98, 1.0)
	if dim:
		tint = Color(0.66, 0.72, 0.78)
	var tex := EveShipArt.portrait(key)
	if not tex:
		return
	var source := EveShipArt.used_rect(key)
	var small := r.size.y <= 64
	if small:
		if not _thumbnails.has(key):
			var original := tex.get_image()
			if not original or original.is_empty():
				return
			var img := original.get_region(Rect2i(source))
			var d := (source.size * (80. / maxf(source.size.x, source.size.y))).round()
			img.resize(int(d.x), int(d.y), Image.INTERPOLATE_LANCZOS)
			_thumbnails[key] = ImageTexture.create_from_image(img)
		tex = _thumbnails[key]
		source = Rect2(Vector2.ZERO, tex.get_size())
	var shadow := Rect2(r.position + Vector2.DOWN * (2 if small else 4), r.size)
	EveShipArt.draw_portrait(self, shadow, tex, SHADOW, source)
	EveShipArt.draw_portrait(self, r, tex, tint, source)


# ── 构成系统共享立绘/头像贴图（裁掉透明留白 + LANCZOS 预缩缓存，小尺寸不缩成细线） ──
static var _ship_thumb_cache := {}
static var _cmd_face_cache := {}


static func ship_thumb(sid: String, long_side := 160) -> Texture2D:
	var key := "%s@%d" % [sid, long_side]
	if _ship_thumb_cache.has(key):
		return _ship_thumb_cache[key]
	if sid.is_empty():
		return null
	var tex: Texture2D = EveShipArt.portrait(StringName(sid))
	if tex == null:
		return null
	var region := EveShipArt.used_rect(StringName(sid))
	if region.size.x <= 0.0 or region.size.y <= 0.0:
		region = Rect2(Vector2.ZERO, Vector2(tex.get_width(), tex.get_height()))
	var out: Texture2D = null
	var img := tex.get_image()
	if img != null and not img.is_empty():
		if img.is_compressed():
			img.decompress()
		var sub := img.get_region(Rect2i(region))
		var s := float(long_side) / maxf(1.0, maxf(region.size.x, region.size.y))
		var target := Vector2i(maxi(1, int(roundf(region.size.x * s))), maxi(1, int(roundf(region.size.y * s))))
		sub.resize(target.x, target.y, Image.INTERPOLATE_LANCZOS)
		out = ImageTexture.create_from_image(sub)
	else:
		var at := AtlasTexture.new()
		at.atlas = tex
		at.region = region
		out = at
	_ship_thumb_cache[key] = out
	return out


## face_idx 0..3（与 KITS.NAMED 巴瑟普/卡特兹/梅京/威洛普顺序一致）；优先用大厅烘焙头像，否则裁 FACES。
static func commander_face_tex(face_idx: int) -> Texture2D:
	var idx := posmod(face_idx, FACES.size())
	if commander_portraits.size() > idx and commander_portraits[idx] != null:
		return commander_portraits[idx]
	if _cmd_face_cache.has(idx):
		return _cmd_face_cache[idx]
	var base: Texture2D = FACES[idx]
	var crop: Rect2 = CROPS[idx]
	var at := AtlasTexture.new()
	at.atlas = base
	at.region = crop
	_cmd_face_cache[idx] = at
	return at
