extends RefCounted

## 星舰万象棋 · 舰队构成数据模型 / 字段校验 / 默认值归一
##
## [WHY] 不写 class_name / autoload（热更 pck 改不了全局注册表），调用方 preload 本路径。
## [SRC] 口径见 `星舰万象棋_舰队构成规划_20261231.md` 2.1 / 3.9 / 七。
## [NOTE] 所有表 id 校验都直接读现有真源表：舰船 eve_ship_table、支援牌 sc_support_table、
##        效应牌 sc_effect_card_table、装备 sc_equip_table、指挥官 sc_commander_kits.NAMED。

const ShipTable := preload("res://scripts/data/eve_ship_table.gd")
const SupportTable := preload("res://scripts/data/sc_support_table.gd")
const EffectTable := preload("res://scripts/data/sc_effect_card_table.gd")
const EquipTable := preload("res://scripts/data/sc_equip_table.gd")
const CommanderKits := preload("res://scripts/starchess/sc_commander_kits.gd")

const SLOT_LIMIT_PER_COMMANDER := 10
const MAX_BOARD_SHIPS := 7
const MAX_BENCH := 3
const MAX_SUPPORTS := 3
const MAX_EFFECTS := 3
const MAX_FOLLOWS := 3
const MAX_EQUIPS := 12

## 我方半场可部署区域（与 sc_field 一致：row 7–10，col 0–10）
const BOARD_ROW_MIN := 7
const BOARD_ROW_MAX := 10
const BOARD_COL_MIN := 0
const BOARD_COL_MAX := 10

const PHASE_KEYS := ["early", "mid", "late"]
const PHASE_LABELS := {"early": "前期", "mid": "中期", "late": "后期"}
const DEFAULT_PHASE_BOUNDS := [3, 11]
const MAX_PHASE_BOUND := 50

const SOURCES := ["official", "share", "mine"]
const MINE_KINDS := ["mine_new", "mine_import", "copy_official", "copy_share"]
const TABS := ["official", "player", "mine"]

## 文案字数上限（按字符数；与王者截图一致）
const LIMITS := {
	"name": 8,
	"summary": 40,
	"idea": 100,
	"position": 100,
	"equip": 100,
	"counter": 40,
	"phase_note": 120,
	"supports_note": 60,
	"effects_note": 60,
	"commander_note": 60,
}

## 关注牌/推荐牌所在的条目 id 类型
const KIND_SHIP := "ship"
const KIND_EFFECT := "effect"
const KIND_SUPPORT := "support"


static func char_len(value: Variant) -> int:
	return str(value).length()


static func _as_int(value: Variant, fallback: int = -999999) -> int:
	if typeof(value) == TYPE_INT:
		return int(value)
	if typeof(value) == TYPE_FLOAT and is_finite(value) and value == floorf(value):
		return int(value)
	return fallback


static func is_valid_ship_id(ship_id: String) -> bool:
	if ship_id.is_empty():
		return false
	return not ShipTable.find_row(ship_id).is_empty()


static func ship_tier(ship_id: String) -> int:
	var row: Dictionary = ShipTable.find_row(ship_id)
	if row.is_empty():
		return 0
	return _as_int(row.get("cost", 0), 0)


static func is_valid_commander_id(commander_id: String) -> bool:
	if commander_id.is_empty():
		return false
	for row in CommanderKits.NAMED:
		if str((row as Dictionary).get("id", "")) == commander_id:
			return true
	return false


static func is_valid_support_id(support_id: String) -> bool:
	if not SupportTable.CARDS.has(support_id):
		return false
	var row: Dictionary = SupportTable.CARDS[support_id]
	if row.is_empty():
		return false
	if bool(row.get("disabled", false)):
		return false
	return bool(row.get("playable", true))


static func is_valid_effect_id(effect_id: String) -> bool:
	var row: Dictionary = EffectTable.find(effect_id)
	if row.is_empty():
		return false
	return bool(row.get("implemented", false))


static func is_valid_equip_id(equip_id: String) -> bool:
	return EquipTable.ITEMS.has(equip_id)


## 判断一个 id 属于哪类牌（ship / effect / support），非法返回 ""。
static func kind_of_id(raw_id: String) -> String:
	var id := raw_id.strip_edges()
	if id.is_empty():
		return ""
	if SupportTable.CARDS.has(id):
		return KIND_SUPPORT
	if not EffectTable.find(id).is_empty():
		return KIND_EFFECT
	if is_valid_ship_id(id):
		return KIND_SHIP
	return ""


## 某张牌是否「能作为关注/推荐」（效应牌必须 implemented、支援牌必须 playable）。
static func is_valid_follow_id(raw_id: String) -> bool:
	var id := raw_id.strip_edges()
	match kind_of_id(id):
		KIND_SHIP: return is_valid_ship_id(id)
		KIND_EFFECT: return is_valid_effect_id(id)
		KIND_SUPPORT: return is_valid_support_id(id)
	return false


static func validate_phase_bounds(bounds: Variant) -> PackedStringArray:
	var problems := PackedStringArray()
	if typeof(bounds) != TYPE_ARRAY:
		problems.append("phase_bounds 必须是 [前期结束回合, 中期结束回合]")
		return problems
	var arr: Array = bounds
	if arr.size() != 2:
		problems.append("phase_bounds 必须正好 2 个数字")
		return problems
	var b1 := _as_int(arr[0], -1)
	var b2 := _as_int(arr[1], -1)
	if b1 < 1:
		problems.append("phase_bounds 第一个边界必须 ≥ 1")
	if b2 > MAX_PHASE_BOUND:
		problems.append("phase_bounds 第二个边界不能超过 50")
	if b2 <= b1:
		problems.append("phase_bounds 第二个边界必须大于第一个")
	return problems


static func safe_phase_bounds(bounds: Variant) -> Array:
	if not validate_phase_bounds(bounds).is_empty():
		return DEFAULT_PHASE_BOUNDS.duplicate()
	return [int(bounds[0]), int(bounds[1])]


static func phase_rounds_text(bounds: Variant, phase_key: String) -> String:
	var safe := safe_phase_bounds(bounds)
	var b1 := int(safe[0])
	var b2 := int(safe[1])
	match phase_key:
		"early": return "1-%d 回合" % b1
		"mid": return "%d-%d 回合" % [b1 + 1, b2]
		"late": return "%d 回合以上" % (b2 + 1)
	return ""


## 轻量校验（允许草稿有空阶段 / 空说明）。返回问题列表，空 = 通过。
## opts: {"require_commander_note": bool, "require_content": bool}
static func validate_plan(plan: Dictionary, opts: Dictionary = {}) -> PackedStringArray:
	var problems := PackedStringArray()
	if plan.is_empty():
		problems.append("构成数据为空")
		return problems

	var name := str(plan.get("name", "")).strip_edges()
	if name.is_empty():
		problems.append("缺少构成名")
	elif char_len(name) > int(LIMITS["name"]):
		problems.append("构成名超过 %d 字" % int(LIMITS["name"]))

	var source := str(plan.get("source", "mine"))
	if source not in SOURCES:
		problems.append("source 非法：" + source)

	var commander_id := str(plan.get("commander_id", ""))
	if not is_valid_commander_id(commander_id):
		problems.append("指挥官 id 不存在：" + commander_id)

	var summary := str(plan.get("summary", ""))
	if char_len(summary) > int(LIMITS["summary"]):
		problems.append("一句话简介超过 %d 字" % int(LIMITS["summary"]))

	var cover := str(plan.get("cover", ""))
	if not cover.is_empty() and not is_valid_ship_id(cover):
		problems.append("封面核心舰不存在：" + cover)

	# ── 三阶段站位 / 备选 / 说明 ─────────────────────────────
	var phases_v: Variant = plan.get("phases", [])
	if typeof(phases_v) != TYPE_ARRAY or (phases_v as Array).size() != 3:
		problems.append("phases 必须是 3 段（前期/中期/后期）")
	else:
		var phases: Array = phases_v
		var bounds: Variant = plan.get("phase_bounds", DEFAULT_PHASE_BOUNDS)
		if validate_phase_bounds(bounds).is_empty():
			for i in 3:
				var ph_v: Variant = phases[i]
				if typeof(ph_v) != TYPE_DICTIONARY:
					problems.append("phases[%d] 不是字典" % i)
					continue
				var ph: Dictionary = ph_v
				var key := str(ph.get("key", ""))
				if key != str(PHASE_KEYS[i]):
					problems.append("phases[%d].key 应为 %s" % [i, str(PHASE_KEYS[i])])
				problems.append_array(_validate_phase_board(ph, i))
				problems.append_array(_validate_phase_bench(ph, i))
				var note := str(ph.get("note", ""))
				if char_len(note) > int(LIMITS["phase_note"]):
					problems.append("phases[%d].note 超过 %d 字" % [i, int(LIMITS["phase_note"])])
		else:
			problems.append_array(validate_phase_bounds(bounds))

	# ── 四段说明 ─────────────────────────────────────────────
	var thoughts_v: Variant = plan.get("thoughts", {})
	if typeof(thoughts_v) != TYPE_DICTIONARY:
		problems.append("thoughts 必须是字典")
	else:
		var th: Dictionary = thoughts_v
		for f in ["idea", "position", "equip", "counter"]:
			var t := str(th.get(f, ""))
			if char_len(t) > int(LIMITS[f]):
				problems.append("thoughts.%s 超过 %d 字" % [f, int(LIMITS[f])])

	# ── 推荐支援牌 / 效应牌 ─────────────────────────────────
	var supports_v: Variant = plan.get("supports", [])
	if typeof(supports_v) != TYPE_ARRAY:
		problems.append("supports 必须是数组")
	else:
		var supports: Array = supports_v
		if supports.size() > MAX_SUPPORTS:
			problems.append("推荐支援牌超过 %d 张" % MAX_SUPPORTS)
		var seen_s := {}
		for raw in supports:
			var sid := str(raw).strip_edges()
			if not is_valid_support_id(sid):
				problems.append("推荐支援牌不存在或未实装：" + sid)
			elif seen_s.has(sid):
				problems.append("推荐支援牌重复：" + sid)
			seen_s[sid] = true
	if char_len(str(plan.get("supports_note", ""))) > int(LIMITS["supports_note"]):
		problems.append("supports_note 超过 %d 字" % int(LIMITS["supports_note"]))

	var effects_v: Variant = plan.get("effects", [])
	if typeof(effects_v) != TYPE_ARRAY:
		problems.append("effects 必须是数组")
	else:
		var effects: Array = effects_v
		if effects.size() > MAX_EFFECTS:
			problems.append("推荐效应牌超过 %d 张" % MAX_EFFECTS)
		var seen_e := {}
		for raw in effects:
			var eid := str(raw).strip_edges()
			if not is_valid_effect_id(eid):
				problems.append("推荐效应牌不存在或未实装：" + eid)
			elif seen_e.has(eid):
				problems.append("推荐效应牌重复：" + eid)
			seen_e[eid] = true
	if char_len(str(plan.get("effects_note", ""))) > int(LIMITS["effects_note"]):
		problems.append("effects_note 超过 %d 字" % int(LIMITS["effects_note"]))

	# ── 关注牌（≤3，舰船/效应牌/支援牌均可）─────────────────
	var follows_v: Variant = plan.get("follows", [])
	if typeof(follows_v) != TYPE_ARRAY:
		problems.append("follows 必须是数组")
	else:
		var follows: Array = follows_v
		if follows.size() > MAX_FOLLOWS:
			problems.append("关注牌超过 %d 张" % MAX_FOLLOWS)
		var seen_f := {}
		for raw in follows:
			var fid := str(raw).strip_edges()
			if not is_valid_follow_id(fid):
				problems.append("关注牌不存在或不可关注：" + fid)
			elif seen_f.has(fid):
				problems.append("关注牌重复：" + fid)
			seen_f[fid] = true

	# ── 推荐装备（可选）──────────────────────────────────────
	var equips_v: Variant = plan.get("equips", [])
	if typeof(equips_v) != TYPE_ARRAY:
		problems.append("equips 必须是数组")
	else:
		var equips: Array = equips_v
		if equips.size() > MAX_EQUIPS:
			problems.append("推荐装备超过 %d 件" % MAX_EQUIPS)
		for raw in equips:
			var qid := str(raw).strip_edges()
			if not is_valid_equip_id(qid):
				problems.append("推荐装备不存在：" + qid)

	# ── 指挥官描述 ───────────────────────────────────────────
	var cnote := str(plan.get("commander_note", ""))
	if char_len(cnote) > int(LIMITS["commander_note"]):
		problems.append("commander_note 超过 %d 字" % int(LIMITS["commander_note"]))
	if bool(opts.get("require_commander_note", false)) and cnote.strip_edges().is_empty():
		problems.append("指挥官描述为分享/投稿必填")

	if bool(opts.get("require_content", false)):
		if phases_v is Array and (phases_v as Array).size() == 3:
			var late: Variant = (phases_v as Array)[2]
			if typeof(late) == TYPE_DICTIONARY:
				var late_board: Variant = (late as Dictionary).get("board", [])
				if typeof(late_board) != TYPE_ARRAY or (late_board as Array).is_empty():
					problems.append("分享前至少要在后期站位放 1 艘舰船")
	return problems


static func _validate_phase_board(ph: Dictionary, phase_idx: int) -> PackedStringArray:
	var problems := PackedStringArray()
	var board_v: Variant = ph.get("board", [])
	if typeof(board_v) != TYPE_ARRAY:
		problems.append("phases[%d].board 必须是数组" % phase_idx)
		return problems
	var board: Array = board_v
	if board.size() > MAX_BOARD_SHIPS:
		problems.append("phases[%d] 上阵超过 %d 艘" % [phase_idx, MAX_BOARD_SHIPS])
	var used_cells := {}
	var used_ships := {}
	for j in board.size():
		var item_v: Variant = board[j]
		if typeof(item_v) != TYPE_DICTIONARY:
			problems.append("phases[%d].board[%d] 不是字典" % [phase_idx, j])
			continue
		var item: Dictionary = item_v
		var sid := str(item.get("ship", ""))
		if not is_valid_ship_id(sid):
			problems.append("phases[%d].board[%d] 舰船不存在：%s" % [phase_idx, j, sid])
		elif used_ships.has(sid):
			problems.append("phases[%d] 上阵舰船重复：%s" % [phase_idx, sid])
		used_ships[sid] = true
		var row := _as_int(item.get("row", -1))
		var col := _as_int(item.get("col", -1))
		if row < BOARD_ROW_MIN or row > BOARD_ROW_MAX or col < BOARD_COL_MIN or col > BOARD_COL_MAX:
			problems.append("phases[%d].board[%d] 坐标越界：row=%s col=%s" % [phase_idx, j, str(item.get("row", "")), str(item.get("col", ""))])
		else:
			var cell_key := "%d:%d" % [row, col]
			if used_cells.has(cell_key):
				problems.append("phases[%d] 站位格重复占用：%s" % [phase_idx, cell_key])
			used_cells[cell_key] = true
	return problems


static func _validate_phase_bench(ph: Dictionary, phase_idx: int) -> PackedStringArray:
	var problems := PackedStringArray()
	var bench_v: Variant = ph.get("bench", [])
	if typeof(bench_v) != TYPE_ARRAY:
		problems.append("phases[%d].bench 必须是数组" % phase_idx)
		return problems
	var bench: Array = bench_v
	if bench.size() > MAX_BENCH:
		problems.append("phases[%d] 备选超过 %d 艘" % [phase_idx, MAX_BENCH])
	var seen := {}
	var board: Variant = ph.get("board", [])
	if board is Array:
		for item in board:
			if item is Dictionary:
				seen[str(item.get("ship", ""))] = true
	for raw in bench:
		var sid := str(raw).strip_edges()
		if not is_valid_ship_id(sid):
			problems.append("phases[%d] 备选舰船不存在：%s" % [phase_idx, sid])
		elif seen.has(sid):
			problems.append("phases[%d] 上阵或备选舰船重复：%s" % [phase_idx, sid])
		seen[sid] = true
	return problems


## 补全默认结构并复制一份（不改入参）。
static func normalize_plan(plan: Dictionary) -> Dictionary:
	var out: Dictionary = plan.duplicate(true)
	out["name"] = str(out.get("name", "")).strip_edges()
	if not out.has("source") or str(out.get("source", "")) == "":
		out["source"] = "mine"
	out["summary"] = str(out.get("summary", ""))
	out["commander_id"] = str(out.get("commander_id", ""))
	var bounds := safe_phase_bounds(out.get("phase_bounds"))
	out["phase_bounds"] = bounds

	var th: Dictionary = out.get("thoughts", {}) if typeof(out.get("thoughts", {})) == TYPE_DICTIONARY else {}
	for f in ["idea", "position", "equip", "counter"]:
		th[f] = str(th.get(f, ""))
	out["thoughts"] = th

	var old_phases: Array = out.get("phases", []) if typeof(out.get("phases", [])) == TYPE_ARRAY else []
	var phases: Array = []
	for i in 3:
		var key: String = PHASE_KEYS[i]
		var ph: Dictionary = {}
		if i < old_phases.size() and typeof(old_phases[i]) == TYPE_DICTIONARY:
			ph = (old_phases[i] as Dictionary).duplicate(true)
		var board: Array = []
		var raw_board: Variant = ph.get("board", [])
		if typeof(raw_board) == TYPE_ARRAY:
			for item_v in raw_board:
				if typeof(item_v) != TYPE_DICTIONARY:
					continue
				var item: Dictionary = item_v
				var sid := str(item.get("ship", ""))
				if sid.is_empty():
					continue
				var clean := {"ship": sid, "row": _as_int(item.get("row", BOARD_ROW_MIN)), "col": _as_int(item.get("col", 0))}
				if item.has("badge"):
					clean["badge"] = str(item.get("badge", ""))
				board.append(clean)
		var bench: Array = []
		var raw_bench: Variant = ph.get("bench", [])
		if typeof(raw_bench) == TYPE_ARRAY:
			for raw in raw_bench:
				var sid := str(raw).strip_edges()
				if not sid.is_empty():
					bench.append(sid)
		phases.append({
			"key": key,
			"label": str(PHASE_LABELS[key]),
			"rounds": phase_rounds_text(bounds, key),
			"board": board,
			"bench": bench,
			"note": str(ph.get("note", "")),
		})
	out["phases"] = phases

	for list_key in ["supports", "effects", "follows", "equips"]:
		var arr: Array = []
		var raw_list: Variant = out.get(list_key, [])
		if typeof(raw_list) == TYPE_ARRAY:
			for raw in raw_list:
				var s := str(raw).strip_edges()
				if not s.is_empty():
					arr.append(s)
		out[list_key] = arr
	out["supports_note"] = str(out.get("supports_note", ""))
	out["effects_note"] = str(out.get("effects_note", ""))
	out["commander_note"] = str(out.get("commander_note", ""))
	if not out.has("cover") or str(out.get("cover", "")).is_empty():
		# 默认用后期第一个上阵舰做封面
		var late_board: Array = (out["phases"] as Array)[2]["board"]
		out["cover"] = str((late_board[0] as Dictionary).get("ship", "")) if not late_board.is_empty() else ""
	return out


## 运营阶段边界改变后，同步刷新三段 rounds 文本。
static func apply_phase_bounds(plan: Dictionary, bounds: Array) -> Dictionary:
	var out: Dictionary = plan.duplicate(true)
	if not validate_phase_bounds(bounds).is_empty():
		return out
	out["phase_bounds"] = [_as_int(bounds[0]), _as_int(bounds[1])]
	var phases: Array = out.get("phases", []) if typeof(out.get("phases", [])) == TYPE_ARRAY else []
	for i in mini(3, phases.size()):
		if typeof(phases[i]) == TYPE_DICTIONARY:
			var ph: Dictionary = phases[i]
			ph["rounds"] = phase_rounds_text(out["phase_bounds"], str(ph.get("key", PHASE_KEYS[i])))
			phases[i] = ph
	out["phases"] = phases
	return out


## 把编辑器关注的牌插到列表最左，最多 3 张，满 3 顶掉最右。返回新数组（不改入参）。
static func push_follow_front(follows: Array, raw_id: String) -> Array:
	var id := raw_id.strip_edges()
	var out: Array = []
	for raw in follows:
		var s := str(raw).strip_edges()
		if not s.is_empty() and s != id and not out.has(s):
			out.append(s)
	if not is_valid_follow_id(id):
		return out
	out.push_front(id)
	if out.size() > MAX_FOLLOWS:
		out.resize(MAX_FOLLOWS)
	return out


static func remove_follow(follows: Array, raw_id: String) -> Array:
	var id := raw_id.strip_edges()
	var out: Array = []
	for raw in follows:
		var s := str(raw).strip_edges()
		if not s.is_empty() and s != id and not out.has(s):
			out.append(s)
	return out
