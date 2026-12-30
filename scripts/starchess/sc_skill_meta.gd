extends RefCounted

## 星舰技能/文案统一读取接口。
## 原始数据源保持不变（Design 表 / Catalog 表），所有改写统一来自 sc_tuning.skill_overrides。
## 展示侧（图鉴、商店卡、卡面描述、技能预览、战斗日志、检查器、VFX 技能标题等）都先经过这里。
const Design := preload("res://scripts/data/sc_ship_design_table.gd")
const TUNING := preload("res://scripts/starchess/sc_tuning.gd")


static func canonical_id(id: String) -> String:
	return "condor" if id == "merlin" else id


static func overrides(ship_id: String) -> Dictionary:
	return TUNING.skill_overrides(canonical_id(ship_id))


static func has_override(ship_id: String, field: String) -> bool:
	return overrides(ship_id).has(field)


## Design 表 / 技能预览目录同构字段：skill_name / skill_text / skill_lv10..100 / t2_*。
static func apply_to_design(row: Dictionary, ship_id: String = "") -> Dictionary:
	if row.is_empty(): return {}
	var sid := canonical_id(ship_id if ship_id != "" else str(row.get("id", "")))
	var o := overrides(sid)
	if o.is_empty(): return row.duplicate(true)
	var out := row.duplicate(true)
	if o.has("skillName"): out["skill_name"] = o["skillName"]
	if o.has("skillText"): out["skill_text"] = o["skillText"]
	if o.has("skillLv10"): out["skill_lv10"] = o["skillLv10"]
	if o.has("skillLv40"): out["skill_lv40"] = o["skillLv40"]
	if o.has("skillLv100"): out["skill_lv100"] = o["skillLv100"]
	if o.has("t2Name"): out["t2_name"] = o["t2Name"]
	if o.has("upgradeText"): out["upgrade_text"] = o["upgradeText"]
	if o.has("t2Skill"): out["t2_skill"] = o["t2Skill"]
	if o.has("t2Kw") and o["t2Kw"] is Dictionary:
		var base_kw: Dictionary = out.get("t2_kw", {}) if out.get("t2_kw", {}) is Dictionary else {}
		var merged := base_kw.duplicate(true)
		for kw in o["t2Kw"].keys(): merged[kw] = o["t2Kw"][kw]
		out["t2_kw"] = merged
	return out


static func design(ship_id: String) -> Dictionary:
	var key := canonical_id(ship_id)
	var row: Dictionary = Design.SHIPS.get(key, {})
	return apply_to_design(row, key) if not row.is_empty() else {}


## CardMeta 的 SHIPS 行字段（skill_name/skill_text/stages/t2_name/t2_effect/t2_skill）。
static func apply_to_card_meta(row: Dictionary, ship_id: String = "") -> Dictionary:
	if row.is_empty(): return row
	var sid := canonical_id(ship_id if ship_id != "" else str(row.get("id", "")))
	var o := overrides(sid)
	if o.is_empty(): return row
	var out := row.duplicate(true)
	if o.has("skillName"): out["skill_name"] = o["skillName"]
	if o.has("skillText"): out["skill_text"] = o["skillText"]
	var stages: Array = out.get("stages", []).duplicate()
	if stages.size() >= 3:
		if o.has("skillLv10"): stages[0] = o["skillLv10"]
		if o.has("skillLv40"): stages[1] = o["skillLv40"]
		if o.has("skillLv100"): stages[2] = o["skillLv100"]
		out["stages"] = stages
	if o.has("t2Name"): out["t2_name"] = o["t2Name"]
	if o.has("t2Skill"):
		out["t2_skill"] = o["t2Skill"]
	elif (o.has("skillText") or o.has("upgradeText")) and str(row.get("t2_skill", "")).strip_edges() != "":
		var base_design: Dictionary = Design.SHIPS.get(sid, {})
		var st := str(o.get("skillText", base_design.get("skill_text", row.get("skill_text", "")))).strip_edges()
		var up := str(o.get("upgradeText", base_design.get("upgrade_text", ""))).strip_edges()
		var composed := st
		if not up.is_empty(): composed += ("；" if composed != "" else "") + up
		out["t2_skill"] = composed
	if o.has("upgradeText"):
		var txt := str(o["upgradeText"]).strip_edges()
		var tag := str(out.get("t2_tag", ""))
		var eff := txt
		if not tag.is_empty():
			eff = eff.trim_prefix("【" + tag + "】").trim_prefix(tag + "：").trim_prefix(tag + ":")
		out["t2_effect"] = eff
		out["upgrade_text"] = txt
	if o.has("t2Kw") and o["t2Kw"] is Dictionary and not o.has("upgradeText"):
		var kw_o: Dictionary = o["t2Kw"]
		var tag2 := str(out.get("t2_tag", ""))
		if kw_o.has(tag2): out["t2_effect"] = kw_o[tag2]
		elif kw_o.size() == 1: out["t2_effect"] = kw_o.values()[0]
	return out
