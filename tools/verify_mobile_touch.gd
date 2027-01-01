extends SceneTree

## 安卓线 · 手机触控热区自检（不依赖真机，force_mobile 模拟）
## 钉住：手机专属改动绝不污染 PC 口径。

const SCALE := preload("res://scripts/ui/eve_ui_scale.gd")
const TOUCH := preload("res://scripts/mobile/eve_touch_ui.gd")
const FONT := preload("res://scripts/ui/eve_font.gd")

var _pass := 0
var _fail := 0

func _ok(c: bool, label: String) -> void:
	if c: _pass += 1; print("PASS  " + label)
	else: _fail += 1; print("FAIL  " + label)

func _init() -> void:
	_call_deferred()

func _call_deferred() -> void:
	SCALE.force_mobile = false
	_ok(not TOUCH.enabled(), "PC: 触控适配关闭")
	FONT.reset_scale()
	_ok(is_equal_approx(FONT.scale, 1.0), "PC: 非战斗字号 100%")
	_ok(FONT.s(9) == 9, "PC: 9px 字号不被兜底抬高")
	var b_pc := Button.new()
	b_pc.custom_minimum_size = Vector2(64, 30)
	TOUCH.min_button(b_pc)
	TOUCH.pad_hit(b_pc, 6.0)
	_ok(b_pc.custom_minimum_size == Vector2(64, 30) and b_pc.get_node_or_null("TouchPad") == null,
			"PC: min_button / pad_hit 均为 no-op")

	SCALE.force_mobile = true
	_ok(TOUCH.enabled(), "手机: 触控适配开启")
	var need := TOUCH.min_button_size()
	_ok(need.y >= 44.0 and need.x >= 64.0, "手机: 最小可点尺寸 %s" % str(need))
	FONT.reset_scale()
	_ok(is_equal_approx(FONT.scale, 1.10), "手机: 非战斗字号 110%")
	_ok(FONT.s(9) >= 11, "手机: 9px 字号兜底到 %dpx" % FONT.s(9))
	var b := Button.new()
	b.custom_minimum_size = Vector2(64, 30)
	TOUCH.min_button(b)
	_ok(b.custom_minimum_size.x >= need.x and b.custom_minimum_size.y >= need.y, "手机: 按钮抬到最小可点尺寸")
	TOUCH.pad_hit(b, 6.0)
	var pad := b.get_node_or_null("TouchPad") as Button
	_ok(pad != null, "手机: 透明触控热区垫生成")
	var fired := [0]
	b.pressed.connect(func() -> void: fired[0] += 1)
	pad.pressed.emit()
	_ok(fired[0] == 1, "手机: 热区垫转发 pressed")
	var anchor_btn := Button.new()
	anchor_btn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	anchor_btn.offset_left = -140.0; anchor_btn.offset_right = -56.0
	anchor_btn.offset_top = -96.0; anchor_btn.offset_bottom = -70.0
	TOUCH.enlarge_anchored(anchor_btn)
	_ok(is_equal_approx(anchor_btn.offset_right, -56.0) and is_equal_approx(anchor_btn.offset_bottom, -70.0)
			and anchor_btn.offset_right - anchor_btn.offset_left >= need.x
			and anchor_btn.offset_bottom - anchor_btn.offset_top >= need.y,
			"手机: 右下锚点按钮保持右/下边缘不动并向左上扩展")

	SCALE.force_mobile = false
	FONT.reset_scale()
	print("MOBILE_TOUCH RESULT passed=%d failed=%d" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)
