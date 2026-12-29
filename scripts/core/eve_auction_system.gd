extends RefCounted
class_name EveAuctionSystem

## One book for the entire room. Seat IDs never change when a player is eliminated.
## Only the current high bids count towards the pool. Wallets clear exactly once.
signal bid_accepted(lot: int, seat: int, displaced: int, extension: float)
signal settled

const ROUNDS := [3, 7, 11] # 第 3/7/11 回合战斗结束后进入独立「抢头彩」环节（不占回合数）
const DURATION := 24.0
const GRACE := 3.0
const FACTIONS := ["艾玛", "加达里", "盖伦特", "米玛塔尔"]
const EFFECT_TABLE := preload("res://scripts/data/sc_effect_card_table.gd")
const MODULES := [
	{"name":"磁场稳定器", "effect":"攻击 +18%", "buffs":{"attack_pct":0.18}},
	{"name":"反应装甲", "effect":"装甲 +25%", "buffs":{"armor_pct":0.25}},
	{"name":"弹道控制", "effect":"攻击 +15%", "buffs":{"attack_pct":0.15}},
	{"name":"护盾扩展", "effect":"护盾 +30%", "buffs":{"shield_pct":0.30}},
	{"name":"散热槽", "effect":"射速周期 −12%", "buffs":{"cycle_pct":0.12}},
	{"name":"纳米纤维", "effect":"航速 +20%", "buffs":{"speed_pct":0.20}},
]
var seats := {}
var lots: Array[Dictionary] = []
var receipts := {}
var remaining := DURATION
var pool := 0
var round_no: int
## 第几次抢头彩（1/2：舰船品阶上限4/5、无模块；3：6阶效应牌）。
var stage: int = 1
## Optional shared-stock reservation, before any dividends or receipts exist.
var reserve_ship: Callable
var _rng := RandomNumberGenerator.new()
var _bots := {}
var _tier_cards := {}
var _effect_pool: Array = []
var _level_map := {}
var _eligible_cb := Callable()

static func next_round(after: int) -> int:
	for n in ROUNDS:
		if n > after:
			return n
	return 0

func _stage_pool(eligible: Callable) -> Array[Dictionary]:
	var ships: Array[Dictionary]
	if round_no <= 4:
		ships = EveShipDatabase.by_cost(3) + EveShipDatabase.by_cost(2)
	elif round_no < 11:
		ships = EveShipDatabase.by_cost(4) + EveShipDatabase.by_cost(5)
	else:
		ships = EveShipDatabase.by_cost(5)
	if eligible.is_valid():
		ships = ships.filter(eligible)
	return ships


func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


func _all_tier_cards() -> Dictionary:
	if not _tier_cards.is_empty():
		return _tier_cards
	var out := {}
	for t in range(1, 6):
		out[t] = EveShipDatabase.by_cost(t)
	return out


func _cell_candidates(tier: int, fac: String, used_ids: Dictionary, dedup: bool, level_cards: Dictionary) -> Array:
	var out: Array = []
	for c: Dictionary in level_cards.get(tier, []):
		if fac != "" and str(c.get("faction_cn", "")) != fac:
			continue
		if dedup and used_ids.has(str(c.get("id", c.get("ship_key", "")))):
			continue
		if _eligible_cb.is_valid() and not bool(_eligible_cb.call(c)):
			continue
		out.append(c)
	return out


func _make_ship_lots(n: int, level_cards: Dictionary) -> Array[Dictionary]:
	var cap := 4 if stage == 1 else 5
	cap = mini(cap, 5)
	var fbags: Array = FACTIONS.duplicate()
	_shuffle(fbags)
	var fac_order: Array = []
	for i in n:
		fac_order.append(fbags[i % fbags.size()])
	_shuffle(fac_order)
	var lv_bag: Array = []
	if not _level_map.is_empty():
		for v in _level_map.values():
			lv_bag.append(int(v))
	else:
		for row: Dictionary in seats.values():
			lv_bag.append(int(row.get("level", 1)))
	if lv_bag.is_empty():
		lv_bag = [2]
	_shuffle(lv_bag)
	var used_ids := {}
	var out: Array[Dictionary] = []
	for i in n:
		var fac := str(fac_order[i % fac_order.size()])
		var lv := int(lv_bag[i % lv_bag.size()])
		var want_tier := clampi(lv + 1, 1, cap)
		var cands := _cell_candidates(want_tier, fac, used_ids, true, level_cards)
		if cands.is_empty():
			cands = _cell_candidates(want_tier, "", used_ids, true, level_cards)
		if cands.is_empty():
			# Relax duplicate-hull guard before ever changing faction/tier promises.
			cands = _cell_candidates(want_tier, fac, used_ids, false, level_cards)
		if cands.is_empty():
			cands = _cell_candidates(want_tier, "", used_ids, false, level_cards)
		if cands.is_empty():
			continue
		var picked: Dictionary = cands[_rng.randi_range(0, cands.size() - 1)].duplicate(true)
		picked["ship_key"] = str(picked.get("ship_key", picked.get("id", "")))
		if not picked.has("cost"):
			picked["cost"] = int(picked.get("tier", want_tier))
		used_ids[picked.ship_key] = true
		out.append({"kind": "ship", "ship": picked, "module": {}, "tier": int(picked.get("tier", want_tier)),
				"faction": str(picked.get("faction_cn", fac)), "price": 0, "leader": -1,
				"previous_leader": -1, "previous_price": 0})
	return out


func _make_effect_lots(n: int) -> Array[Dictionary]:
	var pool: Array = _effect_pool.duplicate()
	if pool.is_empty():
		pool = EFFECT_TABLE.auction_pool()
	_shuffle(pool)
	var out: Array[Dictionary] = []
	if pool.is_empty():
		return out
	for i in n:
		var def: Dictionary = pool[i % pool.size()]
		var shell_ship := {"ship_key": "", "id": str(def.id), "name": str(def.name), "cost": 6,
				"tier": 6, "faction_cn": str(def.get("type", "通用"))}
		out.append({"kind": "effect", "effect": def, "ship": shell_ship, "module": {}, "tier": 6,
				"price": 0, "leader": -1, "previous_leader": -1, "previous_price": 0})
	return out


func _init(rows: Array, milestone: int, match_seed := 0, eligible: Callable = Callable(),
		stage_no := 1, tier_cards := {}, effect_pool: Array = [], level_map := {}) -> void:
	round_no = milestone
	stage = clampi(stage_no, 1, 3)
	_tier_cards = tier_cards
	_effect_pool = effect_pool
	_level_map = level_map
	_eligible_cb = eligible
	_rng.seed = match_seed ^ (milestone * 7919) ^ (stage * 104729)
	for row in rows:
		var id := int(row.id)
		if id < 0 or row.hp <= 0 or row.get("eliminated", false) or seats.has(id):
			continue
		seats[id] = row.duplicate(true)
	if stage == 3:
		lots = _make_effect_lots(seats.size())
	else:
		lots = _make_ship_lots(seats.size(), _all_tier_cards())
	for id: int in seats:
		var row: Dictionary = seats[id]
		if row.get("ai", false):
			_bots[id] = {"delay":_rng.randf_range(0.7, 3.8), "budget":mini(bid_limit(id), _rng.randi_range(5, 13)),
					"bait":_bots.size() % 3 == 1, "target":-1}
	# A patient bidder reserves a last-second attempt, still subject to all book rules.
	if _bots.size() >= 2:
		_bots[_bots.keys().back()].delay = DURATION - 1.7

func holding(id: int) -> int:
	for i in lots.size():
		if lots[i].leader == id and id >= 0:
			return i
	return -1

## Credit applies only to bids. Receipts settle against the original wallet.
func bid_limit(id: int) -> int:
	var seat: Dictionary = seats[id]
	return int(seat.coin) + int(seat.get("credit_limit", 0))

func bid(id: int, index: int, increment := 1) -> bool:
	if remaining <= 0 or not seats.has(id) or index < 0 or index >= lots.size():
		return false
	var lot := lots[index]
	if holding(id) >= 0 or increment != 1:
		return false
	if lot.price + increment > bid_limit(id):
		return false
	var old := int(lot.leader)
	# Keep the displaced quote with the lot even if that seat pivots elsewhere.
	# This is history only. Neither escrow nor dividends include the old bid.
	lot.previous_leader = old
	lot.previous_price = lot.price
	lot.leader = id
	lot.price += increment
	pool += increment
	var extension := maxf(0.0, GRACE - remaining)
	remaining += extension
	if _bots.has(old):
		_bots[old].delay = _rng.randf_range(0.85, 2.5)
	bid_accepted.emit(index, id, old, extension)
	return true

## Hamilton allocation. Inverse-HP weights, deterministic ties, no rounding sink.
func dividends() -> Dictionary:
	# The HP product is a common denominator for all six inverse-HP weights.
	var hp_product: int = 1
	for player: Dictionary in seats.values():
		hp_product *= int(player.hp)
	var weights: Dictionary[int, int] = {}
	var total: int = 0
	for id: int in seats:
		@warning_ignore("integer_division")
		weights[id] = hp_product / int(seats[id].hp)
		total += weights[id]
	var shares: Dictionary[int, int] = {}
	var remainders: Array[Dictionary] = []
	var left := pool
	for id: int in seats:
		var numerator: int = pool * weights[id]
		@warning_ignore("integer_division")
		shares[id] = numerator / total
		left -= shares[id]
		remainders.append({"id":id, "rem":numerator % total})
	remainders.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.id < b.id if a.rem == b.rem else a.rem > b.rem)
	for i in left:
		shares[remainders[i].id] += 1
	return shares

func tick(delta: float) -> void:
	if remaining <= 0.0 or delta <= 0.0:
		return
	remaining = maxf(0.0, remaining - delta)
	if remaining == 0.0:
		# Assign unbid lots for free. Void lost stock before sharing the proceeds.
		var free_seats: Array = []
		for id in seats:
			if holding(id) < 0:
				free_seats.append(id)
		for lot in lots:
			if lot.leader < 0 and not free_seats.is_empty():
				lot.leader = free_seats.pop_front()
			if lot.leader >= 0 and str(lot.get("kind", "ship")) == "ship" and reserve_ship.is_valid() and not reserve_ship.call(str(lot.ship.ship_key)):
				pool -= int(lot.price)
				lot.price = 0
				lot.leader = -1
		var returns := dividends()
		for id in seats:
			var index := holding(id)
			var won := lots[index] if index >= 0 else {}
			var paid := int(won.get("price", 0))
			receipts[id] = {"lot":won, "paid":paid, "dividend":returns[id],
					"balance":seats[id].coin - paid + returns[id]}
		settled.emit()
		return
	for id in _bots:
		var bot: Dictionary = _bots[id]
		bot.delay -= delta
		if bot.delay <= 0 and holding(id) < 0:
			bot.delay = _rng.randf_range(1.0, 2.6)
			_bid_ai(id, bot)

func _bid_ai(id: int, bot: Dictionary) -> void:
	var best := -INF
	var choice := -1
	var likes: Array = seats[id].get("likes", [])
	for i in lots.size():
		var lot := lots[i]
		var ship: Dictionary = lot.ship
		if lot.price >= bot.budget:
			continue
		var score: float = float(ship.get("cost", ship.get("tier", 2))) * 2.0 - lot.price * 0.85 + _rng.randf_range(0, 1.5)
		score += minf(likes.count(ship.faction_cn) * 2.5, 6.0)
		if i == bot.target:
			score += 2.0
		# Contest a cheap popular hull once, then pivot if the owner counters.
		if bot.bait and lot.leader >= 0 and lot.price < 4:
			score += 6.0
		if score > best:
			best = score
			choice = i
	if choice < 0:
		return
	if bid(id, choice, 1):
		bot.target = -1 if bot.bait else choice
		bot.bait = false
