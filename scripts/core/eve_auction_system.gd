extends RefCounted
class_name EveAuctionSystem

## One book for the entire room. Seat IDs never change when a player is eliminated.
## Only the current high bids count towards the pool. Wallets clear exactly once.
signal bid_accepted(lot: int, seat: int, displaced: int, extension: float)
signal settled

const ROUNDS := [4, 8, 11]
const DURATION := 24.0
const GRACE := 3.0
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
## Optional shared-stock reservation, before any dividends or receipts exist.
var reserve_ship: Callable
var _rng := RandomNumberGenerator.new()
var _bots := {}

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
	if round_no >= 11 and ships.size() < seats.size():
		var fallback := EveShipDatabase.by_cost(4)
		if eligible.is_valid():
			fallback = fallback.filter(eligible)
		# Fill only missing slots so every eligible flagship is still offered.
		while ships.size() < seats.size() and not fallback.is_empty():
			ships.append(fallback.pop_at(_rng.randi_range(0, fallback.size() - 1)))
	return ships

func _init(rows: Array, milestone: int, match_seed := 0, eligible: Callable = Callable()) -> void:
	round_no = milestone
	_rng.seed = match_seed ^ (milestone * 7919)
	for row in rows:
		var id := int(row.id)
		if id < 0 or row.hp <= 0 or row.get("eliminated", false) or seats.has(id):
			continue
		seats[id] = row.duplicate(true)
	var ships := _stage_pool(eligible)
	for id: int in seats:
		var row: Dictionary = seats[id]
		# Oversized standalone rooms can reuse a pool. Live stock stays unique.
		if ships.is_empty() and not eligible.is_valid():
			ships = _stage_pool(eligible)
		if not ships.is_empty():
			var ship: Dictionary = ships.pop_at(_rng.randi_range(0, ships.size() - 1))
			var mod: Dictionary = MODULES[lots.size() % MODULES.size()]
			lots.append({"ship":ship, "module":mod, "price":0, "leader":-1,
					"previous_leader":-1, "previous_price":0})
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
			if lot.leader >= 0 and reserve_ship.is_valid() and not reserve_ship.call(str(lot.ship.ship_key)):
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
		var score: float = float(ship.cost) * 2.0 - lot.price * 0.85 + _rng.randf_range(0, 1.5)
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
