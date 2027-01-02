extends RefCounted

## All mutable state belongs to a seat. Call on_merge after granting the ordinary
## merge level bonus, before adding copies. After sim.setup use bind_combat_hooks
## and tick each seat per simulation step, or call all combat hooks manually.
const SHIP_TABLE := "res://scripts/data/sc_ship_design_table.gd"
const TOKEN_TABLE := "res://scripts/data/sc_tactical_cards.gd"
const EMPIRES := {"加达里":"caldari", "米玛塔尔":"minmatar", "艾玛":"amarr", "盖伦特":"gallente"}
const STRATEGIES := ["ship_upgrade", "cap_mgmt", "ship_select", "temp_armor_plate"]
const CELL_METERS := 6000.0
const SkillMeta := preload("res://scripts/starchess/sc_skill_meta.gd")

# ships_52.json v2 picks, merlin -> condor. Empty T2 entries use upgradeText.
# name, faction, cost, t2Name, kwEffects, t2Kw, resKw, resEffect
const HULLS := {
	"condor": ["小鹰级","加达里",1,"女妖级",{},{"技能":"震爆弹可多发射一枚"},"",""],
	"kestrel": ["茶隼级","加达里",1,"蝎尾怪级",{"入场":"获得1次免费刷新"},{"入场":"获得2次免费刷新"},"",""],
	"bantam": ["矮脚鸡级","加达里",1,"麒麟级",{"合流":"每当打出【加达里】舰船牌时，等级最低其他3艘【加达里】舰船等级+1"},{"合流":"每当打出【加达里】舰船牌时，等级最低的其他3艘【加达里】舰船等级+2"},"",""],
	"cormorant": ["海燕级","加达里",2,"飞燕级",{},{"技能":"EMP导弹改为发射一枚影响3*3格范围的拦截泡，让敌方舰船在5秒内不可移动，无效时间按海燕级等级提升"},"入场","舰船触发2次【入场】效果后，海燕级的电容量上限永久-5且等级+1"],
	"corax": ["渡鸦级","加达里",2,"鹳鸟级",{"入场":"自身及随机2名其他舰船等级+1"},{"入场":"自身及随机2名其他舰船等级+2"},"",""],
	"moa": ["巨鸟级","加达里",3,"希尔博拉斯级",{"入场":"【加达里】舰船等级+1"},{"入场":"【加达里】舰船等级+2"},"",""],
	"caracal": ["狞獾级","加达里",3,"希尔博拉斯级",{},{"入场":"自身及随机2名其他在场舰船等级+2"},"入场","自身及随机2名其他在场舰船等级+1"],
	"osprey": ["鱼鹰级","加达里",3,"皇冠蜥级",{},{"谐波":"当有舰船释放技能，该舰船获得4级临时等级"},"谐波","当有舰船释放技能，该舰船获得2级临时等级"],
	"drake": ["幼龙级","加达里",4,"夜鹰级",{},{"谐波":"每当你的舰船触发【入场】效果，随机3艘舰船等级+2"},"谐波","每当你的舰船触发【入场】效果，随机3艘舰船等级+1"],
	"ferox": ["猛鲑级","加达里",4,"兀鹫级",{"入场":"获得一张带【入场】的舰船牌"},{"入场":"从带【入场】的3张舰船牌中选择一张"},"",""],
	"burst": ["爆发级","米玛塔尔",1,"手术刀级",{"预备":"对最近的一艘【米玛塔尔】舰船使用一张【核心】"},{"预备":"对最近的两艘【米玛塔尔】舰船使用一张【核心】"},"",""],
	"rifter": ["裂谷级","米玛塔尔",1,"猎狼级",{},{"技能":"技能伤害会恢复猎狼级30%护盾值。"},"殉爆","每当你拥有【殉爆】效果的舰船被击毁，本回合裂谷级的攻击速度+20%。"],
	"slasher": ["伐木者级","米玛塔尔",1,"利爪级",{"殉爆":"伐木者级等级永久+2"},{"殉爆":"伐木者级等级永久+4"},"",""],
	"stabber": ["刺客级","米玛塔尔",3,"流浪级",{},{"技能":"每次快速射击后射程+1。"},"谐波","对刺客级使用【核心】时，其攻击速度永久+5%。"],
	"rupture": ["断崖级","米玛塔尔",3,"阔刀级",{"预备":"获得一张【核心】，对自己使用一张【核心】。"},{"预备":"【预备】获得一张【核心】，对自己使用一张【核心】，对自己使用【核心】获得双倍加成。"},"",""],
	"cyclone": ["飓风级","米玛塔尔",4,"月刃级",{},{"殉爆":"每当你拥有【殉爆】效果的舰船牌阵亡时，飓风级的临时等级+20。"},"殉爆","每当你拥有【殉爆】效果的舰船牌阵亡时，飓风级的临时等级+10。"],
	"talwar": ["弯刀级","米玛塔尔",2,"天梯级",{"殉爆":"获得一张【核心】"},{"殉爆":"【殉爆】获得2张【核心】，每张使指定舰船等级+1。"},"",""],
	"scythe": ["镰刀级","米玛塔尔",3,"曲剑级",{"预备":"自身及左右1格的舰船获得【殉爆】：击败者等级临时降低10%（每回合战斗限1次）。"},{"预备":"自身及左右1格的舰船获得【殉爆】：击败者等级临时降低20%（每回合战斗限1次）。"},"",""],
	"thrasher": ["长尾鲛级","米玛塔尔",2,"剑齿虎级",{},{"技能":"瞄准射击对命中的敌方造成1秒瘫痪效果。"},"殉爆","每当你拥有的【殉爆】舰船牌阵亡时，本回合长尾鲛级的电容量上限-10。"],
	"tempest": ["狂暴级","米玛塔尔",5,"恶狼级",{"殉爆":"临时等级+10。"},{"殉爆":"临时等级+20"},"谐波","本回合每使用5张【核心牌】，获得1次复生。"],
	"raven": ["乌鸦级","加达里",5,"魔像级",{"入场":"全体己方舰船等级+1"},{"入场":"全体己方舰船等级+2"},"",""],
	"scorpion": ["毒蝎级","加达里",5,"寡妇级",{},{"谐波":"己方舰船释放技能时，寡妇级获得40点电容量以及8临时等级"},"谐波","己方舰船释放技能时，毒蝎级增加15点电容量以及4临时等级"],
	"rokh": ["鹏鲲级","加达里",5," 鹏鲲级海军型",{"接敌":"等级最高的3艘【加达里】舰船获得自身20%对盾伤害、对甲伤害的护盾值、装甲值。若其中包含鹏鲲级，则效果翻倍到40%。"},{"接敌":"等级最高的6艘【加达里】舰船获得自身20%对盾伤害、对甲伤害的护盾值、装甲值。若其中包含鹏鲲级，则效果翻倍到40%。"},"",""],
	"typhoon": ["台风级","米玛塔尔",5,"黑豹级",{},{"谐波":"你的其他舰船牌获得临时等级时，黑豹级获得全部效果。"},"谐波","你的其他舰船牌获得临时等级时，台风级获得一半效果（不超过自身真实等级的1倍）"],
	"punisher": ["惩罚者级","艾玛",1,"复仇级",{"预备":"艾玛皇权的等级+2"},{"预备":"艾玛皇权的等级+4"},"",""],
	"inquisitor": ["检察官级","艾玛",1,"执事级",{"预备":"检察官级的临时等级及艾玛皇权等级额外+3。"},{"预备":"检察官级的临时等级及艾玛皇权等级额外+3，触发两次。"},"谐波","召唤单位获得3临时等级。"],
	"maelstrom": ["死亡漩涡级","米玛塔尔",5,"死亡漩涡级舰队型",{"入场":"获得1张【高级核心】"},{"入场":"【核心】牌提升的等级+2"},"谐波","【核心】牌提升的等级+1"],
	"incursus": ["因卡萨斯级","盖伦特",1,"伊什库尔级",{"合流":"每次有己方舰船合流，该舰船额外提升1级"},{"合流":"每次有己方舰船合流，该舰船额外提升1级"},"",""],
	"tristan": ["特里斯坦级","盖伦特",1,"纳美西斯级",{"殉爆":"发射2架与自身等级相同的无人机"},{"殉爆":"发射2架与自身等级相同的无人机"},"",""],
	"navitas": ["纳维达斯级","盖伦特",1,"纳维达斯级海军型",{},{"谐波":"每回合首次有舰船【合流】时，获得一张【高级舰船遴选】战场策略牌"},"谐波","每回合首次有舰船【合流】时，获得一张【舰船遴选】战场策略牌"],
	"hurricane": ["暴风级","米玛塔尔",4,"斯雷普尼级",{"预备":"随机对3名不同【米玛塔尔】舰船牌使用1张【核心】。"},{"预备":"随机对6名不同【米玛塔尔】舰船牌使用1张【核心】。"},"",""],
	"algos": ["阿尔格斯级","盖伦特",2,"占星级",{},{"谐波":"每当你使用战场效应牌时，己方装备了最多件数的己方1艘【盖伦特】舰船等级+2。"},"谐波","每当你使用战场效应牌时，己方装备了最多件数的己方1艘【盖伦特】舰船等级+1。"],
	"catalyst": ["促进级","盖伦特",2,"厄里斯级",{},{"谐波":"每回合首次使用战场效应牌时，获得一张【高级临时装甲附甲板】"},"谐波","每回合首次使用战场效应牌时，获得一张【临时装甲附甲板】"],
	"apocalypse": ["灾难级","艾玛",5,"帕拉丁级",{},{"谐波":"每当【艾玛皇权】等级提升时，核心等级额外+2。每次普攻恢复双倍电容量。"},"谐波","每当【艾玛皇权】等级提升时，核心等级额外+1。"],
	"omen": ["启示级","艾玛",3,"狂热级",{},{"谐波":"每当你使用【艾玛】舰船牌时，【艾玛皇权】等级+6。"},"谐波","每当你使用【艾玛】舰船牌时，【艾玛皇权】等级+3。"],
	"dragoon": ["龙骑兵级","艾玛",2,"教皇级",{},{"谐波":"每当你出售2名场上舰船后，获得1次临时刷新。"},"谐波","每当你出售4名场上舰船后，获得1次临时刷新。"],
	"executioner": ["刽子手级","艾玛",1,"十字军级",{"入场":"自身及艾玛皇权等级+3"},{"入场":"自身及艾玛皇权等级+6。"},"",""],
	"armageddon": ["末日沙场级","艾玛",5,"救世级",{},{"谐波":"每当你出售场上舰船牌后，【艾玛皇权】等级+1。"},"谐波","每当你出售2名场上舰船牌后，【艾玛皇权】等级+1。"],
	"maller": ["暴君级","艾玛",3,"渎圣级",{"预备":"自身及【艾玛皇权】等级+2。"},{"预备":"自身及【艾玛皇权】等级+4。"},"",""],
	"augoror": ["奥格诺级","艾玛",3,"守卫级",{},{"预备":"每当你的舰船牌触发【预备】效果时，己方所有舰船牌及艾玛皇权等级+2。"},"预备","每当你的舰船牌触发【预备】效果时，随机3张舰船牌及艾玛皇权等级+1。"],
	"coercer": ["强制者级","艾玛",2,"异端级",{"预备":"你穿戴装备最多的1张舰船牌等级+2，且【艾玛皇权】等级+1"},{"预备":"你穿戴装备最多的1张舰船牌等级+2，且【艾玛皇权】等级+1，触发两次。"},"",""],
	"abaddon": ["地狱天使级","艾玛",5,"地狱天使级海军型",{"入场":"【艾玛皇权】等级+2，并且随机触发2张舰船牌的【预备】效果。"},{"入场":"【艾玛皇权】等级+4，并且随机触发4张舰船牌的【预备】效果。"},"",""],
	"harbinger": ["先驱者级","艾玛",4,"救赎级",{"接敌":"随机触发2名【艾玛】舰船牌的【预备】效果。"},{"接敌":"随机触发4名【艾玛】舰船牌的【预备】效果。"},"",""],
	"prophecy": ["先知级","艾玛",4,"永灭级",{"接敌":"获得自身等级×1%的攻击速度。"},{"接敌":"获得自身等级×2%的攻击速度。"},"",""],
	"thorax": ["托勒克斯级","盖伦特",3,"戴默斯级",{"接敌":"对甲伤害永久提升7点，每次使用战场策略牌对甲伤害永久提升7点"},{"接敌":"对甲伤害永久提升14点，每次使用战场策略牌对甲伤害永久提升14点"},"",""],
	"vexor": ["狂怒者级","盖伦特",3,"伊什塔级",{"入场":"获得一张【舰船升级】战场策略牌。"},{"入场":"获得一张【高级舰船升级】战场策略牌。"},"",""],
	"exequror": ["送葬者级","盖伦特",3,"奥内罗斯级",{},{"谐波":"造成伤害时，额外回复50+100%对甲伤害的装甲值。\n敌方舰船对己方舰船装甲造成有效伤害时，送葬者级对自身周围1格的敌方舰船造成10%装甲值的对甲伤害。"},"谐波","敌方舰船对己方舰船装甲造成有效伤害时，送葬者级对自身周围1格的敌方舰船造成10%装甲值的对甲伤害。"],
	"brutix": ["布鲁提克斯级","盖伦特",4,"阿斯塔特级",{"预备":"获得一张【电容管理】战场策略牌"},{"预备":"获得一张【高级电容管理】战场策略牌"},"",""],
	"myrmidon": ["弥尔米顿级","盖伦特",4,"曙光女神级",{"入场":"自身等级+2并获得1张【舰船遴选】战场策略牌"},{"入场":"自身等级+4并获得1张【高级舰船遴选】战场策略牌"},"",""],
	"dominix": ["多米尼克斯级","盖伦特",5,"罪恶级",{"突击":"获得10级临时等级"},{"突击":"获得20级临时等级"},"",""],
	"megathron": ["万王宝座级","盖伦特",5,"克洛诺斯级",{},{"谐波":"己方舰船每【合流】3次，随机获得1张【高级战场策略牌】。"},"谐波","己方舰船每【合流】3次，随机获得1张【战场策略牌】。"],
	"hyperion": ["亥伯龙神级","盖伦特",5,"亥伯龙神级海军型",{},{"谐波":"亥伯龙神级在场时，每隔10秒己方舰船获得持续3秒的电子战、瘫痪免疫。"},"谐波","亥伯龙神级在场时，每隔10秒己方舰船获得持续1秒的电子战、瘫痪免疫。"],
}

# Star Chess defaults: name, category, subclass, target_mode, desc, effect
const TOKENS := {
	"core": ["核心","core","增益","ally_ship","指定一艘己方舰船等级+1，触发核心与谐波效果。",{"kind":"level","level":1,"listeners":["core","谐波"]}],
	"core_adv": ["高级核心","core","增益","ally_ship","指定一艘己方舰船等级+4，触发核心与谐波效果。",{"kind":"level","level":4,"listeners":["core","谐波"]}],
	"uprising": ["起义","core","增益","ally_ship","对指定舰船连续使用两张【核心】。",{"kind":"play_card","card":"core","count":2}],
	"ship_upgrade": ["舰船升级","strategy","增益","ally_ship","指定一艘舰船等级+4。",{"kind":"level","level":4}],
	"ship_upgrade_adv": ["高级舰船升级","strategy","增益","ally_ship","指定一艘舰船等级+8。",{"kind":"level","level":8}],
	"cap_mgmt": ["电容管理","strategy","增益","ally_ship","指定一艘盖伦特舰船本回合电容上限-5，每次使用增强5点，最多降低20点。",{"kind":"temp_cap_delta","faction":"盖伦特","step":-5,"limit":-20}],
	"cap_mgmt_adv": ["高级电容管理","strategy","增益","ally_ship","指定一艘盖伦特舰船本回合电容上限-10，每次使用增强10点，最多降低40点。",{"kind":"temp_cap_delta","faction":"盖伦特","step":-10,"limit":-40}],
	"ship_select": ["舰船遴选","strategy","经济","none","随机获得一艘盖伦特舰船。",{"kind":"grant","ships":1,"faction":"盖伦特"}],
	"ship_select_adv": ["高级舰船遴选","strategy","经济","none","从三艘盖伦特舰船中选择一艘。",{"kind":"grant","ships":1,"faction":"盖伦特","choices":3}],
	"temp_armor_plate": ["临时装甲附甲板","strategy","增益","none","全体盖伦特舰船本回合获得50+25×已打出的策略牌数的临时装甲（含本张）。本回合临时等级+1。",{"kind":"temp_armor","faction":"盖伦特","base":50,"per_strategy":25,"include_self":true}],
	"temp_armor_plate_adv": ["高级临时装甲附甲板","strategy","增益","none","全体盖伦特舰船本回合获得100+50×已打出的策略牌数的临时装甲（含本张）。本回合临时等级+2。",{"kind":"temp_armor","faction":"盖伦特","base":100,"per_strategy":50,"include_self":true}],
	"accel_upgrade": ["加速升级","support_token","增益","ally_ship","指定一艘在场舰船等级+5。",{"kind":"level","level":5}],
	"clone_time": ["复刻时间","support_token","经济","ally_ship","指定一艘在场的护卫、驱逐或巡洋舰，获得同名舰船。",{"kind":"copy_ship","tiers":[1,2,3],"copies":1}],
	"equip_box": ["装备箱","support_token","经济","none","随机获得一件基础装备。",{"kind":"grant","quality":1,"equips":1}],
	"five_ships": ["五子送福","support_token","经济","none","随机获得五艘舰船。",{"kind":"grant","ships":5}],
}


static func _optional_table(path: String, key: String) -> Dictionary:
	if ResourceLoader.exists(path):
		var script := load(path) as Script
		if script != null:
			return script.get_script_constant_map().get(key, {})
	return {}


static var _designs := _optional_table(SHIP_TABLE, "SHIPS")
static var _tokens := _optional_table(TOKEN_TABLE, "CARDS")


static func _key(id: String) -> String:
	return "condor" if id == "merlin" else id


static func _id(card: Dictionary) -> String:
	return _key(str(card.get("id", "")))


static func ship_design(id: String) -> Dictionary:
	id = _key(id)
	if not HULLS.has(id): return {}
	var r: Array = HULLS[id]
	var row := {"id":id, "name":r[0], "faction":r[1], "cost":r[2], "tier":r[2],
		"t2_name":r[3], "break_type":"T2",
		"keywords":r[4].keys(), "kw_effects":r[4], "t2_kw":r[5], "res_kw":r[6], "res_effect":r[7]}
	row.merge(_designs.get(id, {}), true)
	row = SkillMeta.apply_to_design(row, id)
	row.t2_name = str(row.t2_name).strip_edges()
	return row.duplicate(true)


static func make_ship(id: String) -> Dictionary:
	var d := ship_design(id)
	if d.is_empty(): return {}
	return {"id":d.id, "name":d.name, "faction_cn":d.faction, "empire":EMPIRES[d.faction],
		"tier":d.tier, "level":1, "temp_level":0, "copies":1, "t2":false, "elite":false,
		"t2_name":d.t2_name, "break_type":d.break_type, "equips":[], "revives":0,
		"keywords":d.keywords, "kw_effects":d.kw_effects, "res_kw":d.res_kw, "res_effect":d.res_effect}


static func make_tactic(id: String) -> Dictionary:
	if not TOKENS.has(id): return {}
	var t: Array = TOKENS[id]
	var card := {"id":id, "name":t[0], "category":t[1], "subclass":t[2], "target_mode":t[3],
		"cost":0, "desc":t[4], "effect":t[5]}
	card.merge(_tokens.get(id, {}), true)
	card = card.duplicate(true)
	card.params = card.effect
	if card.params.kind == "temp_armor":
		# Keep effect and params identical for MatchSystems / 复现 copies.
		card.effect.temp_level = 2 if id.ends_with("_adv") else 1
		if "临时等级" not in card.desc:
			card.desc += "本回合临时等级+%d。" % card.effect.temp_level
	return card


static func _ensure(state: Dictionary) -> void:
	for key in ["units", "hand", "tactics", "events"]:
		if not state.has(key): state[key] = []
	for key in ["seat", "energy", "free_rerolls", "amarr_royalty", "merges_this_round",
			"merges_total", "tactics_this_round", "cores_this_round", "board_sales_count",
			"strategies"]:
		if not state.has(key): state[key] = 0


static func _rng(state: Dictionary, rng: RandomNumberGenerator) -> RandomNumberGenerator:
	if rng != null: return rng
	if not state.has("_keyword_rng"):
		var fallback := RandomNumberGenerator.new()
		fallback.seed = int(state.get("seed", state.get("seat", 0)))
		state._keyword_rng = fallback
	return state._keyword_rng


static func _rank(card: Dictionary) -> int:
	return 2 if card.get("t2", false) else 1


static func _level(card: Dictionary) -> int:
	return maxi(1, int(card.get("level", 1)) + int(card.get("temp_level", 0)))


static func _faction(card: Dictionary) -> String:
	var faction := str(card.get("faction_cn", card.get("faction", card.get("empire", ""))))
	if EMPIRES.has(faction): return faction
	if faction in EMPIRES.values(): return EMPIRES.find_key(faction)
	return HULLS[_id(card)][1] if HULLS.has(_id(card)) else ""


static func _valid(state: Dictionary, i: int) -> bool:
	return i >= 0 and i < state.units.size()


static func _indices(state: Dictionary, faction := "", exclude := -1) -> Array:
	var result := []
	for i in state.units.size():
		if i != exclude and (faction.is_empty() or _faction(state.units[i]) == faction):
			result.append(i)
	return result


static func _sample(pool: Array, count: int, rng: RandomNumberGenerator) -> Array:
	var result := []
	var rest := pool.duplicate()
	for n in mini(count, rest.size()):
		result.append(rest.pop_at(rng.randi_range(0, rest.size() - 1)))
	return result


static func _cell(state: Dictionary, i: int) -> Vector2i:
	# Arena cells are (row, column). Changing column moves left/right.
	var pos = state.units[i].get("cell", Vector2i(0, i))
	if pos is Array and pos.size() >= 2: return Vector2i(pos[0], pos[1])
	if pos is int: return Vector2i(0, pos)
	return Vector2i(pos)


static func _equipped(state: Dictionary, faction := "") -> Array:
	var best := []
	var size := -1
	for i in _indices(state, faction):
		var count: int = state.units[i].get("equips", []).size()
		if count > size:
			best = [i]
			size = count
	return best


static func _event(state: Dictionary, kind: String, i: int, tag: String, targets := [],
		delta := 0, temp := false, extra := {}) -> void:
	var id := _id(state.units[i]) if _valid(state, i) else ""
	var event := {"kind":kind, "ship_id":id, "unit_index":i, "target_indices":targets.duplicate(),
		"tag":tag, "title":"【%s】" % tag, "delta_level":delta, "temp":temp,
		"seat":state.get("seat", 0)}
	event.merge(extra, true)
	state.get_or_add("events", []).append(event)


static func _levels(state: Dictionary, targets: Array, amount: int, temp := false) -> void:
	for j in targets:
		var u: Dictionary = state.units[j]
		if temp:
			u.temp_level = int(u.get("temp_level", 0)) + amount
			# Contact repeats reconcile the live fleet in _harbinger.
			if not state.has("_live"): _mirror(state, j, amount)
		else: u.level = int(u.get("level", 1)) + amount


# AI temporarily replaces draw_ship_fn. The equipment callback stays bound
# to the owning MatchSystems even while the AI is playing its hand.
static func _systems(state: Dictionary) -> Object:
	for key in ["grant_equip_fn", "draw_ship_fn"]:
		var callback: Callable = state.get(key, Callable())
		if not callback.is_valid(): continue
		var owner := callback.get_object()
		if owner != null and owner.has_method("_support_event"): return owner
	return null


static func check_tech_upgrade(state: Dictionary, unit: Dictionary, _random: RandomNumberGenerator = null) -> bool:
	_ensure(state)
	return _promote(state, unit, false) != null


# A standalone merge, like merge_units, keeps the board slot until all
# listeners have seen the new rank. Return the owner of that staged move.
static func _promote(state: Dictionary, unit: Dictionary, defer_return: bool, inherited := false) -> Object:
	if unit.get("tech_upgraded", false) or unit.get("summon", false) or unit.get("nest", false):
		return null
	var copies := int(unit.get("copies", 1))
	var progress := int(unit.get("tech_progress", 0))
	# 科技升级进度按合流次数累计，满 3 次才完成（含支援/定时进度时也至少要有 3 艘同名），
	# 避免两艘同名或定时进度提前触发；继承升级除外。
	if (progress < 3 and not inherited) or (not inherited and copies < 3) \
			or not HULLS.has(_id(unit)): return null
	unit.id = _id(unit)
	var systems := _systems(state)
	if systems == null:
		# Standalone keyword simulations do not have a bound seat.
		var match_script := load("res://scripts/starchess/sc_match_systems.gd") as Script
		systems = match_script.new()
	unit.get_or_add("level", 1)
	unit.tech_progress = 3
	systems._progress(state, unit, 0, defer_return, inherited)
	return systems


static func grant_tactic(state: Dictionary, id: String, source := -1) -> bool:
	_ensure(state)
	var card := make_tactic(id)
	if card.is_empty(): return false
	var rd: int = maxi(1, int(state.get("round", state.get("started_round", 1))))
	if str(card.get("category", "")) == "strategy":
		card["expires"] = rd
	elif str(card.get("category", "")) == "core":
		card["expires"] = rd + int(state.get("combat_prepared", false))
	state.tactics.append(card)
	_event(state, "tactic_grant", source, card.name, [], 0, false, {"tactic_id":id})
	return true


static func _entry(card: Dictionary) -> bool:
	var id := _id(card)
	return id == "caracal" or (HULLS.has(id) and HULLS[id][4].has("入场"))


## Sample available prints only. A discover offer reserves nothing. MatchSystems
## consumes one print when use_tactic receives the selected offer index.
static func _draw(state: Dictionary, rng: RandomNumberGenerator, faction := "",
		entry := false, choices := 1, only := "") -> bool:
	var systems := _systems(state)
	if systems != null and choices > 1:
		# _reinforce filters the live pool via _candidates before sampling.
		# The entry filter calls _entry, including Caracal's resonance.
		var rule := {"faction":faction, "choices":choices}
		if entry: rule.keyword = "入场"
		return systems._reinforce(state, rule, rng)
	var stock: Dictionary = systems.pool if systems != null else state.get("pool", {})
	var limited := systems != null or state.has("pool")
	var pool := []
	for key in HULLS:
		if limited and int(stock.get(key, 0)) <= 0: continue
		if not only.is_empty() and only != key: continue
		if not faction.is_empty() and HULLS[key][1] != faction: continue
		if entry and not _entry({"id":key}): continue
		pool.append(key)
	if pool.is_empty(): return false
	var options := _sample(pool, choices, rng)
	if choices > 1:
		state.tactics.append({"id":"discover", "category":"support_token", "target_mode":"none",
			"cost":0, "name":"舰船遴选", "desc":"选择一艘舰船加入手牌。", "offers":options.map(make_ship)})
		return true
	var tier := int(state.get("shop_level", state.get("tier", state.get("level", 5))))
	var request := {"ids":options, "faction":faction, "keyword":"入场" if entry else "",
		"tier":tier, "choices":choices}
	var draw: Callable = state.get("draw_ship_fn", Callable())
	var card: Dictionary
	if draw.is_valid():
		var result: Variant = draw.callv([request, rng].slice(0, draw.get_argument_count()))
		if not result is Dictionary or _id(result) not in options: return false
		card = result
	else:
		var pick: String = options[0]
		card = make_ship(pick)
		if limited: stock[pick] -= 1
	state.hand.append(card)
	return true


# Only a cycle on the same tag is recursive. In particular, Augoror's
# 预备 -> 艾玛皇权 must reach Apocalypse, but its own bonus must stop there.
static func _resonate(state: Dictionary, tag: String, data: Dictionary) -> void:
	var active: Array = state.get_or_add("_resonance_stack", [])
	if tag in active: return
	active.append(tag)
	state._in_resonance = true
	for i in state.units.size():
		var u: Dictionary = state.units[i]
		var id := _id(u)
		var rank := _rank(u)
		match tag:
			"入场":
				if id == "cormorant":
					u.entry_count = int(u.get("entry_count", 0)) + 1
					if u.entry_count % 2 == 0:
						u.perm_cap_delta = int(u.get("perm_cap_delta", 0)) - 5
						_levels(state, [i], 1)
						_event(state, "resonance", i, tag, [i], 1, false, {"cap_delta":-5})
				elif id == "drake":
					var selected := _sample(_indices(state), 3, data.rng)
					_levels(state, selected, rank)
					_event(state, "resonance", i, tag, selected, rank)
			"预备":
				if id != "augoror": continue
				var allies := _indices(state)
				if rank == 1: allies = _sample(allies, 3, data.rng)
				_levels(state, allies, rank)
				_event(state, "resonance", i, tag, allies, rank)
				add_amarr_royalty(state, rank, i)
			"艾玛皇权":
				if id != "apocalypse": continue
				_event(state, "resonance", i, tag, [], rank)
				add_amarr_royalty(state, rank, i)
			"谐波":
				_on_effect(state, i, data)
			"释放技能", "殉爆", "装甲受损":
				_combat_listener(state, i, tag, data)
	active.pop_back()
	state._in_resonance = not active.is_empty()


static func add_amarr_royalty(state: Dictionary, delta: int, source := -1) -> void:
	_ensure(state)
	state.amarr_royalty += delta
	_event(state, "royalty", source, "艾玛皇权", [], delta, false, {"pool":state.amarr_royalty})
	if delta > 0: _resonate(state, "艾玛皇权", {})


# One publication per resolved keyword, including each T2 activation and
# retrigger. Support listeners must not infer these from deploy/round events.
static func _publish_keyword(state: Dictionary, i: int, tag: String, targets: Array,
		gain: int, temp: bool, rng: RandomNumberGenerator, bonus_prep := false) -> void:
	var u: Dictionary = state.units[i]
	_event(state, "keyword", i, tag, targets, gain, temp)
	_resonate(state, tag, {"rng":rng})
	var systems := _systems(state)
	if systems == null or state.get("supports", []).is_empty(): return
	var nested := bool(state.get("_publishing_prep", false))
	if tag == "预备": state._publishing_prep = true
	systems._support_event(state, "keyword", {"keyword":tag, "u":u, "unit_index":i,
		"bonus_prep":bonus_prep or nested}, rng)
	if tag == "预备" and not nested: state.erase("_publishing_prep")


## 谋断 and 神授皇权 replay an entry, never the surrounding faction play.
static func replay_entry(state: Dictionary, unit_idx: int, rng: RandomNumberGenerator = null,
		source: Dictionary = {}) -> void:
	_ensure(state)
	if not _valid(state, unit_idx): return
	var u: Dictionary = state.units[unit_idx]
	var face: Dictionary = source if not source.is_empty() else u
	if not _entry(face): return
	# Explicit replays also reach support listeners, without reopening faction play.
	var settled := bool(u.get("_entry_settled", false))
	if settled: u.erase("_entry_settled")
	rng = _rng(state, rng)
	var rank := _rank(face)
	var targets := []
	var gain := 0
	match _id(face):
		"kestrel":
			state.free_rerolls += rank
		"corax", "caracal":
			targets = [unit_idx] + _sample(_indices(state, "", unit_idx), 2, rng)
			gain = rank
		"moa":
			targets = _indices(state, "加达里")
			gain = rank
		"ferox":
			_draw(state, rng, "", true, 3 if rank == 2 else 1)
		"raven":
			targets = _indices(state)
			gain = rank
		"maelstrom":
			if rank == 1: grant_tactic(state, "core_adv", unit_idx)
		"executioner":
			targets = [unit_idx]
			gain = 3 * rank
			add_amarr_royalty(state, gain, unit_idx)
		"abaddon":
			add_amarr_royalty(state, 2 * rank, unit_idx)
			targets = _repeat_prep(state, unit_idx, 2 * rank, rng)
		"vexor":
			grant_tactic(state, "ship_upgrade_adv" if rank == 2 else "ship_upgrade", unit_idx)
		"myrmidon":
			targets = [unit_idx]
			gain = 2 * rank
			grant_tactic(state, "ship_select_adv" if rank == 2 else "ship_select", unit_idx)
	if gain: _levels(state, targets, gain)
	_publish_keyword(state, unit_idx, "入场", targets, gain, false, rng)
	if settled and _valid(state, unit_idx) and is_same(state.units[unit_idx], u):
		u["_entry_settled"] = true


static func on_deploy(state: Dictionary, unit_idx: int, rng: RandomNumberGenerator = null) -> void:
	_ensure(state)
	if not _valid(state, unit_idx): return
	rng = _rng(state, rng)
	var u: Dictionary = state.units[unit_idx]
	u.id = _id(u)
	u.copies = int(u.get("copies", 1))
	if check_tech_upgrade(state, u, rng): return
	if bool(u.get("_entry_settled", false)): return
	replay_entry(state, unit_idx, rng)
	if not _valid(state, unit_idx) or not is_same(state.units[unit_idx], u): return
	u["_entry_settled"] = true
	# Faction play applies even if the played hull didn't have an entry keyword.
	_faction_play(state, u, unit_idx)


## 当你打出一张【加达里】/【艾玛】舰船牌时，场上的矮脚鸡/启示级监听。
## skipped_idx: normal self-deploy skips the just-deployed hull; a merge
## target stays on board and must still listen to the incoming card.
static func _faction_play(state: Dictionary, played: Dictionary, skipped_idx: int = -1) -> void:
	for i in state.units.size():
		if i == skipped_idx: continue
		var listener: Dictionary = state.units[i]
		var n := _rank(listener)
		if _id(listener) == "bantam" and _faction(played) == "加达里":
			var low := _indices(state, "加达里", i)
			low.sort_custom(func(a, b):
				var diff := _level(state.units[a]) - _level(state.units[b])
				return a < b if diff == 0 else diff < 0)
			low.resize(mini(3, low.size()))
			_levels(state, low, n)
			_event(state, "keyword", i, "加达里", low, n)
		elif _id(listener) == "omen" and _faction(played) == "艾玛":
			_event(state, "keyword", i, "艾玛", [], 3 * n)
			add_amarr_royalty(state, 3 * n, i)


static func on_merge(state: Dictionary, merged_unit_idx: int, rng: RandomNumberGenerator = null,
		incoming: Dictionary = {}) -> void:
	_ensure(state)
	if not _valid(state, merged_unit_idx): return
	rng = _rng(state, rng)
	var merged: Dictionary = state.units[merged_unit_idx]
	var copies := int(merged.get("copies", 1))
	var added := int(incoming.get("copies", 1))
	var promotion: Object
	# A spent source (copies == 0) has already been processed by merge_units.
	if added > 0:
		merged.copies = copies + added
		merged.tech_progress = mini(3, int(merged.get("tech_progress", 0)) + added)
		var inherited := bool(incoming.get("tech_upgraded", false) or incoming.get("t2", false))
		promotion = _promote(state, merged, true, inherited)
	state.merges_this_round += 1
	state.merges_total += 1
	for i in state.units.size():
		var u: Dictionary = state.units[i]
		var suffix := "_adv" if _rank(u) == 2 else ""
		match _id(u):
			"incursus":
				_levels(state, [merged_unit_idx], 1)
				_event(state, "keyword", i, "合流", [merged_unit_idx], 1)
			"navitas":
				if state.merges_this_round == 1:
					_event(state, "resonance", i, "合流", [merged_unit_idx])
					grant_tactic(state, "ship_select" + suffix, i)
			"megathron":
				if state.merges_total % 3 == 0:
					_event(state, "resonance", i, "合流", [merged_unit_idx])
					grant_tactic(state, STRATEGIES[rng.randi_range(0, 3)] + suffix, i)
	# Finish indexed listeners before a standalone breakthrough moves the hull.
	# A card played into an existing same-name ship merges, but the played
	# card's own 【入场】 and faction listeners still have to fire
	# (e.g. Kestrel into a T2 Manticore, or any Caladari card into a Bantam).
	if not incoming.is_empty() and not bool(incoming.get("_entry_settled", false)):
		if _entry(incoming):
			replay_entry(state, merged_unit_idx, rng, incoming)
		_faction_play(state, incoming, -1)
		incoming["_entry_settled"] = true
	if promotion != null: promotion.finish_t2_return(state)


static func on_board_salvage(state: Dictionary, sold_unit: Dictionary, _random: RandomNumberGenerator = null) -> void:
	_ensure(state)
	state.board_sales_count += 1
	for i in state.units.size():
		var u: Dictionary = state.units[i]
		if is_same(u, sold_unit): continue
		var sales: int = state.board_sales_count * _rank(u)
		match _id(u):
			"dragoon":
				if sales % 4 == 0:
					state.free_rerolls += 1
					_event(state, "keyword", i, "撤退", [], 0, false, {"free_rerolls":1})
			"armageddon":
				if sales % 2 == 0:
					_event(state, "keyword", i, "撤退")
					add_amarr_royalty(state, 1, i)


## Clear last round before support replays. Standalone keyword callers also
## enter here, so keep the reset independent of the native prep trigger.
static func reset_prep_state(state: Dictionary, round_no: int) -> void:
	if round_no > 0:
		if int(state.get("_kw_reset_round", -1)) == round_no: return
		state._kw_reset_round = round_no
	for key in ["merges_this_round", "tactics_this_round", "cores_this_round", "cap_mgmt", "cap_mgmt_adv"]:
		state[key] = 0
	for group in [state.get("units", []), state.get("hand", [])]:
		for u in group:
			u.temp_level = 0
			u.temp_atk_speed = 0.0
			u.temp_cap_delta = 0
			u.temp_armor = 0
			u.erase("kw_mirrored")
			u.erase("kw_mirror_input")
			u.erase("scythe_mark")
			if _id(u) == "tempest": u.revives = 0


static func on_prep_start(state: Dictionary, rng: RandomNumberGenerator = null) -> void:
	_ensure(state)
	var round_no: int = int(state.get("round", 0))
	if round_no > 0:
		if int(state.get("_kw_prep_round", -1)) == round_no: return
		state._kw_prep_round = round_no
	reset_prep_state(state, round_no)
	rng = _rng(state, rng)
	for i in state.units.size():
		_prep(state, i, rng)


static func _has_prep(u: Dictionary) -> bool:
	var id := _id(u)
	return HULLS.has(id) and HULLS[id][4].has("预备")


static func _has_assault(u: Dictionary) -> bool:
	return _id(u) == "dominix" or "突击" in u.get("keywords", [])


# Both Abaddon and Harbinger select actual prep hulls only.
static func _repeat_prep(state: Dictionary, i: int, count: int, rng: RandomNumberGenerator,
		faction := "") -> Array:
	var pool := _indices(state, faction, i).filter(func(j): return _has_prep(state.units[j]))
	var selected := _sample(pool, count, rng)
	for j in selected: _prep(state, j, rng)
	return selected


static func _prep(state: Dictionary, i: int, rng: RandomNumberGenerator, bonus_prep := false) -> void:
	if not _valid(state, i): return
	var u: Dictionary = state.units[i]
	var id := _id(u)
	var rank := _rank(u)
	if not _has_prep(u): return
	# Extra equipment activations already originate from each native trigger.
	var twice := not bonus_prep and rank == 2 and id in ["punisher", "inquisitor", "maller", "coercer"]
	for n in (2 if twice else 1):
		var targets := []
		var gain := 0
		var royalty := 0
		match id:
			"burst":
				var pos := _cell(state, i)
				targets = _indices(state, "米玛塔尔", i)
				targets.sort_custom(func(a, b):
					var diff := pos.distance_squared_to(_cell(state, a)) - pos.distance_squared_to(_cell(state, b))
					return a < b if diff == 0 else diff < 0)
				targets.resize(mini(rank, targets.size()))
				for j in targets:
					_cast(state, make_tactic("core"), j, rng, i)
			"rupture":
				grant_tactic(state, "core", i)
				targets = [i]
				_cast(state, make_tactic("core"), i, rng, i)
			"scythe":
				for j in state.units.size():
					var diff := _cell(state, j) - _cell(state, i)
					if j == i or (diff.x == 0 and absi(diff.y) == 1):
						state.units[j].scythe_mark = maxf(float(state.units[j].get("scythe_mark", 0.0)), 0.1 * rank)
						targets.append(j)
			"punisher":
				royalty = 2
			"inquisitor":
				targets = [i]
				gain = 3
				royalty = 3
			"hurricane":
				targets = _sample(_indices(state, "米玛塔尔"), 3 * rank, rng)
				for j in targets: _cast(state, make_tactic("core"), j, rng, i)
			"maller":
				targets = [i]
				gain = 2
				royalty = 2
			"coercer":
				targets = _equipped(state)
				gain = 2
				royalty = 1
			"brutix":
				grant_tactic(state, "cap_mgmt_adv" if rank == 2 else "cap_mgmt", i)
		if gain: _levels(state, targets, gain, id == "inquisitor")
		if royalty: add_amarr_royalty(state, royalty, i)
		_publish_keyword(state, i, "预备", targets, gain, id == "inquisitor", rng, bonus_prep)


static func play_tactical_card(state: Dictionary, tactic_idx: int, target_unit_idx: int,
		rng: RandomNumberGenerator = null) -> bool:
	_ensure(state)
	if tactic_idx < 0 or tactic_idx >= state.tactics.size(): return false
	var supplied: Dictionary = state.tactics[tactic_idx]
	var card := make_tactic(str(supplied.get("id", "")))
	if card.is_empty(): return false
	card.params.merge(supplied.get("params", {}), true)
	if supplied.has("legacy_bonus"): card.legacy_bonus = supplied.legacy_bonus
	if card.target_mode == "ally_ship":
		if not _valid(state, target_unit_idx): return false
		var u: Dictionary = state.units[target_unit_idx]
		if card.params.has("faction") and _faction(u) != card.params.faction: return false
		if card.params.has("tiers") and u.get("tier", 1) not in card.params.tiers: return false
	else:
		target_unit_idx = -1
	var original: Dictionary = state.tactics.pop_at(tactic_idx)
	if not _cast(state, card, target_unit_idx, _rng(state, rng), -1):
		state.tactics.insert(tactic_idx, original)
		return false
	if original.get("uses", 1) > 1:
		original.uses -= 1
		state.tactics.insert(tactic_idx, original)
	return true


static func _cast(state: Dictionary, card: Dictionary, target: int, rng: RandomNumberGenerator,
		source: int) -> bool:
	var p: Dictionary = card.params
	var targets := [target] if target >= 0 else []
	var gain := 0
	var temp := false
	var u: Dictionary = state.units[target] if target >= 0 else {}
	var strategy: bool = card.category == "strategy"
	var core: bool = card.category == "core"
	# Use the same support resolver as MatchSystems.use_tactic, without
	# inserting an automatic cast into the hand. "use" owns gain, repeats,
	# counters and harmonics. "tactic" owns receipts for the consumed card.
	if core and not state.get("supports", []).is_empty():
		var systems := _systems(state)
		if systems != null:
			var before := int(u.level)
			var ctx := {"token":card, "u":u, "choice":0, "automatic":source >= 0}
			var result: Dictionary = systems._support_event(state, "use", ctx, rng)
			if result.has("ok"):
				if not result.ok: return false
				_event(state, "tactic_cast", source, card.name, targets, int(u.level) - before,
					false, {"tactic_id":card.id})
				systems._support_event(state, "tactic", ctx, rng)
				return true
	match card.id:
		"uprising":
			# The wrapper consumes a single slot. Each of its two casts is a
			# complete core (including thresholds, targeting and harmonics).
			_event(state, "tactic_cast", source, card.name, targets, 0, false, {"tactic_id":card.id})
			for n in p.count: _cast(state, make_tactic(p.card), target, rng, source)
			return true
		"core", "core_adv":
			state.cores_this_round += 1
			gain = p.level
			for j in state.units.size():
				var other: Dictionary = state.units[j]
				if _id(other) == "maelstrom":
					gain += _rank(other)
					_event(state, "resonance", j, "核心", targets, _rank(other))
			if _id(u) == "rupture" and _rank(u) == 2: gain *= 2
		"ship_upgrade", "ship_upgrade_adv", "accel_upgrade":
			gain = p.level
		"cap_mgmt", "cap_mgmt_adv":
			var uses: int = int(state.get(card.id, 0)) + 1
			state[card.id] = uses
			# Both routes share one target total. Mixing cards cannot exceed
			# -40 or undo an advanced reduction with a later basic card.
			var current := int(u.get("temp_cap_delta", 0))
			u.temp_cap_delta = mini(current, maxi(int(p.limit), current + int(p.step) * uses))
			temp = true
		"temp_armor_plate", "temp_armor_plate_adv":
			targets = _indices(state, p.faction)
			var armor: int = p.base + p.per_strategy * (state.strategies + 1)
			for j in targets:
				var ally: Dictionary = state.units[j]
				ally.temp_armor = int(ally.get("temp_armor", 0)) + armor
			gain = p.temp_level
			temp = true
		"ship_select", "ship_select_adv":
			if not _draw(state, rng, p.faction, false, p.get("choices", 1)): return false
		"clone_time":
			if not _draw(state, rng, "", false, 1, _id(u)): return false
		"five_ships":
			for n in p.ships:
				if not _draw(state, rng):
					if n == 0: return false
					break
		"equip_box":
			var grant: Callable = state.get("grant_equip_fn", Callable())
			if not grant.is_valid(): return false
			grant.callv([p.quality, rng].slice(0, grant.get_argument_count()))
		_:
			return false
	if gain: _levels(state, targets, gain, temp)
	state.tactics_this_round += 1
	if strategy: state.strategies += 1
	_event(state, "tactic_cast", source, card.name, targets, gain, temp, {"tactic_id":card.id})
	_resonate(state, "谐波", {"target":target, "strategy":strategy, "core":core})
	return true


static func _thorax(state: Dictionary, i: int, ship = null) -> void:
	var u: Dictionary = state.units[i]
	var amount := 7 * _rank(u)
	u.perm_armor_dmg = int(u.get("perm_armor_dmg", 0)) + amount
	if ship != null:
		var mods: Dictionary = ship.skill_memory.get_or_add("mods", {})
		ship.skill_memory.get_or_add("equipment", [])
		mods.armor_dmg_flat = float(mods.get("armor_dmg_flat", 0)) + amount
		ship.set_meta(&"sc_mods", mods)
	_event(state, "keyword" if ship != null else "resonance", i,
		"接敌" if ship != null else "谐波", [i], 0, false, {"armor_dmg":amount})


static func _on_effect(state: Dictionary, i: int, data: Dictionary) -> void:
	var u: Dictionary = state.units[i]
	var rank := _rank(u)
	match _id(u):
		"stabber":
			if data.core and data.target == i:
				u.perm_atk_speed = float(u.get("perm_atk_speed", 0.0)) + 0.05
				_event(state, "resonance", i, "核心", [i], 0, false, {"atk_speed":0.05})
		"tempest":
			if data.core and state.cores_this_round % 5 == 0:
				u.revives = int(u.get("revives", 0)) + 1
				_event(state, "resonance", i, "核心", [i], 0, true, {"revives":1})
		"algos":
			var targets := _equipped(state, "盖伦特")
			_levels(state, targets, rank)
			_event(state, "resonance", i, "谐波", targets, rank)
		"catalyst":
			if state.tactics_this_round == 1:
				_event(state, "resonance", i, "谐波")
				grant_tactic(state, "temp_armor_plate_adv" if rank == 2 else "temp_armor_plate", i)
		"thorax":
			if data.strategy: _thorax(state, i)


# Live combat. Only integer board indices cross the seat/event boundary. Prefer
# the adapter's card reference to id or array order (summons have no board slot).
static func _index(state: Dictionary, ship) -> int:
	if ship == null or ship.has_meta(&"sc_summon"): return -1
	var cards: Array = state.get("units", [])
	if ship.has_meta(&"sc_card_ref"):
		var ref = ship.get_meta(&"sc_card_ref")
		var index := cards.find_custom(func(u): return is_same(u, ref))
		if index >= 0: return index
	return cards.find_custom(func(u): return _id(u) == _key(str(ship.ship_key)))


static func _alive(ship) -> bool:
	return ship != null and ship.alive and ship.total_hp() > 0.0


static func _living(state: Dictionary, faction := "") -> Array:
	var alive := []
	for i in state.get("_live", {}):
		if _alive(state._live[i]) and (faction == "" or _faction(state.units[i]) == faction):
			alive.append(i)
	return alive


static func _combat_level(ship) -> int:
	return int(ship.get_meta(&"starchess_level", 1))


# Same +10% HP / +5% damage curves as sc_ship_adapter. Preserve damage ratios,
# including at lethal HP. A mark can temporarily push below permanent level.
static func _adjust_level(ship, delta: int) -> int:
	var before := _combat_level(ship)
	var after := maxi(1, before + delta)
	if before == after: return 0
	var hp_ratio := (after + 9.0) / (before + 9.0)
	for layer in ship.max_hp:
		ship.max_hp[layer] *= hp_ratio
		ship.hp[layer] *= hp_ratio
	ship.armor_struct = ship.max_hp.armor
	var damage_ratio := (after + 19.0) / (before + 19.0)
	ship.warhead_scale(damage_ratio)
	ship.repair_scale(damage_ratio, 1.0)
	ship.set_meta(&"starchess_level", after)
	ship.set_meta(&"sc_temp_level", after - int(ship.get_meta(&"sc_perm_level", before)))
	# A mirror or permanent adjustment must leave unrelated gains pending.
	var pending := maxi(0, before - int(ship.skill_memory.get("kw_seen_level", before)))
	ship.skill_memory.kw_seen_level = after - pending
	return after - before


# Track total original gains, so odd halves carry and the opening snapshot
# can reconcile already-paid prep levels without counting them twice.
static func _mirror(state: Dictionary, recipient: int, gain: int) -> void:
	if gain <= 0: return
	var live := state.has("_live")
	for i in (_living(state) if live else _indices(state)):
		var u: Dictionary = state.units[i]
		if i == recipient or _id(u) != "typhoon": continue
		var m: Dictionary = state._live[i].skill_memory if live else u
		var total := int(m.get("kw_mirror_input", 0)) + gain
		m.kw_mirror_input = total
		var earned := total if _rank(u) == 2 else mini(int(u.level), total >> 1)
		var amount := earned - int(m.get("kw_mirrored", 0))
		if amount <= 0: continue
		m.kw_mirrored = earned
		if live: _adjust_level(state._live[i], amount)
		else: u.temp_level = int(u.get("temp_level", 0)) + amount
		_event(state, "keyword", i, "临时等级", [i], amount, true, {"from_index":recipient})


static func _reconcile_temp_level(state: Dictionary, i: int) -> void:
	var ship: EveShip = state._live[i]
	var level := _combat_level(ship)
	var gain := level - int(ship.skill_memory.get("kw_seen_level", level))
	ship.skill_memory.kw_seen_level = level
	if gain > 0: _mirror(state, i, gain)


static func add_combat_temp_level(state: Dictionary, i: int, amount: int) -> void:
	if not state.get("_live", {}).has(i): return
	# Motherhive can grant levels before a lethal Tempest hit in the same tick.
	_reconcile_temp_level(state, i)
	var delta := _adjust_level(state._live[i], amount)
	_mirror(state, i, delta)


static func _barrier(ship, layer: StringName, amount: float) -> void:
	if amount > 0.0:
		ship.skill_barriers.append({"layer":layer, "left":amount, "until":INF, "serial":-1})


static func _attack(sim, ship, armor: bool) -> float:
	if sim.skills != null: return sim.skills._power(ship, armor)
	return ship.attack


static func _royalty_start(state: Dictionary) -> void:
	var allies := _living(state, "艾玛").filter(func(i):
		return not state._live[i].skill_memory.get("equipment", []).any(func(p): return bool(p.get("no_royalty_share", false))))
	var pool := int(state.amarr_royalty)
	if pool <= 0 or allies.is_empty(): return
	# data.js / 阿科米亚核心: split evenly, capped at half per ship. Allocate
	# indivisible levels in board order without creating extra levels.
	var share := floori(float(pool) / allies.size())
	for n in allies.size():
		var amount := mini(pool >> 1, share + int(n < pool % allies.size()))
		if amount == 0: continue
		add_combat_temp_level(state, allies[n], amount)
		_event(state, "royalty", -1, "艾玛皇权", [allies[n]], amount, true)


static func _rokh(sim, state: Dictionary, i: int) -> void:
	var source = state._live[i]
	var targets := _living(state, "加达里")
	targets.sort_custom(func(a, b):
		var diff := _combat_level(state._live[b]) - _combat_level(state._live[a])
		return a < b if diff == 0 else diff < 0)
	targets.resize(mini(3 * _rank(state.units[i]), targets.size()))
	var factor := 0.4 if i in targets else 0.2
	var shield := _attack(sim, source, false) * factor
	var armor := _attack(sim, source, true) * factor
	for j in targets:
		_barrier(state._live[j], &"shield", shield)
		_barrier(state._live[j], &"armor", armor)
	_event(state, "keyword", i, "接敌", targets, 0, true, {"shield":shield, "armor":armor})


# Contact runs after the adapter built the fleet. Apply only the deltas
# produced by these retriggers, preserving opening buffs and HP ratios.
static func _harbinger(state: Dictionary, i: int, rng: RandomNumberGenerator) -> void:
	var before := {}
	for j in _living(state):
		var u: Dictionary = state.units[j]
		before[j] = {"level":u.level, "temp":u.get("temp_level", 0), "speed":u.get("perm_atk_speed", 0.0)}
	var targets := _repeat_prep(state, i, 2 * _rank(state.units[i]), rng, "艾玛")
	for j in before:
		var u: Dictionary = state.units[j]
		var ship: EveShip = state._live[j]
		var permanent := int(u.level) - int(before[j].level)
		if permanent != 0:
			ship.set_meta(&"sc_perm_level", int(ship.get_meta(&"sc_perm_level", before[j].level)) + permanent)
			_adjust_level(ship, permanent)
		var temporary := int(u.get("temp_level", 0)) - int(before[j].temp)
		if temporary != 0: add_combat_temp_level(state, j, temporary)
		# 惩罚者级·强化 can add permanent speed after the adapter ran.
		var speed := float(u.get("perm_atk_speed", 0.0))
		var mods: Dictionary = ship.get_meta(&"sc_mods", {})
		if speed != before[j].speed and not mods.has("fixed_speed"):
			var base := 1.0 + float(mods.get("atk_speed", 0.0))
			ship.cycle_scale(maxf(0.1, base + float(before[j].speed)) / maxf(0.1, base + speed))
	_event(state, "keyword", i, "接敌", targets)


static func apply_combat_start(sim, team: int, state: Dictionary) -> void:
	_ensure(state)
	if state.get("_kw_battle", -1) == sim.get_instance_id() and state.get("_live", {}).values().all(
			func(s): return s in sim.ships and s.skill_memory.has("kw_seen_level")):
		return
	state._kw_battle = sim.get_instance_id()
	state._kw_team = team
	state._live = {}
	state._kw_time = 0.0
	state._next_immunity = 10.0
	for ship in sim.ships:
		if ship.team != team: continue
		var i := _index(state, ship)
		if i >= 0: state._live[i] = ship
	state._live.sort()
	# MatchSystems.prepare_combat can already have distributed the pool and
	# folded the plate into support_mods. Never grant either reward twice.
	var prepared: bool = not state.get("combat_cards", []).is_empty() \
		and state.combat_cards[0].has("support_mods")
	var initial_temp := {}
	for i in _living(state):
		var s = state._live[i]
		var u: Dictionary = state.units[i]
		s.set_meta(&"sc_t2", _rank(u) == 2)
		if not s.has_meta(&"starchess_level"):
			s.set_meta(&"starchess_level", _level(u))
			s.set_meta(&"sc_perm_level", u.get("level", 1))
			s.set_meta(&"sc_temp_level", u.get("temp_level", 0))
		s.skill_memory.kw_seen_level = _combat_level(s)
		var opening := int(s.get_meta(&"sc_temp_level", u.get("temp_level", 0)))
		var paid := mini(opening, int(u.get("kw_mirrored", 0)))
		if paid > 0: s.skill_memory.kw_mirrored = paid
		initial_temp[i] = opening - paid
		if not prepared: _barrier(s, &"armor", u.get("temp_armor", 0))
	# Snapshot all recipients first so even two Typhoons cannot echo a mirror.
	for i in initial_temp: _mirror(state, i, initial_temp[i])
	if not prepared: _royalty_start(state)
	for i in _living(state):
		if _id(state.units[i]) == "harbinger": _harbinger(state, i, _rng(state, sim.rng))
	for i in _living(state):
		var ship = state._live[i]
		var u: Dictionary = state.units[i]
		var rank := _rank(u)
		var speed := float(u.get("temp_atk_speed", 0.0))
		match _id(u):
			"rokh":
				_rokh(sim, state, i)
			"thorax":
				_thorax(state, i, ship)
			"dominix":
				if not ship.skill_memory.get("assault_disabled", false):
					add_combat_temp_level(state, i, 10 * rank)
					_event(state, "keyword", i, "突击", [i], 10 * rank, true)
			"prophecy":
				speed += _combat_level(ship) * 0.01 * rank
				if rank == 2: ship.skill_memory.stacks = 30
				_event(state, "keyword", i, "接敌", [i], 0, true, {"atk_speed":speed})
			"apocalypse":
				ship.skill_memory.basic_cap_mult = rank
		if speed: ship.cycle_scale(1.0 / maxf(0.1, 1.0 + speed))


static func on_basic_attack(_sim, attacker, team_state: Dictionary, base_gain := 5.0) -> void:
	var i := _index(team_state, attacker)
	if i < 0 or not _alive(attacker) or attacker.skill_effects.has("cap_lock"): return
	if _id(team_state.units[i]) != "apocalypse": return
	# Bound StarChess attacks delegate the entire payment here.
	var gain := base_gain * _rank(team_state.units[i])
	attacker.skill_cap = minf(attacker.skill_cap_max, attacker.skill_cap + gain)
	_event(team_state, "keyword", i, "普攻", [i], 0, true, {"cap":gain})


static func on_skill_cast(_sim, caster, team_state: Dictionary) -> void:
	var i := _index(team_state, caster)
	if i < 0 or not _alive(caster): return
	var u: Dictionary = team_state.units[i]
	if _rank(u) == 2 and _id(u) == "stabber":
		caster.range_cells += 1
		caster.optimal_range += CELL_METERS
		_event(team_state, "keyword", i, "释放技能", [i], 0, true, {"range":1})
	_resonate(team_state, "释放技能", {"caster":i})


static func _combat_listener(state: Dictionary, i: int, tag: String, data: Dictionary) -> void:
	var ship = state.get("_live", {}).get(i)
	if not _alive(ship): return
	var id := _id(state.units[i])
	var rank := _rank(state.units[i])
	match tag:
		"释放技能":
			if id == "osprey":
				add_combat_temp_level(state, data.caster, 2 * rank)
				_event(state, "resonance", i, tag, [data.caster], 2 * rank, true)
			elif id == "scorpion":
				var cap := 40 if rank == 2 else 15
				if ship.skill_effects.has("cap_lock"): cap = 0
				ship.skill_cap = minf(ship.skill_cap_max, ship.skill_cap + cap)
				add_combat_temp_level(state, i, 4 * rank)
				_event(state, "resonance", i, tag, [i], 4 * rank, true, {"cap":cap})
		"殉爆":
			if i == data.victim: return
			match id:
				"cyclone":
					add_combat_temp_level(state, i, 10 * rank)
					_event(state, "resonance", i, tag, [i], 10 * rank, true)
				"thrasher":
					ship.skill_cap_max = maxf(10.0, ship.skill_cap_max - 10.0)
					ship.skill_cap = minf(ship.skill_cap_max, ship.skill_cap)
					_event(state, "resonance", i, tag, [i], 0, true, {"cap_delta":-10})
				"rifter":
					var prior := float(ship.skill_memory.get("kw_speed", 0.0))
					ship.cycle_scale((1.0 + prior) / (1.2 + prior))
					ship.skill_memory.kw_speed = prior + 0.2
					_event(state, "resonance", i, tag, [i], 0, true, {"atk_speed":0.2})
		"装甲受损":
			if id == "exequror": _retaliate(data.sim, state, i)


static func _enemies(sim, source, radius := INF) -> Array:
	var result := []
	for other in sim.ships:
		if source.team == other.team or not _alive(other): continue
		if source.body.position.distance_to(other.body.position) <= radius: result.append(other)
	result.sort_custom(func(a, b):
		var da: float = source.body.position.distance_squared_to(a.body.position)
		var db: float = source.body.position.distance_squared_to(b.body.position)
		return a.id < b.id if da == db else da < db)
	return result


# Keyword damage uses the simulator's barriers, resists and lethal path. Serial
# -1 distinguishes secondary damage from paid casts (positive) and basics (0).
static func _strike(sim, source, enemy, damage: float, armor: bool) -> float:
	damage *= enemy.incoming_mult
	return sim._resolve_hit(source, enemy, 3, damage if source.has_meta(&"sc_v21") else damage / sim.DAMAGE_SCALE, source.weapon_profile,
		source.armor_pierce, 1.0 if armor else 0.0, 0, -1)


static func _retaliate(sim, state: Dictionary, i: int) -> void:
	var ship = state._live[i]
	var now := maxf(sim.elapsed, state.get("_kw_time", 0.0))
	if now < ship.skill_memory.get("kw_retaliate", 0.0): return
	var enemies := _enemies(sim, ship, CELL_METERS)
	if enemies.is_empty(): return
	ship.skill_memory.kw_retaliate = now + 0.5
	var hit_ids := []
	for enemy in enemies:
		if not _alive(ship): break
		hit_ids.append(enemy.id)
		var damage := _strike(sim, ship, enemy, ship.max_hp.armor * 0.1, true)
		if damage > 0.0 and _rank(state.units[i]) == 2 and _alive(ship):
			_repair_exequror(sim, ship, state, i)
	_event(state, "resonance", i, "装甲受损", [], 0, false, {"enemy_ids":hit_ids})


static func _repair_exequror(sim, ship, state: Dictionary, i: int) -> void:
	var heal: float = sim.skills._heal(sim.skills._proc(ship), ship, &"armor", 50.0 + _attack(sim, ship, true))
	if heal > 0.0:
		_event(state, "keyword", i, "装甲维修", [i], 0, true, {"armor":heal})


static func on_damage_resolved(sim, attacker, victim, armor_dmg_taken: float, is_skill: bool,
		attacker_state: Dictionary, victim_state: Dictionary, total_damage := -1.0,
		skill_key: StringName = &"") -> void:
	if attacker == null or victim == null or attacker.team == victim.team: return
	var damage := armor_dmg_taken if total_damage < 0.0 else total_damage
	var i := _index(attacker_state, attacker)
	var upgraded: bool = i >= 0 and _rank(attacker_state.units[i]) == 2 and _alive(attacker)
	if upgraded and damage > 0.0 and _id(attacker_state.units[i]) == "exequror":
		_repair_exequror(sim, attacker, attacker_state, i)
	if is_skill and upgraded and skill_key == StringName(_id(attacker_state.units[i])):
		match skill_key:
			&"rifter":
				var healed: float = sim.skills._heal(sim.skills._proc(attacker), attacker, &"shield", 0.3 * damage)
				_event(attacker_state, "keyword", i, "技能吸盾", [i], 0, true, {"shield":healed})
			&"thrasher":
				if _alive(victim):
					sim.skills._effect(sim.skills._proc(attacker), victim, "stun", 1.0)
					_event(attacker_state, "keyword", i, "瘫痪", [], 0, true, {"enemy_ids":[victim.id]})
	if armor_dmg_taken > 0.0 and victim_state.has("_live"):
		_resonate(victim_state, "装甲受损", {"sim":sim})


static func _launch_drones(sim, ship, state: Dictionary, i: int) -> void:
	var level := _combat_level(ship)
	var ids := []
	for side in [-1, 1]:
		var at: Vector3 = ship.body.position + Vector3.RIGHT * (float(side) * CELL_METERS * 0.5)
		# Gear.summon builds a level-one hull and adds its level argument.
		var drone: EveShip = sim.skills.Gear.summon(sim.skills, ship, level - 1, at)
		drone.ship_name = "无人机"
		drone.skill_memory.summoner_id = ship.id
		on_unit_summoned(drone, state)
		ids.append(drone.id)
	sim.skills._emit(sim.skills._proc(ship), "drone", ship, {"level":level, "count":ids.size()})
	_event(state, "keyword", i, "殉爆", [], 0, false, {"summon_ids":ids, "drone_level":level})


## Call while resolving a lethal hit. True means a revive consumed the lethal.
static func on_unit_killed(sim, killer, victim, victim_state: Dictionary, killer_state: Dictionary) -> bool:
	var i := _index(victim_state, victim)
	if i < 0 or victim.skill_memory.get("kw_dead", false): return false
	var u: Dictionary = victim_state.units[i]
	var rank := _rank(u)
	var marked: bool = bool(u.get("scythe_mark", false)) and not victim.skill_memory.has("kw_mark_used")
	var id := _id(u)
	var detonate: bool = id in ["slasher", "talwar", "tempest", "tristan"] or marked
	var revived := false
	victim.skill_memory.kw_dead = true
	match id:
		"slasher":
			_levels(victim_state, [i], rank * 2)
			_event(victim_state, "keyword", i, "殉爆", [i], rank * 2)
		"talwar":
			for n in rank: grant_tactic(victim_state, "core", i)
			_event(victim_state, "keyword", i, "殉爆")
		"tempest":
			add_combat_temp_level(victim_state, i, 10 * rank)
			if int(u.get("revives", 0)) > 0:
				u.revives -= 1
				for layer in victim.max_hp: victim.hp[layer] = victim.max_hp[layer] * 0.5
				victim.alive = true
				victim.skill_memory.erase("kw_dead")
				revived = true
				# MatchSkills.on_damage invokes on_revive itself when it consumes
				# the lethal before attack_resolved. Older hooks need the event here.
				if sim.skills != null and not sim.skills.has_method("on_revive") and sim.skills.has_method("_notify"):
					sim.skills._notify(victim.team, "revive", {"ship":victim})
			_event(victim_state, "keyword", i, "殉爆", [i], rank * 10, true, {"revived":revived})
		"tristan":
			_launch_drones(sim, victim, victim_state, i)
	if marked and _alive(killer):
		victim.skill_memory.kw_mark_used = true
		var rate := 0.1 if u.scythe_mark is bool else float(u.scythe_mark)
		var loss := _adjust_level(killer, -ceili(_combat_level(killer) * rate))
		_event(victim_state, "keyword", i, "殉爆", [], loss, true,
			{"enemy_ids":[killer.id], "enemy_index":_index(killer_state, killer)})
	if detonate:
		_resonate(victim_state, "殉爆", {"victim":i})
	# Only a consumed charge skips the normal death notification to supports.
	if revived and sim.skills != null and sim.skills.has_method("_notify"):
		sim.skills._notify(victim.team, "keyword", {"keyword":"殉爆", "u":u, "unit_index":i, "revived":true})
	return revived


## Existing combat equipment and skills add summoned bodies to sim.ships.
## Summons have no permanent board slot and cannot inherit a hull's listeners.
static func on_unit_summoned(ship, state: Dictionary) -> void:
	if not ship.has_meta(&"sc_summon") or ship.skill_memory.has("kw_summon"): return
	ship.skill_memory.kw_summon = true
	for i in _living(state):
		if _id(state.units[i]) != "inquisitor": continue
		var gain := 3 * _rank(state.units[i])
		_adjust_level(ship, gain)
		_event(state, "resonance", i, "召唤", [], gain, true, {"target_id":ship.id})
		_mirror(state, -1, gain)


static func on_combat_tick(sim, dt: float, team_state: Dictionary) -> void:
	if not team_state.has("_live") or dt <= 0.0: return
	team_state._kw_time += dt
	var now := float(team_state._kw_time)
	for ship in sim.ships:
		if ship.team == team_state._kw_team and ship.has_meta(&"sc_summon") and _alive(ship):
			on_unit_summoned(ship, team_state)
	# Pick up temporary levels applied by other systems (e.g. equipment).
	for i in _living(team_state):
		_reconcile_temp_level(team_state, i)
	while now + 0.000001 >= team_state._next_immunity:
		var at := float(team_state._next_immunity)
		team_state._next_immunity += 10.0
		var allies := _living(team_state)
		for i in allies:
			if _id(team_state.units[i]) != "hyperion": continue
			var duration := 3.0 if _rank(team_state.units[i]) == 2 else 1.0
			var until := at + duration
			if until > now:
				for target in sim.ships:
					if target.team != team_state._kw_team or not _alive(target): continue
					target.jam_disabled = 0.0
					target.skill_effects.erase("stun")
					for effect in ["ew_immune", "stun_immune"]:
						var prior := float(target.skill_effects.get(effect, {}).get("until", 0.0))
						target.skill_effects[effect] = {"until":maxf(prior, until), "value":1.0, "serial":-1}
			_event(team_state, "resonance", i, "电子战免疫", allies, 0, true, {"duration":duration})


static func on_combat_end(_sim, team_state: Dictionary) -> void:
	for key in ["_live", "_kw_battle", "_kw_team", "_kw_time", "_next_immunity"]:
		team_state.erase(key)


# Bind by combat team (0/1), independent of seat number. Weak references allow
# an abandoned simulator to be freed even without battle_finished.
static func bind_combat_hooks(sim, teams: Dictionary) -> void:
	if sim.has_meta(&"sc_keyword_hooks"):
		var previous: Dictionary = sim.get_meta(&"sc_keyword_hooks").teams
		if teams.size() == previous.size() and teams.keys().all(
				func(team): return is_same(teams[team], previous.get(team))):
			return
		unbind_combat_hooks(sim)
	for team in teams: apply_combat_start(sim, team, teams[team])
	var weak: WeakRef = weakref(sim)
	var hooks := {
		"skill_event":func(event):
			if event.kind != "start": return
			var battle = weak.get_ref()
			var caster = battle._ship_by_id.get(event.source_id)
			if caster != null and teams.has(caster.team): on_skill_cast(battle, caster, teams[caster.team]),
		"attack_resolved":func(event):
			_bound_hit(weak.get_ref(), teams, event),
		"battle_finished":func(_winner): unbind_combat_hooks(weak.get_ref()),
		"battle_reset":func(): unbind_combat_hooks(weak.get_ref()),
	}
	sim.set_meta(&"sc_keyword_hooks", {"connections":hooks, "teams":teams})
	for key in hooks: sim.connect(key, hooks[key])


static func _bound_hit(sim, teams: Dictionary, event: Dictionary) -> void:
	var source = sim._ship_by_id.get(event.source_id)
	var victim = sim._ship_by_id.get(event.target_id)
	if source == null or victim == null: return
	var own: Dictionary = teams.get(source.team, {})
	var other: Dictionary = teams.get(victim.team, {})
	if event.skill_serial == 0: on_basic_attack(sim, source, own, own.get("basic_cap_gain", 5.0))
	if not event.hit: return
	if event.skill_serial >= 0:
		var cast_hit: bool = event.skill_serial > 0 and event.get("damage_origin", &"") == &"skill"
		on_damage_resolved(sim, source, victim, event.layers.get("armor", 0.0),
			cast_hit, own, other, event.damage, event.get("skill_key", &""))
	if event.lethal: on_unit_killed(sim, source, victim, other, own)


static func unbind_combat_hooks(sim) -> void:
	if sim == null or not sim.has_meta(&"sc_keyword_hooks"): return
	var bound: Dictionary = sim.get_meta(&"sc_keyword_hooks")
	for key in bound.connections:
		sim.disconnect(key, bound.connections[key])
	for state in bound.teams.values(): on_combat_end(sim, state)
	sim.remove_meta(&"sc_keyword_hooks")
