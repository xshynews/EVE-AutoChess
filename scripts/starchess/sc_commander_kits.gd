extends RefCounted

## NAMED defines the playable roster. Keep one state per seat, passing
## deployed cards by reference. Call begin_round after deployment, sync_fleet
## after merges/level-ups, and attach_combat after setup + match hooks, before
## tick 1. Use these rules in place of legacy commander actions for that seat.
## hive references the one card dealt by MatchSystems, in hand or deployed.
const ADAPTER := preload("res://scripts/starchess/sc_ship_adapter.gd")
const SYSTEMS := preload("res://scripts/starchess/sc_match_systems.gd")
const TACTICS := preload("res://scripts/data/sc_tactical_cards.gd")
const MOTHERHIVE := SYSTEMS.HIVE_COMMANDER
const MERCHANT := "cm_my4gd5tms55r"
const MIMIC := "cm_my4m99mtb0oh"
const EMPRESS := "cm_my17pywdf9cv"
const WARP := "caldari_warp"
const TENDER := "gallente_tender"
const GATE := "amarr_stargate"
const COMMAND := "minmatar_command"
const HONOURS := [50, 150, 375]
const BRANCHES := [
	{"id":"intercept", "name":"拦截协议", "desc":"母巢 +8 级，穿行敌阵。\n每 3 秒嘲讽 1 格内敌舰。"},
	{"id":"explode", "name":"殉爆协议", "desc":"母巢被击毁时，存活友舰\n均分母巢等级，本场有效。"},
	{"id":"overclock", "name":"超频协议", "desc":"立即将母巢当前等级翻倍。"},
	{"id":"mirror", "name":"镜像协议", "desc":"开战时生成母巢复制体。\n累计 5 胜，母巢 +12 级。"},
	{"id":"armor", "name":"装甲协议", "desc":"母巢 +10 级，解锁装备。\n立即装配停滞缠绕光束。"},
]
const LINK := SYSTEMS.DAMAGE_LINK
const WEB := SYSTEMS.HIVE_WEB
const NAMED := [
	{"id":MOTHERHIVE, "name":"巴瑟普", "empire":"gallente", "empire_cn":"盖伦特",
		"flow":"hive", "bias":"无人机 / 承伤", "desc":"培养不攻击的无人机母巢，以协议改变战场。"},
	{"id":EMPRESS, "name":"卡特兹", "empire":"amarr", "empire_cn":"艾玛",
		"flow":"queen", "bias":"晋升 / 永久成长", "desc":"反复封爵，逐步提高舰队的永久等级。"},
	{"id":MERCHANT, "name":"梅京", "empire":"caldari", "empire_cn":"加达里",
		"flow":"merchant", "bias":"合流 / 投资复制", "desc":"合流积累投资，复制在场舰船。"},
	{"id":MIMIC, "name":"威洛普", "empire":"minmatar", "empire_cn":"混编",
		"flow":"mimic", "bias":"复制 / 机动编成", "desc":"复制上一张舰船牌，快速调整编成。"},
]
const KITS := {
	MERCHANT:{
		"skill":{"name":"小额回报", "card_id":"small_return", "desc":"每次合流或主动使用计数加一，满 4 次获得【小额投资】。"},
		"secret":{"name":"回报丰厚", "card_id":"big_invest", "card_name":"大额投资", "desc":"每使用 6 张小额投资，获得一张大额投资。"},
		"exclusive":{"name":"富甲天下", "desc":"科技升级时获得【投资天才】，指定一艘在场友舰，获得 4 张同名牌。"}},
	MIMIC:{
		"skill":{"name":"复制手操", "card_id":"manual_copy", "desc":"消耗 1 星币起（每施放 4 次消耗 +1），获得 1 张【复制】。之后手动打出一张舰船牌时，所有未复制的【复制】变为该舰船的【瞬消】复制形态；复制牌可在手牌直接打出，打出一张后所有复制牌回到未复制形态。"},
		"secret":{"name":"复制专家", "card_id":"batch_copy", "card_name":"批量复制", "desc":"每使用 4 张复制，获得一张批量复制。"},
		"exclusive":{"name":"远程复制", "desc":"每回合首次购买加速轨道舰船时额外获得一张同名牌。"}},
	MOTHERHIVE:{
		"skill":{"name":"无人机母巢", "card_id":"hive_cover", "card_name":"母巢掩护", "desc":"开局获得母巢手牌，每回合 +2 级，上轮获胜额外 +4 级。主动使已上阵的母巢前置掩护友舰。"},
		"secret":{"name":"自动升级设施", "card_id":"protocol", "card_name":"协议升级",
			"desc":"每 3 回合获得一张协议升级。", "branches":BRANCHES},
		"exclusive":{"name":"次级分裂", "desc":"母巢等级 +30，获得唯一装备【伤害分流链路】。", "branches":[LINK]}},
	EMPRESS:{
		"skill":{"name":"王之财富", "card_id":"royal_wealth", "desc":"消耗 1 能量，随机友舰永久 +2 级。本局每次封爵使下次提升多 1 级。"},
		"secret":{"name":"功勋晋升", "card_id":"edict", "card_name":"颁诏封爵",
			"desc":"舰队总等级达到 50 / 150 / 375 时各获得一张诏书。"},
		"exclusive":{"name":"皇室恩赐", "desc":"每舰受封每 5 级随机获得 15% 攻速、2% 伤害汲取或双防 +2。王之财富每提升 65 级获得一张诏书。"}},
	# The prototype export uses repeated actions (21), threshold rewards
	# (51), delayed transformations (34) and combat milestones (50).
	WARP:{
		"skill":{"name":"锁定信标", "desc":"最靠前的友舰本场临时 +5 级。"},
		"secret":{"name":"跃迁航标", "card_id":"warp_echo", "card_name":"跃迁回声",
			"desc":"累计启动 2 / 5 / 8 次信标时各获得一张。"},
		"exclusive":{"name":"双重信标", "desc":"信标同时强化第二艘先锋舰。"}},
	TENDER:{
		"skill":{"name":"轮换检修", "desc":"等级最低的友舰永久 +2 级。"},
		"secret":{"name":"星港扩容", "card_id":"dock", "card_name":"船坞扩建",
			"desc":"舰队总等级达到 30 / 90 / 180 时各获得一张。"},
		"exclusive":{"name":"双重检修", "desc":"轮换检修额外作用1艘低等级舰，全队战斗回复提高 25%。"}},
	GATE:{
		"skill":{"name":"门盾充能", "desc":"最前一排友舰各获得 60 点临时装甲。"},
		"secret":{"name":"阵地轮值", "card_id":"guard", "card_name":"帝国卫队",
			"desc":"门盾累计覆盖 3 / 7 / 12 艘次友舰时各获得一张。"},
		"exclusive":{"name":"双环要塞", "desc":"门盾延伸至第二排，每艘额外获得 60 点临时护盾。"}},
	COMMAND:{
		"skill":{"name":"火力校准", "desc":"等级最高的友舰本场临时 +6 级。"},
		"secret":{"name":"战功授勋", "card_id":"salvage", "card_name":"战利回收",
			"desc":"累计胜利 2 / 4 / 7 场时各获得一张。"},
		"exclusive":{"name":"交叉火网", "desc":"校准时全舰队本场攻击速度额外提高 15%。"}},
}

const TRACKS := {
	MERCHANT:["投资", [6], "随机复制至多 3 种在场舰船，仅限未科技升级的舰船。"],
	MIMIC:["复制", [4], "随机选择至多 4 种在场舰船，各复制一张到手牌。"],
	WARP:["信标", [2, 5, 8], "开战时复制最前方友舰，复制体拥有相同等级，不携带装备或主动技能。"],
	TENDER:["总等级", [30, 90, 180], "等级最低的友舰永久 +4 级，两个回合后再永久 +6 级。"],
	GATE:["门盾", [3, 7, 12], "最前方友舰永久 +6 级，所受伤害永久降低 4%。"],
	COMMAND:["胜场", [2, 4, 7], "为最多三艘等级最低的友舰各增加 3 级，并永久提升 10% 攻速。"],
	MOTHERHIVE:["回合", [], "选择一项新协议。全部装载后可再次超频。"],
	EMPRESS:["总等级", HONOURS, "随机封爵 4 次，优先不同友舰，每次多升 1 级。"],
}


static func _progress(s: Dictionary, units: Array) -> int:
	match s.id:
		MERCHANT, MIMIC: return int(s.uses) % int(TRACKS[s.id][1][0])
		WARP: return s.casts
		GATE: return s.covered
		COMMAND: return s.wins
		MOTHERHIVE: return 1 + (int(s.round) - 1) % 3
		_: return _levels(units)


static func pick_index(value: Variant, fallback := 0) -> int:
	if value is int and value >= 0:
		return posmod(value, NAMED.size())
	if value is String or value is StringName:
		for i in NAMED.size():
			if NAMED[i].id == value or NAMED[i].name == value:
				return i
	return posmod(fallback, NAMED.size())


static func all_extended_commanders() -> Array[Dictionary]:
	return playable_commanders()


static func playable_commanders() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for row: Dictionary in NAMED:
		var copy: Dictionary = row.duplicate(true)
		copy.merge(KITS[copy.id].duplicate(true))
		copy.skill.level = 1
		copy.secret.level = 1
		copy.secret.card_desc = TRACKS[copy.id][2]
		copy.secret.thresholds = TRACKS[copy.id][1].duplicate()
		copy.exclusive.level = 6
		rows.append(copy)
	return rows


static func find(id: String) -> Dictionary:
	for row: Dictionary in all_extended_commanders():
		if row.id == id:
			return row
	return {}


static func new_state(id: String, seat: int = 0, match_seed: int = 1) -> Dictionary:
	for row: Dictionary in NAMED:
		if row.id == id:
			return _make_state(id, row.name, seat, match_seed)
	return {}


## Legacy mechanics fixtures only. Public picks always use the NAMED roster.
static func new_prototype_state(id: String, seat: int = 0, match_seed: int = 1) -> Dictionary:
	if id not in [WARP, TENDER, GATE, COMMAND]:
		return {}
	return _make_state(id, id, seat, match_seed)


static func _make_state(id: String, commander_name: String, seat: int, match_seed: int) -> Dictionary:
	if seat < 0 or seat > 5:
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([match_seed, seat, id])
	var s := {"id":id, "name":commander_name, "seat":seat, "rng_state":rng.state,
		"round":0, "wins":0, "level":1, "awakened":false, "cast_round":0,
		"uses":0, "investment":0, "tokens":[], "copies_due":[], "last_ship":"", "remote_round":0,
		"casts":0, "covered":0, "echoes":0, "cards":0, "dealt":0, "played":0, "promotions":0, "wealth":0,
		"honours":[], "protocols":[], "hive":{}, "link":{}, "mirror_bonus":false}
	if id == MOTHERHIVE:
		s.hive = SYSTEMS.new_motherhive()
	return s


static func _ships(fleet: Array) -> Array[Dictionary]:
	return _combat_roster(fleet, false)


## The deployed hive occupies a combat slot even though it carries the summon flag.
static func _combat_roster(fleet: Array, include_hive: bool = true) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for u: Dictionary in fleet:
		if SYSTEMS.is_motherhive(u):
			if include_hive:
				result.append(u)
		elif not u.get("summon", false) and not str(u.get("id", "")).is_empty():
			result.append(u)
	return result


static func _levels(units: Array) -> int:
	var total: int = 0
	for u: Dictionary in units:
		total += maxi(1, int(u.get("level", 1)))
	return total


static func _deal(s: Dictionary, count: int = 1) -> void:
	s.cards += count
	s.dealt += count


## Repeatable within a preparation phase. Only a new round consumes previous_win.
static func begin_round(s: Dictionary, fleet: Array, round_number: int, commander_level: int,
		previous_win: bool = false, armory: Array = []) -> void:
	if s.is_empty() or round_number < 1 or round_number < s.round:
		return
	if round_number > s.round:
		if previous_win and round_number > 1:
			s.wins += 1
		s.round = round_number
		s.echoes = 0
		if s.id == MOTHERHIVE:
			s.hive.level += 6 if previous_win and round_number > 1 else 2
			if round_number % 3 == 0:
				_deal(s)
	sync_fleet(s, fleet, commander_level)
	if s.seat > 0:
		auto_cast(s, fleet, armory)


## A Lv.6 shop upgrade takes effect immediately, even half-way through prep.
static func sync_fleet(s: Dictionary, fleet: Array, commander_level: int = 0) -> void:
	if s.is_empty():
		return
	s.level = clampi(maxi(s.level, commander_level), 1, 6)
	if s.level == 6 and not s.awakened:
		s.awakened = true
		if s.id == MERCHANT: s.tokens.append("invest_genius")
		if s.id == MOTHERHIVE:
			s.hive.level += 30
			s.link = LINK.duplicate(true)
	if s.id == TENDER:
		for u: Dictionary in _ships(fleet):
			var dates: Array = u.get("dock_due", [])
			while not dates.is_empty() and dates.front() <= s.round:
				u.level = int(u.get("level", 1)) + 6
				dates.pop_front()
	if s.id in [MERCHANT, MIMIC]:
		# These two kits only deal secrets from uses. Spending one never
		# reduces dealt, including in states saved after the first reward.
		var group_size: int = TRACKS[s.id][1][0]
		var groups: int = floori(float(s.uses) / group_size)
		if groups > s.dealt:
			_deal(s, groups - int(s.dealt))
	elif s.id != MOTHERHIVE:
		var total: int = _progress(s, _ships(fleet))
		for goal: int in TRACKS[s.id][1]:
			if total >= goal and goal not in s.honours:
				s.honours.append(goal)
				_deal(s)
	elif "mirror" in s.protocols and s.wins >= 5 and not s.mirror_bonus:
		s.hive.level += 12
		s.mirror_bonus = true


static func _active_targets(s: Dictionary, fleet: Array) -> Array[Dictionary]:
	return _combat_roster(fleet) if s.get("id") == MOTHERHIVE else _ships(fleet)


static func _ready_to_cast(s: Dictionary, units: Array) -> bool:
	if s.round <= s.cast_round:
		return false
	if s.id == MOTHERHIVE:
		return units.any(SYSTEMS.is_motherhive)
	if s.id == MIMIC:
		return true
	return s.id == MERCHANT or not units.is_empty()


## Bind after assigning seat.kit. Never retain the owning match or cache its
## balance; credit and energy can both change during preparation.
static func bind_match(s: Dictionary, systems: SYSTEMS) -> void:
	if not s.is_empty():
		s["_match_ref"] = weakref(systems)


static func _wallet_match(s: Dictionary) -> SYSTEMS:
	var link: WeakRef = s.get("_match_ref")
	var systems: SYSTEMS = link.get_ref() as SYSTEMS if link != null else null
	if systems == null:
		return null
	var seat: Dictionary = systems.seats.get(s.seat, {})
	return systems if is_same(seat.get("kit"), s) else null


static func can_cast(s: Dictionary, fleet: Array) -> bool:
	if s.is_empty() or not _ready_to_cast(s, _active_targets(s, fleet)):
		return false
	var cost: int = active_cost(s)
	if cost == 0:
		return true
	var systems: SYSTEMS = _wallet_match(s)
	return systems != null and systems._affordable(systems.seats[s.seat], cost)


## RNG lives in the serializable seat state. Failed actions and UI inspection
## do not consume rolls. Each invocation on a small fleet still lands four hits.
static func _promote(s: Dictionary, units: Array, hits: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.state = s.rng_state
	var pool: Array = []
	for i in hits:
		if pool.is_empty():
			pool = units.duplicate()
		var u: Dictionary = pool.pop_at(rng.randi_range(0, pool.size() - 1))
		var gain: int = 2 + int(s.promotions)
		s.promotions += 1
		u.level = int(u.get("level", 1)) + gain
		if not s.awakened:
			continue
		# Only direct 王之财富 funds the next edict. A four-hit edict
		# contributes to escalation and per-ship gifts, never to this meter.
		if hits == 1:
			s.wealth += gain
			_deal(s, floori(float(s.wealth) / 65.0))
			s.wealth %= 65
		_gifts(u, gain, rng)
	s.rng_state = rng.state


static func _gifts(u: Dictionary, gain: int, rng: RandomNumberGenerator) -> void:
	var earned: int = int(u.get("royal_levels", 0)) + gain
	u.royal_levels = earned % 5
	for gift in floori(earned / 5.0):
		match rng.randi_range(0, 2):
			0: u.perm_atk_speed = float(u.get("perm_atk_speed", 0.0)) + 0.15
			1: u.perm_lifesteal = float(u.get("perm_lifesteal", 0.0)) + 0.02
			2:
				u.perm_shield_defense = int(u.get("perm_shield_defense", 0)) + 2
				u.perm_armor_defense = int(u.get("perm_armor_defense", 0)) + 2


static func active_cost(s: Dictionary) -> int:
	if s.id == EMPRESS:
		return 1
	return (1 + floori(s.casts / 4.)) if s.id == MIMIC else 0


static func _active_text(s: Dictionary) -> String:
	match s.id:
		MOTHERHIVE: return "本场开战时，已上阵母巢前移至友舰前方。"
		EMPRESS: return "随机友舰永久 +%d 级，每次封爵后下次多升 1 级。" % (2 + int(s.promotions))
		MERCHANT: return "投资进度 +1（%d/4），满 4 获得【小额投资】。" % int(s.investment)
		MIMIC: return "消耗%d星币获得一张【复制】；之后手动打出一张舰船牌，复制牌变为其【瞬消】复制形态。" % active_cost(s)
	return ""


static func _hand_card(s: Dictionary, secret: bool) -> Dictionary:
	var kit: Dictionary = KITS[s.id]
	var source: Dictionary = kit.secret if secret else kit.skill
	var card := {"id":source.card_id, "name":source.get("card_name", source.name),
		"category":"support_token", "card_kind":"tactic", "target_mode":"none",
		"subclass":"经济" if s.id in [MERCHANT, MIMIC] else "增益",
		"commander_id":s.id, "commander_tag":"秘技" if secret else "指挥官",
		"unsellable":true, "cost":0, "effect":{"kind":"commander_secret" if secret else "commander_active"}}
	if secret:
		card.desc = TRACKS[s.id][2]
	else:
		card.expires = s.round
		card.cost = active_cost(s)
		card.desc = _active_text(s)
	return card


## The kit owns the charges. Preserve hand identities across rail refreshes,
## including a protocol card awaiting a branch and unspent secret copies.
static func sync_hand(s: Dictionary, tactics: Array, preparing: bool) -> void:
	if s.is_empty() or s.seat != 0 or not KITS[s.id].skill.has("card_id"):
		return
	var active_due: bool = preparing and s.round > s.cast_round
	var secrets_due: int = s.cards
	for i in range(tactics.size() - 1, -1, -1):
		var card: Dictionary = tactics[i]
		if not card.has("commander_id"):
			continue
		if card.commander_id == s.id:
			if card.id == KITS[s.id].secret.card_id and secrets_due > 0:
				secrets_due -= 1
				continue
			if active_due and card.id == KITS[s.id].skill.card_id and card.expires == s.round:
				card.desc = _active_text(s)
				card.cost = active_cost(s)
				active_due = false
				continue
		tactics.remove_at(i)
	if active_due:
		tactics.append(_hand_card(s, false))
	for i in secrets_due:
		tactics.append(_hand_card(s, true))


static func _invest(s: Dictionary) -> void:
	s.investment += 1
	if s.investment == 4:
		s.tokens.append("small_invest")
		s.investment = 0


## Call after a successful ship merge. The host already handled the ship's
## base level and equipment. Transfer only outstanding bonuses, once.
static func on_merge(s: Dictionary, dst: Dictionary, src: Dictionary) -> void:
	if is_same(dst, src) or dst.get("id") != src.get("id") or src.get("copies", 1) != 0:
		return
	if s.get("id") == MERCHANT and not src.has("investment_counted"):
		src.investment_counted = true
		_invest(s)
	for key: String in ["perm_atk_speed", "perm_lifesteal", "perm_shield_defense", "perm_armor_defense",
			"perm_guard", "perm_armor_dmg", "perm_cap_delta"]:
		if src.has(key):
			dst[key] = dst.get(key, 0) + src[key]
			src.erase(key)
	if src.has("royal_levels"):
		var rng := RandomNumberGenerator.new()
		rng.state = s.rng_state
		_gifts(dst, src.royal_levels, rng)
		s.rng_state = rng.state
		src.erase("royal_levels")
	if src.has("dock_due"):
		var dates: Array = dst.get_or_add("dock_due", [])
		dates.append_array(src.dock_due)
		dates.sort()
		src.erase("dock_due")


## Permanent unlocks cannot be wasted. After all five, the instantaneous
## overclock remains usable for every subsequent three-round reward.
static func _installed(s: Dictionary, branch: String) -> bool:
	return branch in s.protocols and (branch != "overclock" or s.protocols.size() < BRANCHES.size())


static func _protocol(s: Dictionary, branch: String) -> bool:
	if _installed(s, branch):
		return false
	match branch:
		"intercept": s.hive.level += 8
		"explode", "mirror": pass
		"overclock": s.hive.level *= 2
		"armor":
			s.hive.no_equipment = false
			s.hive.equips.append(WEB.duplicate(true))
			s.hive.level += 10
		_: return false
	if branch not in s.protocols:
		s.protocols.append(branch)
	s.hive["protocol_" + branch] = true
	return true


static func equip_hive(s: Dictionary, gear_id: String) -> bool:
	if s.get("id") != MOTHERHIVE or s.hive.no_equipment:
		return false
	var item: Dictionary = ADAPTER.EQUIPMENT.find(gear_id)
	if item.is_empty() or not SYSTEMS.new().can_equip(s.hive, item).ok:
		return false
	s.hive.equips.append(item.duplicate(true))
	return true


## A single move, validated before detaching the old wearer. -1 returns it.
## Supply the shared armory if a sale, merge or unmount returned the link there.
static func equip_link(s: Dictionary, fleet: Array, index: int, armory: Array = []) -> bool:
	if s.get("id") != MOTHERHIVE or not s.awakened or index < -1 or index >= fleet.size():
		return false
	if index >= 0:
		var target: Dictionary = fleet[index]
		if target.get("summon", false) or target.get("no_equipment", false) \
				or CommanderSkills._link_slot(target) >= 0 or target.get("equips", []).size() >= SYSTEMS.EQUIP_CAP:
			return false
	var wearer: Dictionary = {}
	for u: Dictionary in fleet:
		if CommanderSkills._link_slot(u) >= 0:
			wearer = u
			break
	if wearer.is_empty() and s.link.is_empty():
		var returned: int = CommanderSkills._link_slot({"equips":armory})
		if returned < 0:
			return false
		s.link = armory.pop_at(returned)
	if not wearer.is_empty():
		s.link = wearer.equips.pop_at(CommanderSkills._link_slot(wearer))
	if index >= 0:
		fleet[index].get_or_add("equips", []).append(s.link)
		s.link = {}
	return true


## Stable board order breaks ties. Never sort the host's deployment array.
static func _rank(units: Array[Dictionary], mode: String) -> void:
	units.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var x: int = int(a.get("level", 1))
		var y: int = int(b.get("level", 1))
		if x != y and mode != "front":
			return x > y if mode == "high" else x < y
		return CommanderSkills._slot(a) < CommanderSkills._slot(b))


## Commit after the player or AI has paid. Rechecking the wallet here would
## reject a valid cast that spent the seat's last energy.
static func cast_active(s: Dictionary, fleet: Array) -> bool:
	var units: Array[Dictionary] = _active_targets(s, fleet)
	if s.is_empty() or not _ready_to_cast(s, units):
		return false
	s.cast_round = s.round
	s.casts += 1
	match s.id:
		MERCHANT: _invest(s)
		MIMIC: s.tokens.append("copy_ship")
		EMPRESS:
			_promote(s, units, 1)
		MOTHERHIVE:
			s.hive.cover_round = s.round
		TENDER:
			_rank(units, "low")
			for i in mini(units.size(), 2 if s.awakened else 1):
				units[i].level = int(units[i].get("level", 1)) + 2
		WARP, COMMAND, GATE:
			_rank(units, "high" if s.id == COMMAND else "front")
			for i in units.size():
				if s.id == GATE:
					if CommanderSkills._slot(units[i]).x > CommanderSkills._slot(units[0]).x + int(s.awakened):
						break
					s.covered += 1
				elif i >= (2 if s.id == WARP and s.awakened else 1):
					break
				units[i].directive = {"round":s.round, "seat":s.seat, "id":s.id}
	sync_fleet(s, fleet)
	return true


## Keep the real hive in the combat and cover rosters. Only copy rewards
## require deliverable catalog prints, with one lottery entry per hull.
static func _copy_pool(s: Dictionary, units: Array[Dictionary]) -> Array[String]:
	var pool: Array[String] = []
	for unit: Dictionary in units:
		if not TACTICS.is_copy_candidate(unit):
			continue
		if s.id == MERCHANT and (unit.get("tech_upgraded", false) or unit.get("t2", false) \
				or int(unit.get("copies", 1)) >= 4):
			continue
		if unit.id not in pool:
			pool.append(unit.id)
	return pool


static func _secret_ready(s: Dictionary, units: Array[Dictionary]) -> bool:
	if s.cards <= 0:
		return false
	if s.id in [MERCHANT, MIMIC]:
		return not _copy_pool(s, units).is_empty()
	return s.id == MOTHERHIVE or not units.is_empty()


## branch_id is required for 协议升级 and optional (card_id) for other secrets.
static func play_secret(s: Dictionary, fleet: Array, branch_id: String = "") -> bool:
	if s.is_empty() or s.cards <= 0:
		return false
	var units: Array[Dictionary] = _ships(fleet)
	if s.id != MOTHERHIVE and (units.is_empty() or branch_id not in ["", KITS[s.id].secret.card_id]):
		return false
	match s.id:
		MOTHERHIVE:
			if not _protocol(s, branch_id):
				return false
		MERCHANT, MIMIC:
			var pool: Array[String] = _copy_pool(s, units)
			if pool.is_empty():
				return false
			var rng := RandomNumberGenerator.new()
			rng.state = s.rng_state
			for i in mini(pool.size(), 3 if s.id == MERCHANT else 4):
				s.copies_due.append(pool.pop_at(rng.randi_range(0, pool.size()-1)))
			s.rng_state = rng.state
		EMPRESS:
			_promote(s, units, 4)
		WARP:
			s.echoes += 1
		TENDER:
			_rank(units, "low")
			units[0].level = int(units[0].get("level", 1)) + 4
			units[0].get_or_add("dock_due", []).append(s.round + 2)
		GATE:
			_rank(units, "front")
			units[0].level = int(units[0].get("level", 1)) + 6
			units[0].perm_guard = float(units[0].get("perm_guard", 0.0)) + 0.04
		COMMAND:
			_rank(units, "low")
			for i in mini(3, units.size()):
				units[i].level = int(units[i].get("level", 1)) + 3
				units[i].perm_atk_speed = float(units[i].get("perm_atk_speed", 0.0)) + 0.10
	s.cards -= 1
	s.played += 1
	sync_fleet(s, fleet)
	return true


## AI decisions are independent of the battle RNG. Re-enter safely after
## recruitment. Only finite, one-off thresholds can pay during a card play.
static func auto_cast(s: Dictionary, fleet: Array, armory: Array = []) -> void:
	if s.is_empty() or s.seat < 1 or s.seat > 5 or s.round <= 0:
		return
	if can_cast(s, fleet):
		var cost: int = active_cost(s)
		var systems: SYSTEMS = _wallet_match(s)
		if cost == 0 or (systems != null and systems.spend(systems.seats[s.seat], cost)):
			cast_active(s, fleet)
	for action in int(s.cards) + TRACKS[s.id][1].size():
		if s.cards == 0:
			break
		var choice: String = ""
		if s.id == MOTHERHIVE:
			var priorities: Array = ["intercept", "mirror", "armor", "overclock", "explode"]
			if s.wins < 2:
				priorities = ["armor", "intercept", "explode", "overclock", "mirror"]
			for branch: String in priorities:
				if not _installed(s, branch):
					choice = branch
					break
		if not play_secret(s, fleet, choice):
			break
	if not s.link.is_empty() or CommanderSkills._link_slot({"equips":armory}) >= 0:
		var best: int = -1
		for i in fleet.size():
			var u: Dictionary = fleet[i]
			if u.get("no_equipment", false) or u.get("summon", false) or u.get("equips", []).size() >= SYSTEMS.EQUIP_CAP:
				continue
			if best < 0 or int(u.get("level", 1)) > int(fleet[best].get("level", 1)):
				best = i
		if best >= 0:
			equip_link(s, fleet, best, armory)


static func snapshot(s: Dictionary, fleet: Array) -> Dictionary:
	if s.is_empty():
		return {}
	var units: Array[Dictionary] = _ships(fleet)
	var kit: Dictionary = KITS[s.id]
	var track: Array = TRACKS[s.id]
	var goal: int = 0
	var branches: Array = []
	if s.id == MOTHERHIVE:
		goal = 3
		branches = BRANCHES.duplicate(true)
		for b: Dictionary in branches:
			b.owned = _installed(s, b.id)
	elif s.id in [MERCHANT, MIMIC]:
		goal = track[1][0]
	else:
		for value: int in track[1]:
			if value not in s.honours:
				goal = value
				break
	return {"id":s.id, "name":s.name, "level":s.level, "awakened":s.awakened,
		"active_name":kit.skill.get("card_name", kit.skill.name), "active_cost":active_cost(s),
		"active_desc":kit.skill.desc + (" 当前 %d/4。" % s.investment if s.id == MERCHANT else ""), "active_ready":can_cast(s, fleet),
		"active_spent":s.cast_round == s.round, "secret_name":kit.secret.name, "secret_desc":kit.secret.desc,
		"card_id":kit.secret.card_id, "card_name":kit.secret.card_name, "card_desc":track[2],
		"cards":s.cards, "secret_ready":_secret_ready(s, units),
		"progress":_progress(s, units), "goal":goal, "progress_label":track[0],
		"thresholds":track[1].duplicate(), "honours":s.honours.duplicate(),
		"exclusive_name":kit.exclusive.name, "exclusive_desc":kit.exclusive.desc,
		"hive_level":s.hive.get("level", 0), "branches":branches, "wins":s.wins,
		"investment":s.investment, "wealth":s.wealth, "remote_used":s.remote_round == s.round,
		"boost":2 + int(s.promotions) if s.id == EMPRESS else 0}


## Convenience for headless matches. The live board already stages these
## ships, so it only needs attach_combat(sim, own_state, other_state).
static func setup_combat(sim: EveBattleSimulator, own: Dictionary, own_cards: Array,
		other: Dictionary, other_cards: Array) -> void:
	var fleets: Array = []
	for team in 2:
		var cards: Array[Dictionary] = _combat_roster(own_cards if team == 0 else other_cards)
		var ships := SYSTEMS.build_board_fleet(cards, team)
		var ids: Dictionary = {}
		for i in ships.size():
			var ship: EveShip = ships[i]
			if ids.has(ship.id):
				ship.id = 2000 + i * 2 + team
			ids[ship.id] = true
			var cell: Vector2i = CommanderSkills._slot(ship.get_meta(&"sc_card_ref"))
			var z: int = (cell.x + 2) * (1 if team == 0 else -1)
			ship.body.position = Vector3(cell.y - 5, 0, z) * EveShipDatabase.CELL_METERS
			ship.body.previous_position = ship.body.position
			ship.body.aim_dir = Vector3.FORWARD if team == 0 else Vector3.BACK
		fleets.append(ships)
	sim.setup(fleets[0], fleets[1])
	attach_combat(sim, own, other)


## Preserve the existing match's support and equipment dispatcher. No frame
## callbacks or signal hooks: skipped battles use the very same fixed ticks.
static func attach_combat(sim: EveBattleSimulator, own: Dictionary, other: Dictionary = {}) -> bool:
	if sim.tick != 0 or sim.finished or sim.skills is CommanderSkills:
		return false
	var k := CommanderSkills.new(sim)
	if sim.skills is SYSTEMS.MatchSkills:
		var previous: SYSTEMS.MatchSkills = sim.skills
		k.systems = previous.systems
		k.seats = previous.seats
		k.originals = previous.originals
		k._serial = previous._serial
		k.scaled_models = previous.scaled_models
		k.drains = previous.drains
	else:
		k.systems = SYSTEMS.new()
		k.seats = [{}, {}]
	sim.skills = k
	k.install(0, own)
	k.install(1, other)
	return true



static func resolve_redirect(amount: float, wearer: EveShip, hive: EveShip) -> float:
	return CommanderSkills.resolve_redirect(amount, wearer, hive)


class CommanderSkills extends SYSTEMS.MatchSkills:
	const HIT_FIELDS := ["shield_hit", "shield_applied", "armor_was_up", "secondary_hit"]
	var hives: Dictionary = {}
	var redirecting: bool = false
	var _outer_basic: bool = false

	static func _slot(u: Dictionary) -> Vector2i:
		var cell: Vector2i = u.get("cell", Vector2i(u.get("row", 0), u.get("col", 5)))
		if cell.x >= 7:
			cell.x -= 7
		return cell

	static func _link_slot(u: Dictionary) -> int:
		var items: Array = u.get("equips", [])
		for i in items.size():
			var item: Variant = items[i]
			if (item.get("id", "") if item is Dictionary else item) == LINK.id:
				return i
		return -1

	static func resolve_redirect(amount: float, wearer: EveShip, hive: EveShip) -> float:
		if hive == null or not hive.alive or hive.total_hp() <= 0.0 or hive.team != wearer.team \
				or hive == wearer or hive.skill_effects.has("untargetable") or not hive.has_meta(&"sc_motherhive"):
			return 0.0
		if not wearer.skill_memory.get("damage_link", false) or hive.has_meta(&"sc_mirror"):
			return 0.0
		return maxf(0.0, amount) * float(LINK.params.transfer)

	func install(team: int, state: Dictionary) -> void:
		if state.is_empty():
			return
		var front: EveShip
		var linked: bool = false
		for ship: EveShip in sim.ships:
			if ship.team != team or ship.has_meta(&"sc_summon"):
				continue
			var card: Dictionary = ship.get_meta(&"sc_card_ref", {})
			if state.id == MOTHERHIVE and SYSTEMS.is_motherhive(card):
				hives[team] = ship
				_configure_hive(ship, state)
				continue
			if front == null or CommanderSkills._slot(card) < CommanderSkills._slot(front.get_meta(&"sc_card_ref", {})):
				front = ship
			var m: Dictionary = ship.skill_memory
			if state.id == MOTHERHIVE and state.awakened and not linked and CommanderSkills._link_slot(card) >= 0:
				m.damage_link = true
				linked = true
			# The host's MatchSkills already picked these up via support_mods.
			if not originals.has(ship.id):
				m.support_guard = float(card.get("perm_guard", 0.0))
				var leech: float = float(card.get("perm_lifesteal", 0.0))
				if leech > 0.0:
					m.mods.lifesteal = float(m.mods.get("lifesteal", 0.0)) + leech
					if m.equipment.is_empty():
						m.equipment = [{"support":true}]
			if state.id == TENDER and state.awakened:
				m.mods.recovery = float(m.mods.get("recovery", 0.0)) + 0.25
				ship.recovery_scale += 0.25
			if state.id == COMMAND and state.awakened and state.cast_round == state.round:
				m.gear_speed = float(m.get("gear_speed", 0.0)) + 0.15
			var mark: Dictionary = card.get("directive", {})
			if mark.get("seat") != state.seat or mark.get("id") != state.id or mark.get("round") != state.round:
				continue
			match state.id:
				WARP: ADAPTER.apply_mid_combat_temp_level(ship, 5)
				COMMAND: ADAPTER.apply_mid_combat_temp_level(ship, 6)
				GATE:
					_barrier(_proc(ship), ship, &"armor", 60.0, INF)
					if state.awakened:
						_barrier(_proc(ship), ship, &"shield", 60.0, INF)
		if state.id == WARP and front != null:
			for i in int(state.echoes):
				var at: Vector3 = front.body.position + Vector3.RIGHT * CELL * (i + 1)
				var echo: EveShip = Gear.summon(self, front, _sc_level(front) - 1, at)
				echo.set_meta(&"sc_warp_echo", true)
		if hives.has(team):
			var hive: EveShip = hives[team]
			# Only the active skill overrides placement, for this combat alone.
			if front != null and state.hive.get("cover_round") == state.round:
				var forward := Vector3.FORWARD if team == 0 else Vector3.BACK
				hive.body.position = front.body.position + forward * CELL
				hive.body.previous_position = hive.body.position
			if "mirror" in state.protocols:
				_spawn_mirror(team, state, hive.body.position + Vector3.RIGHT * CELL * 0.75)

	func _has_web(ship: EveShip) -> bool:
		var card: Dictionary = ship.get_meta(&"sc_card_ref", {})
		return systems._mounted_items(card).has(WEB)

	func _configure_hive(ship: EveShip, state: Dictionary) -> void:
		ship.set_meta(&"sc_motherhive", true)
		ship.skill_cap_max = 0.0
		ship.skill_cap = 0.0
		# Keep the staged ship's support, equipment and damage modifiers.
		ship.skill_memory.merge({"drone_only":true, "silenced":true,
			"intercept":"intercept" in state.protocols, "explode":"explode" in state.protocols,
			"web":"armor" in state.protocols and _has_web(ship)}, true)

	func _spawn_mirror(team: int, state: Dictionary, at: Vector3) -> void:
		var card: Dictionary = state.hive.duplicate(true)
		card.name = "无人机母巢 · 镜像"
		var ship: EveShip = SYSTEMS.build_board_fleet([card], team)[0]
		ship.id = 1003 + team
		while sim._ship_by_id.has(ship.id):
			ship.id += 4
		ship.set_meta(&"sc_summon", true)
		ship.set_meta(&"sc_mirror", true)
		ship.set_meta(&"sc_equips", card.equips)
		ship.body.position = at
		ship.body.previous_position = at
		ship.body.aim_dir = Vector3.FORWARD if team == 0 else Vector3.BACK
		ship.skill_memory = {"mods":ship.get_meta(&"sc_mods"), "equipment":ship.get_meta(&"sc_equipment")}
		var hive: EveShip = hives[team]
		if hive.has_meta(&"royal_all_factions"):
			ship.set_meta(&"royal_all_factions", hive.get_meta(&"royal_all_factions"))
		# Mirrors spawn after #164's combat hook. Keep the copied Sage label and
		# use the mounted effect for both its item record and its one-shot revive.
		for params: Dictionary in ship.skill_memory.equipment:
			if not params.get("perfect_revive", false): continue
			ship.skill_memory.perfect_revive = true
			for slot: Variant in card.equips:
				if slot is Dictionary and slot.get("sage_guard", false):
					slot.params = params.duplicate(true)
		_configure_hive(ship, state)
		if not ship.skill_memory.equipment.is_empty():
			Gear.prepare(ship)
		sim.ships.append(ship)
		sim._ship_by_id[ship.id] = ship
		sim._stations[ship.id] = at

	# Also block extra attacks dispatched directly by fitted equipment.
	func on_attack(ship: EveShip) -> bool:
		return ship.has_meta(&"sc_motherhive") or super.on_attack(ship)

	func motion(ship: EveShip, dt: float) -> bool:
		if super.motion(ship, dt):
			return true
		var m: Dictionary = ship.skill_memory
		if not m.get("intercept", false):
			return false
		var foe: EveShip = sim._ship_by_id.get(m.get("waypoint", -1))
		if not Targets.valid(foe):
			foe = aim.nearest(ship, ship.body.position)
			if foe != null:
				m.waypoint = foe.id
		ship.body.previous_position = ship.body.position
		if foe != null:
			ship.body.position = ship.body.position.move_toward(foe.body.position, 3.0 * CELL * dt)
		ship.body.velocity = (ship.body.position - ship.body.previous_position) / dt
		# Skip formation steering and its separation impulses during phase walk.
		return true

	func step() -> void:
		# Post-movement, before firing. A team-wide priority would taunt ships
		# outside the pulse. Reassert only affected locks until the next pulse.
		var period: int = roundi(sim.TICK_RATE * 3.0)
		for ship: EveShip in sim.ships:
			if not ship.alive:
				continue
			var m: Dictionary = ship.skill_memory
			if m.get("taunt_until", 0) > sim.tick:
				var forced: EveShip = sim._ship_by_id.get(m.taunt_id)
				if Targets.valid(forced):
					sim._set_target(ship, forced)
			if not ship.has_meta(&"sc_motherhive"):
				continue
			if m.get("web", false) and (sim.tick - 1) % period == 0 and _has_web(ship):
				var target: EveShip = aim.nearest(ship, ship.body.position)
				if target != null and not target.skill_memory.has("slow_immune") \
						and not target.skill_memory.has("debuff_immune") \
						and not target.skill_effects.has("move_slow"):
					_effect(_proc(ship), target, "move_slow", WEB.params.duration, WEB.params.slow)
			if not m.get("intercept", false) or sim.tick % period != 0:
				continue
			for enemy: EveShip in aim.around(ship, ship.body.position, CELL):
				enemy.skill_memory.taunt_until = sim.tick + period
				enemy.skill_memory.taunt_id = ship.id
				sim._set_target(enemy, ship)
			var last: EveShip = sim._ship_by_id.get(m.get("waypoint", -1))
			var next: EveShip = aim.nearest(ship, ship.body.position, INF, false, false, last)
			if next != null:
				m.waypoint = next.id
		super.step()

	func modify_damage(source: EveShip, victim: EveShip, raw: float, quality: int, basic: bool) -> float:
		if redirecting:
			# The transfer already includes outgoing bonuses. Serial -1 suppresses
			# attack procs, but the hive's defenses still see the original hit type.
			var contact := {"ship":source, "victim":victim, "basic":_outer_basic, "raw":raw}
			_notify(victim.team, "incoming", contact)
			raw = contact.raw * maxf(0., 1. - float(victim.skill_memory.get("support_guard", 0.)))
			return _incoming_damage(source, victim, raw, _outer_basic)
		var damage: float = super.modify_damage(source, victim, raw, quality, basic)
		# The simulator calls apply_damage immediately after this hook.
		_outer_basic = basic
		return damage

	func apply_damage(victim: EveShip, raw: float, profile: PackedFloat32Array,
			pierce: float, skip: float, source: EveShip = null, channels := {}) -> Dictionary:
		# Split once after outgoing modifiers, before each body's own resists.
		# Re-enter the simulator so lethal transfers publish normal wreck events.
		var hive: EveShip = hives.get(victim.team)
		var transfer: float = resolve_redirect(raw, victim, hive) if source != null and not redirecting and not victim.skill_memory.has("_devour_direct") else 0.0
		# Defense is flat per incoming contact on the first impacted layer.
		var card: Dictionary = victim.get_meta(&"sc_card_ref", {})
		var armor: bool = skip > 0.5 or victim.hp.shield <= 0.0
		var defense: int = int(card.get("perm_armor_defense" if armor else "perm_shield_defense", 0))
		# Apply the wearer's hit first. A lethal hit on both ships must not
		# let the explosion award temporary HP to a dying wearer.
		var result: Dictionary = super.apply_damage(victim, maxf(0.0, raw - transfer - defense), profile, pierce, skip, source, channels)
		if transfer > 0.0:
			# The attacker's gear processes the wearer's share after the hive's hit.
			# Restore only contact state so gains from either share persist.
			var memory: Dictionary = source.skill_memory
			var outer: Dictionary = {}
			for key: String in HIT_FIELDS:
				if memory.has(key): outer[key] = memory[key]
			# Keep serial -1 to avoid a second attack or cast proc.
			var origin: StringName = &"proc" if memory.has("secondary_hit") else &"skill"
			if _outer_basic:
				origin = &"basic"
				memory.secondary_hit = true
			redirecting = true
			sim._resolve_hit(source, hive, EveCombatCore.HitQuality.HIT,
				transfer if source.has_meta(&"sc_v21") else transfer / sim.DAMAGE_SCALE,
				profile, pierce, skip, 0, -1, false, origin)
			redirecting = false
			for key: String in HIT_FIELDS:
				if outer.has(key): memory[key] = outer[key]
				else: memory.erase(key)
		return result

	func _on_death(victim: EveShip) -> void:
		super._on_death(victim)
		if not victim.skill_memory.get("explode", false):
			return
		var recipients: Array[EveShip] = []
		for ally: EveShip in sim.ships:
			if ally.team == victim.team and ally.alive and ally.total_hp() > 0.0 \
					and not ally.has_meta(&"sc_summon") and not ally.has_meta(&"sc_motherhive"):
				recipients.append(ally)
		var count: int = recipients.size()
		var levels: int = _sc_level(victim)
		for i in count:
			var share: int = floori(float(levels) / count) + int(i < levels % count)
			ADAPTER.apply_mid_combat_temp_level(recipients[i], share)
