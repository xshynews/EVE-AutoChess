extends SceneTree

## 手机竖屏线 · 标准与主菜单自检（不依赖真机，force_mobile + 竖屏标准模拟）。
## 钉住：
##   1) 竖屏设计基准 1080×2340 = 19.5:9（份额最高），触控/字号达到手机可读可点；
##   2) 主菜单在竖屏标准下是手机长条布局：模式 Tab、子 Tab、卡片、底部主按钮；
##   3) 各模式切换/选择/未开放提示/版权页都可用；
##   4) 离开主菜单后窗口恢复 1920×1080 横屏基准（未迁移场景不被裁坏）；
##   5) PC 端 is_active() 恒 false，且不改任何桌面窗口参数。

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
	print("═══ 手机竖屏标准 · 主菜单自检 ═══")
	# 1) 标准本身
	_ok(PORTRAIT.REF == Vector2(1080.0, 2340.0), "竖屏设计基准 1080×2340")
	_ok(absf(PORTRAIT.RATIO - 19.5 / 9.0) < 0.0001, "基准比例 19.5:9（StatCounter 中国份额最高）")
	_ok(PORTRAIT.TOUCH_MIN >= 112.0 and PORTRAIT.TOUCH_PRIMARY >= 136.0, "触控最小高度 ≥112 / 主按钮 ≥136")
	_ok(PORTRAIT.FS_BODY >= 38 and PORTRAIT.FS_MICRO >= 24, "竖屏正文字号 ≥38 / 最小说明 ≥24")
	var metrics := PORTRAIT.reference_metrics()
	_ok(int(metrics.get("fs_body", 0)) == 38 and float(metrics.get("margin", 0.0)) == 48.0, "reference_metrics 口径一致")

	# 2) PC 端：不激活竖屏，也不动窗口参数
	SCALE.force_mobile = false
	PORTRAIT.force_portrait = false
	_ok(not PORTRAIT.is_active(), "PC：竖屏标准不激活")
	var win := root
	var old_size := win.content_scale_size
	PORTRAIT.restore_legacy(win)
	_ok(win.content_scale_size == Vector2i(1920, 1080), "PC：恢复旧基准仍是 1920×1080")

	# 3) 竖屏激活（无头模拟）
	SCALE.force_mobile = true
	_ok(PORTRAIT.is_active(), "手机：竖屏标准激活")
	# 让根窗口预览成 1080×2340 的典型手机（无头窗口可设 size）
	win.size = Vector2i(1080, 2340)
	await process_frame
	win.content_scale_size = Vector2i(1920, 1080)
	await process_frame

	# 备份热更状态文件：下面会写入 boot_fail=2，验证竖屏主菜单走完后会把它清零（否则会触发热更回滚）
	var had_state := FileAccess.file_exists("user://update_state.cfg")
	var state_bak := FileAccess.get_file_as_bytes("user://update_state.cfg") if had_state else PackedByteArray()
	var state_cf := ConfigFile.new()
	state_cf.load("user://update_state.cfg")
	var state_d: Dictionary = state_cf.get_value("update", "state", {})
	if typeof(state_d) != TYPE_DICTIONARY:
		state_d = {}
	state_d["boot_fail"] = 2
	state_cf.set_value("update", "state", state_d)
	state_cf.save("user://update_state.cfg")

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

	_ok(win.content_scale_size == Vector2i(1080, 2340), "进入主菜单：窗口切到 1080×2340 竖屏基准")
	_ok(win.content_scale_mode == Window.CONTENT_SCALE_MODE_CANVAS_ITEMS and win.content_scale_aspect == Window.CONTENT_SCALE_ASPECT_EXPAND, "竖屏基准：canvas_items + expand")
	_ok(menu.get("_portrait") == true, "主菜单识别为竖屏分支（_portrait=true）")
	_ok(menu.has_method("_pt_refresh"), "竖屏主菜单构建逻辑存在")
	var state_after := ConfigFile.new()
	state_after.load("user://update_state.cfg")
	var state_after_d: Dictionary = state_after.get_value("update", "state", {})
	_ok(int(state_after_d.get("boot_fail", -1)) == 0, "竖屏主菜单完成后清零 boot_fail（防热更包被误回滚）")
	var top_btns: Dictionary = menu.get("_pt_top_btns")
	_ok(top_btns.size() == 4, "一级模式 Tab = 4（星舰/自走棋/娱乐总汇/版权声明），实际 %d" % top_btns.size())
	for id in top_btns.keys():
		var b: Button = top_btns[id]
		_ok(b.size.y >= 112.0, "一级 Tab 高度≥112（%s，实际 %.0f）" % [str(id), b.size.y])
	var sub_btns: Dictionary = menu.get("_pt_sub_btns")
	_ok(sub_btns.size() == 3, "自走棋默认子 Tab = 3（任务关卡/无尽/联机对战），实际 %d" % sub_btns.size())
	var cta: Button = menu.get("_pt_cta")
	_ok(cta != null and cta.size.y >= 136.0, "底部主按钮高度≥136（实际 %.0f）" % (cta.size.y if cta else 0.0))
	_ok(cta.text.begins_with("开始 · "), "主按钮带所选卡片名（%s）" % cta.text)
	var cards_box: VBoxContainer = menu.get("_pt_cards_box")
	_ok(cards_box != null and cards_box.get_child_count() == 4, "任务关卡卡片 = 4（四档难度）")
	var title_lb: Label = menu.get("_pt_title")
	_ok(title_lb != null and title_lb.get_theme_font_size("font_size") >= 64, "页面标题字号 ≥64")
	if cards_box != null and cards_box.get_child_count() > 0:
		var c0: Control = cards_box.get_child(0)
		_ok(c0.size.y >= 206.0, "卡片高度 ≥206（实际 %.0f）" % c0.size.y)
	# 选择第二档难度
	menu.call("_pt_select_card", 1)
	await process_frame
	_ok(int(menu.get("_pick").get(menu.call("_content_id"), 0)) == 1, "点击卡片后选中下标更新")
	_ok(cta.text.contains(String(menu.call("_card_txt", (menu.call("_cards_of", menu.get("_mode_idx")))[1], "name"))), "主按钮跟随所选难度")

	# 星舰万象棋 → 标准 6 人局
	menu.call("_pt_on_top", "starchess")
	await process_frame
	_ok(menu.call("_content_id") == "starchess_std", "点「星舰万象棋」默认进标准 6 人局")
	_ok((menu.get("_pt_sub_btns") as Dictionary).size() == 2, "星舰子 Tab = 2（标准/图鉴）")
	_ok(menu.call("target_scene_for_start") == "res://scenes/starchess/sc_lobby.tscn", "标准 6 人局目标场景 = 星舰大厅")
	_ok(cta.text.contains("标准 6 人局"), "主按钮显示标准 6 人局")
	# 万象棋图鉴
	menu.call("_pt_on_sub", "starchess_codex")
	await process_frame
	_ok(menu.call("_content_id") == "starchess_codex", "切到万象棋图鉴")
	_ok(cta.text.contains("图鉴"), "图鉴主按钮文案正确")
	# 娱乐总汇 → 斗地主可点，川麻未开放
	menu.call("_pt_on_top", "cardroom")
	await process_frame
	_ok(cards_box.get_child_count() == 4, "娱乐总汇卡片 = 4")
	menu.call("_pt_select_card", 0)
	await process_frame
	_ok(cta.text.contains("斗地主"), "斗地主按钮显示正确")
	_ok(menu.call("target_scene_for_start") == "res://scenes/doudizhu.tscn", "斗地主目标场景正确")
	menu.call("_pt_select_card", 1)
	await process_frame
	_ok(cta.text.begins_with("敬请期待"), "未开放玩法显示「敬请期待」而非假装可玩")
	_ok(menu.call("target_scene_for_start") == "", "未开放玩法无目标场景")
	menu.call("_on_start_pressed")
	await process_frame
	var msg: Label = menu.get("_pt_msg")
	_ok(msg != null and msg.visible and msg.text.contains("开发中"), "点未开放玩法给明确提示（不静默）")
	# 版权声明
	menu.call("_pt_on_top", "credits")
	await process_frame
	var credits: VBoxContainer = menu.get("_pt_credits_box")
	_ok(credits != null and credits.visible and credits.get_child_count() >= 8, "版权声明页有内容（≥8 行）")
	_ok(not cards_box.visible and not (menu.get("_pt_bottom_cta") as Control).visible, "版权页隐藏卡片与开始按钮")
	# 回到任务关卡
	menu.call("_pt_on_top", "autochess")
	await process_frame
	_ok(menu.call("_content_id") == "campaign", "点「自走棋」默认回任务关卡")

	# 3b) 设置窗：在竖屏里必须能打开且有足够宽度、不超出视口
	menu.call("_toggle_settings")
	for i in 4:
		await process_frame
	var settings = menu.get("_settings")
	_ok(settings != null and settings.visible, "竖屏主菜单可打开设置窗")
	var sr: Rect2 = settings.get_global_rect()
	var vis0: Rect2 = root.get_visible_rect()
	_ok(sr.size.x >= 600.0, "设置窗宽度适配竖屏（%.0f ≥ 600）" % sr.size.x)
	_ok(sr.position.x >= -1.0 and sr.end.x <= vis0.end.x + 1.0, "设置窗横向在视口内（x=%.0f..%.0f / %.0f）" % [sr.position.x, sr.end.x, vis0.end.x])
	_ok(sr.position.y >= -1.0 and sr.end.y <= vis0.end.y + 1.0, "设置窗纵向在视口内（y=%.0f..%.0f / %.0f）" % [sr.position.y, sr.end.y, vis0.end.y])

	# 4) 布局兜底：主要按钮都在视口内（用当前可见矩形）
	var vis: Rect2 = root.get_visible_rect()
	_ok(cta.get_global_rect().end.y <= vis.end.y + 1.0, "主按钮在可见视口内（bottom=%.0f ≤ %.0f）" % [cta.get_global_rect().end.y, vis.end.y])
	_ok(cta.get_global_rect().position.y >= 0.0, "主按钮顶部非负")

	# 5) 竖屏主菜单真点「开始 · 标准 6 人局」→ 必须无错进星舰大厅，并恢复旧横屏基准
	menu.call("_pt_on_top", "starchess")
	await process_frame
	current_scene = menu
	menu.call("_on_start_pressed")
	await create_timer(1.4).timeout
	for i in 8:
		await process_frame
	_ok(current_scene != null and current_scene != menu and String(current_scene.scene_file_path) == "res://scenes/starchess/sc_lobby.tscn",
			"竖屏「开始 · 标准 6 人局」正常进入星舰大厅（当前=%s）" % (String(current_scene.scene_file_path) if current_scene != null else "null"))
	_ok(win.content_scale_size == Vector2i(1920, 1080), "离开竖屏主菜单：恢复 1920×1080 旧基准")
	_ok(win.content_scale_factor == 1.0, "恢复后 content_scale_factor = 1.0")
	if current_scene != null and current_scene != menu:
		current_scene.queue_free()
		current_scene = null
	await process_frame

	# 还原热更状态文件
	if had_state:
		var fw := FileAccess.open("user://update_state.cfg", FileAccess.WRITE)
		if fw != null:
			fw.store_buffer(state_bak)
			fw.close()
	elif FileAccess.file_exists("user://update_state.cfg"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://update_state.cfg"))

	SCALE.force_mobile = false
	PORTRAIT.force_portrait = false
	_finish()


func _finish() -> void:
	print("═══ MOBILE_PORTRAIT RESULT passed=%d failed=%d ═══" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)
