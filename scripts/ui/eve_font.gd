extends Node

## EVE 自走棋 —— 全局字体与字号缩放（独立于「界面缩放」）
##
## ══════════════════════════════════════════════════════════════════
##  和 `EveUiScale`（界面缩放）的分工，别混
## ══════════════════════════════════════════════════════════════════
##  · **界面缩放**：整幅 2D 画布一起放大 ⇒ 字号与版面**同步**变大。
##    代价是设计空间被压缩（设计高 = 1080 ÷ 倍数），所以底部两条要改贴底。
##  · **字号缩放**（本文件）：**只动字，版面一点不动**。
##    适合「整体比例看着正好、就是字小」，或者两种一起用做细调。
##
## ── 为什么上限定在 1.30 ─────────────────────────────────────────
##  只放大字会撑破**写死高度**的地方：顶条 40px、商店 158px、备战席格带 140px
##  都是设计稿定的数字。1.30 之内它们都还塞得下（实测：见 `verify_ui_scale`
##  的字号段与 `_shots/font_130.png`）；再大就该用「界面缩放」而不是这个。
##
## ── 为什么不改 Theme 的默认字号 ─────────────────────────────────
##  工程里有 **88 处** `add_theme_font_size_override("font_size", N)` ——
##  全是**节点级覆盖**，它**压过** Theme 默认值 ⇒ 改 Theme 一点用都没有。
##  ⇒ 所以把调用点统一收口到 `fs()`（记录设计字号 + 应用实际字号）。
##
## ── 两个入口各管一段 ────────────────────────────────────────────
##  · `fs(node, base)`：**建立时**用（把设计字号乘上当前倍数）。
##  · `s(base)`：**自绘文字**用（`draw_string` 每次画都现算 ⇒ 天然即时生效）。
##  · `reapply(root)`：改滑块时把**已经建好的**控件就地重算。
##    它靠节点上记的**设计字号**（meta）反推，⛔ 不是"再乘一次" ——
##    那样每次拖动都会复利叠上去。

## 设置存档（读一次玩家偏好）
const STORE := preload("res://scripts/core/eve_settings_store.gd")
const UI_SCALE := preload("res://scripts/ui/eve_ui_scale.gd")

## 当前倍数。**静态**是为了自绘文字能在任何地方现读（不必拿到实例）。
static var scale := 1.0

## ★★ 2026-10-07 平台**出厂默认**（用户实测定）：
##   · 桌面（Windows）**110%** —— 用户原话「我实测了一下 PC 端是 110% 比较好」。
##   · 移动（安卓）  **120%** —— 实机反馈「字体有点小」；这边只动字，
##     与 `EveUiScale` 的整幅画布放大（移动端默认 1.35）**相乘**，
##     所以这边定 120% 而不是更大（再大商店/备战席的写死高度就塞不下）。
## ⚠️ 只在「玩家没设过」时生效（存档 `font_scale <= 0` ⇒ 见 `load_from_settings`）。
## ⚠️ 它们**不是取值域**：取值域仍是 MIN~MAX，玩家可以调到任何一档。
const DESKTOP_DEFAULT := 1.10
const MOBILE_DEFAULT := 1.20

const MIN_SCALE := 0.80
const MAX_SCALE := 1.30
const STEP := 0.05
## 节点上记「设计字号」的键名。`reapply()` 靠它反推，见顶注。
const META := "_eve_font_base"

## 星舰黑体（Xingjian Sans SC）：由思源黑体 Source Han Sans SC 2.005 裁剪（GB2312 + 游戏用字）
## 并按 SIL OFL 1.1 的保留字体名规则更名的子集字体，随包分发、可免费商用。
## assets/fonts/XingjianSansSC-Regular.otf / -Bold.otf（只有一个字重时自动回退，Medium 用 Regular）
## 版权与许可全文见 assets/fonts/XingjianSansSC-LICENSE.txt（不得移除）。
## 来源：https://github.com/adobe-fonts/source-han-sans （release 分支 OTF/SimplifiedChinese）
const HAN_REGULAR := "res://assets/fonts/XingjianSansSC-Regular.otf"
const HAN_BOLD := "res://assets/fonts/XingjianSansSC-Bold.otf"
const NOTO_REGULAR := "res://assets/fonts/NotoSansSC-Regular.ttf"
const NOTO_BOLD := "res://assets/fonts/NotoSansSC-Bold.ttf"
## ★ 2027-01-02：全局统一安装星舰黑体后，正文常规字重比旧版观感偏细（用户实测反馈）。
##   [WHY] 保留 `install_theme` 全局安装星舰黑体不变（不倒退版本），只给常规字重做合成加粗。
##   [NOTE] 0.55 为用户在 0 / 0.25 / 0.40 / 0.55 四档实机对比中选定；粗体 heavy() 不动。
##   [NOTE] 按用户流程先落本地（未提交、未发包）；下次发包（0.16.1.22 / code73 起）随版本上线。
const REGULAR_EMBOLDEN := 0.55
static var _regular: Font = null
static var _heavy: Font = null


## 主菜单在构建控件前安装。网页版的根窗口也有逐控件的字体覆盖。
static func install_theme(tree: SceneTree) -> void:
	var face := regular()
	ThemeDB.fallback_font = face
	_apply_theme(ThemeDB.get_default_theme(), face)
	_apply_theme(tree.root.theme, face)


static func _apply_theme(theme: Theme, face: Font) -> void:
	if theme == null:
		return
	theme.default_font = face
	for type_name in theme.get_type_list():
		if theme.has_font("font", type_name):
			theme.set_font("font", type_name, face)
	for type_name in ["Button", "OptionButton", "MenuButton", "TabBar", "TabContainer"]:
		theme.set_font("font", type_name, face)
	theme.set_font("normal_font", "RichTextLabel", face)
	theme.set_font("bold_font", "RichTextLabel", heavy())


static func _load_font(path: String) -> Font:
	if not ResourceLoader.exists(path):
		return null
	var face := load(path) as Font
	return face if face != null and face.has_char(0x4E2D) else null


## 允许只放部分字重。思源缺字时仍可使用随包的 Noto Sans SC 子集。
static func _face(paths: Array[String], subset_path: String, weight: int) -> Font:
	var subset := _load_font(subset_path)
	if subset == null:
		subset = _load_font(NOTO_REGULAR if subset_path == NOTO_BOLD else NOTO_BOLD)
	for path in paths:
		var face := _load_font(path)
		if face == null:
			continue
		if subset == null:
			return face
		var font := FontVariation.new()
		font.base_font = face
		font.fallbacks = [subset]
		return font
	if subset != null:
		return subset
	var system := SystemFont.new()
	system.font_names = PackedStringArray([
		"Xingjian Sans SC", "星舰黑体", "Source Han Sans SC", "思源黑体", "Noto Sans CJK SC", "Noto Sans SC",
		"Microsoft YaHei UI", "Microsoft YaHei", "SimHei", "sans-serif",
	])
	system.font_weight = weight
	return system


static func regular() -> Font:
	if _regular == null:
		var f := _face([HAN_REGULAR, HAN_BOLD], NOTO_REGULAR, 400)
		if f is FontVariation:
			(f as FontVariation).variation_embolden = REGULAR_EMBOLDEN
		_regular = f
	return _regular


static func heavy() -> Font:
	if _heavy == null:
		_heavy = _face([HAN_BOLD, HAN_REGULAR], NOTO_BOLD, 700)
	return _heavy


## 给指定控件应用与自绘文字一致的粗体。
static func heavy_on(node: CanvasItem) -> void:
	if node != null:
		node.add_theme_font_override("font", heavy())

## 设计字号 → 实际字号（自绘文字用；每次调用都按当前倍数算）。
static func s(base: int) -> int:
	# 手机端为极小字号兜底（PC 端不改口径）
	var floor_px := 11 if UI_SCALE.is_mobile() else 6
	return maxi(floor_px, int(round(float(base) * scale)))


## 给控件设字号（**唯一入口**，⛔ 别直接调 `add_theme_font_size_override`）。
##
## ⚠️ 必须记 meta：不记的话 `reapply()` 只能读到"上一次算过的值"，
##    再乘一次就是**复利**（拖几次滑块字就爆了）。
static func fs(node: CanvasItem, base: int) -> void:
	if node == null:
		return
	node.set_meta(META, base)
	node.add_theme_font_size_override("font_size", s(base))


## 改倍数（夹在取值域里）。
static func set_scale(v: float) -> void:
	scale = clampf(v, MIN_SCALE, MAX_SCALE)


## 本平台的出厂默认倍数（桌面 110% / 移动 120%）。
static func default_scale() -> float:
	return MOBILE_DEFAULT if OS.has_feature("mobile") else DESKTOP_DEFAULT


## 开局读盘：把玩家存下来的倍数装进来。
##
## ⚠️ 必须在**建 UI 之前**调（每个场景 `_ready` 的开头）——
##    晚了的话先建出来的那批控件还是旧倍数，`reapply()` 也救不回
##    （它们建的时候就把 `s()` 的结果写进覆盖值了，而 meta 是那时记的，
##     其实能救回来 —— 但没必要让第一帧闪一下）。
static func load_from_settings() -> void:
	var v := float(STORE.load_all().get("font_scale", 0.0))
	# ⚠️ 存 0.0 = 「没设过」的旧文件 / 手改坏了 ⇒ 用**本平台出厂默认**
	#    （桌面 1.10 / 移动 1.20）；⛔ 不是 1.0、也不是夹到 MIN。
	scale = default_scale() if v <= 0.0 else clampf(v, MIN_SCALE, MAX_SCALE)


## ★ 非战斗场景（**主菜单**）不参与字号缩放。
##
## 为什么：主菜单那一版是按 1920×1080 **死坐标**排的（模式按钮只有 62px 高），
## 字一放大就顶破方框 —— 用户 2026-10-07 实测「130% 全超出方框范围了」。
## ⇒ 主菜单 `_ready()` 调本函数把倍数归 1.0（和 `EveUiScale.apply_scene_default`
##   是同一个理由、同一种做法）。
##
## ⚠️ 只改**当前倍数**，不动存档：进战场时 `load_from_settings()` 照样读回来。
static func reset_scale() -> void:
	# 手机端非战斗场景给 110% 字号（不动 1920×1080 坐标，只放大字）；
	# 桌面端保持 100%（用户 2026-10-07 实测口径，主菜单 62px 高按钮不顶框）。
	scale = 1.10 if UI_SCALE.is_mobile() else 1.0


## 把**已经建好的**控件就地重算（滑块要即时生效）。
##
## ⚠️ 只处理带 meta 的控件：没经过 `fs()` 的一律不碰
##    （⛔ 别「凡是有 font_size 覆盖的都乘一遍」—— 那些是别人设的，来源不明）。
static func reapply(root: Node) -> void:
	if root == null:
		return
	_apply_one(root)
	for c in root.get_children():
		reapply(c)


static func _apply_one(n: Node) -> void:
	var c := n as Control
	if c == null or not c.has_meta(META):
		return
	c.add_theme_font_size_override("font_size", s(int(c.get_meta(META))))
