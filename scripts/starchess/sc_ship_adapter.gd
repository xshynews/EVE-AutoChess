extends RefCounted

## [⚠️ 刻意不写 class_name] 全局类表在**引擎启动时**读，
## 和 autoload 一样会让老客户端解析失败（见 sc_context.gd 的说明）。
## 使用方一律 `const ADAPTER := preload("res://scripts/starchess/sc_ship_adapter.gd")`。

## 星舰万象棋 —— 舰船适配层
##
## Factory rows supply identity, weapon presentation and cycle time.
## The v2.1 export owns StarChess roles, hit points and firepower.
const Designs := preload("res://scripts/data/sc_ship_design_table.gd")
const EQUIPMENT := preload("res://scripts/data/sc_equip_table.gd")
const TABLE := preload("res://scripts/data/eve_ship_table.gd")
const FACTORY := preload("res://scripts/scene/eve_fleet_factory.gd")
const TUNING := preload("res://scripts/starchess/sc_tuning.gd")
const SkillMeta := preload("res://scripts/starchess/sc_skill_meta.gd")
const LEVEL := preload("res://scripts/ui/eve_level_badge.gd")
const MERGE_BONUS := 3
const ELITE_LEVEL := 1 + MERGE_BONUS
const MOVE_SPEED_MULT := 0.60
static var _hulls := TABLE.ROWS.map(func(row): return row[0])

## 四帝国 → 自走棋流派（一个流派一个主帝国 + 可能的副帝国）
##
## ⚠️ 这里只是**初始归属**。用户 2026-11 说流派之后再定，
##    所以先用「帝国 = 流派」的直连，改流派只动这张表。
const FACTION_FLOW := {
	"加达里": "warp",      # 折跃空投流
	"盖伦特": "tender",    # 母舰整备流
	"艾玛": "stargate",    # 星门阵地流
	"米玛塔尔": "command", # 战术指令流
}

## 四帝国 → 英文 key（给 UI 取帝国色用；EVE 侧没有英文 faction 字段）
const FACTION_KEY := {
	"艾玛": "amarr",
	"加达里": "caldari",
	"盖伦特": "gallente",
	"米玛塔尔": "minmatar",
}

static func faction_key(faction: String) -> String:
	return str(FACTION_KEY.get(faction, "caldari"))


## 把 EVE 船表的一行翻成自走棋卡池条目。
##
## ⚠️ 字段名保持「自走棋口径」（tier / empire / hp / atk），
##    因为核心逻辑层是按这套名字写的；只在**边界**做翻译。
static func row_to_card(row: Dictionary, apply_tuning := true) -> Dictionary:
	var cost := int(row.get("cost", 1))
	var faction := str(row.get("faction", "加达里"))
	var design := SkillMeta.design(str(row.id))
	var ds: Dictionary = design.design_stats
	var role := str(design.get("role", row.get("role", "攻击型")))
	var shield := int(ds.shield)
	var armor := int(ds.armor)
	var hull := int(ds.hull)
	var ds_power := float(ds.dmgShield)
	var da_power := float(ds.dmgArmor)
	var rate := float(ds.atkSpeed)
	var card := {
		"id": str(row.get("id", "")),
		"name": str(row.get("name", "")),
		"tier": cost,
		"empire": faction_key(faction),
		"faction_cn": faction,
		"flow": str(FACTION_FLOW.get(faction, "warp")),
		"role": role,
		"hp": shield + armor + hull, "hull": hull, "shield": shield, "armor": armor,
		"atk": ds_power, "atk_armor": da_power, "atk_speed": rate,
		"dmg_shield": ds_power, "dmg_armor": da_power,
		"dps": snappedf((ds_power + da_power) * rate, .01),
		"crit_rate": float(ds.get("critRate", 15)) * .01,
		"crit_effect": float(ds.get("critEffect", 150)) * .01,
		"range": int(ds.range), "speed": float(ds.speed) * MOVE_SPEED_MULT,
		"atk_interval": float(row.get("attack_interval", 1.0)),
		"weapon": str(row.get("weapon", "")),
		"defense": str(row.get("defense", "")),
		"logistics": bool(row.get("logistics", false)),
	}
	if apply_tuning: TUNING.apply_card_preview(card)
	return card


## 全部 52 艘 → 卡池数组（按吨位升序，同吨位按帝国聚拢，便于商店/图鉴浏览）
static func all_cards() -> Array:
	var out: Array = []
	for raw in TABLE.ROWS:
		var row: Dictionary = TABLE.row_to_dict(raw)
		out.append(row_to_card(row))
	return out


## 按 id 取一艘（商店卡买下后回查、图鉴详情用）
static func find_card(ship_id: String) -> Dictionary:
	var row: Dictionary = TABLE.find_row(ship_id)
	if row.is_empty():
		return {}
	return row_to_card(row)


## 按吨位取（商店 roll 时按 tier 过滤，比全表扫一遍快）
static func cards_of_tier(tier: int) -> Array:
	var out: Array = []
	for c in all_cards():
		if int(c["tier"]) == tier:
			out.append(c)
	return out


static func effective_level(card: Dictionary) -> int:
	return maxi(1, int(card.get("level", 1))) + maxi(0, int(card.get("temp_level", 0)))


static func _hp_mult(level: int) -> float:
	return 1. + TUNING.level_hp_gain() * (level - 1)


static func _damage_mult(level: int) -> float:
	return 1. + TUNING.level_dmg_gain() * (level - 1)


## 临时升级保留每层受损比例。
static func apply_mid_combat_temp_level(ship: EveShip, delta_levels: int) -> void:
	if not ship.has_meta(LEVEL.META): return
	var old := int(ship.get_meta(LEVEL.META))
	var perm := int(ship.get_meta(&"sc_perm_level", old))
	var level := maxi(perm, old + delta_levels)
	if old == level: return
	var hp_ratio := _hp_mult(level) / _hp_mult(old)
	for layer in ship.max_hp:
		ship.max_hp[layer] *= hp_ratio
		ship.hp[layer] *= hp_ratio
	ship.armor_struct = ship.max_hp.armor
	var damage_ratio := _damage_mult(level) / _damage_mult(old)
	ship.warhead_scale(damage_ratio)
	ship.repair_scale(damage_ratio, 1.)
	ship.set_meta(&"sc_temp_level", level - perm)
	ship.set_meta(LEVEL.META, level)


static func mounted(card: Dictionary) -> Array:
	var result := []
	var unique := {}
	var info := card
	if not card.has("faction_cn") and card.has("id"): info = find_card(card.id)
	for slot in card.get("equips", []):
		var item := EQUIPMENT.find(str(slot.get("id", "")) if slot is Dictionary else str(slot))
		if item.is_empty() or unique.has(item.id): continue
		match item.restrict:
			"仅加达里":
				if info.get("faction_cn", "") != "加达里": continue
			"仅1-3阶":
				if info.get("tier", 1) > 3: continue
			"仅远程":
				if info.get("range", 1) <= 1: continue
		if item.unique: unique[item.id] = true
		var params: Dictionary = item.params
		if slot is Dictionary and slot.get("sage_guard", false):
			# Sage shares the cloak ID. Keep the catalog and the equipped item intact.
			params = slot.get("params", params).duplicate(true)
			params.erase("fatal_cloak_sec")
			params.perfect_revive = true
		result.append(params)
	return result


## 调用方每回合结算一次。战斗内的临时等级与战后永久成长分开。
static func apply_round_equipment(card: Dictionary, opening: bool, won := false, kills := 0) -> void:
	for p in mounted(card):
		if opening:
			if p.has("round_start_perm_level"):
				var level := int(card.get("level", 1))
				card.level = level + maxi(p.minimum, floori(level * p.round_start_perm_level))
				card.perm_cap_delta = card.get("perm_cap_delta", 0) + p.round_cap_delta
			continue
		var factor := int(p.get("win_mult", 1)) if won else 1
		if p.has("on_kill_perm_dmg"):
			var key := "perm_%s_dmg" % p.layer
			card[key] = card.get(key, 0.) + p.on_kill_perm_dmg * kills * factor
		if p.has("round_end_armor"):
			card.salvage_armor = card.get("salvage_armor", 0) + p.round_end_armor * factor
		if p.has("energy_per_kill"):
			card.energy = card.get("energy", 0) + kills * p.energy_per_kill
			if kills >= p.unlock_kills: card.energy_exchange = p.exchange_cost


static func _modifiers(s: EveShip, card: Dictionary, level: int) -> void:
	var mods := {}
	var equipment := mounted(card)
	for p in equipment:
		for key in ["shield_dmg_flat","armor_dmg_flat","shield_dmg_pct","armor_dmg_pct","hp_pct",
				"shield_flat","armor_flat","cap_delta","cap_regen","cap_init","atk_speed","recovery",
				"crit_rate","lifesteal","damage","move_speed","penetration","bypass_shield_ratio","start_hp_loss"]:
			if p.has(key): mods[key] = mods.get(key, 0.) + p[key]
		if p.has("speed_and_damage_per_level"):
			var gain := minf(p.limit, level * p.speed_and_damage_per_level)
			for key in ["atk_speed","damage"]: mods[key] = mods.get(key, 0.) + gain
		if p.has("above_armor") and card.get("salvage_armor", 0) > p.above_armor:
			mods.hp_pct = mods.get("hp_pct", 0.) + p.bonus_hp
		if p.has("fixed_speed"): mods.fixed_speed = p.fixed_speed
	for layer in ["armor","shield"]:
		var key := "%s_dmg_flat" % layer
		mods[key] = mods.get(key, 0.) + card.get("perm_%s_dmg" % layer, 0.) + card.get("temp_%s_dmg" % layer, 0.)
	if card.get("temp_lifesteal", 0.) > 0.:
		mods["lifesteal"] = mods.get("lifesteal", 0.) + float(card.get("temp_lifesteal", 0.))
	if int(card.get("temp_cap_init", 0)) > 0:
		mods["cap_init"] = mods.get("cap_init", 0.) + int(card.get("temp_cap_init", 0))
	if bool(card.get("temp_burst_cap", false)):
		s.set_meta(&"sc_burst_cap", 15.0)
	var hp := 1. + float(mods.get("hp_pct", 0.))
	# PvE's layer_hp_adjust folds hull into armor. Star Chess has three independent pools.
	var flat_hp := {&"shield":mods.get("shield_flat",0.) + float(card.get("temp_shield_flat", 0.)),
		&"armor":mods.get("armor_flat",0.) + card.get("salvage_armor",0) + card.get("perm_armor",0)}
	for layer in EveCombatCore.LAYERS:
		s.max_hp[layer] = s.max_hp[layer] * hp + flat_hp.get(layer, 0.)
		s.hp[layer] = s.max_hp[layer]
		s.hp[layer] *= 1. - float(mods.get("start_hp_loss",0.))
	# The projector grants a single additive speed bonus, including its shield term.
	for p in equipment:
		if p.has("speed_per_shield"):
			var shield_power := (s.dmg_shield + float(mods.shield_dmg_flat)) * (1. + float(mods.get("shield_dmg_pct", 0.)))
			mods.atk_speed += shield_power * p.speed_per_shield * .01
	s.cycle_scale(1. / maxf(.1, 1. + float(card.get("perm_atk_speed",0.)) + float(mods.get("atk_speed",0.))))
	if mods.has("fixed_speed"): s.weapon_cycle = 1. / mods.fixed_speed
	if mods.has("move_speed"): s.speed_scale(1. + mods.move_speed)
	s.shield_pierce += float(mods.get("penetration",0.))
	s.set_meta(&"sc_cap_max_delta", int(card.get("perm_cap_delta",0)) + int(card.get("temp_cap_delta",0)) + int(mods.get("cap_delta",0)))
	s.set_meta(&"sc_mods", mods)
	s.set_meta(&"sc_equipment", equipment)


static func build_fleet(cards: Array, team: int) -> Array[EveShip]:
	var entries := []
	var valid := []
	for card in cards:
		var key: String = "condor" if card.id == "merlin" else card.id
		if not key in _hulls: continue
		entries.append({"ship_key":key, "star":1})
		valid.append(card)
	var factory := FACTORY.new()
	var ships := factory.build_from_entries(entries, team)
	for i in ships.size():
		var s := ships[i]
		s.id = 1 + team * _hulls.size() + _hulls.find(String(s.ship_key))
		var card: Dictionary = valid[i]
		var perm := maxi(1, int(card.get("level", 1)))
		var level := effective_level(card)
		var t2 := bool(card.get("t2", false))
		var promoted := t2 or bool(card.get("tech_upgraded", false)) or int(card.get("copies", 1)) >= 4
		s.star = 3 if promoted else 1
		s.set_meta(LEVEL.META, level)
		s.set_meta(&"sc_perm_level", perm)
		s.set_meta(&"sc_temp_level", level - perm)
		s.set_meta(&"sc_t2", t2)
		s.set_meta(&"sc_promoted", promoted)
		s.set_meta(&"sc_card_ref", card)
		var raw_row := TABLE.find_row(String(s.ship_key))
		var info: Dictionary = row_to_card(raw_row, false) if not raw_row.is_empty() else find_card(String(s.ship_key))
		s.set_meta(&"sc_v21", true)
		s.role = StringName(info.role)
		s.is_ew = info.role == "电子战"
		s.role_id = &"defense" if info.role in ["防御型", "加强型"] else (&"logi" if info.role == "后勤" else &"attack")
		s.range_cells = info.range
		s.speed_cells = info.speed
		s.speed_scale(MOVE_SPEED_MULT)
		s.set_meta(&"sc_pacing", true)
		for layer in EveCombatCore.LAYERS:
			s.max_hp[layer] = float(info[layer]) * _hp_mult(level)
			s.resists[layer] = PackedFloat32Array([0,0,0,0])
		s.hp = s.max_hp.duplicate()
		var power := _damage_mult(level)
		s.dmg_shield = info.dmg_shield * power + float(card.get("module_power", 0))
		s.dmg_armor = info.dmg_armor * power
		s.attack = s.dmg_shield
		s.weapon_damage = s.dmg_shield + s.dmg_armor
		s.weapon_cycle = 1. if t2 and s.ship_key == &"corax" else info.atk_interval
		s.attack_interval = s.weapon_cycle
		s.base_crit_rate = info.crit_rate
		s.base_crit_effect = info.crit_effect
		s.shield_pierce = 0.
		s.passive_shield = 0.
		s.active_shield = 0.
		s.active_armor = 0.
		s.logistics_repair = 0.
		s.logistics_repair_secondary = 0.
		_modifiers(s, card, level)
		s.armor_struct = s.max_hp.armor
		TUNING.apply_to_ship(s, String(s.ship_key))
	return ships
