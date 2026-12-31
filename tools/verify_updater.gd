extends SceneTree
## 热更挂载器验收（`godot --headless --path . --script res://tools/verify_updater.gd`）
##
## 2026-12-31 路线 C 维护：autoload 只负责启动挂载，不再内嵌第二套更新检查/下载。
## 这里钉住：
##   ① 源码里没有 HTTPRequest / check() / download_update() 等旧联网逻辑（单一更新链路）
##   ② 能力探测与 build_info 正常
##   ③ 脚本包版本标记读取正常（旧 update.pck 不会覆盖新完整包）
##   ④ mark_boot_ok 能清零 boot_fail，changed 信号 / status_text 兼容字段仍在
## 真实 PCK 挂载与 base_code 清分块由独立临时工程测试覆盖（见 tools/verify_route_c 文档/记忆）。

const UP := preload("res://scripts/core/eve_updater.gd")
const SRC_PATH := "res://scripts/core/eve_updater.gd"
const MARKER_PATH := "user://update_script.json"
const STATE_PATH := "user://update_state.cfg"

var _fails := 0
var _checks := 0


func _init() -> void:
	var local := UP.build_info()
	print("[自检] 本地 code=%d version=%s" % [int(local.get("code", 0)), str(local.get("version", "?"))])
	_check_source()
	_check_api()
	_check_marker()
	_check_boot_state()
	print("")
	if _fails == 0:
		print("[自检] 全部通过")
	else:
		print("[自检] ✗ %d 条失败" % _fails)
	quit(0 if _fails == 0 else 1)


func _check_source() -> void:
	print("── 静态：单一更新链路 ──")
	var src := _strip_comments(FileAccess.get_file_as_string(SRC_PATH))
	_expect(not src.contains("HTTPRequest"), "① 挂载器不再发 HTTP 请求（更新只在 eve_update_ui.gd）")
	_expect(not src.contains("func check("), "① 挂载器不再内嵌 check()")
	_expect(not src.contains("download_update"), "① 挂载器不再内嵌 download_update()")
	_expect(not src.contains("pending_update"), "① 挂载器不再保存 pending_update")
	_expect(src.contains("supports_asset_chunks") and src.contains("supports_assets_pack"),
			"② 保留两个能力探测接口")
	_expect(src.contains("OS.has_feature(\"editor\")"),
			"③ 编辑器里不挂玩家热更包（直接跑源码树）")


func _check_api() -> void:
	print("── 对外接口 ──")
	var info: Dictionary = UP.build_info()
	_expect(int(info.get("code", 0)) > 0, "① build_info 能读到 code")
	_expect(String(info.get("version", "")) != "0.0.0", "① build_info 能读到 version")
	var u = UP.new()
	_expect(u.supports_assets_pack(), "② supports_assets_pack() 保持 true（老界面兼容）")
	_expect(u.supports_asset_chunks(), "② supports_asset_chunks() 为 true（路线 C）")
	_expect(u.has_signal("changed"), "③ changed 信号仍在（主菜单连接）")
	_expect(u.status_text == "", "③ status_text 默认空，主菜单状态行不显示")
	_expect(u.has_method("mark_boot_ok") and u.has_method("restart_app"),
			"④ mark_boot_ok / restart_app 仍在")
	u.free()


func _check_marker() -> void:
	print("── 脚本包版本标记 ──")
	var had := FileAccess.file_exists(MARKER_PATH)
	var backup := FileAccess.get_file_as_string(MARKER_PATH) if had else ""
	var f := FileAccess.open(MARKER_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"code": 57, "sha256": "abc"}))
	f.close()
	_expect(UP._read_script_code() == 57, "① 读到标记里的 code=57")
	f = FileAccess.open(MARKER_PATH, FileAccess.WRITE)
	f.store_string("not json")
	f.close()
	_expect(UP._read_script_code() == 0, "② 标记损坏按 0 处理（不会误挂旧包）")
	if had:
		f = FileAccess.open(MARKER_PATH, FileAccess.WRITE)
		f.store_string(backup)
		f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(MARKER_PATH))


func _check_boot_state() -> void:
	print("── 坏包自愈计数 ──")
	var had := FileAccess.file_exists(STATE_PATH)
	var backup := FileAccess.get_file_as_string(STATE_PATH) if had else ""
	UP._write_state({"boot_fail": 2})
	var u = UP.new()
	u.mark_boot_ok()
	var st: Dictionary = UP._read_state()
	_expect(int(st.get("boot_fail", -1)) == 0, "① mark_boot_ok() 把 boot_fail 清零")
	u.free()
	if had:
		var f := FileAccess.open(STATE_PATH, FileAccess.WRITE)
		f.store_string(backup)
		f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(STATE_PATH))


func _expect(cond: bool, msg: String) -> void:
	_checks += 1
	if cond:
		print("  ✓ %s" % msg)
	else:
		_fails += 1
		print("  ✗ %s" % msg)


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
