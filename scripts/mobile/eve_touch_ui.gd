extends RefCounted
class_name EveTouchUI

## 安卓线 · 触控热区与最小可点尺寸（手机专属，PC 一律 no-op）
##
## [WHY 2027-01-01] 玩家反馈「手机上 UI 太小、点不到」。根因：
##   主菜单 / 星舰大厅 / 联机大厅等非战斗场景按 1920×1080 死坐标排、
##   content_scale_factor 恒 1.0，84×26 的按钮在 6 寸横屏上只有约 3.6mm 高，
##   远低于手指可点尺寸（建议 ≥ 8mm ≈ 44 逻辑像素高）。
##   战斗 HUD 已有 EveUiScale 1.35 + 紧凑档，不在此重复放大。
##
## [口径] 所有调用必须先过 `enabled()`；桌面端每个函数都是空操作，
##   不改变 PC 任何坐标、字号或热区（保证 verify_menu / verify_run 全绿）。
##   手机端阈值读 `EveMobileLayout.touch_min()`（支持 user://mobile_layout.cfg
##   真机覆盖），不需要重打包就能校准。

const SCALE := preload("res://scripts/ui/eve_ui_scale.gd")
const MOBILE := preload("res://scripts/mobile/eve_mobile_layout.gd")

## 是否走手机触控档（桌面 false；EveUiScale.force_mobile 供无头验收用）。
static func enabled() -> bool:
	return SCALE.is_mobile()

## 最小可点高度（逻辑像素）。默认 44，可由真机覆盖文件上调。
static func touch_min() -> float:
	return maxf(44.0, MOBILE.touch_min())

## 最小可点按钮尺寸（宽 × 高，逻辑像素）。
static func min_button_size() -> Vector2:
	var h := touch_min()
	return Vector2(maxf(64.0, h * 1.45), h)

## 容器内的按钮：只抬高 custom_minimum_size（交给父容器重排，不改坐标）。
static func min_button(btn: Control) -> void:
	if btn == null or not enabled():
		return
	var need := min_button_size()
	btn.custom_minimum_size = Vector2(maxf(btn.custom_minimum_size.x, need.x),
			maxf(btn.custom_minimum_size.y, need.y))


## 锚在右下/右上的按钮：保持右/下边缘不动，仅向左/上扩到最小可点尺寸。
## [WHY] 直接改 custom_minimum_size 会把按钮往右/下顶出屏幕；按锚点偏移扩
##       才不会和相邻行重叠。PC 端原样返回。
static func enlarge_anchored(btn: Control) -> void:
	if btn == null or not enabled():
		return
	var need := min_button_size()
	if btn.offset_right - btn.offset_left < need.x:
		btn.offset_left = btn.offset_right - need.x
	if btn.offset_bottom - btn.offset_top < need.y:
		btn.offset_top = btn.offset_bottom - need.y


class ButtonPad extends Button:
	var target: Button

	# BaseButton 没有 disabled_changed 信号，重新启用后也要能立即恢复点击。
	func sync() -> void:
		if not is_instance_valid(target):
			return
		if disabled != target.disabled:
			disabled = target.disabled
		var cursor := Control.CURSOR_ARROW if disabled else target.mouse_default_cursor_shape
		if mouse_default_cursor_shape != cursor:
			mouse_default_cursor_shape = cursor
		if tooltip_text != target.tooltip_text:
			tooltip_text = target.tooltip_text

	func _process(_delta: float) -> void:
		if is_visible_in_tree():
			sync()

	func _make_custom_tooltip(for_text: String) -> Object:
		if is_instance_valid(target):
			return target._make_custom_tooltip(for_text)
		return null

	func _gui_input(ev: InputEvent) -> void:
		if not is_instance_valid(target) or not target.visible or (target.is_inside_tree() and not target.is_visible_in_tree()):
			return
		if ev is InputEventMouseMotion or (target.disabled and ev is InputEventMouseButton):
			target.gui_input.emit(ev.xformed_by(get_transform()))

	func forward_press() -> void:
		sync()
		if not disabled and is_instance_valid(target) and target.visible and (not target.is_inside_tree() or target.is_visible_in_tree()):
			if target.toggle_mode:
				target.button_pressed = not target.button_pressed
			target.pressed.emit()


## 固定 Rect2 坐标的按钮：套一层透明热区垫（不挪视觉、不改坐标）。
## 只给空间紧张的小按钮用；pad 按实际间隙给，避免盖住邻居。
static func pad_hit(target: Control, pad := 6.0) -> void:
	if target == null or not enabled() or pad <= 0.0:
		return
	if target.get_node_or_null("TouchPad") != null:
		return
	var is_btn := target is Button
	var overlay: Control = (ButtonPad.new() if is_btn else Control.new())
	overlay.name = "TouchPad"
	overlay.set_meta("ui_audio_wired", true) # 由原按钮唯一触发音效。
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.focus_mode = Control.FOCUS_NONE
	overlay.position = Vector2(-pad, -pad)
	overlay.size = target.size + Vector2(pad * 2.0, pad * 2.0)
	if is_btn:
		var ob := overlay as ButtonPad
		ob.target = target as Button
		ob.flat = true
		ob.modulate = Color(1.0, 1.0, 1.0, 0.0)
		ob.sync()
		ob.pressed.connect(ob.forward_press)
		ob.button_down.connect(func() -> void:
			if is_instance_valid(ob.target) and not ob.disabled:
				ob.target.button_down.emit())
		ob.button_up.connect(func() -> void:
			if is_instance_valid(ob.target):
				ob.target.button_up.emit())
		ob.mouse_entered.connect(func() -> void:
			if is_instance_valid(ob.target):
				ob.target.mouse_entered.emit())
		ob.mouse_exited.connect(func() -> void:
			if is_instance_valid(ob.target):
				ob.target.mouse_exited.emit())
	else:
		overlay.mouse_default_cursor_shape = target.mouse_default_cursor_shape
		overlay.gui_input.connect(func(ev: InputEvent) -> void:
			if is_instance_valid(target) and target.visible and (not target.is_inside_tree() or target.is_visible_in_tree()):
				# TouchPad 是 target 的子节点，事件坐标从热区局部转换到父控件。
				var ev_copy := ev.xformed_by(overlay.get_transform())
				target.gui_input.emit(ev_copy))
	target.add_child(overlay)
	target.resized.connect(func() -> void:
		if is_instance_valid(overlay):
			overlay.size = target.size + Vector2(pad * 2.0, pad * 2.0))
	target.visibility_changed.connect(func() -> void:
		if is_instance_valid(overlay):
			overlay.visible = target.visible)


## 手机端给极小的自绘/标签字号兜底（PC 不动）。
static func min_font(base: int, floor_px := 11) -> int:
	if not enabled():
		return base
	return maxi(base, floor_px)
