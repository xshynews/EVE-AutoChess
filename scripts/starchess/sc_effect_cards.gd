extends RefCounted
## Runtime helpers and executor for website Effect Cards (效应牌).
## Only cards with implemented=true in sc_effect_card_table.gd are dealt by shop /
## 抢头彩 / random grants, so a player never receives an inert card.
## Energy cost to PLAY an effect token is always 0 (stored in `cost`); its starcoin
## purchase price lives in `buy_cost`. Strategy cards themselves never enter these
## pools: strategy cards are Gallente-exclusive and come from Gallente hull keywords
## or from effect cards like 战场策略.

const Table := preload("res://scripts/data/sc_effect_card_table.gd")
const Keywords := preload("res://scripts/starchess/sc_keyword_engine.gd")
const Equipment := preload("res://scripts/data/sc_equip_table.gd")
const Adapter := preload("res://scripts/starchess/sc_ship_adapter.gd")

const EMP_NAMES := ["艾玛", "加达里", "盖伦特", "米玛塔尔"]
# Authoritative list of kinds that need an ally_ship target unit `u` at play time.
const TARGET_KINDS := [
	"target_plus_random_level", "replay_entry", "trigger_prep", "swap_levels_nearest",
	"multi_trigger_level", "faction_ship_draw", "temp_level_by_tier", "transfer_level",
	"strip_regear", "burst_cap", "next_cast_full_cap", "copy_t2_faction", "same_tier_boost",
	"turn_to_battleship", "cumulative_growth", "absorb_levels", "faction_target_level",
	"tech_upgrade", "faction_offers_target", "royalty_seize",
]


static func make_offer(def: Dictionary) -> Dictionary:
	var price := int(def.get("buy_cost", 0))
	return {
		"id": str(def.id),
		"effect_card_id": str(def.id),
		"is_effect_card": true,
		"card_kind": "tactic",
		"category": "effect",
		"subclass": "效应",
		"name": str(def.name),
		"tier": int(def.tier),
		"cost": price,
		"buy_cost": price,
		"type": str(def.get("type", "通用")),
		"desc": str(def.get("text", "")),
		"spec": (def.get("spec", {}) as Dictionary).duplicate(true),
	}


static func make_token(sys, card_id: String, rng: RandomNumberGenerator, seat: Dictionary = {}) -> Dictionary:
	var def: Dictionary = Table.find(card_id)
	if def.is_empty() or not bool(def.get("implemented", false)):
		return {}
	var spec: Dictionary = (def.get("spec", {}) as Dictionary).duplicate(true)
	var kind := str(spec.get("kind", ""))
	var uses := int(spec.get("uses", 1))
	var token := {
		"id": str(def.id),
		"effect_card_id": str(def.id),
		"is_effect_card": true,
		"name": str(def.name),
		"category": "effect",
		"subclass": "效应",
		"card_kind": "tactic",
		"tier": int(def.tier),
		"buy_cost": int(def.get("buy_cost", 0)),
		"cost": 0,
		"target_mode": ("ally_ship" if kind in TARGET_KINDS else str(spec.get("target_mode", "none"))),
		"type_cn": str(def.get("type", "通用")),
		"desc": str(def.get("text", "")),
		"effect": {"kind": kind},
		"spec": spec,
		"uses": maxi(1, uses),
	}
	if spec.has("req_faction"):
		token.effect["faction"] = str(spec.req_faction)
	if kind == "turn_to_battleship":
		token.effect["tiers"] = [1, 2, 3]
	if kind == "offers_grant":
		var opts := build_offers(sys, token, spec, rng, {}, seat)
		if opts.is_empty():
			return {}
		token["offers"] = opts
	return token


static func grant_to(sys, s: Dictionary, card_id: String, rng: RandomNumberGenerator) -> Dictionary:
	var tok := make_token(sys, card_id, rng, s)
	if tok.is_empty():
		return {}
	if str(tok.get("desc", "")).contains("【瞬消】") and not tok.has("expires"):
		tok["expires"] = maxi(1, int(s.get("round", 1)))
	s.get_or_add("tactics", []).append(tok)
	return tok


static func grant_random(sys, s: Dictionary, pool_defs: Array, count: int, rng: RandomNumberGenerator,
		allow_repeat := true) -> int:
	if pool_defs.is_empty() or count <= 0:
		return 0
	var bag: Array = pool_defs.duplicate()
	var given := 0
	for i in count:
		if bag.is_empty():
			if not allow_repeat:
				break
			bag = pool_defs.duplicate()
		var idx := rng.randi_range(0, bag.size() - 1)
		var d: Dictionary = bag[idx]
		bag.remove_at(idx)
		if not grant_to(sys, s, str(d.id), rng).is_empty():
			given += 1
	return given


static func grant_high(sys, s: Dictionary, rng: RandomNumberGenerator, min_tier := 4, max_tier := 5,
		count := 1, exclude_id := "") -> int:
	var pool: Array = Table.high_pool(min_tier, max_tier, exclude_id)
	return grant_random(sys, s, pool, count, rng, false)


static func build_offers(sys, token: Dictionary, spec: Dictionary, rng: RandomNumberGenerator,
		target_u: Dictionary = {}, seat: Dictionary = {}) -> Array:
	var out: Array = []
	var kind := str(spec.get("offer_kind", "ship"))
	if kind == "equip":
		var min_q := int(spec.get("min_quality", 3))
		var bag: Array = Equipment.all().filter(func(e: Dictionary):
			return int(e.get("quality", 1)) >= min_q and str(e.get("commander_tag", "")).is_empty() and str(e.get("params", {}).get("exclusive_pool", "")) != "amarr_royal")
		var want := int(spec.get("offer_count", 3))
		for i in mini(want, bag.size()):
			var idx := rng.randi_range(0, bag.size() - 1)
			out.append(bag[idx].duplicate(true))
			bag.remove_at(idx)
		# The picker treats any row with "quality" as equipment. Use a plain
		# name/description for the support and resolve its ID on selection.
		if not out.is_empty() and sys.has_support_slot(seat):
			var supports: Array = sys._offers(seat, 3, rng)
			if not supports.is_empty():
				var support: Dictionary = supports.front()
				out[rng.randi_range(0, out.size()-1)] = {"support_id":support.id,
					"name":"支援 · " + str(support.name), "desc":support.get("desc", "")}
		return out
	# Ship option pools (carried as ship cards with faction_cn so picker draws card faces).
	var tiers: Array = spec.get("offer_tiers", [1, 2, 3, 4, 5])
	var faction := ""
	if kind == "faction_ship_of_target":
		faction = str(sys._faction(target_u))
	var pool: Array = []
	for t in tiers:
		var tier_val := int(t)
		if sys._by_tier.has(tier_val):
			for c in sys._by_tier[tier_val]:
				if not faction.is_empty() and str(sys._faction(c)) != faction:
					continue
				if spec.get("entry_only", false) and not Keywords._entry(c):
					continue
				pool.append(c)
	if kind == "entry_ship":
		pool = pool.filter(func(c: Dictionary): return Keywords._entry(c))
	var distinct: Array = []
	var seen := {}
	for c in pool:
		var cid := str(c.id)
		if not seen.has(cid) and int(sys.pool.get(cid, 0)) > 0:
			seen[cid] = true
			distinct.append(c)
	if distinct.size() < int(spec.get("offer_count", 3)):
		for c in pool:
			var cid := str(c.id)
			if not seen.has(cid):
				seen[cid] = true
				distinct.append(c)
	pool = distinct
	var want := mini(int(spec.get("offer_count", 3)), pool.size())
	for i in want:
		var idx := rng.randi_range(0, pool.size() - 1)
		var card: Dictionary = pool[idx].duplicate(true)
		card["ship_key"] = str(card.id)
		out.append(card)
		pool.remove_at(idx)
	return out


static func _ok() -> Dictionary:
	return {"ok": true}


static func _fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}


static func _ship_tier(sys, u: Dictionary) -> int:
	if u.has("tier"):
		return int(u.tier)
	var base: Dictionary = sys._cards.get(str(u.get("id", "")), {})
	return int(base.get("tier", 1))


static func _cell_distance(a: Dictionary, b: Dictionary) -> int:
	var ca: Vector2i = a.get("cell", Vector2i(0, 0))
	var cb: Vector2i = b.get("cell", Vector2i(0, 0))
	return absi(ca.x - cb.x) + absi(ca.y - cb.y)


static func _is_regular_ship(sys, u: Dictionary) -> bool:
	return not sys.is_motherhive(u) and not bool(u.get("summon", false))


static func _protected_gear(gear: Dictionary) -> bool:
	return gear.get("no_remove", false) or gear.get("noRemove", false) \
		or bool(gear.get("unsellable", false)) or not str(gear.get("commander_tag", "")).is_empty()


static func _nearest_other(units: Array, target: Dictionary, faction: String, sys) -> Dictionary:
	var best: Dictionary = {}
	var best_d := 999999
	for other in units:
		if is_same(other, target) or not _is_regular_ship(sys, other):
			continue
		if not faction.is_empty() and sys._faction(other) != faction:
			continue
		var d := _cell_distance(target, other)
		if d < best_d:
			best_d = d
			best = other
	return best


static func _all_ship_defs(sys) -> Array:
	var out: Array = []
	for t in range(1, 6):
		for c in sys._by_tier.get(t, []):
			out.append(c)
	return out


static func _random_ship_of(sys, rng: RandomNumberGenerator, tiers: Array, faction := "") -> Dictionary:
	var pool: Array = []
	for t in tiers:
		var tv := int(t)
		for c in sys._by_tier.get(tv, []):
			if not faction.is_empty() and str(sys._faction(c)) != faction:
				continue
			pool.append(c)
	if pool.is_empty():
		return {}
	return pool[rng.randi_range(0, pool.size() - 1)]


static func _give_board_copy(sys, s: Dictionary, id: String) -> Dictionary:
	if not sys._give_copy(s, id):
		return {}
	return s.hand.back()


static func _valid_offers_for(token: Dictionary, card_id: String) -> bool:
	# Allow regenerating offers on the second pick of 5-pick-2 when offers were consumed.
	return token.get("offers", []) is Array and not (token.get("offers", []) as Array).is_empty()


static func _grant_chosen_option(sys, s: Dictionary, opt: Dictionary, grant_count := 1) -> void:
	if opt.has("quality"):
		var rack: Array = s.get_or_add("armory", [])
		rack.append(opt.duplicate(true))
		return
	var sid := str(opt.get("id", ""))
	if sys._cards.has(sid):
		for i in maxi(1, grant_count):
			sys._give_copy(s, sid)


static func _effect_defs_for_faction(type_name: String, implemented_only := true) -> Array:
	var out: Array = []
	for c: Dictionary in Table.CARDS:
		if str(c.get("type", "通用")) != type_name:
			continue
		if implemented_only and not bool(c.get("implemented", false)):
			continue
		out.append(c)
	return out


static func apply_effect(sys, s: Dictionary, token: Dictionary, u: Dictionary, rng: RandomNumberGenerator,
		choice_idx: int) -> Dictionary:
	var spec: Dictionary = token.get("spec", {})
	var kind := str(spec.get("kind", ""))
	var units: Array = sys._board(s)
	s.units = units
	var board: Array = s.units

	match kind:
		"offers_grant":
			if not _valid_offers_for(token, str(token.get("id", ""))):
				return _fail("暂无可选奖励")
			var opts: Array = token.offers
			if choice_idx < 0 or choice_idx >= opts.size():
				return _fail("请选择奖励")
			var selected: Dictionary = opts[choice_idx]
			if selected.has("support_id"):
				if not sys.has_support_slot(s) or not sys.apply_support(s, {"id":selected.support_id}, rng):
					return _fail("该支援已拥有或支援栏已满，请选择其他奖励")
			else:
				_grant_chosen_option(sys, s, selected, int(spec.get("grant_count", 1)))
			# Remove picked option so a later 5-pick-2 use never picks the same slot twice.
			token.offers.remove_at(choice_idx)
			return _ok()

		"faction_offers_target":
			# Cancel has no match callback. Never pin a picker to the hand card.
			# A fresh target always replaces the seat's previous preview.
			token.erase("offers")
			token.erase("pending_offer_choice")
			var preview: Dictionary = sys._faction_previews.get(s.seat, {})
			sys._faction_previews.erase(s.seat)
			if u.is_empty():
				return _fail("请选择舰船")
			if choice_idx >= 0:
				if not is_same(preview.get("token"), token) or not is_same(preview.get("target"), u) \
						or preview.round != s.round or preview.faction != sys._faction(u) or choice_idx >= preview.options.size():
					return _fail("请重新选择舰船")
				_grant_chosen_option(sys, s, preview.options[choice_idx])
				return _ok()
			var opts := build_offers(sys, token, {"offer_kind": "faction_ship_of_target", "offer_count": int(spec.get("offer_count", 3))}, rng, u)
			if opts.is_empty():
				return _fail("该势力暂无可选舰船")
			sys._faction_previews[s.seat] = {"token":token, "target":u, "faction":sys._faction(u), "round":s.round, "options":opts}
			return {"ok":true, "defer_consume":true, "needs_choice":true, "choices":opts.duplicate(true), "open_options":opts.duplicate(true)}

		"grant_random_tier":
			var offset := int(spec.get("offset", 1))
			var max_t := int(spec.get("max_tier", 5))
			var want_t := clampi(int(s.get("level", 1)) + offset, 1, max_t)
			var got := 0
			for i in int(spec.get("count", 1)):
				var c := _random_ship_of(sys, rng, [want_t])
				if c.is_empty():
					continue
				_give_board_copy(sys, s, str(c.id))
				got += 1
			return _ok() if got > 0 else _fail("暂无可发放舰船")

		"target_plus_random_level":
			if u.is_empty():
				return _fail("请选择舰船")
			var amount_main := int(spec.get("main", 3))
			var amount_other := int(spec.get("other", 2))
			sys._gain_level(s, u, amount_main, rng)
			var others: Array = []
			for other in board:
				if not is_same(other, u) and _is_regular_ship(sys, other):
					others.append(other)
			if not others.is_empty() and amount_other > 0:
				var pick: Dictionary = others[rng.randi_range(0, others.size() - 1)]
				sys._gain_level(s, pick, amount_other, rng)
			return _ok()

		"replay_entry":
			var idx := board.find(u)
			if idx < 0 or not Keywords._entry(board[idx]):
				return _fail("目标舰船没有【入场】效果")
			Keywords.replay_entry(s, idx, rng)
			return _ok()

		"trigger_prep":
			var idx := board.find(u)
			if idx < 0 or not Keywords._has_prep(board[idx]):
				return _fail("目标舰船没有【预备】效果")
			Keywords._prep(s, idx, rng)
			return _ok()

		"grant_named_cards":
			var cid := str(spec.get("card_id", ""))
			var count := int(spec.get("count", 1))
			var given := 0
			for i in count:
				if not grant_to(sys, s, cid, rng).is_empty():
					given += 1
			return _ok() if given > 0 else _fail("发放失败")

		"swap_levels_nearest":
			var fac := str(spec.get("req_faction", ""))
			if u.is_empty() or (not fac.is_empty() and sys._faction(u) != fac):
				return _fail("目标势力不符")
			var other := _nearest_other(board, u, fac, sys)
			if other.is_empty():
				return _fail("场上没有其他目标势力舰船")
			var tmp := int(u.get("level", 1))
			u.level = int(other.get("level", 1))
			other.level = tmp
			var tmp_t := int(u.get("temp_level", 0))
			u.temp_level = int(other.get("temp_level", 0))
			other.temp_level = tmp_t
			return _ok()

		"multi_trigger_level":
			if u.is_empty():
				return _fail("请选择舰船")
			var n := 0
			for other in board:
				if _is_regular_ship(sys, other):
					n += 1
			sys._gain_level(s, u, int(spec.get("amount", 2)) * maxi(1, n), rng)
			return _ok()

		"royalty_burst":
			var n_am := 0
			for other in board:
				if sys._faction(other) == "艾玛":
					n_am += 1
			Keywords.add_amarr_royalty(s, int(spec.get("amount", 2)) * (1 + n_am))
			return _ok()

		"royalty_seize":
			if u.is_empty():
				return _fail("请选择舰船")
			var fac := str(spec.get("req_faction", "艾玛"))
			if sys._faction(u) != fac:
				return _fail("目标势力不符")
			var take := mini(int(spec.get("amount", 5)), int(s.get("amarr_royalty", 0)))
			if take <= 0:
				return _fail("艾玛皇权等级不足")
			s.amarr_royalty = int(s.get("amarr_royalty", 0)) - take
			sys._gain_level(s, u, take, rng)
			return _ok()

		"grant_faction_ships":
			var fac := str(spec.get("faction", "艾玛"))
			var want := int(spec.get("count", 2))
			var given := 0
			for i in want:
				var c := _random_ship_of(sys, rng, [1, 2, 3, 4, 5], fac)
				if c.is_empty():
					break
				if not _give_board_copy(sys, s, str(c.id)).is_empty():
					given += 1
			return _ok() if given > 0 else _fail("该势力暂无可发放舰船")

		"royal_treasure":
			var granted: Array = s.get_or_add("royal_treasure_given", [])
			var bag: Array = []
			for rid in Equipment.amarr_royal_ids():
				if not granted.has(rid):
					bag.append(rid)
			if bag.is_empty():
				return _fail("5件艾玛皇家装备已全部获得")
			var pick_id: String = str(bag[rng.randi_range(0, bag.size() - 1)])
			s.get_or_add("armory", []).append(Equipment.find(pick_id).duplicate(true))
			granted.append(pick_id)
			return _ok()

		"faction_ship_draw":
			if u.is_empty():
				return _fail("请选择舰船")
			var fac := str(sys._faction(u))
			if fac.is_empty():
				fac = EMP_NAMES[rng.randi_range(0, EMP_NAMES.size() - 1)]
			var max_t := clampi(int(s.get("level", 1)), 1, 5)
			var tiers: Array = []
			for t in range(1, max_t + 1):
				tiers.append(t)
			var c := _random_ship_of(sys, rng, tiers, fac)
			if c.is_empty():
				return _fail("该势力暂无可选舰船")
			_give_board_copy(sys, s, str(c.id))
			return _ok()

		"copy_random_board":
			var cands: Array = []
			for other in board:
				if _is_regular_ship(sys, other) and sys._cards.has(str(other.get("id", ""))):
					cands.append(other)
			if cands.is_empty():
				return _fail("场上没有可复刻的舰船")
			var src: Dictionary = cands[rng.randi_range(0, cands.size() - 1)]
			_give_board_copy(sys, s, str(src.id))
			return _ok()

		"lowest_level_boost":
			var best: Dictionary = {}
			var min_lv := 999999
			for other in board:
				if not _is_regular_ship(sys, other):
					continue
				var lv := int(other.get("level", 1))
				if lv < min_lv:
					min_lv = lv
					best = other
			if best.is_empty():
				return _fail("场上没有可提升的舰船")
			sys._gain_level(s, best, int(spec.get("amount", 9)), rng)
			return _ok()

		"grant_strategy_cards":
			for i in int(spec.get("count", 2)):
				sys._strategy(s, rng, false)
			return _ok()

		"temp_level_by_tier":
			if u.is_empty():
				return _fail("请选择舰船")
			var t := _ship_tier(sys, u)
			var gain := t * int(spec.get("mult", 3))
			u.temp_level = int(u.get("temp_level", 0)) + gain
			return _ok()

		"each_faction_boost":
			var amt := int(spec.get("amount", 4))
			var touched := 0
			for fac in EMP_NAMES:
				var same: Array = []
				for other in board:
					if _is_regular_ship(sys, other) and sys._faction(other) == fac:
						same.append(other)
				if not same.is_empty():
					sys._gain_level(s, same[rng.randi_range(0, same.size() - 1)], amt, rng)
					touched += 1
			return _ok() if touched > 0 else _fail("场上没有可提升的舰船")

		"transfer_level":
			if u.is_empty():
				return _fail("请选择舰船")
			var other := _nearest_other(board, u, "", sys)
			if other.is_empty():
				return _fail("场上没有可转移等级的其他舰船")
			var move := mini(int(spec.get("max_amount", 10)), maxi(0, int(other.get("level", 1)) - 1))
			if move <= 0:
				return _fail("邻近舰船等级不足")
			other.level = int(other.get("level", 1)) - move
			sys._gain_level(s, u, move, rng)
			return _ok()

		"strip_regear":
			if u.is_empty():
				return _fail("请选择舰船")
			if u.get("no_equipment", false):
				return _fail("此单位不可穿戴装备")
			var slots: Array = u.get("equips", [])
			var n_eq := 0
			for i in range(slots.size()-1, -1, -1):
				var gear: Dictionary = sys._item(slots[i])
				var item: Dictionary = slots[i] if slots[i] is Dictionary else gear
				if _protected_gear(gear) or _protected_gear(item):
					continue
				slots.remove_at(i)
				n_eq += 1
			for i in n_eq + 1:
				sys.grant_base_equipment(s, rng)
			return _ok()

		"burst_cap":
			if u.is_empty():
				return _fail("请选择舰船")
			u["temp_burst_cap"] = true
			u["temp_buff_round"] = int(s.get("round", 1))
			return _ok()

		"next_cast_full_cap":
			if u.is_empty() or sys._faction(u) != str(spec.get("req_faction", "")):
				return _fail("目标势力不符")
			u["temp_cap_init"] = 9999
			u["temp_buff_round"] = int(s.get("round", 1))
			return _ok()

		"copy_t2_faction":
			var fac2 := str(spec.get("req_faction", "盖伦特"))
			if u.is_empty() or sys._faction(u) != fac2 or not (bool(u.get("t2", false)) or bool(u.get("tech_upgraded", false))):
				return _fail("请选择已科技升级的【盖伦特】舰船")
			var fresh2 := _give_board_copy(sys, s, str(u.id))
			if fresh2.is_empty(): return _fail("该舰船不可复刻")
			sys._set_promotion_metadata(fresh2)
			return _ok()

		"replay_all_entry":
			var indices: Array = []
			for i in board.size():
				if Keywords._entry(board[i]):
					indices.append(i)
			# Iterate on a copy of references to survive board insertions.
			var refs: Array = []
			for i in indices:
				refs.append(board[i])
			for ref_u in refs:
				var cur := board.find(ref_u)
				if cur >= 0 and Keywords._entry(ref_u):
					Keywords.replay_entry(s, cur, rng)
			return _ok() if not indices.is_empty() else _fail("场上没有带【入场】的舰船")

		"all_prep":
			var refs2: Array = []
			for other in board:
				if Keywords._has_prep(other):
					refs2.append(other)
			for ref_u2 in refs2:
				var cur2 := board.find(ref_u2)
				if cur2 >= 0 and Keywords._has_prep(ref_u2):
					Keywords._prep(s, cur2, rng)
			return _ok() if not refs2.is_empty() else _fail("场上没有带【预备】的舰船")

		"same_tier_boost":
			if u.is_empty():
				return _fail("请选择舰船")
			var t0 := _ship_tier(sys, u)
			var amt4 := int(spec.get("amount", 4))
			var hit := 0
			for other in board:
				if _is_regular_ship(sys, other) and _ship_tier(sys, other) == t0:
					sys._gain_level(s, other, amt4, rng)
					hit += 1
			return _ok() if hit > 0 else _fail("没有同阶舰船")

		"major_faction_effect_card":
			var best_f := ""
			var best_c := -1
			for fac3 in EMP_NAMES:
				var c3 := 0
				for other in board:
					if sys._faction(other) == fac3 and not sys.is_motherhive(other):
						c3 += 1
				if c3 > best_c:
					best_c = c3
					best_f = fac3
			if best_f.is_empty() or best_c <= 0:
				best_f = "通用"
			var defs := _effect_defs_for_faction(best_f)
			if defs.is_empty():
				defs = _effect_defs_for_faction("通用")
			grant_random(sys, s, defs, 1, rng, false)
			return _ok()

		"random_other_high_effect":
			var pool := Table.high_pool(int(spec.get("min_tier", 6)), int(spec.get("max_tier", 6)), str(token.id) if bool(spec.get("exclude_self", true)) else "")
			grant_random(sys, s, pool, int(spec.get("count", 1)), rng, false)
			return _ok() if not pool.is_empty() else _fail("暂无可发放的效应牌")

		"random_effect_bundle":
			var pool2 := Table.high_pool(int(spec.get("min_tier", 5)), int(spec.get("max_tier", 5)), str(token.id))
			grant_random(sys, s, pool2, int(spec.get("count", 4)), rng, false)
			return _ok()

		"commander_level_up":
			var cur_lv := int(s.get("level", 1))
			if cur_lv >= 6:
				_count_coins(s, 10)
			else:
				var next_lv := mini(6, cur_lv + 1)
				s.level = next_lv
				if next_lv > int(s.get("drafted_through", 1)):
					sys.on_level_up(s, next_lv, rng)
			return _ok()

		"turn_to_battleship":
			var idx_u := board.find_custom(func(card): return is_same(card, u))
			if idx_u < 0 or _ship_tier(sys, u) not in [1, 2, 3] or sys.is_motherhive(u) or u.get("summon", false):
				return _fail("请选择护卫、驱逐或巡洋舰船")
			var on_board_ids := {}
			for other in board:
				on_board_ids[str(other.get("id", ""))] = true
			var cands: Array = []
			for c in sys._by_tier.get(5, []):
				if not on_board_ids.has(str(c.id)):
					cands.append(c)
			if cands.is_empty():
				return _fail("没有可用的战列舰")
			var chosen: Dictionary = cands[rng.randi_range(0, cands.size() - 1)]
			var fresh3: Dictionary = sys._draw_copy(str(chosen.id))
			fresh3["level"] = int(u.get("level", 1))
			fresh3["temp_level"] = int(u.get("temp_level", 0))
			sys._set_promotion_metadata(fresh3)
			sys.merge_unit_equips(s, fresh3, u)
			sys.on_unit_salvaged(s, u)
			if u.has("cell"):
				fresh3["cell"] = u.cell
			board[idx_u] = fresh3
			return _ok()

		"desperation":
			var new_hp := int(spec.get("hp", 1))
			if int(s.get("hp", 60)) <= new_hp and int(s.get("hp", 60)) > 0:
				# Still allowed even when already at 1? Keep literal: sets HP to 1 and grants.
				pass
			s["hp"] = new_hp
			var pool4 := Table.high_pool(1, 6, str(token.id))
			grant_random(sys, s, pool4, int(spec.get("count", 10)), rng, true)
			return _ok()

		"cumulative_growth":
			if u.is_empty():
				return _fail("请选择舰船")
			sys._gain_level(s, u, int(spec.get("now", 20)), rng)
			u["growth_per_round"] = int(u.get("growth_per_round", 0)) + int(spec.get("per_round", 10))
			return _ok()

		"coin_jackpot":
			_count_coins(s, rng.randi_range(int(spec.get("min_coins", 10)), int(spec.get("max_coins", 20))))
			return _ok()

		"board_capacity":
			_count_cap(s, int(spec.get("amount", 1)))
			return _ok()

		"free_track":
			s["free_track_active"] = true
			return _ok()

		"star_shine":
			var amt10 := int(spec.get("amount", 10))
			var hit2 := 0
			for other in board:
				if _is_regular_ship(sys, other):
					sys._gain_level(s, other, amt10, rng)
					hit2 += 1
			return _ok() if hit2 > 0 else _fail("场上没有可提升的舰船")

		"absorb_levels":
			if u.is_empty() or sys.is_motherhive(u):
				return _fail("请选择舰船")
			var total_gain := 0
			for other in board:
				if is_same(other, u) or not _is_regular_ship(sys, other):
					continue
				var take := mini(int(spec.get("max_per", 10)), maxi(0, int(other.get("level", 1)) - 1))
				if take > 0:
					other.level = int(other.get("level", 1)) - take
					total_gain += take
			if total_gain <= 0:
				return _fail("其他舰船没有可转移的等级")
			sys._gain_level(s, u, total_gain, rng)
			return _ok()

		"faction_target_level":
			var fac4 := str(spec.get("req_faction", ""))
			if u.is_empty() or sys._faction(u) != fac4:
				return _fail("目标势力不符")
			sys._gain_level(s, u, int(spec.get("amount", 2)), rng)
			return _ok()

		"tech_upgrade":
			if u.is_empty() or sys.is_motherhive(u) or u.get("summon", false) or not sys._cards.has(u.get("id", "")):
				return _fail("请选择可升级的在场舰船")
			if u.get("tech_upgraded", false) or u.get("t2", false):
				return _fail("该舰船已完成科技升级")
			sys._progress(s, u, 3, false, true)
			return _ok()

	return _fail("效应未实装")


static func _count_coins(s: Dictionary, delta: int) -> void:
	s["coins"] = int(s.get("coins", 0)) + delta
	s["energy"] = int(s.get("coins", 0))


static func _count_cap(s: Dictionary, delta: int) -> void:
	s["capacity_bonus"] = int(s.get("capacity_bonus", 0)) + delta


## Round-start maintenance owned by MatchSystems.on_round_start:
## clears one-battle temporary buffs, ticks 急速提升 growth and 群星闪耀时 hold bonus.
static func on_round_start(sys, s: Dictionary, round_no: int, rng: RandomNumberGenerator) -> void:
	s["free_track_active"] = false
	var board: Array = sys._board(s)
	for u in board:
		var grow := int(u.get("growth_per_round", 0))
		if grow > 0 and not sys.is_motherhive(u):
			sys._gain_level(s, u, grow, rng)
	var hold_cards: Array = s.get("tactics", [])
	var bonus := 0
	for t in hold_cards:
		if t.get("spec", {}).get("kind") == "star_shine" or t.get("id") == "fx_mxsiy6mqorju":
			bonus += 5
	if bonus > 0:
		for u in board:
			if not sys.is_motherhive(u):
				sys._gain_level(s, u, bonus, rng)


static func on_combat_end_cleanup(sys, s: Dictionary) -> void:
	for u in sys._board(s):
		u.erase("temp_shield_flat")
		u.erase("temp_lifesteal")
		u.erase("temp_cap_init")
		u.erase("temp_burst_cap")
		u.erase("temp_buff_round")
