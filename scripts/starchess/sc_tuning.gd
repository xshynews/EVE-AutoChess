extends RefCounted

## 星舰万象棋 · 舰船属性与战斗节奏实时调参（网页快调游戏内同步）。
## 刻意不写 class_name、不做 autoload：热更包可直接携带本脚本，老客户端挂载后无解析问题。
## 只作用于星舰万象棋单机；online_lock 为 true（联机对局）时所有读取一律返回原版默认值。

const CACHE_PATH := "user://sc_tuning_cache.json"
const REMOTE_URL := "https://xshy.top/design/api/sc-tuning"
const PAGE_URL := "https://xshy.top/design/tuning.html"
const FETCH_INTERVAL_MS := 4500

const DEFAULT_GLOBAL := {
	"hp": 1.0, "dmg": 1.0, "atkSpeed": 1.0, "skillSpeed": 1.0,
	"moveSpeed": 1.0, "range": 1.0, "battleSpeed": 1.0,
	"battleTimeLimit": 45.0, "levelHpGain": 0.1, "levelDmgGain": 0.05,
}

const LIMITS := {
	"hp": Vector2(0.2, 10.0), "dmg": Vector2(0.1, 5.0),
	"atkSpeed": Vector2(0.2, 5.0), "skillSpeed": Vector2(0.2, 5.0),
	"moveSpeed": Vector2(0.2, 3.0), "range": Vector2(0.5, 2.0),
	"battleSpeed": Vector2(0.25, 3.0), "battleTimeLimit": Vector2(20.0, 180.0),
	"levelHpGain": Vector2(0.0, 0.5), "levelDmgGain": Vector2(0.0, 0.5),
}

const SHIP_KEYS := ["hp", "dmg", "atkSpeed", "skillSpeed", "moveSpeed", "range"]

static var online_lock := false
## 正式导出包里默认完全关闭调参（无按钮、不联网、不应用缓存）。
## 开发者若要测导出包，可在本机放 user://sc_tuning_dev.flag 或设环境变量 EVE_SC_TUNING=1。
const DEV_FLAG_PATH := "user://sc_tuning_dev.flag"
static var test_dev_mode := -1   # 仅自动化测试用：-1 自动判定 / 0 模拟正式导出包 / 1 模拟开发模式
static var _data: Dictionary = {}
static var _inited := false
static var _inflight := false
static var _last_fetch_ms := -1000000
static var _status := "未同步"
static var _pending_cbs: Array[Callable] = []


static func _ensure() -> void:
	if _inited: return
	_inited = true
	if FileAccess.file_exists(CACHE_PATH):
		var f := FileAccess.open(CACHE_PATH, FileAccess.READ)
		if f != null:
			var parsed = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary and parsed.get("tuning", parsed) is Dictionary:
				var t: Dictionary = parsed.get("tuning", parsed)
				if t.has("global") and t.get("global") is Dictionary:
					_data = sanitize_tuning(t, false)


static func dev_enabled() -> bool:
	if test_dev_mode == 0: return false
	if test_dev_mode == 1: return true
	if OS.has_feature("editor") or OS.is_debug_build(): return true
	if OS.get_environment("EVE_SC_TUNING") == "1": return true
	return FileAccess.file_exists(DEV_FLAG_PATH)


static func is_active() -> bool:
	if online_lock or not dev_enabled(): return false
	_ensure()
	return true


static func sanitize_tuning(raw: Dictionary, bump_rev := false) -> Dictionary:
	var g := {}
	var src_g: Dictionary = raw.get("global", {}) if raw.get("global", {}) is Dictionary else {}
	for k in DEFAULT_GLOBAL.keys():
		var def_v := float(DEFAULT_GLOBAL[k])
		var lim: Vector2 = LIMITS[k]
		var v := def_v
		if src_g.get(k, null) != null and not (src_g[k] is bool):
			v = float(src_g[k])
		if not is_finite(v): v = def_v
		g[k] = clampf(v, lim.x, lim.y)
	var ships := {}
	var src_s: Dictionary = raw.get("ships", {}) if raw.get("ships", {}) is Dictionary else {}
	var count := 0
	for id in src_s.keys():
		if count >= 64: break
		var sid := str(id)
		var entry_raw = src_s[id]
		if not (entry_raw is Dictionary): continue
		var clean := {}
		for sk in SHIP_KEYS:
			if entry_raw.get(sk, null) == null or entry_raw[sk] is bool: continue
			var lim: Vector2 = LIMITS[sk]
			var val := clampf(float(entry_raw[sk]), lim.x, lim.y)
			if absf(val - 1.0) > 0.0005: clean[sk] = val
		if not clean.is_empty() and sid != "" and not sid.contains("/") and not sid.contains("."):
			ships[sid] = clean
			count += 1
	var rev := int(raw.get("rev", 1))
	if bump_rev: rev += 1
	return {
		"version": 1, "rev": maxi(1, rev),
		"updatedAt": str(raw.get("updatedAt", "")),
		"note": str(raw.get("note", "")).substr(0, 120),
		"global": g, "ships": ships,
	}


## 应用一份配置（测试、网页同步或本地导入共用）。save_local=true 时写入 user:// 缓存。
static func apply_tuning_dict(raw: Dictionary, save_local := true) -> void:
	_data = sanitize_tuning(raw, false)
	_inited = true
	if save_local: _save_local()


static func reset_to_defaults(save_local := true) -> void:
	_data = {}
	if save_local:
		if FileAccess.file_exists(CACHE_PATH): DirAccess.remove_absolute(ProjectSettings.globalize_path(CACHE_PATH))


static func _save_local() -> void:
	var f := FileAccess.open(CACHE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"tuning": _data}))
		f.close()


static func global_value(key: String, fallback := -1.0) -> float:
	var def_v := fallback if fallback >= 0.0 else float(DEFAULT_GLOBAL.get(key, 1.0))
	if not is_active(): return def_v
	var g: Dictionary = _data.get("global", {})
	if not g.has(key): return def_v
	return float(g[key])


static func ship_mult(ship_id: String, key: String) -> float:
	if not is_active(): return 1.0
	var s: Dictionary = _data.get("ships", {})
	if not s.has(ship_id) or not (s[ship_id] is Dictionary): return 1.0
	var e: Dictionary = s[ship_id]
	if not e.has(key): return 1.0
	return maxf(0.05, float(e[key]))


static func total_mult(ship_id: String, key: String) -> float:
	if not is_active(): return 1.0
	return global_value(key, float(DEFAULT_GLOBAL.get(key, 1.0))) * ship_mult(ship_id, key)


static func dmg_mult_for(ship_key: String) -> float:
	if not is_active(): return 1.0
	var m := total_mult(ship_key, "dmg")
	if absf(m - 1.0) < 0.0005: return 1.0
	return m


static func battle_speed() -> float:
	return clampf(global_value("battleSpeed", 1.0), 0.25, 3.0)


static func battle_time_limit() -> float:
	return clampf(global_value("battleTimeLimit", 45.0), 20.0, 180.0)


static func level_hp_gain() -> float:
	return clampf(global_value("levelHpGain", 0.1), 0.0, 0.5)


static func level_dmg_gain() -> float:
	return clampf(global_value("levelDmgGain", 0.05), 0.0, 0.5)


## UI 卡牌预览字段按相同倍率缩放（战斗构建用 raw=true 拿原始卡再在 EveShip 上落一次，绝不重复乘）。
static func apply_card_preview(card: Dictionary) -> Dictionary:
	var id := str(card.get("id", ""))
	if id == "": return card
	if not is_active(): return card
	var hp_m := total_mult(id, "hp")
	if absf(hp_m - 1.0) > 0.0005:
		card["shield"] = maxi(1, roundi(float(card.get("shield", 0)) * hp_m))
		card["armor"] = maxi(1, roundi(float(card.get("armor", 0)) * hp_m))
		card["hull"] = maxi(1, roundi(float(card.get("hull", 0)) * hp_m))
		card["hp"] = int(card["shield"]) + int(card["armor"]) + int(card["hull"])
	var d_m := total_mult(id, "dmg")
	if absf(d_m - 1.0) > 0.0005:
		card["dmg_shield"] = float(card.get("dmg_shield", 0.0)) * d_m
		card["dmg_armor"] = float(card.get("dmg_armor", 0.0)) * d_m
		card["atk"] = card["dmg_shield"]
		card["atk_armor"] = card["dmg_armor"]
	var as_m := total_mult(id, "atkSpeed")
	if absf(as_m - 1.0) > 0.0005 and as_m > 0.01:
		card["atk_speed"] = float(card.get("atk_speed", 1.0)) * as_m
		card["atk_interval"] = maxf(0.05, float(card.get("atk_interval", 1.0)) / as_m)
	card["dps"] = snappedf((float(card.get("dmg_shield", 0.0)) + float(card.get("dmg_armor", 0.0))) * float(card.get("atk_speed", 1.0)), 0.01)
	var r_m := total_mult(id, "range")
	if absf(r_m - 1.0) > 0.01:
		card["range"] = maxi(1, roundi(float(card.get("range", 1)) * r_m))
	card["speed"] = float(card.get("speed", 0.1)) * total_mult(id, "moveSpeed")
	return card


## 战斗 EveShip 构建后的最终属性修正（在装备/等级加成结算完之后乘一次）。
static func apply_to_ship(ship, ship_id: String) -> void:
	if not is_active() or ship == null: return
	var hp_m := total_mult(ship_id, "hp")
	if absf(hp_m - 1.0) > 0.0005 and ship.get("max_hp") != null:
		for layer in ship.max_hp.keys():
			ship.max_hp[layer] = float(ship.max_hp[layer]) * hp_m
			ship.hp[layer] = float(ship.hp[layer]) * hp_m
		ship.armor_struct = ship.max_hp.armor
	var as_m := total_mult(ship_id, "atkSpeed")
	if absf(as_m - 1.0) > 0.0005 and as_m > 0.01:
		var ratio := 1.0 / as_m
		ship.weapon_cycle = maxf(0.05, float(ship.weapon_cycle) * ratio)
		ship.attack_interval = ship.weapon_cycle
		if ship.get("weapon_timer") != null: ship.weapon_timer = float(ship.weapon_timer) * ratio
	var sf_m := total_mult(ship_id, "skillSpeed")
	if absf(sf_m - 1.0) > 0.0005 and sf_m > 0.01 and float(ship.get("skill_cap_max") if ship.get("skill_cap_max") != null else 0.0) > 0.0:
		var cap_r := 1.0 / sf_m
		ship.skill_cap_max = maxf(1.0, float(ship.skill_cap_max) * cap_r)
		ship.skill_cap = minf(ship.skill_cap_max, float(ship.skill_cap) * cap_r)
	var ms_m := total_mult(ship_id, "moveSpeed")
	if absf(ms_m - 1.0) > 0.001 and ship.has_method("speed_scale"):
		ship.speed_scale(ms_m)
	var r_m := total_mult(ship_id, "range")
	if absf(r_m - 1.0) > 0.01 and ship.get("range_cells") != null:
		var old_rc := maxf(1.0, float(ship.range_cells))
		var new_rc := maxi(1, roundi(old_rc * r_m))
		if ship.get("optimal_range") != null:
			ship.optimal_range = float(ship.optimal_range) * (float(new_rc) / old_rc)
		ship.range_cells = new_rc


static func summary_text() -> String:
	if not dev_enabled(): return ""
	if online_lock: return "联机模式使用标准参数"
	if _data.is_empty(): return "原版参数（未拉取/无覆盖）"
	var g: Dictionary = _data.get("global", DEFAULT_GLOBAL)
	var n := (_data.get("ships", {}) as Dictionary).size()
	var line := "血量×%.2f 伤害×%.2f · 上限%ds · 单舰覆盖%d" % [float(g.get("hp", 1.0)), float(g.get("dmg", 1.0)), roundi(float(g.get("battleTimeLimit", 45.0))), n]
	if str(_data.get("rev", "")) != "": line = "v%s " % str(_data.get("rev")) + line
	if _status != "" and _status != "已同步": line += " · " + _status
	return line


## 拉取线上参数；非 force 时做 4.5 秒节流并合并回调。请求在 SceneTree root 上执行，场景销毁不中断。
static func start_fetch(anchor: Node, force := false, callback := Callable()) -> bool:
	if not dev_enabled() or online_lock: return false
	if anchor == null or not is_instance_valid(anchor) or not anchor.is_inside_tree(): return false
	if callback.is_valid() and not _pending_cbs.has(callback): _pending_cbs.append(callback)
	_ensure()
	var now := Time.get_ticks_msec()
	if _inflight: return true
	if not force and _last_fetch_ms > 0 and now - _last_fetch_ms < FETCH_INTERVAL_MS: return false
	_inflight = true
	_last_fetch_ms = now
	_status = "同步中…"
	var http := HTTPRequest.new()
	http.name = &"SCTuningFetch"
	http.timeout = 8.0
	anchor.get_tree().root.add_child(http)
	var rev_before := int(_data.get("rev", -1))
	http.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		_on_fetch_done(result, code, body, rev_before)
		if is_instance_valid(http): http.queue_free()
	)
	var err := http.request(REMOTE_URL + "?_t=" + str(now), PackedStringArray(["Cache-Control: no-cache"]), HTTPClient.METHOD_GET)
	if err != OK:
		_status = "请求失败(%d)" % err
		_inflight = false
		if is_instance_valid(http): http.queue_free()
		_flush_callbacks(false)
		return false
	return true


static func _on_fetch_done(result: int, code: int, body: PackedByteArray, rev_before: int) -> void:
	_inflight = false
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_status = "同步失败(HTTP %d)" % code
		_flush_callbacks(false)
		return
	var parsed = JSON.parse_string(body.get_string_from_utf8())
	if not (parsed is Dictionary) or not parsed.get("tuning", null) is Dictionary:
		_status = "参数格式错误"
		_flush_callbacks(false)
		return
	var t: Dictionary = sanitize_tuning(parsed["tuning"], false)
	var changed := int(t.get("rev", 0)) != rev_before or _data.is_empty()
	_data = t
	_inited = true
	_save_local()
	_status = "已同步"
	_flush_callbacks(changed)


static func _flush_callbacks(changed: bool) -> void:
	var cbs := _pending_cbs.duplicate()
	_pending_cbs.clear()
	for cb in cbs:
		if cb.is_valid(): cb.call(changed)
