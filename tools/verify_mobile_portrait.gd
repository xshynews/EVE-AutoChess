extends SceneTree

## 手机端主菜单自检（横屏线，2027-01-02 用户定：本作是横屏游戏，不再走竖屏主菜单）。
## 钉住：
##   1) 手机端主菜单不再切竖屏（_portrait=false），保持 1920×1080 横屏设计基准；
##   2) 星舰万象棋菜单右侧三枚等大快捷入口（账号注册 / 联机大厅 / 新手教学视频）出现，
##      切到自走棋等其它模式时隐藏，不压卡片；
##   3) 账号 / 联机大厅入口能正常打开面板；
##   4) 默认「标准 6 人局」→「开始」可进星舰大厅；
##   5) 工程方向设置不是竖屏（project.godot 不再锁 portrait）。

const PORTRAIT := preload("res://scripts/mobile/eve_mobile_portrait.gd")
const SCALE := preload("res://scripts/ui/eve_ui_scale.gd")
const MENU_SCENE := "res://scenes/main_menu.tscn"

var _pass := 0
var _fail := 0

func _ok(c: bool, label: String) -> void:
	if c:
		_pass += 1
		print("PASS  ", label)
	else:
		_fail += 1
		print("FAIL  ", label)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	print("═══ 手机端主菜单 · 横屏线自检 ═══")
	# 1) 工程方向：不再是竖屏锁（0 = 横屏，缺省也是横屏）
	var orient := int(ProjectSettings.get_setting("display/window/handheld/orientation", 0))
	_ok(orient == 0, "工程方向设置 = 横屏（实际 %d）" % orient)
	# 竖屏标准模块还在（其它迁移预留），但主菜单不再采用它
	_ok(PORTRAIT.REF == Vector2(1080.0, 2340.0), "竖屏标准模块仍可加载（不被主菜单采用）")

	# 2) 手机模拟：走横屏主菜单，不切竖屏
	SCALE.force_mobile = true
	PORTRAIT.force_portrait = false
	var win := root
	win.size = Vector2i(2340, 1080)
	await process_frame
	win.content_scale_size = Vector2i(1920, 1080)
	await process_frame
	var os_env_old := OS.get_environment("STAR_CHESS_SESSION_PATH")
	OS.set_environment("STAR_CHESS_SESSION_PATH", "user://verify_mobile_landscape_session.json")

	var packed: PackedScene = load(MENU_SCENE)
	if packed == null:
		_ok(false, "加载主菜单场景")
		_finish()
		return
	var menu = packed.instantiate()
	root.add_child(menu)
	await process_frame
	await process_frame
	await process_frame

	_ok(menu.get("_portrait") == false, "手机端主菜单不再走竖屏分支（_portrait=false）")
	_ok(menu.get("_pt_margins") == null, "没有构建竖屏专用布局（_pt_margins 为空）")
	_ok(win.content_scale_size == Vector2i(1920, 1080), "主菜单保持 1920×1080 横屏设计基准")
	_ok(menu.get("_content") is Control and menu.get("_strip_row") is GridContainer,
			"横屏主菜单内容层与模式卡片区已构建")
	_ok(menu.call("_content_id") == "starchess_std",
			"默认选中星舰万象棋「标准 6 人局」（实际 %s）" % String(menu.call("_content_id")))

	# 3) 星舰快捷入口：三个等大方框，默认可见
	var quick: VBoxContainer = menu.get("_quick_box") as VBoxContainer
	_ok(quick != null, "主菜单存在星舰快捷入口列")
	if quick != null:
		_ok(quick.visible, "默认星舰菜单下快捷入口可见")
		_ok(quick.get_child_count() == 3, "快捷入口 = 3 个方框（实际 %d）" % quick.get_child_count())
		var labels: Array = []
		var size0 := Vector2.ZERO
		var same_size := true
		for c in quick.get_children():
			if c is Button:
				labels.append((c as Button).text)
				if size0 == Vector2.ZERO:
					size0 = (c as Button).size
				elif not (c as Button).size.is_equal_approx(size0):
					same_size = false
		_ok(labels == ["账号注册", "联机大厅", "新手教学视频"], "三框文案正确（%s）" % str(labels))
		_ok(same_size and size0.x > 0.0, "三框上下等大（%.0f×%.0f）" % [size0.x, size0.y])

	# 4) 切到自走棋 · 任务关卡（4 张难度卡会铺满右侧）⇒ 快捷入口隐藏；切回星舰 ⇒ 恢复
	var ac_idx: int = int(menu.call("_index_of_id", "campaign"))
	menu.call("_on_mode_pressed", ac_idx)
	await process_frame
	await process_frame
	_ok(menu.call("_content_id") == "campaign", "切到自走棋 → 任务关卡")
	_ok(quick != null and not quick.visible, "自走棋菜单下快捷入口隐藏（不压 4 张难度卡）")
	var sc_idx: int = int(menu.call("_index_of_id", "starchess_std"))
	menu.call("_on_mode_pressed", sc_idx)
	await process_frame
	await process_frame
	_ok(quick != null and quick.visible, "切回星舰万象棋 → 快捷入口重新显示")

	# 5) 账号注册 / 联机大厅入口能打开面板
	menu.call("_open_sc_account")
	await process_frame
	await process_frame
	var acc = menu.get("_sc_account")
	_ok(acc != null and bool(acc.visible), "点「账号注册」打开星舰账号面板")
	if acc != null and bool(acc.visible):
		acc.close()
	await process_frame
	menu.call("_open_sc_multiplayer")
	await process_frame
	await process_frame
	var mp = menu.get("_sc_mp")
	_ok(mp != null and bool(mp.visible), "点「联机大厅」打开联机大厅面板")
	if mp != null and bool(mp.visible):
		mp.close()
	await process_frame

	# 6) 真点「开始 · 标准 6 人局」→ 进星舰大厅
	_ok(menu.call("target_scene_for_start") == "res://scenes/starchess/sc_lobby.tscn",
			"标准 6 人局目标场景 = 星舰大厅")
	current_scene = menu
	menu.call("_on_start_pressed")
	await create_timer(1.4).timeout
	for i in 8:
		await process_frame
	_ok(current_scene != null and current_scene != menu
			and String(current_scene.scene_file_path) == "res://scenes/starchess/sc_lobby.tscn",
			"手机横屏主菜单「开始 · 标准 6 人局」正常进入星舰大厅（当前=%s）"
			% (String(current_scene.scene_file_path) if current_scene != null else "null"))
	_ok(win.content_scale_size == Vector2i(1920, 1080), "进入大厅后仍是 1920×1080 横屏基准")
	if current_scene != null and current_scene != menu:
		current_scene.queue_free()
		current_scene = null
	await process_frame

	if os_env_old.is_empty():
		OS.set_environment("STAR_CHESS_SESSION_PATH", "")
	else:
		OS.set_environment("STAR_CHESS_SESSION_PATH", os_env_old)
	if FileAccess.file_exists("user://verify_mobile_landscape_session.json"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://verify_mobile_landscape_session.json"))
	SCALE.force_mobile = false
	PORTRAIT.force_portrait = false
	_finish()


func _finish() -> void:
	print("═══ MOBILE_PORTRAIT RESULT passed=%d failed=%d ═══" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)
