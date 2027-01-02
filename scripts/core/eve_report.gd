extends Node
## 诊断上报（心跳 / 崩溃 / 手动反馈）—— 由 EveBoot 持有，旧完整包由主菜单补建。
##
## ══════════════════════════════════════════════════════════════════
##  ★★ 2026-11-07 事故后重写：为什么它不是 autoload
## ══════════════════════════════════════════════════════════════════
##  第一版把本文件注册成 autoload `EveReport`，然后主菜单里直接写
##  `EveReport.open_feedback()`。这炸了，而且是整包性的：
##
##    autoload 列表在**引擎启动那一刻**就定死了，`load_resource_pack` 改不了它。
##    ⇒ 老客户端（列表里没有 EveReport）挂上含 `EveReport.xxx` 的新 pck，
##      GDScript 在**编译期**就报
##        `Parse Error: Identifier "EveReport" not declared in the current scope`
##      ⇒ `eve_main_menu.gd` 整个脚本加载失败 ⇒ 场景没有脚本 ⇒ **黑屏**。
##    ⇒ b39 因此让所有 b38 及以前的客户端黑屏（详见
##      `docs/事故-b39黑屏-2026-11-07.md`）。
##
##  改成「主菜单 `preload()` + `new()`」之后，依赖只剩 `res://` 里的一个文件，
##  而文件会被 pck 覆盖 ⇒ **热更就能更新上报逻辑本身**，这正是最初想要的效果。
##
##  ⛔⛔ 三条铁律，别破：
##    1. 本文件**不许**注册回 autoload。
##    2. 别的脚本**不许**写 `EveReport.xxx`（裸引用 autoload 名）。
##    3. 本文件**不许**读 `EveBoot.had_unclean_exit` / `unclean_ts` / `log_snapshot_path`
##       —— 老完整包在挂载前就实例化了 EveBoot，可能没有这些字段。
##
##  ⚠️ 同理，**任何**跨 pck 边界访问 autoload 成员都得先做存在性检查：
##     autoload 节点是老脚本，调用方是新脚本。见 `eve_main_menu._up_has()`。
##
## ── 三条纪律（与 `EveUpdater` 同一套）────────────────────────
##  1. **服务器挂了不能拦路**：失败只是「这次没发出去」，落本地队列下次补发。
##     ⛔ 绝不在上报路径上 push_error / 阻断启动。
##  2. **体积封顶**：日志只取尾部 120 行 / 硬上限 64KB。那台机器 4Mbps，
##     别把 5MB 日志怼上去把热更通道挤了。
##  3. **不碰存档、不碰账号**：只发设备/渲染参数/版本/日志尾部。
##
## ── 发什么、什么时候发 ──────────────────────────────────────
##  | kind      | 时机                                | 含日志 | 玩家要点吗 |
##  |-----------|-------------------------------------|--------|-----------|
##  | `heartbeat` | 每 24 小时最多一条；**首次启动立刻发** | 否     | 不需要    |
##  | `crash`     | 上次启动没走到主菜单 / 没正常退出     | 是（闪退那次） | 不需要 |
##  | `manual`    | 玩家点右下角「Bug 反馈」按钮 / 版本号 | 是（本次） | 要点   |
##
##  [2027-01-01] 两处升级：
##   ① `crash` 的日志尾改抓**闪退那次**：Godot 每次启动会把上一次的
##      `logs/godot.log` 轮转成 `logs/godot<时间戳>.log`（引擎初始化时、
##      早于任何脚本），所以崩溃后重启时 `godot.log` 已是新会话的空日志。
##      旧实现只读 `godot.log` ⇒ 崩溃报告里最值钱的报错堆栈全丢。见 `_newest_rotated_log()`。
##   ② 手动反馈弹窗从 Godot 原生 `ConfirmationDialog` 换成自绘（与
##      `EveConfirmDialog` 同一套窗口语言），并加了「当时在做什么（可不填）」
##      输入框 —— 桌面端日志是重启后的轮转日志，玩家写的一句话比日志更值钱。
##
##  [WHY] 心跳是 2026-11-07 用户定的「一定要把上传通道打通」：
##        崩溃是低频事件，只靠它验证通道等于永远验不出来。心跳每台机器每天一条，
##        几百字节，既能证明链路通，又能顺便收设备/版本分布。
##  [WHY] `crash` 也不弹窗了：玩家黑屏时**根本点不到按钮**，
##        弹窗等于永远收不到现场。诊断信息不含存档不含账号，静默发是划算的。
##  ⚠️ 玩家退出通道：在 `user://` 建一个空文件 `report_off`，本文件就彻底闭嘴。

## [SRC] 2026-11-28 接入备案生效后切回标准 443（迁移当天曾因机房拦截临时走 :8443）。
const ENDPOINT := "https://xshy.top/report"
const REQ_TIMEOUT := 15.0

## 手动反馈弹窗的皮肤依赖（都是基础包里早就有、不会被热更改动的公共件）。
## ⛔ 别写 `EveWindow.xxx` / `EveButtonTheme.xxx` 裸类名 —— 走 preload 路径，
##    不依赖 global class 注册表（热更铁律）。
const FONT := preload("res://scripts/ui/eve_font.gd")
const BTN_THEME := preload("res://scripts/ui/eve_button_theme.gd")
const WIN := preload("res://scripts/ui/eve_window.gd")

const LOG_LINES := 120
const LOG_BYTES_MAX := 64 * 1024
const BODY_BYTES_MAX := 300 * 1024

## 星舰战斗面包屑（由 sc_battle.gd 每秒写一次）；只附到上一会话的崩溃报告。
const STAR_CHESS_TRACE := "user://starchess_crash_trace.txt"
const STAR_CHESS_TRACE_MAX := 4096

const QUEUE_DIR := "user://report_queue"
const QUEUE_MAX := 8
const QUEUE_KEEP_SEC := 14 * 24 * 3600

## 「这个现场报过了」的标识（内容 = 上次会话的启动时间戳）。
const REPORTED_TS := "user://report_last.txt"

## ★ 本次会话的存活标记。三个阶段，用数字记：
##   0 = 引擎起来了（但界面还没铺出来）
##   1 = 主菜单已经能看见（`mark_ui_ready()` 写的）
##   2 = 正常退出（主动退出、热更重启或关窗）
## 下次启动读它：
##   · 文件不存在       → 首次运行，或玩家删过 user:// ⇒ 不算崩溃
##   · 0                → **上次黑屏/启动期崩溃**（正是 Windows 黑屏要抓的）
##   · 1                → 运行中崩溃 / 被系统杀（安卓切后台被回收最常见）
##   · 2                → 正常退出
const ALIVE_MARK := "user://report_alive.cfg"

## 心跳节流：每台机器 24 小时最多一条。
const HEARTBEAT_TS := "user://report_hb.txt"
const HEARTBEAT_GAP_SEC := 24 * 3600

## 玩家关闭上报的开关（存在即闭嘴）。
const OPT_OUT := "user://report_off"

## 全进程只允许跑一份（autoload 若还在 + 主菜单自建，会打架）。
static var _started := false
static var _clean_exit := false

static var _queue_seq := 0
## 最近一次上报的结果（给界面/日志看，⛔ 不要拿它做流程判断）。
var last_status := ""
## 上次会话的状态，`start()` 时算好存着（`mark_ui_ready()` 之后会被覆盖）。
var _prev_stage := -1
var _prev_ts := 0


## [NOTE] 本文件被 `new()` 出来 add_child 时也会走这里。
##        ⛔ 不要在这里做重活 —— 由 `start()` 统一管，`_started` 去重。
func _ready() -> void:
	if get_parent() != null and get_parent().name == "root":
		# 万一日后被谁又注册成 autoload，这里兜住；主菜单那条路径会调 start()。
		start()


## 入口。可以重复调，只有第一次生效。
func start() -> void:
	if _started:
		return
	_started = true
	# [WHY] 网页版跨域会被浏览器拦（服务端故意没开 CORS，否则谁都能往接口灌垃圾）。
	if OS.has_feature("web"):
		return
	if FileAccess.file_exists(OPT_OUT):
		print("[EveReport] 玩家已关闭诊断上报（user://report_off 存在）")
		return
	_boot()


func _boot() -> void:
	# 顺序有讲究：先读上次状态并在任意 await 前同步抓好崩溃现场，避免中途退出/热更/后台快照覆盖丢失。
	_prev_stage = _read_stage()
	_prev_ts = _read_ts_of_alive()
	var crash_payload := {}
	if _prev_stage >= 0 and _prev_stage <= 1 and not (_read_ts(REPORTED_TS) == _prev_ts and _prev_ts > 0):
		crash_payload = _build_crash_payload(_prev_stage)
	_write_stage(0)

	# [WHY] 0 = 上次连主菜单都没出来 ⇒ 黑屏。这是最该拿到现场的形态。
	#       1 = 主菜单出来了但没正常退出 ⇒ 运行中崩溃/被系统杀。
	if not crash_payload.is_empty():
		await _send_crash_payload(crash_payload)
	await _flush_queue()
	await _maybe_heartbeat()


## 主菜单铺好后由 `eve_main_menu` 调用。写 stage=1，下次启动就知道「这次是好的」。
func mark_ui_ready() -> void:
	if _started and not _clean_exit and not OS.has_feature("web") and not FileAccess.file_exists(OPT_OUT):
		_write_stage(1)


## 先标记再启动替代进程，避免新进程读到未退出的旧会话。
static func mark_clean_exit() -> void:
	if _clean_exit or OS.has_feature("web"):
		return
	_clean_exit = true
	if not FileAccess.file_exists(OPT_OUT):
		_write_stage(2)
	if OS.has_feature("mobile") and FileAccess.file_exists("user://run.flag"):
		DirAccess.remove_absolute("user://run.flag")


## ── 手动反馈（主菜单右下角「Bug 反馈」按钮 / 版本号）──────────────────
## 自检/探针可传 `dry_run = true`：只走弹窗与信号，不真的发网络请求。
## 提交时发 `feedback_submitted(note)`，`note` = 玩家写的一句话（可为空）。
signal feedback_submitted(note: String)

const FEEDBACK_TITLE := "问题反馈"
const FEEDBACK_MASK := "当时在做什么？（可不填）"
const FEEDBACK_PLACEHOLDER := "比如：选完指挥官、点开始游戏时闪退"
const FEEDBACK_NOTE_MAX := 120


class BugFeedbackDialog extends CanvasLayer:
	func _init() -> void:
		layer = 100
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _input(event: InputEvent) -> void:
		if event.is_action_pressed("ui_cancel") or (event is InputEventKey
				and event.pressed and not event.echo and event.keycode == KEY_ESCAPE):
			get_viewport().set_input_as_handled()
			queue_free()
		elif event is InputEventKey:
			var focus := get_viewport().gui_get_focus_owner()
			if focus == null or not is_ancestor_of(focus):
				get_viewport().set_input_as_handled()
			elif not (focus is LineEdit or focus is TextEdit):
				var k := event as InputEventKey
				var nav := (event.is_action("ui_accept") or event.is_action("ui_select")
						or event.is_action("ui_focus_next") or event.is_action("ui_focus_prev")
						or k.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_TAB, KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN])
				if not nav:
					get_viewport().set_input_as_handled()

	# 先让 NoteEdit 和按钮接收键盘输入，再拦截剩余按键，避免触发菜单快捷键。
	func _shortcut_input(event: InputEvent) -> void:
		if event is InputEventKey:
			get_viewport().set_input_as_handled()


## [WHY] 2027-01-01 换掉原生 `ConfirmationDialog`：它是真正的 OS 窗口
##       （系统标题栏 + 灰底），与游戏窗口语言不搭，文案里的 `**` 还原样显示。
##       现在与 `EveConfirmDialog` 同一套：实底面板 + 1px 边框 + 26 高标题栏 +
##       压暗 scrim + 自绘 ✕；再补一个单行输入框让玩家写「当时在做什么」。
## ⚠️ 弹窗挂在 `/root` 下（主菜单是普通 Control，没有专用弹窗层），
##    名字固定 `BugFeedbackDialog`，重复点只留一个。
func open_feedback(dry_run: bool = false) -> void:
	if not is_inside_tree():
		return
	var tree := get_tree()
	if tree == null or tree.root == null:
		return
	var old := tree.root.get_node_or_null("BugFeedbackDialog")
	if old != null:
		tree.root.remove_child(old)
		old.queue_free()
	tree.root.add_child(_build_feedback_dialog(dry_run))


func _build_feedback_dialog(dry_run: bool) -> CanvasLayer:
	# ① CanvasLayer(layer=100)：压在 StarChessSettings(layer=80) 之上，且直接挂 Scrim/Center 保持 Center/Card 路径兼容
	var layer := BugFeedbackDialog.new()
	layer.name = "BugFeedbackDialog"

	# ② 全屏压暗（与 EveConfirmDialog 同色同手法；直接吃外围点击）
	var dim := ColorRect.new()
	dim.name = "Scrim"
	dim.color = Color(0.02, 0.03, 0.04, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_ENABLED
	layer.add_child(dim)

	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_ENABLED
	layer.add_child(center)

	# ③ 卡片：EveWindow / EveConfirmDialog 同款面板（实底 · 1px 边框 · 直角）
	var card := PanelContainer.new()
	card.name = "Card"
	card.custom_minimum_size = Vector2(560, 0)
	var sb := StyleBoxFlat.new()
	# [NOTE] EveWindow.C_PANEL_SOLID 是 0.94 透明，弹窗压在亮字卡片上会透出底下的字；
	#        模态确认框要实底 ⇒ 压成不透明（色相不变）。
	sb.bg_color = Color(WIN.C_PANEL_SOLID.r, WIN.C_PANEL_SOLID.g, WIN.C_PANEL_SOLID.b, 1.0)
	sb.border_color = WIN.C_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(0)
	sb.content_margin_left = 0
	sb.content_margin_right = 0
	sb.content_margin_top = 0
	sb.content_margin_bottom = 0
	card.add_theme_stylebox_override("panel", sb)
	center.add_child(card)

	var col := VBoxContainer.new()
	col.name = "Root"
	col.add_theme_constant_override("separation", 0)
	card.add_child(col)
	col.add_child(_build_feedback_title_bar())

	# ── 主体 ──
	var pad := MarginContainer.new()
	pad.name = "Body"
	pad.add_theme_constant_override("margin_left", 14)
	pad.add_theme_constant_override("margin_right", 14)
	pad.add_theme_constant_override("margin_top", 12)
	pad.add_theme_constant_override("margin_bottom", 12)
	col.add_child(pad)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	pad.add_child(box)

	var msg := Label.new()
	msg.name = "Message"
	msg.text = ("把当前状态发给作者吗？\n"
			+ "包含：设备型号、屏幕与渲染参数、版本号、所在界面、最近 %d 行日志。\n"
			+ "不含存档、不含账号信息。") % LOG_LINES
	FONT.fs(msg, 12)
	msg.add_theme_color_override("font_color", WIN.C_TEXT)
	# ⛔ 不开 autowrap：工程踩过「autowrap Label 进容器 ⇒ 宽度塌成一列」（同 EveConfirmDialog）
	msg.autowrap_mode = TextServer.AUTOWRAP_OFF
	msg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(msg)

	var cap := Label.new()
	cap.name = "NoteCaption"
	cap.text = FEEDBACK_MASK
	FONT.fs(cap, 11)
	cap.add_theme_color_override("font_color", WIN.C_TEXT_DIM)
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(cap)

	var edit := LineEdit.new()
	edit.name = "NoteEdit"
	edit.max_length = FEEDBACK_NOTE_MAX
	edit.placeholder_text = FEEDBACK_PLACEHOLDER
	edit.custom_minimum_size = Vector2(0, 30)
	edit.caret_blink = true
	FONT.fs(edit, 13)
	edit.add_theme_color_override("font_color", WIN.C_TEXT)
	edit.add_theme_color_override("font_placeholder_color", WIN.C_TEXT_FAINT)
	edit.add_theme_color_override("caret_color", WIN.C_ACCENT)
	edit.add_theme_color_override("selection_color", Color(0.33, 0.89, 0.76, 0.28))
	edit.add_theme_stylebox_override("normal", _feedback_edit_box(WIN.C_BORDER))
	edit.add_theme_stylebox_override("focus", _feedback_edit_box(WIN.C_ACCENT))
	edit.add_theme_stylebox_override("read_only", _feedback_edit_box(WIN.C_BORDER))
	box.add_child(edit)

	var acts := HBoxContainer.new()
	acts.name = "Actions"
	acts.add_theme_constant_override("separation", 8)
	acts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(acts)

	var cancel_btn := Button.new()
	cancel_btn.name = "Cancel"
	cancel_btn.text = "取消"
	cancel_btn.custom_minimum_size = Vector2(0, 28)
	cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel_btn.focus_mode = Control.FOCUS_ALL
	BTN_THEME.apply(cancel_btn, "hud")
	acts.add_child(cancel_btn)

	var send_btn := Button.new()
	send_btn.name = "Send"
	send_btn.text = "发送"
	send_btn.custom_minimum_size = Vector2(0, 28)
	send_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	send_btn.focus_mode = Control.FOCUS_ALL
	BTN_THEME.apply(send_btn, "accent")
	acts.add_child(send_btn)

	# 接线：取消 / ✕ / 点遮罩 = 什么都不发只收起；发送（或输入框回车）= 提交
	cancel_btn.pressed.connect(layer.queue_free)
	var close_ref: Button = _find_by_name(card, "CloseBtn") as Button
	if close_ref != null:
		close_ref.pressed.connect(layer.queue_free)
	send_btn.pressed.connect(_submit_feedback.bind(layer, edit, dry_run))
	edit.text_submitted.connect(func(_t: String) -> void: _submit_feedback(layer, edit, dry_run))
	dim.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			layer.queue_free())
	# 默认焦点给输入框（顺手就能打字；不想写直接点发送）
	layer.ready.connect(edit.grab_focus, CONNECT_ONE_SHOT)
	return layer


func _feedback_edit_box(border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.030, 0.043, 0.052, 0.92)
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(0)
	s.content_margin_left = 8
	s.content_margin_right = 8
	s.content_margin_top = 5
	s.content_margin_bottom = 5
	return s


## 标题栏：`EveConfirmDialog._build_title_bar()` 同款（左角 2×12 竖线 + 12 号字 + ✕）。
func _build_feedback_title_bar() -> Control:
	var bar := PanelContainer.new()
	bar.name = "TitleBar"
	bar.custom_minimum_size = Vector2(0, WIN.HEADER_H)
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = WIN.C_TITLE_BG
	hsb.border_color = WIN.C_BORDER
	hsb.border_width_bottom = 1
	hsb.content_margin_left = 7
	hsb.content_margin_right = 7
	bar.add_theme_stylebox_override("panel", hsb)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	bar.add_child(row)

	var tick := ColorRect.new()
	tick.color = Color(0.45, 0.62, 0.68, 0.55)
	tick.custom_minimum_size = Vector2(2, 12)
	tick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(tick)

	var title := Label.new()
	title.name = "Title"
	title.text = FEEDBACK_TITLE
	title.add_theme_color_override("font_color", WIN.C_TEXT)
	FONT.fs(title, 12)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(title)

	# ✕ 用无底 Button（flat）：常态融进标题栏，hover 转暖红（同 EveConfirmDialog 语义）
	var close_btn := Button.new()
	close_btn.name = "CloseBtn"
	close_btn.text = "✕"
	close_btn.flat = true
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.custom_minimum_size = Vector2(22, 18)
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	close_btn.tooltip_text = "关闭"
	close_btn.add_theme_color_override("font_color", Color(0.62, 0.71, 0.75, 0.82))
	close_btn.add_theme_color_override("font_hover_color", Color(1.00, 0.70, 0.66, 0.98))
	close_btn.add_theme_color_override("font_pressed_color", Color(1.00, 0.70, 0.66, 0.98))
	FONT.fs(close_btn, 11)
	row.add_child(close_btn)
	return bar


func _find_by_name(n: Node, nm: String) -> Node:
	if n == null:
		return null
	if n.name == nm:
		return n
	for c in n.get_children():
		var r := _find_by_name(c, nm)
		if r != null:
			return r
	return null


## 提交：收起弹窗 → 广播 note → 发送（dry_run 只到信号为止）。
func _submit_feedback(layer: Node, edit: LineEdit, dry_run: bool) -> void:
	if layer == null or not is_instance_valid(layer):
		return
	var note := ""
	if edit != null and is_instance_valid(edit):
		note = String(edit.text).strip_edges().replace("\n", " ").replace("\r", " ")
		if note.length() > FEEDBACK_NOTE_MAX:
			note = note.substr(0, FEEDBACK_NOTE_MAX)
	layer.queue_free()
	feedback_submitted.emit(note)
	print("[EveReport] manual 反馈提交（描述 %d 字）" % note.length())
	if dry_run:
		return
	_send("manual", note)


## ── 心跳：正常运行也传一条 ────────────────────────────────────
## [WHY] 崩溃是低频事件，只靠它验证通道等于永远验不出来。
##       心跳带全套环境参数但不带日志，几百字节，是确认「链路真的通」的唯一办法。
func _maybe_heartbeat() -> void:
	var now := int(Time.get_unix_time_from_system())
	var last := _read_ts(HEARTBEAT_TS)
	if last > 0 and now - last < HEARTBEAT_GAP_SEC:
		return
	var p := collect("heartbeat", "")
	# 心跳不带日志：省流量，也避免日志里出现玩家自己的东西被顺手传走。
	p["log_tail"] = ""
	if await _post(p):
		_write_ts(HEARTBEAT_TS, now)
		last_status = "心跳已发送"
		print("[EveReport] heartbeat 已送达")
	else:
		# [PITFALL] 心跳**不入队**：它没有单独价值，攒 8 条心跳去挤队列
		#           会把真正值钱的 crash 报告挤掉。
		last_status = "心跳发送失败"


## ── 崩溃上报 ──────────────────────────────────────────────────
## [WHY] 不弹窗。玩家黑屏时看不到、也点不到任何按钮，
##       弹窗 = 永远收不到现场。这是我们和玩家之间唯一的信息通道。
func _build_crash_payload(stage: int) -> Dictionary:
	var note := "启动期黑屏/崩溃（未到主菜单）" if stage == 0 else "运行中未正常退出"
	var payload := collect("crash", note)
	# [WHY] 崩溃的日志尾要抓**闪退那次**的轮转文件，见 `_newest_rotated_log()`。
	#       `collect()` 里默认读的 `godot.log` 此时已是新会话的日志。
	payload["log_source"] = _crash_log_name()
	payload["log_tail"] = _crash_log_tail()
	var chess_trace := _starchess_trace_for_prev_session()
	if not chess_trace.is_empty():
		payload["starchess_trace"] = chess_trace
	return payload


func _send_crash_payload(payload: Dictionary) -> void:
	# 先落盘再发网，确保玩家在超时前退出或接受热更重启也不会丢失崩溃现场。
	var queued_path := _queue(payload)
	_write_ts(REPORTED_TS, _prev_ts)
	if await _post(payload):
		if not queued_path.is_empty():
			DirAccess.remove_absolute(ProjectSettings.globalize_path(queued_path))
		last_status = "已发送"
		print("[EveReport] crash 上报成功")
	else:
		last_status = "网络不通，已存入本地队列"
		print("[EveReport] crash 上报失败，已入队")


func _report_crash(stage: int) -> void:
	# [WHY] 同一个现场只报一次：不然玩家每次启动都要重传一遍同样的东西。
	if _read_ts(REPORTED_TS) == _prev_ts and _prev_ts > 0:
		return
	await _send_crash_payload(_build_crash_payload(stage))


func _send(kind: String, note: String) -> void:
	var payload := collect(kind, note)
	if kind == "crash":
		# [WHY] 崩溃的日志尾要抓**闪退那次**的轮转文件，见 `_newest_rotated_log()`。
		#       `collect()` 里默认读的 `godot.log` 此时已是新会话的日志。
		payload["log_source"] = _crash_log_name()
		payload["log_tail"] = _crash_log_tail()
		var chess_trace := _starchess_trace_for_prev_session()
		if not chess_trace.is_empty():
			payload["starchess_trace"] = chess_trace
	if await _post(payload):
		last_status = "已发送"
		print("[EveReport] %s 上报成功" % kind)
	else:
		last_status = "网络不通，已存入本地队列"
		_queue(payload)
		print("[EveReport] %s 上报失败，已入队" % kind)


## ── 存活标记 ──────────────────────────────────────────────────
static func _write_stage(stage: int) -> void:
	var f := FileAccess.open(ALIVE_MARK, FileAccess.WRITE)
	if f == null:
		return
	f.store_line("stage=%d" % stage)
	f.store_line("ts=%d" % int(Time.get_unix_time_from_system()))
	f.store_line("version=%s" % String(_build_info().get("version", "")))
	f.close()


func _read_stage() -> int:
	if not FileAccess.file_exists(ALIVE_MARK):
		return -1
	var f := FileAccess.open(ALIVE_MARK, FileAccess.READ)
	if f == null:
		return -1
	var txt := f.get_as_text()
	f.close()
	# [NOTE] 手写 key=value 而不是 ConfigFile：省一层依赖，也不会被段落名绊住。
	for line in txt.split("\n"):
		var s := String(line).strip_edges()
		if s.begins_with("stage="):
			var v := s.substr(6).strip_edges()
			return int(v) if v.is_valid_int() else -1
	return -1


static func _safe_int(s: String, fallback: int = 0) -> int:
	var t := s.strip_edges()
	return int(t) if t.is_valid_int() and t.length() <= 18 else fallback


static func _parse_json_quiet(raw: String) -> Variant:
	var j := JSON.new()
	return j.data if j.parse(raw) == OK else null


func _read_ts_of_alive() -> int:
	if not FileAccess.file_exists(ALIVE_MARK):
		return 0
	var f := FileAccess.open(ALIVE_MARK, FileAccess.READ)
	if f == null:
		return 0
	var txt := f.get_as_text()
	f.close()
	for line in txt.split("\n"):
		var s := String(line).strip_edges()
		if s.begins_with("ts="):
			return _safe_int(s.substr(3), 0)
	return 0


func _read_ts(path: String) -> int:
	if not FileAccess.file_exists(path):
		return 0
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 0
	var s := f.get_as_text().strip_edges()
	f.close()
	return _safe_int(s, 0)


func _write_ts(path: String, ts: int) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return
	f.store_line(str(ts))
	f.close()


## ── 采集 ──────────────────────────────────────────────────────
## ⛔ 这里**不许**读任何 autoload 的新字段（见文件头铁律 3）。
func collect(kind: String, note: String = "") -> Dictionary:
	var vp := get_viewport()
	var bi := _build_info()
	return {
		"kind": kind,
		"ts": int(Time.get_unix_time_from_system()),
		"version": String(bi.get("version", "")),
		"code": int(bi.get("code", 0)),
		"engine": String(Engine.get_version_info().get("string", "")),
		"os": OS.get_name(),
		"model": OS.get_model_name(),
		"scene": _scene_name(),
		"screen": str(DisplayServer.screen_get_size()),
		"window": str(DisplayServer.window_get_size()),
		"logical": str(vp.get_visible_rect().size) if vp != null else "",
		"renderer": String(ProjectSettings.get_setting("rendering/renderer/rendering_method", "")),
		"driver": str(RenderingServer.get_current_rendering_driver_name()),
		"max_fps": Engine.max_fps,
		"msaa": int(vp.msaa_3d) if vp != null else -1,
		"fxaa": int(vp.screen_space_aa) if vp != null else -1,
		"fps": Engine.get_frames_per_second(),
		"static_mem_kb": int(OS.get_static_memory_usage() / 1024),
		# ★ 热更状态：这两项对「黑屏是不是热更包害的」是决定性的。
		#   update_pck_bytes  == 0 → 没挂热更包
		#   update_pck_bytes  >  0 → 玩家本地有一份包（能对上服务器的大小就知道是哪一版）
		"update_pck_bytes": _file_size("user://update.pck"),
		"update_boot_fail": _boot_fail(),
		"prev_stage": _prev_stage,
		"note": note,
		"metrics": EveDeviceInfo.read_report(),
		"log_tail": _log_tail(),
	}


## 自己读 build_info.json，⛔ 不走 `EveUpdater.build_info()`：
## 那是 autoload 实例上的老脚本，虽然 b35 就有这个方法，但没必要给自己留这个依赖。
static func _build_info() -> Dictionary:
	if FileAccess.file_exists("res://build_info.json"):
		var f := FileAccess.open("res://build_info.json", FileAccess.READ)
		if f != null:
			var d: Variant = _parse_json_quiet(f.get_as_text())
			f.close()
			if typeof(d) == TYPE_DICTIONARY:
				return d
	return {"version": String(ProjectSettings.get_setting("application/config/version", "?")),
			"code": 0}


func _file_size(path: String) -> int:
	if not FileAccess.file_exists(path):
		return 0
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 0
	var n := f.get_length()
	f.close()
	return int(n)


## 热更包的「连续启动失败」计数。读不到就当 0。
## [WHY] 这个数 ≥ 1 说明玩家正在被坏包折磨；≥ 3 说明包已被自动删掉回退。
func _boot_fail() -> int:
	const ST := "user://update_state.cfg"
	if not FileAccess.file_exists(ST):
		return 0
	var f := FileAccess.open(ST, FileAccess.READ)
	if f == null:
		return 0
	var txt := f.get_as_text()
	f.close()
	var i := txt.find("\"boot_fail\"")
	if i < 0:
		return 0
	var rest := txt.substr(i + 11)
	var colon := rest.find(":")
	if colon < 0:
		return 0
	var num := ""
	for c in rest.substr(colon + 1):
		if String(c).is_valid_int() or c == "-":
			num += String(c)
		elif num != "":
			break
	return int(num) if num.is_valid_int() else 0


func _scene_name() -> String:
	# ⚠️ `get_tree()` 在节点没进树时**会 push_error**（`Parameter "data.tree" is null`），
	#    不是返回 null 那么温和。验收脚本里 `new()` 出来但没 add_child 的实例会踩到。
	if not is_inside_tree():
		return ""
	var t := get_tree()
	if t == null or t.current_scene == null:
		return ""
	return String(t.current_scene.name)


## 日志尾部（本次会话）。
## ⚠️ 桌面端没有切后台快照（老 `EveBoot` 那段只在 mobile 跑），所以退到 godot.log。
##    崩溃报告 ⛔ 不走这里 —— 见 `_crash_log_tail()`（要抓的是闪退那次）。
func _log_tail() -> String:
	return _read_tail(_newer_log("user://logs/godot.log", "user://logs/last_session.log"))


# 同秒时优先完整日志，快照可能只包含切后台前的一部分。
static func _newer_log(primary: String, snapshot: String) -> String:
	if not FileAccess.file_exists(snapshot):
		return primary
	if primary == "" or not FileAccess.file_exists(primary):
		return snapshot
	return snapshot if FileAccess.get_modified_time(snapshot) > FileAccess.get_modified_time(primary) else primary


## 崩溃报告只比较上次会话的候选文件，避免混入本次启动日志。
func _crash_log_tail() -> String:
	return _read_tail("user://logs/" + _crash_log_name())


## 读取上一会话留下的星舰战斗面包屑。
## [WHY] 文件会跨会话保留；用 _prev_ts（上一会话进主菜单的时间）过滤，
##       避免主菜单崩溃时把更早一局的 trace 错贴到这次报告上。
func _starchess_trace_for_prev_session() -> String:
	if not FileAccess.file_exists(STAR_CHESS_TRACE):
		return ""
	var f := FileAccess.open(STAR_CHESS_TRACE, FileAccess.READ)
	if f == null:
		return ""
	var txt := f.get_as_text()
	f.close()
	var written_at := 0
	for line in txt.split("\n"):
		if line.begins_with("written_at="):
			written_at = _safe_int(line.substr(11), 0)
			if written_at > 0:
				break
	if written_at <= 0:
		return ""
	if _prev_ts > 0 and written_at + 10 < _prev_ts:
		return ""
	if txt.length() > STAR_CHESS_TRACE_MAX:
		txt = txt.right(STAR_CHESS_TRACE_MAX)
	return txt


func _crash_log_name() -> String:
	var rotated := _newest_rotated_log()
	var snap := "user://logs/last_session.log"
	if rotated.is_empty():
		if not FileAccess.file_exists(snap) or FileAccess.get_modified_time(snap) < _prev_ts:
			return "godot.log"
		return snap.get_file()
	return _newer_log(rotated, snap).get_file()


## 最新的一份**轮转日志**（= 上一次会话留下的那份）。
## [WHY] Godot 4.x 每次启动都会把上一次的 `logs/godot.log` 轮转成
##       `logs/godot<时间戳>.log`（引擎初始化时做，早于任何脚本）。所以闪退后
##       重启到主菜单时，`godot.log` 已是新会话的空日志，真正含报错堆栈的是最新
##       的轮转文件。`last_session.log` 与当前 `godot.log` 都排除；按修改时间取最新，
##       同一秒（批量生成）时按文件名（内含时间戳）兜底。
## 没有轮转文件（首次运行）返回 ""。`dir_path` 可传别的目录（自检用）。
func _newest_rotated_log(dir_path: String = "user://logs") -> String:
	var d := DirAccess.open(dir_path)
	if d == null:
		return ""
	var best := ""
	var best_t := 0
	for n in d.get_files():
		if not n.begins_with("godot") or not n.ends_with(".log"):
			continue
		if n == "godot.log" or n == "last_session.log":
			continue
		var p := dir_path + "/" + n
		var t := int(FileAccess.get_modified_time(p))
		if best == "" or t > best_t or (t == best_t and n > best.get_file()):
			best = p
			best_t = t
	return best


## 读一份日志的尾部：先按字节封顶再按行截（大文件 right() 比 split 整篇省内存）。
func _read_tail(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var txt := f.get_as_text()
	f.close()
	if txt.length() > LOG_BYTES_MAX:
		txt = txt.right(LOG_BYTES_MAX)
	var rows := txt.split("\n")
	if rows.size() > LOG_LINES:
		rows = rows.slice(rows.size() - LOG_LINES)
	return "\n".join(rows)


## ── 网络 ──────────────────────────────────────────────────────
func _post(payload: Dictionary) -> bool:
	var body := JSON.stringify(payload)
	if body.length() > BODY_BYTES_MAX:
		# [WHY] 兜底砍日志：宁可少发细节，也不能发个 1MB 的包去挤 4Mbps 的出口。
		payload["log_tail"] = String(payload.get("log_tail", "")).right(32 * 1024)
		payload["truncated"] = true
		body = JSON.stringify(payload)

	# 每次提交独占请求节点，手动反馈无需等待启动时的补发和心跳。
	var http := HTTPRequest.new()
	http.timeout = REQ_TIMEOUT
	add_child(http)
	var err := http.request(ENDPOINT, ["Content-Type: application/json"],
			HTTPClient.METHOD_POST, body)
	if err != OK:
		http.queue_free()
		return false

	var res: Array = await http.request_completed
	http.queue_free()
	if res.size() < 2 or res[0] != HTTPRequest.RESULT_SUCCESS:
		return false
	var code := int(res[1])
	return code >= 200 and code < 300


## ── 离线队列 ──────────────────────────────────────────────────
func _queue(payload: Dictionary) -> String:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(QUEUE_DIR))
	var ts := int(Time.get_unix_time_from_system())
	var path := ""
	while path.is_empty() or FileAccess.file_exists(path):
		_queue_seq += 1
		path = "%s/%d_%08d.json" % [QUEUE_DIR, ts, _queue_seq]
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(JSON.stringify(payload))
	f.close()
	_trim_queue()
	return path


## 补发：一次只发一条（启动阶段不要在网络上逗留）。
func _flush_queue() -> void:
	var dir := DirAccess.open(QUEUE_DIR)
	if dir == null:
		return
	var names := dir.get_files()
	names.sort()
	for n in names:
		if not n.ends_with(".json"):
			continue
		var path := QUEUE_DIR + "/" + n
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			continue
		var txt := f.get_as_text()
		f.close()
		var data: Variant = _parse_json_quiet(txt)
		if typeof(data) != TYPE_DICTIONARY:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
			continue
		var payload: Dictionary = data
		if await _post(payload):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
			print("[EveReport] 补发成功：%s" % n)
		return


## 队列维护：过期清掉 + 只留最新 QUEUE_MAX 条。
func _trim_queue() -> void:
	var dir := DirAccess.open(QUEUE_DIR)
	if dir == null:
		return
	var now := int(Time.get_unix_time_from_system())
	var alive: Array[String] = []
	for n in dir.get_files():
		if not n.ends_with(".json"):
			continue
		var path := QUEUE_DIR + "/" + n
		var ts := int(n.get_basename().get_slice("_", 0))
		if ts <= 0 or now - ts > QUEUE_KEEP_SEC:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
			continue
		alive.append(n)
	if alive.size() <= QUEUE_MAX:
		return
	alive.sort()
	for i in range(0, alive.size() - QUEUE_MAX):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(QUEUE_DIR + "/" + alive[i]))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _started:
		mark_clean_exit()
