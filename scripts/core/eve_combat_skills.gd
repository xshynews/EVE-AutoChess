extends RefCounted

## Owned by one simulator. All deadlines are simulation times, never frame
## timers. Each contact checks its recipient again before modifying any state.
const Gear := preload("res://scripts/starchess/sc_combat_equipment.gd")
const Rules := preload("res://scripts/data/eve_skill_rules.gd")
const TUNING := preload("res://scripts/starchess/sc_tuning.gd")
const Targets := preload("res://scripts/core/eve_skill_targets.gd")
const CELL := Targets.CELL
const EPS := .000001
const SC_SKILL_WINDUP_SEC := 0.32
const MAX_GUARD_ABSORB := .8 # Two full Lv100 flights still share damage.
const LASER_MUTEX_SEC := 0.58 # Covers the full 0.56s powered beam.
const BLINK_SETTLE_SEC := 0.16
const BLINK_SKILL_KEYS := [&"abaddon", &"typhoon", &"ferox", &"omen", &"dragoon", &"prophecy", &"incursus"]
const LASER_SKILL_KEYS := [&"coercer", &"maller", &"apocalypse", &"executioner", &"augoror", &"inquisitor"]
const DRONE_CAST_KEYS := ["algos", "vexor", "inquisitor"]
# 王者万象棋 v2.3.1（2027-01-02）米莱狄机械仆从面板：
# 455 生命 / 1080 主人生命，自身法攻 91 / 主人 117，攻速 1.0 / 主人 0.6。
const INQUISITOR_DRONE_HP_RATIO := 455.0 / 1080.0
const INQUISITOR_DRONE_ATTACK_RATIO := 91.0 / 117.0
const INQUISITOR_DRONE_SPEED_RATIO := 1.0 / 0.6

var _owner: WeakRef
var sim: EveBattleSimulator:
	get: return _owner.get_ref()
var aim: Targets
var casts := {} # source id -> newest live activation
var extra_casts := {} # source id -> [older live activations] (Algos drones stack independently)
var priority := {} # team -> pulled target
var _moves := {}
var _assists := {}
var _serial := 0
var _opening := true
# CommanderSkills overrides step() without arguments. Carry the simulator tick across phases.
var _tick_dt: float
var _burns := {} # Independent tick schedules keyed by (source, target).
var _fields := []
var _pending := []


static func _sc_level(s: EveShip) -> int:
	return int(s.get_meta(&"starchess_level")) if s.has_meta(&"starchess_level") else 0


func _rule(s: EveShip) -> Dictionary:
	if s.ship_key == &"tempest" and s.get_meta(&"sc_t2", false):
		return {"fortress":true, "reach":-1, "flat":80., "armor":.6, "stun":2.5}
	if not s.has_meta(&"sc_v21") and Rules.PVE_OVERRIDES.has(s.ship_key):
		return Rules.PVE_OVERRIDES[s.ship_key]
	var stage := Rules.milestone(_sc_level(s))
	if not stage: return Rules.BOOK.get(s.ship_key, {})
	if s.skill_memory.get("stage", 0) != stage:
		s.skill_memory.stage = stage
		s.skill_memory.rule = Rules.for_level(s.ship_key, stage)
	return s.skill_memory.rule


## Passive contacts have their own serial and never overwrite a paid cast.
func _proc(s: EveShip, damage_origin: StringName = &"proc") -> Dictionary:
	_serial += 1
	return {"source":s,"key":String(s.ship_key),"rule":_rule(s),"serial":_serial,
		"start":sim.elapsed,"index":0,"count":1,"damage_origin":damage_origin}


func _nearest_n(s: EveShip, center: Vector3, n: int, friendly := false, radius := INF) -> Array:
	var pool := aim.around(s,center,radius,friendly)
	pool.sort_custom(func(a,b): return center.distance_squared_to(a.body.position) < center.distance_squared_to(b.body.position))
	return pool.slice(0,n)


func _scaled(s: EveShip, pair: Array, armor := false) -> float:
	return pair[0] + pair[1] * _power(s, armor)


func _init(owner: EveBattleSimulator) -> void:
	_owner = weakref(owner)
	_tick_dt = owner.FIXED_STEP
	aim = Targets.new(owner.ships, owner.rng)


func reset() -> void:
	sim.sc_pacing.clear()
	for s in sim.ships:
		if s.has_meta(&"sc_pacing"):
			sim.sc_pacing_for(s)
		var stats := Rules.Stats.get_stats(s.ship_key)
		s.skill_cap = stats.get("cap_init", 0)
		s.skill_cap_max = stats.get("cap_max", 0)
		if not s.has_meta(&"sc_v21") and Rules.PVE_CAP.has(s.ship_key):
			var cap: Array = Rules.PVE_CAP[s.ship_key]
			s.skill_cap = cap[0]
			s.skill_cap_max = cap[1]
		s.skill_casts = 0
		s.skill_effects.clear()
		s.skill_memory.clear()
		s.skill_barriers.clear()
		if s.has_meta(&"starchess_level") or s.has_meta(&"sc_cap_max_delta"):
			var r := _rule(s)
			var delta := int(s.get_meta(&"sc_cap_max_delta",0))
			s.skill_cap_max = maxi(10, int(s.skill_cap_max)+delta)
			_sync_cap_stage(s,Rules.milestone(_sc_level(s)))
			var mods: Dictionary = s.get_meta(&"sc_mods",{})
			s.skill_cap = s.skill_cap_max if r.has("full_cap") else minf(s.skill_cap_max,s.skill_cap + mods.get("cap_init",0))
			s.skill_memory.mods = mods.duplicate()
			s.skill_memory.equipment = s.get_meta(&"sc_equipment",[])
			if r.has("fortress"):
				s.skill_memory.fortress = true
				s.skill_effects.immune = {"until":INF, "value":1., "serial":-1}
			Gear.prepare(s)
		# [WHY] 调参 apply_to_ship 设的 skillSpeed 会被本函数上面的 cap 重置覆盖；
		# 在重置完成后按最终 cap 再乘一次，才能让技能频率滑条真正生效。
		# 仅星舰万象棋舰船带 sc_v21，不影响守卫边境。
		if s.has_meta(&"sc_v21"):
			var sf_m := TUNING.total_mult(str(s.ship_key), "skillSpeed")
			var ci_m := TUNING.ship_mult(str(s.ship_key), "capInit")
			var cm_m := TUNING.ship_mult(str(s.ship_key), "capMax")
			if (absf(sf_m - 1.0) > 0.0005 or absf(ci_m - 1.0) > 0.0005 or absf(cm_m - 1.0) > 0.0005) and s.skill_cap_max > 0.0:
				var div := maxf(0.0001, sf_m)
				var base_max := float(s.skill_cap_max)
				var base_init := float(s.skill_cap)
				s.skill_cap_max = maxf(1.0, base_max * cm_m / div)
				s.skill_cap = minf(s.skill_cap_max, base_init * ci_m / div)


func _sync_cap_stage(s: EveShip, stage: int) -> void:
	var delta := int(_rule(s).get("cap_delta",0))
	var previous := float(s.skill_memory.get("cap_stage_applied",0.))
	var base := s.skill_cap_max-previous
	s.skill_cap_max = maxf(10.,base+delta)
	s.skill_cap = minf(s.skill_cap,s.skill_cap_max)
	s.skill_memory.cap_stage_applied = s.skill_cap_max-base
	s.skill_memory.cap_stage = stage


func clear() -> void:
	while not casts.is_empty():
		_close(casts.values()[0], true)
	extra_casts.clear()
	for id: int in sim.sc_pacing:
		sim.sc_pacing[id].clear_pending()
	for s in sim.ships:
		s.skill_effects.clear()
		s.skill_barriers.clear()
		s.skill_memory.clear()
	_moves.clear()
	_assists.clear()
	priority.clear()
	_burns.clear()
	_pending.clear()
	_fields.clear()


func _emit(c: Dictionary, kind: String, target: EveShip, data := {}) -> void:
	var s: EveShip = c.source
	var e := {"kind":kind, "source_id":s.id, "serial":c.serial, "ship":c.key,
		"target_id":target.id, "time":sim.elapsed, "from":s.body.position,
		"to":target.body.position, "elapsed":sim.elapsed - float(c.start)}
	var stage := Rules.milestone(_sc_level(s))
	if stage: e.milestone = stage
	e.merge(data, true)
	e.make_read_only()
	sim.skill_event.emit(e)


func _is_cast_live(c: Dictionary) -> bool:
	var id: int = c.source.id
	if casts.has(id) and is_same(casts[id], c): return true
	for active: Dictionary in extra_casts.get(id, []):
		if is_same(active, c): return true
	return false


## Algos stacks one independent drone group per cast. Keep the newest cast in
## `casts` for existing single-cast readers, and park older live casts here.
func _stash_cast(c: Dictionary) -> void:
	var id: int = c.source.id
	if not casts.has(id) or not is_same(casts[id], c): return
	casts.erase(id)
	var list: Array = extra_casts.get_or_add(id, [])
	list.append(c)


func _remove_cast(c: Dictionary) -> bool:
	var id: int = c.source.id
	if casts.has(id) and is_same(casts[id], c):
		casts.erase(id)
		var list: Array = extra_casts.get(id, [])
		if not list.is_empty():
			casts[id] = list.pop_back()
			if list.is_empty(): extra_casts.erase(id)
		return true
	var list: Array = extra_casts.get(id, [])
	for i in range(list.size() - 1, -1, -1):
		if is_same(list[i], c):
			list.remove_at(i)
			if list.is_empty(): extra_casts.erase(id)
			return true
	return false


func _end_cloak(c: Dictionary) -> void:
	var effects: Dictionary = c.source.skill_effects
	if effects.get("untargetable", {}).get("serial") == c.serial:
		effects.erase("untargetable")


func _close(c: Dictionary, cancel := false) -> void:
	if not _remove_cast(c):
		return
	for id in _moves.keys():
		if _moves[id].serial == c.serial:
			_moves.erase(id)
	_end_cloak(c)
	if cancel:
		# Active fields, summons and unspent temporary layers collapse.
		for unit in sim.ships:
			for effect in unit.skill_effects.keys():
				var sustained: bool = effect in ["immune","ew_immune","stun_immune","guard","armor_boost","boost_flat","shield_boost","shield_boost_flat","speed","power"]
				if unit.skill_effects[effect].serial == c.serial and (sustained or (effect == "stun" and c.key == "drake")):
					unit.skill_effects.erase(effect)
			if unit == c.source and c.key == "harbinger" and unit.get_meta(&"sc_t2", false): continue
			unit.skill_barriers = unit.skill_barriers.filter(func(b): return b.serial != c.serial)
	var sm: Dictionary = c.source.skill_memory
	if sm.erase("echo"):
		var pending_need: int = int(sm.get("royal_combo_pending", 0))
		sm.erase("royal_combo_pending")
		if cancel:
			if pending_need > 0:
				sm.royal_combo_used = maxi(0, int(sm.get("royal_combo_used", 1)) - 1)
				sm.royal_combo_seen = maxi(0, pending_need - 1)
		else:
			c.source.skill_cap = c.source.skill_cap_max
			sm.echoing = true
	_emit(c, "cancel" if cancel else "end", c.target)


func _prune_guards(owner: EveShip) -> void:
	var m := owner.skill_memory
	var times: Array = m.get("guards", [])
	if not m.has("guard_units"):
		while not times.is_empty() and times.front() <= sim.elapsed + EPS:
			times.pop_front()
		return
	# Ascension can detach a guard between ticks. Never expire or kill its new hull.
	var units: Array = m.guard_units
	for i in range(units.size() - 1, -1, -1):
		var unit: EveShip = units[i]
		var guard := unit.skill_memory
		if unit.alive and guard.get("drone_only", false) and not guard.get("instant_clone", false) \
				and guard.get("summoner_id", -1) == owner.id and guard.get("expires", 0.) > sim.elapsed + EPS:
			continue
		units.remove_at(i)
		if i < times.size(): times.remove_at(i)


func _expire_unit(s: EveShip) -> void:
	s.alive = false
	if s.has_meta(&"sc_pacing"):
		sim.sc_pacing_for(s).clear_pending()


## keep_drones: owner died (or revived) — let independent drones finish their
## own countdown / stay alive until destroyed instead of expiring with owner.
func interrupt(s: EveShip, keep_drones := false) -> void:
	if s.has_meta(&"sc_pacing"):
		sim.sc_pacing_for(s).cancel_windups()
	var active: Array = []
	if casts.has(s.id): active.append(casts[s.id])
	active.append_array(extra_casts.get(s.id, []))
	for c: Dictionary in active:
		if keep_drones and c.key in DRONE_CAST_KEYS:
			continue
		_close(c, true)
	if not keep_drones:
		s.skill_memory.erase("drone")
		for drone in s.skill_memory.get("wing",[]): _expire_unit(drone.unit)
		s.skill_memory.erase("wing")
		if s.skill_memory.has("guard_units"): _prune_guards(s)
		s.skill_memory.erase("guards")
		for guard in s.skill_memory.get("guard_units", []): _expire_unit(guard)
		s.skill_memory.erase("guard_units")
	s.skill_memory.erase("ashes")
	s.skill_memory.erase("growth")
	_moves.erase(s.id)


func before_tick(dt: float) -> void:
	_tick_dt = dt
	if _opening:
		_opening = false
		_open_battle()
	_ongoing()
	Gear.refresh_cap_auras(self)
	for s in sim.ships:
		if not s.alive:
			continue
		if s.skill_memory.has("armor_strips"): Gear.restore_armor(s, sim.elapsed)
		if s.skill_memory.get("expires",INF) <= sim.elapsed:
			_expire_unit(s)
			continue
		for k in s.skill_effects.keys():
			if s.skill_effects[k].until <= sim.elapsed + EPS:
				s.skill_effects.erase(k)
		for i in range(s.skill_barriers.size()-1, -1, -1):
			if s.skill_barriers[i].until <= sim.elapsed + EPS:
				s.skill_barriers.remove_at(i)
		if s.skill_cap_max > 0 and not s.cap_dry and not s.skill_effects.has("cap_lock"):
			var regen := (0. if s.has_meta(&"sc_v21") else s.cap_regen) + float(s.skill_memory.get("aura_cap",0.)) + float(s.skill_memory.get("mods",{}).get("cap_regen",0.))
			s.skill_cap = minf(s.skill_cap_max, s.skill_cap + regen * dt)
		if s.skill_memory.get("equipment",[]).size(): Gear.tick(self,s)
		if s.skill_memory.has("global_ash"): _global_ash(s)
		if s.ship_key == &"slasher" and s.get_meta(&"sc_t2", false):
			var next := float(s.skill_memory.get("pulse_at", 3.))
			if sim.elapsed + EPS >= next:
				s.skill_memory.pulse_at = next + 3.
				var pulse := _proc(s)
				for enemy in aim.around(s, s.body.position, 2. * CELL):
					_hit(pulse, enemy, .1 * _power(s, false))
		if s.ship_key==&"scythe" and s.has_meta(&"starchess_level"):
			var stage := Rules.milestone(_sc_level(s))
			if stage != s.skill_memory.get("cap_stage",0): _sync_cap_stage(s,stage)
		if s.skill_effects.get("armor_shred", {}).has("stacks"):
			var shred: Dictionary = s.skill_effects.armor_shred
			var stacks: Array = shred.stacks
			while stacks.size() and stacks.front() <= sim.elapsed+EPS: stacks.pop_front()
			shred.value = stacks.size() * shred.points
		if s.skill_memory.has("guards") or s.skill_memory.has("guard_units"):
			_prune_guards(s)


func on_attack(s: EveShip) -> bool:
	if s.has_meta(&"sc_summon"):
		var enemy: EveShip = sim._ship_by_id.get(s.target_id)
		if enemy: Gear.attack(self,s,enemy)
		return false
	if s.has_meta(&"sc_v21") and s.skill_cap_max > 0. and not s.skill_effects.has("cap_lock"):
		# Bound Apocalypse hooks award the entire 5/10 on attack resolution.
		var apoc := s.ship_key == &"apocalypse"
		if not (apoc and s.skill_memory.has("basic_cap_mult") and sim.has_meta(&"sc_keyword_hooks")):
			var gain := 10. if apoc and s.get_meta(&"sc_t2", false) else 5.
			_change_cap(s, gain)
	if s.has_meta(&"sc_v21") and s.ship_key == &"burst" and _sc_level(s) >= 40:
		for ally in aim.allies(s, "shield", 1, true):
			_heal(_proc(s), ally, &"shield", _rule(s).basic_repair)
	if s.ship_key == &"prophecy":
		s.skill_memory.stacks = s.skill_memory.get("stacks", 0) + 1
	if s.ship_key == &"stabber" and casts.has(s.id):
		_emit(casts[s.id], "shot", casts[s.id].target, {"index":casts[s.id].shots})
		casts[s.id].shots += 1
	var t: EveShip = sim._ship_by_id.get(s.target_id)
	if not Targets.valid(t): return false
	if s.skill_memory.get("equipment",[]).size(): Gear.attack(self,s,t)
	# A level loss blocks new unlocks, but active stances keep their saved attacks.
	if _sc_level(s) >= 10 \
			or (s.ship_key == &"typhoon" and s.skill_effects.has("domination")) \
			or (s.ship_key == &"cyclone" and s.skill_memory.get("revenge") is Dictionary):
		if _evolved_attack(s,t): return true
	return not t.alive


func attack_speed(s: EveShip) -> float:
	var value := 1. + float(s.skill_effects.get("speed", {}).get("value", 0.))
	value += float(s.skill_memory.get("burst_speed",0.))
	value += float(s.skill_effects.get("link_speed",{}).get("value",0.))
	value -= float(s.skill_effects.get("slow",{}).get("value",0.))
	var t: EveShip = sim._ship_by_id.get(s.target_id)
	if t: value += float(t.skill_effects.get("rapid_mark",{}).get("value",0.))
	value += float(s.skill_memory.get("gear_speed",0.))
	if s.skill_memory.has("speed_limit"): value = minf(value,s.weapon_cycle*s.skill_memory.speed_limit)
	var fixed := float(s.skill_memory.get("mods", {}).get("fixed_speed", 0.))
	if fixed > 0.: return s.weapon_cycle * fixed
	return maxf(.1,value)


func attack_factor(s: EveShip, armor: bool) -> float:
	var factor := 1. + float(s.skill_effects.get("power", {}).get("value", 0.))
	if armor:
		factor += float(s.skill_effects.get("armor_boost", {}).get("value", 0.))
	else:
		factor += float(s.skill_memory.get("growth", 0.))
	if s.skill_memory.has("mods") and s.attack > 0.:
		var mods: Dictionary = s.skill_memory.mods
		var prefix := "armor_dmg_" if armor else "shield_dmg_"
		var flat := float(mods.get(prefix+"flat",0.))
		if armor:
			flat += float(s.skill_memory.get("prophecy_gain",0.)) + float(s.skill_effects.get("boost_flat",{}).get("value",0.))
		else:
			flat += float(s.skill_memory.get("extra_shield",0.))
		factor = (factor + flat/s.attack) * (1. + float(mods.get(prefix+"pct",0.)))
	return factor


func modify_damage(s: EveShip, victim: EveShip, raw: float, quality: int, basic: bool) -> float:
	if basic and not s.has_meta(&"sc_v21"):
		raw *= attack_factor(s, victim.hp.shield <= 0.)
		if quality == EveCombatCore.HitQuality.WRECKING:
			raw *= 1. - float(s.skill_effects.get("crit_down", {}).get("value", 0.))
	if s.skill_memory.has("mods"):
		s.skill_memory.shield_hit = victim.hp.shield > 0.
		raw *= 1. + float(s.skill_memory.mods.get("damage",0.))
		if s.skill_memory.equipment.size(): raw = Gear.outgoing(self,s,victim,raw,basic)
	return _incoming_damage(s, victim, raw, basic)


func _incoming_damage(s: EveShip, victim: EveShip, raw: float, basic: bool) -> float:
	if victim.skill_effects.has("invulnerable"): return 0.
	if victim.skill_memory.get("equipment",[]).size(): raw = Gear.incoming(self,s,victim,raw,basic)
	for effect in ["vulnerable","shield_shred"]:
		if victim.skill_effects.has(effect) and (effect != "shield_shred" or victim.hp.shield > 0.):
			raw *= 1. + float(victim.skill_effects[effect].value)
	if victim.skill_memory.has("fortress"): raw *= .7
	raw *= 1. - .02 * int(victim.skill_memory.get("glory", 0))
	raw *= 1. - float(victim.skill_memory.get("aura_guard",0.))
	raw *= 1. - float(victim.skill_effects.get("guard", {}).get("value", 0.))
	if victim.skill_memory.has("guards"):
		_prune_guards(victim)
		var guards: Array = victim.skill_memory.guards
		if not guards.is_empty():
			raw *= 1. - minf(MAX_GUARD_ABSORB, guards.size() * float(_rule(victim).absorb))
	if casts.has(victim.id) and victim.ship_key in [&"tristan", &"talwar", &"harbinger"]:
		_emit(casts[victim.id], "block", s)
	if not s.has_meta(&"sc_v21") and victim.skill_memory.has("hit_limit"): raw = minf(raw,victim.total_max_hp()*victim.skill_memory.hit_limit)
	return raw


func _own_crit(s: EveShip) -> float:
	var m := s.skill_memory
	return s.base_crit_rate + float(m.mods.get("crit_rate", 0.)) - float(m.get("shared_crit", 0.)) \
		- float(s.skill_effects.get("crit_rate_down", {}).get("value", 0.))


func _crit(s: EveShip) -> Dictionary:
	var m := s.skill_memory
	var chance := _own_crit(s)
	var bonus := 0.
	var shield := false
	var painter := 0.
	# A source can die or be debuffed between the support tick and the shot.
	if m.has("shared_crit"):
		for ally in sim.ships:
			if ally.team == s.team and ally.ship_key == &"caracal" and ally.alive and ally.total_hp() > 0.:
				var shared := clampf(_own_crit(ally), 0., 1.)
				chance += shared
				shield = shared >= 1.
				break
	for item in m.equipment:
		bonus = maxf(bonus, item.get("crit_dmg", 0.))
		if item.get("shield_crit", false) and not item.has("shared_crit"): shield = true
		if item.has("shield_crit_flat"):
			# The on-hit flat bonus does not amplify its own critical proc.
			var dual := _power(s, false) + _power(s, true) - 2. * float(m.get("painter_gain", 0.))
			painter += item.shield_crit_flat + item.shield_crit_dual_pct * dual
	var extra := maxf(0., s.base_crit_effect - 1. + bonus) * maxf(0., 1. - float(s.skill_effects.get("crit_down", {}).get("value", 0.)))
	return {"chance":chance, "mult":1. + extra, "shield":shield, "painter":painter}


func _shield_skill_crit(s: EveShip, amount: float) -> float:
	var crit := _crit(s)
	if crit.shield and sim.rng.randf() < crit.chance: return amount * crit.mult + crit.painter
	return amount


const COUNTER_K := 1.0


## One roll and one modifier/contact dispatch per volley, even across layer breaks.
func basic_pierces_shield(s: EveShip) -> bool:
	if s.ship_key != &"prophecy" or not s.has_meta(&"sc_v21"): return false
	var r := _rule(s)
	return r.get("shield_pierce", false) and int(s.skill_memory.get("stacks", 0)) >= int(r.get("final_stage", 30))


func basic_channels(s: EveShip, t: EveShip) -> Dictionary:
	var shield := _power(s, false)
	var armor := _power(s, true)
	var hull := shield + armor
	var share := shield / hull if hull > 0. else .5
	var offset := COUNTER_K * (share - .5)
	shield = hull * (1. + offset)
	armor = hull * (1. - offset)
	for p in s.skill_memory.equipment:
		if p.has("basic_shield_ratio"):
			shield += p.get("basic_flat", 0.) + _power(s, false) * p.basic_shield_ratio
	var crit := _crit(s)
	var rolled: bool = crit.chance > 0. and sim.rng.randf() < crit.chance
	if rolled:
		armor *= crit.mult
		hull *= crit.mult
		if crit.shield: shield = shield * crit.mult + crit.painter
	var front := &"hull"
	for layer in EveCombatCore.LAYERS:
		if t.hp[layer] > 0. or t.skill_barriers.any(func(b): return b.layer == layer and b.left > 0.):
			front = layer
			break
	var powers := {&"shield":shield, &"armor":armor, &"hull":hull}
	powers.reference = powers[front]
	powers.critical = rolled and (front != &"shield" or crit.shield)
	return powers


func _apply_channels(t: EveShip, raw: float, s: EveShip, skip: float, channels: Dictionary) -> Dictionary:
	var bypass := clampf(s.shield_pierce + float(s.skill_memory.mods.get("bypass_shield_ratio", 0.)), 0., 1.)
	if skip != 0.: bypass = clampf(skip, 0., 1.)
	var applied := 0.
	s.skill_memory.armor_was_up = t.hp.armor > 0.
	var layers := {}
	var breaks: Array[StringName] = []
	var limit := t.total_max_hp() * float(t.skill_memory.get("hit_limit", INF))
	var scale := maxf(0., raw) / maxf(.0001, channels.get("reference", 1.))
	var armor_shred := float(t.skill_effects.get("armor_shred", {}).get("value", 0.))
	for direct in [false, true]:
		var fraction := bypass if direct else 1. - bypass
		for layer in EveCombatCore.BYPASS_SHIELD_LAYERS if direct else EveCombatCore.LAYERS:
			if fraction <= 0. or applied >= limit: break
			var power := scale * float(channels.get(layer, 1.))
			var left := minf(limit - applied, fraction * power)
			if left <= 0.: break
			# Flat defense applies once per contact, only to the armor pool.
			if layer == &"armor" and armor_shred > 0.:
				left = minf(limit - applied, left + armor_shred)
				armor_shred = 0.
			var requested := left
			for b in t.skill_barriers:
				if b.layer != layer or b.left <= 0.: continue
				var absorbed := minf(left, b.left)
				b.left -= absorbed
				left -= absorbed
			var used := minf(t.hp[layer], left)
			t.hp[layer] -= used
			left -= used
			var dealt := requested - left
			if dealt > 0.:
				applied += dealt
				layers[layer] = layers.get(layer, 0.) + dealt
				if used > 0. and t.hp[layer] <= 0.: breaks.append(layer)
			if left <= 0.: break
			fraction -= dealt / maxf(.0001, power)
	if t.has_meta(&"sc_v21") and t.max_hp.hull > 0. and t.hp.hull <= 0.:
		t.hp.shield = 0.
		t.hp.armor = 0.
		t.skill_barriers.clear()
	s.skill_memory.shield_hit = layers.get(&"shield", 0.) > 0.
	s.skill_memory.shield_applied = layers.get(&"shield", 0.)
	return {"applied":applied, "applied_by_layer":layers, "breaks":breaks}


## Merge temporary pools only during damage resolution. They take damage
## first, expire independently, cannot be repaired and never inflate max HP.
func apply_damage(victim: EveShip, raw: float, profile: PackedFloat32Array, pierce: float, skip: float, source: EveShip = null, channels := {}) -> Dictionary:
	if source and source.has_meta(&"sc_v21"):
		return _apply_channels(victim, raw, source, skip, channels)
	var resists := victim.resists
	var bypass := float(source.skill_memory.get("bypass",0.)) if source else 0.
	if bypass > 0.:
		resists = resists.duplicate(true)
		for layer in EveCombatCore.LAYERS:
			for i in resists[layer].size(): resists[layer][i] *= 1.-minf(1.,bypass)
	if victim.skill_effects.has("shred"):
		resists = resists.duplicate()
		var shield: PackedFloat32Array = resists.shield.duplicate()
		for i in shield.size():
			shield[i] = maxf(0., shield[i] - victim.skill_effects.shred.value)
		resists.shield = shield
	for b in victim.skill_barriers:
		victim.hp[b.layer] += b.left
	var result := EveCombatCore.apply_damage(victim.hp, resists, raw, profile, false, pierce, skip)
	var taken: Dictionary = result.applied_by_layer.duplicate()
	for b in victim.skill_barriers:
		var used := minf(b.left, taken.get(b.layer, 0.))
		b.left -= used
		taken[b.layer] = taken.get(b.layer, 0.) - used
		victim.hp[b.layer] = maxf(0., victim.hp[b.layer] - b.left)
	return result


func on_damage(s: EveShip, victim: EveShip, applied := 0., basic := false) -> void:
	if applied > 0. and s.team != victim.team and victim.has_meta(&"sc_v21"):
		if victim.alive and victim.skill_cap_max > 0. and not victim.has_meta(&"sc_summon") and not victim.skill_effects.has("cap_lock"):
			var gain := clampf(applied / maxf(1., victim.total_max_hp()) * 50., .5, 15.)
			_change_cap(victim, gain)
		if s.ship_key == &"coercer" and s.get_meta(&"sc_t2", false):
			s.skill_memory.glory = mini(10, int(s.skill_memory.get("glory", 0)) + 1)
		if s.ship_key == &"moa" and s.get_meta(&"sc_t2", false):
			_effect(_proc(s), victim, "crit_rate_down", INF, .5)
	if s.skill_memory.get("equipment",[]).size(): Gear.hit(self,s,victim,applied,basic)
	if victim.skill_memory.get("equipment",[]).size(): Gear.received(self,s,victim,applied,basic)
	if victim.total_hp() <= 0. and _sc_level(victim) >= 10 and _revive(victim): return
	if s.ship_key == &"omen":
		_assists.get_or_add(victim.id, {})[s.id] = s
	if victim.total_hp() > 0.:
		return
	# Cloak and revives have resolved. Set any kill mark before _on_death consumes it.
	if applied > 0. and s.alive and s.team != victim.team:
		Gear.on_kill(self, s, victim, basic)
	for ally: EveShip in _assists.get(victim.id, {}).values():
		if ally.alive:
			if ally.has_meta(&"sc_v21"):
				_barrier(_proc(ally), ally, &"armor", Rules.BOOK.omen.assist, INF)
			else:
				ally.max_hp.armor += Rules.BOOK.omen.assist
				ally.hp.armor += Rules.BOOK.omen.assist
	_assists.erase(victim.id)
	interrupt(victim, true)
	_on_death(victim)


static func blocks_debuff(t: EveShip, name: String) -> bool:
	if name == "ew":
		return t.skill_memory.has("debuff_immune") or t.skill_effects.has("ew_immune") or t.skill_effects.has("immune")
	return name in Gear.DEBUFFS and t.skill_memory.has("debuff_immune")


func _effect(c: Dictionary, t: EveShip, name: String, duration: float, value := 1.) -> void:
	if not Targets.valid(t):
		# A kill during Abaddon's untargetable phase still grants its own guard/invulnerable.
		if not (name in ["guard", "invulnerable"] and c.get("kill_blink", false) and t == c.source and t.alive):
			return
	if blocks_debuff(t, name): return
	if name in ["slow", "move_slow"] and t.skill_memory.has("slow_immune"): return
	if name == "stun" or (t.has_meta(&"sc_v21") and name in Gear.CONTROLS):
		if t.skill_effects.has("immune") or t.skill_memory.has("fortress"): return
		if name == "stun" and (t.skill_effects.has("stun_immune") or (not t.has_meta(&"sc_v21") and t.skill_effects.has("ew_immune"))):
			return
		if t.skill_memory.has("cc_shield"):
			var p: Dictionary = t.skill_memory.cc_shield
			t.skill_memory.erase("cc_shield")
			var defense := _proc(t)
			_barrier(defense, t, &"shield", p.first_cc_shield, INF)
			_effect(defense, t, "immune", p.cc_immunity)
			return
		if name == "stun": interrupt(t)
	var stop := sim.elapsed + duration
	if t.skill_effects.has(name):
		stop = maxf(stop, t.skill_effects[name].until)
		if name == "recovery_down" and t.has_meta(&"sc_v21"): value = maxf(value, t.skill_effects[name].value)
	t.skill_effects[name] = {"until":stop, "value":value, "serial":c.serial}
	if name in ["immune","ew_immune"]: t.jam_disabled = 0.
	if name in ["immune", "stun_immune"] or (name == "ew_immune" and not t.has_meta(&"sc_v21")):
		t.skill_effects.erase("stun")
	_emit(c, "status", t, {"effect":name, "amount":value, "duration":duration})


func _barrier(c: Dictionary, t: EveShip, layer: StringName, amount: float, duration: float) -> void:
	t.skill_barriers.append({"layer":layer, "left":amount, "until":sim.elapsed+duration, "serial":c.serial})
	_emit(c, "barrier", t, {"layer":layer, "amount":amount, "duration":duration})


func _heal(c: Dictionary, t: EveShip, layer: StringName, amount: float) -> float:
	if not t or not t.alive:
		return 0.
	var gained: float = c.source._repair_layer(t, layer, amount)
	if gained > 0.:
		_emit(c, "repair", t, {"amount":gained, "layer":layer})
	return gained


func _change_cap(t: EveShip, amount: float) -> float:
	# Flush external gains first, then account for only the charge that fits.
	if t.skill_memory.has("cap_booster"): Gear.observe_cap(t)
	var before := t.skill_cap
	t.skill_cap = clampf(before + amount, 0., t.skill_cap_max)
	if t.skill_memory.has("cap_booster"): Gear.observe_cap(t)
	return t.skill_cap - before


func _charge(c: Dictionary, t: EveShip, amount: float) -> void:
	if amount > 0 and t.skill_effects.has("cap_lock"): return
	_emit(c, "charge", t, {"amount":_change_cap(t, amount)})


func _power(s: EveShip, armor: bool) -> float:
	if not s.has_meta(&"sc_v21"): return s.attack * attack_factor(s, armor)
	var mods: Dictionary = s.skill_memory.get("mods", {})
	var prefix := "armor_dmg_" if armor else "shield_dmg_"
	var factor := 1. + float(s.skill_effects.get("power", {}).get("value", 0.))
	var flat := float(mods.get(prefix + "flat", 0.))
	var bonus := float(s.skill_memory.get("painter_gain", 0.))
	if armor:
		if s.ship_key == &"corax" and s.get_meta(&"sc_t2", false): flat += 50.
		bonus += s.dmg_armor * float(s.skill_memory.get("reactive_armor_pct", 0.))
		factor += float(s.skill_effects.get("armor_boost", {}).get("value", 0.))
		flat += float(s.skill_memory.get("prophecy_gain", 0.)) + float(s.skill_effects.get("boost_flat", {}).get("value", 0.))
	else:
		factor += float(s.skill_memory.get("growth", 0.))
		factor += float(s.skill_effects.get("shield_boost", {}).get("value", 0.))
		flat += float(s.skill_effects.get("shield_boost_flat", {}).get("value", 0.))
		bonus += float(s.skill_memory.get("extra_shield", 0.))
	return ((s.dmg_armor if armor else s.dmg_shield) * factor + flat) * (1. + float(mods.get(prefix + "pct", 0.))) + bonus


func _base(c: Dictionary, secondary := false) -> float:
	var r: Dictionary = c.rule
	if secondary:
		return r.secondary[0] + r.secondary[1] * _power(c.source, r.has("armor"))
	if c.key == "prophecy" and int(c.get("stage", 0)) >= 2 and r.has("stage2"):
		return _scaled(c.source, r.stage2, true)
	var armor: bool = r.has("armor") and (c.key != "coercer" or c.index > 0)
	var flat_key := "armor_flat" if armor else "shield_flat"
	var flat_val := float(r.get(flat_key, r.get("flat", 0.)))
	return flat_val + float(r.get("armor" if armor else "shield", 0.)) * _power(c.source, armor)


func _hit(c: Dictionary, t: EveShip, amount: float, event := "impact", skill_damage := true) -> float:
	if not Targets.valid(t):
		return 0.
	var s: EveShip = c.source
	var raw := amount * sim.damage_multiplier() * s.outgoing_mult * t.incoming_mult
	var skip := 0.
	if s.has_meta(&"sc_v21"):
		if c.get("basic_pierce", false) or event in ["reflect", "detonation", "armor_break"]: skip = 1.
		elif event == "gear_dot": skip = -1.
		# A proc shares its owner's rule for presentation, not its damage channel.
		var shield_skill: bool = c.rule.has("shield") and (not c.rule.has("armor") or (c.key == "coercer" and c.index == 0))
		if skill_damage and event in ["impact", "area"] and shield_skill:
			raw = _shield_skill_crit(s, amount) * sim.damage_multiplier() * s.outgoing_mult * t.incoming_mult
	else:
		raw *= EveCombatCore.class_penetration(s.cost, t.cost)
	# Serials identify contacts, including procs. Only a cast supplies a skill key.
	var secondary := not skill_damage or event in ["death", "gear_dot", "reflect", "detonation", "armor_break"]
	var origin: StringName = c.get("damage_origin", &"proc")
	if origin == &"skill" and (secondary or event not in ["impact", "area"]):
		origin = &"proc"
	var skill_key := StringName(c.key) if origin == &"skill" else &""
	if secondary: s.skill_memory.secondary_hit = true
	var applied := sim._resolve_hit(s, t, EveCombatCore.HitQuality.HIT, raw, s.weapon_profile,
		s.armor_pierce, skip, 0, c.serial, false, origin, skill_key)
	if secondary: s.skill_memory.erase("secondary_hit")
	_emit(c, event, t, {"amount":applied, "index":c.index, "count":c.count})
	return applied


func is_blink_cast(s: EveShip, r: Dictionary) -> bool:
	return not s.skill_memory.get("blink_disabled", false) and (r.has("dash") or s.ship_key in BLINK_SKILL_KEYS)


func is_blink_displacing(s: EveShip) -> bool:
	if _moves.has(s.id) or sim.elapsed < float(s.skill_memory.get("blink_mutex_until", -999.0)):
		return true
	if not casts.has(s.id):
		return false
	var c: Dictionary = casts[s.id]
	if c.has("charging") or s.ship_key in [&"typhoon", &"ferox"]:
		return true
	if not is_blink_cast(s, c.rule):
		return false
	for i in range(int(c.cursor), c.events.size()):
		if c.events[i].action in ["dash", "repeat", "counter_dash"]:
			return true
	return false


func is_laser_attacking(s: EveShip) -> bool:
	if s.weapon_id == &"laser" and s.last_fire_at > -100.0 and sim.elapsed - s.last_fire_at < LASER_MUTEX_SEC:
		return true
	return casts.has(s.id) and s.ship_key in LASER_SKILL_KEYS


func _settle_after(s: EveShip, landing: float) -> void:
	s.skill_memory.blink_mutex_until = maxf(float(s.skill_memory.get("blink_mutex_until", -999.0)),
		landing + BLINK_SETTLE_SEC)


func mark_teleport(s: EveShip, dest: Vector3) -> void:
	s.body.position = dest
	s.body.previous_position = dest
	s.body.velocity = Vector3.ZERO
	_settle_after(s, sim.elapsed)
	s.skill_memory.last_teleport_at = sim.elapsed


func defer_teleport(s: EveShip, entry: Dictionary) -> bool:
	if not is_laser_attacking(s) and not is_blink_displacing(s):
		return false
	# Retry against live state without allocating another skill serial each time.
	entry.c = {"source":s}
	entry.at = sim.elapsed + .05
	if s.weapon_id == &"laser":
		entry.at = maxf(entry.at, s.last_fire_at + LASER_MUTEX_SEC)
	_pending.append(entry)
	return true


func kill_blink(s: EveShip, victim: EveShip) -> void:
	if not s.alive or defer_teleport(s, {"action":"kill_blink", "target":victim}):
		return
	# Pick a live destination at execution time. The kill callback precedes alive=false.
	var foe := aim.nearest(s, s.body.position, INF, false, false, victim)
	if foe:
		mark_teleport(s, foe.body.position + Vector3.RIGHT * (s.body.radius + foe.body.radius))
		sim._set_target(s, foe)


func _move(c: Dictionary, t: EveShip, dest: Vector3, start_ms: float, end_ms: float) -> void:
	_settle_after(t, float(c.start) + end_ms * .001)
	_moves[t.id] = {"a":t.body.position, "b":dest, "start":c.start+start_ms*.001,
		"end":c.start+end_ms*.001, "serial":c.serial}
	_emit(c, "move", t, {"destination":dest, "duration":(end_ms-start_ms)*.001})


func motion(s: EveShip, dt: float) -> bool:
	if s.skill_memory.has("fortress") or s.skill_effects.has("stun") or s.skill_effects.has("root"):
		s.body.previous_position = s.body.position
		s.body.velocity = Vector3.ZERO
		s.body.acceleration = Vector3.ZERO
		return true
	if s.skill_memory.has("orbit") and not _moves.has(s.id):
		var orbit: Dictionary = s.skill_memory.orbit
		var angle := float(orbit.angle) + sim.elapsed * .6
		s.body.previous_position = s.body.position
		s.body.position = orbit.center + Vector3(cos(angle),0,sin(angle)) * orbit.radius
		s.body.velocity = (s.body.position - s.body.previous_position) / dt
		return true
	if _moves.has(s.id):
		var move: Dictionary = _moves[s.id]
		if sim.elapsed < move.start:
			return false
		var p := smoothstep(move.start, move.end, sim.elapsed)
		s.body.previous_position = s.body.position
		s.body.position = move.a.lerp(move.b, p)
		s.body.velocity = (s.body.position - s.body.previous_position) / dt
		if sim.elapsed + EPS >= move.end:
			s.body.velocity = Vector3.ZERO
			_moves.erase(s.id)
		return true
	return false


## Start closing as charge approaches full. Let the normal station controller
## handle movement and braking instead of switching integrators at full cap.
func approach_range(s: EveShip) -> float:
	var rule := _rule(s)
	if rule.get("reach", 0) <= 0:
		return INF
	if not casts.has(s.id) and s.skill_cap < s.skill_cap_max * .9:
		return INF
	return Targets.reach(s, rule) * .90


func _advance_casts(s: EveShip) -> void:
	_passives(s)
	var extras: Array = extra_casts.get(s.id, []).duplicate()
	if casts.has(s.id):
		_advance(casts[s.id])
	for c: Dictionary in extras:
		if _is_cast_live(c): _advance(c)


func step() -> void:
	# Resolve existing contacts (including capacitor transfers) before testing readiness.
	for s in sim.ships:
		if not s.alive:
			# Preserved drone casts keep their own timeline after the owner dies.
			if casts.has(s.id) or extra_casts.has(s.id):
				_advance_casts(s)
			continue
		if s.skill_cap_max <= 0.:
			continue
		if s.skill_disabled() or s.cap_dry:
			interrupt(s)
			continue
		_advance_casts(s)

	for s in sim.ships:
		var pace := sim.sc_pacing_for(s)
		if not s.alive or s.skill_disabled() or s.cap_dry or not s.locked:
			if pace:
				if not s.alive: pace.clear_pending()
				else: pace.cancel_windups()
			continue
		if s.skill_memory.has("silenced") or s.skill_cap_max <= 0. or s.skill_cap + EPS < s.skill_cap_max:
			if pace: pace.sc_skill_windup = 0.0
			continue
		if pace and (pace.sc_retarget_timer > EPS or s.skill_effects.has("silence")
				or not Targets.valid(sim._ship_by_id.get(s.target_id))):
			pace.sc_skill_windup = 0.0
			continue
		var current: Dictionary = casts.get(s.id, {})
		var refresh := s.ship_key in [&"raven",&"inquisitor",&"tristan",&"stabber"]
		var stacking := s.ship_key == &"algos"
		if not current.is_empty() and not stacking and not (refresh and current.cursor == current.events.size()):
			continue
		var rule := _rule(s)
		if is_blink_cast(s, rule) and is_laser_attacking(s):
			continue
		if s.ship_key in LASER_SKILL_KEYS and is_blink_displacing(s):
			continue
		if pace:
			if pace.sc_skill_windup <= EPS:
				# Probe random skills without drawing their actual targets until launch.
				if rule.get("pick", "") == "random":
					if aim.around(s, s.body.position, Targets.reach(s, rule)).is_empty(): continue
				elif _select(s, rule).is_empty():
					continue
				pace.sc_skill_windup = SC_SKILL_WINDUP_SEC
				continue
			pace.sc_skill_windup = maxf(0.0, pace.sc_skill_windup - _tick_dt)
			if pace.sc_skill_windup > EPS:
				continue
			pace.sc_skill_windup = 0.0
		if s.ship_key == &"algos":
			# 一次触发连续发动 cast_count 次独立技能：每次优先派驻给没有无人机的
			# 最高等级友军；友军均已有无人机时，每次改为延长最早派驻的那一架 5 秒（可累计）。
			if pace:
				pace.sc_skill_windup = 0.0
				if pace.first_skill_at < 0.0: pace.first_skill_at = sim.elapsed
			var cast_count: int = maxi(1, int(rule.get("cast_count", 1)))
			var paid := false
			for _n in cast_count:
				var free: EveShip = null
				for t: EveShip in _algos_ranked_allies(s):
					if Targets.valid(t) and not _algos_has_drone(t):
						free = t
						break
				if free != null:
					_begin(s, rule, [free], not paid)
					paid = true
					if casts.has(s.id): _advance(casts[s.id])
				else:
					var earliest := _algos_earliest_drone(s)
					if earliest.is_empty(): break
					if not paid:
						_change_cap(s, -s.skill_cap)
						paid = true
					_algos_extend_once(s, rule, earliest.cast, earliest.unit)
			continue
		var targets := _select(s, rule)
		if targets.is_empty():
			continue
		if casts.has(s.id) and not stacking:
			_close(casts[s.id])
			if pace and (not s.alive or s.skill_disabled()):
				continue
		# 一次触发连续释放 cast_count 次独立技能；只有第一次消耗本次电容。
		var cast_count: int = maxi(1, int(rule.get("cast_count", 1)))
		var paid := false
		for _n in cast_count:
			if _n > 0:
				targets = _select(s, rule)
				if targets.is_empty(): break
			_begin(s, rule, targets, not paid)
			paid = true
			if casts.has(s.id): _advance(casts[s.id])


func _all_algos_casts() -> Array:
	var out: Array = []
	for c: Dictionary in casts.values():
		if String(c.get("key", "")) == "algos": out.append(c)
	for list: Array in extra_casts.values():
		for c: Dictionary in list:
			if String(c.get("key", "")) == "algos": out.append(c)
	return out


func _algos_cast_end(c: Dictionary, t: EveShip) -> float:
	var ends: Dictionary = c.get("target_end", {})
	if ends.has(t.id): return float(ends[t.id])
	return float(c.until)


func _algos_has_drone(ally: EveShip, skip: Dictionary = {}) -> bool:
	for c: Dictionary in _all_algos_casts():
		if not skip.is_empty() and is_same(c, skip): continue
		if not _is_cast_live(c) or not c.targets.has(ally): continue
		if (sim.elapsed - float(c.start)) * 1000.0 < _algos_cast_end(c, ally) - EPS:
			return true
	return false


func _algos_ranked_allies(s: EveShip) -> Array:
	var list: Array = aim.around(s, s.body.position, INF, true)
	if s.has_meta(&"sc_v21"):
		list.sort_custom(func(a: EveShip, b: EveShip) -> bool:
			return int(a.get_meta(&"starchess_level", 1)) > int(b.get_meta(&"starchess_level", 1)))
	else:
		list.sort_custom(func(a: EveShip, b: EveShip) -> bool: return a.star > b.star)
	return list


func _algos_targets(s: EveShip, _r: Dictionary) -> Array:
	for t: EveShip in _algos_ranked_allies(s):
		if Targets.valid(t) and not _algos_has_drone(t):
			return [t]
	var earliest := _algos_earliest_drone(s)
	return [earliest.unit] if not earliest.is_empty() else []


## 友军均已有无人机派驻时，找到最早派驻且仍在生效的那一架（返回 cast 与 unit）。
func _algos_earliest_drone(s: EveShip) -> Dictionary:
	var best := {}
	var best_start := INF
	var best_serial := 2147483647
	for c: Dictionary in _all_algos_casts():
		if not _is_cast_live(c): continue
		for t: EveShip in c.targets:
			if not Targets.valid(t): continue
			if (sim.elapsed - float(c.start)) * 1000.0 >= _algos_cast_end(c, t) - EPS: continue
			var started := float(c.start)
			var serial := int(c.get("serial", 0))
			if started < best_start - EPS or (absf(started - best_start) <= EPS and serial < best_serial):
				best = {"cast": c, "unit": t}
				best_start = started
				best_serial = serial
			break
	return best


## 一次延长 5 秒也算一次独立施法：计入 skill_casts 并发出 start/end 事件供监听。
func _algos_extend_once(s: EveShip, r: Dictionary, c: Dictionary, t: EveShip) -> void:
	_algos_extend_cast(c, t)
	_serial += 1
	s.skill_casts += 1
	var ev := {"source":s, "key":"algos", "rule":r, "serial":_serial, "start":sim.elapsed, "damage_origin":&"skill",
		"target":t, "targets":[t], "origin":s.body.position, "point":t.body.position,
		"index":0, "shots":0, "count":0, "until":sim.elapsed, "events":[], "cursor":0,
		"links":{}, "hits":{}, "launched":{}}
	_emit(ev, "start", t, {"targets":[t.id], "count":0, "duration":0.0, "origin":ev.origin,
		"extend":true, "extend_of":int(c.get("serial", 0)), "extend_ms":5000.0})
	_emit(ev, "end", t)
	sim._log(&"skill", "%s · %s" % [s.ship_name, Rules.Catalog.ship_data("algos").skill_name], s.team)


func _algos_extend_cast(c: Dictionary, t: EveShip) -> void:
	var r: Dictionary = c.rule
	var start_ms := _algos_cast_end(c, t)
	var first: float = float(r.get("first", 880))
	var fire: float = float(r.get("fire", 925))
	var flight: float = float(r.get("flight", 230))
	var last_tick := start_ms - (fire + flight - first)
	var idx := int(c.get("next_index", int(c.get("count", 10))))
	for j in range(1, 6):
		var tick_ms := last_tick + 1000.0 * j
		var fire_ms := tick_ms + (fire - first)
		var hit_ms := fire_ms + flight
		_add(c, tick_ms, "tick", idx, 0., [t.id])
		_add(c, fire_ms, "drone_fire", idx, flight, [t.id])
		_add(c, hit_ms, "drone_hit", idx)
		idx += 1
	c["next_index"] = idx
	var ends: Dictionary = c.get_or_add("target_end", {})
	ends[t.id] = start_ms + 5000.0
	c.until = maxf(float(c.until), start_ms + 5000.0)
	var future: Array = c.events.slice(c.cursor)
	future.sort_custom(func(a, b): return a.ms < b.ms or (a.ms == b.ms and a.index < b.index))
	c.events = c.events.slice(0, c.cursor) + future


func _select(s: EveShip, r: Dictionary) -> Array:
	var a := s.body.position
	if r.has("fortress"):
		return [s]
	if s.ship_key == &"algos":
		return _algos_targets(s, r)
	if _sc_level(s) >= 10:
		match s.ship_key:
			&"bantam":
				return aim.around(s,a,r.radius*CELL,true).filter(func(t): return t.total_hp() < t.total_max_hp())
			&"drake":
				if r.has("nearest"): return _nearest_n(s,a,r.nearest)
	var result := aim.select(s, r, sim._ship_by_id.get(s.target_id))
	if r.has("nearest") and not result.is_empty():
		var others := _nearest_n(s,result[0].body.position,r.nearest,false,CELL*r.get("radius",INF))
		for t in others:
			if not t in result and result.size() < r.nearest: result.append(t)
	return result


func _begin(s: EveShip, r: Dictionary, targets: Array, consume_cap := true) -> void:
	var pace := sim.sc_pacing_for(s)
	if pace:
		pace.sc_skill_windup = 0.0
		if pace.first_skill_at < 0.0: pace.first_skill_at = sim.elapsed
	_serial += 1
	if consume_cap:
		_change_cap(s, -s.skill_cap)
	s.skill_casts += 1
	var growth_index: int = s.skill_casts - 1
	var key := String(s.ship_key)
	var c := {"source":s, "key":key, "rule":r, "serial":_serial, "start":sim.elapsed, "damage_origin":&"skill",
		"target":targets[0], "targets":targets, "origin":s.body.position, "point":targets[0].body.position,
		"index":0, "shots":0, "count":1, "until":0., "events":[], "cursor":0, "growth_index":growth_index,
		"links":{}, "hits":{}, "launched":{}}
	if _sc_level(s) >= 10:
		c.rule = r.duplicate()
		c.evolved = true
		if r.has("expand_every") and s.skill_casts % r.expand_every == 0: c.rule.radius += 1
		if r.has("fleet_wide"): c.rule.radius = INF
		if key == "corax":
			var ratio := s.total_hp()/s.total_max_hp()
			var pair: Array = r.get("below_third",[]) if ratio < .3 else []
			if pair.is_empty() and ratio < .5: pair = r.get("below_half",[])
			if not pair.is_empty():
				c.rule.flat = pair[0]
				c.rule.armor = pair[1]
	if casts.has(s.id):
		_stash_cast(casts[s.id])
	casts[s.id] = c
	_plan(c)
	if key == "algos":
		c["base_until"] = float(c.until)
		c["next_index"] = int(c.count)
		var ends := {}
		for t: EveShip in c.targets:
			ends[t.id] = float(c.until)
		c["target_end"] = ends
	var ids := targets.map(func(t): return t.id)
	_emit(c, "start", c.target, {"targets":ids, "count":c.count, "duration":c.until*.001, "origin":c.origin})
	sim._log(&"skill", "%s · %s" % [s.ship_name, Rules.Catalog.ship_data(key).skill_name], s.team)
	_activate(c)


func _add(c: Dictionary, ms: float, action: String, index := 0, flight := 0., only: Array = []) -> void:
	var event := {"ms":ms, "action":action, "index":index, "flight":flight}
	if not only.is_empty(): event["only"] = only
	c.events.append(event)
	c.until = maxf(c.until, ms)


func _plan(c: Dictionary) -> void:
	var r: Dictionary = c.rule
	var pair: Array = Rules.SALVOS.get(c.key, [])
	if r.has("fortress"):
		_add(c, 3000., "tick")
		return
	if r.has("dash"):
		_add(c, r.dash, "dash")
	if not pair.is_empty():
		c.count = r.get("rounds", pair[0].size())
		if c.has("evolved"):
			match c.key:
				"condor":
					if c.source.skill_casts >= r.get("extra_from",INF): c.count += 1
					r.each = true
				"kestrel":
					c.divisor = c.count
					if r.has("echo_ms"): c.count *= 2
				"caracal":
					if r.has("burst_every") and c.source.skill_casts % r.burst_every == 0:
						c.count = r.missiles
						r.each = true
				"ferox": c.count = 1 + int(r.get("bounces",4))
		if c.key == "condor" and c.source.get_meta(&"sc_t2", false):
			c.count += 1
			c.divisor = 1
		if c.key == "punisher" and c.source.skill_memory.get("extra", false):
			c.source.skill_memory.extra = false
			c.count += pair[0].size()
		for i in c.count:
			var j: int = i % pair[0].size()
			var shift := floorf(float(i)/pair[0].size()) * float(r.get("echo_ms",pair[1].back()))
			if c.key == "condor" or (c.has("evolved") and c.key == "caracal"): shift = 0.
			if c.key == "ferox" and i >= pair[0].size():
				j = pair[0].size()-1
				shift = (i-j) * 371.
			_add(c, pair[0][j]+shift, "shot", i, pair[1][j]-pair[0][j])
			_add(c, pair[1][j]+shift, "contact", i)
		if c.key == "brutix":
			_add(c, r.second, "area")
		if c.key == "rokh":
			for i in r.duration:
				_add(c, pair[1][0]+1000*(i+1), "regen", i)
	elif c.key == "thorax":
		c.count = r.rounds
		for i in c.count:
			_add(c, r.fire+i*r.interval, "shot", i, r.first-r.fire)
			_add(c, r.first+i*r.interval, "contact", i)
	elif c.key != "inquisitor" and r.has("first"):
		c.count = r.get("ticks", 1)
		if c.key == "typhoon":
			c.count = c.targets.size()
		if c.key == "maelstrom":
			c.count = floori(float(r.channel)/r.interval)
			c.until = r.channel
		match c.key:
			"drake": c.until = r.first + r.stun*1000.
			"moa":
				c.count = r.get("missiles",1)
				for j in c.count: _add(c, r.fire, "shot", j, r.first-r.fire)
				for i in r.duration:
					_add(c, r.split+i*1000, "salvage", i)
			"hurricane":
				for i in r.rails.size():
					_add(c, r.rails[i], "rail", i, r.first-r.rails[0])
			"navitas": c.until = r.first + r.duration*1000.
			"osprey": c.until = r.duration*1000.
		for i in c.count:
			var at: float = r.first+i*r.get("interval", 0 if c.key=="moa" else 1000)
			if c.key in ["typhoon","maelstrom"]:
				_add(c, at-r.flight, "shot", i, r.flight)
			if c.key == "algos":
				_add(c,r.fire+1000*i,"drone_fire",i,r.flight)
				_add(c,r.fire+1000*i+r.flight,"drone_hit",i)
			if c.key == "vexor":
				_add(c,at-r.flight,"drone_fire",i,r.flight)
				_add(c,at,"drone_hit",i)
			else:
				_add(c, at, "tick", i)
	if c.key in ["tristan","hyperion","stabber","myrmidon","harbinger","omen","inquisitor"]:
		c.until = maxf(c.until, r.duration*1000.)
	if c.key == "dragoon":
		c.until = r.collision
	if c.key == "exequror":
		for i in r.linger:
			_add(c, (r.ticks+i+1)*1000, "linger")
	if c.key == "maelstrom" and r.has("explosion") and not r.has("permanent"):
		_add(c,r.channel,"explode")
	if c.key == "dragoon" and r.has("counter"):
		_add(c,r.collision,"counter_dash")
		_add(c,r.collision+400,"counter")
	if r.has("repeat"):
		_add(c,r.first+100,"repeat")
	c.events.sort_custom(func(a,b): return a.ms < b.ms or (a.ms == b.ms and a.index < b.index))


func _advance(c: Dictionary) -> void:
	var ms := (sim.elapsed - float(c.start))*1000.
	if not c.target.alive and c.has("evolved"):
		if c.key == "tempest" and c.rule.has("charge_kill") and not c.has("charging"):
			_charge(c,c.source,c.source.skill_cap_max)
			var pool := aim.around(c.source,c.source.body.position)
			if not pool.is_empty():
				var chosen: EveShip = pool[sim.rng.randi_range(0,pool.size()-1)]
				_move(c,c.source,chosen.body.position,ms,ms+400)
				c.until = ms+400
				c.events.clear()
				c.cursor = 0
				c.target = chosen
				c.charging = true
		if c.key in ["drake","cyclone","coercer","algos","augoror"]:
			var living: Array = c.targets.filter(func(t): return Targets.valid(t))
			if c.key == "augoror" and c.rule.has("permanent"): living = aim.allies(c.source,"armor",1)
			if not living.is_empty(): c.target = living[0]
		if c.key == "kestrel" and c.rule.has("echo_ms"):
			var next := aim.nearest(c.source,c.source.body.position)
			if next: c.target = next
	if c.key == "algos" and (not Targets.valid(c.target) or c.targets.any(func(t): return not Targets.valid(t))):
		# 目标阵亡/失效时保留仍在场的目标，空出的席位交给「没有派驻后勤无人机的等级最高己方舰船」。
		var slots: int = int(c.get("target_slots", c.targets.size()))
		c["target_slots"] = slots
		var kept: Array = []
		for t: EveShip in c.targets:
			if Targets.valid(t) and not kept.has(t):
				kept.append(t)
		var ends: Dictionary = c.get_or_add("target_end", {})
		var base_end: float = float(c.get("base_until", c.until))
		for t: EveShip in _algos_ranked_allies(c.source):
			if kept.size() >= slots: break
			if kept.has(t) or _algos_has_drone(t, c): continue
			kept.append(t)
			ends[t.id] = base_end
		if not kept.is_empty():
			c.targets = kept
			c.target = kept[0]
	if not c.target.alive and c.key in ["drake","tempest","armageddon","algos","augoror","executioner","coercer","burst","kestrel","cyclone"]:
		_close(c)
		return
	while c.cursor < c.events.size():
		var e: Dictionary = c.events[c.cursor]
		if e.ms > ms + EPS:
			break
		c.cursor += 1
		c.index = e.index
		match e.action:
			"dash": _dash(c)
			"shot": _launch(c, e)
			"contact": _contact(c)
			"rail":
				var end: EveShip = c.targets.back()
				if Targets.valid(end):
					_emit(c,"shot",end,{"index":c.index,"count":c.rule.rails.size(),"flight":e.flight*.001})
			"salvage":
				if c.has("recipients"):
					for ally in c.recipients: _heal(c,ally,&"shield",c.recovery/c.rule.duration)
				elif c.has("recipient"):
					_heal(c,c.recipient,&"shield",c.recovery/c.rule.duration)
			"drone_fire": _drone_fire(c,e.flight,e.get("only",[]))
			"drone_hit": _drone_hit(c)
			"tick": _tick(c,e)
			"area": _area(c, c.target.body.position, _base(c, true))
			"explode": _explode(c)
			"repeat": _repeat_dash(c,e.ms)
			"counter_dash":
				_effect(c,c.source,"guard",2.,c.rule.reduction)
				_move(c,c.source,c.target.body.position,e.ms,e.ms+400)
			"counter": _area(c,c.source.body.position,c.rule.counter*_power(c.source,true))
			"repeat_hit":
				_end_cloak(c)
				_tick(c)
			"regen": _heal(c, c.source, &"shield", c.rule.regen * _power(c.source, false))
			"linger": _links(c, false)
		if not _is_cast_live(c):
			return
	if c.has("evolved") and c.key == "brutix" and c.rule.has("track") and not c.has("tracked") and ms < c.rule.second:
		if c.point.distance_to(c.target.body.position) > CELL*c.rule.radius:
			c.tracked = true
			_area(c,c.target.body.position,_base(c,true))
			c.events.pop_back()
	if c.key == "myrmidon":
		_field(c)
	if c.key == "inquisitor":
		var wing_units: Array = c.source.skill_memory.get("wing", [])
		if not wing_units.is_empty():
			var any_alive := false
			for drone: Dictionary in wing_units:
				if drone.unit.alive:
					any_alive = true
					break
			if not any_alive:
				c.source.skill_memory.erase("wing")
				_close(c)
				return
	if c.cursor >= c.events.size() and c.key in ["raven", "inquisitor", "tristan", "stabber"] \
			and c.source.skill_memory.erase("echo"):
		var sm_r: Dictionary = c.source.skill_memory
		sm_r.erase("royal_combo_pending")
		c.source.skill_cap = c.source.skill_cap_max
		sm_r.echoing = true
	if c.key == "inquisitor" or (c.key == "raven" and c.has("ignited")):
		return
	if ms + EPS >= c.until:
		if (c.rule.has("permanent") and c.key != "typhoon") or (c.rule.has("sustain") and not c.has("charging")):
			if c.source.skill_memory.has("echo"):
				_close(c)
				return
			_continue_channel(c)
			return
		if c.rule.has("speed_per_cast"):
			var speed_per_cast := float(c.rule.speed_per_cast)
			var bonus := float(c.source.skill_memory.get("burst_speed", 0.)) + speed_per_cast
			c.source.skill_memory.burst_speed = minf(bonus, speed_per_cast * c.rule.speed_stacks)
		_close(c)


func _activate(c: Dictionary) -> void:
	var s: EveShip = c.source
	var r: Dictionary = c.rule
	var m := s.skill_memory
	if c.has("evolved"): _activate_evolution(c)
	if m.get("equipment",[]).size() or m.has("ecm"): Gear.cast(self,s)
	m.erase("echoing")
	match c.key:
		"stabber":
			# Wild Veil (or a fatal cloak) can reject even a self-buff.
			if not Targets.valid(s): return
			var stacks := mini(r.stacks, int(s.skill_effects.get("speed", {}).get("stacks", 0))+1)
			var cap := s.weapon_cycle / .1 # same cycle floor as the weapon timer
			_effect(c, s, "speed", r.duration, minf(stacks*r.speed, cap-1.))
			var speed: Variant = s.skill_effects.get("speed")
			if not speed is Dictionary or speed.get("serial") != c.serial: return
			speed.stacks = stacks
			if 1.+(stacks-1)*r.speed >= cap:
				if s.has_meta(&"sc_v21"):
					_effect(c, s, "shield_boost", r.duration, r.overflow * stacks)
					if r.has("overflow_flat"):
						_effect(c, s, "shield_boost_flat", r.duration, float(r.overflow_flat) * stacks)
				else:
					_effect(c, s, "power", r.duration, r.overflow * stacks)
		"hyperion":
			_barrier(c, s, &"armor", r.bonus+r.restore*_power(s,true), r.duration)
			_effect(c, s, "armor_boost", r.duration, r.boost)
			if r.has("boost_flat"): _effect(c, s, "boost_flat", r.duration, r.boost_flat)
		"harbinger":
			_effect(c, s, "immune", r.duration)
			_barrier(c, s, &"shield", s.max_hp.shield*r.restore, INF if s.get_meta(&"sc_t2", false) else r.duration)
		"myrmidon": _field(c)
		"talwar", "omen": _effect(c, s, "guard", INF if r.has("permanent") else r.duration, r.reduction)
		"osprey": _barrier(c, s, &"shield", r.bonus, r.duration)
		"augoror": _heal(c, c.target, &"armor", _base(c))
		"tristan":
			var level := _sc_level(s) if s.has_meta(&"sc_v21") else s.star
			for i in r.get("drones", 1):
				m.get_or_add("guards", []).append(sim.elapsed + r.duration)
				if s.has_meta(&"sc_v21"):
					var offset := Vector3.RIGHT.rotated(Vector3.UP, m.guards.size() * PI * .5) * CELL * .5
					var drone := Gear.summon(self, s, level - 1, s.body.position + offset, {"duration":r.duration})
					drone.ship_name = "无人机"
					drone.skill_memory.drone_only = true
					drone.skill_memory.summoner_id = s.id
					m.get_or_add("guard_units", []).append(drone)
			_emit(c, "drone", s, {"level":level, "count":m.guards.size()})
			if s.get_meta(&"sc_t2", false) and not s.skill_effects.has("root") and not m.has("blink_disabled"):
				var enemy := aim.nearest(s, s.body.position)
				if enemy:
					var gap := s.body.position.distance_to(enemy.body.position) - s.body.radius - enemy.body.radius
					var distance := clampf(gap, 0., 2. * CELL)
					if distance > EPS:
						_move(c, s, s.body.position.move_toward(enemy.body.position, distance), 0., 400.)
		"raven":
			for ash in m.get("ashes",[]):
				_emit(c,"field",s,{"center":ash.p,"radius":CELL*r.radius,"existing":true})
		"inquisitor":
			# 基础 1 架 / Lv10 2 架 / Lv100 上限 4 架：全部是独立可被击毁的仆从。
			if m.has("wing"):
				m.wing = m.wing.filter(func(drone: Dictionary) -> bool: return drone.unit.alive)
				if m.wing.is_empty(): m.erase("wing")
			m.erase("drone")
			_summon(c)
			return
		"algos", "vexor", "dominix", "armageddon":
			var use_level := s.has_meta(&"sc_v21") if c.key == "dominix" else c.has("evolved")
			var level := float(_sc_level(s) if use_level else s.star)
			if c.key == "dominix":
				for ally: EveShip in aim.around(s, s.body.position, INF, true):
					level = maxf(level, _sc_level(ally) if use_level else ally.star)
				level *= r.inherit
				if use_level:
					level = floorf(level)
					if r.has("perm_divisor"):
						level += floorf(float(s.get_meta(&"sc_perm_level",_sc_level(s)))/r.perm_divisor)
					m.drone_level = level
					Gear.summon(self,s,int(level),s.body.position+Vector3.RIGHT*CELL*.45)
			_emit(c, "drone", c.target, {"count":r.get("drones",1), "level":level})
		"prophecy":
			var stacks := int(m.get("stacks",0))
			c.stage = int(stacks >= r.evolution[0]) + int(stacks >= r.evolution[1])
		"abaddon": _effect(c, s, "untargetable", r.first*.001)


func _field(c: Dictionary) -> void:
	var r: Dictionary = c.rule
	var units := aim.around(c.source, c.source.body.position, CELL*r.radius, true)
	for t: EveShip in units:
		if c.hits.has(t.id):
			continue
		c.hits[t.id] = t
		var remaining := float(c.start)+float(r.duration)-sim.elapsed
		if remaining > EPS:
			_effect(c, t, "ew_immune", remaining)
			if r.has("stun_immune"): _effect(c, t, "stun_immune", remaining)
			_barrier(c, t, &"armor", r.bonus, remaining)
	for id in c.hits.keys():
		var t: EveShip = c.hits[id]
		if not t in units and t.skill_effects.get("ew_immune", {}).get("serial") == c.serial:
			t.skill_effects.erase("ew_immune")
			if t.skill_effects.get("stun_immune",{}).get("serial") == c.serial: t.skill_effects.erase("stun_immune")
		elif t in units and not t.skill_effects.has("ew_immune") and c.start+r.duration > sim.elapsed+EPS:
			_effect(c, t, "ew_immune", c.start+r.duration-sim.elapsed)
			if r.has("stun_immune"): _effect(c,t,"stun_immune",c.start+r.duration-sim.elapsed)


func _dash(c: Dictionary) -> void:
	var s: EveShip = c.source
	var t: EveShip = c.target
	var r: Dictionary = c.rule
	if not Targets.valid(t):
		return
	var a := s.body.position
	var b := t.body.position
	var dir := a.direction_to(b)
	var dest := b-dir*(s.body.radius+t.body.radius)
	match c.key:
		"scythe":
			_move(c, t, a+dir*(s.body.radius+t.body.radius), r.dash, r.first)
			return
		"incursus": dest = a + dir * CELL*r.reach
		"abaddon": dest = b + dir * (s.body.radius+t.body.radius)
		"dominix","omen": dest = b
		"prophecy":
			if c.stage == 0 or aim.around(s,a,r.radius*CELL).is_empty():
				return
			var best := aim.around(s,a,r.radius*CELL).size()
			for i in 8:
				var p: Vector3 = a+dir.rotated(Vector3.UP,TAU*i/8.)*CELL*r.radius
				var n := aim.around(s,p,r.radius*CELL).size()
				if n < best:
					best = n
					dest = p
			if best >= aim.around(s,a,r.radius*CELL).size():
				return
	c.origin = a
	_move(c, s, dest, r.dash, r.first)


func _launch(c: Dictionary, e: Dictionary) -> void:
	var s: EveShip = c.source
	var t: EveShip = c.target
	var r: Dictionary = c.rule
	var origin := s.body.position
	match c.key:
		"typhoon": t = c.targets[c.index]
		"maelstrom":
			if c.index > 0 or not Targets.valid(t):
				var pool := aim.around(s,s.body.position)
				if pool.is_empty(): return
				t = pool[sim.rng.randi_range(0,pool.size()-1)]
		"thorax":
			# [2027-01-01] 星舰万象棋「挡枪判定 / 可漏射」：每发独立判命中率
			#   = scatter × 2格内敌舰数，封顶 scatter_cap（见 eve_skill_rules.gd thorax）。
			#   命中 ⇒ 随机挑一艘范围内的敌舰结算这一发；落空 ⇒ 直接 return，
			#   不写 launched、不发 shot（稍后 contact 找不到目标自然跳过，零伤害）。
			#   只有 sc_v21（星舰）走这条；EVE 战役仍是原逻辑（锁最近、发发必中）。
			var scatter: float = float(r.get("scatter", 0.)) if s.has_meta(&"sc_v21") else 0.
			if scatter > 0.:
				var foes := aim.around(s, s.body.position, CELL * float(r.reach))
				if foes.is_empty():
					return
				var chance := minf(float(r.get("scatter_cap", .75)), scatter * float(foes.size()))
				if sim.rng.randf() >= chance:
					return
				t = foes[sim.rng.randi_range(0, foes.size() - 1)]
				c.target = t
			elif not Targets.valid(t) or t.body.position.distance_to(s.body.position) > CELL*r.reach:
				t = aim.nearest(s, s.body.position, CELL*r.reach)
				if not t: return
				c.target = t
		"ferox":
			if c.index > 0:
				origin = t.body.position
				t = aim.nearest(s, t.body.position, CELL*r.reach, false, true, t)
				if not t:
					_ferox_end(c)
					return
				c.target = t
		"rokh", "raven":
			var group := aim.around(s,c.point,CELL*r.radius)
			if group.is_empty(): return
			t = group[c.index % group.size()]
		"punisher":
			var line := aim.line(s, c.origin, c.point)
			if line.is_empty(): return
			t = line[0]
	if not Targets.valid(t):
		return
	c.launched[c.index] = t
	_emit(c, "shot", t, {"index":c.index, "count":c.count, "flight":e.flight*.001, "origin":origin})


func _contact(c: Dictionary) -> void:
	var s: EveShip = c.source
	var t: EveShip = c.launched.get(c.index)
	var r: Dictionary = c.rule
	if not Targets.valid(t):
		return
	var amount := _base(c)
	if c.key in ["rokh","raven"]:
		_barrage(c, t, amount)
		return
	if not r.get("each",false) and c.key != "ferox":
		amount /= c.get("divisor",c.count)
	if c.has("evolved") and _special_contact(c,t,amount): return
	var applied := _hit(c,t,amount)
	if c.key == "thorax" and not t.alive and r.has("extend_ms"): _extend_fire(c)
	match c.key:
		"condor": _effect(c,t,"crit_down",r.duration,r.crit_down)
		"cormorant": _emp(c,t)
		"corax":
			if not c.has("restored"):
				_heal(c,s,&"shield",r.repair)
				c.restored = true
		"caracal": _heal(c,s,&"shield",r.repair+r.restore*_power(s,false))
		"burst":
			if s.has_meta(&"sc_v21"):
				for ally in aim.allies(s, "shield", 1, true):
					_heal(c, ally, &"shield", r.repair_flat)
			else:
				for ally in aim.allies(s, "shield", r.get("recipients", 1)):
					_heal(c, ally, &"shield", applied * r.restore)
		"punisher":
			if not t.alive: s.skill_memory.extra = true
			if r.has("shred") and Targets.valid(t) and not blocks_debuff(t, "armor_shred"):
				var stacks: Array = t.skill_effects.get("armor_shred", {}).get("stacks", [])
				stacks.append(sim.elapsed+r.duration)
				# The rule stores .02 for two defense points.
				var points := roundi(100. * float(r.shred))
				_effect(c, t, "armor_shred", r.duration, points * stacks.size())
				t.skill_effects.armor_shred.stacks = stacks
				t.skill_effects.armor_shred.points = points
			if r.has("mark_speed"): _effect(c,t,"rapid_mark",INF,r.mark_speed)
		"armageddon":
			if not c.has("drained"):
				var stolen := minf(r.drain, t.skill_cap)
				_charge(c,t,-stolen)
				_charge(c,s,stolen)
				c.drained = true
				if r.has("spread_drain"):
					var other := aim.nearest(s,t.body.position,CELL,false,false,t)
					if other:
						var extra := minf(r.spread_drain,other.skill_cap)
						_charge(c,other,-extra)
						_charge(c,s,extra)
						_detonate_cap(c,other)
					_detonate_cap(c,t)
		"ferox":
			var hits: Array = c.hits.get_or_add(t.id,[])
			hits.append(sim.elapsed)
			while hits.front() < sim.elapsed-r.window: hits.pop_front()
			var isolated := aim.nearest(s,t.body.position,CELL*r.reach,false,true,t) == null
			if hits.size() >= r.threshold or isolated:
				_effect(c,t,"stun",r.stun)
			if isolated or (r.has("finisher") and c.index == c.count-1): _ferox_end(c)


func _barrage(c: Dictionary, t: EveShip, amount: float) -> void:
	var s: EveShip = c.source
	var r: Dictionary = c.rule
	var group := aim.around(s,c.point,CELL*r.radius)
	if not t in group:
		return
	# One area damage budget per recipient. Every missile that connects
	# independently triggers on-hit feedback and Rokh's shield recovery.
	_emit(c,"detonate",t,{"index":c.index,"count":c.count})
	if c.key == "rokh":
		_heal(c,s,&"shield",s.max_hp.shield*r.restore)
	elif not c.has("ignited"):
		c.ignited = true
		_heal(c,s,&"shield",amount)
		if not s.skill_memory.has("global_ash"):
			c.growth_at = sim.elapsed + 1.
			s.skill_memory.get_or_add("ashes",[]).append({"p":c.point,"next":c.growth_at})
		_emit(c,"field",t,{"center":c.point,"radius":CELL*r.radius})
	for victim: EveShip in group:
		if c.hits.has(victim.id): continue
		c.hits[victim.id] = true
		_hit(c,victim,amount,"area")
		if c.key == "rokh":
			_effect(c,victim,"stun",r.stun)
			_effect(c,victim,"shield_down",r.duration,r.shield_down)


func _passives(s: EveShip) -> void:
	if not casts.has(s.id): return
	var c: Dictionary = casts[s.id]
	var m := s.skill_memory
	var r: Dictionary = c.rule
	if m.has("wing"):
		_wing_tick(c)
	elif m.has("drone") and m.drone.next <= sim.elapsed+EPS:
		var t: EveShip = c.target
		if not Targets.valid(t):
			t = aim.nearest(s, t.body.position)
			if not t: return
			c.target = t
		var speed := 1. + (float(r.speed) if sim.elapsed < m.drone.boost else 0.)
		m.drone.next += r.interval*.001/speed
		c.index = m.drone.attacks
		m.drone.attacks += 1
		c.count = -1
		_emit(c,"shot",t,{"index":c.index})
		_hit(c,t,_base(c))
	if m.has("ashes") and not m.has("global_ash"):
		for ash in m.ashes:
			if sim.elapsed+EPS < ash.next: continue
			ash.next += 1.
			for t: EveShip in aim.around(s,ash.p,CELL*r.radius):
				_hit(c,t,t.max_hp.shield*r.burn,"burn")
		if sim.elapsed+EPS >= c.get("growth_at",INF):
			c.growth_at += 1.
			m.growth = float(m.get("growth",0.))+float(r.growth)
			_heal(c,s,&"shield",r.restore*s.max_hp.shield + float(r.get("regen",0.))*_power(s,false))


func _area(c: Dictionary, center: Vector3, amount: float) -> void:
	for t: EveShip in aim.around(c.source,center,CELL*c.rule.radius):
		_hit(c,t,amount)
		match c.key:
			"dominix","brutix","harbinger","catalyst","dragoon":
				if c.rule.has("stun"): _effect(c,t,"stun",c.rule.stun)
			"slasher":
				if c.rule.has("shred"): _effect(c,t,"shield_shred" if c.has("evolved") else "shred",c.rule.duration,c.rule.shred)


func _tick(c: Dictionary, e: Dictionary = {}) -> void:
	var s: EveShip = c.source
	var t: EveShip = c.target
	var r: Dictionary = c.rule
	var amount := _base(c)
	if r.has("fortress"):
		for enemy in aim.around(s, s.body.position):
			_hit(c, enemy, amount)
			_effect(c, enemy, "stun", r.stun)
		return
	if c.key == "maller" and s.get_meta(&"sc_t2", false):
		amount += _shield_skill_crit(s, 3. + .05 * _power(s, false))
	if c.has("evolved") and _evolved_tick(c,amount,e): return
	var a := s.body.position
	match c.key:
		"bantam":
			var team := aim.allies(s,"shield",1,true)
			if not team.is_empty(): _heal(c,team[0],&"shield",r.repair)
		"rupture":
			var left: float = s.total_max_hp()*r.restore/r.ticks
			for layer in [&"armor",&"shield"]:
				left -= _heal(c,s,layer,left)
		"moa":
			if c.launched.has(0) and Targets.valid(t):
				_hit(c,t,amount)
				c.recipient = aim.nearest(s,t.body.position,INF,true)
				c.recovery = amount
		"drake":
			if c.index == 0: _effect(c,t,"stun",r.stun)
			if t.skill_effects.has("stun"): _hit(c,t,amount)
		"talwar":
			var axis: Vector3 = s.body.aim_dir
			for other: EveShip in aim.around(s,a,Targets.reach(s,r)):
				if axis.dot(other.body.position-a) >= 0.: _hit(c,other,amount)
		"slasher","omen","harbinger","dominix": _area(c,a,amount)
		"catalyst": _area(c,c.origin,amount)
		"typhoon": _hit(c,c.launched.get(c.index),amount)
		"scorpion","hurricane":
			var group: Array = c.targets
			if c.key == "hurricane":
				group = aim.line(s,c.origin,c.targets.back().body.position)
			c.count = group.size()
			for other: EveShip in group:
				_hit(c,other,_base(c,c.key=="scorpion" and other!=t))
		"maller":
			var end: Vector3 = a+c.origin.direction_to(c.point)*Targets.reach(s,r)
			for other: EveShip in aim.line(s,a,end): _hit(c,other,amount)
		"scythe":
			_hit(c,t,amount)
			if Targets.valid(t):
				priority[s.team] = t
				sim._refresh_targets()
		"dragoon":
			_hit(c,t,amount)
			if r.has("mark"): _effect(c,t,"vulnerable",r.duration,r.mark)
			var cluster := aim.cluster(s,aim.around(s,a),CELL,t)
			if t.alive and cluster:
				var start := t.body.position
				for other: EveShip in aim.line(s,start,cluster.body.position):
					if other != t:
						var stop := other.body.position + other.body.position.direction_to(start)*(t.body.radius+other.body.radius)
						_move(c,t,stop,r.first,r.collision)
						break
		"abaddon","incursus":
			var path := aim.line(s,c.origin,a)
			if not t in path and Targets.valid(t): path.append(t)
			c.count = path.size() + int(c.key == "abaddon" and t in path)
			for other: EveShip in path:
				_hit(c,other,_base(c,c.key=="incursus" and other!=t))
				if r.has("stun_every") and s.skill_casts % r.stun_every == 0: _effect(c,other,"stun",r.stun)
				if r.has("followup"): _hit(c,other,_scaled(s,r.followup,true))
				if r.has("kill_cap") and not other.alive: _charge(c,s,r.kill_cap)
			if c.key == "abaddon" and t.alive:
				_hit(c,t,t.total_max_hp()*r.mark)
				if r.has("kill_cap") and not t.alive: _charge(c,s,r.kill_cap)
			if r.has("heal"): _heal(c,s,&"armor",_scaled(s,r.heal,true))
		"navitas":
			_hit(c,t,amount)
			var bonus := float(r.bonus)
			if r.has("stack_bonus"): bonus += r.stack_bonus * (r.stacks if r.has("full_stacks") else mini(s.skill_casts,r.stacks))
			_barrier(c,s,&"armor",bonus,r.duration)
			if r.has("heal"): _heal(c,s,&"armor",r.heal)
		"osprey":
			_hit(c,t,amount)
			_effect(c,t,"stun",r.stun)
		"executioner": _hit(c,t,amount if c.index==0 else _power(s,true)*r.burn)
		"maelstrom","megathron":
			if c.key == "maelstrom":
				t = c.launched.get(c.index)
			if not Targets.valid(t): return
			_hit(c,t,amount)
			_effect(c,t,"recovery_down" if c.key=="maelstrom" else "layer_recovery_down",r.get("duration",INF),r.recovery_down)
		"augoror":
			if t.alive:
				_charge(c,t,r.capacitor)
				if r.has("shield_heal"): _heal(c,t,&"shield",_scaled(s,r.shield_heal,true))
		"algos":
			var only: Array = e.get("only", [])
			for ally: EveShip in c.targets:
				if not only.is_empty() and not only.has(ally.id): continue
				_heal(c, ally, &"armor", amount)
		"exequror": _links(c,true)
		_: _hit(c,t,amount)


func _drone_fire(c: Dictionary, flight_ms: float, only: Array = []) -> void:
	var pool := aim.around(c.source,c.source.body.position)
	if pool.is_empty(): return
	var wing: Array = c.targets
	if c.key == "algos":
		wing = []
		for ally: EveShip in c.targets:
			if not only.is_empty() and not only.has(ally.id): continue
			if ally.alive: wing.append(aim.nearest(c.source,ally.body.position))
	else:
		for i in wing.size():
			if not Targets.valid(wing[i]):
				wing[i] = pool[sim.rng.randi_range(0,pool.size()-1)]
	c.launched[c.index] = wing.duplicate()
	for i in wing.size():
		_emit(c,"shot",wing[i],{"index":c.index*wing.size()+i,"count":c.count*wing.size(),
			"drone":i,"flight":flight_ms*.001})


func _drone_hit(c: Dictionary) -> void:
	var wing: Array = c.launched.get(c.index,[])
	for victim: EveShip in wing:
		var focus := float(c.rule.get("focus",1.)) if wing.count(victim)>1 else 1.
		var growth_index: int = int(c.get("growth_index", c.source.skill_casts - 1))
		var growth: float = float(c.rule.get("growth",0.)) * growth_index
		_hit(c,victim,_base(c)*focus*(1.+growth))


func _links(c: Dictionary, active: bool) -> void:
	var s: EveShip = c.source
	var r: Dictionary = c.rule
	var amount := _base(c)
	if active:
		for ally: EveShip in aim.allies(s,"armor",r.links):
			_heal(c,ally,&"armor",amount)
			_emit(c,"link",ally)
			if r.has("link_speed"): _effect(c,ally,"link_speed",1.,r.link_speed)
			if ally == s: continue
			for t: EveShip in aim.line(s,s.body.position,ally.body.position):
				c.links[Vector2i(ally.id,t.id)] = {"victim":t,"until":sim.elapsed+r.linger}
	for key in c.links.keys():
		var link: Dictionary = c.links[key]
		if link.until+EPS < sim.elapsed or not link.victim.alive:
			c.links.erase(key)
		else:
			_hit(c,link.victim,amount,"burn")
			if r.has("link_speed"): _effect(c,link.victim,"link_speed",1.,-r.link_speed)

## Star Chess mechanics. Opening effects wait for tick one, after placement.
func _mirror_warp(s: EveShip) -> void:
	var mirror := s.body.position
	mirror.z = -mirror.z
	# Prefer the exact mirror, then an empty adjacent cell on the same row.
	for offset in [0., -1., 1.]:
		var dest := mirror + Vector3.RIGHT * CELL * float(offset)
		if absf(dest.x) > 5. * CELL: continue
		var occupied := false
		for other in sim.ships:
			if other == s or not other.alive: continue
			if dest.distance_to(other.body.position) < maxf(.5 * CELL, s.body.radius + other.body.radius):
				occupied = true
				break
		if not occupied:
			mark_teleport(s, dest)
			return


func _open_battle() -> void:
	for s in sim.ships:
		if s.alive and s.ship_key == &"abaddon" and s.get_meta(&"sc_promoted", false) and not s.skill_memory.get("blink_disabled", false):
			_mirror_warp(s)
	for s: EveShip in sim.ships.duplicate():
		if s.skill_memory.get("equipment",[]).size(): Gear.open(self,s)
		if not s.alive or _sc_level(s) < 10 or s.has_meta(&"sc_summon") or s.skill_memory.get("silenced", false):
			continue
		var r := _rule(s)
		match s.ship_key:
			&"talwar":
				if r.has("permanent"): _begin(s,r,[s])
			&"prophecy":
				if r.has("orbit"):
					s.optimal_range = CELL*1000.
					var a := s.body.position
					s.skill_memory.orbit = {"center":Vector3(0,a.y,0),"angle":atan2(a.z,a.x),"radius":maxf(CELL*3.,a.length())}
			&"raven":
				if r.has("global_ash"):
					s.skill_memory.global_ash = sim.elapsed+1.
					s.skill_memory.global_ash_rule = r.duplicate(true)
					_emit(_proc(s),"field",s,{"center":Vector3.ZERO,"radius":CELL*1000.})
			&"typhoon":
				if r.has("opening"):
					var c := _proc(s)
					_dominate(c)
					for t in aim.around(s,s.body.position): _hit(c,t,_scaled(s,r.opening),"area")


func _global_ash(s: EveShip) -> void:
	if sim.elapsed+EPS < s.skill_memory.global_ash: return
	s.skill_memory.global_ash += 1.
	var c := _proc(s)
	c.rule = s.skill_memory.global_ash_rule
	var r: Dictionary = c.rule
	for t: EveShip in aim.around(s,s.body.position): _hit(c,t,t.max_hp.shield*r.burn,"burn")
	s.skill_memory.growth = s.skill_memory.get("growth",0.)+r.growth
	_heal(c,s,&"shield",r.restore*s.max_hp.shield+r.regen*_power(s,false))


func _dominate(c: Dictionary) -> void:
	var r: Dictionary = c.rule
	var duration := INF if r.has("permanent") else float(r.duration)
	_effect(c,c.source,"speed",duration,r.speed)
	_effect(c,c.source,"domination",duration)
	# A marked kill can change the source's milestone before this effect expires.
	var domination: Dictionary = c.source.skill_effects.get("domination", {})
	if domination.get("serial") == c.serial:
		domination.rule = r.duplicate(true)
	c.source.skill_memory.dom_siphon_total = 0.


func _heal_total(c: Dictionary, t: EveShip, amount: float) -> void:
	amount -= _heal(c,t,&"armor",amount)
	if amount > 0.: _heal(c,t,&"shield",amount)


func _activate_evolution(c: Dictionary) -> void:
	var s: EveShip = c.source
	var r: Dictionary = c.rule
	match c.key:
		"rupture":
			if r.has("reduction"): _effect(c,s,"guard",r.ticks,r.reduction)
			if r.has("missing_heal"): _heal_total(c,s,(s.total_max_hp()-s.total_hp())*r.missing_heal)
		"incursus": _barrier(c,s,&"shield",_scaled(s,r.barrier,true),r.duration)
		"dominix": _barrier(c,s,&"armor",r.bonus,INF)
		"typhoon":
			if r.has("chain") and not r.has("permanent"): _dominate(c)
		"rokh":
			if r.has("speed"): _effect(c,s,"speed",r.duration,r.speed)
			if r.has("armor_plate"): _barrier(c,s,&"armor",s.max_hp.armor*r.armor_plate,INF)
		"augoror":
			if r.has("full_count"):
				for t in _nearest_n(s,s.body.position,r.full_count+1,true).filter(func(t):return t!=s).slice(0,r.full_count):
					_charge(c,t,t.skill_cap_max)
		"raven":
			if not r.has("reignite"): return
			for t: EveShip in aim.around(s,s.body.position):
				var inside := s.skill_memory.has("global_ash")
				for ash in s.skill_memory.get("ashes",[]):
					if t.body.position.distance_to(ash.p) <= CELL*r.radius: inside = true
				if inside:
					_hit(c,t,_base(c),"area")
					_effect(c,t,"stun",r.reignite)


func _emp(c: Dictionary, t: EveShip) -> void:
	if c.source.get_meta(&"sc_t2",false):
		var field := {"c":_proc(c.source),"p":t.body.position,"until":sim.elapsed+5.}
		_fields.append(field)
		_emit(c,"field",t,{"center":field.p,"radius":1.5*CELL,"duration":5.})
		for other in _square(c.source,field.p):
			_effect(c,other,"root",5.)
			_effect(c,other,"stun",c.rule.stun)
	else:
		_effect(c,t,"stun",c.rule.stun)


func _square(s: EveShip, point: Vector3) -> Array:
	return aim.around(s,point).filter(func(t):
		var d: Vector3 = (t.body.position-point).abs()
		return maxf(d.x,d.z) <= 1.5*CELL)


func _evolved_attack(s: EveShip, t: EveShip) -> bool:
	var m := s.skill_memory
	var r := _rule(s)
	m.attacks = m.get("attacks",0)+1
	var a := s.body.position
	match s.ship_key:
		&"cormorant":
			if r.has("emp_every") and m.attacks % r.emp_every == 0:
				var c := _proc(s)
				c.evolved = true
				_emit(c,"shot",t,{"index":0,"count":1,"flight":.845,"free":true})
				_pending.append({"c":c,"target":t,"at":sim.elapsed+.845,"action":"emp"})
		&"stabber":
			if r.has("precision_every") and m.attacks % r.precision_every == 0:
				var c := _proc(s)
				_hit(c, t, float(r.get("precision_flat", 0.)) + r.precision * _power(s, false))
				if r.has("stun_every") and m.attacks % r.stun_every == 0: _effect(c,t,"stun",r.stun)
		&"cyclone":
			if m.get("revenge") is Dictionary:
				r = m.revenge
				if not r.has_all(["piercing", "falloff"]): return false
				var c := _proc(s)
				var amount := _scaled(s,r.piercing)
				for victim in aim.line(s,a,a+a.direction_to(t.body.position)*CELL*1000.):
					_hit(c,victim,amount)
					amount = _scaled(s,r.piercing)*r.falloff
				return true
		&"prophecy":
			if r.has("final_stage") and m.stacks >= r.final_stage:
				m.prophecy_gain = m.get("prophecy_gain",0)+r.attack_gain
				var c := _proc(s)
				var amount: float = _power(s,false)*r.shield_bonus
				c.basic_pierce = basic_pierces_shield(s)
				_hit(c,t,amount)
		&"typhoon":
			if s.skill_effects.has("domination"):
				r = s.skill_effects.domination.get("rule", {})
				if not r.has_all(["chain", "jumps", "limit", "restore", "decay"]): return false
				var c := _proc(s)
				var amount := _scaled(s,r.chain)
				var visited := []
				for i in r.jumps+1:
					if not t: break
					visited.append(t)
					var dealt := _hit(c,t,amount)
					if i > 0:
						var heal := minf(r.limit-m.dom_siphon_total,dealt*r.restore)
						m.dom_siphon_total += _heal(c,s,&"shield",heal)
					amount *= 1.-r.decay
					var rest := _nearest_n(s,t.body.position,sim.ships.size()).filter(func(x):return x not in visited)
					t = null if rest.is_empty() else rest.front()
	return false


func _revive(s: EveShip) -> bool:
	var r := _rule(s)
	if not r.has("revive") or s.skill_memory.has("revived"): return false
	if s.has_meta(&"sc_pacing"):
		sim.sc_pacing_for(s).clear_pending()
	interrupt(s, true)
	s.skill_memory.revived = true
	for layer in EveCombatCore.LAYERS: s.hp[layer] = s.max_hp[layer]*r.revive
	var c := _proc(s)
	_emit(c,"revive",s,{"amount":s.total_hp()})
	if r.has("revenge_guard"):
		s.skill_memory.revenge = r.duplicate(true)
		s.optimal_range = CELL*1000.
		_effect(c,s,"guard",INF,r.revenge_guard)
	if r.has("revive_stun"):
		for enemy in aim.around(s,s.body.position,CELL*r.radius):
			_effect(c,enemy,"stun",r.revive_stun)
			_pending.append({"c":c,"target":enemy,"at":sim.elapsed,"action":"hit","amount":s.total_max_hp()*r.revive_damage})
	return true


func _ignite(s: EveShip, t: EveShip) -> void:
	if not Targets.valid(t): return
	var c := _proc(s, &"burn")
	_effect(c, t, "ignite", 3.)
	if t.skill_effects.get("ignite", {}).get("serial") != c.serial: return
	_burns[Vector2i(s.id,t.id)] = {"c":c,"target":t,"next":sim.elapsed+1.,"left":3}


func _on_death(victim: EveShip) -> void:
	Gear.death(self,victim)
	clear_ignite(victim, true)


func clear_ignite(victim: EveShip, on_death := false) -> void:
	var active := victim.skill_effects.erase("ignite")
	# Cancel scheduled contacts too, so a fresh ignite cannot revive a cleansed burn.
	if active:
		for i in range(_pending.size() - 1, -1, -1):
			var entry: Dictionary = _pending[i]
			if entry.action == "gear_dot" and entry.target == victim:
				_pending.remove_at(i)
	for key in _burns.keys():
		var burn: Dictionary = _burns[key]
		if burn.target != victim: continue
		_burns.erase(key)
		if active and on_death and burn.c.rule.has("spread"):
			_pending.append({"c":burn.c,"action":"spread","at":sim.elapsed,"p":victim.body.position})


# The end-of-battle flush uses the same contacts without advancing the clock.
func _resolve_pending_damage(entry: Dictionary) -> void:
	var c: Dictionary = entry.c
	if entry.action == "spread":
		for t in aim.around(c.source, entry.p, CELL * c.rule.radius):
			_ignite(c.source, t)
			_hit(c, t, c.rule.spread * _power(c.source, true))
		return
	if entry.action == "reflect": entry.target.skill_memory.reflecting = true
	_hit(c, entry.target, entry.amount, entry.action)
	if entry.action == "reflect": entry.target.skill_memory.erase("reflecting")


func _ongoing() -> void:
	for field in _fields.duplicate():
		if sim.elapsed >= field.until or not field.c.source.alive:
			_fields.erase(field)
			continue
		for t in _square(field.c.source,field.p):
			if not t.skill_effects.has("root"): _effect(field.c,t,"root",field.until-sim.elapsed)
	for key in _burns.keys():
		if not _burns.has(key): continue
		var burn: Dictionary = _burns[key]
		if not burn.c.source.alive or not burn.target.alive or not burn.target.skill_effects.has("ignite"):
			_burns.erase(key)
		elif burn.next <= sim.elapsed+EPS:
			burn.next += 1.
			burn.left -= 1
			_hit(burn.c,burn.target,_power(burn.c.source,true)*burn.c.rule.burn,"burn")
			if not burn.left: _burns.erase(key)
	for entry in _pending.duplicate():
		if entry.at > sim.elapsed+EPS: continue
		_pending.erase(entry)
		if entry.action in EveBattleSimulator.POSTHUMOUS_ACTIONS:
			_resolve_pending_damage(entry)
			continue
		var c: Dictionary = entry.c
		if not c.source.alive and entry.action != "gear_dot": continue
		match entry.action:
			"emp":
				if Targets.valid(entry.target):
					_hit(c,entry.target,_base(c))
					_emp(c,entry.target)
			"hit": _hit(c,entry.target,entry.amount,"impact",false)
			"gear_dot":
				if not entry.target.skill_effects.has("ignite"): continue
				c.source.skill_memory.gear_dot = true
				_hit(c,entry.target,entry.amount,entry.action)
				c.source.skill_memory.erase("gear_dot")
			"armor_break": _hit(c,entry.target,entry.amount,entry.action)
			"kill_blink": kill_blink(c.source, entry.target)
			"warp": Gear._warp(self, c.source, entry.params)
			"attack":
				if not Targets.valid(entry.target): continue
				var pace := sim.sc_pacing_for(c.source)
				# Equipment volleys retain their own schedule, but wait for a free weapon.
				var waiting: bool = pace != null and (pace.sc_retarget_timer > EPS or pace.sc_basic_target_id != -1
						or pace.sc_skill_windup > EPS or c.source.skill_disabled() or c.source.last_fire_at == sim.elapsed)
				if waiting or (c.source.weapon_id == &"laser" and is_blink_displacing(c.source)):
					entry.at = sim.elapsed + .06
					_pending.append(entry)
				else:
					sim._fire_once(c.source, entry.target)


func _ferox_end(c: Dictionary) -> void:
	if c.rule.has("finisher"): _hit(c,c.target,_scaled(c.source,c.rule.finisher))
	_close(c)


func _detonate_cap(c: Dictionary, t: EveShip) -> void:
	if c.rule.has("detonate") and t.skill_cap <= EPS and t.alive and not t.skill_memory.has("silenced"):
		t.skill_memory.silenced = true
		interrupt(t)
		_emit(c,"status",t,{"effect":"silence","duration":INF})
		_area(c,t.body.position,c.rule.detonate*_power(c.source,true))


func _special_contact(c: Dictionary, t: EveShip, amount: float) -> bool:
	var s: EveShip = c.source
	var r: Dictionary = c.rule
	match c.key:
		"caracal":
			if r.has("path_ratio"):
				for other in aim.line(s,c.origin,t.body.position):
					if other != t: _hit(c,other,_power(s,false)*r.path_ratio)
		"cyclone","coercer":
			for other: EveShip in c.targets:
				_hit(c,other,amount)
				if r.has("stun") and c.index == 0: _effect(c,other,"stun",r.stun)
			return true
	return false


func _repeat_dash(c: Dictionary, ms: float) -> void:
	var s: EveShip = c.source
	var targets := _select(s,c.rule)
	if targets.is_empty(): return
	c.target = targets.front()
	c.origin = s.body.position
	c.point = c.target.body.position
	var dir: Vector3 = c.origin.direction_to(c.point)
	var stop: Vector3 = c.point + dir*(s.body.radius+c.target.body.radius)*(1. if c.key=="abaddon" else -1.)
	if c.key == "abaddon": _effect(c,s,"untargetable",c.rule.first*.001)
	_move(c,s,stop,ms+c.rule.dash,ms+c.rule.first)
	_add(c,ms+c.rule.first,"repeat_hit")


func _explode(c: Dictionary) -> void:
	for t in aim.around(c.source,c.source.body.position):
		_hit(c,t,_scaled(c.source,c.rule.explosion),"area")


## Reuse bounded event buffers for indefinite channels. Subsequent volleys
## consume no capacitor and are still cancelled on interruption.
func _continue_channel(c: Dictionary) -> void:
	var r: Dictionary = c.rule
	var offset := float(c.until)
	c.events.clear()
	c.launched.clear()
	c.cursor = 0
	if c.key == "tempest":
		var pair: Array = Rules.SALVOS.tempest
		for i in c.count:
			_add(c,offset+pair[0][i],"shot",i,pair[1][i]-pair[0][i])
			_add(c,offset+pair[1][i],"contact",i)
		c.events.sort_custom(func(a,b): return a.ms < b.ms)
	elif c.key == "maelstrom":
		var at := (int(c.index)+2)*float(r.interval)
		_add(c,at-r.flight,"shot",c.index+1,r.flight)
		_add(c,at,"tick",c.index+1)
	elif c.key in ["talwar","augoror"]:
		_add(c,offset+1000,"tick",c.index+1)
	else:
		_close(c)


func _prepare_inquisitor_drone(unit: EveShip) -> void:
	# 米莱狄机械仆从：自己的面板约为米莱狄本体的 42.1% 生命、77.8% 法攻，
	# 基础攻速是米莱狄的 1.0/0.6 倍；升到上限前的每次召唤都是 2 架。
	for layer in unit.max_hp.keys():
		unit.max_hp[layer] *= INQUISITOR_DRONE_HP_RATIO
		unit.hp[layer] = unit.max_hp[layer]
	unit.armor_struct = unit.max_hp.armor
	unit.dmg_shield *= INQUISITOR_DRONE_ATTACK_RATIO
	unit.dmg_armor *= INQUISITOR_DRONE_ATTACK_RATIO
	unit.attack = unit.dmg_shield
	unit.weapon_damage = unit.dmg_shield + unit.dmg_armor
	unit.weapon_cycle = maxf(.05, unit.weapon_cycle / INQUISITOR_DRONE_SPEED_RATIO)
	unit.attack_interval = unit.weapon_cycle


func _servant_total_attack(c: Dictionary, _unit: EveShip) -> float:
	# 无人机继承检察官级 100% 对甲伤害（用对甲攻击口径结算）。
	# 实际每击还会再加规则里的 flat（30 固伤）。
	return _power(c.source, true)


func _summon(c: Dictionary) -> void:
	var s: EveShip = c.source
	var m := s.skill_memory
	var r: Dictionary = c.rule
	var wing: Array = m.get_or_add("wing",[])
	var limit: int = int(r.get("drone_limit", r.get("drones", 1)))
	if wing.size() >= limit:
		# 已满编：未满 Lv40 加 60% 攻速 5 秒；Lv40 起转而恢复无人机全部生命值（不再加攻速）。
		for drone: Dictionary in wing:
			if r.has("servant_armor"):
				drone.unit.hp = drone.unit.max_hp.duplicate()
			else:
				drone.boost = sim.elapsed + r.duration
	else:
		var spawn_count: int = mini(int(r.get("drones", 1)), limit - wing.size())
		for i in spawn_count:
			var spawn: Vector3 = c.target.body.position+Vector3.RIGHT.rotated(Vector3.UP,wing.size()*PI*.5)*CELL*.5
			var unit := Gear.summon(self,s,_sc_level(s)-1,spawn)
			_prepare_inquisitor_drone(unit)
			unit.skill_memory.drone_only = true
			if r.has("servant_armor"):
				var extra_armor := float(r.servant_armor) * _servant_total_attack(c, unit)
				unit.max_hp.armor += extra_armor
				unit.hp.armor += extra_armor
				unit.armor_struct = unit.max_hp.armor
			wing.append({"next":sim.elapsed+r.first*.001,"unit":unit,"boost":0.})
	var armor_left: float = wing[0].unit.hp.armor if not wing.is_empty() else 0.0
	_emit(c,"drone",c.target,{"count":wing.size(),"level":_sc_level(s),"armor":armor_left})


func _wing_tick(c: Dictionary) -> void:
	var r: Dictionary = c.rule
	var wing: Array = c.source.skill_memory.wing
	var damage_ratio := float(r.get("servant_damage", .2))
	for i in wing.size():
		var drone: Dictionary = wing[i]
		if not drone.unit.alive or drone.unit.skill_disabled() or drone.next > sim.elapsed+EPS: continue
		if not Targets.valid(c.target):
			var enemy := aim.nearest(c.source,c.source.body.position)
			if not enemy: return
			c.target = enemy
		drone.next += maxf(.05, drone.unit.weapon_cycle) / (1.+(float(r.speed) if sim.elapsed < drone.boost else 0.))
		_emit(c,"shot",c.target,{"index":c.shots,"drone":i})
		c.shots += 1
		_hit(c,c.target,_servant_total_attack(c,drone.unit)*damage_ratio + float(r.get("flat",0.0)))


func _evolved_tick(c: Dictionary, amount: float, e: Dictionary = {}) -> bool:
	var s: EveShip = c.source
	var t: EveShip = c.target
	var r: Dictionary = c.rule
	var a := s.body.position
	match c.key:
		"bantam":
			for ally in aim.around(s,a,r.radius*CELL,true):
				_heal(c,ally,&"shield",r.repair)
				_heal(c,ally,&"armor",r.armor_repair)
		"moa":
			if not c.launched.has(c.index) or not Targets.valid(t): return true
			_hit(c,t,amount)
			c.recipients = _nearest_n(s,t.body.position,r.get("recipients",1),true)
			c.recovery = amount
		"drake":
			for other in c.targets:
				if c.index == 0: _effect(c,other,"stun",r.stun)
				if other.skill_effects.has("stun"): _hit(c,other,amount)
		"rifter":
			if r.has("path_dmg"):
				for other in aim.line(s, c.origin, a):
					if other != t: _hit(c, other, _scaled(s, r.path_dmg))
			if r.has("speed"): _effect(c,s,"speed",r.duration,r.speed)
			if Targets.valid(t):
				_hit(c,t,amount)
				if not t.alive and r.has("chain_kill"): _repeat_dash(c,c.until)
		"talwar":
			if r.has("slow"):
				var target: EveShip = sim._ship_by_id.get(s.target_id)
				if Targets.valid(target): _effect(c,target,"slow",1.,r.slow)
			return false
		"thrasher":
			if not r.has("decay"): return false
			for i in c.targets.size():
				var victim: EveShip = c.targets[i]
				if not Targets.valid(victim): continue
				_hit(c,victim,amount*maxf(r.min_damage,1.-i*r.decay))
				if victim.alive: break
		"scorpion":
			for other in c.targets:
				if not Targets.valid(other): continue
				_hit(c,other,_base(c,other!=t))
				if not other.alive and r.has("kill_charge"): _charge(c,s,s.skill_cap_max*r.kill_charge)
		"hurricane":
			var group := aim.line(s,c.origin,c.targets.back().body.position)
			c.count = group.size()
			for i in group.size():
				_hit(c,group[i],amount*(1.+minf(r.get("limit",0.),i*r.get("step",0.))))
		"algos":
			var only: Array = e.get("only", [])
			for ally: EveShip in c.targets:
				if not only.is_empty() and not only.has(ally.id): continue
				_heal(c, ally, &"armor", _scaled(s, r.heal, true) if r.has("heal") else amount)
		"apocalypse":
			var dir := a.direction_to(t.body.position)
			if r.has("beam_every") and s.skill_casts % r.beam_every == 0:
				for victim: EveShip in aim.around(s,a):
					var diff := victim.body.position-a
					if dir.dot(diff) >= 0. and diff.cross(dir).length() <= r.width*.5*CELL:
						_hit(c,victim,_scaled(s,r.beam,true))
			else:
				_hit(c,t,amount)
				if r.has("behind"):
					for victim in aim.line(s,t.body.position,t.body.position+dir*CELL*r.behind):
						if victim != t: _hit(c,victim,_power(s,true))
		"omen":
			if r.has("slam") and c.index == 0:
				for victim in aim.around(s,a,CELL*r.radius):
					_hit(c,victim,s.total_max_hp()*r.slam)
					_effect(c,victim,"cap_lock",r.cap_lock)
			return false
		"executioner":
			if not r.has("radius"): return false
			if c.index == 0:
				for victim in aim.around(s,t.body.position,CELL*r.radius): _ignite(s,victim)
				_hit(c,t,amount)
		"maller":
			var axis: Vector3 = c.origin.direction_to(c.point)
			var across := axis.cross(Vector3.UP).normalized()
			var victims := []
			for i in r.get("beams",1):
				var start: Vector3 = a+across*CELL*(i-1 if r.has("beams") else 0)
				for victim in aim.line(s,start,start+axis*Targets.reach(s,r)):
					if victim not in victims: victims.append(victim)
			for victim in victims:
				_hit(c,victim,amount*(1.+float(c.get("beam_gain",0.))))
				if not victim.alive and r.has("extend_ms"):
					c.beam_gain = c.get("beam_gain",0.)+r.growth
					_extend_fire(c)
		"maelstrom":
			t = c.launched.get(c.index)
			if not Targets.valid(t): return true
			_hit(c,t,amount)
			_effect(c,t,"recovery_down",r.duration,r.recovery_down)
			c.contacts = c.get("contacts",0)+1
			if r.has("explode_every") and c.contacts % r.explode_every == 0: _explode(c)
		"megathron":
			if not Targets.valid(t): return true
			if c.index == 0:
				_hit(c,t,amount)
				_effect(c,t,"stun",r.stun)
				_effect(c,t,"layer_recovery_down",INF,r.recovery_down)
			else: _hit(c,t,_scaled(s,r.dot,true),"burn")
		_: return false
	return true


func _extend_fire(c: Dictionary) -> void:
	var r: Dictionary = c.rule
	var count := roundi(r.extend_ms / float(r.interval))
	for i in range(c.count,c.count+count):
		var at: float = r.first + i*r.interval
		if c.key == "thorax":
			_add(c,at-r.first+r.fire,"shot",i,r.first-r.fire)
			_add(c,at,"contact",i)
		else:
			_add(c,at,"tick",i)
	c.count += count
	if c.key == "thorax":
		if r.has("reach_step"): r.reach = mini(r.reach_max,r.reach+r.reach_step)
		var future: Array = c.events.slice(c.cursor)
		future.sort_custom(func(a,b): return a.ms < b.ms)
		c.events = c.events.slice(0,c.cursor)+future
