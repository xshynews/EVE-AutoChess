extends Node

## EVE 自走棋 —— 客户端自更新检查器（主菜单侧，不依赖任何 autoload 新成员）
##
##  ⚠️ 整条链路必须在主菜单自己 new 出来的普通 Node 上：EveUpdater 是 autoload，
##  它的脚本在 pck 挂载前就定了；本文件会被脚本包覆盖，所以以后能靠热更改。
##  ⛔ 不访问旧客户端上可能不存在的 EveUpdater 成员（用 has_method 探测能力）。
##
##  ── 路线 C：脚本包 + 素材分块 ─────────────────────────────────
##  清单 version.json：
##    scripts → 一个脚本 PCK（scripts/data/build_info）
##    chunks  → {schema, items:[{id, code, content_sha, pkg, size, sha256, urls}]}
##    assets  → 旧的全量素材 PCK（只给不支持分块的老客户端做兼容回退）
##  每个素材分块是一个静止的小 PCK，包含 assets/*.import + .godot/imported
##  导入产物 + 没有 .import 的原始 json/md。客户端只下载 code 高于本地的分块，
##  下载到 user://update_stage/ 校验通过后一次性落盘并写 user://asset_chunks.json，
##  重启后 EveUpdater 按账单叠加挂载。
##
##  本地版本：
##    scripts.code  ← res://build_info.json（脚本包挂载后是新版本）
##    分块 base_code ← user://asset_chunks.json 的 base_code（EveUpdater 启动时、
##                    挂脚本包之前记下基础 EXE/APK 的 build_info.code）
##    chunks[cid]   ← 本地分块账本里该块 code；没有记录就按 base_code
##  老客户端（EveUpdater 没有 supports_asset_chunks）自动退回旧的 assets 全量包。

const META_URL := "https://xshy.top/update/version.json"
const USER_PCK := "user://update.pck"
const ASSETS_PCK := "user://assets.pck"
const ASSETS_INFO_PATH := "res://assets/build_info.json"
const JOURNAL := "user://update_pending.json"
const STAGE_DIR := "user://update_stage"
const CHUNK_DIR := "user://asset_chunks"
const CHUNK_STATE := "user://asset_chunks.json"
const CHUNK_SCHEMA := 1
const SCRIPT_MARKER := "user://update_script.json"

const REQ_TIMEOUT := 8.0
const POLL_SEC := 0.25

## 发现新版本，问玩家要不要下。`size_mb` 由清单算，未知时 <= 0。
signal asked(cur: String, new_ver: String, size_mb: float)
## 进度。`allow_dismiss` 保留给旧面板 API 兼容；当前下载都由本检查器发起。
signal progressed(pct: float, done: int, total: int, allow_dismiss: bool)
## 包已就位，重启生效。
signal ready_to_restart(ver: String)
## 失败。`msg` 是给玩家看的一行中文。
signal failed(msg: String, cur: String, new_ver: String)

var cur_ver := ""
var new_ver := ""

var _cur_code := 0
var _cur_assets_code := 0
var _new_code := 0
var _new_assets_code := 0

## 下载任务队列。每项 `{kind, id, code, urls, size, sha, dst, tmp, ready, staged}`。
## ready = 本地已有匹配最终文件（下过但没重启）；staged = 本次已下到暂存区待一起提交。
var _jobs: Array = []
var _job_idx := 0
var _job: Dictionary = {}
var _total_size := 0
var _done_size := 0

## 本次清单是否是分块模式，以及清单里的全部分块（提交账单要用，包含未变化的块）。
var _remote_chunk_mode := false
var _remote_chunk_items: Array = []


var _asked := false
var _finished := false
var _http: HTTPRequest = null
var _dl_idx := 0
var _poll := 0.0
var _last_pct := -1
var _last_bytes := -1
var _auto_dl := false


func _ready() -> void:
	set_process(false)


# ══════════════════════════════════════════════════════════════════
#  对外
# ══════════════════════════════════════════════════════════════════

func start() -> void:
	var info := read_build_info()
	cur_ver = String(info.get("version", "0.0.0"))
	_cur_code = int(info.get("code", 0))
	_cur_assets_code = read_assets_code(_cur_code)
	_request_meta()


func read_build_info() -> Dictionary:
	if not FileAccess.file_exists("res://build_info.json"):
		return {"version": String(ProjectSettings.get_setting("application/config/version", "0.0.0")),
				"code": 0}
	var f := FileAccess.open("res://build_info.json", FileAccess.READ)
	if f == null:
		return {"version": "0.0.0", "code": 0}
	var v: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(v) != TYPE_DICTIONARY:
		return {"version": "0.0.0", "code": 0}
	return v as Dictionary


## 兼容旧的全量素材包版本读取（只给老 EveUpdater 的回退路径用）。
static func read_assets_code(fallback: int) -> int:
	if not FileAccess.file_exists(ASSETS_INFO_PATH):
		return fallback
	var f := FileAccess.open(ASSETS_INFO_PATH, FileAccess.READ)
	if f == null:
		return fallback
	var v: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(v) != TYPE_DICTIONARY:
		return fallback
	return int((v as Dictionary).get("code", fallback))


func _autoload_has_assets_support() -> bool:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return false
	var node := tree.root.get_node_or_null("EveUpdater")
	return node != null and node.has_method("supports_assets_pack")


## 路线 C 能力探测：老客户端的 EveUpdater 没有 supports_asset_chunks，
## 自动走旧 assets 全量包（或跳过），不会下永远挂不上的分块。
func _autoload_has_chunk_support() -> bool:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return false
	var node := tree.root.get_node_or_null("EveUpdater")
	return node != null and node.has_method("supports_asset_chunks")


func restart_app() -> void:
	if OS.has_feature("web"):
		return
	if OS.has_feature("editor"):
		quit_game()
		return
	if OS.has_feature("mobile"):
		quit_game()
		return
	_mark_clean_exit()
	OS.create_instance(OS.get_cmdline_args())
	get_tree().quit()


func _mark_clean_exit() -> void:
	var boot := get_node_or_null("/root/EveBoot")
	if boot != null and boot.has_method("mark_clean_exit"):
		boot.mark_clean_exit()
	else:
		# 旧完整包的 EveBoot 没有退出钩子。
		load("res://scripts/core/eve_report.gd").mark_clean_exit()


func quit_game() -> void:
	var t := get_tree()
	if t != null:
		_mark_clean_exit()
		t.quit()


# ══════════════════════════════════════════════════════════════════
#  拉清单
# ══════════════════════════════════════════════════════════════════

func _request_meta() -> void:
	# 旧完整包尚未在挂载器中处理事务，规划任务前也要检查一次。
	if not recover_pending():
		_fail_meta("无法恢复上次更新，请检查存储空间后重试")
		return
	_http = HTTPRequest.new()
	_http.timeout = REQ_TIMEOUT
	add_child(_http)
	_http.request_completed.connect(_on_meta_done)
	if _http.request(META_URL) != OK:
		_fail_fetch()


func _fail_fetch() -> void:
	if not _asked and not _auto_dl:
		_cleanup()
		_jobs.clear()
		print("[updater] 启动检查无法获取更新清单，继续离线运行")
		return
	_fail_meta("无法获取更新清单，请检查网络后重试")


func _fail_meta(msg: String) -> void:
	_cleanup()
	_jobs.clear()
	_auto_dl = false
	failed.emit(msg, cur_ver, new_ver)


static func _valid_number(value: Variant) -> bool:
	return (value is int or value is float) and value >= 0 and value == int(value)


static func _valid_pack(spec: Dictionary, require_sha: bool) -> bool:
	var sha: Variant = spec.get("sha256", "")
	if not sha is String or not _valid_number(spec.get("size")) or spec["size"] == 0:
		return false
	return (not require_sha and sha == "") or (sha.length() == 64 and sha.is_valid_hex_number(false))


func _on_meta_done(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_fail_fetch()
		return
	var meta_json := JSON.new()
	var meta: Variant = meta_json.data if meta_json.parse(body.get_string_from_utf8()) == OK else null
	if not meta is Dictionary or not meta.get("version") is String:
		_fail_meta("更新清单格式错误，请稍后重试")
		return
	new_ver = meta.version
	var scripts_spec: Variant = meta.get("scripts", meta.get("pck", {}))
	var assets_spec: Variant = meta.get("assets", {})
	if not scripts_spec is Dictionary or not assets_spec is Dictionary \
			or not _valid_number(scripts_spec.get("code", meta.get("code"))) \
			or not _valid_number(assets_spec.get("code", 0)):
		_fail_meta("更新包信息不完整，请稍后重试")
		return

	# 校验完所有包后才公开队列。旧清单没有 chunks 时保留本地账本。
	var jobs: Array = []
	var items: Array = []
	var supports_chunks := _autoload_has_chunk_support()
	var chunk_mode: bool = supports_chunks and meta.has("chunks")
	_new_code = int(scripts_spec.get("code", meta.get("code")))
	if _new_code > _cur_code:
		if not _valid_pack(scripts_spec, false) or _pick_urls(scripts_spec).is_empty():
			_fail_meta("脚本包信息不完整，请稍后重试")
			return
		jobs.append(_make_job("scripts", scripts_spec, _new_code, USER_PCK, STAGE_DIR + "/scripts.part"))

	if chunk_mode:
		var chunks: Variant = meta.chunks
		if not chunks is Dictionary or chunks.get("schema", CHUNK_SCHEMA) != CHUNK_SCHEMA \
				or not chunks.get("items") is Array:
			_fail_meta("更新清单里的素材分块格式错误，请稍后重试")
			return
		items = chunks.items
		var lst := _read_chunk_state()
		var plan := _plan_chunk_jobs(items, lst, _local_base_code(lst))
		if not plan.bad.is_empty():
			_fail_meta("更新清单里的素材分块信息不完整，请稍后重试")
			return
		for jd in plan.jobs:
			var spec := {"urls": jd.urls, "size": jd["size"], "sha256": jd.sha}
			var job := _make_job("chunk", spec, jd.code, jd.dst, jd.tmp)
			job["id"] = jd.id
			jobs.append(job)
	elif not supports_chunks and _autoload_has_assets_support():
		_new_assets_code = int(assets_spec.get("code", 0))
		if _new_assets_code > _cur_assets_code:
			if not _valid_pack(assets_spec, false) or _pick_urls(assets_spec).is_empty():
				_fail_meta("素材包信息不完整，请稍后重试")
				return
			jobs.append(_make_job("assets", assets_spec, _new_assets_code,
					ASSETS_PCK, STAGE_DIR + "/assets.part"))

	_cleanup()
	_remote_chunk_mode = chunk_mode
	_remote_chunk_items = items
	_jobs = jobs
	if _jobs.is_empty():
		if _auto_dl:
			_fail_meta("暂无可下载的更新")
		return

	_total_size = 0
	for j in _jobs:
		_total_size += int(j.get("size", 0))

	# 本地已有全部匹配包（下载完没重启）⇒ 直接提示重启，不再下一遍。
	var all_ready := true
	for j in _jobs:
		if not bool(j.get("ready", false)):
			all_ready = false
			break
	if all_ready:
		_auto_dl = false
		_commit_all()
		return
	if _auto_dl:
		_auto_dl = false
		begin_download()
		return
	_asked = true
	asked.emit(cur_ver, new_ver, float(_total_size) / 1048576.0)


func _make_job(kind: String, spec: Dictionary, remote_code: int, dst: String, tmp: String) -> Dictionary:
	var j := {
		"kind": kind, "id": "", "code": remote_code, "urls": _pick_urls(spec),
		"size": int(spec.get("size", 0)), "sha": String(spec.get("sha256", "")).to_lower(),
		"dst": dst, "tmp": tmp, "ready": false, "staged": false,
	}
	var size := int(j["size"])
	var sha := String(j["sha"])
	var lb := _file_size(dst)
	if size > 0 and lb == size:
		if sha == "" or _sha256_file(dst) == sha:
			j["ready"] = true
	return j


# ══════════════════════════════════════════════════════════════════
#  路线 C：素材分块计划 / 本地账本
# ══════════════════════════════════════════════════════════════════

static func _safe_chunk_id(id: String) -> String:
	var out := ""
	for i in id.length():
		var ch := id.unicode_at(i)
		if (ch >= 48 and ch <= 57) or (ch >= 65 and ch <= 90) or (ch >= 97 and ch <= 122) or ch == 95 or ch == 45:
			out += id[i]
		else:
			out += "_"
	if out.length() > 72:
		out = out.substr(0, 72)
	if out != id:
		out += "-" + id.sha256_text().substr(0, 8)
	return out


func _read_chunk_state() -> Dictionary:
	if not FileAccess.file_exists(CHUNK_STATE):
		return {}
	var f := FileAccess.open(CHUNK_STATE, FileAccess.READ)
	if f == null:
		return {}
	var v: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(v) != TYPE_DICTIONARY:
		return {}
	return v as Dictionary


func _local_base_code(st: Dictionary) -> int:
	if st.has("base_code"):
		return int(st.get("base_code", 0))
	return int(read_build_info().get("code", 0))


## 根据清单分块与本地账本决定要下哪些块（纯逻辑，不碰文件，方便自检）。
func _plan_chunk_jobs(items: Array, local_state: Dictionary, base_code: int) -> Dictionary:
	var local_items: Dictionary = {}
	var li: Variant = local_state.get("items", {})
	if typeof(li) == TYPE_DICTIONARY:
		local_items = li as Dictionary
	var jobs: Array = []
	var bad: Array = []
	var seen := {}
	for raw in items:
		if not raw is Dictionary or not raw.get("id") is String or not _valid_number(raw.get("code")):
			bad.append("invalid")
			continue
		var item: Dictionary = raw
		var cid := String(item.id)
		var safe := _safe_chunk_id(cid)
		if cid.is_empty() or seen.has(safe.to_lower()):
			bad.append(cid)
			continue
		seen[safe.to_lower()] = true
		var code := int(item.code)
		var local_code := base_code
		if local_items.has(cid) and typeof(local_items[cid]) == TYPE_DICTIONARY:
			local_code = int((local_items[cid] as Dictionary).get("code", base_code))
		if code <= local_code:
			continue
		var urls := _pick_urls(item)
		if urls.is_empty() or not _valid_pack(item, true):
			bad.append(cid)
			continue
		var sha := String(item.sha256).to_lower()
		var size := int(item["size"])
		jobs.append({
			"kind": "chunk", "id": cid, "code": code, "urls": urls, "size": size, "sha": sha,
			"dst": CHUNK_DIR + "/" + safe + ".pck",
			"tmp": STAGE_DIR + "/chunk_" + safe + ".part",
		})
	return {"jobs": jobs, "bad": bad}


## 提交后本地账本应该长什么样（纯逻辑）。只记录 code > base_code 的块；
## 随基础包发布的块（code <= base_code）不需要本地文件，直接省略。
func _merge_chunk_state(remote_items: Array, old_state: Dictionary, jobs: Array) -> Dictionary:
	var base_code := int(old_state.get("base_code", _cur_code))
	var old_items: Dictionary = {}
	var oi: Variant = old_state.get("items", {})
	if typeof(oi) == TYPE_DICTIONARY:
		old_items = oi as Dictionary
	var job_by_id := {}
	for j in jobs:
		if typeof(j) == TYPE_DICTIONARY and String((j as Dictionary).get("kind", "")) == "chunk":
			job_by_id[String((j as Dictionary).get("id", ""))] = j
	var out_items := {}
	for raw in remote_items:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var item: Dictionary = raw as Dictionary
		var cid := String(item.get("id", ""))
		if cid == "":
			continue
		var code := int(item.get("code", 0))
		if code <= base_code:
			continue
		if job_by_id.has(cid):
			var safe := _safe_chunk_id(cid)
			out_items[cid] = {"code": code, "file": safe + ".pck",
					"sha256": String(item.get("sha256", "")).to_lower()}
		elif old_items.has(cid) and typeof(old_items[cid]) == TYPE_DICTIONARY:
			var prev: Dictionary = old_items[cid] as Dictionary
			if int(prev.get("code", 0)) >= code:
				out_items[cid] = prev.duplicate(true)
	return {"schema": CHUNK_SCHEMA, "base_code": base_code, "items": out_items}


func _prune_old_chunks(merged: Dictionary) -> void:
	var items: Dictionary = merged.items
	var keep := {}
	for cid in items.keys():
		var it: Variant = items[cid]
		if typeof(it) == TYPE_DICTIONARY:
			keep[String((it as Dictionary).get("file", ""))] = true
	var cdir := DirAccess.open(CHUNK_DIR)
	if cdir != null:
		cdir.list_dir_begin()
		var n := cdir.get_next()
		while n != "":
			if not cdir.current_is_dir() and n.ends_with(".pck") and not keep.has(n):
				cdir.remove(n)
			n = cdir.get_next()
		cdir.list_dir_end()


# ══════════════════════════════════════════════════════════════════
#  下载（串行任务队列，先暂存后统一提交）
# ══════════════════════════════════════════════════════════════════

func begin_download() -> void:
	if _finished or _http != null:
		return
	if _jobs.is_empty():
		_auto_dl = true
		_request_meta()
		return
	_clean_stage()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(STAGE_DIR))
	_job_idx = 0
	_done_size = 0
	for j in _jobs:
		j["staged"] = false
	_start_job()


func _start_job() -> void:
	while _job_idx < _jobs.size():
		var j: Dictionary = _jobs[_job_idx]
		if bool(j.get("ready", false)) or bool(j.get("staged", false)):
			_done_size += int(j.get("size", 0))
			_job_idx += 1
			continue
		break
	if _job_idx >= _jobs.size():
		_commit_all()
		return
	_job = _jobs[_job_idx]
	var urls: Array = _job.get("urls", [])
	if urls.is_empty():
		_fail_job("更新包信息不完整，请重试")
		return
	_dl_idx = 0
	_download_next()


func _download_next() -> void:
	if _dl_idx >= int(_job.get("urls", []).size()):
		_fail_job("更新包下载失败，请检查网络后重试")
		return
	_cleanup()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(STAGE_DIR))
	_http = HTTPRequest.new()
	var size := int(_job.get("size", 0))
	_http.timeout = maxf(120.0, float(size) / 250000.0)
	_http.download_file = String(_job.get("tmp", STAGE_DIR + "/job.part"))
	add_child(_http)
	_http.request_completed.connect(_on_dl_done)
	var err := _http.request(String(_job["urls"][_dl_idx]))
	if err != OK:
		_dl_idx += 1
		_download_next()
		return
	_last_pct = -1
	_last_bytes = -1
	set_process(true)
	progressed.emit(float(_done_size) / float(maxi(_total_size, 1)), _done_size, _total_size, false)


func _on_dl_done(result: int, code: int, _h: PackedStringArray, _b: PackedByteArray) -> void:
	set_process(false)
	var tmp := String(_job.get("tmp", STAGE_DIR + "/job.part"))
	var size := int(_job.get("size", 0))
	var sha := String(_job.get("sha", ""))
	var ok := result == HTTPRequest.RESULT_SUCCESS and code == 200
	var got := _file_size(tmp)
	if ok and size > 0 and got == size and _verify_sha(tmp, sha):
		_job["staged"] = true
		_done_size += size
		_emit_pct(float(_done_size) / float(maxi(_total_size, 1)), _done_size, false)
		_cleanup()
		_job_idx += 1
		_start_job()
		return
	_cleanup()
	_remove_file(tmp)
	_dl_idx += 1
	_download_next()


# 账本、版本标记与 PCK 共用一次提交。先落盘撤销记录，再逐个替换；
# 删除记录才算提交成功。中途退出时由 EveUpdater 在挂载前恢复。
static func _stage_json(path: String, data: Dictionary) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	var bytes := JSON.stringify(data).to_utf8_buffer()
	f.store_buffer(bytes)
	f.flush()
	var ok := f.get_error() == OK and f.get_length() == bytes.size()
	f.close()
	return ok


static func _rollback(originals: Dictionary) -> bool:
	var restored := true
	for dst: String in originals:
		var bak := dst + ".bak"
		if originals[dst] and not FileAccess.file_exists(bak):
			continue # 还未替换，或已经恢复。
		if FileAccess.file_exists(dst) and DirAccess.remove_absolute(dst) != OK:
			restored = false
			continue
		if originals[dst] and DirAccess.rename_absolute(bak, dst) != OK:
			restored = false
	return restored and DirAccess.remove_absolute(JOURNAL) == OK


static func _valid_journal(pending: Variant) -> bool:
	if not pending is Dictionary or pending.is_empty():
		return false
	for dst: String in pending:
		if not pending[dst] is bool:
			return false
		if dst in [USER_PCK, ASSETS_PCK, SCRIPT_MARKER, CHUNK_STATE]:
			continue
		if dst.get_base_dir() != CHUNK_DIR or not dst.ends_with(".pck") or not dst.get_file().is_valid_filename():
			return false
	return true


static func recover_pending() -> bool:
	if not FileAccess.file_exists(JOURNAL):
		return true
	var journal := JSON.new()
	if journal.parse(FileAccess.get_file_as_string(JOURNAL)) == OK and _valid_journal(journal.data):
		return _rollback(journal.data)

	# 无法判断哪些包已替换。只清理已知的更新路径，绝不按损坏记录里的路径删文件。
	# 最后再移走日志，清理中断时下次启动仍会回退，避免挂载混合版本。
	push_warning("[updater] 更新记录损坏，回退到基础包")
	_clean_stage()
	var chunks := DirAccess.open(CHUNK_DIR)
	if chunks != null:
		for name in chunks.get_files():
			if name.ends_with(".pck") or name.ends_with(".pck.bak") or name.ends_with(".part"):
				chunks.remove(name)
	for path: String in [SCRIPT_MARKER, CHUNK_STATE, USER_PCK, ASSETS_PCK]:
		_remove_file(path + ".bak")
		_remove_file(path)
		if FileAccess.file_exists(path):
			return false
	return DirAccess.rename_absolute(JOURNAL, JOURNAL + ".corrupt") == OK


func _commit_all() -> void:
	if not recover_pending():
		_fail_job("无法恢复上次更新，请检查存储空间后重试")
		return
	DirAccess.make_dir_recursive_absolute(STAGE_DIR)
	var files := {}
	var marker := {}
	for j in _jobs:
		var dst := String(j.dst)
		if j.get("staged", false) and FileAccess.file_exists(j.tmp):
			files[dst] = j.tmp
		elif not j.get("ready", false) or not FileAccess.file_exists(dst):
			_fail_job("更新文件缺失，请重试")
			return
		if j.kind == "scripts":
			marker = {"code": j.get("code", 0), "sha256": j.get("sha", "")}

	var merged := {}
	if _remote_chunk_mode:
		merged = _merge_chunk_state(_remote_chunk_items, _read_chunk_state(), _jobs)
		files[CHUNK_STATE] = STAGE_DIR + "/chunks.json"
		if not _stage_json(files[CHUNK_STATE], merged):
			_fail_job("无法保存素材账本，请检查存储空间后重试")
			return
	if not marker.is_empty():
		files[SCRIPT_MARKER] = STAGE_DIR + "/script.json"
		if not _stage_json(files[SCRIPT_MARKER], marker):
			_fail_job("无法保存脚本版本，请检查存储空间后重试")
			return

	var originals := {}
	for dst: String in files:
		DirAccess.make_dir_recursive_absolute(dst.get_base_dir())
		# 上次提交成功后清理备份可能被打断。
		_remove_file(dst + ".bak")
		if FileAccess.file_exists(dst + ".bak"):
			_fail_job("无法清理更新备份，请重试")
			return
		originals[dst] = FileAccess.file_exists(dst)
	var journal_tmp := STAGE_DIR + "/pending.json"
	if not _stage_json(journal_tmp, originals) or DirAccess.rename_absolute(journal_tmp, JOURNAL) != OK:
		_fail_job("无法保存更新记录，请重试")
		return
	var ok := true
	for dst: String in files:
		if originals[dst] and DirAccess.rename_absolute(dst, dst + ".bak") != OK:
			ok = false
			break
		if DirAccess.rename_absolute(files[dst], dst) != OK:
			ok = false
			break
	if not ok or DirAccess.remove_absolute(JOURNAL) != OK:
		if not _rollback(originals):
			push_error("更新回滚未完成，保留备份待重启恢复")
		_fail_job("无法写入更新文件，请检查存储空间后重试")
		return

	for dst: String in files:
		_remove_file(dst + ".bak")
	if _remote_chunk_mode:
		_prune_old_chunks(merged)
	for j in _jobs:
		j["staged"] = false
		j["ready"] = true
	_reset_boot_fail()
	_clean_stage()
	_finished = true
	_cleanup()
	ready_to_restart.emit(new_ver)


func _fail_job(msg: String) -> void:
	set_process(false)
	_cleanup()
	_clean_stage()
	_auto_dl = false
	failed.emit(msg, cur_ver, new_ver)


static func _clean_stage() -> void:
	var dir := DirAccess.open(STAGE_DIR)
	if dir == null:
		return
	dir.list_dir_begin()
	var n := dir.get_next()
	while n != "":
		if not dir.current_is_dir():
			dir.remove(n)
		n = dir.get_next()
	dir.list_dir_end()


func _reset_boot_fail() -> void:
	if not FileAccess.file_exists("user://update_state.cfg"):
		return
	var f := FileAccess.open("user://update_state.cfg", FileAccess.READ)
	if f == null:
		return
	var txt := f.get_as_text()
	f.close()
	if txt.find("\"boot_fail\"") < 0:
		return
	var out := FileAccess.open("user://update_state.cfg", FileAccess.WRITE)
	if out == null:
		return
	out.store_string("[update]\n\nstate={\n\"boot_fail\": 0\n}\n")
	out.close()


# ══════════════════════════════════════════════════════════════════
#  轮询 / 校验 / 工具
# ══════════════════════════════════════════════════════════════════

func _process(delta: float) -> void:
	_poll += delta
	if _poll < POLL_SEC:
		return
	_poll = 0.0
	if _http != null and _http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		var done := _http.get_downloaded_bytes()
		if done > 0:
			_emit_pct(float(_done_size + done) / float(maxi(_total_size, 1)), _done_size + done, false)


func _emit_pct(pct: float, done: int, allow_dismiss: bool) -> void:
	var p := clampf(pct, 0.0, 1.0)
	var ip := int(round(p * 100.0))
	if ip == _last_pct and done == _last_bytes:
		return
	_last_pct = ip
	_last_bytes = done
	progressed.emit(p, done, _total_size, allow_dismiss)


func _verify_sha(path: String, sha: String) -> bool:
	if sha == "":
		return true
	return _sha256_file(path) == sha


func _sha256_file(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var ctx := HashingContext.new()
	if ctx.start(HashingContext.HASH_SHA256) != OK:
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	while f.get_position() < f.get_length():
		var chunk := f.get_buffer(65536)
		if chunk.is_empty():
			break
		ctx.update(chunk)
	f.close()
	return ctx.finish().hex_encode()


func _file_size(path: String) -> int:
	if not FileAccess.file_exists(path):
		return 0
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 0
	var n := int(f.get_length())
	f.close()
	return n


static func _remove_file(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _pick_urls(spec: Dictionary) -> Array:
	var out: Array = []
	var arr: Variant = spec.get("urls", [])
	if typeof(arr) == TYPE_ARRAY:
		for u in arr:
			if not u is String:
				continue
			var s := String(u).strip_edges()
			if (s.begins_with("https://") or s.begins_with("http://")) and not out.has(s):
				out.append(s)
	var one := str(spec.url).strip_edges() if spec.get("url") is String else ""
	if (one.begins_with("https://") or one.begins_with("http://")) and not out.has(one):
		out.append(one)
	return out


func _cleanup() -> void:
	if _http != null:
		_http.queue_free()
		_http = null


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_clean_stage()
