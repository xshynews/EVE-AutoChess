extends Control

## Immediate hover name plates for Star Chess battle controls.
## Any descendant Control carrying meta "hover_label" gets a small plaque
## drawn just below/above (or left of) the hovered/focused control.
const BOLD := preload("res://assets/fonts/XingjianSansSC-Bold.otf")
const BASE := Vector2(1920., 1080.)
const ICE_WHITE := Color("eef5fa")
const ICE_STEEL := Color("80bfdb")

var _alpha := 0.
var _label := ""
var _rect := Rect2()
var _place := ""
var _font_size := 16


func _ready() -> void:
	name = "HoverCaption"
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2.ZERO
	size = BASE
	z_index = 200
	set_process(true)


func _resolve_control() -> Control:
	var vp := get_viewport()
	if vp == null:
		return null
	var host := get_parent()
	# While SceneTree is paused the viewport stops updating hover state for
	# pausable controls; hit-test tagged controls directly so the pause button
	# (and other ALWAYS controls) still show their hover plaque.
	if get_tree() != null and get_tree().paused:
		return _hit_test_paused(vp.get_mouse_position())
	var node: Node = vp.gui_get_hovered_control()
	if node == null or node == self or host == null or not host.is_ancestor_of(node):
		node = vp.gui_get_focus_owner()
	if node != null and (node == self or host == null or not host.is_ancestor_of(node)):
		return null
	while node != null and node != self:
		if node is Control and node.has_meta(&"hover_label") and node.is_visible_in_tree():
			var text := str(node.get_meta(&"hover_label"))
			if not text.is_empty():
				return node as Control
		node = node.get_parent()
	return null


func _hit_test_paused(pos: Vector2) -> Control:
	var host := get_parent()
	if host == null:
		return null
	var stack: Array[Node] = [host]
	var found: Control = null
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Control:
			var c := n as Control
			if c != self and c.is_visible_in_tree() and c.has_meta(&"hover_label"):
				var r := c.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, c.size)
				if r.has_point(pos) and not str(c.get_meta(&"hover_label")).is_empty():
					found = c
		for child in n.get_children():
			stack.append(child)
	return found


func _process(delta: float) -> void:
	var ctl := _resolve_control()
	var text := ""
	var rect := Rect2()
	var place := ""
	if ctl != null:
		text = str(ctl.get_meta(&"hover_label"))
		place = str(ctl.get_meta(&"hover_place", ""))
		var xf := get_global_transform_with_canvas().affine_inverse() * ctl.get_global_transform_with_canvas()
		rect = xf * Rect2(Vector2.ZERO, ctl.size)
	var target := 1. if not text.is_empty() else 0.
	if text != _label or rect != _rect or place != _place:
		_label = text
		_rect = rect
		_place = place
		queue_redraw()
	var next_alpha := _alpha
	if target > _alpha:
		next_alpha = minf(target, _alpha + delta / .08)
	else:
		next_alpha = maxf(target, _alpha - delta / .12)
	if not is_equal_approx(next_alpha, _alpha):
		_alpha = next_alpha
		queue_redraw()


func _draw() -> void:
	if _alpha <= .01 or _label.is_empty():
		return
	var fs := _font_size
	var measured := BOLD.get_string_size(_label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var w := ceilf(measured) + 24.
	var h := 28.
	var gap := 6.
	var x := 0.
	var y := 0.
	if _place == "left":
		x = _rect.position.x - w - gap
		y = _rect.get_center().y - h * .5
	elif _place == "above":
		x = _rect.get_center().x - w * .5
		y = _rect.position.y - h - gap
	elif _place == "right":
		x = _rect.end.x + gap
		y = _rect.get_center().y - h * .5
	else:
		x = _rect.get_center().x - w * .5
		y = _rect.end.y + gap
		if y + h > BASE.y - 4.:
			y = _rect.position.y - h - gap
	x = clampf(roundf(x), 4., BASE.x - w - 4.)
	y = clampf(roundf(y), 4., BASE.y - h - 4.)
	if _place == "left" and _rect.position.x < w + gap + 4.:
		x = clampf(roundf(_rect.get_center().x - w * .5), 4., BASE.x - w - 4.)
		if _rect.end.y + gap + h <= BASE.y - 4.:
			y = _rect.end.y + gap
		else:
			y = _rect.position.y - h - gap
		y = clampf(roundf(y), 4., BASE.y - h - 4.)
	draw_rect(Rect2(x, y, w, h), Color("050b12", .93 * _alpha), true)
	draw_rect(Rect2(x + .5, y + .5, w - 1., h - 1.), Color(ICE_STEEL, .38 * _alpha), false, 1.)
	draw_line(Vector2(x + 8., y + .5), Vector2(x + w - 8., y + .5), Color(ICE_STEEL, .72 * _alpha), 1., false)
	var baseline := y + h * .5 + (BOLD.get_ascent(fs) - BOLD.get_descent(fs)) * .5
	draw_string_outline(BOLD, Vector2(roundf(x) + 12., roundf(baseline)), _label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 1, Color("040911", .8 * _alpha))
	draw_string(BOLD, Vector2(roundf(x) + 12., roundf(baseline)), _label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(ICE_WHITE, _alpha))
