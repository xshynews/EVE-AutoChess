extends RefCounted

## A seat owns all AI state. Use the match's seat, print ledger and seeded RNG.
## After income, on_round_start and on_prep_start, call take_turn once, then
## prepare_combat as usual. For the scene's existing opponent wallets and
## the same paid upgrade_commander path as the human player,
## AI.prepare_enemy(s, _match, rng).
const MATCH_SYSTEMS := preload("res://scripts/starchess/sc_match_systems.gd")
const CMDS_KITS := preload("res://scripts/starchess/sc_commander_kits.gd")
const KEYWORD_ENGINE := preload("res://scripts/starchess/sc_keyword_engine.gd")
const ADAPTER := preload("res://scripts/starchess/sc_ship_adapter.gd")
const EQUIPMENT := preload("res://scripts/data/sc_equip_table.gd")
const SUPPORT_FX := preload("res://scripts/starchess/sc_support_effects.gd")

const SHOP_SLOTS := 4
const PROMOTE_BY := [2, 4, 6, 9, 12]
const MAX_SHOP_ACTIONS := 64
const MAX_HAND_ACTIONS := 96
## 与玩家 45 秒备战可操作数相当：每回合改变盘面的动作总数上限（买/刷/升/上阵/打牌）。
const MAX_TURN_ACTIONS := 10


static func _budget_left(stats: Dictionary) -> bool:
	return int(stats.get("actions", 0)) < MAX_TURN_ACTIONS


static func _spend_action(stats: Dictionary) -> void:
	stats["actions"] = int(stats.get("actions", 0)) + 1

# T2 names use the base print ID. Off-empire weights are deliberate. In the
# live engine Kestrel buys rolls, while Rupture and Maelstrom supply cores.
const PRIORITY := {
	"艾玛": {
		"punisher":14, "inquisitor":18, "executioner":12, "coercer":29,
		"augoror":36, "maller":25, "omen":15, "harbinger":25, "prophecy":20,
		"apocalypse":40, "abaddon":39, "armageddon":12,
	},
	"加达里": {
		"kestrel":23, "bantam":20, "cormorant":12, "corax":11, "moa":13,
		"osprey":31, "drake":29, "ferox":18, "raven":36, "scorpion":43, "rokh":26,
		"rupture":39, "talwar":24, "maelstrom":36,
	},
	"盖伦特": {
		"navitas":28, "incursus":17, "algos":27, "catalyst":21, "thorax":35,
		"vexor":19, "exequror":15, "brutix":24, "myrmidon":31,
		"megathron":39, "hyperion":34, "dominix":14,
	},
	"米玛塔尔": {
		"burst":27, "slasher":16, "talwar":19, "thrasher":9, "rupture":35,
		"stabber":17, "scythe":15, "cyclone":20, "hurricane":35, "typhoon":16,
		"tempest":38, "maelstrom":43,
	},
}
const LISTENERS := ["apocalypse", "augoror", "omen", "drake", "cormorant", "bantam",
	"navitas", "incursus", "megathron", "algos", "catalyst", "thorax", "maelstrom", "tempest"]


static func _home(s: Dictionary) -> String:
	var commander: Variant = s.get("commander", "")
	if commander is Dictionary:
		if commander.has("empire_cn"):
			return str(commander.empire_cn)
		commander = commander.get("empire", commander.get("flow", commander.get("id", "")))
	for row: Dictionary in CMDS_KITS.NAMED:
		if commander in [row.id, row.flow, row.name, row.empire, row.empire_cn]:
			return row.empire_cn
	return str(s.get("empire_cn", ""))


static func _scout(s: Dictionary) -> Dictionary:
	var fleet: Array = s.units
	var view := {"home":_home(s), "ids":{}, "summons":{}, "counts":{}, "prep":0, "entries":0, "logistics":0,
		"cores":0, "diverse":false, "ranged_bonus":false,
		"amarr_prep":0, "merge":ADAPTER.MERGE_BONUS, "multiple":0, "six":false, "charge":false}
	for support: Dictionary in s.get("supports", []):
		var effect: Dictionary = support.effect
		if effect.kind == "refit":
			view.merge += effect.merge_delta
		if effect.has("multiple"):
			view.multiple = effect.multiple
		if effect.has("same_faction") and effect.kind == "battle_start":
			view.six = true
		if effect.has("level_per_matching_ship"):
			view.charge = true
		if effect.has("min_factions"):
			view.diverse = true
		if effect.has("back_rows"):
			view.ranged_bonus = true
	for i in fleet.size():
		var u: Dictionary = fleet[i]
		if u.get("summon", false):
			view.summons[u.id] = true
		else:
			view.ids[u.id] = i
		var faction := str(u.get("faction_cn", ""))
		view.counts[faction] = int(view.counts.get(faction, 0)) + 1
		if KEYWORD_ENGINE._has_prep(u):
			view.prep += 1
			view.amarr_prep += int(faction == "艾玛")
		view.entries += int(KEYWORD_ENGINE._entry(u))
		view.logistics += int(u.get("logistics", false))
		match u.id:
			"rupture": view.cores += 2
			"hurricane": view.cores += 6 if u.get("t2", false) else 3
			"burst": view.cores += 4 if u.get("t2", false) else 1
	if view.ids.has("incursus"):
		view.merge += 1
	return view


# Comparable value of keeping this hull on the board. Include the engine it
# enables as well as the sunk levels that a replacement would throw away.
static func _value(u: Dictionary, view: Dictionary) -> int:
	var id: String = u.id
	var faction := str(u.get("faction_cn", ""))
	var count: int = view.counts.get(faction, 0)
	var priority: Dictionary = PRIORITY.get(view.home, {})
	var score := 13 * int(u.tier) + int(priority.get(id, 0))
	if faction == view.home:
		score += 15 + mini(count, 5)
	# Preps and effect cards trigger across empires. Pay for complementary
	# hulls when the actual fleet can drive their listeners every round.
	if faction != view.home:
		match id:
			"augoror": score += 36 + mini(36, 9 * int(view.prep))
			"coercer": score += 48 if view.prep > 0 or view.ids.has("augoror") else 29
			"inquisitor": score += 26 if view.amarr_prep == 0 else 37
			"algos":
				if view.cores > 0:
					score += 38 + mini(40, 8 * int(view.cores))
			"thorax":
				if view.ids.has("algos") and view.cores > 0: score += 47
			"rupture":
				if view.ids.has("algos") or view.ids.has("augoror"): score += 26
			"maller":
				if view.ids.has("augoror") or view.amarr_prep > 0: score += 40
	if view.diverse and view.counts.size() < 3 and count == 0:
		score += 48
	if view.ranged_bonus and not u.get("logistics", false) and int(u.get("range", 1)) >= 3:
		score += 9
	if u.has("module"):
		score += 8
	if u.get("logistics", false):
		score += 5 if view.logistics < 2 else -6
	match id:
		"harbinger":
			score += mini(24, 8 * int(view.amarr_prep))
		"augoror", "abaddon", "apocalypse":
			score += mini(24, 6 * int(view.prep))
		"coercer", "inquisitor", "maller", "punisher":
			if view.ids.has("augoror") or view.ids.has("harbinger"):
				score += 12
		"drake", "cormorant":
			score += 3 * int(view.entries)
		"scorpion", "osprey":
			score += 10 if view.ids.has("osprey" if id == "scorpion" else "scorpion") else 0
		"rupture", "talwar", "maelstrom":
			score += 9 if view.ids.has("tempest") or view.ids.has("stabber") else 0
		"burst", "hurricane", "tempest":
			score += 3 * mini(count, 5)
		"algos", "catalyst", "thorax", "navitas":
			if view.ids.has("brutix") or view.ids.has("myrmidon") or (id != "navitas" and view.ids.has("navitas")):
				score += 18
		"brutix", "myrmidon", "vexor":
			if view.ids.has("thorax") or view.ids.has("algos"):
				score += 11
	score += mini(75, 2 * (int(u.get("level", 1)) - 1))
	score += mini(30, int(u.get("perm_armor_dmg", 0)) >> 2) + mini(25, roundi(50 * float(u.get("perm_atk_speed", 0.0))))
	if view.charge and "预备" in u.get("keywords", []):
		score += 25
	score += 6 * int(u.get("tech_progress", 0)) + 18 * int(u.get("t2", false))
	return score


static func _replacement_gain(u: Dictionary, outgoing: Dictionary, view: Dictionary) -> int:
	var gain := _value(u, view) - _value(outgoing, view)
	var faction := str(u.get("faction_cn", ""))
	var old_faction := str(outgoing.get("faction_cn", ""))
	if faction != old_faction:
		var before: int = view.counts.get(faction, 0)
		var lost: int = view.counts.get(old_faction, 0)
		if view.six:
			gain += 55 * (int(before == 5) - int(lost == 6))
		if view.diverse and view.counts.size() == 3 and before > 0 and lost == 1:
			gain -= 70
		if view.multiple > 0:
			var n: int = view.counts.get("加达里", 0)
			var after := n + int(faction == "加达里") - int(old_faction == "加达里")
			gain += 45 * (int(after > 0 and after % view.multiple == 0) - int(n > 0 and n % view.multiple == 0))
	return gain


static func _weakest(s: Dictionary, view: Dictionary, incoming: Dictionary) -> int:
	var weakest := -1
	var lowest := 100000
	for i in s.units.size():
		var u: Dictionary = s.units[i]
		if u.get("summon", false) or u.get("copies", 1) <= 0:
			continue
		var score := -_replacement_gain(incoming, u, view)
		if score < lowest:
			lowest = score
			weakest = i
	return weakest


# A quote never reserves a print. Scout the live stock, subtracting our own
# copies from the original print run to estimate rivals' commitment.
static func _bid(s: Dictionary, systems: MATCH_SYSTEMS, u: Dictionary, view: Dictionary) -> int:
	var id: String = u.id
	var left: int = systems.pool.get(id, 0)
	if left <= 0 or view.summons.has(id):
		return -1
	var run: int = MATCH_SYSTEMS.PRINT_COUNTS[u.tier]
	var score := _value(u, view)
	if view.ids.has(id):
		var dst: Dictionary = s.units[view.ids[id]]
		var remaining := maxi(1, run - int(dst.get("copies", 1)))
		var progress: int = dst.get("tech_progress", 0)
		var level: int = dst.get("level", 1)
		score = 33 + (score >> 1)
		if not dst.get("tech_upgraded", false):
			if progress >= 2:
				score += 110 if id == "abaddon" else 76
			elif left < 3 - progress:
				score -= 28
			else:
				score += 19 * progress + roundi(14.0 * left / remaining)
		for threshold: int in [10, 40, 100]:
			if level < threshold and level + view.merge >= threshold:
				score += 26 if threshold == 10 else 50
		if id in ["burst", "rupture", "hurricane", "augoror", "algos", "thorax", "kestrel", "apocalypse"]:
			score += 12
		if id == "rupture" and not dst.get("t2", false):
			score += 22
		if view.ids.has("navitas") and s.get("merges_this_round", 0) == 0:
			score += 18
		return score
	if s.units.size() >= systems.board_capacity(s):
		var worst := _weakest(s, view, u)
		if worst < 0:
			return -1
		var improvement := _replacement_gain(u, s.units[worst], view)
		if improvement < 8:
			return -1
		score = 41 + improvement
	else:
		score += 24 if s.units.size() < 3 or view.home == "米玛塔尔" else 13
	return score - roundi(14.0 * (run - left) / run)


static func _select_reward(request: Dictionary, rng: RandomNumberGenerator,
		s: Dictionary, systems: MATCH_SYSTEMS) -> Dictionary:
	if request.ids.size() <= 1:
		return systems.draw_ship(request, rng)
	var view := _scout(s)
	var best := -2
	var pick := ""
	for id: String in request.ids:
		if systems.pool.get(id, 0) <= 0:
			continue
		var score := _bid(s, systems, ADAPTER.find_card(id), view)
		if score > best:
			pick = id
			best = score
	return systems.draw_ship({"ids":[pick]}, rng)


static func _sell(s: Dictionary, systems: MATCH_SYSTEMS, index: int, hand: bool,
		rng: RandomNumberGenerator, stats: Dictionary) -> bool:
	var card: Dictionary = s.hand[index] if hand else s.units[index]
	if systems.salvage(s, index, hand, rng) <= 0:
		return false
	if not hand:
		KEYWORD_ENGINE.on_board_salvage(s, card, rng)
	stats.salvaged = int(stats.get("salvaged", 0)) + 1
	return true


static func _place(s: Dictionary, systems: MATCH_SYSTEMS, index: int, same: int,
		rng: RandomNumberGenerator) -> bool:
	var card: Dictionary = s.hand[index]
	var cell := Vector2i(7, 5)
	if same < 0:
		for n in 22:
			cell = Vector2i(7 + int(n >= 11), (5 + n) % 11)
			if not s.units.any(func(u: Dictionary) -> bool: return u.cell == cell):
				break
	# Keep the merge target indexed until every listener has seen the spent card.
	if not systems.deploy_from_hand(s, index, cell, rng, same >= 0):
		return false
	if same < 0:
		KEYWORD_ENGINE.on_deploy(s, s.units.size() - 1, rng)
		return true
	var unit: Dictionary = s.units[same]
	KEYWORD_ENGINE.on_merge(s, same, rng, card)
	if s.has("kit"):
		CMDS_KITS.on_merge(s.kit, unit, card)
	if card.has("module"):
		unit.atk += card.module_power
		unit.module_power = int(unit.get("module_power", 0)) + int(card.module_power)
		unit.module = "%s · %s" % [unit.module, card.module] if unit.has("module") else card.module
	if systems.finish_t2_return(s):
		# Replay immediately, before a new draw can take the freed cell.
		var returned: int = s.hand.find_custom(func(u): return is_same(u,unit))
		if not systems.deploy_from_hand(s, returned, unit.cell, rng):
			return false
		KEYWORD_ENGINE.on_deploy(s, s.units.size() - 1, rng)
	return true


static func _deploy_hand(s: Dictionary, systems: MATCH_SYSTEMS, rng: RandomNumberGenerator,
		stats: Dictionary) -> void:
	if s.get("deploy_locked", false):
		return
	# Deploy listeners before entries and merges. A merge may draw more cards.
	for action in MAX_HAND_ACTIONS:
		if s.hand.is_empty() or not _budget_left(stats):
			return
		var view := _scout(s)
		var full: bool = s.units.size() >= systems.board_capacity(s)
		var worst := -1
		var choice := -1
		var best := -1
		for i in s.hand.size():
			var candidate: Dictionary = s.hand[i]
			# A non-print machine can share a hull ID. The engine's ordinary
			# same-ID merge must never consume a real print into that summon.
			if view.summons.has(candidate.id):
				continue
			# Round-start support effects can also return an upgraded ship.
			if not full and candidate.get("tech_upgraded", false):
				choice = i
				break
			var value := _value(candidate, view)
			if view.ids.has(candidate.id):
				value += 160
			else:
				if full:
					var swap := _weakest(s, view, candidate)
					if swap < 0 or _replacement_gain(candidate, s.units[swap], view) < 8:
						continue
				if candidate.id in LISTENERS:
					value += 300
			if value > best:
				best = value
				choice = i
		if choice < 0:
			# salvage_amount also excludes the Motherhive and non-print summons.
			var sellable: int = s.hand.find_custom(func(u): return systems.salvage_amount(s, u) > 0)
			if sellable < 0 or not _sell(s, systems, sellable, true, rng, stats):
				return
			_spend_action(stats)
			continue
		var same: int = view.ids.get(s.hand[choice].id, -1)
		if full and same < 0:
			worst = _weakest(s, view, s.hand[choice])
			if not _sell(s, systems, worst, false, rng, stats):
				return
		var played_id: String = s.hand[choice].id
		if not _place(s, systems, choice, same, rng):
			s.ai_guard_hit = true
			return
		_spend_action(stats)
		if same >= 0:
			stats.get_or_add("merged", []).append(played_id)
	if not s.hand.is_empty():
		s.ai_guard_hit = true


static func _draft(s: Dictionary, systems: MATCH_SYSTEMS, rng: RandomNumberGenerator,
		stats: Dictionary) -> void:
	for pending in s.pending_support_drafts.size():
		var offers: Array = s.pending_support_drafts[0].offers
		var choice := choose_best_support_card(s, offers, s.support_refresh_left > 0)
		if choice < 0:
			if systems.refresh_support_draft(s, rng):
				stats.refreshed += 1
			choice = choose_best_support_card(s, s.pending_support_drafts[0].offers, false)
		if systems.pick_support_offer(s, choice, rng).is_empty():
			s.ai_guard_hit = true
			return
		stats.drafts += 1


static func _shop(s: Dictionary, systems: MATCH_SYSTEMS, rng: RandomNumberGenerator,
		stats: Dictionary, paid_levels: bool) -> void:
	if s.get("deploy_locked", false):
		return
	for action in MAX_SHOP_ACTIONS:
		if s.ai_guard_hit or not _budget_left(stats):
			return
		var view := _scout(s)
		var cost := systems.upgrade_cost(s) if paid_levels else -1
		var remaining := int(PROMOTE_BY[s.level - 1]) - int(s.round) if cost >= 0 else 0
		var critical: bool = s.hp <= 12 + floori(s.round / 4.0)
		var reserve := maxi(0, cost - maxi(remaining, 0) * systems.energy_income(s.round + 1)) if not critical else 0
		var best := -1
		var index := -1
		var hold := false
		for i in s.offers.size():
			var offer: Dictionary = s.offers[i]
			if offer.is_empty():
				continue
			var price := systems.shop_cost(s, i, int(offer.get("buy_cost", 0)) if offer.get("is_effect_card", false) else 3)
			if price > s.coins:
				if view.ids.has(offer.id) and systems.pool.get(offer.id, 0) > 0:
					var dst: Dictionary = s.units[view.ids[offer.id]]
					if dst.get("tech_progress", 0) == 2:
						hold = true
				continue
			var bid := 10 * int(offer.tier) if offer.get("is_effect_card", false) else _bid(s, systems, offer, view)
			if bid < 0:
				continue
			bid += (3 - price) * 9
			# Spend the promotion reserve only for a breakthrough or to
			# avoid fielding an empty fleet. Promotions improve the next roll.
			if s.coins - price < reserve and bid < 125 and s.units.size() >= 2:
				continue
			if bid > best:
				best = bid
				index = i
		var can_level: bool = cost >= 0 and s.coins >= cost
		if can_level and (cost == 0 or (best < 125 and s.units.size() >= 2 and (
				remaining <= 0 or s.coins >= cost + 3 or s.units.size() >= systems.board_capacity(s)))):
			if not systems.upgrade_commander(s, rng):
				return
			stats.upgrades += 1
			_spend_action(stats)
			_draft(s, systems, rng, stats)
			_deploy_hand(s, systems, rng, stats)
			stats.tactics += play_tactics(s, systems, rng, true, stats)
			continue
		# Take high value quotes before searching. Free Track still costs an action.
		var cash: int = s.coins - reserve
		if hold and index < 0 and not critical:
			s.shop_locked = true
			return
		var free: bool = bool(s.get("free_track_active", false)) or s.free_rerolls > 0
		var can_roll: bool = free or cash >= 1 + systems.shop_cost(s, -1)
		var threshold := 65 if free else 54
		if s.units.size() >= systems.board_capacity(s):
			threshold += 12
		if can_roll and best < threshold and (free or stats.rerolls < 6):
			if not systems.reroll_shop(s, SHOP_SLOTS, rng):
				return
			stats.rerolls += 1
			_spend_action(stats)
			continue
		if index < 0 or (best < 46 and s.units.size() >= 3 and not critical):
			return
		if not systems.buy_ship(s, index, rng):
			return
		stats.bought += 1
		_spend_action(stats)
		_deploy_hand(s, systems, rng, stats)
	s.ai_guard_hit = true


static func _fit_board(s: Dictionary, systems: MATCH_SYSTEMS, stats: Dictionary) -> void:
	_position(s)
	var gear := plan_forging_and_mounts(s, systems)
	stats.forged += gear.forged
	stats.mounted += gear.mounted
	stats.unmounted += gear.unmounted


## The scene credits AI wallets inside the auction only. Fill in the normal
## round income here without paying a second time after an auction or preview.
static func prepare_enemy(s: Dictionary, systems: MATCH_SYSTEMS,
		rng: RandomNumberGenerator) -> Dictionary:
	if s.round > 1 and s.get("ai_round", 0) < s.round and s.get("auction_reward_round", 0) != s.round \
			and s.hp > 0 and not s.get("eliminated", false):
		s.coins += systems.energy_income(s.round)
	return take_turn(s, systems, rng)


## Buy promotions with the same wallet, XP and cost curve as the player.
## The caller can supply a freshly rolled shop. Otherwise open a new one,
## except for a shop explicitly carried over by locking it last turn.
static func take_turn(s: Dictionary, systems: MATCH_SYSTEMS, rng: RandomNumberGenerator) -> Dictionary:
	var stats := {"bought":0, "upgrades":0, "drafts":0, "refreshed":0, "rerolls":0,
		"salvaged":0, "tactics":0, "forged":0, "mounted":0, "unmounted":0, "guard_hit":false}
	if s.get("eliminated", false) or s.hp <= 0 or s.get("ai_round", 0) >= s.round:
		return stats
	s.ai_round = s.round
	s.ai_guard_hit = false
	s.get_or_add("events", [])
	var draw: Callable = s.get("draw_ship_fn", systems.draw_ship)
	s.draw_ship_fn = _select_reward.bind(s, systems)
	# Some support callbacks (e.g. spend) have no RNG parameter.
	var previous_rng: RandomNumberGenerator = systems.get("support_rng")
	if previous_rng != null:
		systems.set("support_rng", rng)
	var locked: bool = s.get("shop_locked", false)
	s.shop_locked = false
	if not s.has("offers") or (not locked and is_same(s.offers, s.get("ai_old_offers"))):
		systems.refresh_shop(s, SHOP_SLOTS, rng, true)
	_draft(s, systems, rng, stats)
	_deploy_hand(s, systems, rng, stats)
	stats.tactics += play_tactics(s, systems, rng, true, stats)
	_shop(s, systems, rng, stats, true)
	_fit_board(s, systems, stats)
	# Coercer and Algos care who is wearing the most items. Resolve tactics
	# with gear in place, and re-evaluate for newly drawn ships and equipment.
	var played := play_tactics(s, systems, rng, false, stats)
	stats.tactics += played
	if not s.get("pending_support_drafts", []).is_empty():
		_draft(s, systems, rng, stats)
		_deploy_hand(s, systems, rng, stats)
	if played > 0:
		_deploy_hand(s, systems, rng, stats)
		_fit_board(s, systems, stats)
	s.draw_ship_fn = draw
	if previous_rng != null:
		systems.set("support_rng", previous_rng)
	s.ai_old_offers = s.offers
	s.energy = s.coins
	stats.guard_hit = s.ai_guard_hit
	return stats


# Drafts are quotes. Only pick_support_offer / refresh_support_draft may
# consume one. Resolve IDs against the live rules (some names repeat).
static func choose_best_support_card(seat_state: Dictionary, options: Array, can_refresh: bool) -> int:
	var best := -INF
	var choice := -1
	var home := _home(seat_state)
	for i in options.size():
		var offer: Dictionary = options[i]
		var id := str(offer.get("id", ""))
		if SUPPORT_FX.Table.is_disabled(offer): continue
		if id.begins_with("sp_") and not SUPPORT_FX.RULES.has(id): continue
		var card: Dictionary = offer if offer.has("effect") else SUPPORT_FX.definition(id)
		if not card.has("effect"): continue
		if seat_state.get("supports", []).any(func(c: Dictionary) -> bool: return c.id == id): continue
		var score := _draft_score(seat_state, card.effect, home)
		if choice < 0 or score > best:
			best = score
			choice = i
	if can_refresh and int(seat_state.get("support_refresh_left", 1)) > 0 and options.size() == 3 and best < 0.0:
		return -1
	return choice


static func _draft_faction(unit: Dictionary) -> String:
	var faction := str(unit.get("faction_cn", unit.get("faction", unit.get("empire", ""))))
	return MATCH_SYSTEMS.EMPIRES.get(faction, faction)


static func _draft_score(s: Dictionary, e: Dictionary, home: String) -> float:
	var kind := str(e.get("kind", ""))
	if kind == "" or (kind == "keyword" and not e.has("keyword")): return -INF
	# Wild Veil cloaks both teams and denies even friendly effects for 10s.
	# In particular, an untargetable Stabber cannot apply its own speed
	# stacks, which the live combat skill assumes succeeded. Prefer a redraw
	# or any other viable pick, even when the Stabber is on another team.
	if kind == "wild_veil": return -250.0
	var hp := int(s.get("hp", 60))
	var coins := int(s.get("coins", 0))
	var level := int(s.get("level", 1))
	var life := int(e.get("initial_hp", 0)) + int(e.get("hp", 0) if kind == "grant" else 0)
	if life < 0 and hp + life <= 10: return -1000.0 + life
	var faction := str(e.get("faction", ""))
	if e.has("ship_id") or e.has("initial_ship") or e.has("ship"):
		faction = _draft_faction(ADAPTER.find_card(e.get("ship_id", e.get("initial_ship", e.get("ship", "")))))
	if kind in ["strategy", "strategy_upgrade", "replicate"]: faction = "盖伦特"
	if e.has("royalty") or e.has("royalty_per_commander_level") or e.has("initial_royalty") \
			or kind in ["steal_royalty", "royalty_exchange", "royalty_attribute", "extra_prep"]:
		faction = "艾玛"
	var gear: Dictionary = EQUIPMENT.ITEMS.get(e.get("equip", ""), {})
	if gear.get("restrict", "") in ["仅加达里", "仅三分"]: faction = "加达里"
	var units: Array = s.get("units", [])
	var counts := {}
	var matching := 0
	var high := 0
	var t2 := 0
	var equipped := 0
	var total_level := 0
	for u: Dictionary in units:
		var empire := _draft_faction(u)
		counts[empire] = int(counts.get(empire, 0)) + 1
		if e.get("keyword", "") in u.get("keywords", []): matching += 1
		if int(u.get("tier", 1)) >= 4: high += 1
		if u.get("t2", false): t2 += 1
		if u.get("equips", []).size() >= 2: equipped += 1
		total_level += int(u.get("level", 1))
	var aligned := int(counts.get(faction, 0))
	var score := 8.0
	if not faction.is_empty():
		# A splash is still useful if the board actually supports it.
		if faction != home and aligned == 0: return -50.0 + int(e.get("ships", 0)) * 5.0 + int(e.get("coins", 0))
		score += (30.0 if faction == home else -10.0) + 5.0 * mini(5, aligned)
	if e.has("keyword"):
		score += 8.0 * matching
		if (home == "米玛塔尔" and e.keyword in ["预备", "殉爆"]) or (home == "加达里" and e.keyword == "入场"):
			score += 15.0
	if kind == "commander_guard": score += float(e.amount) * (54.0 if hp <= 20 else 9.0)
	if life > 0: score += mini(60 - hp, life) * (17.0 if hp <= 20 else 2.0)
	if life < 0: score += life * (3.0 if hp <= 40 else 1.4)
	# Value cash most before level six and below a ship's purchase price.
	var cash := int(e.get("initial_coins", 0))
	if kind in ["grant", "interest"]: cash += int(e.get("coins", 0))
	score += cash * (5.0 if coins < 3 else (3.0 if level < 6 else 1.5))
	score += 9.0 * (int(e.get("ships", 0)) + int(e.get("initial_ships", 0)) + int(e.get("vouchers", 0)))
	score += 28.0 * int(e.get("capacity", 0))
	match kind:
		"bonus_core", "lucky_core", "core_power", "core_appreciation", "shared_wealth":
			score += 65.0 if home in ["米玛塔尔", "加达里"] else 8.0
		"star_origin", "headhunter": score += 89.0
		"guardian", "first_in_class", "extra_prep", "same_tier_training": score += 58.0
		"replicate", "strategy_upgrade", "double_entry", "extra_entry", "prep_speed":
			score += 28.0
		"risk_chest", "tier_exchange", "faction_deployment", "random_acquisition":
			score += 32.0
		"core_machine": return -200.0 # Shares a hull ID with a real Tristan.
		"liquidate", "scrap_lowest", "cash_out", "rift", "prismatic_core":
			return -70.0
		"grant":
			if not gear.is_empty(): score += 39.0 + 4.0 * int(gear.quality)
			match str(e.get("token", "")):
				"copy_fleet": score += 14.0 * units.size()
				"clone_time", "accel_upgrade", "five_ships": score += 44.0
				"equip_box": score += 23.0
		"target_ship":
			if e.has("match_nearest_faction_level") and aligned < 2: return -20.0
			score += 2.5 * int(e.get("level", 0)) + 1.3 * int(e.get("extra_level", 0))
			if (e.has("copies") or e.has("grant_same_faction") or e.has("matching_equips")): score += 54.0
		"target_cell", "refit": score += 64.0
		"deploy_missing":
			var base_cap := int(MATCH_SYSTEMS.BASE_BOARD_CAP[clampi(level, 1, MATCH_SYSTEMS.BASE_BOARD_CAP.size()) - 1])
			score += 82.0 if units.size() < base_cap + int(s.get("capacity_bonus", 0)) else -17.0
		"buy_capacity": return -42.0 # This policy only spends free tactics.
		"battle_start":
			if e.has("multiple") and (aligned == 0 or aligned % int(e.multiple) != 0): return -18.0
			if e.has("min_factions"): score += 90.0 if counts.size() >= int(e.min_factions) - 1 else -30.0
			if e.has("same_faction"): score += 74.0 if int(counts.get(home, 0)) >= int(e.same_faction) else -24.0
			if e.has("min_count"): score += 56.0 if high >= int(e.min_count) else 8.0
			if e.has("low_only_copy"): score += 42.0 if high == 0 else -35.0
			if e.has("min_rank"): score += 26.0 if int(s.get("rank", 1)) >= int(e.min_rank) else -15.0
			if e.has("min_equips"): score += 15.0 * equipped + 20.0 * int(e.get("initial_base_equip", 0))
			if e.has("t2"): score += 14.0 * t2
			if (e.has("distribute_temp_level") or e.has("temp_equips")): score += 44.0
			score += 12.0 * int(e.get("perm_level", 0)) + float(e.get("temp_level", 0))
		"round_start":
			if e.has("hp"): score += 58.0 if hp <= 20 else 21.0
			if e.has("ships"): score += 37.0
			if e.has("level_per_matching_ship"): score += 6.0 * matching * matching if matching > 0 else -45.0
			if (e.has("free_rerolls") or e.has("xp")): score += 32.0
		"win": score += 60.0 if e.has("copy_highest_level") else (22.0 if s.get("last_win", false) else 7.0)
		"merge", "strategy", "faction_level", "fleet_attacks": score += 28.0
		"interest": score += 9.0 * floori(float(coins + cash) / float(e.per_coins))
		"shop_discount", "auto_refresh", "spend", "purchases": score += 25.0 if level < 6 else 12.0
		"commander_level", "loss_reward":
			if e.get("reward", {}).has("cost_range"): return -42.0
			score += 24.0 if level < 6 else -22.0
		"prep_total_level": score += 4.0 * int(e.xp) if total_level >= int(e.threshold) else 9.0
		"play_ship": score += 33.0 if e.has("grant_same_tier") else 14.0
		"play_t2": score += 10.0 * t2
		"basic_attack": score += 38.0 if e.has("back_rows") else 24.0
		"ship_level": score += 19.0
		"market", "credit": score -= 18.0
	return score


# Plan on shallow unit copies with independent slots. Keep bound items in the
# copies and run the same eligibility test used by the player for each fit.
static func _gear_profile(u: Dictionary, home: String) -> Dictionary:
	var cell: Vector2i = u.get("cell", Vector2i(int(u.get("row", 0)), 0))
	var tier := int(u.get("tier", 1))
	var level := ADAPTER.effective_level(u)
	var role := str(u.get("role", ""))
	var logistics := bool(u.get("logistics", false)) or role == "后勤"
	var front := cell.x == 7 or cell.x == 0
	var hp := float(u.get("hp", int(u.get("shield", 0)) + int(u.get("armor", 0))))
	var ehp := (hp * (1.0 + 0.10 * (level - 1)) + float(u.get("salvage_armor", 0))) / maxf(0.2, 1.0 - float(u.get("perm_guard", 0)))
	var dps := float(u.get("atk", 0)) * (1.0 + 0.05 * (level - 1))
	var affinity := 5.0 if _draft_faction(u) == home else 0.0
	var tank := minf(36.0, 0.6 * sqrt(ehp)) + (42.0 if front else 0.0) + (12.0 if tier >= 3 else 0.0)
	if role == "防御型" or "接敌" in u.get("keywords", []): tank += 10.0
	var attack := minf(38.0, 2.1 * sqrt(dps)) + (21.0 if u.get("t2", false) else 0.0)
	if level >= 40: attack += 25.0
	if role == "攻击型": attack += 13.0
	if u.get("weapon", "") in ["混合炮", "导弹", "激光炮", "射弹炮"]: attack += 5.0
	var utility := (93.0 if logistics else 0.0) + tier * 2.0 + minf(12.0, level * 0.25)
	var fit := u.duplicate()
	fit.equips = []
	return {"fit":fit, "tank":tank + affinity, "attack":attack + affinity, "utility":utility + affinity,
		"level":level, "front":front, "logistics":logistics}


static func _gear_role(item: Dictionary) -> String:
	var p: Dictionary = item.params
	if item.type == "防御装备": return "tank"
	for tag: String in ["max_hit_ratio", "heal_pct", "round_end_armor", "battle_start_shield", "periodic_shield",
			"per_enemy_armor", "death_target_hp", "dmg_reduce", "first_cc_shield"]:
		if p.has(tag): return "tank"
	for tag: String in ["cap_regen", "aura_cap_regen", "cap_delta", "cap_init", "cap_on_hit", "hit_aura_heal",
			"split_heal", "faction_hp_pct", "block_top_casters"]:
		if p.has(tag): return "utility"
	return "attack"


static func _gear_score(profile: Dictionary, role: String, p: Dictionary) -> float:
	var score := float(profile[role])
	if role != "utility" and profile.logistics: score -= 28.0
	if role == "utility" and p.has("cap_regen"): score += 16.0
	if p.has("cap_on_hit") and profile.front: score += 10.0
	if p.has("stun_top_level") and profile.level >= 30: score += 24.0
	if p.has("shred") and (profile.fit.id == "stabber" or profile.fit.get("atk_interval", 1.0) < 1.0):
		score += 25.0
	if p.has("basic_hp_steal") and int(profile.fit.get("range", 1)) <= 1: score += 25.0
	if p.has("basic_guard") or p.has("hp_pct"): score += 10.0
	if p.has("battle_start_shield"): score += minf(17.0, 0.3 * int(profile.level))
	if p.has("reflect_true") and int(profile.level) >= 40: score += 14.0
	if p.has("atk_speed") or p.has("crit_dmg"): score += 11.0
	if p.has("basic_weak_targets") and int(profile.level) >= 40: score += 16.0
	if p.has("repeat_cast") and profile.logistics: score += 95.0
	if p.has("per_enemy_armor") and not profile.front: score -= 35.0
	return score


static func _gear_assign(job: Dictionary, profiles: Array[Dictionary], systems: MATCH_SYSTEMS) -> void:
	var branches: Array = EQUIPMENT.FORGE_GRAPH.get(job.id, [job.id])
	var best := -INF
	for target: String in branches:
		var gear: Dictionary = EQUIPMENT.ITEMS[target]
		var role := _gear_role(gear)
		for i in profiles.size():
			var profile := profiles[i]
			if profile.fit.equips.size() >= MATCH_SYSTEMS.EQUIP_CAP: continue
			if profile.fit.id == "stabber" and gear.params.has("fatal_cloak_sec"): continue
			var score := _gear_score(profile, role, gear.params)
			if i == job.owner: score += 1.0
			if score <= best or not systems.can_equip(profile.fit, gear).ok: continue
			best = score
			job.receiver = i
			job.target = target
	if int(job.receiver) >= 0:
		profiles[job.receiver].fit.equips.append(EQUIPMENT.ITEMS[job.target])


## Reevaluate removable gear as carries evolve. Reserve restrictive and rare
## pieces before flexible recipes, then commit only moves that changed.
static func plan_forging_and_mounts(seat_state: Dictionary, systems: MATCH_SYSTEMS = null) -> Dictionary:
	var result := {"forged":0, "mounted":0, "unmounted":0}
	var units: Array = seat_state.get("units", [])
	if units.is_empty(): return result
	var rack: Array = seat_state.get_or_add("armory", [])
	var profiles: Array[Dictionary] = []
	var jobs: Array[Dictionary] = []
	var mounts: Array[Dictionary] = []
	var home := _home(seat_state)
	for owner in range(-1, units.size()):
		if owner >= 0: profiles.append(_gear_profile(units[owner], home))
		var slots: Array = rack if owner < 0 else units[owner].get("equips", [])
		for slot in slots.size():
			var entry: Variant = slots[slot]
			var id := str(entry.get("id", "")) if entry is Dictionary else str(entry)
			var gear: Dictionary = EQUIPMENT.ITEMS.get(id, {})
			if gear.is_empty() or (owner >= 0 and gear.noRemove):
				if owner >= 0: profiles[owner].fit.equips.append(entry)
				continue
			var priority := int(gear.quality) * 2 + int(gear.restrict != "")
			var job := {"owner":owner, "slot":slot, "id":id, "target":id, "receiver":-1, "priority":priority}
			jobs.append(job)
			if owner < 0: mounts.append(job)
	if jobs.is_empty(): return result
	if units.any(func(u: Dictionary) -> bool: return u.id == "algos"):
		# Algos permanently levels the most-equipped Gallente on every cast.
		for profile in profiles:
			if profile.fit.id == "thorax":
				profile.attack += 20.0
				profile.tank += 15.0
	if systems == null: systems = MATCH_SYSTEMS.new()
	var ranked := jobs.duplicate()
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.priority > b.priority)
	for job: Dictionary in ranked: _gear_assign(job, profiles, systems)
	# Reverse slot order for removals. They append to the original rack.
	for i in range(jobs.size() - 1, -1, -1):
		var job := jobs[i]
		if job.owner < 0: break
		if job.receiver == job.owner and job.target == job.id: continue
		if systems.unequip_from_unit(seat_state, job.owner, job.slot).ok:
			result.unmounted += 1
			job.slot = rack.size() - 1
			mounts.append(job)
	# Descending armory indices remain valid as successful mounts pop items.
	for i in range(mounts.size() - 1, -1, -1):
		var job := mounts[i]
		if job.receiver < 0: continue
		if job.target != job.id:
			if not systems.forge_equipment(seat_state, job.slot, job.target).ok: continue
			result.forged += 1
		if systems.equip_to_unit(seat_state, job.slot, job.receiver).ok: result.mounted += 1
	return result


# 先兑现资源、让入场与合流完成，再由关键词引擎处理谐波。附甲板吃本回合策略数，
# 普通板先于高级板。只在一次出牌完全返回后才选择下一张，不递归发布共振。
static func _tac_order(card: Dictionary, s: Dictionary = {}) -> int:
	var effect: Dictionary = card.get("effect", {})
	if int(card.get("cost", 0)) != 0 or int(effect.get("cost", 0)) != 0 or effect.has("cost_range"):
		return -1
	var kind: String = card.get("spec", effect).get("kind", "")
	if (kind == "desperation" or card.id == "fx_mxsi1mjqxzxa") and s.get("hp", 60) > 15: return -1
	if kind == "free_track": return 0
	match card.id:
		"liquidate", "scrap_lowest", "cash_out", "rift", "copy_ship": return -1
		"deploy_missing", "warp", "entry_cache": return 0
		"voucher", "five_ships", "equip_box", "discover", "exchange", "treasure_box", \
				"auction_replay", "headhunter", "random_acquisition", "travel_pair", "bank_ships", \
				"risk_chest", "risk_bank", "tier_exchange", "faction_deployment": return 1
		"target_ship":
			if effect.has("grant_same_faction") or effect.has("matching_equips"): return 2
			if effect.has("copies"): return 3
		"clone_time": return 3
		"ship_select", "ship_select_adv": return 4
		"copy_fleet", "protocol", "edict": return 5
		"cap_mgmt", "cap_mgmt_adv": return 6
		"core", "broken_core": return 7
		"uprising": return 8
		"core_adv", "ship_upgrade": return 9
		"temp_armor_plate": return 11
		"temp_armor_plate_adv": return 12
		"target_cell", "spring": return 13
	return 10


static func _tac_choice(s: Dictionary, card: Dictionary, systems: MATCH_SYSTEMS) -> int:
	if card.id == "protocol":
		for u: Dictionary in s.units:
			if u.get("nest", false): return 2 if u.get("intercept", false) else 0
	if card.id == "treasure_box" or (card.get("spec", {}) is Dictionary and str((card.get("spec", {}) as Dictionary).get("kind", "")) == "offers_grant" and str((card.get("spec", {}) as Dictionary).get("offer_kind", "")) == "equip"):
		var offers: Array = card.get("offers", [])
		var owned_sup := {}
		for sup in s.get("supports", []):
			if sup is Dictionary and sup.has("id"):
				owned_sup[str(sup.id)] = true
		var can_sup := systems.has_support_slot(s)
		var pick := -1
		var best_score := -1
		for i in offers.size():
			var o: Variant = offers[i]
			if not (o is Dictionary):
				continue
			var od := o as Dictionary
			if od.has("support_id"):
				var sid := str(od.support_id)
				if not can_sup or owned_sup.has(sid):
					continue
				return i
			var q := int(od.get("quality", 0))
			if q > best_score:
				best_score = q
				pick = i
		return pick if pick >= 0 else 0
	if card.id not in ["discover", "auction_replay", "headhunter"]: return 0
	var best := -1
	var value := -2
	var view := _scout(s)
	for i in card.offers.size():
		var offer: Dictionary = card.offers[i]
		var score: int
		if card.id == "auction_replay" and offer.get("is_effect_card", false):
			# Auction receipts can omit the tier. Effect cards use no ship prints.
			var def := MATCH_SYSTEMS.EFFECT_TABLE.find(offer.id)
			score = 10 * int(offer.get("tier", def.get("tier", 1)))
		else:
			if systems.pool.get(offer.id, 0) < (4 if card.id == "headhunter" else 1): continue
			score = _bid(s, systems, offer, view)
		if score > value:
			best = i
			value = score
	return best


static func _tac_nearby_gain(fleet: Array, unit: Dictionary) -> int:
	var nearest := INF
	var gain := 0
	var cell: Vector2i = unit.get("cell", Vector2i.ZERO)
	for other: Dictionary in fleet:
		if is_same(other, unit) or KEYWORD_ENGINE._faction(other) != KEYWORD_ENGINE._faction(unit): continue
		var distance := float(cell.distance_squared_to(other.get("cell", Vector2i.ZERO)))
		if distance < nearest:
			nearest = distance
			gain = int(other.get("level", 1)) - int(unit.get("level", 1))
	return gain


static func _tac_target(s: Dictionary, card: Dictionary, systems: MATCH_SYSTEMS) -> int:
	var effect: Dictionary = card.get("params", card.get("effect", {}))
	var copy: bool = card.id == "clone_time" or (card.id == "target_ship" and effect.has("copies"))
	var category: String = card.get("original_category", card.category)
	var core: bool = category == "core"
	var casts := int(effect.get("count", 1)) if card.id == "uprising" else 1
	var base := int(effect.get("level", 1 if core else 0))
	if card.id == "steal": base = mini(card.amount, s.get("amarr_royalty", 0))
	# 仅预测本次收益，真实的核心倍率、谐波及双核心由 play_tactical_card 一次结算。
	var passive := 0
	var recipient := -1
	if category in ["strategy", "core"]:
		for a: Dictionary in s.units:
			if core and a.id == "maelstrom": base += 2 if a.get("t2", false) else 1
			if a.id == "algos": passive += 2 if a.get("t2", false) else 1
		if passive > 0:
			var equipped := KEYWORD_ENGINE._equipped(s, "盖伦特")
			if not equipped.is_empty(): recipient = equipped[0]
	var best := -1
	var value := -INF
	for i in s.units.size():
		var u: Dictionary = s.units[i]
		if effect.has("faction") and KEYWORD_ENGINE._faction(u) != effect.faction: continue
		if effect.has("tiers") and u.tier not in effect.tiers: continue
		if copy and systems.pool.get(u.id, 0) <= 0: continue
		if card.id == "tier_exchange" and (u.tier > 2 or u.get("summon", false) or u.get("t2", false)): continue
		if card.id == "bare_hull" and (u.get("no_equipment", false) or not u.get("equips", []).is_empty()): continue
		if card.get("is_effect_card", false):
			var upgraded := bool(u.get("t2", false) or u.get("tech_upgraded", false))
			match effect.get("kind", ""):
				"trigger_prep":
					if not KEYWORD_ENGINE._has_prep(u): continue
				"replay_entry":
					if not KEYWORD_ENGINE._entry(u): continue
				"transfer_level":
					var donor := MATCH_SYSTEMS.EFFECT_CARDS._nearest_other(s.units, u, "", systems)
					if donor.get("level", 1) <= 1: continue
				"tech_upgrade":
					if upgraded or u.get("summon", false) or systems.is_motherhive(u): continue
				"turn_to_battleship", "absorb_levels":
					if u.get("summon", false) or systems.is_motherhive(u): continue
				"copy_t2_faction":
					if not upgraded: continue
				"strip_regear":
					if u.get("no_equipment", false): continue
		if core and not u.get("core_machine", false) and KEYWORD_ENGINE._faction(u) == "米玛塔尔" and s.get("supports", []).any(func(c: Dictionary) -> bool:
				return c.effect.kind == "prismatic_core"): continue
		if u.get("nest", false) and card.id in ["split", "target_cell", "cap_mgmt", "cap_mgmt_adv"]: continue
		if card.id == "exchange" and (u.id != card.unit_id or u.get("energy", 0) < 3): continue
		var level := ADAPTER.effective_level(u)
		var gain := base * casts
		var score := 3.0 * float(u.tier) + 0.1 * float(u.get("atk", 0)) + minf(8.0, level * 0.2)
		score += 2.0 * u.get("equips", []).size() + (4.0 if u.get("t2", false) else 0.0)
		if copy:
			if not u.get("tech_upgraded", false) and int(u.get("tech_progress", 0)) == 2: score += 40.0
			if not u.get("tech_upgraded", false) and u.id in ["burst", "rupture", "augoror", "kestrel", "abaddon"]:
				score += 8.0
		elif category == "strategy" and u.id in ["myrmidon", "hyperion", "megathron", "thorax"]:
			score += 5.0
		if card.id == "faction_deployment" and str(u.get("faction_cn", "")) == _home(s): score += 50.0
		if card.id == "same_tier_training":
			for ally: Dictionary in s.units:
				if ally.tier == u.tier: score += 25.0
		if card.id == "spring" and u.cell.x == 7: score += 50.0
		if effect.has("match_nearest_faction_level"):
			gain = _tac_nearby_gain(s.units, u)
			if gain <= 0: continue
			score += gain * 3.0
		elif card.id in ["cap_mgmt", "cap_mgmt_adv"]:
			score += 0.4 * float(u.get("temp_cap_delta", 0))
		if core:
			if u.id == "rupture" and u.get("t2", false):
				gain *= 2
				score += 20.0
			if u.id == "stabber": score += 16.0
		if category != "support_token" and u.id == "rifter": score += 6.0
		if i == recipient: level += passive * casts
		if gain > 0:
			for threshold: int in [10, 40, 100]:
				var gap := threshold - level
				if gap <= 0: continue
				if gain >= gap: score += 100.0 + threshold * 0.3 - minf(12.0, gain - gap)
				else: score += maxf(0.0, 12.0 - (gap - gain))
				break
		if score > value:
			best = i
			value = score
	return best


static func play_tactics(s: Dictionary, systems: MATCH_SYSTEMS, rng: RandomNumberGenerator,
		economy_only := false, stats: Dictionary = {}) -> int:
	var tactics: Array = s.get("tactics", [])
	if tactics.is_empty() or s.get("_in_resonance", false): return 0
	s.get_or_add("events", [])
	if not s.has("draw_ship_fn"): s.draw_ship_fn = systems.draw_ship
	var played := 0
	var blocked := PackedByteArray()
	blocked.resize(tactics.size())
	# 每步重新读手牌，避免先前的消耗、抽牌、入场改变索引或目标。失败的牌留待下次。
	while not tactics.is_empty() and _budget_left(stats):
		# Support rules can upgrade, split or reroute newly granted tokens.
		if systems.has_method("_support_event") and not s.get("supports", []).is_empty():
			systems.call("_support_event", s, "sync", {}, rng)
			blocked.resize(tactics.size())
		var idx := -1
		var priority := 4 if economy_only else 14
		for i in tactics.size():
			if blocked[i] != 0: continue
			var token: Dictionary = tactics[i]
			var order := _tac_order(token, s)
			if order < 0 or order >= priority: continue
			if token.id == "edict" and s.get("ai_edict_round", -1) == s.round: continue
			if token.id == "predict":
				if s.has("prediction"): continue
				if token.win != s.get("last_win", true): order += 1
				if order >= priority: continue
			priority = order
			idx = i
		if idx == -1: break
		if played >= 64:
			s.ai_guard_hit = true
			break
		var card: Dictionary = tactics[idx]
		var cell_target: bool = card.target_mode == "cell"
		var targeted: bool = card.target_mode == "ally_ship" or cell_target
		if cell_target: _position(s)
		var target := _tac_target(s, card, systems) if targeted else -1
		var count: int = s.units.size()
		var hand: int = s.hand.size()
		var consume: bool = card.get("uses", 1) <= 1
		var ok := false
		if not targeted or target >= 0:
			if card.category == "support_token" or card.get("is_effect_card", false) or cell_target:
				var cell: Vector2i = systems._cell(s.units[target]) if cell_target else Vector2i(-1, -1)
				var choice := _tac_choice(s, card, systems)
				var faction_picker: bool = card.get("spec", {}).get("kind") == "faction_offers_target"
				if choice >= 0:
					var outcome := systems.use_tactic(s, idx, target, rng, -1 if faction_picker else choice, cell)
					if outcome.get("defer_consume", false):
						outcome = systems.use_tactic(s, idx, target, rng, choice, cell)
					ok = outcome.ok and not outcome.get("defer_consume", false)
				if ok:
					for unit_index in range(count, s.units.size()):
						KEYWORD_ENGINE.on_deploy(s, unit_index, rng)
			else:
				ok = KEYWORD_ENGINE.play_tactical_card(s, idx, target, rng)
		if not ok:
			blocked[idx] = 1
			continue
		played += 1
		# 六级女皇的封爵会随次数增长并再发诏书，保留连发奖励到下回合。
		if card.id == "edict" and s.level >= 6: s.ai_edict_round = s.round
		if s.hand.size() > hand: _deploy_hand(s, systems, rng, stats)
		_spend_action(stats)
		if consume: blocked.remove_at(idx)
		blocked.resize(tactics.size())
	return played


static func _tac_ehp(u: Dictionary, hull: Dictionary) -> float:
	var level := ADAPTER.effective_level(u)
	var hp := float(u.get("hp", hull.get("hp", 0))) * ADAPTER._hp_mult(level)
	var flat := float(u.get("salvage_armor", 0)) + float(u.get("perm_armor", 0)) + float(u.get("temp_armor", 0))
	var guard := float(u.get("perm_guard", 0.0))
	var mult := 1.0
	for p: Dictionary in ADAPTER.mounted(u):
		mult += float(p.get("hp_pct", 0.0))
		flat += float(p.get("armor_flat", 0.0)) + float(p.get("shield_flat", 0.0))
		flat += level * float(p.get("battle_start_shield", 0.0))
		guard += float(p.get("aura_guard", 0.0)) * float(p.get("self_mult", 1.0))
	return (hp * mult + flat) / maxf(0.1, 1.0 - guard)


static func _position(s: Dictionary) -> void:
	# Rear-fire supports require the far two rows. Keep the adjacent row for
	# auras otherwise. Neither case changes the board indices of listeners.
	var ranged_bonus := false
	for support: Dictionary in s.get("supports", []):
		if support.effect.has("back_rows"):
			ranged_bonus = true
	optimize_formation(s.units, ranged_bonus)


# 只写 cell，避免改变监听器与事件的原始索引。前后相邻可触发十字光环，
# 敌方坐标由战场镜像。鹏鲲的接敌在战斗开始时即结算，不需要前置。
static func optimize_formation(fleet: Array, ranged_bonus: bool = false) -> void:
	var order: Array[Dictionary] = []
	var burst := -1
	var partner := -1
	var value := -INF
	for i in fleet.size():
		var u: Dictionary = fleet[i]
		var hull := u if u.has("hp") and u.has("range") else ADAPTER.find_card(u.id)
		var tags: Array = u.get("keywords", [])
		var reach := int(u.get("range", hull.get("range", 1)))
		var rear: bool = u.id in ["raven", "rokh"] or u.get("logistics", hull.get("logistics", false)) \
			or u.get("role", "") == "后勤"
		var contact: bool = "接敌" in tags or "殉爆" in tags or "拦截" in tags \
			or u.get("explode", false) or u.get("intercept", false)
		var tank: bool = u.get("role", hull.get("role", "")) == "防御型"
		var ehp := _tac_ehp(u, hull) * (1.15 if tank else 1.0)
		if reach >= 4 and not tank and not contact: ehp *= 0.4
		order.append({"i":i, "rear":rear, "contact":contact, "ehp":ehp})
		if u.id == "burst":
			burst = i
		elif KEYWORD_ENGINE._faction(u) == "米玛塔尔":
			var score := float(u.get("tier", 1)) + minf(3.0, 0.05 * ADAPTER.effective_level(u))
			if u.id == "rupture" and u.get("t2", false): score += 8.0
			if u.id == "stabber": score += 4.0
			if score > value:
				partner = i
				value = score
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.i < b.i if a.ehp == b.ehp else a.ehp > b.ehp)
	var used := [0, 0]
	var columns := [5, 4, 6, 3, 7, 2, 8, 1, 9, 0, 10]
	var front := ceili(fleet.size() * 0.4)
	var rear_row := 9 if ranged_bonus else 8
	for entry: Dictionary in order:
		var row := 1 if entry.rear or (not entry.contact and used[0] >= front) else 0
		if used[row] >= columns.size(): row = 1 - row
		if used[row] >= columns.size(): break
		fleet[entry.i].cell = Vector2i(7 if row == 0 else rear_row, columns[used[row]])
		used[row] += 1
	# 爆发级按格距为最近的米玛塔尔舰船打出核心，优先靠近双倍断崖或刺客。
	if burst >= 0 and partner >= 0:
		var carry: Vector2i = fleet[partner].cell
		var desired := Vector2i(rear_row, carry.y)
		if desired == carry: desired.y += 1 if carry.y < 5 else -1
		for ally: Dictionary in fleet:
			if ally.cell == desired:
				ally.cell = fleet[burst].cell
				break
		fleet[burst].cell = desired
