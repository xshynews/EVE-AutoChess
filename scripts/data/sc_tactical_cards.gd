extends RefCounted

## effects_ref.js 311002/3, 313001/3/7–12. Core uses the Star Chess +1.
## data.js 1731 awt uses two ordinary coins. Resolve each separately.
const CARDS := {
	"copy_fleet": {"id":"copy_fleet", "name":"舰体镜像", "category":"support_token", "subclass":"经济", "target_mode":"none", "cost":0, "desc":"在场舰船各复制一张到手牌。", "effect":{"kind":"copy_fleet"}},
	"small_invest": {"id": "small_invest", "name": "小额投资", "category": "support_token", "commander_tag":"专属", "unsellable":true, "subclass": "经济", "target_mode": "none", "cost": 0, "desc": "随机复制一艘在场舰船到手牌。", "effect": {"kind": "commander_copy"}},
	"copy_ship": {"id": "copy_ship", "name": "复制", "category": "support_token", "commander_tag":"专属", "unsellable":true, "subclass": "经济", "target_mode": "none", "cost": 0, "desc": "复制上次手动打出的非镜像舰船。将复制出的舰船打出后回到待复制状态；连续打出多艘时复制最后打出的那艘。没有记录时无法使用。", "effect": {"kind": "commander_copy"}},
	"invest_genius": {"id": "invest_genius", "name": "投资天才", "category": "support_token", "commander_tag":"专属", "unsellable":true, "subclass": "经济", "target_mode": "ally_ship", "cost": 0, "desc": "指定一艘在场友舰，获得 4 张同名牌。", "effect": {"kind": "commander_copy"}},
	"core": {"id":"core", "name":"核心", "category":"core", "subclass":"增益", "target_mode":"ally_ship", "cost":0, "desc":"指定一艘己方舰船等级+1，触发核心与谐波效果。", "effect":{"kind":"level", "level":1, "listeners":["core","谐波"]}},
	"core_adv": {"id":"core_adv", "name":"高级核心", "category":"core", "subclass":"增益", "target_mode":"ally_ship", "cost":0, "desc":"指定一艘己方舰船等级+4，触发核心与谐波效果。", "effect":{"kind":"level", "level":4, "listeners":["core","谐波"]}},
	"uprising": {"id":"uprising", "name":"起义", "category":"core", "subclass":"增益", "target_mode":"ally_ship", "cost":0, "desc":"对指定舰船连续使用两张【核心】。", "effect":{"kind":"play_card", "card":"core", "count":2}},
	"ship_upgrade": {"id":"ship_upgrade", "name":"舰船升级", "category":"strategy", "subclass":"增益", "target_mode":"ally_ship", "cost":0, "desc":"指定一艘舰船等级+4。", "effect":{"kind":"level", "level":4}},
	"ship_upgrade_adv": {"id":"ship_upgrade_adv", "name":"高级舰船升级", "category":"strategy", "subclass":"增益", "target_mode":"ally_ship", "cost":0, "desc":"指定一艘舰船等级+8。", "effect":{"kind":"level", "level":8}},
	"cap_mgmt": {"id":"cap_mgmt", "name":"电容管理", "category":"strategy", "subclass":"增益", "target_mode":"ally_ship", "cost":0, "desc":"指定一艘盖伦特舰船本回合电容上限-5，每次使用增强5点，最多降低20点。", "effect":{"kind":"temp_cap_delta", "faction":"盖伦特", "step":-5, "limit":-20}},
	"cap_mgmt_adv": {"id":"cap_mgmt_adv", "name":"高级电容管理", "category":"strategy", "subclass":"增益", "target_mode":"ally_ship", "cost":0, "desc":"指定一艘盖伦特舰船本回合电容上限-10，每次使用增强10点，最多降低40点。", "effect":{"kind":"temp_cap_delta", "faction":"盖伦特", "step":-10, "limit":-40}},
	"ship_select": {"id":"ship_select", "name":"舰船遴选", "category":"strategy", "subclass":"经济", "target_mode":"none", "cost":0, "desc":"随机获得一艘盖伦特舰船。", "effect":{"kind":"grant", "ships":1, "faction":"盖伦特"}},
	"ship_select_adv": {"id":"ship_select_adv", "name":"高级舰船遴选", "category":"strategy", "subclass":"经济", "target_mode":"none", "cost":0, "desc":"从三艘盖伦特舰船中选择一艘。", "effect":{"kind":"grant", "ships":1, "faction":"盖伦特", "choices":3}},
	"temp_armor_plate": {"id":"temp_armor_plate", "name":"临时装甲附甲板", "category":"strategy", "subclass":"增益", "target_mode":"none", "cost":0, "desc":"全体盖伦特舰船本回合获得50+25×已打出的策略牌数的临时装甲（含本张）。本回合临时等级+1。", "effect":{"kind":"temp_armor", "faction":"盖伦特", "base":50, "per_strategy":25, "include_self":true}},
	"temp_armor_plate_adv": {"id":"temp_armor_plate_adv", "name":"高级临时装甲附甲板", "category":"strategy", "subclass":"增益", "target_mode":"none", "cost":0, "desc":"全体盖伦特舰船本回合获得100+50×已打出的策略牌数的临时装甲（含本张）。本回合临时等级+2。", "effect":{"kind":"temp_armor", "faction":"盖伦特", "base":100, "per_strategy":50, "include_self":true}},
	"accel_upgrade": {"id":"accel_upgrade", "name":"加速升级", "category":"support_token", "subclass":"增益", "target_mode":"ally_ship", "cost":0, "desc":"指定一艘在场舰船等级+5。", "effect":{"kind":"level", "level":5}},
	"clone_time": {"id":"clone_time", "name":"复刻时间", "category":"support_token", "subclass":"经济", "target_mode":"ally_ship", "cost":0, "desc":"指定一艘在场的护卫、驱逐或巡洋舰，获得同名舰船。", "effect":{"kind":"copy_ship", "tiers":[1,2,3], "copies":1}},
	"equip_box": {"id":"equip_box", "name":"装备箱", "category":"support_token", "subclass":"经济", "target_mode":"none", "cost":0, "desc":"随机获得一件基础装备。", "effect":{"kind":"grant", "quality":1, "equips":1}},
	"five_ships": {"id":"five_ships", "name":"五子送福", "category":"support_token", "subclass":"经济", "target_mode":"none", "cost":0, "desc":"随机获得五艘舰船。", "effect":{"kind":"grant", "ships":5}},
}


# MatchSystems grants prints by exact catalog ID. Lookup aliases are not stock.
const SHIPS := preload("res://scripts/data/eve_ship_table.gd")
static var _ship_ids: Array = SHIPS.ROWS.map(func(row: Array) -> String: return row[0])


static func is_copy_candidate(card: Dictionary) -> bool:
	return not card.get("nest", false) and not card.get("summon", false) \
			and card.get("id", "") in _ship_ids


## Record the incoming card, including the spent source of a board merge.
## A copy_ship print retains _mirror_copy through deployment and recall.
static func remember_ship(kit: Dictionary, card: Dictionary, auto_deployed: bool = false) -> void:
	if auto_deployed or not is_copy_candidate(card):
		return
	if card.get("_mirror_copy", false):
		# 复制出的舰船打出后清空记录，回到「待复制」状态；撤回重打不重复清空后续记录。
		if not card.get("_mirror_consumed", false):
			kit.last_ship = ""
			card["_mirror_consumed"] = true
		return
	kit.last_ship = card.id


static func mirror_target(kit: Dictionary) -> String:
	var id: String = str(kit.get("last_ship", ""))
	return id if id in _ship_ids else ""


static func all() -> Array:
	return CARDS.values()


static func find(id: String) -> Dictionary:
	return CARDS.get(id, {})


static func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if CARDS.size() != 19: errors.append("token coverage")
	for id in CARDS:
		var c: Dictionary = CARDS[id]
		if c.id != id or c.name.is_empty() or c.desc.is_empty() or c.cost != 0 or not c.effect.has("kind") \
				or c.category not in ["core","strategy","support_token"] or c.target_mode not in ["ally_ship","none"] \
				or c.subclass not in ["增益","经济","控制","伤害"]:
			errors.append(id)
	return errors
