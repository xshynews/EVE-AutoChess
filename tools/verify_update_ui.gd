extends SceneTree

## 客户端自更新检查器验收（路线 C：脚本包 + 素材分块）
## 运行：godot --headless --path <proj> --script res://tools/verify_update_ui.gd
## 不联网：只测纯逻辑、清单解析和面板状态机。

const UPDATE_UI := preload("res://scripts/core/eve_update_ui.gd")
const UPDATE_PANEL := preload("res://scripts/ui/eve_update_panel.gd")

const PROJECT_FILE := "res://project.godot"
const UI_FILE := "res://scripts/core/eve_update_ui.gd"
const PANEL_FILE := "res://scripts/ui/eve_update_panel.gd"
const MENU_FILE := "res://scripts/eve_main_menu.gd"
const CHUNK_STATE_PATH := "user://asset_chunks.json"
const SCRIPT_MARKER_PATH := "user://update_script.json"

var _fails := 0
var _checks := 0


func _initialize() -> void:
	print("[自检] 更新检查器 / 素材分块 / 进度面板")
	print("")
	await _check_static()
	_check_logic()
	_check_commit()
	await _check_chunk_meta()
	await _check_panel()
	print("")
	if _fails == 0:
		print("[自检] 全部通过（%d 条）" % _checks)
	else:
		print("[自检] %d/%d 条失败" % [_fails, _checks])
	quit(0 if _fails == 0 else 1)


func _check_static() -> void:
	print("── 静态：不依赖 autoload 新成员 + 分块能力探测 ──")
	var ui := _strip_comments(_read(UI_FILE))
	_ok(not ui.contains("EveUpdater."),
			"① 检查器不访问 `EveUpdater.xxx`（老客户端上那些成员不存在）")
	_ok(ui.contains("supports_asset_chunks") and ui.contains("has_method"),
			"② 分块模式先 has_method 探测能力，老客户端自动回退 assets 全量逻辑")
	var autoload_block := _autoload_block()
	_ok(not autoload_block.contains("eve_update_ui.gd"),
			"③ 检查器不在 autoload 列表里（否则老客户端永远拿不到新逻辑）")
	var menu := _strip_comments(_read(MENU_FILE))
	var hits: Array = []
	for bad in ["EveUpdater.update_available", "EveUpdater.download_finished",
			"EveUpdater.pending_update", "EveUpdater.download_update"]:
		if menu.contains(bad):
			hits.append(bad)
	_ok(hits.is_empty(), "④ 主菜单不再访问 EveUpdater 的新成员（改走 eve_update_ui.gd）")
	_ok(menu.contains("UPDATE_UI.new()") and menu.contains("_start_update_check()"),
			"⑤ 主菜单确实 new 了检查器并启动检查")
	_ok(_read(PANEL_FILE).contains("extends Control"),
			"⑥ 面板 `extends Control`（⛔ 不是 Window）")
	_ok(not _read(UI_FILE).contains("class_name"),
			"⑦ 检查器没有 `class_name`（注册表跨 pck 边界同样不可靠）")
	var upd := _strip_comments(_read("res://scripts/core/eve_updater.gd"))
	_ok(upd.contains("func supports_asset_chunks()"),
			"⑧ EveUpdater 暴露 supports_asset_chunks() 能力接口")
	_ok(upd.contains("_chunk_files_from_state") and upd.contains("_ensure_chunk_state"),
			"⑨ EveUpdater 启动时按账单挂载分块，并在新完整包 base_code 变化时清旧分块")
	await _idle(1)


func _check_logic() -> void:
	print("")
	print("── 逻辑：取源 / 分块计划 / 账本合并 ──")
	var ui = UPDATE_UI.new()

	var urls: Array = ui._pick_urls({
		"urls": ["https://a/x.pck", "https://b/x.pck"],
		"url": "https://b/x.pck",
	})
	_ok(urls.size() == 2 and urls[0] == "https://a/x.pck" and urls[1] == "https://b/x.pck",
			"① 多源去重（数组去重后 2 条，单值不重复追加）")
	_ok(ui._pick_urls({"url": "http://c/x.pck"}).size() == 1,
			"② 兼容只有 `url` 的老清单格式")

	var path := "user://_verify_sha.txt"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("abc")
	f.close()
	_ok(ui._sha256_file(path) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
			"③ sha256(abc) 与标准值一致")
	_ok(ui._verify_sha(path, "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"),
			"③ 正确 sha 通过")
	_ok(not ui._verify_sha(path, "deadbeef"), "③ 错误 sha 被拒绝")
	_ok(ui._verify_sha(path, ""), "③ 清单没给 sha 时按旧格式兼容")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	_ok(ui._safe_chunk_id("models__amarr_small_control_tower") == "models__amarr_small_control_tower",
			"④ 合法分块 id 文件名保持稳定")
	var odd := ui._safe_chunk_id("../a b/c")
	_ok(not odd.contains("/") and not odd.contains(".") and not odd.contains(" "),
			"④ 非法分块 id 会被清洗（无路径穿越/空格）")

	var items: Array = [
		{"id": "models__new", "code": 60, "sha256": "aa".repeat(32), "size": 100, "urls": ["http://x/a.pck"]},
		{"id": "models__base", "code": 56, "sha256": "", "size": 0, "urls": []},
		{"id": "models__done", "code": 57, "sha256": "bb".repeat(32), "size": 50, "urls": ["http://x/c.pck"]},
		{"id": "models__bad", "code": 58, "sha256": "", "size": 10, "urls": ["http://x/d.pck"]},
		{"id": "models__ok2", "code": 59, "sha256": "cc".repeat(32), "size": 20, "url": "http://x/e.pck"},
	]
	var local := {"schema": 1, "base_code": 56, "items": {"models__done": {"code": 57, "file": "models__done.pck", "sha256": "bb".repeat(32)}}}
	var plan: Dictionary = ui._plan_chunk_jobs(items, local, 56)
	var jobs: Array = plan.get("jobs", [])
	var ids: Array = []
	for j in jobs:
		ids.append(String(j.get("id", "")))
	_ok(ids == ["models__new", "models__ok2"],
			"⑤ 只挑 code 高于本地的分块（基础包内/已下过的跳过）: %s" % [ids])
	_ok(Array(plan.get("bad", [])) == ["models__bad"],
			"⑤ code 变高但缺少 sha/size/url 的坏块被标成 bad，不静默跳过")
	_ok(String(jobs[0].get("dst", "")).begins_with("user://asset_chunks/") and String(jobs[0].get("tmp", "")).begins_with("user://update_stage/"),
			"⑤ 分块下载到 staging，最终落到 user://asset_chunks/")

	var merged: Dictionary = ui._merge_chunk_state(items, local, jobs)
	var mi: Dictionary = merged.get("items", {})
	_ok(int(merged.get("base_code", 0)) == 56 and int(merged.get("schema", 0)) == 1,
			"⑥ 合并账本保留 base_code / schema")
	_ok(mi.has("models__new") and String(mi["models__new"].get("file", "")) == "models__new.pck"
				and int(mi["models__new"].get("code", 0)) == 60,
			"⑥ 本次要下的分块进入账本（新 code + 文件名）")
	_ok(mi.has("models__ok2") and int(mi["models__ok2"].get("code", 0)) == 59,
			"⑥ 只给 url 的分块也进入账本")
	_ok(mi.has("models__done") and int(mi["models__done"].get("code", 0)) == 57,
			"⑥ 本地已较高的旧分块保留")
	_ok(not mi.has("models__base"), "⑥ 基础包已含的分块不写进本地账本（code <= base_code）")
	_ok(not mi.has("models__bad"), "⑥ 没有下载任务的坏块不写账本")

	# 全部任务都已就绪时 _commit_chunk_state 也只写账本，不联网
	ui._cur_code = 56
	ui.free()


## 落盘：只有全部暂存文件都在才移动；缺一个文件时旧文件保持原样、不发 ready。
func _check_commit() -> void:
	print("")
	print("── 落盘：暂存 → 最终文件 ──")
	var base := "user://_verify_commit"
	var had_marker := FileAccess.file_exists(SCRIPT_MARKER_PATH)
	var marker_backup := FileAccess.get_file_as_string(SCRIPT_MARKER_PATH) if had_marker else ""
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(base))
	for fn in ["a.pck", "a.part", "b.pck", "b.part"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(base + "/" + fn))
	var ui = UPDATE_UI.new()
	ui._remote_chunk_mode = false
	ui.new_ver = "9.9.9.9"
	var fired := {"ready": 0, "failed": 0}
	ui.ready_to_restart.connect(func(_v: String) -> void: fired["ready"] = int(fired["ready"]) + 1)
	ui.failed.connect(func(_m: String, _c: String, _n: String) -> void: fired["failed"] = int(fired["failed"]) + 1)
	for fn in ["a.part", "b.part"]:
		var f := FileAccess.open(base + "/" + fn, FileAccess.WRITE)
		f.store_string("NEW-" + fn)
		f.close()
	ui._jobs = [
		{"kind": "scripts", "id": "", "code": 9, "sha": "aa", "dst": base + "/a.pck", "tmp": base + "/a.part", "staged": true, "ready": false, "size": 8},
		{"kind": "scripts", "id": "", "code": 9, "sha": "aa", "dst": base + "/b.pck", "tmp": base + "/b.part", "staged": true, "ready": false, "size": 8},
	]
	ui._commit_all()
	_ok(FileAccess.file_exists(base + "/a.pck") and FileAccess.file_exists(base + "/b.pck"),
			"① 全部暂存完成后一起移动到最终文件")
	_ok(not FileAccess.file_exists(base + "/a.part") and not FileAccess.file_exists(base + "/b.part"),
			"① 暂存文件已清掉")
	_ok(int(fired["ready"]) == 1 and int(fired["failed"]) == 0, "① 成功发一次 ready_to_restart")
	var marker: Variant = JSON.parse_string(FileAccess.get_file_as_string(SCRIPT_MARKER_PATH))
	_ok(typeof(marker) == TYPE_DICTIONARY and int((marker as Dictionary).get("code", 0)) == 9,
			"① 脚本落盘后写入版本标记（供 EveUpdater 拒绝旧包覆盖）")

	# 第二个暂存文件缺失 ⇒ 预检失败，第一个旧文件保持旧内容
	fired["ready"] = 0
	fired["failed"] = 0
	var f2 := FileAccess.open(base + "/a.pck", FileAccess.WRITE)
	f2.store_string("OLD-A")
	f2.close()
	var f3 := FileAccess.open(base + "/a.part", FileAccess.WRITE)
	f3.store_string("NEW-A")
	f3.close()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(base + "/b.part"))
	ui._jobs = [
		{"kind": "scripts", "id": "", "dst": base + "/a.pck", "tmp": base + "/a.part", "staged": true, "ready": false, "size": 5},
		{"kind": "scripts", "id": "", "dst": base + "/b.pck", "tmp": base + "/b.part", "staged": true, "ready": false, "size": 5},
	]
	ui._commit_all()
	var old_txt := FileAccess.get_file_as_string(base + "/a.pck")
	_ok(int(fired["ready"]) == 0 and int(fired["failed"]) == 1 and old_txt == "OLD-A",
			"② 有暂存文件缺失 ⇒ 预检失败，旧文件不被覆盖、不发 ready")
	ui.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(base + "/a.pck"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(base + "/b.pck"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(base + "/a.part"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(base))
	if had_marker:
		var mf := FileAccess.open(SCRIPT_MARKER_PATH, FileAccess.WRITE)
		mf.store_string(marker_backup)
		mf.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRIPT_MARKER_PATH))


## 清单解析：分块能力存在时走 chunks，不再下旧 assets 全量包；坏分块清单明确失败。
func _check_chunk_meta() -> void:
	print("")
	print("── 清单：分块模式 / 坏清单 ──")
	var local := int(UPDATE_UI.new().read_build_info().get("code", 0))
	var had_state := FileAccess.file_exists(CHUNK_STATE_PATH)
	var backup := ""
	if had_state:
		backup = FileAccess.get_file_as_string(CHUNK_STATE_PATH)
	var f := FileAccess.open(CHUNK_STATE_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"schema": 1, "base_code": local, "items": {}}))
	f.close()

	# ① 正常分块清单：scripts + 1 个新分块；assets 即使 code 更高也不该走旧全量包
	var ui = UPDATE_UI.new()
	root.add_child(ui)
	await _idle(1)
	_ok(ui._autoload_has_chunk_support(), "① 当前 autoload 探测到 supports_asset_chunks")
	ui.cur_ver = "0.0.0"
	ui._cur_code = local
	ui._cur_assets_code = local
	var fired := {"asked": 0, "size": 0.0, "new": ""}
	ui.asked.connect(func(_c: String, n: String, s: float) -> void:
		fired["asked"] = int(fired["asked"]) + 1
		fired["size"] = s
		fired["new"] = n)
	var meta := {
		"version": "9.9.9.9", "code": local + 5,
		"scripts": {"code": local + 5, "size": 100, "sha256": "ab".repeat(32), "urls": ["http://127.0.0.1/s.pck"]},
		"assets": {"code": local + 4, "size": 999999, "sha256": "cd".repeat(32), "urls": ["http://127.0.0.1/a.pck"]},
		"chunks": {"schema": 1, "items": [
			{"id": "models__new", "code": local + 5, "content_sha": "x", "pkg": "m.pck",
			 "size": 123, "sha256": "ef".repeat(32), "urls": ["http://127.0.0.1/m.pck"]},
			{"id": "models__base", "code": local, "content_sha": "y", "pkg": "", "size": 0, "sha256": "", "urls": []},
		]},
	}
	ui._on_meta_done(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), JSON.stringify(meta).to_utf8_buffer())
	_ok(int(fired["asked"]) == 1 and String(fired["new"]) == "9.9.9.9",
			"① 分块清单触发一次 asked")
	_ok(absf(float(fired["size"]) - 223.0 / 1048576.0) < 0.0001,
			"① 询问显示大小 = 脚本包 + 需要的新分块（不含旧 assets 全量包）")
	var kinds: Array = []
	for j in ui._jobs:
		kinds.append("%s:%s" % [j.get("kind", ""), j.get("id", "")])
	_ok(kinds == ["scripts:", "chunk:models__new"],
			"① 分块模式任务只有 scripts + 变高的 chunk: %s" % [kinds])
	_ok(not ui._finished, "① 检测到更新后不自动开始下载/收尾")
	ui.free()
	await _idle(1)

	# ② 坏分块（code 变高却没 sha）⇒ 明确失败，不询问、不下载
	var ui2 = UPDATE_UI.new()
	root.add_child(ui2)
	await _idle(1)
	ui2.cur_ver = "0.0.0"
	ui2._cur_code = local
	ui2._cur_assets_code = local
	var fired2 := {"asked": 0, "failed": 0, "msg": ""}
	ui2.asked.connect(func(_c: String, _n: String, _s: float) -> void:
		fired2["asked"] = int(fired2["asked"]) + 1)
	ui2.failed.connect(func(msg: String, _c: String, _n: String) -> void:
		fired2["failed"] = int(fired2["failed"]) + 1
		fired2["msg"] = msg)
	var bad_meta := {
		"version": "9.9.9.9", "code": local + 1,
		"scripts": {"code": local + 1, "size": 100, "sha256": "ab".repeat(32), "urls": ["http://127.0.0.1/s.pck"]},
		"chunks": {"schema": 1, "items": [
			{"id": "models__broken", "code": local + 1, "pkg": "m.pck", "size": 5, "sha256": "", "urls": []},
		]},
	}
	ui2._on_meta_done(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), JSON.stringify(bad_meta).to_utf8_buffer())
	_ok(int(fired2["asked"]) == 0 and int(fired2["failed"]) == 1 and String(fired2["msg"]).contains("分块"),
			"② 坏分块清单明确 failed，不弹更新、不下载")
	ui2.free()
	await _idle(1)

	# ③ 老清单（没有 chunks 字段）兼容：仍然只按 scripts 询问
	var ui3 = UPDATE_UI.new()
	root.add_child(ui3)
	await _idle(1)
	ui3.cur_ver = "0.0.0"
	ui3._cur_code = local
	ui3._cur_assets_code = local
	var fired3 := {"asked": 0}
	ui3.asked.connect(func(_c: String, _n: String, _s: float) -> void:
		fired3["asked"] = int(fired3["asked"]) + 1)
	var old_meta := {
		"version": "9.9.9.9", "code": local + 1,
		"scripts": {"code": local + 1, "size": 100, "sha256": "ab".repeat(32), "urls": ["http://127.0.0.1/s.pck"]},
	}
	ui3._on_meta_done(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), JSON.stringify(old_meta).to_utf8_buffer())
	_ok(int(fired3["asked"]) == 1 and ui3._jobs.size() == 1 and String(ui3._jobs[0].get("kind", "")) == "scripts",
			"③ 没有 chunks 的清单仍能按 scripts 更新（兼容）")
	ui3.free()
	await _idle(1)

	# 恢复测试前的分块账本
	if had_state:
		var rf := FileAccess.open(CHUNK_STATE_PATH, FileAccess.WRITE)
		rf.store_string(backup)
		rf.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CHUNK_STATE_PATH))


func _check_panel() -> void:
	print("")
	print("── 面板：四态切换 ──")
	var panel = UPDATE_PANEL.new()
	root.add_child(panel)
	await _idle(1)
	_ok(not panel.is_open(), "① 初始不显示")
	panel.show_ask("0.14.10.5.35", "0.14.10.5.41", 1.12)
	_ok(panel.is_open() and panel._title_lb.text == "发现新版本", "② ask 态标题正确")
	_ok(panel._new_lb.text.contains("0.14.10.5.41") and panel._new_lb.text.contains("1.12 MB"),
			"② 新版本行含版本与体积")
	_ok(panel._cur_lb.text.contains("0.14.10.5.35") and not panel._bar.visible,
			"② 当前版本行正确，询问态不显示进度条")
	_ok(panel.get_node_or_null("Backdrop") != null, "② 有不透明全屏底 Backdrop")
	panel.show_progress("0.14.10.5.35", "0.14.10.5.41", false)
	_ok(panel._bar.visible, "③ 进度态显示进度条")
	panel.set_progress(0.43, 500000, 1169352)
	_ok(absf(panel._bar.value - 43.0) < 0.51 and panel._pct_lb.text == "43%", "③ 进度数值/文案正确")
	_ok(not panel._btn_secondary.visible and not panel._btn_primary.visible, "④ 下载中无退出入口")
	panel.show_ready("0.14.10.5.41")
	_ok(panel._title_lb.text == "更新已就绪" and panel._btn_primary.text == "立即重启", "⑤ 就绪态正确")
	panel.show_error("网络不给力", "0.14.10.5.35", "0.14.10.5.41")
	_ok(panel._title_lb.text == "更新失败" and panel._btn_primary.text == "重试", "⑥ 失败态正确")
	panel.close()
	_ok(not panel.is_open(), "⑦ close() 收起")
	panel.free()


func _idle(n: int) -> void:
	for _i in n:
		await process_frame


func _ok(cond: bool, label: String) -> void:
	_checks += 1
	if cond:
		print("  ✓ ", label)
	else:
		_fails += 1
		print("  ✗ ", label)


func _read(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var s := f.get_as_text()
	f.close()
	return s


func _strip_comments(src: String) -> String:
	var out := ""
	for line in src.split("\n"):
		var s := String(line)
		var q := s.find("\"")
		var h := s.find("#")
		if h >= 0 and (q < 0 or h < q):
			s = s.substr(0, h)
		out += s + "\n"
	return out


func _autoload_block() -> String:
	var proj := _read(PROJECT_FILE)
	var block := ""
	var inside := false
	for line in proj.split("\n"):
		var s := String(line).strip_edges()
		if s.begins_with("["):
			inside = s == "[autoload]"
			continue
		if inside and s != "":
			block += s + "\n"
	return block
