extends SceneTree

const MatchSystems := preload("res://scripts/starchess/sc_match_systems.gd")
const Adapter := preload("res://scripts/starchess/sc_ship_adapter.gd")
const TUNING := preload("res://scripts/starchess/sc_tuning.gd")

var pass_n := 0
var fail_n := 0

func _init() -> void: _run.call_deferred()

func _ok(cond: bool, label: String, detail := "") -> void:
	if cond: pass_n += 1; print("PASS  " + label + (" | " + detail if detail != "" else ""))
	else: fail_n += 1; print("FAIL  " + label + (" | " + detail if detail != "" else ""))

func _run() -> void:
	print("=== StarChess Tuning Verification ===")
	TUNING.reset_to_defaults(false)
	TUNING.online_lock = false
	var ab_base: Dictionary = Adapter.row_to_card(load("res://scripts/data/eve_ship_table.gd").find_row("abaddon"), false)
	var base_hp := int(ab_base.hp)
	var base_cycle := float(ab_base.atk_interval)
	# baseline ship build with defaults
	var ms0 = MatchSystems.new()
	var u0: Dictionary = Adapter.find_card("abaddon").duplicate(true)
	u0["level"] = 1; u0["temp_level"] = 0
	var ships0: Array = ms0.build_board_fleet([u0], 0)
	var raw_hp0: float = ships0[0].total_max_hp()
	var raw_cyc0: float = ships0[0].weapon_cycle

	# 1. Apply tuning + clamping
	TUNING.apply_tuning_dict({
		"rev": 77, "note": "unit test",
		"global": {"hp": 2.0, "dmg": 0.5, "atkSpeed": 1.25, "skillSpeed": 1.2, "moveSpeed": 1.1, "range": 1.0, "battleSpeed": 1.5, "battleTimeLimit": 90.0, "levelHpGain": 0.2, "levelDmgGain": 0.1},
		"ships": {"abaddon": {"hp": 1.5, "dmg": 0.8, "atkSpeed": 0.8}},
	}, false)
	var ab_ui: Dictionary = Adapter.find_card("abaddon")
	_ok(absf(float(ab_ui.hp) - base_hp * 3.0) <= 8.0, "card preview HP reflects global 2.0 * ship 1.5 = 3.0", "ui hp=%d base=%d" % [int(ab_ui.hp), base_hp])
	var ms1 = MatchSystems.new()
	var u1: Dictionary = Adapter.find_card("abaddon").duplicate(true)
	u1["level"] = 1; u1["temp_level"] = 0
	var ships1: Array = ms1.build_board_fleet([u1], 0)
	var tuned_hp: float = ships1[0].total_max_hp()
	_ok(absf(tuned_hp / raw_hp0 - 3.0) < 0.005, "EveShip combat max_hp scales by exact 3.0 (no double scaling from card preview)", "ratio=%.4f" % (tuned_hp / raw_hp0))
	_ok(absf(float(ships1[0].weapon_cycle) - raw_cyc0) < 0.01, "abaddon weapon_cycle scales by 1/(1.25*0.8)=1.0", "cyc=%.4f raw=%.4f" % [ships1[0].weapon_cycle, raw_cyc0])
	# non-abaddon cycle test (omen only gets global 1.25 AS -> cycle / 1.25)
	var u_om := _make_l1("omen"); var om0 = MatchSystems.new().build_board_fleet([u_om], 0)[0]
	var om_raw_cycle: float = (Adapter.row_to_card(load("res://scripts/data/eve_ship_table.gd").find_row("omen"), false).atk_interval)
	_ok(absf(om0.weapon_cycle - om_raw_cycle / 1.25) < 0.01, "omen weapon_cycle shortened by global AS 1.25", "cyc=%.4f expect=%.4f" % [om0.weapon_cycle, om_raw_cycle / 1.25])
	var sim_t1 = EveBattleSimulator.new()
	var own_t1: Dictionary = ms1.new_seat(0, ""); own_t1.units.append(_make_l1("abaddon"))
	var foe_t1: Dictionary = ms1.new_seat(1, ""); foe_t1.units.append(_make_l1("caracal"))
	ms1.setup_combat(sim_t1, own_t1, foe_t1, RandomNumberGenerator.new())
	var ab_sim: EveShip = sim_t1.ships.filter(func(x): return x.team == 0)[0]
	var vic_sim: EveShip = sim_t1.ships.filter(func(x): return x.team == 1)[0]
	var dmg_out: float = ms1.modify_incoming_damage(sim_t1.skills, ab_sim, vic_sim, 100.0)
	_ok(absf(dmg_out - 40.0) < 0.01, "modify_incoming_damage applies global 0.5 * abaddon 0.8 = 0.4 to raw 100 -> 40", "got=%.2f" % dmg_out)
	_ok(absf(TUNING.battle_speed() - 1.5) < 0.001 and absf(TUNING.battle_time_limit() - 90.0) < 0.001, "battle_speed=1.5 and battle_time_limit=90 effective", "")

	# 2. online_lock returns pure vanilla
	TUNING.set_online_lock(true)
	var dmg_online: float = ms1.modify_incoming_damage(sim_t1.skills, ab_sim, vic_sim, 100.0)
	var om_online: float = float(Adapter.find_card("abaddon").hp)
	_ok(absf(dmg_online - 100.0) < 0.01 and absf(om_online - base_hp) < 0.01 and absf(TUNING.battle_speed() - 1.0) < 0.001,
		"online_lock ignores dev overrides and uses production baseline", "dmg=%.1f hp=%.1f" % [dmg_online, om_online])
	TUNING.set_online_lock(false)

	# 3. Real simulator pacing test: slow preset keeps more HP after 14s than vanilla (before 21s ramp)
	var vanilla_rem := _sim_remaining_fraction(false, 14.0)
	var slow_rem := _sim_remaining_fraction(true, 14.0)
	print("INFO  sim 14s remaining HP fraction: vanilla=%.3f slow(hp2.0 dmg0.8)=%.3f" % [vanilla_rem, slow_rem])
	_ok(slow_rem > vanilla_rem + 0.15, "slow pacing preset keeps significantly more fleet HP after 14s of real sim combat", "vanilla=%.3f slow=%.3f" % [vanilla_rem, slow_rem])
	TUNING.reset_to_defaults(false)

	# 4. UI bar in sc_battle scene & overlap check
	TUNING.apply_tuning_dict({"rev": 5, "global": {"hp": 1.6, "dmg": 0.9, "battleTimeLimit": 60}, "ships": {}}, false)
	var ps: PackedScene = load("res://scenes/starchess/sc_battle.tscn")
	var bscene: Node = ps.instantiate()
	root.add_child(bscene)
	await process_frame
	await process_frame
	var bar: Control = bscene.get("_tuning_bar")
	_ok(bar != null and is_instance_valid(bar) and bar.visible, "tuning quick bar visible in offline StarChess scene")
	_ok(absf(float(bscene._battle_time_limit()) - 60.0) < 0.01, "battle scene _battle_time_limit follows tuning (60s)")
	if bar != null and is_instance_valid(bar):
		var brect: Rect2 = bar.get_global_rect()
		var overlaps: Array = []
		for c in bscene.find_children("*", "Button", true, false):
			var btn := c as Button
			if not btn.is_visible_in_tree() or bar.is_ancestor_of(btn): continue
			var br: Rect2 = btn.get_global_rect()
			if brect.intersects(br): overlaps.append(btn.name)
		print("INFO  tuning bar global rect=", brect, " overlapping buttons=", overlaps)
		_ok(overlaps.is_empty(), "tuning bar does not overlap any existing visible buttons", str(overlaps))
		_ok(bar.get_global_rect().position.y < 30.0, "tuning bar anchored at top-left of window", str(bar.get_global_rect()))
	root.remove_child(bscene)
	bscene.queue_free()
	await process_frame
	# 5. Exported release build gating: no button, no network fetch, no overrides applied
	TUNING.apply_tuning_dict({"rev": 99, "global": {"hp": 3.0, "dmg": 0.2, "battleTimeLimit": 120, "battleSpeed": 2.5}, "ships": {}}, false)
	TUNING.test_dev_mode = 0  # 模拟导出正式版
	TUNING.reload_production_baseline()
	var can_fetch := TUNING.start_fetch(root, true)
	var rel_hp_m := TUNING.total_mult("omen", "hp")
	var rel_dmg_m := TUNING.dmg_mult_for("omen")
	var rel_bs := TUNING.battle_speed()
	var rel_tl := TUNING.battle_time_limit()
	_ok(not TUNING.dev_enabled() and not can_fetch and absf(rel_hp_m - 1.0) < 0.001 and absf(rel_dmg_m - 1.0) < 0.001 and absf(rel_bs - 1.0) < 0.001 and absf(rel_tl - 45.0) < 0.001,
		"release export mode: fetch blocked, dev overrides ignored, built-in production baseline (atk0.7/move0.8/time45/speed1.0) applies")
	var ps_rel: PackedScene = load("res://scenes/starchess/sc_battle.tscn")
	var b_rel: Node = ps_rel.instantiate()
	root.add_child(b_rel)
	await process_frame
	await process_frame
	var bar_rel: Control = b_rel.get("_tuning_bar")
	_ok(bar_rel == null or not is_instance_valid(bar_rel) or not bar_rel.visible, "release export mode: tuning UI bar is never created/visible")
	root.remove_child(b_rel)
	b_rel.queue_free()
	await process_frame
	TUNING.test_dev_mode = -1
	TUNING.reset_to_defaults(false)
	TUNING.reset_to_defaults(false)
	print("RESULT passed=%d failed=%d" % [pass_n, fail_n])
	quit(1 if fail_n > 0 else 0)


func _make_l1(id: String) -> Dictionary:
	var u: Dictionary = Adapter.find_card(id).duplicate(true)
	u["level"] = 1; u["temp_level"] = 0; u["equips"] = []
	return u


func _sim_remaining_fraction(slow: bool, seconds: float) -> float:
	if slow: TUNING.apply_tuning_dict({"global": {"hp": 2.0, "dmg": 0.8}, "ships": {}}, false)
	else: TUNING.reset_to_defaults(false)
	var ms = MatchSystems.new()
	var a: Dictionary = ms.new_seat(0, "")
	var b: Dictionary = ms.new_seat(1, "")
	var ids := ["abaddon", "omen", "maller", "punisher"]
	for i in ids.size():
		a.units.append(_card_at(ids[i], 7, 2 + i * 2))
		b.units.append(_card_at(ids[i], 2, 2 + i * 2))
	var rng := RandomNumberGenerator.new(); rng.seed = 4242
	var sim := EveBattleSimulator.new()
	sim.set_seed(4242)
	ms.setup_combat(sim, a, b, rng)
	ms.on_combat_start(sim, a, b, rng)
	var steps := int(seconds * 30.0)
	for i in steps:
		if sim.finished: break
		sim.step(1.0 / 30.0)
		var skills = sim.skills
		if skills != null and skills.has_method("step"): pass
	var total_max := 0.0
	var total_cur := 0.0
	for sh in sim.ships:
		# sum max_hp dict layers current hp dict layers
		for layer in sh.max_hp.keys():
			total_max += float(sh.max_hp[layer])
			total_cur += maxf(0.0, float(sh.hp[layer]))
	return total_cur / maxf(1.0, total_max)


func _card_at(id: String, row: int, col: int) -> Dictionary:
	var u: Dictionary = Adapter.find_card(id).duplicate(true)
	u["cell"] = Vector2i(row, col); u["level"] = 5; u["temp_level"] = 0; u["equips"] = []
	return u
