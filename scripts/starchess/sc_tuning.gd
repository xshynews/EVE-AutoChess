extends RefCounted

## 星舰万象棋 · 舰船属性与战斗节奏实时调参（网页快调游戏内同步）。
## 刻意不写 class_name、不做 autoload：热更包可直接携带本脚本，老客户端挂载后无解析问题。
## 只作用于星舰万象棋单机；online_lock 为 true（联机对局）时所有读取一律返回原版默认值。

const CACHE_PATH := "user://sc_tuning_cache.json"
const LOCAL_FILE_NAME := "user://sc_tuning_local.json"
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
	"hull": Vector2(0.2, 10.0), "shield": Vector2(0.2, 10.0), "armor": Vector2(0.2, 10.0),
	"dmgShield": Vector2(0.1, 5.0), "dmgArmor": Vector2(0.1, 5.0),
	"capInit": Vector2(0.05, 10.0), "capMax": Vector2(0.05, 10.0),
	"atkSpeed": Vector2(0.2, 5.0), "skillSpeed": Vector2(0.2, 5.0),
	"critRate": Vector2(0.05, 10.0), "critEffect": Vector2(0.05, 10.0),
	"moveSpeed": Vector2(0.2, 3.0), "range": Vector2(0.2, 3.0),
	"battleSpeed": Vector2(0.25, 3.0), "battleTimeLimit": Vector2(20.0, 180.0),
	"levelHpGain": Vector2(0.0, 0.5), "levelDmgGain": Vector2(0.0, 0.5),
}

## 新口径：与设计台 11 项属性一一对应，per-ship 存倍率（1.0 = 原版）。
## 末尾 hp/dmg/skillSpeed 是旧版页面/旧本机文件的单舰键，继续兼容：
## hp/dmg 仍按原逻辑叠乘全部层/全部伤害；skillSpeed 仍按旧语义反向缩放电容。
const DESIGN_SHIP_KEYS := ["hull", "shield", "armor", "dmgShield", "dmgArmor", "capInit", "capMax", "atkSpeed", "critRate", "critEffect", "range", "moveSpeed"]
const SHIP_KEYS := ["hull", "shield", "armor", "dmgShield", "dmgArmor", "capInit", "capMax", "atkSpeed", "critRate", "critEffect", "range", "moveSpeed", "hp", "dmg", "skillSpeed"]
## 技能/成长/T2 文案改写：单船字段名（键名沿用页面 JSON）。空字符串表示不覆盖、回退原版。
const SKILL_TEXT_FIELDS := ["skillName", "skillText", "skillLv10", "skillLv40", "skillLv100", "t2Name", "upgradeText", "t2Skill"]
const SKILL_TEXT_LIMIT := 4000
## 正式内置基线（0.16.1.3）：所有导出包/玩家都生效；开发调参的本机文件或线上参数仅开发环境覆盖它。
## T1-T4 按原型原则（近攻/远程/后勤±30%）重算；T5 保留 2026-12-30 16:38 手调；global 保留该存档设置。
const PRODUCTION_TUNING := {"global":{"hp":1,"dmg":1,"atkSpeed":0.7,"skillSpeed":0.9,"moveSpeed":0.8,"range":1,"battleSpeed":1,"battleTimeLimit":45,"levelHpGain":0.1,"levelDmgGain":0.05},"ships":{"condor":{"atkSpeed":0.436,"moveSpeed":0.75,"range":1.8,"dmgShield":1.153,"dmgArmor":1.153},"bantam":{"atkSpeed":0.359,"moveSpeed":0.625,"range":1.95,"dmgShield":1.254,"dmgArmor":1.254},"kestrel":{"atkSpeed":0.436,"moveSpeed":0.75,"range":1.8,"dmgShield":1.211,"dmgArmor":1.211},"incursus":{"atkSpeed":0.616,"moveSpeed":0.958,"range":1.05,"dmgShield":0.812,"dmgArmor":0.812},"tristan":{"atkSpeed":0.616,"moveSpeed":0.958,"range":1.05,"dmgShield":0.853,"dmgArmor":0.853},"navitas":{"atkSpeed":0.359,"moveSpeed":0.625,"range":1.95,"dmgShield":1.333,"dmgArmor":1.333},"slasher":{"atkSpeed":0.616,"moveSpeed":0.958,"range":1.05,"dmgShield":0.741,"dmgArmor":0.741},"burst":{"atkSpeed":0.359,"moveSpeed":0.625,"range":1.95,"dmgShield":1.157,"dmgArmor":1.157},"rifter":{"atkSpeed":0.436,"moveSpeed":0.75,"range":1.8,"dmgShield":1.009,"dmgArmor":1.009},"punisher":{"atkSpeed":0.616,"moveSpeed":0.958,"range":1.05,"dmgShield":0.864,"dmgArmor":0.864},"inquisitor":{"atkSpeed":0.359,"moveSpeed":0.625,"range":1.95,"dmgShield":1.269,"dmgArmor":1.269},"executioner":{"atkSpeed":0.436,"moveSpeed":0.75,"range":1.8,"dmgShield":1.167,"dmgArmor":1.167},"cormorant":{"atkSpeed":0.534,"moveSpeed":0.82,"range":1.05,"dmgShield":1.289,"dmgArmor":1.289},"corax":{"atkSpeed":0.754,"moveSpeed":1.048,"range":0.612,"dmgShield":0.809,"dmgArmor":0.809},"catalyst":{"atkSpeed":0.754,"moveSpeed":1.048,"range":0.612,"dmgShield":0.955,"dmgArmor":0.955},"algos":{"atkSpeed":0.754,"moveSpeed":1.048,"range":0.612,"dmgShield":0.863,"dmgArmor":0.863},"talwar":{"atkSpeed":0.754,"moveSpeed":1.048,"range":0.612,"dmgShield":0.832,"dmgArmor":0.832},"thrasher":{"atkSpeed":0.534,"moveSpeed":0.82,"range":1.05,"dmgShield":1.074,"dmgArmor":1.074},"coercer":{"atkSpeed":0.754,"moveSpeed":1.048,"range":0.612,"dmgShield":0.826,"dmgArmor":0.826},"dragoon":{"atkSpeed":0.754,"moveSpeed":1.048,"range":0.612,"dmgShield":0.918,"dmgArmor":0.918},"moa":{"atkSpeed":0.857,"moveSpeed":1.198,"range":0.467,"dmgShield":0.808,"dmgArmor":0.808},"caracal":{"atkSpeed":0.857,"moveSpeed":1.198,"range":0.467,"dmgShield":0.763,"dmgArmor":0.763},"osprey":{"atkSpeed":0.5,"moveSpeed":0.781,"range":0.867,"dmgShield":1.263,"dmgArmor":1.263},"thorax":{"atkSpeed":0.607,"moveSpeed":0.938,"range":0.8,"dmgShield":1.162,"dmgArmor":1.162},"vexor":{"atkSpeed":0.607,"moveSpeed":0.938,"range":0.8,"dmgShield":1.234,"dmgArmor":1.234},"exequror":{"atkSpeed":0.5,"moveSpeed":0.781,"range":0.867,"dmgShield":1.341,"dmgArmor":1.341},"stabber":{"atkSpeed":0.607,"moveSpeed":0.938,"range":0.8,"dmgShield":1.078,"dmgArmor":1.078},"rupture":{"atkSpeed":0.857,"moveSpeed":1.198,"range":0.467,"dmgShield":0.789,"dmgArmor":0.789},"scythe":{"atkSpeed":0.5,"moveSpeed":0.781,"range":0.867,"dmgShield":1.171,"dmgArmor":1.171},"omen":{"atkSpeed":0.857,"moveSpeed":1.198,"range":0.467,"dmgShield":0.824,"dmgArmor":0.824},"augoror":{"atkSpeed":0.5,"moveSpeed":0.781,"range":0.867,"dmgShield":1.288,"dmgArmor":1.288},"maller":{"atkSpeed":0.607,"moveSpeed":0.938,"range":0.8,"dmgShield":1.118,"dmgArmor":1.118},"drake":{"atkSpeed":0.718,"moveSpeed":0.912,"range":0.875,"dmgShield":1.147,"dmgArmor":1.147},"ferox":{"atkSpeed":0.718,"moveSpeed":0.912,"range":0.875,"dmgShield":1.281,"dmgArmor":1.281},"brutix":{"atkSpeed":0.718,"moveSpeed":0.912,"range":0.875,"dmgShield":1.222,"dmgArmor":1.222},"myrmidon":{"atkSpeed":1.014,"moveSpeed":1.166,"range":0.51,"dmgShield":0.95,"dmgArmor":0.95},"cyclone":{"atkSpeed":0.718,"moveSpeed":0.912,"range":0.875,"dmgShield":1.065,"dmgArmor":1.065},"hurricane":{"atkSpeed":0.718,"moveSpeed":0.912,"range":0.875,"dmgShield":1.187,"dmgArmor":1.187},"prophecy":{"atkSpeed":0.718,"moveSpeed":0.912,"range":0.875,"dmgShield":1.172,"dmgArmor":1.172},"harbinger":{"atkSpeed":1.014,"moveSpeed":1.166,"range":0.51,"dmgShield":0.907,"dmgArmor":0.907},"raven":{"atkSpeed":0.64},"scorpion":{"atkSpeed":0.853,"range":0.8},"rokh":{"atkSpeed":1.066,"range":0.8},"megathron":{"hull":1.136,"armor":1.126,"dmgShield":0.867,"dmgArmor":0.923,"atkSpeed":1.279,"range":0.2},"hyperion":{"shield":1.061,"armor":1.079,"dmgShield":1.22,"dmgArmor":1.143,"atkSpeed":0.853,"moveSpeed":0.833},"dominix":{"atkSpeed":0.853,"range":0.8},"typhoon":{"atkSpeed":0.853,"range":0.8},"maelstrom":{"dmgShield":1.033,"dmgArmor":1.135,"range":0.8},"tempest":{"dmgShield":1.003,"dmgArmor":1.007,"atkSpeed":1.109,"range":0.6},"abaddon":{"atkSpeed":0.853,"moveSpeed":0.833},"armageddon":{"atkSpeed":1.066,"range":0.6},"apocalypse":{"range":0.8}},"skills":{}}

static var _fetch_gen := 0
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
static var local_file_active := false
static var _local_mtime := 0
static var _server_data: Dictionary = {}
static var _pending_cbs: Array[Callable] = []


static func _ensure() -> void:
	if _inited: return
	_inited = true
	# 正式基线：所有玩家、所有模式都先套这份内置配置（联机也用同一份，保证公平）。
	_data = sanitize_tuning(PRODUCTION_TUNING, false)
	_server_data = _data.duplicate(true)
	# 仅开发环境（编辑器/调试包/本机 dev flag）才读取缓存/本机调参文件/线上参数覆盖。
	if not dev_enabled() or online_lock:
		return
	if FileAccess.file_exists(CACHE_PATH):
		var f := FileAccess.open(CACHE_PATH, FileAccess.READ)
		if f != null:
			var parsed = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary and parsed.get("tuning", parsed) is Dictionary:
				var t: Dictionary = parsed.get("tuning", parsed)
				if t.has("global") and t.get("global") is Dictionary:
					_data = sanitize_tuning(t, false)
					_server_data = _data.duplicate(true)
	check_local_file()


static func dev_enabled() -> bool:
	if test_dev_mode == 0: return false
	if test_dev_mode == 1: return true
	if OS.has_feature("editor") or OS.is_debug_build(): return true
	if OS.get_environment("EVE_SC_TUNING") == "1": return true
	return FileAccess.file_exists(DEV_FLAG_PATH)


static func is_active() -> bool:
	_ensure()
	return true


# 联机锁定：使用内置正式基线，但屏蔽开发调参的本地/线上覆盖。
static func set_online_lock(v: bool) -> void:
	if online_lock == v: return
	online_lock = v
	_fetch_gen += 1
	_inflight = false
	_pending_cbs.clear()
	_last_fetch_ms = -1000000
	_inited = false
	_data = {}
	_server_data = {}
	local_file_active = false
	_local_mtime = 0
	_status = "未同步"


# 测试/重新进入正式基线：清空开发覆盖，下次读取重新套 PRODUCTION_TUNING。
static func reload_production_baseline() -> void:
	_inited = false
	_data = {}
	_server_data = {}
	local_file_active = false
	_local_mtime = 0
	_status = "未同步"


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
	# 技能文案覆盖：只接受白名单字段、字符串，去首尾空白，空串视为不覆盖。
	var skills := {}
	var src_k: Dictionary = raw.get("skills", {}) if raw.get("skills", {}) is Dictionary else {}
	var kcount := 0
	for kid in src_k.keys():
		if kcount >= 64: break
		var sid := str(kid)
		if sid == "merlin": sid = "condor"
		if sid == "" or sid.contains("/") or sid.contains("."): continue
		var entry_raw = src_k[kid]
		if not (entry_raw is Dictionary): continue
		var clean_k := {}
		for f in SKILL_TEXT_FIELDS:
			if entry_raw.get(f, null) == null or (entry_raw[f] is bool): continue
			var txt := str(entry_raw[f]).strip_edges()
			if txt != "": clean_k[f] = txt.substr(0, SKILL_TEXT_LIMIT)
		var raw_t2kw = entry_raw.get("t2Kw", null)
		if raw_t2kw is Dictionary:
			var kw := {}
			for kw_name in raw_t2kw.keys():
				var kw_val = raw_t2kw[kw_name]
				if kw_val == null or (kw_val is bool): continue
				var kw_txt := str(kw_val).strip_edges()
				var kname := str(kw_name).strip_edges().substr(0, 40)
				if kname != "" and kw_txt != "": kw[kname] = kw_txt.substr(0, 2000)
			if not kw.is_empty(): clean_k["t2Kw"] = kw
		if not clean_k.is_empty():
			skills[sid] = clean_k
			kcount += 1
	var rev := int(raw.get("rev", 1))
	if bump_rev: rev += 1
	return {
		"version": 1, "rev": maxi(1, rev),
		"updatedAt": str(raw.get("updatedAt", "")),
		"note": str(raw.get("note", "")).substr(0, 120),
		"global": g, "ships": ships, "skills": skills,
	}


## 应用一份配置（测试、网页同步或本地导入共用）。save_local=true 时写入 user:// 缓存。
static func apply_tuning_dict(raw: Dictionary, save_local := true) -> void:
	_data = sanitize_tuning(raw, false)
	_inited = true
	if save_local: _save_local()


static func local_file_path() -> String:
	return ProjectSettings.globalize_path(LOCAL_FILE_NAME)


static func force_reload_local_file() -> bool:
	return _read_local_file(true)


## 检查本机本地调参文件（网页「保存到本机」直接写这个文件，不上传服务器）。返回生效参数是否有变化。
static func check_local_file() -> bool:
	return _read_local_file(false)


static func _read_local_file(force: bool) -> bool:
	if not dev_enabled() or online_lock: return false
	var p := local_file_path()
	if not FileAccess.file_exists(p):
		if local_file_active:
			local_file_active = false
			_local_mtime = 0
			_data = _server_data.duplicate(true) if not _server_data.is_empty() else {}
			_status = "已停用本机文件"
			return true
		return false
	var mt := int(FileAccess.get_modified_time(p))
	if not force and local_file_active and mt == _local_mtime: return false
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null: return false
	var txt := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(txt)
	if not (parsed is Dictionary): return false
	var cfg = parsed.get("tuning", parsed)
	if not (cfg is Dictionary) or not cfg.has("global"): return false
	_local_mtime = mt
	local_file_active = true
	_data = sanitize_tuning(cfg, false)
	_inited = true
	_status = "本机本地文件"
	return true


static func reset_to_defaults(save_local := true) -> void:
	_data = {}
	# 测试用：冻结为纯原版（不回落内置正式基线）；正式运行不会调用这个函数。
	_inited = true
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


## 统一接口：读取某艘船的技能/成长/T2 文案覆盖（无覆盖返回空字典）。所有展示侧都走这里。
static func skill_overrides(ship_id: String) -> Dictionary:
	if not is_active(): return {}
	_ensure()
	var key := "condor" if ship_id == "merlin" else ship_id
	var skills: Dictionary = _data.get("skills", {}) if _data.get("skills", {}) is Dictionary else {}
	var entry = skills.get(key, null)
	return entry if entry is Dictionary else {}


static func dmg_mult_for(ship_key: String) -> float:
	if not is_active(): return 1.0
	var m := total_mult(ship_key, "dmg")
	if absf(m - 1.0) < 0.0005: return 1.0
	return m


static func battle_speed() -> float:
	return clampf(global_value("battleSpeed", 1.0), 0.25, 3.0)


static func battle_time_limit() -> float:
	return clampf(global_value("battleTimeLimit", 45.0), 20.0, 180.0)


## 默认 45s 不再代表手动覆盖：星舰万象棋默认走 R1-3 45 / R4-10 60 / R11+ 75。
## 只有开发调参确实把 battleTimeLimit 改离 45 时才覆盖分段时限。
static func has_battle_time_override() -> bool:
	if not is_active():
		return false
	_ensure()
	var g: Variant = _data.get("global", {})
	if not (g is Dictionary) or not (g as Dictionary).has("battleTimeLimit"):
		return false
	return absf(float((g as Dictionary)["battleTimeLimit"]) - 45.0) > 0.001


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
	for layer in ["shield", "armor", "hull"]:
		var lm := hp_m * total_mult(id, str(layer))
		if absf(lm - 1.0) > 0.0005:
			card[layer] = maxi(1, roundi(float(card.get(layer, 0)) * lm))
	card["hp"] = int(card["shield"]) + int(card["armor"]) + int(card["hull"])
	var ds_m := total_mult(id, "dmg") * total_mult(id, "dmgShield")
	var da_m := total_mult(id, "dmg") * total_mult(id, "dmgArmor")
	if absf(ds_m - 1.0) > 0.0005:
		card["dmg_shield"] = float(card.get("dmg_shield", 0.0)) * ds_m
		card["atk"] = card["dmg_shield"]
	if absf(da_m - 1.0) > 0.0005:
		card["dmg_armor"] = float(card.get("dmg_armor", 0.0)) * da_m
		card["atk_armor"] = card["dmg_armor"]
	var as_m := total_mult(id, "atkSpeed")
	if absf(as_m - 1.0) > 0.0005 and as_m > 0.01:
		card["atk_speed"] = float(card.get("atk_speed", 1.0)) * as_m
		card["atk_interval"] = maxf(0.05, float(card.get("atk_interval", 1.0)) / as_m)
	card["dps"] = snappedf((float(card.get("dmg_shield", 0.0)) + float(card.get("dmg_armor", 0.0))) * float(card.get("atk_speed", 1.0)), 0.01)
	var r_m := total_mult(id, "range")
	if absf(r_m - 1.0) > 0.01:
		card["range"] = maxi(1, roundi(float(card.get("range", 1)) * r_m))
	var cr_m := total_mult(id, "critRate")
	if absf(cr_m - 1.0) > 0.0005:
		card["crit_rate"] = float(card.get("crit_rate", 0.0)) * cr_m
	var ce_m := total_mult(id, "critEffect")
	if absf(ce_m - 1.0) > 0.0005:
		card["crit_effect"] = float(card.get("crit_effect", 1.0)) * ce_m
	card["speed"] = float(card.get("speed", 0.1)) * total_mult(id, "moveSpeed")
	return card


## 战斗 EveShip 构建后的最终属性修正（在装备/等级加成结算完之后乘一次）。
static func apply_to_ship(ship, ship_id: String) -> void:
	if not is_active() or ship == null: return
	var hp_m := total_mult(ship_id, "hp")
	if ship.get("max_hp") != null:
		for layer in ship.max_hp.keys():
			var layer_m := hp_m * total_mult(ship_id, str(layer))
			if absf(layer_m - 1.0) > 0.0005:
				ship.max_hp[layer] = float(ship.max_hp[layer]) * layer_m
				ship.hp[layer] = float(ship.hp[layer]) * layer_m
		ship.armor_struct = ship.max_hp.armor
	var ds_m := ship_mult(ship_id, "dmgShield")
	if absf(ds_m - 1.0) > 0.0005 and ship.get("dmg_shield") != null:
		ship.dmg_shield = float(ship.dmg_shield) * ds_m
	var da_m := ship_mult(ship_id, "dmgArmor")
	if absf(da_m - 1.0) > 0.0005 and ship.get("dmg_armor") != null:
		ship.dmg_armor = float(ship.dmg_armor) * da_m
	if absf(ds_m - 1.0) > 0.0005 or absf(da_m - 1.0) > 0.0005:
		ship.attack = float(ship.dmg_shield)
		ship.weapon_damage = float(ship.dmg_shield) + float(ship.dmg_armor)
	var cr_m := ship_mult(ship_id, "critRate")
	if absf(cr_m - 1.0) > 0.0005 and ship.get("base_crit_rate") != null:
		ship.base_crit_rate = float(ship.base_crit_rate) * cr_m
	var ce_m := ship_mult(ship_id, "critEffect")
	if absf(ce_m - 1.0) > 0.0005 and ship.get("base_crit_effect") != null:
		ship.base_crit_effect = float(ship.base_crit_effect) * ce_m
	var as_m := total_mult(ship_id, "atkSpeed")
	if absf(as_m - 1.0) > 0.0005 and as_m > 0.01:
		var ratio := 1.0 / as_m
		ship.weapon_cycle = maxf(0.05, float(ship.weapon_cycle) * ratio)
		ship.attack_interval = ship.weapon_cycle
		if ship.get("weapon_timer") != null: ship.weapon_timer = float(ship.weapon_timer) * ratio
	var sf_m := total_mult(ship_id, "skillSpeed")
	var ci_m := ship_mult(ship_id, "capInit")
	var cm_m := ship_mult(ship_id, "capMax")
	if (absf(sf_m - 1.0) > 0.0005 or absf(ci_m - 1.0) > 0.0005 or absf(cm_m - 1.0) > 0.0005) and float(ship.get("skill_cap_max") if ship.get("skill_cap_max") != null else 0.0) > 0.0:
		var div := maxf(0.0001, sf_m)
		var base_max := float(ship.skill_cap_max)
		var base_init := float(ship.skill_cap)
		ship.skill_cap_max = maxf(1.0, base_max * cm_m / div)
		ship.skill_cap = minf(ship.skill_cap_max, base_init * ci_m / div)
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
	if local_file_active: return "本机调参(未上传) " + _summary_core()
	return _summary_core()
static func _summary_core() -> String:
	var g: Dictionary = _data.get("global", DEFAULT_GLOBAL)
	var n := (_data.get("ships", {}) as Dictionary).size()
	var line := "血量×%.2f 伤害×%.2f · 上限%ds · 单舰覆盖%d" % [float(g.get("hp", 1.0)), float(g.get("dmg", 1.0)), roundi(float(g.get("battleTimeLimit", 45.0))), n]
	if not local_file_active and str(_data.get("rev", "")) != "": line = "v%s " % str(_data.get("rev")) + line
	if not local_file_active and _status != "" and _status != "已同步": line += " · " + _status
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
	var generation := _fetch_gen
	var rev_before := int(_data.get("rev", -1))
	http.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		_on_fetch_done(result, code, body, rev_before, generation)
		if is_instance_valid(http): http.queue_free()
	)
	var base := OS.get_environment("STAR_CHESS_API_BASE").strip_edges().trim_suffix("/")
	var endpoint := REMOTE_URL if base.is_empty() else base.trim_suffix("/game") + "/sc-tuning"
	var err := http.request(endpoint + "?_t=" + str(now), PackedStringArray(["Cache-Control: no-cache"]), HTTPClient.METHOD_GET)
	if err != OK:
		_status = "请求失败(%d)" % err
		_inflight = false
		if is_instance_valid(http): http.queue_free()
		_flush_callbacks(false)
		return false
	return true


static func _on_fetch_done(result: int, code: int, body: PackedByteArray, rev_before: int, generation: int) -> void:
	if online_lock or generation != _fetch_gen: return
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
	_server_data = t.duplicate(true)
	if local_file_active:
		_status = "本地调参优先（未上传）"
		_flush_callbacks(false)
		return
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
