extends RefCounted

## One instance per match. The six seat dictionaries share this print ledger.
## Shop offers are quotes. Reserve prints on purchase, never on preview.
## Round lifecycle: on_round_start -> on_level_up / pick_support_offer ->
## prepare_combat (before building fleets) -> sim.setup -> on_combat_start
## -> sim.step / run_seconds -> on_round_end. No frame or signal dependency.
const SUPPORT_FX := preload("res://scripts/starchess/sc_support_effects.gd")
const Keywords := preload("res://scripts/starchess/sc_keyword_engine.gd")
const EFFECT_TABLE := preload("res://scripts/data/sc_effect_card_table.gd")
const EFFECT_CARDS := preload("res://scripts/starchess/sc_effect_cards.gd")

const Equipment := preload("res://scripts/data/sc_equip_table.gd")
const CardMeta := preload("res://scripts/starchess/sc_card_meta_view.gd")
const Catalog := preload("res://scripts/starchess/sc_match_catalog.gd")
const Adapter := preload("res://scripts/starchess/sc_ship_adapter.gd")
const TUNING := preload("res://scripts/starchess/sc_tuning.gd")
const Designs := preload("res://scripts/data/sc_ship_design_table.gd")
const SkillMeta := preload("res://scripts/starchess/sc_skill_meta.gd")
const Tokens := preload("res://scripts/data/sc_tactical_cards.gd")
const Commanders := preload("res://scripts/starchess/sc_commanders.gd")
const PRINT_COUNTS := {1:14, 2:12, 3:10, 4:8, 5:6}
const SUPPORT_QUALITY := {2:1, 3:1, 4:2, 5:3, 6:3}
const EQUIP_CAP := 3
const CORE_IDS := ["core","core_adv","broken_core"]
const COPY_CARD_ID := "copy_ship"
const HIVE_COMMANDER := "cm_my1952uz0k3h"
const HIVE_SALE_REASON := "母巢不可出售"
# Commander-only fittings are valid inventory, outside the random gear pool.
const HIVE_WEB := {"id":"stasis_web", "name":"停滞缠绕光束", "unique":true,
	"quality":2, "restrict":"", "noRemove":true, "no_remove":true, "params":{"slow":0.15, "duration":3.0},
	"desc":"每 3 秒缠绕最近的敌舰，使其移速降低 15%，持续 3 秒。"}
const DAMAGE_LINK := {"id":"damage_split_link", "name":"伤害分流链路", "unique":true,
	"commander_tag":"专属", "unsellable":true, "target_mode":"ally_ship", "cost":0,
	"quality":5, "restrict":"", "noRemove":false, "no_remove":false, "params":{"transfer":0.30},
	"desc":"次级分裂，存活母巢分担穿戴者30%伤害。"}
const ODDS := [
	[100,0,0,0,0], [50,50,0,0,0], [20,50,30,0,0],
	[15,30,35,20,0], [1,20,40,30,9], [1,9,40,35,15],
]
# 王者万象棋式阶段收入：1~3 回合 6，4~7 回合 8，8~11 回合 12，12~15 回合 15，
# 16~19 回合 25，20 回合起 30；可跨回合累计且不设存储上限。
const ENERGY_SCHEDULE := [[3, 6], [7, 8], [11, 12], [15, 15], [19, 25]]
const ENERGY_LATE := 30
# 抢头彩独立环节在第 3/7/11 回合战斗结束后触发（不占回合数），抢完进入第 4/8/12 回合。
# 抢头彩环节与头彩后的第 4/8/12 回合不再额外赠送免费刷新。
const AUCTION_AFTER_ROUNDS := [3, 7, 11]
const LEVEL_COSTS := [7,13,17,23,27,-1]
const BASE_BOARD_CAP := [5, 5, 6, 6, 7, 7]
const EMPIRES := {"caldari":"加达里", "gallente":"盖伦特", "amarr":"艾玛", "minmatar":"米玛塔尔"}

var seats := {}
var first_levels := {}
# 单人离线（其余席位均为 AI）时解除支援牌/效应牌的等级段位限制。
var unlock_all_cards := false
var support_rng := RandomNumberGenerator.new()
var pool := {}
var _cards := {}
var _by_tier := {}
var _playable := {1:[], 2:[], 3:[]}
var _faction_previews := {}
var _gear := {1:[], 2:[], 3:[], 5:[]}


func _init() -> void:
	for card in Adapter.all_cards():
		var design := SkillMeta.design(card.id)
		card.t2_name = design.get("t2_name", "")
		card.keywords = design.get("keywords", [])
		_cards[card.id] = card
		_by_tier.get_or_add(card.tier, []).append(card)
		pool[card.id] = PRINT_COUNTS[card.tier]
	for id in SUPPORT_FX.RULES:
		var support := SUPPORT_FX.definition(id)
		if support.is_empty() or not _playable.has(support.quality): continue
		_playable[support.quality].append(support)
	# A regenerated table can reorder rows without changing IDs. Seeded
	# drafts must depend only on the eligible IDs for this quality.
	for group in _playable.values():
		group.sort_custom(func(a,b): return a.id<b.id)
	for item in Equipment.ITEMS.values():
		# 艾玛专属/皇家装备只由皇家秘藏、皇家特供、外置脑回路、全域共鸣发放
		if str(item.get("params", {}).get("exclusive_pool", "")) != "amarr_royal":
			_gear[item.quality].append(item)


func new_seat(seat: int = 0, commander = "") -> Dictionary:
	var units: Array[Dictionary] = []
	var hand: Array[Dictionary] = []
	var armory: Array[Dictionary] = []
	var discounts: Array[int] = []
	var state := {"seat":seat, "commander":commander, "level":1, "hp":60, "coins":6, "xp":0,
		"round":1, "hand":hand, "units":units, "armory":armory, "shop_discounts":discounts,
		"supports":[], "tactics":[], "pending_support_drafts":[], "support_refresh_left":1,
		"capacity_bonus":0, "amarr_royalty":0, "free_rerolls":0,
		"draw_ship_fn":draw_ship, "grant_equip_fn":_grant_to_rack.bind(armory)}
	seats[seat] = state
	return state


func _support_event(s: Dictionary, event: String, ctx: Dictionary, rng: RandomNumberGenerator = null) -> Dictionary:
	ctx.seat = s
	ctx.rng = rng if rng != null else support_rng
	if event == "sync": _stamp_cores(s)
	return SUPPORT_FX.dispatch(self,s.get("seat",0),event,ctx)


func get_card_live_telemetry(seat_idx: int, card_id: String) -> Dictionary:
	return SUPPORT_FX.get_card_live_telemetry(self,seat_idx,card_id)


func _board(s: Dictionary) -> Array:
	if s.has("units"): return s.units
	if s.has("deployed_units"): return s.deployed_units
	return s.get_or_add("board", [])


static func is_motherhive(card: Dictionary) -> bool:
	return card.get("nest", false) or card.get("id") == "drone_nest"


static func hull_id(card: Dictionary) -> String:
	return str(card.get("hull_id", "tristan" if is_motherhive(card) else card.id))


static func new_motherhive() -> Dictionary:
	var card := Adapter.find_card("tristan")
	# Keep the non-print marker for destructive support effects (e.g. rift).
	# Only the mirror is a combat summon. The original occupies a normal slot.
	card.merge({"id":"drone_nest", "hull_id":"tristan", "name":"无人机母巢", "card_kind":"ship",
		"nest":true, "summon":true, "copies":0, "level":1, "temp_level":0, "tech_progress":0,
		"t2":false, "equips":[], "no_equipment":true, "can_attack":false, "atk":0,
		"atk_armor":0, "dmg_shield":0, "dmg_armor":0, "dps":0, "trigger":"预备",
		"effect":"每回合 +2 级，上轮获胜额外 +4 级。"}, true)
	return card


func _find_motherhive(s: Dictionary) -> Dictionary:
	for group in [_board(s), s.get("hand", [])]:
		for card: Dictionary in group:
			if is_motherhive(card): return card
	return {}


func _flow(s: Dictionary) -> String:
	var c = s.get("commander","")
	if not c: c = s.get("commander_id",s.get("commander_flow",s.get("flow","")))
	if c is Dictionary: c = c.get("flow", c.get("id", ""))
	for row in Commanders.ROWS:
		if c in [row.id, row.name]: return row.flow
	return str(c)


func _faction(u: Dictionary) -> String:
	var f: String = u.get("faction_cn", u.get("faction", u.get("empire","")))
	return EMPIRES.get(f, f)


func _cell(u: Dictionary) -> Vector2i:
	return u.get("cell", Vector2i(u.get("row",0), u.get("col",0)))


func _row(u: Dictionary) -> int:
	var row := _cell(u).x
	return row - 7 if row >= 7 else row


func _sample(list: Array, n: int, rng: RandomNumberGenerator) -> Array:
	var result := []
	var choices := list.duplicate()
	for i in mini(n, choices.size()):
		result.append(choices.pop_at(rng.randi_range(0, choices.size()-1)))
	return result


func _effects(s: Dictionary, kind: String) -> Array:
	var found := []
	for card in s.get("supports", []):
		var e: Dictionary = card.effect
		if e.kind == kind: found.append(e)
	return found


func _has(s: Dictionary, kind: String) -> bool:
	return not _effects(s, kind).is_empty()


func _count(data: Dictionary, key: String, by := 1) -> int:
	data[key] = data.get(key, 0) + by
	return data[key]


func _heal(s: Dictionary, amount: int) -> void:
	s.hp = clampi(s.get("hp",60) + amount, 0, 60)


func _result(ok: bool, reason := "") -> Dictionary:
	return {"ok":ok, "reason":reason}


func _valid(items: Array, idx: int) -> bool:
	return idx >= 0 and idx < items.size()


func take_from_pool(ship_id: String, copies: int = 1) -> bool:
	if copies <= 0 or pool.get(ship_id,0) < copies: return false
	pool[ship_id] -= copies
	return true


func return_to_pool(ship_id: String, copies: int = 1) -> int:
	if not pool.has(ship_id) or copies <= 0: return 0
	var amount := mini(copies, PRINT_COUNTS[_cards[ship_id].tier] - pool[ship_id])
	pool[ship_id] += amount
	return amount


## The keyword engine owns insertion into the hand. Its draw callback
## consumes exactly one print from the supplied candidates.
func draw_ship(request: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var candidates := []
	for id in request.get("ids",[]):
		if pool.get(id,0)>0: candidates.append(_cards[id])
	if candidates.is_empty(): return {}
	var card := _draw(candidates,rng)
	if not take_from_pool(card.id): return {}
	return _fresh(card.id)


# 按回合阶段返回本回合固定发放的能量（不含天赋/效应牌等额外来源）。
static func energy_income(round_no: int) -> int:
	var round_index := maxi(1, round_no)
	for step in ENERGY_SCHEDULE:
		if round_index <= int(step[0]):
			return int(step[1])
	return ENERGY_LATE


func _roll_tier(level: int, rng: RandomNumberGenerator) -> int:
	var roll := rng.randi_range(1,100)
	var row: Array = ODDS[clampi(level,1,6)-1]
	for i in row.size():
		roll -= row[i]
		if roll <= 0: return i+1
	return 1


func _draw(cards: Array, rng: RandomNumberGenerator, flow := "", fallback := false) -> Dictionary:
	var weights := []
	var total := 0.0
	for card in cards:
		var weight := float(pool[card.id])
		if flow in ["command","minmatar_command","共和突击参谋"] and card.flow == "command":
			weight *= 1.65
		total += weight
		weights.append(total)
	if total <= 0.:
		if cards.is_empty() or not fallback: return {}
		# A depleted tier can still be displayed. Purchases must recheck the ledger.
		var preview: Dictionary = cards[rng.randi_range(0, cards.size()-1)].duplicate(true)
		preview.sold_out = true
		return preview
	var roll := rng.randf_range(0.,total)
	for i in cards.size():
		if pool[cards[i].id] > 0 and roll <= weights[i]:
			return cards[i].duplicate(true)
	return {}


# 商店舰船报价：只在库存 pool[id] > 0 的卡里抽，不摆「已售罄」占位卡。
# 若指定品阶当前已无货，自动改从其他有货品阶补一艘（仍避开 excluded_ids 与货架已有卡）。
func _roll_ship_offer(tier_level: int, rng: RandomNumberGenerator, commander_flow: String, excluded_ids: Array) -> Dictionary:
	var tier := _roll_tier(tier_level, rng)
	var options: Array = _by_tier[tier].filter(func(c): return int(pool.get(c.id, 0)) > 0 and c.id not in excluded_ids)
	var card := _draw(options, rng, commander_flow, false)
	if not card.is_empty():
		return card
	var any_options: Array = []
	var odds: Array = ODDS[clampi(tier_level, 1, 6) - 1]
	for t in _by_tier:
		if odds[t - 1] <= 0: continue
		for c in _by_tier[t]:
			if int(pool.get(c.id, 0)) > 0 and c.id not in excluded_ids:
				any_options.append(c)
	if any_options.is_empty():
		for t in _by_tier:
			for c in _by_tier[t]:
				if int(pool.get(c.id, 0)) > 0 and c.id not in excluded_ids:
					any_options.append(c)
	return _draw(any_options, rng, commander_flow, false)


# 单格商店报价（整页刷新与单格补货共用）：先按等级摇是否效应牌（Lv1-2 10%，Lv3-6 15%），
# 摇中再按 ODDS 摇品阶抽效应牌，否则摇有货舰船；支援牌与策略牌本体永不进商店。
func roll_offer_slot(tier_level: int, rng: RandomNumberGenerator, commander_flow: String = "",
		excluded_ship_ids: Array = [], effect_pool: Array = [], excluded_fx_ids: Array = []) -> Dictionary:
	var fx_rate: float = EFFECT_TABLE.shop_rate(tier_level) if not effect_pool.is_empty() else 0.0
	if fx_rate > 0.0 and rng.randf() < fx_rate:
		if unlock_all_cards:
			var unlocked: Array = effect_pool.filter(func(d: Dictionary):
				return str(d.id) not in excluded_fx_ids)
			if unlocked.is_empty():
				unlocked = effect_pool
			var fx_def: Dictionary = unlocked[rng.randi_range(0, unlocked.size() - 1)]
			return EFFECT_CARDS.make_offer(fx_def)
		var fx_tier := _roll_tier(tier_level, rng)
		var fx_opts: Array = effect_pool.filter(func(d: Dictionary):
			return int(d.tier) == fx_tier and str(d.id) not in excluded_fx_ids)
		if fx_opts.is_empty():
			fx_opts = effect_pool.filter(func(d: Dictionary): return int(d.tier) == fx_tier)
		if fx_opts.is_empty():
			return _roll_ship_offer(tier_level, rng, commander_flow, excluded_ship_ids)
		var fx_def: Dictionary = fx_opts[rng.randi_range(0, fx_opts.size() - 1)]
		return EFFECT_CARDS.make_offer(fx_def)
	return _roll_ship_offer(tier_level, rng, commander_flow, excluded_ship_ids)


func roll_shop(tier_level: int, slots: int, rng: RandomNumberGenerator,
		commander_flow: String = "", excluded_ids: Array = [], effect_pool: Array = []) -> Array[Dictionary]:
	var offers: Array[Dictionary] = []
	var used := excluded_ids.duplicate()
	var used_fx: Array = []
	for i in slots:
		var card: Dictionary = roll_offer_slot(tier_level, rng, commander_flow, used, effect_pool, used_fx)
		if card.is_empty():
			continue
		if card.get("is_effect_card", false):
			used_fx.append(str(card.get("effect_card_id", card.get("id", ""))))
		else:
			used.append(str(card.id))
		offers.append(card)
	return offers


func on_shop_refresh(s: Dictionary, offers: Array, rng: RandomNumberGenerator, automatic := false) -> void:
	SUPPORT_FX.on_shop_refresh(self,s.seat,automatic or s.get("free_refresh",false),
		{"seat":s,"rng":rng,"offers":offers,"automatic":automatic})
	s.erase("free_refresh")


func refresh_shop(s: Dictionary, slots: int, rng: RandomNumberGenerator, automatic := false) -> Array[Dictionary]:
	var offers := roll_shop(s.level,slots,rng,_flow(s),[],EFFECT_TABLE.shop_pool())
	on_shop_refresh(s,offers,rng,automatic)
	return offers


func reroll_shop(s: Dictionary, slots: int, rng: RandomNumberGenerator) -> bool:
	if s.get("shop_locked",false) or slots<=0: return false
	var free_track := bool(s.get("free_track_active", false))
	s.free_refresh = free_track or s.get("free_rerolls",0)>0
	if not s.free_refresh:
		if not spend(s,1): return false
	elif not free_track:
		s.free_rerolls -= 1
		s.free_rerolls_expiring = maxi(0, int(s.get("free_rerolls_expiring",0)) - 1)
	refresh_shop(s,slots,rng)
	return true


func shop_cost(s: Dictionary, idx: int, base := 3) -> int:
	var offsets: Array = s.get("shop_discounts",[])
	var price: int = base + (offsets[idx] if _valid(offsets,idx) else 0)
	for e in _effects(s,"market"): price += e.buy_delta
	return maxi(0,price)


func upgrade_cost(s: Dictionary) -> int:
	var cost: int = LEVEL_COSTS[clampi(s.level,1,6)-1]
	if cost < 0: return -1
	for e in _effects(s,"commander_level"): cost -= e.get("discount",0)
	return maxi(0,cost-s.get("xp",0))


func upgrade_commander(s: Dictionary, rng: RandomNumberGenerator) -> bool:
	var cost := upgrade_cost(s)
	if cost<0 or not spend(s,cost): return false
	var needed: int = LEVEL_COSTS[s.level-1]
	for e in _effects(s,"commander_level"): needed -= e.get("discount",0)
	s.xp = maxi(0,s.get("xp",0)-needed)
	on_level_up(s,s.level+1,rng)
	return true


func board_capacity(s: Dictionary) -> int:
	return int(BASE_BOARD_CAP[clampi(int(s.get("level", 1)), 1, BASE_BOARD_CAP.size()) - 1]) + int(s.get("capacity_bonus", 0))


func _affordable(s: Dictionary, cost: int) -> bool:
	return cost <= 0 or s.get("coins",0) - cost >= (-15 if _has(s,"credit") else 0)


func spend(s: Dictionary, amount: int) -> bool:
	if amount < 0 or not _affordable(s,amount): return false
	_count(s,"coins",-amount)
	_support_event(s,"spend",{"amount":amount})
	return true


# The auction book already settled the balance (including dividends).
func record_auction_spend(s: Dictionary, paid: int, rng: RandomNumberGenerator = null) -> void:
	if paid <= 0 or s.get("auction_spend_round",-1) == s.round: return
	s.auction_spend_round = s.round
	_support_event(s,"spend",{"amount":paid},rng)


func buy_ship(s: Dictionary, idx: int, rng: RandomNumberGenerator, receipt: Variant = null) -> bool:
	var shop: Array = s.get("offers",[])
	if not _valid(shop,idx) or shop[idx].is_empty(): return false
	if shop[idx].get("is_effect_card", false):
		return buy_effect_card(s, idx, rng, receipt)
	var cost := shop_cost(s,idx)
	var id: String = shop[idx].id
	if not _affordable(s,cost) or not take_from_pool(id): return false
	spend(s,cost)
	var purchased := _fresh(id)
	s.get_or_add("hand",[]).append(purchased)
	if receipt is Dictionary:
		receipt.card = purchased
	_complete_purchase(s, idx, purchased, cost, rng)
	var kit: Dictionary = s.get("kit", {})
	if kit.get("id") == "cm_my4m99mtb0oh" and (kit.awakened or s.level >= 6) and kit.remote_round != s.round:
		kit.remote_round = s.round
		_give_copy(s, id)
	return true


func buy_effect_card(s: Dictionary, idx: int, rng: RandomNumberGenerator, receipt: Variant = null) -> bool:
	var shop: Array = s.get("offers", [])
	if not _valid(shop, idx) or shop[idx].is_empty():
		return false
	var offer: Dictionary = shop[idx]
	var base_price := int(offer.get("buy_cost", offer.get("cost", 0)))
	var cost := shop_cost(s, idx, base_price)
	if not _affordable(s, cost):
		return false
	var tok := EFFECT_CARDS.grant_to(self, s, str(offer.get("effect_card_id", offer.get("id", ""))), rng)
	if tok.is_empty():
		return false
	spend(s, cost)
	if receipt is Dictionary:
		receipt.card = tok
		receipt.is_effect_card = true
	_complete_purchase(s, idx, tok, cost, rng)
	return true


func _complete_purchase(s: Dictionary, idx: int, card: Dictionary, cost: int, rng: RandomNumberGenerator) -> void:
	s.offers[idx] = {}
	SUPPORT_FX.on_ship_bought(self, s.seat, card, cost, {"seat":s, "rng":rng, "slot":idx})


func _fresh(id: String) -> Dictionary:
	var u: Dictionary = _cards[id].duplicate(true)
	u.merge({"level":1,"temp_level":0,"equips":[],"copies":1,"t2":false,"tech_progress":0})
	return u


func _give_ship(s: Dictionary, id: String) -> bool:
	if not _cards.has(id) or not take_from_pool(id): return false
	s.get_or_add("hand",[]).append(_fresh(id))
	return true


func _candidates(e: Dictionary) -> Array:
	var result := []
	for card in _cards.values():
		if pool[card.id] <= 0: continue
		if e.has("tiers") and card.tier not in e.tiers: continue
		if e.get("faction","") != "" and _faction(card) != e.faction: continue
		if e.get("keyword","") == "入场":
			if not Keywords._entry(card): continue
		elif e.has("keyword") and e.keyword not in card.keywords: continue
		result.append(card)
	return result


func _available_prints(rule: Dictionary) -> int:
	var total := 0
	for card in _candidates(rule): total += int(pool[card.id])
	return total


func _reinforce(s: Dictionary, e: Dictionary, rng: RandomNumberGenerator) -> bool:
	if e.get("choices",0) > 1:
		# The token is the entitlement, even if no prints are available yet.
		var rule := e.duplicate(true)
		if rule.get("shop_max",false): rule.tiers = [mini(5,s.level)]
		var choices := _sample(_candidates(rule),rule.choices,rng).duplicate(true)
		_token(s,"discover",{"offers":choices,"choice_rule":rule,
			"name":"人才搜寻" if e.get("shop_max",false) else "舰船遴选","desc":"选择一艘舰船加入手牌。"})
		return true
	var options := _candidates(e)
	if options.is_empty(): return false
	return _give_ship(s, _draw(options,rng).id)


# Equipment ownership is exclusive. Mounted and stored items are independent
# copies, never references into the read-only catalog or UI snapshot.
func _item(slot) -> Dictionary:
	var id := str(slot.get("id","")) if slot is Dictionary else str(slot)
	if id == DAMAGE_LINK.id: return DAMAGE_LINK
	if id == HIVE_WEB.id: return HIVE_WEB
	return Equipment.ITEMS.get(id,{})


func grant_quality_equipment(s: Dictionary, quality: int, rng: RandomNumberGenerator) -> Dictionary:
	return _grant_to_rack(quality,rng,s.get_or_add("armory",[]))


func _grant_to_rack(quality: int, rng: RandomNumberGenerator, rack: Array) -> Dictionary:
	if not _gear.has(quality): return {}
	var options: Array = _gear[quality]
	var item: Dictionary = options[rng.randi_range(0,options.size()-1)].duplicate(true)
	rack.append(item)
	return item


func grant_base_equipment(s: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	return grant_quality_equipment(s,1,rng)


static func auction_bonus(id: String) -> int:
	var base := Adapter.find_card(id)
	return ceili(0.15 * float(base.get("dmg_shield",0)))


func on_auction_end(s: Dictionary, rng: RandomNumberGenerator, paid: int = 0,
		won_lot: bool = true) -> Dictionary:
	record_auction_spend(s,paid,rng)
	if s.get("auction_reward_round",0) == s.round: return {}
	s.auction_reward_round = s.round
	# The auction caller owns the receipt on successful delivery. A generic
	# draw has no seat information and may belong to a different player.
	s.erase("auction_receipt")
	# The scene sends dividend-only receipts after publishing all winning hulls.
	_support_event(s,"auction",{"won_lot":won_lot},rng)
	if not won_lot: return {}
	return grant_base_equipment(s,rng)


func forge_options(base_id: String) -> Array[Dictionary]:
	var branches: Array[Dictionary] = []
	for item: Dictionary in Equipment.forge_options(base_id):
		branches.append(item.duplicate(true))
	return branches


func forge_equipment(s: Dictionary, armory_idx: int, target_id: String) -> Dictionary:
	var rack: Array = s.get("armory",[])
	if not _valid(rack,armory_idx): return _result(false,"装备不存在")
	var base := _item(rack[armory_idx])
	if target_id == base.get("id", "") or _item(target_id).is_empty() or target_id not in Equipment.FORGE_GRAPH.get(base.get("id",""),[]):
		return _result(false,"无法铸造成该装备")
	rack[armory_idx] = _item(target_id).duplicate(true)
	return {"ok":true,"reason":"","cost":0,"item":rack[armory_idx]}


func can_equip(unit: Dictionary, equip: Dictionary) -> Dictionary:
	var gear := _item(equip)
	if gear.is_empty(): return _result(false,"未知装备")
	var slots: Array = unit.get("equips",[])
	if unit.get("no_equipment",false): return _result(false,"此单位不可穿戴装备")
	if gear.id == HIVE_WEB.id and not is_motherhive(unit): return _result(false,"仅无人机母巢可穿戴")
	if gear.id == DAMAGE_LINK.id and is_motherhive(unit): return _result(false,"请选择其他舰船")
	if slots.size() >= EQUIP_CAP: return _result(false,"装备槽已满")
	if gear.unique and slots.any(func(x): return _item(x).get("id","") == gear.id):
		return _result(false,"唯一装备不可重复穿戴")
	match gear.restrict:
		"仅加达里","仅三分":
			if _faction(unit) != "加达里": return _result(false,"仅加达里舰船可穿戴")
		"仅1-3阶":
			if unit.get("tier",1) not in [1,2,3]: return _result(false,gear.restrict)
		"仅远程":
			var stats: Dictionary = _cards.get(unit.get("id",""),{})
			if unit.get("range",unit.get("range_cells",stats.get("range",1))) <= 1: return _result(false,gear.restrict)
	return _result(true)


func equipment_target_info(unit: Dictionary, item: Dictionary) -> Dictionary:
	var branches := Equipment.forge_options(str(item.get("id", "")))
	if branches.is_empty():
		var check := can_equip(unit, item)
		check.forge = false
		return check
	var blocked := {}
	var reason := ""
	for branch in branches:
		var check := can_equip(unit, branch)
		if not check.ok:
			blocked[branch.id] = check.reason
			reason = check.reason
	var valid := branches.size() - blocked.size()
	return {"ok":valid > 0, "forge":true, "blocked":blocked, "valid_count":valid,
		"total":branches.size(), "reason":reason if valid == 0 else ""}


func forge_and_equip(s: Dictionary, idx: int, target_id: String, target: int) -> Dictionary:
	var rack: Array = s.get("armory", [])
	var units := _board(s)
	if not _valid(rack, idx) or not _valid(units, target):
		return _result(false, "装备或目标不存在")
	var core: Dictionary = rack[idx]
	var check := can_equip(units[target], _item(target_id))
	if not check.ok:
		return check
	var forged := forge_equipment(s, idx, target_id)
	if not forged.ok:
		return forged
	if core.has("_hand_seq"):
		forged.item._hand_seq = core._hand_seq
	forged.item.card_kind = "equip"
	var mounted := equip_to_unit(s, idx, target)
	if not mounted.ok:
		rack[idx] = core
		return mounted
	return forged


func equip_to_unit(s: Dictionary, armory_idx: int, unit_idx: int) -> Dictionary:
	var rack: Array = s.get("armory",[])
	var units := _board(s)
	if not _valid(units,unit_idx) or not _valid(rack,armory_idx): return _result(false,"目标不存在")
	var check := can_equip(units[unit_idx],_item(rack[armory_idx]))
	if check.ok: units[unit_idx].get_or_add("equips",[]).append(rack.pop_at(armory_idx))
	return check


func unequip_from_unit(s: Dictionary, unit_idx: int, slot_idx: int) -> Dictionary:
	var units := _board(s)
	if not _valid(units,unit_idx): return _result(false,"舰船不存在")
	var slots: Array = units[unit_idx].get("equips",[])
	if not _valid(slots,slot_idx): return _result(false,"装备不存在")
	if _item(slots[slot_idx]).get("noRemove",false): return _result(false,"无法拆卸")
	s.get_or_add("armory",[]).append(slots.pop_at(slot_idx))
	return _result(true)


func merge_unit_equips(s: Dictionary, dst_unit: Dictionary, src_unit: Dictionary) -> void:
	if is_same(dst_unit,src_unit): return
	for slot in src_unit.get("equips",[]):
		if can_equip(dst_unit,_item(slot)).ok:
			dst_unit.get_or_add("equips",[]).append(slot)
		else:
			s.get_or_add("armory",[]).append(slot)
	src_unit.equips = []


func _copies(u: Dictionary) -> int:
	return maxi(0,u.get("copies",u.get("pool_copies",u.get("merged_copies",1))))


func pool_backed_copies(u: Dictionary) -> int:
	return maxi(0, _copies(u) - maxi(0, int(u.get("extra_copies", 0))))


func on_unit_salvaged(s: Dictionary, unit: Dictionary) -> int:
	if is_motherhive(unit) and not s.get("eliminated", false): return 0
	for slot in unit.get("equips",[]): s.get_or_add("armory",[]).append(slot)
	unit.equips = []
	var backed := pool_backed_copies(unit)
	var returned := return_to_pool(unit.get("id",""),backed) if backed > 0 else 0
	unit.copies = 0
	unit.erase("extra_copies")
	return returned


func on_seat_eliminated(s: Dictionary, survivors: Array = []) -> void:
	if s.get("eliminated",false): return
	s.eliminated = true
	for group in [_board(s),s.get("hand",[])]:
		for u in group: on_unit_salvaged(s,u)
		group.clear()
	for other in survivors:
		if other.get("eliminated",false): continue
		_support_event(other,"elimination",{"eliminated":s.seat})


func _mounted_items(u: Dictionary) -> Array[Dictionary]:
	var seen: Dictionary = u.duplicate()
	var items: Array[Dictionary] = []
	seen.equips = items
	for slot: Variant in u.get("equips",[]):
		var item: Dictionary = _item(slot)
		if can_equip(seen,item).ok:
			items.append(item)
	return items


func _mounted(u: Dictionary) -> Array:
	var result: Array = []
	for item: Dictionary in _mounted_items(u):
		# The web occupies a slot, but only CommanderSkills fires its pulse.
		if item.id != HIVE_WEB.id: result.append(item.params)
	return result


func _sum_mods(data: Dictionary, p: Dictionary, keys: Array) -> void:
	for key in keys:
		if p.has(key): data[key] = data.get(key,0.) + p[key]


## Numeric preview in the adapter's units (ratios, points and seconds).
## The live simulator applies equipment itself. Never reapply this preview.
func compute_unit_equip_bonuses(unit: Dictionary, all_units: Array) -> Dictionary:
	var mods := {"hp_pct":0., "armor_flat":0., "shield_flat":0., "atk_speed":0.,
		"shield_dmg_flat":0., "shield_dmg_pct":0., "armor_dmg_flat":0., "cap_regen":0., "cap_delta":0.,
		"damage":0., "aura_guard":0., "start_shield":0., "temp_level":0}
	var level := Adapter.effective_level(unit)
	var allies := all_units.filter(func(a): return a.get("team",0)==unit.get("team",0))
	if not allies.any(func(a): return is_same(a,unit)): allies.append(unit)
	var members := 0
	for ally in allies:
		if _faction(ally) == _faction(unit): members += 1
		var d := (_cell(ally)-_cell(unit)).abs()
		var near := is_same(ally,unit) or d.x+d.y == 1
		for p in _mounted(ally):
			if p.has("faction_hp_pct") and _faction(ally) == _faction(unit): mods.hp_pct += p.faction_hp_pct
			if p.has("level_per_link"): _count(mods,"links")
			if not near: continue
			if p.has("aura_temp_shield"): mods.start_shield = maxf(mods.start_shield,p.aura_temp_shield*(p.self_mult if is_same(ally,unit) else 1))
			if p.has("aura_cap_regen"): mods.cap_regen += p.aura_cap_regen
			if p.has("aura_heal"): mods.aura_heal = p.aura_heal
	for p in _mounted(unit):
		_sum_mods(mods,p,["hp_pct","armor_flat","shield_flat","damage","cap_delta","cap_init","cap_regen",
			"atk_speed","crit_rate","lifesteal","recovery","armor_dmg_flat","shield_dmg_flat","armor_dmg_pct",
			"shield_dmg_pct","move_speed","penetration","bypass_shield_ratio","start_hp_loss","shield_lifesteal","armor_lifesteal"])
		for key in ["fixed_speed","speed_limit","max_hit_ratio","fatal_cloak_sec","slow_immune","debuff_immune","royalty"]:
			if p.has(key): mods[key] = p[key]
		if p.has("battle_start_shield"): mods.start_shield += p.battle_start_shield*level
		if p.has("level_per_link"): mods.temp_level += mods.links*p.level_per_link
		if p.has("split_heal"): mods.split_heal = p.split_heal/members
		if p.has("above_armor") and unit.get("salvage_armor",0) > p.above_armor: mods.hp_pct += p.bonus_hp
		if p.has("speed_and_damage_per_level"):
			var bonus := minf(p.limit,level*p.speed_and_damage_per_level)
			mods.damage += bonus
			mods.atk_speed += bonus
		if p.has("lateral_shield_share"):
			for ally in allies:
				var d := (_cell(ally)-_cell(unit)).abs()
				if d.x != 0 or d.y != 1: continue
				var attack := {"shield_dmg_flat":0.,"shield_dmg_pct":0.}
				for gear in _mounted(ally): _sum_mods(attack,gear,["shield_dmg_flat","shield_dmg_pct"])
				var base := float(ally.get("shield_dmg",ally.get("atk",0)))
				base *= 1.+.05*(Adapter.effective_level(ally)-1)
				base += attack.shield_dmg_flat + ally.get("perm_shield_dmg",0) + ally.get("temp_shield_dmg",0)
				mods.shield_dmg_flat += base * (1.+attack.shield_dmg_pct) * p.lateral_shield_share
	mods.armor_flat += unit.get("salvage_armor",0)
	for p in _mounted(unit):
		if p.has("opening_shield_flat"):
			var power := float(unit.get("dmg_shield", unit.get("atk", 0))) * (1. + .05 * (level-1))
			power += mods.shield_dmg_flat + unit.get("perm_shield_dmg",0) + unit.get("temp_shield_dmg",0)
			mods.start_shield += p.opening_shield_flat + p.opening_shield_ratio * power * (1. + float(mods.get("shield_dmg_pct", 0.)))
	mods.start_shield *= 1.+float(mods.get("recovery",0.))
	return mods


func _ui_item(slot: Variant) -> Dictionary:
	var item := _item(slot).duplicate(true)
	if slot is Dictionary:
		for field: String in ["name", "desc", "summary", "tag", "sage_guard"]:
			if slot.has(field):
				item[field] = slot[field]
		if CardMeta.is_sage_guard(item):
			item.merge(CardMeta.SAGE_GUARD_COPY, true)
	return item


func build_ui_snapshot(s: Dictionary) -> Dictionary:
	_support_event(s,"sync",{})
	var supports: Array = s.get("supports",[]).duplicate(true)
	for card in supports: card.telemetry = SUPPORT_FX.telemetry(s,card.id)
	var queue: Array = s.get("pending_support_drafts",[])
	var draft := {"offers":[], "quality":0, "refresh_left":s.get("support_refresh_left",1),
		"queued_count":queue.size()}
	if not queue.is_empty(): draft.merge(queue.front().duplicate(true),true)
	var rack := []
	for slot in s.get("armory",[]):
		var item := _ui_item(slot)
		item.forge_branches = forge_options(item.get("id",""))
		rack.append(item)
	var units := []
	for u in _board(s):
		var base: Dictionary = _cards.get(u.id,{})
		units.append({"id":u.id,"name":u.get("name",base.get("name",u.id)),
			"t2_name":u.get("t2_name",base.get("t2_name","")), "t2":u.get("t2",false),
			"level":u.get("level",1),"temp_level":u.get("temp_level",0),"equip_cap":0 if u.get("no_equipment",false) else EQUIP_CAP,
			"equips":u.get("equips",[]).map(_ui_item),
			"tier":u.get("tier",1),"faction_cn":_faction(u),"cell":_cell(u)})
	return {"supports":supports,"pending_draft":draft,
		"amarr_royalty":s.get("amarr_royalty",0),"tactics":s.get("tactics",[]).duplicate(true),
		"armory":rack,"deployed_units":units}


# Only the level transition creates drafts. Reserve queued IDs as well as
# owned IDs, so a refresh cannot collide with a later pick of the same colour.
# A treasure chest can fill a slot before the last level-up. Reserve slots
# for drafts already shown so they can always be resolved.
func has_support_slot(s: Dictionary) -> bool:
	return s.get("supports", []).size() + s.get("pending_support_drafts", []).size() < SUPPORT_FX.SUPPORT_CAP


func _offers(s: Dictionary, quality: int, rng: RandomNumberGenerator) -> Array:
	var unavailable := {}
	for c in s.get("supports",[]): unavailable[c.id] = true
	for draft in s.get("pending_support_drafts",[]):
		for c in draft.offers: unavailable[c.id] = true
	var unlocked_pool: Array = _playable[quality]
	if unlock_all_cards:
		unlocked_pool = []
		for q in _playable:
			unlocked_pool.append_array(_playable[q])
	var candidates: Array = unlocked_pool.filter(func(c):
		return not unavailable.has(c.id) and SUPPORT_FX.RULES.has(c.id) and not SUPPORT_FX.Table.is_disabled(c))
	return _sample(candidates,3,rng).duplicate(true)


func on_level_up(s: Dictionary, new_level: int, rng: RandomNumberGenerator) -> int:
	var last := int(s.get("drafted_through",1))
	if new_level <= last or new_level > 6: return 0
	var queue: Array = s.get_or_add("pending_support_drafts",[])
	s.get_or_add("support_refresh_left",1)
	for level in range(last+1,new_level+1):
		s.level = level
		s.drafted_through = level
		var quality: int = SUPPORT_QUALITY[level]
		if has_support_slot(s):
			var choices := _offers(s,quality,rng)
			queue.append({"level":level,"quality":quality,"offers":choices})
		var before: int = s.tactics.size()
		SUPPORT_FX.on_tier_upgraded(self,s.seat,level,{"seat":s,"rng":rng})
		for effect: Dictionary in _effects(s,"commander_level"):
			if effect.get("reward",{}).get("shop_max",false):
				_ensure_search(s,effect.reward,effect.id,before)
		if level == 6 and not s.has("kit") and _hive(s):
			_legacy_split(s, _find_motherhive(s))
		_milestones(s,rng)
	return new_level-last


func refresh_support_draft(s: Dictionary, rng: RandomNumberGenerator) -> bool:
	var queue: Array = s.get("pending_support_drafts",[])
	if queue.is_empty() or s.get("support_refresh_left",1) <= 0: return false
	var choices := _offers(s,queue[0].quality,rng)
	if choices.size() != 3: return false
	queue[0].offers = choices
	s.support_refresh_left = 0
	return true


func pick_support_offer(s: Dictionary, offer_idx: int, rng: RandomNumberGenerator) -> Dictionary:
	var queue: Array = s.get("pending_support_drafts",[])
	if queue.is_empty() or not _valid(queue[0].offers,offer_idx): return {}
	var offer: Dictionary = queue[0].offers[offer_idx]
	if not apply_support(s,offer,rng): return {}
	queue.pop_front()
	return offer


func auto_resolve_pending_drafts(s: Dictionary, rng: RandomNumberGenerator) -> void:
	while not s.get("pending_support_drafts",[]).is_empty():
		if pick_support_offer(s,0,rng).is_empty(): break


func ai_level_up_draft(s: Dictionary, new_level: int, rng: RandomNumberGenerator) -> void:
	on_level_up(s,new_level,rng)
	while not s.get("pending_support_drafts",[]).is_empty():
		var offers: Array = s.pending_support_drafts[0].offers
		if pick_support_offer(s,rng.randi_range(0,offers.size()-1),rng).is_empty(): break
	# Resolve playable resources on AI seats too. Preserve targeted cards
	# until there is a compatible ship, and save the remaining vouchers.
	for idx in range(s.get("tactics",[]).size()-1,-1,-1):
		var token: Dictionary = s.tactics[idx]
		if token.target_mode in ["ally_ship","cell"]:
			for i in _board(s).size():
				if use_tactic(s,idx,i,rng,0).ok: break
		else:
			use_tactic(s,idx,-1,rng,0)
	for idx in range(s.get("armory",[]).size()-1,-1,-1):
		var options := forge_options(s.armory[idx].id)
		if not options.is_empty(): forge_equipment(s,idx,options[rng.randi_range(0, options.size()-1)].id)
		for i in _board(s).size():
			if equip_to_unit(s,idx,i).ok: break


func _token(s: Dictionary, id: String, data := {}) -> void:
	var token: Dictionary = Tokens.find(id).duplicate(true)
	if id in ["temp_armor_plate","temp_armor_plate_adv"]:
		token = Keywords.make_tactic(id)
	if token.is_empty():
		token = {"id":id,"name":id,"category":"support_token","target_mode":"none","cost":0,"desc":""}
	token.merge(data,true)
	if id == "discover" and not token.has("choice_rule"):
		# Linked 舰船搜寻 rewards use the shop ceiling at issue, not redemption.
		token.choice_rule = {"tiers":[mini(5,s.level)],"choices":3}
	if id in CORE_IDS and not _has(s,"core_legacy"):
		token.expires = int(s.round) + int(s.get("combat_prepared",false))
	elif str(token.get("category","")) == "strategy" and not token.has("expires"):
		token.expires = int(s.round)
	if id == "target_cell": token.name = "站这别动"
	var ctx := _support_event(s,"token",{"token":token})
	if not ctx.get("skip",false): s.get_or_add("tactics",[]).append(ctx.token)


func _vouchers(s: Dictionary, count: int, tiers: Array) -> void:
	var label := str(tiers.front()) if tiers.size() == 1 else "%d–%d" % [tiers.front(),tiers.back()]
	for i in count:
		_token(s,"voucher",{"name":label+"阶兑换券","tiers":tiers,"desc":"获得一艘随机%s阶舰船。" % label})


func _grant_effect(s: Dictionary, rng: RandomNumberGenerator, tier: int) -> bool:
	return EFFECT_CARDS.grant_high(self, s, rng, tier, tier) == 1


func _strategy(s: Dictionary, rng: RandomNumberGenerator, advanced: bool, tier: int = 0) -> void:
	var choices := ["ship_upgrade","cap_mgmt","ship_select","temp_armor_plate"]
	var id: String = choices[rng.randi_range(0,choices.size()-1)] + ("_adv" if advanced else "")
	_token(s,id,{"tier":tier} if tier > 0 else {})


func _target_token(s: Dictionary, e: Dictionary, label: String, description: String) -> void:
	for i in e.get("uses",1):
		_token(s,"target_ship",{"name":label,"target_mode":"ally_ship","effect":e.duplicate(true),"desc":description})


func _reward(s: Dictionary, e: Dictionary, rng: RandomNumberGenerator) -> void:
	_count(s,"coins",e.get("coins",0))
	_heal(s,e.get("hp",0))
	_count(s,"capacity_bonus",e.get("capacity",0))
	if e.has("token"):
		for i in e.get("count",1):
			if e.token == "copy_fleet":
				_token(s,e.token,{"name":"舰体镜像","desc":"获得场上舰船各一张。"})
			else: _token(s,e.token)
	if e.has("equip"): s.get_or_add("armory",[]).append(_item(e.equip).duplicate(true))
	if e.has("vouchers"): _vouchers(s,e.vouchers,e.tiers)
	if e.has("ship_id"): _give_copy(s,e.ship_id)
	for i in e.get("ships",0): _reinforce(s,e,rng)
	if e.has("strategy"): _strategy(s,rng,true)
	if e.has("effect_high"): EFFECT_CARDS.grant_high(self, s, rng, 4, 5, maxi(1, int(e.effect_high)))
	if e.kind == "target_ship": _target_token(s,e,"赌运气","随机消耗1–5能量，指定舰船提升5–20级。")


# The linked search issuer can return early on an empty tier. Account only
# for this grant, so a previous unredeemed search never replaces a new one.
func _ensure_search(s: Dictionary, rule: Dictionary, support_id: String, before: int) -> void:
	var due: int = rule.ships
	for i in range(before,s.tactics.size()):
		var token: Dictionary = s.tactics[i]
		if token.id != "discover" or token.get("support_id",support_id) != support_id: continue
		token.get_or_add("support_id",support_id)
		due -= 1
	if due <= 0: return
	var row: Dictionary = SUPPORT_FX.Table.SUBCARDS["sp_auto_651004"]
	for i in due:
		_token(s,"discover",{"name":row.name,"desc":row.desc,"support_id":support_id,
			"offers":[],"choice_rule":{"tiers":[mini(5,s.level)],"choices":rule.choices}})


## Apply a catalog entry from a draft or scripted reward. Resolve by ID since
## silver and gold 强者恒强 have the same display name but different rules.
func apply_support(s: Dictionary, offer: Dictionary, rng: RandomNumberGenerator) -> bool:
	if SUPPORT_FX.Table.is_disabled(offer): return false
	var before: int = s.tactics.size()
	if not SUPPORT_FX.on_pick(self,s.seat,offer.get("id",""),{"seat":s,"rng":rng}).ok: return false
	var e: Dictionary = s.supports.back().effect
	if e.get("shop_max",false): _ensure_search(s,e,e.id,before)
	return true


func _steal_token(s: Dictionary, amount: int) -> void:
	_token(s,"steal",{"name":"天授","target_mode":"ally_ship","amount":amount,
		"expires":s.round,"desc":"指定一艘舰船，至多偷取艾玛皇权%d级。" % amount})


func _gain_level(s: Dictionary, u: Dictionary, amount: int, rng: RandomNumberGenerator) -> void:
	if amount <= 0: return
	u.level = int(u.get("level",1)) + amount
	_support_event(s,"level",{"u":u,"amount":amount},rng)
	_milestones(s,rng)


func _milestones(s: Dictionary, rng: RandomNumberGenerator) -> void:
	var levels := 0
	for u in _board(s):
		levels += int(u.get("level",1))
	_support_event(s,"milestone",{"levels":levels},rng)
	if not s.has("kit") and _queen(s):
		for n in [50,150,375]:
			if levels >= n and n not in s.get_or_add("honours",[]):
				s.honours.append(n)
				_edict(s)


func _target_effect(s: Dictionary, u: Dictionary, e: Dictionary, rng: RandomNumberGenerator) -> bool:
	if e.has("faction") and e.faction != _faction(u): return false
	if e.has("level"):
		_gain_level(s,u,e.level,rng)
		if e.has("after_rounds"):
			u.get_or_add("delayed_levels",[]).append({"round":s.round+e.after_rounds,"level":e.extra_level})
	elif e.has("copies"): return _give_ship(s,u.id)
	elif e.has("level_range"):
		if not spend(s,rng.randi_range(e.cost_range[0],e.cost_range[1])): return false
		_gain_level(s,u,rng.randi_range(e.level_range[0],e.level_range[1]),rng)
	elif e.has("grant_same_faction"):
		var rule := {"faction":_faction(u)}
		if e.has("tier_add"):
			rule.tiers = []
			for add in e.tier_add:
				if u.tier+add<=e.tier_cap: rule.tiers.append(u.tier+add)
			if rule.tiers.is_empty(): return false
		if _available_prints(rule) < e.grant_same_faction: return false
		for i in e.grant_same_faction: _reinforce(s,rule,rng)
	elif e.has("matching_equips"):
		var compatible := u.duplicate()
		compatible.equips = []
		var choices: Array = _gear[e.quality].filter(func(x): return can_equip(compatible,x).ok)
		if choices.size() < e.choices: return false
		for i in e.matching_equips:
			_token(s,"treasure_box",{"name":"装备自适应","desc":"选择一件基础装备。",
				"offers":_sample(choices,e.choices,rng).duplicate(true),"support_id":e.id})
	elif e.has("match_nearest_faction_level"):
		var nearby := _board(s).filter(func(a): return not is_same(a,u) and _faction(a)==e.faction)
		if nearby.is_empty(): return false
		nearby.sort_custom(func(a,b): return _cell(a).distance_squared_to(_cell(u)) < _cell(b).distance_squared_to(_cell(u)))
		u.level = nearby.front().get("level",1)
		_milestones(s,rng)
	else: return false
	return true


func _deploy_reward(s: Dictionary, e: Dictionary, rng: RandomNumberGenerator) -> bool:
	var units := _board(s)
	if units.size() >= board_capacity(s) or s.get("deploy_locked",false): return false
	var ids := units.filter(func(u): return not u.get("summon",false)).map(func(u): return u.id)
	var options := _candidates({"tiers":[e.tier]}).filter(func(c): return c.id not in ids)
	if options.is_empty(): return false
	var u := _fresh(_draw(options,rng).id)
	if not take_from_pool(u.id): return false
	if e.has("level_per_commander"):
		u.level = s.level*e.level_per_commander
		u.tech_progress = e.progress
		u.star_round = s.round
	for row in range(7,11):
		for col in [5,4,6,3,7,2,8,1,9,0,10]:
			var cell := Vector2i(row,col)
			if units.any(func(a): return _cell(a)==cell): continue
			u.cell = cell
			units.append(u)
			_settle_deployment(s,u,rng,true)
			return true
	return_to_pool(u.id)
	return false


## Use shop stock first. When a reward exceeds stock, track the extra
## copies through merges so selling them cannot refill another seat's prints.
func _draw_copy(id: String) -> Dictionary:
	var card := _fresh(id)
	if not take_from_pool(id): card.extra_copies = 1
	return card


func _give_copy(s: Dictionary, id: String, mirror_copy := false) -> bool:
	if not _cards.has(id): return false
	var card := _draw_copy(id)
	if mirror_copy: card._mirror_copy = true
	s.get_or_add("hand",[]).append(card)
	return true


## 手动打出一张正常舰船牌时，把手里未复制的【复制】全部变成该舰船的
## 数据复制形态；打出一张复制舰船牌时，其余复制牌全部回到未复制形态。
func on_manual_ship_played(s: Dictionary, card: Dictionary, auto_deployed := false) -> void:
	if auto_deployed or card.is_empty() or not s.has("kit"):
		return
	if bool(card.get("_mirror_consumed", false)):
		return
	if bool(card.get("_mirror_copy", false)):
		card["_mirror_consumed"] = true
		_reset_mirror_cards(s)
		return
	if not Tokens.is_copy_candidate(card):
		return
	Tokens.remember_ship(s.kit, card, false)
	_bind_copy_cards(s, str(card.get("id", "")))


func _bind_copy_cards(s: Dictionary, ship_id: String) -> void:
	var tactics: Array = s.get("tactics", [])
	if tactics.is_empty() or not _cards.has(ship_id):
		return
	for i in range(tactics.size() - 1, -1, -1):
		var token: Dictionary = tactics[i]
		if str(token.get("id", "")) != COPY_CARD_ID:
			continue
		tactics.remove_at(i)
		var card: Dictionary = _draw_copy(ship_id)
		card["_mirror_copy"] = true
		card["_mirror_consumed"] = false
		var seq: int = int(token.get("_hand_seq", 0))
		if seq > 0:
			card["_hand_seq"] = seq
		s.get_or_add("hand", []).append(card)


func _reset_mirror_cards(s: Dictionary) -> void:
	var hand: Array = s.get("hand", [])
	var tactics: Array = s.get_or_add("tactics", [])
	for i in range(hand.size() - 1, -1, -1):
		var item: Variant = hand[i]
		if not item is Dictionary:
			continue
		var card: Dictionary = item
		if not bool(card.get("_mirror_copy", false)) or bool(card.get("_mirror_consumed", false)):
			continue
		hand.remove_at(i)
		var backed: int = pool_backed_copies(card)
		if backed > 0:
			return_to_pool(str(card.get("id", "")), backed)
		var token: Dictionary = Tokens.find(COPY_CARD_ID).duplicate(true)
		if card.has("_hand_seq"):
			token["_hand_seq"] = card["_hand_seq"]
		tactics.append(token)



func deliver_commander_rewards(s: Dictionary) -> void:
	# The player scene syncs rewards after its indexed merge listeners and
	# surge animation, immediately before publishing the new hand.
	finish_t2_return(s)
	# The player scene clears settlement again after finishing a merge.
	# Restore the inherited rank's payment before publishing the hand.
	if s.has("_settled_merge_return"):
		var returned: Dictionary = s["_settled_merge_return"]
		returned["_entry_settled"] = true
		s.erase("_settled_merge_return")
	var kit: Dictionary = s.kit
	for id in kit.tokens: _token(s, id)
	kit.tokens.clear()
	for id in kit.copies_due: _give_copy(s, id)
	kit.copies_due.clear()


func _commander_copy(s: Dictionary, id: String, rng: RandomNumberGenerator, target: Dictionary = {}) -> bool:
	if not s.has("kit"): return false
	var kit: Dictionary = s.kit
	var selected := Tokens.mirror_target(kit) if id == "copy_ship" else ""
	if id == "copy_ship" and selected.is_empty(): return false
	if id == "invest_genius" and not target.is_empty():
		if target.get("summon",false) or not _cards.has(target.get("id","")): return false
		selected = target.id
	if not _cards.has(selected):
		var fleet := _board(s).filter(func(a): return _cards.has(a.id) and not a.get("summon",false))
		if fleet.is_empty(): return false
		if id == "small_invest":
			selected = fleet[rng.randi_range(0,fleet.size()-1)].id
		else:
			fleet.sort_custom(func(a,b): return a.get("level",1) > b.get("level",1))
			selected = fleet[0].id
	for i in (4 if id == "invest_genius" else 1): _give_copy(s, selected, id == "copy_ship")
	if id != "invest_genius": _count(kit,"uses")
	return true


# Keep valid slots and sample replacements without reserving prints. A thin
# pool can leave fewer options, including zero, without losing the token.
func _choice_options(token: Dictionary, rng: RandomNumberGenerator) -> Array:
	if token.id in ["protocol","reign"]: return token.get("choices",[])
	var offers: Array = token.get("offers",[])
	var rule: Dictionary
	match token.id:
		"ship_select_adv": rule = token.effect
		"headhunter":
			var e: Dictionary = SUPPORT_FX.RULES["sp_auto_614001"]
			rule = {"tiers":[e.tier],"choices":e.choices,"copies":e.copies}
		"discover":
			if not token.has("choice_rule"): return offers
			rule = token.choice_rule
		_: return offers
	var copies: int = rule.get("copies",1)
	var count: int = rule.get("choices",3)
	var keep := {}
	for offer: Dictionary in offers:
		if pool.get(offer.id,0) >= copies: keep[offer.id] = true
	if keep.size() == count: return offers
	var available := _candidates(rule).filter(func(card):
		return not keep.has(card.id) and pool[card.id] >= copies)
	var replacements := _sample(available,count-keep.size(),rng).duplicate(true)
	var refreshed := []
	for offer: Dictionary in offers:
		if keep.has(offer.id): refreshed.append(offer)
		elif not replacements.is_empty(): refreshed.append(replacements.pop_front())
	refreshed.append_array(replacements)
	token.offers = refreshed
	return refreshed


func tactic_choices(s: Dictionary, tactic_idx: int, rng: RandomNumberGenerator) -> Array:
	_support_event(s,"sync",{},rng)
	if not _valid(s.get("tactics",[]),tactic_idx): return []
	var token: Dictionary = s.tactics[tactic_idx]
	if token.get("spec", {}).get("kind") == "faction_offers_target":
		var preview: Dictionary = _faction_previews.get(s.seat, {})
		if is_same(preview.get("token"), token) and preview.round == s.round:
			return preview.options.duplicate(true)
		return []
	return _choice_options(token,rng).duplicate(true)


func use_tactic(s: Dictionary, tactic_idx: int, unit_idx: int, rng: RandomNumberGenerator,
		choice_idx: int = -1, target_cell: Vector2i = Vector2i(-1,-1)) -> Dictionary:
	_support_event(s,"sync",{},rng)
	var tactics: Array = s.get("tactics",[])
	if not _valid(tactics,tactic_idx): return _result(false,"策略牌不存在")
	var token: Dictionary = tactics[tactic_idx]
	# Kit cards share IDs with legacy edict/protocol tokens. Only the kit
	# dispatcher can validate their charges, cost and protocol branch.
	if token.has("commander_id"): return _result(false,"请从手牌使用指挥官卡牌")
	if token.id == COPY_CARD_ID:
		return _result(false,"先手动打出一张舰船牌，复制牌会自动变形")
	var units := _board(s)
	var u: Dictionary = units[unit_idx] if _valid(units,unit_idx) else {}
	if token.id in ["target_cell","spring","rift"]:
		if target_cell == Vector2i(-1,-1):
			if u.is_empty(): return _result(false,"请选择阵位")
			target_cell = _cell(u)
		elif target_cell.x < EveBoard.own_zone_row0() or target_cell.x >= EveBoard.ROWS \
				or target_cell.y < 0 or target_cell.y >= EveBoard.COLS:
			return _result(false,"请选择我方阵位")
		# Never pass the occupant of a selected cell to ship-target listeners.
		u = {}
	elif token.id == "invest_genius":
		if unit_idx != -1 and u.is_empty(): return _result(false,"请选择舰船")
	elif token.target_mode != "ally_ship":
		u = {}
	elif u.is_empty():
		return _result(false,"请选择舰船")
	if token.id in ["discover","auction_replay","treasure_box","headhunter","reign","protocol","ship_select_adv"]:
		var previous: Array = token.get("offers",[])
		var choices := _choice_options(token,rng)
		if choices.is_empty(): return _result(false,"暂无可选奖励")
		# Never redeem a replacement under the index of a stale click.
		var changed: bool = _valid(previous,choice_idx) and (not _valid(choices,choice_idx) \
			or previous[choice_idx] != choices[choice_idx])
		if choice_idx == -1 or changed:
			return {"ok":false,"reason":"请选择奖励","needs_choice":true,"choices":choices.duplicate(true)}
		if not _valid(choices,choice_idx): return _result(false,"选项不存在")
	elif choice_idx == -1 and token.get("spec", {}).get("kind") != "faction_offers_target":
		choice_idx = 0
	if token.id == "cash_out" and is_motherhive(u): return _result(false, HIVE_SALE_REASON)
	var e: Dictionary = token.get("effect",{})
	if e.has("faction") and token.target_mode == "ally_ship" and _faction(u) != e.faction:
		return _result(false,"势力不符")
	# #116 can replace the target in place before #152 receives the play.
	if not u.is_empty():
		s["_last_target_pre_faction"] = _faction(u)
	var outcome := _apply_tactic_effect(s,token,u,rng,choice_idx,target_cell)
	if outcome.get("defer_consume", false):
		s.erase("_last_target_pre_faction")
		return outcome
	var strategy := false
	var played := 0
	if outcome.ok:
		strategy = token.get("original_category",token.category) == "strategy"
		if strategy: _count(s,"strategies")
		played = int(s.get("tactics_this_round",0))
		SUPPORT_FX.on_tactic_played(self,s.seat,token.id,u,{"seat":s,"rng":rng,"token":token,"choice":choice_idx,"cell":target_cell})
	s.erase("_last_target_pre_faction")
	if not outcome.ok: return outcome
	# 复现 may have already published this cast. A later discover selection
	# must not count as a second strategy play.
	if s.get("tactics_this_round",0) == played and (strategy or token.get("is_effect_card", false) or token.id in ["accel_upgrade","clone_time","equip_box","five_ships"]):
		Keywords._ensure(s)
		s.tactics_this_round += 1
		Keywords._resonate(s,"谐波",{"target":unit_idx if not u.is_empty() else -1,"strategy":strategy,"core":false})
	if token.get("uses",1) <= 1: tactics.remove_at(tactic_idx)
	else: token.uses -= 1
	return outcome


func _apply_tactic_effect(s: Dictionary, token: Dictionary, u: Dictionary, rng: RandomNumberGenerator,
		choice_idx: int, target_cell: Vector2i) -> Dictionary:
	if token.get("is_effect_card", false):
		return EFFECT_CARDS.apply_effect(self, s, token, u, rng, choice_idx)
	var units := _board(s)
	var e: Dictionary = token.get("effect",{})
	var ok := true
	var custom := _support_event(s,"use",{"token":token,"u":u,"choice":choice_idx,"cell":target_cell},rng)
	if custom.has("ok"):
		ok = custom.ok
	else:
		match token.id:
			"small_invest","invest_genius": ok = _commander_copy(s,token.id,rng,u)
			"accel_upgrade","ship_upgrade","ship_upgrade_adv","core","core_adv": _gain_level(s,u,e.level,rng)
			"uprising": _gain_level(s,u,2,rng)
			"clone_time": ok = not u.get("summon",false) and u.tier in e.tiers and _give_copy(s,u.id)
			"equip_box": grant_base_equipment(s,rng)
			"five_ships":
				if _available_prints({}) < 5: return _result(false,"可用舰船不足")
				for i in 5: _reinforce(s,{},rng)
			"voucher": ok = _reinforce(s,token,rng)
			"discover","ship_select_adv":
				ok = _give_ship(s,token.offers[choice_idx].id)
			"ship_select": ok = _reinforce(s,e,rng)
			"treasure_box":
				if token.get("support_id","") != "sp_auto_634015": return _result(false,"装备选择无效")
				s.armory.append(token.offers[choice_idx].duplicate(true))
			"cap_mgmt","cap_mgmt_adv":
				var times := _count(s,token.id)
				# Same shared target total as Keywords._cast. Mixed casts
				# cannot exceed -40, and basic casts cannot undo advanced ones.
				var current := int(u.get("temp_cap_delta",0))
				u.temp_cap_delta = mini(current,maxi(int(e.limit),current + int(e.step)*times))
			"temp_armor_plate","temp_armor_plate_adv":
				var targets := Keywords._indices(s,e.faction)
				for i in targets:
					_count(units[i],"temp_armor",e.base+e.per_strategy*(s.get("strategies",0)+1))
				Keywords._levels(s,targets,e.get("temp_level",2 if token.id.ends_with("_adv") else 1),true)
			"predict":
				if s.has("prediction"): return _result(false,"本轮已有预言")
				s.prediction = token.win
			"buy_capacity":
				if not spend(s,e.cost): return _result(false,"能量不足")
				_count(s,"capacity_bonus",e.capacity)
			"target_ship": ok = _target_effect(s,u,e,rng)
			"target_cell":
				e.cell = target_cell
				e.start = s.round
			"warp": ok = _deploy_reward(s,{"tier":1},rng)
			"deploy_missing": ok = _deploy_reward(s,e,rng)
			"copy_fleet":
				ok = false
				for a in units:
					if not a.get("summon",false) and _give_copy(s,a.id): ok = true
			"steal":
				var amount := mini(token.amount,s.get("amarr_royalty",0))
				if amount <= 0: return _result(false,"皇权等级不足")
				s.amarr_royalty -= amount
				_gain_level(s,u,amount,rng)
			"edict":
				if units.is_empty(): return _result(false,"暂无舰船")
				for a in _sample(units,4,rng): _ennoble(s,a,rng)
			"protocol": ok = _protocol(s,choice_idx)
			"split":
				if is_motherhive(u): return _result(false,"请选择其他舰船")
				u.split = true
			"exchange":
				if u.id != token.unit_id or u.get("energy",0) < 3: return _result(false,"能量不足")
				var tier := clampi(token.get("tier",s.level),1,5)
				if not _grant_effect(s,rng,tier): return _result(false,"暂无可用效应牌")
				u.energy -= 3
			_: ok = false
	if not ok: return _result(false,"当前目标或资源不满足条件")
	return _result(true)


func _set_promotion_metadata(u: Dictionary) -> void:
	u.tech_progress = 3
	var design := SkillMeta.design(u.id)
	u.tech_upgraded = true
	u.break_type = design.get("break_type","T2")
	u.t2_name = str(design.get("t2_name","")).strip_edges()
	u.t2 = u.break_type != "REFIT"
	u.elite = u.t2
	u.kw_effects = design.get("t2_kw" if u.t2 else "kw_effects",{})


func _progress(s: Dictionary, u: Dictionary, amount := 1, defer_return := false,
		inherited_upgrade := false) -> void:
	if is_motherhive(u) or u.get("summon",false) or u.get("tech_upgraded",false): return
	u.tech_progress = 3 if inherited_upgrade else mini(3,u.get("tech_progress",0)+amount)
	# 科技升级需要 3 次合流进度（同名 4 艘；若已有支援/定时进度则至少要有 3 艘同名）；
	# 已升 T2 卡的继承突破除外，两艘合流或额外进度不触发回手。
	if u.tech_progress < 3 or (not inherited_upgrade and _copies(u) < 3): return
	_set_promotion_metadata(u)
	# A promoted source already includes the REFIT bonus in its level.
	if not u.t2 and not inherited_upgrade:
		u.level += 40
	# Bound keyword listeners address the board by its pre-combat indices.
	if defer_return or s.has("_live"):
		var pending: Array = s.get_or_add("pending_t2_returns",[])
		if not pending.any(func(card): return is_same(card,u)): pending.append(u)
	else:
		_finish_promotion(s,u,_board(s))


# Move the actual card, including equipment, permanent stats and any non-pool
# copies. This is neither a new draw nor a sale, even when the hand is full.
func finish_t2_return(s: Dictionary) -> bool:
	if s.has("_live"): return false
	var pending: Array = s.get("pending_t2_returns",[])
	if pending.is_empty(): return false
	s.erase("pending_t2_returns")
	# Event indices refer to the fleet before any of these cards moved.
	var staged := _board(s).duplicate()
	var returned := false
	for u: Dictionary in pending:
		if _finish_promotion(s,u,staged): returned = true
	return returned


func _finish_promotion(s: Dictionary, u: Dictionary, staged: Array) -> bool:
	var units := _board(s)
	var current := units.find_custom(func(card): return is_same(card,u))
	var index := current if is_same(staged,units) else staged.find_custom(func(card): return is_same(card,u))
	if current >= 0:
		units.remove_at(current)
		u.erase("_hand_seq")
		if u.erase("_inherited_entry_settled"):
			u["_entry_settled"] = true
		else:
			u.erase("_entry_settled")
		s.get_or_add("hand",[]).append(u)
	var events: Array = s.get_or_add("events",[])
	var event := {"kind":"t2_upgrade","ship_id":u.id,"seat":s.get("seat",0),
		"unit_index":-1,"from_unit_index":index,"from_cell":_cell(u),
		"tag":u.break_type,"t2_name":u.t2_name,"returned_to_hand":index >= 0}
	# sc_battle._merge already published the upgrade before calling on_merge.
	for existing in events:
		if existing.get("kind") == "t2_upgrade" and existing.get("unit_index") == index \
				and not existing.has("returned_to_hand") and existing.get("t2_name") == u.t2_name:
			# This cue still addresses the staged, pre-return fleet.
			existing.merge(event)
			return index >= 0
	events.append(event)
	return index >= 0


func on_ship_played(s: Dictionary, u: Dictionary, rng: RandomNumberGenerator, auto_deployed := false) -> void:
	if u.get("_entry_settled",false): return
	if s.has("kit"): on_manual_ship_played(s, u, auto_deployed)
	SUPPORT_FX.on_ship_deployed(self,s.seat,u,{"seat":s,"rng":rng})


func _settle_deployment(s: Dictionary, u: Dictionary, rng: RandomNumberGenerator, auto_deployed := false) -> void:
	if u.get("_entry_settled",false): return
	# Match the scene's dispatch order. on_deploy guards subsequent AI/UI
	# callbacks and can return a newly promoted card to the hand.
	on_ship_played(s,u,rng,auto_deployed)
	var units := _board(s)
	var index := units.find_custom(func(card): return is_same(card,u))
	if index < 0: return
	Keywords.on_deploy(s,index,rng)
	if _valid(units,index) and is_same(units[index],u): u["_entry_settled"] = true


func on_keyword(s: Dictionary, keyword: String, rng: RandomNumberGenerator) -> void:
	_support_event(s,"keyword",{"keyword":keyword,"u":{}},rng)


static func can_sell_tactic(token: Dictionary) -> bool:
	# 效应牌（商店/拍卖/效果奖励拿到的卡）也允许回收；与核心牌同口径，回收价 0，只清手牌。
	# 指挥官专属卡 unsellable / commander_id 保持不可回收。
	var effect_card: bool = bool(token.get("is_effect_card", false)) or str(token.get("category", "")) == "effect"
	return (token.get("id", "") in CORE_IDS or effect_card) \
		and not token.get("unsellable", false) and not token.has("commander_id")


func sell_tactic(s: Dictionary, idx: int, rng: RandomNumberGenerator) -> bool:
	if not _valid(s.get("tactics",[]),idx): return false
	var token: Dictionary = s.tactics[idx]
	if not can_sell_tactic(token): return false
	s.tactics.remove_at(idx)
	SUPPORT_FX.on_ship_sold(self,s.seat,token,0,{"seat":s,"rng":rng,"from_hand":true})
	return true


func _transfer_permanent_bonuses(dst: Dictionary, src: Dictionary) -> void:
	# Consume the source fields so the subsequent commander hook cannot add them again.
	for key: String in ["perm_cap_delta","perm_armor_dmg","perm_shield_dmg","perm_armor",
			"perm_atk_speed","perm_lifesteal","perm_guard","perm_shield_defense",
			"perm_armor_defense","salvage_armor","entry_count","growth_per_round","energy"]:
		if src.has(key):
			dst[key] = dst.get(key,0) + src[key]
			src.erase(key)
	for key: String in ["bloom_seed","coil","maturity_paid","blink","seize","bare_hull"]:
		if src.get(key,false):
			dst[key] = true
			src.erase(key)
	if src.has("received_cores"):
		# Preserve flags, but keep the full numeric count used by #157 for extra casts.
		var previous: Variant = dst.get("received_cores",false)
		if previous is bool and src.received_cores is bool:
			dst.received_cores = previous or src.received_cores
		else:
			dst.received_cores = int(previous) + int(src.received_cores)
		src.erase("received_cores")
	if src.has("energy_exchange"):
		dst.get_or_add("energy_exchange",src.energy_exchange)
		src.erase("energy_exchange")
	if src.has("delayed_levels"):
		dst.get_or_add("delayed_levels",[]).append_array(src.delayed_levels)
		src.erase("delayed_levels")
	if src.has("star_round"):
		dst.star_round = mini(int(dst.get("star_round",src.star_round)),int(src.star_round))
		src.erase("star_round")


func merge_units(s: Dictionary, dst: Dictionary, src: Dictionary, rng: RandomNumberGenerator,
		defer_return := false) -> bool:
	if dst.id != src.id or is_same(dst,src) or _copies(src) == 0: return false
	if is_motherhive(dst) or is_motherhive(src) or _copies(dst) == 0: return false
	if dst.get("summon",false) or src.get("summon",false): return false
	var promoted := bool(src.get("tech_upgraded",false) or src.get("t2",false))
	var gain := Adapter.MERGE_BONUS + int(src.get("level",1))-1
	if promoted and dst.get("tech_upgraded",false) and dst.get("break_type","") == "REFIT":
		gain -= 40
	for e in _effects(s,"refit"): gain += e.merge_delta
	var incoming := _copies(src)
	# 科技升级进度只按合流次数累计（首艘上阵不计）：每次合流 +1，满 3 次（4 艘同名）才完成；
	# 支援/定时给的高进度原样保留，不按场上已有艘数补进度。
	dst.tech_progress = mini(3, maxi(0, int(dst.get("tech_progress", 0))))
	dst.copies = _copies(dst)+incoming
	if src.has("extra_copies"):
		_count(dst,"extra_copies",src.extra_copies)
		src.erase("extra_copies")
	src.copies = 0
	_transfer_permanent_bonuses(dst,src)
	if dst.get("bare_hull",false):
		dst.no_equipment = true
		s.get_or_add("armory",[]).append_array(dst.get("equips",[]))
		dst.equips = []
	merge_unit_equips(s,dst,src)
	_gain_level(s,dst,gain,rng)
	_support_event(s,"merge",{"u":dst,"src":src},rng)
	var in_hand: bool = s.get("hand",[]).any(func(a): return is_same(a,dst))
	if not in_hand and s.has("kit"): Tokens.remember_ship(s.kit, src, false)
	# The player scene calls merge_units directly and still needs its board
	# index for keyword/commander callbacks and the level-up effect.
	var scene_merge: bool = s.get("seat") == 0 and s.has("commander_index") and s.has("kit")
	if promoted and src.get("_entry_settled",false):
		dst["_entry_settled"] = true
		if not in_hand and not dst.get("tech_upgraded",false):
			dst["_inherited_entry_settled"] = true
			if scene_merge and not defer_return:
				s["_settled_merge_return"] = dst
	_progress(s,dst,incoming,not in_hand and (defer_return or scene_merge),promoted)
	return true


func deploy_from_hand(s: Dictionary, idx: int, cell: Vector2i, rng: RandomNumberGenerator,
		defer_return := false) -> bool:
	if s.get("deploy_locked",false) or not _valid(s.hand,idx): return false
	if cell.x < EveBoard.own_zone_row0() or cell.x >= EveBoard.ROWS \
			or cell.y < 0 or cell.y >= EveBoard.COLS: return false
	var u: Dictionary = s.hand[idx]
	var units := _board(s)
	for dst in units:
		if dst.id != u.id or dst.get("summon",false): continue
		if not merge_units(s,dst,u,rng,true): return false
		s.hand.remove_at(idx)
		on_manual_ship_played(s, u, false)
		if not defer_return: finish_t2_return(s)
		return true
	if units.size() >= board_capacity(s) or units.any(func(a): return _cell(a)==cell): return false
	s.hand.remove_at(idx)
	u.cell = cell
	units.append(u)
	on_manual_ship_played(s, u, false)
	_settle_deployment(s,u,rng)
	return true


func salvage_amount(s: Dictionary, unit: Dictionary) -> int:
	if unit.is_empty() or unit.get("unsellable", false) or unit.get("card_kind", "ship") != "ship":
		return 0
	if is_motherhive(unit) or unit.get("summon", false):
		return 0
	var copies := _copies(unit)
	if copies <= 0:
		return 0
	# 王者式回收价：无论是否合成，卖出英雄牌/上阵英雄都固定返还 1 能量。
	var amount := 1
	for effect in _effects(s, "market"):
		amount += int(effect.get("sell_delta", 0))
	return maxi(0, amount)


func salvage(s: Dictionary, idx: int, from_hand: bool, rng: RandomNumberGenerator) -> int:
	var group: Array = s.hand if from_hand else _board(s)
	if not _valid(group, idx): return 0
	var amount := salvage_amount(s, group[idx])
	if amount <= 0: return 0
	var u: Dictionary = group.pop_at(idx)
	_count(s,"coins",amount)
	on_unit_salvaged(s,u)
	SUPPORT_FX.on_ship_sold(self,s.seat,u,amount,{"seat":s,"rng":rng,"from_hand":from_hand})
	return amount


# 王者万象棋扣血规则：棋手固定伤害 + 每个存活舰船 2 点，受当回合总伤害上限封顶。
# 分段与抢头彩节点（第 3/7/11 回合结束后）对齐；第 12 回合基础 6、之后每回合 +2，
# 第 12–15 回合上限 20、第 16 回合起无上限（16 回合基础 14 + 1 艘存活 = 16）。平局双方各受 3 点。
const DRAW_DAMAGE := 3

static func round_base_damage(round_num: int) -> int:
	if round_num <= 3:
		return 1
	if round_num <= 7:
		return 2
	if round_num <= 11:
		return 4
	return 6 + maxi(0, round_num - 12) * 2

static func round_damage_cap(round_num: int) -> int:
	if round_num <= 3:
		return 5
	if round_num <= 7:
		return 10
	if round_num <= 11:
		return 15
	if round_num <= 15:
		return 20
	return 0

static func defeat_damage(round_num: int, survivors: int) -> int:
	var raw: int = round_base_damage(round_num) + maxi(0, survivors) * 2
	var cap: int = round_damage_cap(round_num)
	return mini(raw, cap) if cap > 0 else raw


func commander_damage(s: Dictionary, loss: int) -> int:
	for e in _effects(s,"commander_guard"): loss -= e.amount
	return maxi(0,loss-int(s.get("opponent_penalty",0)))


# Additional commander exports use design IDs. The nest is a non-print unit.
func _queen(s: Dictionary) -> bool:
	return _flow(s) in ["cm_my17pywdf9cv","女皇卡特兹一世","卡特兹","queen","amarr_queen"]


func _hive(s: Dictionary) -> bool:
	return _flow(s) in [HIVE_COMMANDER,"瑟尔·达列克斯","巴瑟普","hive","gallente_hive"]


func _edict(s: Dictionary) -> void:
	_token(s,"edict",{"name":"颁诏封爵","desc":"对随机4艘己方舰船各触发一次女皇封爵。"})


func _ennoble(s: Dictionary, u: Dictionary, rng: RandomNumberGenerator) -> void:
	var gain := 2 + int(s.get("promotions",0))
	_count(s,"promotions")
	_gain_level(s,u,gain,rng)
	if s.level < 6: return
	var total := _count(s,"wealth",gain)
	for i in range(floori((total-gain)/65.),floori(total/65.)): _edict(s)
	var points := _count(u,"royal_levels",gain)
	for i in range(floori((points-gain)/5.),floori(points/5.)):
		match rng.randi_range(0,2):
			0: u.perm_atk_speed = u.get("perm_atk_speed",0.)+.15
			1: u.perm_lifesteal = u.get("perm_lifesteal",0.)+.02
			2: u.perm_guard = u.get("perm_guard",0.)+.02


func use_commander_skill(s: Dictionary, rng: RandomNumberGenerator) -> bool:
	if not _queen(s) or _board(s).is_empty() or s.get("skill_round",0)==s.round: return false
	s.skill_round = s.round
	_ennoble(s,_sample(_board(s),1,rng)[0],rng)
	return true


func _protocol(s: Dictionary, choice: int) -> bool:
	var u := _find_motherhive(s)
	if not u.is_empty():
		match choice:
			0:
				u.intercept = true
				u.level += 8
			1: u.explode = true
			2: u.level *= 2
			3:
				u.mirror = true
				_mirror_bonus(s, u)
			4:
				u.no_equipment = false
				for item in _gear[2]:
					if item.name == "冷凝停滞光束" and can_equip(u,item).ok: u.equips.append(item.duplicate(true))
				u.level += 10
			_: return false
		return true
	return false


func _mirror_bonus(s: Dictionary, nest: Dictionary) -> void:
	if nest.get("mirror", false) and s.get("wins", 0) >= 5 and not nest.get("mirror_bonus", false):
		nest.level += 12
		nest.mirror_bonus = true


func _legacy_split(s: Dictionary, nest: Dictionary) -> void:
	if nest.is_empty() or nest.has("exclusive"): return
	nest.exclusive = true
	nest.level += 30
	_token(s,"split",{"name":"伤害分流链路","desc":"将指定舰船30%所受伤害转至母巢。","target_mode":"ally_ship"})


func _round_commander(s: Dictionary, rng: RandomNumberGenerator) -> void:
	match _flow(s):
		"warp":
			if s.round == 1:
				_token(s,"warp",{"name":"折跃空投","desc":"免费空投一艘未上阵的护卫舰至前排。"})
		"tender": _heal(s,2)
		"command":
			# 战术指令：每回合首次刷新免费（第 1 回合起生效）。
			s.free_rerolls += 1
		"stargate":
			_count(s,"coins",s.get("next_energy",0))
			s.next_energy = 0
	var kit: Dictionary = s.get("kit", {})
	if _hive(s) or kit.get("id") == HIVE_COMMANDER:
		var nest := _find_motherhive(s)
		if nest.is_empty() and s.round == 1:
			nest = kit.hive if not kit.get("hive", {}).is_empty() else new_motherhive()
			s.get_or_add("hand", []).append(nest)
		if nest.is_empty(): return
		# Deal before AI shopping. Deploy and recall move this same dictionary.
		if not kit.is_empty():
			kit.hive = nest
			return
		if s.round % 3 == 0:
			_token(s,"protocol",{"name":"协议升级","choices":["拦截","殉爆","超频","镜像","装甲"],
				"desc":"选择一项无人机母巢协议。"})
		_gain_level(s,nest,6 if s.get("last_win",false) else 2,rng)
		_mirror_bonus(s, nest)
		if s.level == 6: _legacy_split(s, nest)


func _stamp_cores(s: Dictionary) -> void:
	# Keyword grants can bypass _token. Combat drops belong to the next prep.
	var keep := _has(s,"core_legacy")
	var expires := int(s.get("started_round",s.get("round",1))) + int(s.get("combat_prepared",false))
	for token: Dictionary in s.get("tactics",[]):
		if token.id not in CORE_IDS: continue
		if keep: token.erase("expires")
		else: token.get_or_add("expires",expires)


func on_round_start(s: Dictionary, round_no: int, rng: RandomNumberGenerator) -> void:
	_faction_previews.erase(s.seat)
	if round_no <= s.get("started_round",0): return
	if s.get("combat_prepared", false):
		EFFECT_CARDS.on_combat_end_cleanup(self, s)
		s.erase("combat_cards")
		s.erase("combat_prepared")
		s.commander_damage_penalty = 0
		for u_leak in _board(s) + s.get("hand", []):
			for key in ["round_kills", "temp_cap_delta", "temp_armor", "temp_armor_dmg", "temp_shield_dmg"]:
				u_leak.erase(key)
			u_leak.temp_level = 0
	s.last_win = s.get("settled_round",-1) == round_no - 1 and s.get("last_win",false)
	_stamp_cores(s)
	s.started_round = round_no
	s.round = round_no
	# 免费刷新跨回合累计：上回合失败额外 +1，不清空已有次数；仅「过期不候」的未用限定次数回合末清零。
	var previous_lost: bool = s.get("settled_round", -1) == round_no - 1 and not s.get("last_win", false)
	s.free_rerolls = maxi(0, int(s.get("free_rerolls", 0)) - int(s.get("free_rerolls_expiring", 0)))
	s.free_rerolls_expiring = 0
	if previous_lost:
		s.free_rerolls += 1
	# 王者式：每过1回合自然获得1点棋手经验，可直接抵扣升级所需能量。
	if round_no > 1:
		s.xp = int(s.get("xp", 0)) + 1
	s.erase("opponent_penalty")
	# Both ordinary income and auction balances are credited by the scene before this hook.
	s.deploy_locked = _has(s,"credit") and s.get("coins",0)<0
	var rested: bool = s.get("played",0)==0
	s.played = 0
	s.cap_mgmt = 0
	s.cap_mgmt_adv = 0
	s.played_tiers = []
	s.played_factions = {}
	s.strategies = 0
	s.front_damage = 0.
	s.cast_coins = 0
	s.gallente_casts = 0
	if _has(s,"core_legacy"): _support_event(s,"sync",{},rng)
	s.tactics = s.get("tactics",[]).filter(func(t): return t.get("expires",round_no)>=round_no)
	if round_no == 1: grant_base_equipment(s,rng)
	_round_commander(s,rng)
	var units := _board(s)
	for u in units + s.get("hand",[]):
		u.erase("temp_cap_delta")
		var prev := int(u.get("level",1))
		Adapter.apply_round_equipment(u,true)
		if u.get("level",1)>prev:
			var delta: int = u.level-prev
			u.level = prev
			_gain_level(s,u,delta,rng)
		for growth in u.get("delayed_levels",[]).duplicate():
			if growth.round <= round_no:
				_gain_level(s,u,growth.level,rng)
				u.delayed_levels.erase(growth)
		if u.has("star_round") and round_no>u.star_round and (round_no-u.star_round)%2 == 0: _progress(s,u)
	Keywords.reset_prep_state(s,round_no)
	SUPPORT_FX.on_round_start(self,s.seat,round_no,{"seat":s,"rng":rng,"rested":rested})
	# AI scores existing offer arrays directly, including previously empty
	# entitlements. Human pickers also revalidate immediately on reopen.
	for token: Dictionary in s.tactics:
		if token.id in ["discover","headhunter"]: _choice_options(token,rng)
	EFFECT_CARDS.on_round_start(self, s, round_no, rng)
	_milestones(s,rng)


func on_round_end(s: Dictionary, won: bool, rng: RandomNumberGenerator, draw := false) -> void:
	if s.get("settled_round",-1) == s.round: return
	s.settled_round = s.round
	EFFECT_CARDS.on_combat_end_cleanup(self, s)
	var dealt := int(s.get("damage_dealt",0))
	var taken := int(s.get("damage_taken",0))
	var ref: WeakRef = s.get("battle_ref")
	var sim: EveBattleSimulator = ref.get_ref() if ref != null else null
	if sim != null and sim.skills is MatchSkills:
		sim.skills.restore_models(s.battle_team)
	if sim != null and sim.skills is MatchSkills and not draw:
		var team: int = s.battle_team if won else 1-s.battle_team
		var survivors := sim.ships.filter(func(a): return a.team==team and a.alive).size()
		var loser: Dictionary = sim.skills.seats[1-team]
		var loss := mini(loser.hp,commander_damage(loser,defeat_damage(int(s.round), survivors)))
		if won: dealt = loss
		else: taken = loss
	elif sim != null and sim.skills is MatchSkills and draw:
		# 平局双方各受 3 点（各自吃自己的指挥官减伤），同步给支援牌结算统计。
		var foe: Dictionary = sim.skills.seats[1-int(s.battle_team)]
		dealt = mini(int(foe.get("hp", 0)), commander_damage(foe, DRAW_DAMAGE))
		taken = mini(int(s.get("hp", 0)), commander_damage(s, DRAW_DAMAGE))
	s.erase("battle_ref")
	s.erase("damage_dealt")
	s.erase("damage_taken")
	SUPPORT_FX.on_combat_end(self,s.seat,won,dealt,taken,{"seat":s,"rng":rng,"draw":draw})
	if _flow(s) == "stargate" and s.get("front_damage",0.)>0:
		s.next_energy = clampi(ceili(s.front_damage),1,3)
	for u in _board(s):
		var kills := int(u.get("round_kills",0))
		Adapter.apply_round_equipment(u,false,won,kills)
		if u.has("energy_exchange") and u.get("energy",0)>=u.energy_exchange:
			var tier := mini(5,s.level)
			_token(s,"exchange",{"name":"能量转换","tier":tier,"unit_id":u.id,"target_mode":"ally_ship",
				"desc":"消耗3能量，获得%d阶战场效应牌。" % tier})
			u.erase("energy_exchange")
		for key in ["round_kills","temp_cap_delta","temp_armor","temp_armor_dmg","temp_shield_dmg"]:
			u.erase(key)
		u.temp_level = 0
	_stamp_cores(s)
	s.erase("combat_cards")
	s.erase("combat_prepared")
	finish_t2_return(s)
	_milestones(s,rng)


# Combat prep owns all once-per-round grants. Temporary gear belongs only to
# the returned combat cards, so no ephemeral item can enter the armory.
func prepare_combat(s: Dictionary, rng: RandomNumberGenerator, econ_rng: RandomNumberGenerator = null, online_remote := false) -> Array:
	if s.get("combat_prepared",false): return s.combat_cards
	var local_rng: RandomNumberGenerator = null if online_remote else (econ_rng if econ_rng != null else rng)
	if not online_remote:
		auto_resolve_pending_drafts(s,local_rng)
		_support_event(s,"sync",{},local_rng)
	else:
		if not s.get("supports",[]).is_empty():
			_support_event(s,"milestone",{"levels":0,"combat_only":true},rng)
		var kit_d: Variant = s.get("kit", null)
		if kit_d is Dictionary:
			var kseat: int = int((kit_d as Dictionary).get("seat", s.seat))
			var kid: Variant = (kit_d as Dictionary).get("id", null)
			for u: Dictionary in s.units:
				var d_v: Variant = u.get("directive", null)
				if d_v is Dictionary and (kid == null or (d_v as Dictionary).get("id") == kid):
					(d_v as Dictionary)["seat"] = kseat
	for i in range(s.tactics.size()-1,-1,-1):
		var token: Dictionary = s.tactics[i]
		if token.id in CORE_IDS and token.get("expires",s.round+1) <= s.round:
			s.tactics.remove_at(i)
	s.combat_prepared = true
	return SUPPORT_FX.on_combat_start(self,s.seat,_board(s),[],{"seat":s,"rng":rng,"econ_rng":local_rng,"online_remote":online_remote}).cards

func _distribute_royalty(s: Dictionary, units: Array) -> void:
	_support_event(s,"distribute",{"units":units})


static func mounted_siphon_rate(ship: EveShip) -> float:
	var memory: Dictionary = ship.skill_memory
	var rate: float = float(memory.get("siphon",0.0))
	if not is_finite(rate) or rate <= 0.0: return 0.0
	for params: Dictionary in memory.get("equipment",[]):
		if params.get("siphon",0.0) == rate: return rate
	return 0.0


## The parent CombatSkills/Gear owns the normal combat pipeline. Match-only
## contacts run on that same clock, including when skip blocks all signals.
## Two equipment rules need more precise information than the generic hook
## receives: the identity of a particular barrier, and actual HP siphoned.
class MatchSkills extends "res://scripts/core/eve_combat_skills.gd":
	var systems
	var seats: Array
	var originals := {}
	var drains := []
	var draining := false
	var scaled_models := []
	var _attack_spawn_start: int = -1
	var burst_timers := {}

	func restore_models(team: int) -> void:
		for entry in scaled_models:
			if entry.team!=team: continue
			var model: Node3D = entry.root.get_ref()
			if model: model.scale = entry.scale
		scaled_models = scaled_models.filter(func(entry): return entry.team!=team)

	func _barrier(c: Dictionary, t: EveShip, layer: StringName, amount: float, duration: float) -> void:
		var m := t.skill_memory
		var shock: Dictionary = m.get("shock",{})
		var track: bool = not shock.is_empty() and not m.has("shock_barrier") and c.source==t and layer==&"shield" and amount==shock.battle_start_shield*_sc_level(t)
		super._barrier(c,t,layer,amount*t.recovery_factor(layer),duration)
		if track: m.shock_barrier = t.skill_barriers.back()

	func before_tick(dt: float) -> void:
		# 开局爆燃：前 15 秒持续回满技能电容量，实现无视电容量释放技能。
		for bs: EveShip in sim.ships:
			if not bs.has_meta(&"sc_burst_cap"): continue
			var burst_left := float(burst_timers.get(bs.id, bs.get_meta(&"sc_burst_cap"))) - dt
			if not bs.alive or burst_left <= 0.0:
				burst_timers.erase(bs.id)
				bs.remove_meta(&"sc_burst_cap")
				continue
			burst_timers[bs.id] = burst_left
			bs.skill_cap = bs.skill_cap_max
		# Resolve the extra contact outside the original hit so kills are
		# published exactly once and secondary hits cannot spawn more drains.
		for drain in drains:
			var source: EveShip = drain.source
			var target: EveShip = drain.target
			if not source.alive or not Targets.valid(target): continue
			var m := source.skill_memory
			var before := float(m.get("bypass",0.))
			m.bypass = 1.
			draining = true
			var applied := sim._resolve_hit(source,target,EveCombatCore.HitQuality.HIT,
				drain.amount,source.weapon_profile,0.,0.,0,_proc(source).serial)
			draining = false
			m.bypass = before
			if applied>0.: _heal_total(_proc(source),source,applied)
		drains.clear()
		var opening := _opening
		super.before_tick(dt)
		# Both fleets must finish Gear.open and the first aura/link refresh before cloaking.
		if opening:
			for team in 2: _notify(team,"post_open",{})
		systems.on_combat_tick(self,dt)

	func _notify(team: int, event: String, ctx: Dictionary) -> Dictionary:
		if seats[team].get("supports",[]).is_empty(): return ctx
		ctx.k = self
		ctx.team = team
		return systems._support_event(seats[team],event,ctx,sim.rng)

	func _move(c: Dictionary, t: EveShip, dest: Vector3, start_ms: float, end_ms: float) -> void:
		if c.source==t and t.ship_key==&"abaddon" and t.skill_memory.get("blink_disabled",false): return
		super._move(c,t,dest,start_ms,end_ms)

	func _effect(c: Dictionary, t: EveShip, name: String, duration: float, value := 1.) -> void:
		if name=="untargetable" and c.get("key","")=="abaddon" and t.skill_memory.get("blink_disabled",false): return
		super._effect(c,t,name,duration,value)
		if name in ["stun","root","disarm","silence"] and c.source.team!=t.team and t.skill_effects.get(name,{}).get("serial",-1)==c.serial:
			_notify(c.source.team,"control",{"ship":c.source,"victim":t,"effect":name})

	func on_revive(ship: EveShip) -> void:
		_notify(ship.team,"revive",{"ship":ship})

	func _revive(ship: EveShip) -> bool:
		if not super._revive(ship): return false
		on_revive(ship)
		return true

	func on_attack(s: EveShip) -> bool:
		if originals.has(s.id) and _notify(s.team,"attack",{"ship":s}).get("replace",false):
			if s.has_meta(&"sc_v21") and s.skill_cap_max > 0. and not s.skill_effects.has("cap_lock"):
				_change_cap(s,5.)
			return true
		var previous_start: int = _attack_spawn_start
		_attack_spawn_start = sim.ships.size()
		var replaced: bool = super.on_attack(s)
		_register_projectors(s)
		_attack_spawn_start = previous_start
		return replaced

	func _evolved_attack(s: EveShip, t: EveShip) -> bool:
		# Gear.attack has already spawned clones, and evolved attacks can hit inline.
		_register_projectors(s)
		return super._evolved_attack(s,t)

	func _register_projectors(source: EveShip) -> void:
		if _attack_spawn_start < 0: return
		var first: int = _attack_spawn_start
		_attack_spawn_start = -1
		for i in range(first,sim.ships.size()):
			var unit: EveShip = sim.ships[i]
			if not unit.has_meta(&"sc_summon") or unit.team != source.team or unit.ship_key != source.ship_key: continue
			for params: Dictionary in unit.skill_memory.get("equipment",[]):
				if params.has("clone_chance"):
					systems._register_summon(self,unit,source)
					break

	func basic_channels(s: EveShip, t: EveShip) -> Dictionary:
		# The simulator has resolved redirects and discarded cancelled missiles.
		# Scope the pre-crit shield modifier to this volley alone.
		var bonus := SUPPORT_FX.basic_shield_bonus(seats[s.team],t)
		if bonus <= 0.: return super.basic_channels(s,t)
		var equipment: Array = s.skill_memory.equipment
		equipment.append({"basic_shield_ratio":0.,"basic_flat":bonus})
		var channels := super.basic_channels(s,t)
		equipment.pop_back()
		return channels

	func _activate(c: Dictionary) -> void:
		var source: EveShip = c.source
		if originals.has(source.id) and _notify(source.team,"before_cast",{"ship":source,"cast":c}).get("replace",false):
			c.events.clear()
			c.until = 0.
			var m := source.skill_memory
			if m.get("equipment",[]).size() or m.has("ecm"): Gear.cast(self,source)
			m.erase("echoing")
		else: super._activate(c)
		if originals.has(source.id): systems.on_skill_cast(self,seats[source.team],source)

	func modify_damage(s: EveShip, victim: EveShip, raw: float, quality: int, basic: bool) -> float:
		if draining:
			return minf(raw,victim.total_max_hp()*victim.skill_memory.get("hit_limit",1.))
		var contact := {"ship":s,"victim":victim,"basic":basic,"raw":raw}
		_notify(s.team,"hit",contact)
		_notify(victim.team,"incoming",contact)
		raw = systems.modify_incoming_damage(self,s,victim,contact.raw)
		return super.modify_damage(s,victim,raw,quality,basic)

	func _check_lethal_rescue(s: EveShip, victim: EveShip, applied: float, basic: bool, notify_damaged: bool) -> void:
		if victim.total_hp()<=0. and victim.skill_memory.get("perfect_revive",false):
			victim.skill_memory.erase("perfect_revive")
			victim.hp = victim.max_hp.duplicate()
			on_revive(victim)
		# attack_resolved follows on_damage. Consume a charged Tempest revive
		# before death listeners run and before the simulator labels this hit.
		elif victim.total_hp() <= 0. and victim.ship_key == &"tempest" \
				and originals.get(victim.id,{}).get("revives",0) > 0:
			if Keywords.on_unit_killed(sim,s,victim,seats[victim.team],seats[s.team]):
				on_revive(victim)
		if notify_damaged and (applied>0. or victim.total_hp()<=0.):
			_notify(victim.team,"damaged",{"ship":s,"victim":victim,"amount":applied,"basic":basic})

	func on_damage(s: EveShip, victim: EveShip, applied := 0., basic := false) -> void:
		var was_alive := victim.total_hp() > 0.
		_check_lethal_rescue(s, victim, applied, basic, applied > 0.)
		super.on_damage(s,victim,applied,basic)
		# Equipment like 脱壳穿甲弹 (armor_flat_reduce) inside super.on_damage -> Gear.hit
		# can strip the last sliver of armor to 0. Re-check lethal rescues before death.
		if was_alive and victim.total_hp() <= 0.:
			_check_lethal_rescue(s, victim, applied, basic, true)
		var m := victim.skill_memory
		if m.has("shock_barrier") and m.shock_barrier.left<=0.:
			m.erase("shock_barrier")
			var p: Dictionary = m.shock
			for foe in aim.around(victim,victim.body.position,CELL*p.radius):
				_effect(_proc(victim),foe,"stun",p.break_stun*(p.breaker_mult if foe==s else 1))
			m.erase("shock")
		if basic and applied>0. and victim.total_hp()>0. and s.team!=victim.team:
			var rate: float = systems.mounted_siphon_rate(s)
			if rate > 0.0:
				drains.append({"source":s,"target":victim,"amount":victim.total_max_hp()*rate})
		if applied > 0. and originals.has(victim.id):
			systems.on_damage_dealt(seats[victim.team],victim,applied,originals[victim.id])
		if victim.total_hp() <= 0.:
			systems.on_unit_killed(self,s,victim)


# The Motherhive and core machine borrow Tristan's model, but must keep
# separate identities when staging or fighting alongside a real Tristan.
static func build_board_fleet(cards: Array, team: int) -> Array[EveShip]:
	var hulls := cards.duplicate()
	for i in cards.size():
		var card: Dictionary = cards[i]
		if card.id != hull_id(card):
			hulls[i] = card.duplicate()
			hulls[i].id = hull_id(card)
	var ships := Adapter.build_fleet(hulls, team)
	for i in ships.size():
		var card: Dictionary = cards[i]
		var nest := is_motherhive(card)
		if not nest and not card.get("core_machine",false): continue
		var ship := ships[i]
		ship.id = (1001 if nest else 1003) + team
		ship.ship_name = card.get("name","无人机母巢" if nest else "核心机")
		ship.set_meta(&"sc_card_ref",card)
		if not nest: continue
		_set_hive_body(ship)
	var used_ids := {}
	for i in ships.size():
		var ship := ships[i]
		if used_ids.has(ship.id):
			var candidate := 2000 + team * 100 + i
			while used_ids.has(candidate):
				candidate += 1
			ship.id = candidate
		used_ids[ship.id] = true
	return ships


static func _set_hive_body(ship: EveShip) -> void:
	ship.set_meta(&"sc_motherhive",true)
	ship.is_ew = false
	ship.ew_lock_reduce = 0.
	ship.jam_chance = 0.
	ship.attack = 0.
	ship.weapon_damage = 0.
	ship.dmg_shield = 0.
	ship.dmg_armor = 0.


func setup_combat(sim: EveBattleSimulator, own: Dictionary, enemy: Dictionary, rng: RandomNumberGenerator) -> void:
	var fleets := []
	for team in 2:
		var cards := prepare_combat(own if team==0 else enemy,rng)
		var ships := build_board_fleet(cards,team)
		for i in ships.size():
			var ship := ships[i]
			var u: Dictionary = cards[i]
			for j in i:
				if ships[j].id == ship.id: ship.id = 2000+team*100+i
			var pos := _cell(u)
			var row := _row(u)
			ship.body.position = Vector3(pos.y-5,0,(row+2)*(1 if team==0 else -1))*EveShipDatabase.CELL_METERS
			ship.body.previous_position = ship.body.position
		fleets.append(ships)
	sim.setup(fleets[0],fleets[1])
	on_combat_start(sim,own,enemy,rng)


## A staged arena can have constructed its bodies before the last draft.
## Refresh adapter-derived stats on those same objects, preserving board
## transforms, visual bindings, identifiers, and seeded firing offsets.
func _sync_staged_ship(ship: EveShip, card: Dictionary) -> void:
	if is_same(ship.get_meta(&"sc_card_ref",{}),card): return
	var built := build_board_fleet([card],ship.team)
	if built.is_empty(): return
	var source := built[0]
	var phase := ship.weapon_timer / maxf(.05,ship.weapon_cycle)
	for key in [&"star",&"attack",&"dmg_shield",&"dmg_armor",&"base_crit_rate",&"base_crit_effect",
			&"role",&"role_id",&"is_ew",&"ew_lock_reduce",&"jam_chance",&"attack_interval",&"passive_shield",&"active_shield",&"active_armor",&"resists",&"weapon_damage",&"weapon_cycle",&"hp",&"max_hp",&"armor_struct",
			&"logistics_repair",&"logistics_repair_secondary",&"shield_pierce"]:
		ship.set(key,source.get(key))
	ship.weapon_timer = phase*ship.weapon_cycle
	ship.body.max_speed = source.body.max_speed
	for key in [&"starchess_level",&"sc_perm_level",&"sc_temp_level",&"sc_t2",&"sc_promoted",&"sc_card_ref",
			&"sc_v21",&"sc_cap_max_delta",&"sc_mods",&"sc_equipment"]:
		ship.set_meta(key,source.get_meta(key))
	if source.has_meta(&"sc_burst_cap"):
		ship.set_meta(&"sc_burst_cap",source.get_meta(&"sc_burst_cap"))
	else:
		ship.remove_meta(&"sc_burst_cap")


func _apply_support_hp(ship: EveShip, mods: Dictionary) -> void:
	var hp := 1. + float(mods.get("hp_pct",0.))
	var maximum := hp + float(mods.get("empty_hp",0.))
	for layer in EveCombatCore.LAYERS:
		var flat := float(mods.get("temp_armor",0.)) if layer == &"armor" else 0.
		ship.hp[layer] = ship.hp[layer] * hp + flat
		ship.max_hp[layer] = ship.max_hp[layer] * maximum + flat
	ship.armor_struct = ship.max_hp.armor


func on_combat_start(sim: EveBattleSimulator, own: Dictionary, enemy: Dictionary, rng: RandomNumberGenerator = null) -> void:
	if sim.skills is MatchSkills or sim.tick > 0: return
	if rng == null: rng = sim.rng
	var k := MatchSkills.new(sim)
	k.systems = self
	k.seats = [own,enemy]
	sim.skills = k
	var staged := false
	for team in 2:
		var ready := prepare_combat(k.seats[team],rng)
		var fleet := sim.ships.filter(func(a): return a.team==team)
		for i in mini(fleet.size(),ready.size()):
			if not is_same(fleet[i].get_meta(&"sc_card_ref",{}),ready[i]):
				_sync_staged_ship(fleet[i],ready[i])
				staged = true
	if staged: k.reset()
	for team in 2:
		var s: Dictionary = k.seats[team]
		var cards: Array = s.combat_cards
		var ships := sim.ships.filter(func(a): return a.team==team)
		for i in mini(ships.size(),cards.size()):
			var ship: EveShip = ships[i]
			var u: Dictionary = _board(s)[i]
			var card: Dictionary = cards[i]
			k.originals[ship.id] = u
			var m := ship.skill_memory
			var mods: Dictionary = card.support_mods
			m.mods = m.get("mods",{}).duplicate(true)
			_sum_mods(m.mods,mods,["crit_rate","lifesteal","damage","recovery"])
			m.erase("siphon")
			m.equipment = _mounted(card)
			for slot in m.equipment.size():
				var p: Dictionary = m.equipment[slot]
				if p.has("break_stun"):
					m.shock = p
					m.equipment[slot] = {"battle_start_shield":p.battle_start_shield}
				if p.has("basic_hp_steal"):
					m.siphon = maxf(0.0,p.basic_hp_steal*(p.melee_mult if ship.range_cells<=1 else 1.0))
					m.equipment[slot] = {"siphon":m.siphon}
			ship.recovery_scale = 1.+float(m.mods.get("recovery",0.))
			# Parent dispatch for lifesteal/critical hits is conditional on
			# equipment. Support-only fleets must also enter that path.
			if m.equipment.is_empty() and (mods.lifesteal>0. or mods.has("crit_rate")):
				m.equipment.append({"support":true})
			m.support_guard = mods.guard
			m.gear_speed = mods.get("atk_speed",0.)
			m.tender = _flow(s)=="tender"
			_apply_support_hp(ship,mods)
			if is_motherhive(card):
				# Keyword hooks resolve board slots by reference before hull key.
				ship.set_meta(&"sc_card_ref", u)
				ship.skill_cap_max = 0.0
				ship.skill_cap = 0.0
				m.drone_only = true
				m.silenced = true
				if card.get("mirror",false):
					var copy := k.Gear.summon(k,ship,card.level-1,ship.body.position+Vector3.RIGHT*k.CELL)
					copy.skill_memory.summoner_id = ship.id
					copy.skill_memory.creator_id = ship.id
					copy.ship_name = ship.ship_name
					_set_hive_body(copy)
					copy.skill_memory.drone_only = true
	for team in 2:
		var seat: Dictionary = k.seats[team]
		seat.battle_ref = weakref(sim)
		seat.battle_team = team
		var allies := sim.ships.filter(func(a): return a.team==team)
		var opponents := sim.ships.filter(func(a): return a.team!=team)
		SUPPORT_FX.on_combat_start(self,seat.seat,allies,opponents,{"seat":seat,"rng":rng,"k":k,"team":team})


func on_basic_attack(s: Dictionary, ship: EveShip) -> void:
	_support_event(s,"attack",{"ship":ship,"team":ship.team})


func on_skill_cast(k: MatchSkills, s: Dictionary, ship: EveShip) -> void:
	k._notify(ship.team,"cast",{"ship":ship})


## 网页调参更新后刷新缓存卡牌模板的基础预览字段（不改动已购单位的等级/装备实例）。
func refresh_tuning_cards() -> void:
	for id in _cards.keys():
		var fresh: Dictionary = Adapter.find_card(str(id))
		if fresh.is_empty(): continue
		for key in ["shield", "armor", "hull", "hp", "atk", "atk_armor", "dmg_shield", "dmg_armor", "atk_speed", "atk_interval", "dps", "range", "speed"]:
			_cards[id][key] = fresh[key]
		var design := SkillMeta.design(str(id))
		if not design.is_empty():
			_cards[id]["t2_name"] = design.get("t2_name", _cards[id].get("t2_name", ""))
			_cards[id]["break_type"] = design.get("break_type", _cards[id].get("break_type", "T2"))
			_cards[id]["keywords"] = design.get("keywords", _cards[id].get("keywords", []))


func modify_incoming_damage(k: MatchSkills, attacker: EveShip, victim: EveShip, raw: float) -> float:
	if victim.skill_effects.has("untargetable"): return 0.
	var unit: Dictionary = k.originals.get(victim.id,{})
	if unit.get("split",false) and not victim.skill_memory.has("_devour_direct"):
		for ally in k.sim.ships:
			if ally.alive and ally.team == victim.team and is_motherhive(k.originals.get(ally.id,{})):
				k.Gear._queue(k,attacker,ally,raw*.3)
				raw *= .7
				break
	var dmg_m := TUNING.dmg_mult_for(str(attacker.ship_key) if attacker != null else "")
	return raw*maxf(0.,1.-float(victim.skill_memory.get("support_guard",0.)))*dmg_m


func on_damage_dealt(defender: Dictionary, victim: EveShip, amount: float, card: Dictionary) -> void:
	if _flow(defender)=="stargate" and _row(card)==0:
		defender.front_damage = defender.get("front_damage",0.)+amount/maxf(1.,victim.total_max_hp())


func on_unit_killed(k: MatchSkills, killer: EveShip, victim: EveShip) -> void:
	k._notify(victim.team,"death",{"ship":killer,"victim":victim})
	if killer.team!=victim.team: k._notify(killer.team,"kill",{"ship":killer,"victim":victim})
	if k.originals.has(killer.id) and killer.team!=victim.team:
		var u: Dictionary = k.originals[killer.id]
		_count(u,"round_kills")
		for p in killer.skill_memory.get("equipment",[]):
			if p.has("on_kill_perm_dmg"):
				_count(killer.skill_memory.mods,p.layer+"_dmg_flat",p.on_kill_perm_dmg)
	if k.originals.get(victim.id,{}).get("explode",false):
		var allies := k.aim.around(victim,victim.body.position,INF,true)
		allies.erase(victim)
		for a in allies: Adapter.apply_mid_combat_temp_level(a,floori(k._sc_level(victim)/float(allies.size())))


func _summon_source(k: MatchSkills, unit: EveShip) -> EveShip:
	var memory := unit.skill_memory
	# A dead creator still owns its drones. Never substitute a lookalike
	# for a stamped ID, even if the simulator has retired that body.
	if memory.has("creator_id") or memory.has("summoner_id"):
		var creator_id: int = memory.get("creator_id",memory.get("summoner_id",-1))
		var creator: EveShip = k.sim._ship_by_id.get(creator_id)
		if creator != null and creator.team == unit.team: return creator
		return null
	for source: EveShip in k.sim.ships:
		if source.team != unit.team or source.ship_key != unit.ship_key or not k.originals.has(source.id): continue
		var original: Dictionary = k.originals[source.id]
		if unit.has_meta(&"sc_motherhive") != is_motherhive(original): continue
		if not original.get("core_machine",false): return source
	return null


func _register_summon(k: MatchSkills, unit: EveShip, source: EveShip = null) -> void:
	if not unit.has_meta(&"sc_summon") or unit.skill_memory.has("support_summon"): return
	unit.skill_memory.support_summon = true
	var seat: Dictionary = k.seats[unit.team]
	var mods := {}
	for e in _effects(seat,"battle_start"):
		if e.has("min_rank") and seat.get("rank",1) >= e.min_rank:
			_sum_mods(mods,e,["damage","hp_pct"])
	if not mods.is_empty():
		_apply_support_hp(unit,mods)
		unit.skill_memory.get_or_add("equipment",[])
		_sum_mods(unit.skill_memory.get_or_add("mods",{}),mods,["damage"])
	if source == null: source = _summon_source(k,unit)
	if source != null:
		unit.skill_memory.get_or_add("creator_id",source.id)
		unit.skill_memory.get_or_add("summoner_id",source.id)
		k._notify(unit.team,"summon",{"ship":unit,"source":source})


func on_combat_tick(k: MatchSkills, dt: float) -> void:
	# Discover other gear and drone spawns once, including with signals blocked.
	for unit: EveShip in k.sim.ships.duplicate():
		_register_summon(k,unit)
	for team in 2: k._notify(team,"tick",{"dt":dt})
	for ship in k.sim.ships:
		if not ship.alive or not k.originals.has(ship.id): continue
		var u: Dictionary = k.originals[ship.id]
		var m := ship.skill_memory
		if u.get("intercept",false) and k.sim.elapsed >= m.get("intercept_at",0.) \
				and not k.is_laser_attacking(ship) and not k.is_blink_displacing(ship):
			m.intercept_at = k.sim.elapsed+3.
			var foe := k.aim.nearest(ship,ship.body.position)
			if foe:
				k.mark_teleport(ship, foe.body.position)
				for target in k.aim.around(ship,ship.body.position,k.CELL): k.sim._set_target(target,ship)
		if m.tender and ship.total_hp()<ship.total_max_hp(): k._heal_total(k._proc(ship),ship,ship.total_max_hp()*.02*dt)
