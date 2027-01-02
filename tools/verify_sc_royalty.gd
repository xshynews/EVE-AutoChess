extends SceneTree

const MatchSystems := preload("res://scripts/starchess/sc_match_systems.gd")
const Keywords := preload("res://scripts/starchess/sc_keyword_engine.gd")
const Adapter := preload("res://scripts/starchess/sc_ship_adapter.gd")
const Equipment := preload("res://scripts/data/sc_equip_table.gd")
const EffectCards := preload("res://scripts/starchess/sc_effect_cards.gd")
const Gear := preload("res://scripts/starchess/sc_combat_equipment.gd")

var pass_n := 0
var fail_n := 0

func _init() -> void: _run.call_deferred()

func _ok(cond: bool, label: String, detail := "") -> void:
	if cond:
		pass_n += 1
		print("PASS  " + label + (" | " + detail if detail != "" else ""))
	else:
		fail_n += 1
		print("FAIL  " + label + (" | " + detail if detail != "" else ""))

func _unit(id: String, col: int) -> Dictionary:
	var u: Dictionary = Adapter.find_card(id).duplicate(true)
	u["cell"] = Vector2i(6, col)
	u["level"] = 1
	u["temp_level"] = 0
	u["equips"] = []
	return u

func _mount(u: Dictionary, item_id: String, ms) -> void:
	u.equips.append(ms._item(item_id).duplicate(true))

func _run() -> void:
	print("=== Amarr Royalty Complete Verification ===")
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261229

	# 0. Equipment table validation & pool isolation
	var errs: PackedStringArray = Equipment.validate()
	_ok(errs.is_empty(), "Equipment.validate() passes with 5 new royal items", str(errs))
	_ok(Equipment.amarr_royal_ids().size() == 5, "5 amarr royal equipment IDs registered")
	var ms0 = MatchSystems.new()
	var gear3_ids: Array = ms0._gear[3].map(func(it): return str(it.id))
	var leak := false
	for rid in Equipment.amarr_royal_ids():
		if gear3_ids.has(rid): leak = true
	_ok(not leak, "5 royal items are excluded from generic _gear[3] random pool", "gear3 size=" + str(gear3_ids.size()))

	# 1. Core royalty baseline regression (pool, 50% cap, persist/reset)
	var ms1 = MatchSystems.new()
	var s1: Dictionary = ms1.new_seat(0, "")
	s1.units.append(_unit("abaddon", 0))
	s1.units.append(_unit("omen", 1))
	s1.units.append(_unit("punisher", 2))
	s1.units.append(_unit("caracal", 3))
	s1.amarr_royalty = 30
	var cards1: Array = ms1.prepare_combat(s1, rng)
	_ok([cards1[0].temp_level, cards1[1].temp_level, cards1[2].temp_level, cards1[3].temp_level] == [10, 10, 10, 0],
		"core royalty split regression (30 over 3 Amarr -> 10 each, non-Amarr 0)")
	ms1.on_round_end(s1, true, rng)
	ms1.on_round_start(s1, 2, rng)
	_ok(int(s1.amarr_royalty) == 30 and s1.units.all(func(u): return int(u.temp_level) == 0),
		"royalty pool persists and temp levels reset next round")

	# 2. 星源豁免徽章 (no_royalty_share) excludes wearer from royalty distribution
	var ms_e = MatchSystems.new()
	var se: Dictionary = ms_e.new_seat(0, "")
	var u_a := _unit("omen", 0)
	var u_b := _unit("omen", 2)
	var u_c := _unit("omen", 4)
	_mount(u_a, "eq_amarr_royal_emblem", ms_e)
	se.units.append(u_a); se.units.append(u_b); se.units.append(u_c)
	se.amarr_royalty = 30
	ms_e.prepare_combat(se, rng)
	_ok(int(se.units[0].temp_level) == 0 and int(se.units[1].temp_level) == 15 and int(se.units[2].temp_level) == 15,
		"星源豁免徽章 wearer excluded from royalty share (other 2 Amarr split 15 each)", str([se.units[0].temp_level, se.units[1].temp_level, se.units[2].temp_level]))

	# 3. 皇家特供 (636106): every 5 prep triggers -> random royal item (not fixed SILVER_NODE), max 3
	var ms2 = MatchSystems.new()
	var s2: Dictionary = ms2.new_seat(0, "")
	s2.units.append(_unit("punisher", 1))
	Keywords._ensure(s2)
	ms2.apply_support(s2, {"id": "sp_auto_636106"}, rng)
	for i in 25:
		Keywords._prep(s2, 0, rng, true)
		if s2.units[0].get("_in", false): pass
	print("INFO  皇家特供 armory after 25 preps: ", s2.armory.map(func(it): return it.get("name")))
	var arm_ids: Array = s2.armory.map(func(it): return str(it.id))
	var all_royal: bool = arm_ids.size() > 0 and arm_ids.all(func(id): return Equipment.amarr_royal_ids().has(id))
	_ok(s2.armory.size() > 0 and s2.armory.size() <= 3 and all_royal, "皇家特供 grants random items from the 5 royal pool capped at 3", str(arm_ids))

	# 4. 外置脑回路装备 (636117): gives random royal item on pick; wearing star_source repeats prep
	var ms3 = MatchSystems.new()
	var s3: Dictionary = ms3.new_seat(0, "")
	s3.units.append(_unit("punisher", 1))
	ms3.apply_support(s3, {"id": "sp_auto_636117"}, rng)
	var granted3: Array = s3.armory.map(func(it): return str(it.id))
	_ok(granted3.size() == 1 and Equipment.amarr_royal_ids().has(granted3[0]),
		"外置脑回路装备 grants 1 random royal item on pick", str(granted3))
	# mount a non-node star_source item (e.g. 星源合金护盾) onto punisher, test prep repeat vs baseline
	var ms3b = MatchSystems.new()
	var s3b: Dictionary = ms3b.new_seat(0, "")
	s3b.units.append(_unit("punisher", 1))
	Keywords._ensure(s3b)
	Keywords._prep(s3b, 0, rng)
	var base_pool_after_prep: int = int(s3b.amarr_royalty)
	var ms3c = MatchSystems.new()
	var s3c: Dictionary = ms3c.new_seat(0, "")
	var pu := _unit("punisher", 1)
	_mount(pu, "eq_amarr_royal_shield", ms3c)
	s3c.units.append(pu)
	Keywords._ensure(s3c)
	ms3c.apply_support(s3c, {"id": "sp_auto_636117"}, rng)
	s3c.amarr_royalty = 0
	Keywords._prep(s3c, 0, rng)
	print("INFO  外置脑回路 prep repeat: baseline pool=", base_pool_after_prep, " with star_source item pool=", s3c.amarr_royalty)
	_ok(base_pool_after_prep == 2 and int(s3c.amarr_royalty) >= 4, "wearing a star_source item (not 皇权核心节点) repeats prep via 外置脑回路", "base=%d with=%d" % [base_pool_after_prep, s3c.amarr_royalty])

	# 5. 全域共鸣 (636112): grants 1 star_source item (not generic q5), non-Amarr passive gating
	var ms4 = MatchSystems.new()
	var s4: Dictionary = ms4.new_seat(0, "")
	# non-Amarr wearer tests Gear passives directly
	s4.units.append(_unit("caracal", 1))
	s4.units.append(_unit("caracal", 3))
	var foe4: Dictionary = ms4.new_seat(1, "")
	foe4.units.append(_unit("omen", 1))
	var sim4 = EveBattleSimulator.new(); sim4.set_seed(11)
	ms4.setup_combat(sim4, s4, foe4, rng)
	ms4.on_combat_start(sim4, s4, foe4, rng)
	var k4 = sim4.skills
	# 4a pick item test on fresh seat
	var ms4p = MatchSystems.new()
	var s4p: Dictionary = ms4p.new_seat(0, "")
	ms4p.apply_support(s4p, {"id": "sp_auto_636112"}, rng)
	var ids4p: Array = s4p.armory.map(func(it): return str(it.id))
	_ok(ids4p.size() == 1 and Equipment.amarr_royal_ids().has(ids4p[0]) and bool(s4p.get("star_source_resonance", false)),
		"全域共鸣 pick grants star_source item and sets resonance", str(ids4p))

	# 4b royal_dmg_reduce on non-Amarr victim: 100 raw without resonance -> 100, with resonance -> 80
	var ships4: Array = sim4.ships.filter(func(x): return x.team == 0)
	var enemy4: Array = sim4.ships.filter(func(x): return x.team == 1)
	var vic: EveShip = ships4[0]
	vic.skill_memory.equipment = [Equipment.find("eq_amarr_royal_shield").params.duplicate(true)]
	vic.set_meta(&"royal_all_factions", false)
	var raw_no_res: float = Gear.incoming(k4, enemy4[0], vic, 100.0, true)
	vic.set_meta(&"royal_all_factions", true)
	var raw_res: float = Gear.incoming(k4, enemy4[0], vic, 100.0, true)
	_ok(is_equal_approx(raw_no_res, 100.0) and is_equal_approx(raw_res, 80.0),
		"星源合金盾 passive: non-Amarr gets 20%% reduction only with 全域共鸣", "no_res=%.1f with_res=%.1f" % [raw_no_res, raw_res])

	# 4c Amarr wearer gets reduction without 全域共鸣
	var vic_am: EveShip = ships4[1]
	# use an Amarr ship built separately
	var sim4am = EveBattleSimulator.new(); sim4am.set_seed(12)
	var s4am: Dictionary = ms4.new_seat(0, "")
	s4am.units.append(_unit("omen", 0))
	_mount(s4am.units[0], "eq_amarr_royal_shield", ms4)
	s4am.units.append(_unit("caracal", 1))
	_mount(s4am.units[1], "eq_amarr_royal_shield", ms4)
	var foe4am: Dictionary = ms4.new_seat(1, "")
	foe4am.units.append(_unit("caracal", 2))
	ms4.setup_combat(sim4am, s4am, foe4am, rng)
	ms4.on_combat_start(sim4am, s4am, foe4am, rng)
	var k4am = sim4am.skills
	var am_ship: EveShip = sim4am.ships.filter(func(x): return x.team == 0 and x.faction_name() == "艾玛")[0]
	var non_am_ship: EveShip = sim4am.ships.filter(func(x): return x.team == 0 and x.faction_name() != "艾玛")[0]
	# ensure cards mounted into skill_memory.equipment by MatchSystems (mounted first 3)
	_ok(is_equal_approx(Gear.incoming(k4am, non_am_ship, am_ship, 100.0, true) if false else Gear.incoming(k4am, am_ship, am_ship, 100.0, true), 80.0),
		"星源合金盾 Amarr wearer gets 20% reduction without 全域共鸣")
	_ok(is_equal_approx(Gear.incoming(k4am, am_ship, non_am_ship, 100.0, true), 100.0),
		"星源合金盾 non-Amarr wearer without 全域共鸣 does not get passive reduction")

	# 4d clean 1v1 execute gating test
	var ms_ex = MatchSystems.new()
	var s_ex: Dictionary = ms_ex.new_seat(0, "")
	s_ex.units.append(_unit("omen", 0))
	_mount(s_ex.units[0], "eq_amarr_royal_gun", ms_ex)
	s_ex.units.append(_unit("caracal", 2))
	_mount(s_ex.units[1], "eq_amarr_royal_gun", ms_ex)
	var foe_ex: Dictionary = ms_ex.new_seat(1, "")
	foe_ex.units.append(_unit("omen", 1))
	foe_ex.units.append(_unit("omen", 3))
	var sim_ex = EveBattleSimulator.new(); sim_ex.set_seed(33)
	ms_ex.setup_combat(sim_ex, s_ex, foe_ex, rng)
	ms_ex.on_combat_start(sim_ex, s_ex, foe_ex, rng)
	var k_ex = sim_ex.skills
	var t0ships: Array = sim_ex.ships.filter(func(x): return x.team == 0)
	var t1ships: Array = sim_ex.ships.filter(func(x): return x.team == 1)
	var am_atk: EveShip = t0ships.filter(func(x): return x.faction_name() == "艾玛")[0]
	var non_am_atk: EveShip = t0ships.filter(func(x): return x.faction_name() != "艾玛")[0]
	var vic_ex: EveShip = t1ships[0]
	for layer in vic_ex.hp:
		vic_ex.hp[layer] = float(vic_ex.max_hp.get(layer, 0.0)) * 0.03
	print("INFO  execute test pre hp ratio=", vic_ex.total_hp() / vic_ex.total_max_hp())
	k_ex._hit(k_ex._proc(am_atk, &"skill"), vic_ex, 5.0, "impact", true)
	_ok(not vic_ex.alive or vic_ex.total_hp() <= 0.01, "星源狩枪 skill execute kills <=10% HP enemy for Amarr wearer", "alive=%s hp=%.1f" % [str(vic_ex.alive), vic_ex.total_hp()])
	non_am_atk.set_meta(&"royal_all_factions", false)
	var vic_ex2: EveShip = t1ships[1]
	for layer in vic_ex2.hp:
		vic_ex2.hp[layer] = float(vic_ex2.max_hp.get(layer, 0.0)) * 0.05
	var hp_before2: float = vic_ex2.total_hp()
	k_ex._hit(k_ex._proc(non_am_atk, &"skill"), vic_ex2, 0.5, "impact", true)
	_ok(vic_ex2.alive and vic_ex2.total_hp() > 0.0, "星源狩枪 non-Amarr without 全域共鸣 does NOT execute 5% HP target", "alive=%s hp=%.1f" % [str(vic_ex2.alive), vic_ex2.total_hp()])

	# cast immune
	am_ship.skill_memory.equipment = [Equipment.find("eq_amarr_royal_armor").params.duplicate(true)]
	am_ship.skill_effects.erase("immune")
	Gear.cast(k4am, am_ship)
	_ok(am_ship.skill_effects.has("immune"), "星源装甲 cast grants 2s control immunity to Amarr wearer")

	# combo cast: 2 casts -> echo once, limit 1 per battle
	am_ship.skill_memory.equipment = [Equipment.find("eq_amarr_royal_moon").params.duplicate(true)]
	am_ship.skill_memory.erase("royal_combo_seen")
	am_ship.skill_memory.erase("royal_combo_used")
	am_ship.skill_memory.erase("echo")
	Gear.cast(k4am, am_ship)
	var echo_after_1: bool = am_ship.skill_memory.has("echo")
	am_ship.skill_memory.erase("echo")  # simulate skill engine consuming echo
	am_ship.skill_memory.erase("echoing")
	Gear.cast(k4am, am_ship)
	var echo_after_2: bool = am_ship.skill_memory.has("echo")
	am_ship.skill_memory.erase("echo")
	am_ship.skill_memory.erase("echoing")
	Gear.cast(k4am, am_ship)
	Gear.cast(k4am, am_ship)
	var echo_extra_after_limit: bool = am_ship.skill_memory.has("echo")
	_ok(not echo_after_1 and echo_after_2 and not echo_extra_after_limit,
		"月影皇权核心 grants extra echo after 2 casts, capped at 1 per battle", str([echo_after_1, echo_after_2, echo_extra_after_limit]))

	# 6. Three new effect cards via real use_tactic flow
	# 6a 偏正 royalty_seize
	var msef = MatchSystems.new()
	var sef: Dictionary = msef.new_seat(0, "")
	sef.units.append(_unit("omen", 1))
	sef.units.append(_unit("caracal", 3))
	sef.amarr_royalty = 12
	EffectCards.grant_to(msef, sef, "fx_mxt1sqyldqdw", rng)
	_ok(sef.tactics.size() == 1 and sef.tactics[0].get("implemented", true) or not sef.tactics.is_empty(), "偏正 token created")
	var tok1: Dictionary = sef.tactics[0]
	_ok(tok1.get("target_mode") == "ally_ship" and tok1.get("effect", {}).get("faction") == "艾玛",
		"偏正 requires ally_ship target with 艾玛 faction filter", str(tok1.get("effect")))
	var r_bad: Dictionary = msef.use_tactic(sef, 0, 1, rng) # caracal non-Amarr
	_ok(not bool(r_bad.get("ok", false)), "偏正 rejects non-Amarr target")
	var r_ok: Dictionary = msef.use_tactic(sef, 0, 0, rng)
	_ok(bool(r_ok.get("ok", false)) and int(sef.amarr_royalty) == 7 and int(sef.units[0].level) == 6 and sef.tactics.is_empty(),
		"偏正 steals up to 5 royalty levels to Amarr ship and consumes token", str([sef.amarr_royalty, sef.units[0].level]))
	# pool=0 fails without consuming
	EffectCards.grant_to(msef, sef, "fx_mxt1sqyldqdw", rng)
	sef.amarr_royalty = 0
	var r_zero: Dictionary = msef.use_tactic(sef, 0, 0, rng)
	_ok(not bool(r_zero.get("ok", false)) and sef.tactics.size() == 1, "偏正 fails cleanly on 0 pool without consuming card")

	# 6b 皇权至上 grant 2 Amarr ship cards
	var msup = MatchSystems.new()
	var sup: Dictionary = msup.new_seat(0, "")
	EffectCards.grant_to(msup, sup, "fx_mxt1w185jvt8", rng)
	var def_up: Dictionary = EffectCards.Table.find("fx_mxt1w185jvt8")
	_ok(bool(def_up.implemented) and def_up.text == "获得2张随机【艾玛】舰船牌。", "皇权至上 text fixed and implemented=true")
	var hand_before: int = sup.hand.size()
	var r_up: Dictionary = msup.use_tactic(sup, 0, -1, rng)
	var gained_facs: Array = sup.hand.slice(hand_before).map(func(c): return msup._faction(c))
	_ok(bool(r_up.get("ok", false)) and sup.hand.size() == hand_before + 2 and gained_facs == ["艾玛", "艾玛"] and sup.tactics.is_empty(),
		"皇权至上 grants 2 random Amarr ship cards and consumes token", str(gained_facs))

	# 6c 皇家秘藏 5 non-repeat then fail cleanly
	var msrt = MatchSystems.new()
	var srt: Dictionary = msrt.new_seat(0, "")
	var given_rt: Array = []
	for i in 5:
		EffectCards.grant_to(msrt, srt, "fx_mxt20g96dty3", rng)
		var r_rt: Dictionary = msrt.use_tactic(srt, srt.tactics.size() - 1, -1, rng)
		_ok(bool(r_rt.get("ok", false)), "皇家秘藏 cast " + str(i + 1) + " succeeds")
	var rt_items: Array = srt.armory.map(func(it): return str(it.id))
	var unique_set := {}
	for id in rt_items: unique_set[id] = true
	_ok(rt_items.size() == 5 and unique_set.size() == 5 and rt_items.all(func(id): return Equipment.amarr_royal_ids().has(id)),
		"皇家秘藏 5 casts give all 5 distinct royal equipment items without repeats", str(rt_items))
	EffectCards.grant_to(msrt, srt, "fx_mxt20g96dty3", rng)
	var r_6th: Dictionary = msrt.use_tactic(srt, srt.tactics.size() - 1, -1, rng)
	_ok(not bool(r_6th.get("ok", false)) and srt.armory.size() == 5 and srt.tactics.size() == 1,
		"6th 皇家秘藏 fails cleanly (max 5 per player, token not consumed)")

	# 7. Renamed royal items, support names/texts, effect card overrides, royalty_burst & lifesteal
	var SupTable = load("res://scripts/data/sc_support_table.gd")
	var expected_names := ["卫戍装甲", "裁决火控", "豁免徽章", "合金护盾", "皇室之力"]
	var actual_names: Array = []
	for rid in Equipment.amarr_royal_ids(): actual_names.append(str(Equipment.find(rid).get("name")))
	_ok(actual_names == expected_names, "5 royal equipment names match spec", str(actual_names))
	_ok(str(SupTable.CARDS["sp_auto_636117"].name) == "皇家预备敕令" and not str(SupTable.CARDS["sp_auto_636112"].desc).contains("星源装备"),
		"support cards use clean names/desc", str(SupTable.CARDS["sp_auto_636117"].name))
	_ok(EffectCards.Table.find("fx_mxt1sqyldqdw").name == "皇权加授" and str(EffectCards.Table.find("fx_mxt20g96dty3").text).contains("5件艾玛专属装备"),
		"effect cards use overridden names/text (皇权加授, 皇家秘藏)")

	for am_n in [0, 2]:
		var ms_rb = MatchSystems.new()
		var s_rb: Dictionary = ms_rb.new_seat(0, "")
		for i in am_n: s_rb.units.append(_unit("omen", i))
		EffectCards.grant_to(ms_rb, s_rb, "fx_mxt1y4xs2ijf", rng)
		var r_rb: Dictionary = ms_rb.use_tactic(s_rb, 0, -1, rng)
		_ok(bool(r_rb.get("ok", false)) and int(s_rb.amarr_royalty) == 2 + 2 * am_n, "皇权拥护 royalty_burst exact (" + str(am_n) + " Amarr)", str(s_rb.amarr_royalty))

	var ms_ls = MatchSystems.new()
	var sls: Dictionary = ms_ls.new_seat(0, "")
	sls.units.append(_unit("omen", 0))
	_mount(sls.units[0], "eq_amarr_royal_armor", ms_ls)
	var foes_ls: Dictionary = ms_ls.new_seat(1, "")
	foes_ls.units.append(_unit("caracal", 0))
	var sim_ls = EveBattleSimulator.new(); sim_ls.set_seed(5)
	ms_ls.setup_combat(sim_ls, sls, foes_ls, rng)
	ms_ls.on_combat_start(sim_ls, sls, foes_ls, rng)
	var k_ls = sim_ls.skills
	var ls_ship: EveShip = sim_ls.ships.filter(func(x): return x.team == 0)[0]
	_ok(is_equal_approx(float(ls_ship.skill_memory.mods.get("lifesteal", 0.0)), 0.2), "卫戍装甲 lifesteal=0.2 in live ship mods.lifesteal", str(ls_ship.skill_memory.mods.get("lifesteal")))
	ls_ship.hp.armor = ls_ship.max_hp.armor * 0.5
	ls_ship.hp.shield = ls_ship.max_hp.shield * 0.5
	ls_ship.skill_memory.mods.lifesteal = 0.2
	var armor_gain0: float = ls_ship.hp.armor
	var victim_ls: EveShip = sim_ls.ships.filter(func(x): return x.team == 1)[0]
	Gear.hit(k_ls, ls_ship, victim_ls, 200.0, true)
	var armor_gain: float = ls_ship.hp.armor - armor_gain0
	print("INFO  卫戍装甲 lifesteal heal from applied=200 -> armor gained=", armor_gain, " recovery_factor=", ls_ship.recovery_factor(&"armor"))
	_ok(armor_gain > 25.0 and armor_gain <= 45.0, "lifesteal heals real HP on armor layer from applied damage", "gained=%.2f" % armor_gain)

	# 8. Battlefield monument (3D 艾玛皇权 + top circle level)
	var battle_ps: PackedScene = load("res://scenes/starchess/sc_battle.tscn")
	var bscene: Node = battle_ps.instantiate()
	root.add_child(bscene)
	await process_frame
	await process_frame
	var u_am: Dictionary = Adapter.find_card("omen").duplicate(true)
	u_am["cell"] = Vector2i(8, 5)
	u_am["level"] = 2; u_am["temp_level"] = 0; u_am["equips"] = []
	bscene._units = [u_am]
	bscene._seats[0].amarr_royalty = 27
	bscene._sync_royalty_monument()
	var mon: Node3D = bscene.get("_royalty_monument")
	_ok(is_instance_valid(mon) and mon.visible and mon.get("_label").text == "27",
		"monument appears with Amarr ship and circle shows 27")
	if is_instance_valid(mon):
		var cam: Camera3D = bscene.arena.camera
		var board_center_g: Vector3 = bscene.arena.board.to_global(bscene.arena.board.cell_center(8, 5))
		var tower_screen: Vector2 = cam.unproject_position(mon.global_position + Vector3(0, 7, 0))
		var center_screen: Vector2 = cam.unproject_position(board_center_g)
		var badge_screen: Vector2 = cam.unproject_position(mon.get("_badge").global_position)
		print("INFO  monument screen tower=", tower_screen, " badge=", badge_screen, " board center=", center_screen, " world pos=", mon.global_position)
		_ok(tower_screen.x < center_screen.x - 100.0, "monument on LEFT of battlefield in camera view", "towerX=%.0f centerX=%.0f" % [tower_screen.x, center_screen.x])
		var tower_top_screen: Vector2 = cam.unproject_position(mon.global_position + Vector3(0, float(mon.get("_tower_h")), 0))
		print("INFO  badge Y=", badge_screen.y, " tower top Y=", tower_top_screen.y)
		_ok(badge_screen.y < tower_top_screen.y, "circle badge above tower top on screen", "badgeY=%.0f topY=%.0f" % [badge_screen.y, tower_top_screen.y])
		bscene._seats[0].amarr_royalty = 48
		bscene._sync_royalty_monument()
		_ok(mon.get("_label").text == "48", "monument circle updates to 48")
		# 底座黄圈已移除（纪念碑直接子节点里没有任何 MeshInstance3D 底座环）
		var ground_meshes := []
		for child in mon.get_children():
			if child is MeshInstance3D: ground_meshes.append(child.name)
		_ok(ground_meshes.is_empty(), "no yellow ground ring under tower")
		_ok(is_equal_approx(mon.get("_pivot").rotation_degrees.y, 90.0), "tower yaw = +90 deg CCW around Y")
		# 原宽轴 +X 经 +90°Y 旋转后应平行世界 Z（舰船长轴 FORWARD=-Z）
		var wide_dir: Vector3 = (mon.get("_pivot").global_transform.basis * Vector3.RIGHT).normalized()
		var axis_dot := absf(wide_dir.dot(Vector3.FORWARD))
		print("INFO  tower wide axis after yaw=", wide_dir, " dot with ship FORWARD=", axis_dot)
		_ok(axis_dot > 0.999, "tower horizontal axis aligned parallel with ship axis (FORWARD)");

		bscene._units = []
		bscene._sync_royalty_monument()
		_ok(not mon.visible, "monument hides when no Amarr ships remain")
	root.remove_child(bscene)
	bscene.queue_free()
	await process_frame

	print("RESULT passed=%d failed=%d" % [pass_n, fail_n])
	quit(1 if fail_n > 0 else 0)
