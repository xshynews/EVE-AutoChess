extends Node
## 客户端热更挂载器——autoload，必须排在 `EveBoot` 之前。
##
## 这里只做启动时挂载：
##   · 脚本包 `user://update.pck`（仅当版本标记高于基础包 code 时才挂）
##   · 路线 C 素材分块 `user://asset_chunks/*.pck`（按本地账单挂载）
## 更新检查、下载、校验、事务提交都在 `scripts/core/eve_update_ui.gd`。
##
## 为什么联网逻辑不放在这里（b39 事故）：autoload 在 pck 挂载前实例化，脚本
## 永远是基础包里的那一版，热更改不掉；更新界面必须由主菜单脚本 new 出来。
## ⇒ 不要在本文件重新加 `check()` / HTTPRequest / 下载逻辑，否则新完整包里会
##    出现两套更新检查，重复请求 version.json，也会让旧客户端行为更混乱。
##
## 挂载规则：
##   · 脚本包与素材分块路径互斥，先挂脚本包，再按文件名排序挂分块。
##   · 新完整包 base_code 变化时清空旧分块（新包已带那一版素材）。
##   · 连续 3 次没到主菜单就删掉脚本包与分块回退基础包（boot_fail 自愈）。
##   · 下载的包已做 SHA256 校验；这里只处理挂载失败/文件丢失的兜底。

const USER_PCK := "user://update.pck"
const ASSETS_PCK := "user://assets.pck"
const TMP_ASSETS_PCK := "user://assets.pck.part"
## 路线 C：素材分块目录 + 本地账单（<id>.pck，整文件替换）。
const CHUNK_DIR := "user://asset_chunks"
const CHUNK_STATE := "user://asset_chunks.json"
const CHUNK_SCHEMA := 1
## 脚本包版本标记：避免旧 EXE 留下的 update.pck 覆盖更新的完整包脚本。
const SCRIPT_MARKER := "user://update_script.json"
const STATE_PATH := "user://update_state.cfg"
## 连续多少次没进到主菜单就判包有毒。
const MAX_BOOT_FAIL := 3

## 主菜单仍连着这个信号和 status_text；本挂载器不再主动改状态（更新界面接管）。
signal changed
var status_text := ""


func _init() -> void:
	# ⚠️ 挂载必须最早：再晚一点别的脚本已经被实例化，挂上去也换不掉它们。
	_try_mount()


# ══════════════════════════════════════════════════════════════════
#  启动挂载
# ══════════════════════════════════════════════════════════════════

func _try_mount() -> void:
	# Source-tree runs must use the working tree. A downloaded player PCK can
	# otherwise silently replace edited scripts/scenes during local previews.
	if OS.has_feature("web") or OS.has_feature("editor"):
		return
	# 仅在提交被中断时读取基础包中的恢复逻辑，不缓存旧版更新界面。
	if FileAccess.file_exists("user://update_pending.json"):
		var recovery := ResourceLoader.load("res://scripts/core/eve_update_ui.gd", "", ResourceLoader.CACHE_MODE_IGNORE)
		if recovery == null or not recovery.recover_pending():
			push_error("热更事务尚未恢复，本次只使用基础包")
			return
	# ⚠️ 必须趁脚本包还没挂载时读基础包的 build_info：挂上脚本包后它会被覆盖。
	var base_code := int(build_info().get("code", 0))
	_ensure_chunk_state(base_code)
	# 路线 C 客户端只挂分块素材；旧的全量 assets.pck 不再挂载，顺手清掉省空间。
	_drop_pack(ASSETS_PCK)
	if FileAccess.file_exists(TMP_ASSETS_PCK):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP_ASSETS_PCK))
	# 旧完整包留下的 user://update.pck 可能比新完整包里的脚本旧；只有标记版本
	# 高于基础包 code 才挂载，否则丢掉（新 EXE 已经带了同版或更新的脚本）。
	var script_ok := false
	if FileAccess.file_exists(USER_PCK):
		var sc := _read_script_code()
		if sc > base_code:
			script_ok = true
		else:
			_drop_pack(USER_PCK)
			_drop_pack(SCRIPT_MARKER)
			print("[updater] 忽略不比基础包新的脚本包（base=%d pack=%d）" % [base_code, sc])
	var chunk_files := _chunk_files_from_state()
	if not script_ok and chunk_files.is_empty():
		return

	var st := _read_state()
	var fails := int(st.get("boot_fail", 0))
	if fails >= MAX_BOOT_FAIL:
		# 挂了包之后连续 3 次都没进到主菜单 ⇒ 扔掉回退基础包。
		_drop_pack(USER_PCK)
		_drop_pack(SCRIPT_MARKER)
		_clear_chunks()
		_write_chunk_state({"schema": CHUNK_SCHEMA, "base_code": base_code, "items": {}})
		_write_state({"boot_fail": 0})
		print("[updater] 热更包连续 %d 次启动失败，已删除并回退到本地版本" % fails)
		return

	# 先记账再挂载：万一挂完就崩，下次启动计数已经 +1 了。
	_write_state({"boot_fail": fails + 1})
	if script_ok:
		_mount_one(USER_PCK)
	for p in chunk_files:
		_mount_one(String(p))


func _mount_one(path: String) -> void:
	if not FileAccess.file_exists(path):
		return
	if ProjectSettings.load_resource_pack(path, true):
		print("[updater] 已挂载热更包 %s" % path)
	else:
		print("[updater] 挂载失败（包可能损坏）：%s" % path)
		_drop_pack(path)
		if path.begins_with(CHUNK_DIR + "/"):
			_forget_local_chunk(path.get_file())
		elif path == USER_PCK:
			# 后面仍要挂素材分块，只有安全抵达主菜单才清零。
			_drop_pack(SCRIPT_MARKER)


# ══════════════════════════════════════════════════════════════════
#  本地账单
# ══════════════════════════════════════════════════════════════════

static func _read_script_code() -> int:
	if not FileAccess.file_exists(SCRIPT_MARKER):
		return 0
	var f := FileAccess.open(SCRIPT_MARKER, FileAccess.READ)
	if f == null:
		return 0
	var marker := JSON.new()
	var err := marker.parse(f.get_as_text())
	f.close()
	if err != OK or not marker.data is Dictionary:
		return 0
	return int(marker.data.get("code", 0))


static func _read_chunk_state() -> Dictionary:
	if not FileAccess.file_exists(CHUNK_STATE):
		return {}
	var f := FileAccess.open(CHUNK_STATE, FileAccess.READ)
	if f == null:
		return {}
	var j := JSON.new()
	var err := j.parse(f.get_as_text())
	f.close()
	if err != OK or typeof(j.data) != TYPE_DICTIONARY:
		return {}
	return j.data as Dictionary


static func _write_chunk_state(state: Dictionary) -> void:
	var tmp := CHUNK_STATE + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(state))
	f.close()
	var dir := DirAccess.open("user://")
	if dir == null:
		return
	if dir.file_exists(CHUNK_STATE.get_file()):
		dir.remove(CHUNK_STATE.get_file())
	dir.rename(tmp.get_file(), CHUNK_STATE.get_file())


## 保证本地分块账本存在；换了新的完整包（base_code 变了）就清空旧分块。
## 同时修剪“账单有、文件没了”的条目，让更新界面下次重新下载。
static func _ensure_chunk_state(base_code: int) -> void:
	var st := _read_chunk_state()
	if int(st.get("schema", 0)) == CHUNK_SCHEMA and int(st.get("base_code", -1)) == base_code:
		_prune_missing_chunks(st)
		return
	_clear_chunks()
	_write_chunk_state({"schema": CHUNK_SCHEMA, "base_code": base_code, "items": {}})


static func _prune_missing_chunks(st: Dictionary) -> void:
	var items: Variant = st.get("items", {})
	if typeof(items) != TYPE_DICTIONARY:
		return
	var d: Dictionary = items as Dictionary
	var changed := false
	for cid in d.keys():
		var it: Variant = d[cid]
		var ok := false
		if typeof(it) == TYPE_DICTIONARY:
			var fname := String((it as Dictionary).get("file", ""))
			ok = fname != "" and fname.get_file() == fname and FileAccess.file_exists(CHUNK_DIR + "/" + fname)
		if not ok:
			d.erase(cid)
			changed = true
	if changed:
		st["items"] = d
		_write_chunk_state(st)


static func _clear_chunks() -> void:
	var dir := DirAccess.open(CHUNK_DIR)
	if dir == null:
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if not dir.current_is_dir() and (name.ends_with(".pck") or name.ends_with(".part")):
			dir.remove(name)
		name = dir.get_next()
	dir.list_dir_end()


static func _chunk_files_from_state() -> Array:
	var st := _read_chunk_state()
	var items: Variant = st.get("items", {})
	var out: Array = []
	if typeof(items) != TYPE_DICTIONARY:
		return out
	for cid in (items as Dictionary).keys():
		var it: Variant = (items as Dictionary)[cid]
		if typeof(it) != TYPE_DICTIONARY:
			continue
		var fname := String((it as Dictionary).get("file", ""))
		if fname == "" or fname.get_file() != fname:
			continue
		var path := CHUNK_DIR + "/" + fname
		if FileAccess.file_exists(path):
			out.append(path)
	out.sort()
	return out


## 挂载失败的分块从本地账单移除：下次更新检查会重新下载它（不静默缺模型）。
static func _forget_local_chunk(fname: String) -> void:
	var st := _read_chunk_state()
	var items: Variant = st.get("items", {})
	if typeof(items) != TYPE_DICTIONARY:
		return
	var d: Dictionary = items as Dictionary
	var changed := false
	for cid in d.keys():
		var it: Variant = d[cid]
		if typeof(it) == TYPE_DICTIONARY and String((it as Dictionary).get("file", "")) == fname:
			d.erase(cid)
			changed = true
	if changed:
		st["items"] = d
		_write_chunk_state(st)


static func _drop_pack(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


# ══════════════════════════════════════════════════════════════════
#  对外接口（主菜单 / 更新界面只能用 has_method 探测新能力）
# ══════════════════════════════════════════════════════════════════

## 老界面能力探测：支持全量素材包。
func supports_assets_pack() -> bool:
	return true


## 路线 C 能力探测：支持分块素材（chunks 清单）。老客户端的 EveUpdater 没有
## 这个方法，更新界面会自动退回旧的 assets 全量包逻辑。
func supports_asset_chunks() -> bool:
	return true


## 主菜单起来后调用：说明这次启动是好的，清掉失败计数。
func mark_boot_ok() -> void:
	var st := _read_state()
	if int(st.get("boot_fail", 0)) != 0:
		_write_state({"boot_fail": 0})


## 重启游戏（桌面端拉起新进程；移动端/网页直接退出，交由系统/玩家重开）。
func restart_app() -> void:
	if OS.has_feature("web"):
		return
	var boot := get_node_or_null("/root/EveBoot")
	if boot != null and boot.has_method("mark_clean_exit"):
		boot.mark_clean_exit()
	if not OS.has_feature("mobile") and not OS.has_feature("editor"):
		OS.create_instance(PackedStringArray())
	get_tree().quit()


## 当前生效的版本信息 `{version, code}`。已挂脚本包时读到的是脚本包里的那份。
static func build_info() -> Dictionary:
	var v := str(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	var c := 0
	if FileAccess.file_exists("res://build_info.json"):
		var f := FileAccess.open("res://build_info.json", FileAccess.READ)
		if f != null:
			var j := JSON.new()
			var ok := j.parse(f.get_as_text()) == OK
			f.close()
			if ok and typeof(j.data) == TYPE_DICTIONARY:
				v = String((j.data as Dictionary).get("version", v))
				c = int((j.data as Dictionary).get("code", 0))
	return {"version": v, "code": c}


static func _read_state() -> Dictionary:
	var cf := ConfigFile.new()
	if cf.load(STATE_PATH) != OK:
		return {}
	var d: Variant = cf.get_value("update", "state", {})
	return d if typeof(d) == TYPE_DICTIONARY else {}


static func _write_state(patch: Dictionary) -> void:
	var cur := _read_state()
	cur.merge(patch, true)
	var cf := ConfigFile.new()
	cf.set_value("update", "state", cur)
	cf.save(STATE_PATH)
