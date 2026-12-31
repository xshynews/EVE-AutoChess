extends RefCounted

## 星舰万象棋 · 舰队构成本地存储（「我的构成」）
##
## [WHY] 不写 class_name / autoload（热更铁律）；调用方 preload 本路径后 new() 一个实例。
## [口径] 每个指挥官一块菜单板，最多贴 10 张（收藏/新建/导入共用）；同一 commander_id 下数组长度 ≤10。
## [NOTE] 测试钩子：环境变量 STAR_CHESS_FLEET_PLANS_PATH 可改存档路径，避免无头验收写到真实玩家存档。

const Schema := preload("res://scripts/starchess/sc_fleet_schema.gd")

const DEFAULT_PATH := "user://starchess_fleet_plans.json"

var path: String = DEFAULT_PATH
var _data: Dictionary = {}


func _init(custom_path: String = "") -> void:
	path = custom_path
	if path.is_empty():
		var env := OS.get_environment("STAR_CHESS_FLEET_PLANS_PATH").strip_edges()
		path = env if not env.is_empty() else DEFAULT_PATH
	reload()


func reload() -> void:
	_data = _blank()
	if not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var text := f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		_backup_bad()
		return
	_data = _coerce(json.data as Dictionary)


func _blank() -> Dictionary:
	return {
		"my_plans": {},
		"slot_limit_per_commander": Schema.SLOT_LIMIT_PER_COMMANDER,
		"active_plan": {},
		"last_tab": "official",
	}


func _coerce(raw: Dictionary) -> Dictionary:
	var out := _blank()
	var mp: Variant = raw.get("my_plans", {})
	if typeof(mp) == TYPE_DICTIONARY:
		for cid_v in (mp as Dictionary).keys():
			var cid := str(cid_v)
			var arr_v: Variant = (mp as Dictionary)[cid_v]
			if typeof(arr_v) != TYPE_ARRAY:
				continue
			var clean: Array = []
			for entry_v in (arr_v as Array):
				if clean.size() >= Schema.SLOT_LIMIT_PER_COMMANDER:
					break
				if typeof(entry_v) != TYPE_DICTIONARY:
					continue
				var entry: Dictionary = (entry_v as Dictionary).duplicate(true)
				if str(entry.get("local_id", "")).is_empty():
					continue
				if typeof(entry.get("plan", {})) != TYPE_DICTIONARY:
					continue
				clean.append(entry)
			out["my_plans"][cid] = clean
	var ap: Variant = raw.get("active_plan", {})
	if typeof(ap) == TYPE_DICTIONARY:
		out["active_plan"] = (ap as Dictionary).duplicate(true)
	var tab := str(raw.get("last_tab", "official"))
	if tab in Schema.TABS:
		out["last_tab"] = tab
	return out


func _backup_bad() -> void:
	var abs_src := ProjectSettings.globalize_path(path)
	if not FileAccess.file_exists(path):
		return
	var abs_bad := abs_src + ".bad"
	if FileAccess.file_exists(abs_bad):
		DirAccess.remove_absolute(abs_bad)
	DirAccess.copy_absolute(abs_src, abs_bad)


func save() -> bool:
	_data["slot_limit_per_commander"] = Schema.SLOT_LIMIT_PER_COMMANDER
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(_data, "  "))
	f.close()
	var abs_tmp := ProjectSettings.globalize_path(tmp)
	var abs_dst := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(abs_dst)
	var err := DirAccess.rename_absolute(abs_tmp, abs_dst)
	return err == OK


# ── 查询 ───────────────────────────────────────────────────────────

## 某个指挥官的「我的构成」条目（副本）。
func my_plans(commander_id: String) -> Array:
	var arr_v: Variant = _data.get("my_plans", {}).get(commander_id, [])
	if typeof(arr_v) != TYPE_ARRAY:
		return []
	return (arr_v as Array).duplicate(true)


func slot_count(commander_id: String) -> int:
	var arr_v: Variant = _data.get("my_plans", {}).get(commander_id, [])
	return (arr_v as Array).size() if typeof(arr_v) == TYPE_ARRAY else 0


func slot_limit() -> int:
	return Schema.SLOT_LIMIT_PER_COMMANDER


func can_add(commander_id: String) -> bool:
	return slot_count(commander_id) < Schema.SLOT_LIMIT_PER_COMMANDER


func find_entry(commander_id: String, local_id: String) -> Dictionary:
	var arr_v: Variant = _data.get("my_plans", {}).get(commander_id, [])
	if typeof(arr_v) != TYPE_ARRAY:
		return {}
	for entry_v in (arr_v as Array):
		if typeof(entry_v) == TYPE_DICTIONARY and str((entry_v as Dictionary).get("local_id", "")) == local_id:
			return (entry_v as Dictionary).duplicate(true)
	return {}


func find_plan(commander_id: String, local_id: String) -> Dictionary:
	var entry := find_entry(commander_id, local_id)
	if entry.is_empty():
		return {}
	var plan_v: Variant = entry.get("plan", {})
	return (plan_v as Dictionary).duplicate(true) if typeof(plan_v) == TYPE_DICTIONARY else {}


# ── 增删改 ─────────────────────────────────────────────────────────

## 往某指挥官的菜单板上贴一张菜单（收藏/新建/导入共用）。满 10 拒绝。
## 返回 {ok, reason?, problems?, local_id?, slot_count?, entry?}
func add_plan(commander_id: String, plan: Dictionary, kind: String = "mine_new", source_ref: String = "") -> Dictionary:
	if not Schema.is_valid_commander_id(commander_id):
		return {"ok": false, "reason": "invalid_commander"}
	var arr: Array = _data["my_plans"].get(commander_id, [])
	if arr.size() >= Schema.SLOT_LIMIT_PER_COMMANDER:
		return {"ok": false, "reason": "slots_full", "slot_count": arr.size()}
	var norm := Schema.normalize_plan(plan)
	norm["source"] = "mine"
	norm["commander_id"] = commander_id
	var problems := Schema.validate_plan(norm)
	if not problems.is_empty():
		return {"ok": false, "reason": "invalid_plan", "problems": problems}
	var use_kind := kind if kind in Schema.MINE_KINDS else "mine_new"
	var local_id := _next_local_id(commander_id)
	var entry := {
		"local_id": local_id,
		"kind": use_kind,
		"source_ref": source_ref,
		"saved_at": int(Time.get_unix_time_from_system()),
		"phase_bounds": (norm.get("phase_bounds", Schema.DEFAULT_PHASE_BOUNDS) as Array).duplicate(),
		"plan": norm,
	}
	arr.append(entry)
	_data["my_plans"][commander_id] = arr
	save()
	return {"ok": true, "local_id": local_id, "slot_count": arr.size(), "entry": entry.duplicate(true)}


## 更新已有条目（编辑保存），不新增槽位；local_id / kind 保持不变。
func update_plan(commander_id: String, local_id: String, plan: Dictionary) -> Dictionary:
	var arr_v: Variant = _data["my_plans"].get(commander_id, [])
	if typeof(arr_v) != TYPE_ARRAY:
		return {"ok": false, "reason": "not_found"}
	var arr: Array = arr_v
	for i in arr.size():
		var entry_v: Variant = arr[i]
		if typeof(entry_v) != TYPE_DICTIONARY or str((entry_v as Dictionary).get("local_id", "")) != local_id:
			continue
		var entry: Dictionary = entry_v
		var norm := Schema.normalize_plan(plan)
		norm["source"] = "mine"
		norm["commander_id"] = commander_id
		var problems := Schema.validate_plan(norm)
		if not problems.is_empty():
			return {"ok": false, "reason": "invalid_plan", "problems": problems}
		entry["plan"] = norm
		entry["phase_bounds"] = (norm.get("phase_bounds", Schema.DEFAULT_PHASE_BOUNDS) as Array).duplicate()
		entry["saved_at"] = int(Time.get_unix_time_from_system())
		arr[i] = entry
		_data["my_plans"][commander_id] = arr
		save()
		return {"ok": true, "local_id": local_id, "slot_count": arr.size(), "entry": entry.duplicate(true)}
	return {"ok": false, "reason": "not_found"}


## 只更新关注牌列表（编辑页关注区 / 局内关注改动回写）。
func set_follows(commander_id: String, local_id: String, follows: Array) -> Dictionary:
	var plan := find_plan(commander_id, local_id)
	if plan.is_empty():
		return {"ok": false, "reason": "not_found"}
	plan["follows"] = follows.duplicate()
	return update_plan(commander_id, local_id, plan)


func remove_plan(commander_id: String, local_id: String) -> bool:
	var arr_v: Variant = _data["my_plans"].get(commander_id, [])
	if typeof(arr_v) != TYPE_ARRAY:
		return false
	var arr: Array = arr_v
	for i in arr.size():
		if typeof(arr[i]) == TYPE_DICTIONARY and str((arr[i] as Dictionary).get("local_id", "")) == local_id:
			arr.remove_at(i)
			_data["my_plans"][commander_id] = arr
			var ap: Dictionary = _data.get("active_plan", {})
			if str(ap.get("commander_id", "")) == commander_id and str(ap.get("local_id", "")) == local_id:
				_data["active_plan"] = {}
			save()
			return true
	return false


func _next_local_id(commander_id: String) -> String:
	var prefix := "my_%s_" % commander_id
	var max_n := 0
	var arr_v: Variant = _data.get("my_plans", {}).get(commander_id, [])
	if typeof(arr_v) == TYPE_ARRAY:
		for entry_v in (arr_v as Array):
			if typeof(entry_v) != TYPE_DICTIONARY:
				continue
			var lid := str((entry_v as Dictionary).get("local_id", ""))
			if lid.begins_with(prefix):
				var suffix := lid.substr(prefix.length())
				if suffix.is_valid_int():
					max_n = maxi(max_n, int(suffix))
	return "%s%03d" % [prefix, max_n + 1]


# ── 当前使用构成 / 页签 ────────────────────────────────────────────

func set_active(commander_id: String, local_id: String) -> bool:
	if find_entry(commander_id, local_id).is_empty():
		return false
	_data["active_plan"] = {"commander_id": commander_id, "local_id": local_id}
	save()
	return true



func get_active_ref() -> Dictionary:
	var ap: Variant = _data.get("active_plan", {})
	return (ap as Dictionary).duplicate() if typeof(ap) == TYPE_DICTIONARY else {}


## 当前使用的构成数据（找不到返回 {}）。
func get_active_plan() -> Dictionary:
	var ref := get_active_ref()
	if ref.is_empty():
		return {}
	return find_plan(str(ref.get("commander_id", "")), str(ref.get("local_id", "")))


func is_active(commander_id: String, local_id: String) -> bool:
	var ref := get_active_ref()
	return str(ref.get("commander_id", "")) == commander_id and str(ref.get("local_id", "")) == local_id


func set_last_tab(tab: String) -> void:
	if tab in Schema.TABS:
		_data["last_tab"] = tab
		save()


func get_last_tab() -> String:
	var tab := str(_data.get("last_tab", "official"))
	return tab if tab in Schema.TABS else "official"
