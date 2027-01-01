extends RefCounted

## 手机竖屏 UI 标准（2027-01-01 起，手机端 UI 的**唯一设计基准**）。
##
## [WHY] 旧手机线是在 1920×1080 横屏设计稿上叠 content_scale_factor 放大，
##   结果屏幕是竖的、界面仍是横的，按钮和字号都按横屏缩略，玩家反馈点不到。
##   用户拍板：手机端单拉一条线，界面就必须是手机那样的长条形。
## [SRC] 分辨率比例来自 StatCounter（2026-12 中国手机屏幕分辨率）：
##   414×896（19.5:9）份额 15.61% 居首，390×844 5.02%，360×792 3.15%；
##   20:9 合计约 14.5%。取**份额最高的 19.5:9** 作为设计基准。
## [口径] 设计基准 = 1080 × 2340（19.5:9 竖屏，物理 1080p 手机 1:1）。
##   stretch = canvas_items + expand：更长的 20:9 屏多出的高度直接给内容，
##   更短的屏裁掉底部空白，不拉伸变形。运行时基准只在手机（或验收 force_mobile）
##   生效；桌面端永远保持 1920×1080。
## [PITFALL] 1080×2340 设计空间里 1px ≈ 1 物理像素（≈0.33dp）：
##   ⛔ 不能沿用 1920×1080 下的 44px 触摸最小尺寸（只有 ~11dp，手指点不到）。
##   本模块把 44dp 换算成设计像素：TOUCH_MIN = 112、TOUCH_PRIMARY = 136，
##   正文字号 FS_BODY = 38、最小说明 FS_MICRO = 24。新 UI 一律按这里取值。

const SCALE := preload("res://scripts/ui/eve_ui_scale.gd")
const ML := preload("res://scripts/mobile/eve_mobile_layout.gd")

## 设计基准（19.5:9 竖屏）。改名会让所有竖屏页面一起漂，⛔ 不要动。
const REF := Vector2(1080.0, 2340.0)
const REF_SIZE := Vector2i(1080, 2340)
const LEGACY_SIZE := Vector2i(1920, 1080)
const RATIO := 2340.0 / 1080.0
const RATIO_LABEL := "19.5:9"

## ── 间距与触控（设计像素）──
const MARGIN := 48.0          ## 页面左右安全边距
const GUTTER := 24.0          ## 栅格间距
const RADIUS := 28.0          ## 卡片圆角
const TOPBAR_H := 112.0       ## 顶栏最小高度
const TOUCH_MIN := 112.0      ## 最小可点高度（≈44dp）
const TOUCH_PRIMARY := 136.0  ## 主操作按钮高度

## ── 字号（设计像素；1080 宽约 1dp=3px）──
const FS_HERO := 92
const FS_TITLE := 64
const FS_SUBTITLE := 48
const FS_BODY := 38
const FS_SMALL := 30
const FS_MICRO := 24

## ── 配色（沿用主菜单 / 星舰线的深空青蓝 + 香槟金）──
const C_BG := Color("060c13")
const C_SCRIM := Color(0.01, 0.02, 0.032, 0.52)
const C_PANEL := Color(0.035, 0.062, 0.086, 0.88)
const C_PANEL_ON := Color(0.06, 0.135, 0.175, 0.97)
const C_PANEL_LOCK := Color(0.03, 0.045, 0.06, 0.78)
const C_BORDER := Color(0.42, 0.55, 0.60, 0.36)
const C_BORDER_ON := Color(0.55, 0.85, 1.0, 0.95)
const C_BORDER_LOCK := Color(0.42, 0.55, 0.60, 0.20)
const C_TEXT := Color(0.82, 0.89, 0.92)
const C_TEXT_HI := Color(0.93, 0.97, 0.98)
const C_DIM := Color(0.52, 0.63, 0.67)
const C_ACCENT := Color("80bfdb")
const C_GOLD := Color("e8c468")
const C_PRIMARY_BG := Color(0.07, 0.24, 0.31, 0.98)
const C_PRIMARY_BG_DOWN := Color(0.045, 0.16, 0.22, 0.98)
const C_PRIMARY_BORDER := Color(0.58, 0.86, 1.0, 0.95)
const C_CHIP := Color(0.04, 0.07, 0.10, 0.84)
const C_CHIP_ON := Color(0.08, 0.17, 0.22, 0.96)

## 仅验收/探针用：让桌面进程强制走竖屏标准。发布包永远为 false。
static var force_portrait := false


## 当前是否走手机竖屏标准。
static func is_active() -> bool:
	return force_portrait or SCALE.is_mobile()


## 把根窗口切到手机竖屏设计基准（1080×2340 / 19.5:9）。
## [NOTE] 只改窗口拉伸参数与屏幕方向，不碰存档；桌面端调用它是无副作用的。
static func apply_portrait(win: Window) -> void:
	if win == null:
		return
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	win.content_scale_size = REF_SIZE
	win.content_scale_factor = 1.0
	if OS.has_feature("mobile") and not win.unfocusable:
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_PORTRAIT)


## 离开竖屏场景（进尚未迁移的横屏战场/星舰大厅等）时恢复旧基准。
## 只恢复尺寸与方向，不会清掉任何界面状态。
static func restore_legacy(win: Window) -> void:
	if win == null:
		return
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	win.content_scale_size = LEGACY_SIZE
	win.content_scale_factor = 1.0
	if OS.has_feature("mobile") and not win.unfocusable:
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_SENSOR_LANDSCAPE)


## 逻辑视口（= 根窗口可见矩形，单位设计像素；expand 下可能比 1080×2340 略高/略宽）。
static func logical_size(tree: SceneTree) -> Vector2:
	if tree == null or tree.root == null:
		return REF
	var r := tree.root.get_visible_rect().size
	return Vector2(maxf(1.0, r.x), maxf(1.0, r.y))


## 安全区（设计像素）。真机用 DisplayServer 物理安全区换算；桌面/无头返回全屏。
static func safe_rect(tree: SceneTree) -> Rect2:
	var lv := logical_size(tree)
	if not OS.has_feature("mobile"):
		return Rect2(Vector2.ZERO, lv)
	var sp := DisplayServer.screen_get_size()
	var sa := DisplayServer.get_display_safe_area()
	var d: Dictionary = ML.derive(Vector2(sp), sa, lv)
	return d.get("safe", Rect2(Vector2.ZERO, lv))


## 安全区再留页面边距后的内容区。竖屏页面必须按它来排，避免被刘海/挖孔/手势条挡住。
static func content_rect(tree: SceneTree) -> Rect2:
	var s := safe_rect(tree)
	var r := Rect2(s.position.x + MARGIN, s.position.y + 24.0,
			maxf(1.0, s.size.x - MARGIN * 2.0), maxf(1.0, s.size.y - 48.0))
	return r


## 只有一台 1080×2340 的参考机时，安全区应为 0 边（无刘海）。给验收用。
static func reference_metrics() -> Dictionary:
	return {
		"ref": REF,
		"ratio": RATIO,
		"ratio_label": RATIO_LABEL,
		"margin": MARGIN,
		"gutter": GUTTER,
		"touch_min": TOUCH_MIN,
		"touch_primary": TOUCH_PRIMARY,
		"fs_body": FS_BODY,
		"fs_small": FS_SMALL,
		"fs_micro": FS_MICRO,
	}


static func panel_style(selected := false, locked := false, radius := RADIUS) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = C_PANEL_LOCK if locked else (C_PANEL_ON if selected else C_PANEL)
	sb.border_color = C_BORDER_ON if selected else (C_BORDER_LOCK if locked else C_BORDER)
	sb.set_border_width_all(3 if selected else 2)
	sb.set_corner_radius_all(int(radius))
	sb.content_margin_left = 30.0
	sb.content_margin_right = 30.0
	sb.content_margin_top = 26.0
	sb.content_margin_bottom = 26.0
	return sb


static func chip_style(selected := false, locked := false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = C_CHIP_ON if selected else C_CHIP
	sb.border_color = C_BORDER_ON if selected else (C_BORDER_LOCK if locked else C_BORDER)
	sb.set_border_width_all(3 if selected else 2)
	sb.set_corner_radius_all(22)
	sb.content_margin_left = 24.0
	sb.content_margin_right = 24.0
	sb.content_margin_top = 18.0
	sb.content_margin_bottom = 18.0
	return sb


static func primary_style(pressed := false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = C_PRIMARY_BG_DOWN if pressed else C_PRIMARY_BG
	sb.border_color = C_PRIMARY_BORDER
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(26)
	sb.content_margin_left = 28.0
	sb.content_margin_right = 28.0
	sb.content_margin_top = 22.0
	sb.content_margin_bottom = 22.0
	return sb


static func secondary_style(pressed := false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.085, 0.11, 0.92) if not pressed else Color(0.03, 0.055, 0.075, 0.95)
	sb.border_color = Color(0.55, 0.75, 0.84, 0.55)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(24)
	sb.content_margin_left = 24.0
	sb.content_margin_right = 24.0
	sb.content_margin_top = 18.0
	sb.content_margin_bottom = 18.0
	return sb
