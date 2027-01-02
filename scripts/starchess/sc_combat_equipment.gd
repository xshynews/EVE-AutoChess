extends RefCounted

## Equipment is mounted by the Star Chess adapter only. All mutable counters
## belong to the live ship, never to a shared item or to the permanent card.
const Adapter := preload("res://scripts/starchess/sc_ship_adapter.gd")
const CELL := EveShipDatabase.CELL_METERS
const CONTROLS := ["stun", "root", "move_slow", "slow", "disarm", "silence"]
const DEBUFFS := CONTROLS + ["vulnerable", "recovery_down", "layer_recovery_down", "cap_lock",
	"armor_shred", "shield_shred", "shred", "shield_down", "crit_down", "crit_rate_down", "rapid_mark", "ignite"]


static func _near(k, s: EveShip, ally: bool) -> Array:
	return k.aim.around(s,s.body.position,CELL,ally)


# Opening auras and links include cloaked allies. Enemy targeting still uses aim.
static func _allies(k, s: EveShip, radius := INF) -> Array:
	return k.sim.ships.filter(func(ally: EveShip) -> bool:
		return ally.alive and ally.team == s.team and s.body.position.distance_to(ally.body.position) <= radius)


static func _queue(k, s: EveShip, target: EveShip, amount: float, action := "hit", delay := 0.) -> void:
	k._pending.append({"c":k._proc(s, &"equipment"),"target":target,"at":k.sim.elapsed+delay,"action":action,"amount":amount})


static func _highest(k, s: EveShip, n: int) -> Array:
	var enemies: Array = k.aim.around(s,s.body.position)
	enemies.sort_custom(func(a,b):return k._sc_level(a)>k._sc_level(b))
	return enemies.slice(0,n)


static func _links(k, s: EveShip) -> Array:
	return _allies(k, s).filter(func(a):
		return a.skill_memory.get("equipment",[]).any(func(p):return p.has("level_per_link")))


static func _warp(k, s: EveShip, p: Dictionary) -> void:
	# This item also warps on kill, including kills by the current laser shot.
	if k.defer_teleport(s, {"action":"warp", "params":p}):
		return
	var t: EveShip = k.aim.nearest(s,s.body.position,INF,false,true)
	if t:
		k.mark_teleport(s, t.body.position + Vector3.RIGHT * (s.body.radius + t.body.radius))
		s.skill_memory.heavy = p


# Install passive defenses before any other ship can apply opening control.
static func prepare(s: EveShip) -> void:
	var m := s.skill_memory
	for p in m.equipment:
		if p.has("first_cc_shield"): m.cc_shield = p
		if p.has("debuff_immune"): m.debuff_immune = true
		if p.has("slow_immune"): m.slow_immune = true
		if p.has("cap_step"):
			m.cap_booster = p
			m.previous_cap = s.skill_cap


static func observe_cap(s: EveShip) -> void:
	var m := s.skill_memory
	if not m.has("cap_booster"): return
	var p: Dictionary = m.cap_booster
	var gain := maxf(0., s.skill_cap - float(m.previous_cap))
	m.previous_cap = s.skill_cap
	if gain <= 0.: return
	var bank := float(m.get("cap_remainder", 0.)) + gain
	var steps := floori((bank + .000001) / p.cap_step)
	m.cap_remainder = maxf(0., bank - steps * p.cap_step)
	m.gear_speed = m.get("gear_speed", 0.) + steps * p.speed_step


static func _reactive_armor(k, s: EveShip, p: Dictionary) -> void:
	var m := s.skill_memory
	var count := _near(k, s, false).size()
	var delta := count - int(m.get("nearby_enemies", 0))
	if delta == 0: return
	m.nearby_enemies = count
	s.max_hp.armor += delta * p.per_enemy_armor
	s.hp.armor = clampf(s.hp.armor + delta * p.per_enemy_armor, 0., s.max_hp.armor)
	s.armor_struct = s.max_hp.armor
	m.reactive_armor_pct = count * p.per_enemy_armor_pct


static func _check_reactor_speed(s: EveShip, p: Dictionary) -> void:
	var m: Dictionary = s.skill_memory
	if not m.has("fast") and s.base_crit_rate + float(m.mods.crit_rate) >= 1.0:
		s.speed_scale(1.0 + float(p.move_at_max_crit))
		m.fast = true


# Dictionary keys compare by contents. Give each periodic item its own identity
# on a combat-local copy, leaving catalog params and support references intact.
static func _with_timer_key(p: Dictionary) -> Dictionary:
	if not p.has("interval") and not p.has("level_per_link") and not p.has("aura_heal"): return p
	if p.has("dot_shield") or p.has("block_top_casters"): return p
	var item := p.duplicate()
	item._timer_key = RefCounted.new()
	return item


static func open(k, s: EveShip) -> void:
	var m := s.skill_memory
	var c: Dictionary = k._proc(s)
	m.equipment = m.equipment.map(_with_timer_key)
	m.timers = {}
	m.old_shield = s.hp.shield
	for p in m.equipment:
		if p.has("move_at_max_crit"):
			_check_reactor_speed(s, p)
		if p.has("aura_temp_shield"):
			for ally: EveShip in _allies(k, s, CELL):
				var grant: float = p.aura_temp_shield * (p.self_mult if ally == s else 1)
				var previous := float(ally.skill_memory.get("fleet_def_shield", 0.))
				if grant > previous:
					k._barrier(c, ally, &"shield", grant - previous, INF)
					ally.skill_memory.fleet_def_shield = grant
		if p.has("opening_shield_flat"):
			k._barrier(c, s, &"shield", p.opening_shield_flat + p.opening_shield_ratio * k._power(s,false), INF)
		if p.has("opening_decoy"):
			summon(k,s,k._sc_level(s)-1,s.body.position+Vector3.RIGHT*CELL*.5,p)
		if p.has("battle_start_shield"): k._barrier(c,s,&"shield",p.battle_start_shield*k._sc_level(s),INF)
		if p.has("aura_guard"):
			for ally in _allies(k, s, CELL):
				ally.skill_memory.aura_guard = maxf(ally.skill_memory.get("aura_guard",0.),p.aura_guard*(p.self_mult if ally==s else 1))
		if p.has("stun_top_level"):
			var pool := _highest(k,s,p.stun_top_level)
			if pool.size():
				var target: EveShip = pool[k.sim.rng.randi_range(0,pool.size()-1)]
				k._effect(c,target,"stun",minf(p.stun_max,p.stun+p.per_10_levels*floorf(k._sc_level(target)/10.)))
		if p.has("block_top_casters"):
			for t in _highest(k,s,p.block_top_casters): t.skill_memory.ecm = {"id":s.id,"params":p}
		if p.has("max_hit_ratio"): m.hit_limit = p.max_hit_ratio
		if p.has("speed_limit"): m.speed_limit = p.speed_limit
		if p.has("opening_warp"): _warp(k,s,p)
		if p.has("aura_cap_regen") and not p.has("linger"):
			m.cap_aura_rate = float(m.get("cap_aura_rate", 0.)) + float(p.aura_cap_regen)
		if p.has("faction_hp_pct"):
			for ally: EveShip in _allies(k, s):
				if ally.faction == s.faction:
					for layer in EveCombatCore.LAYERS:
						ally.hp[layer] *= 1.+p.faction_hp_pct
						ally.max_hp[layer] *= 1.+p.faction_hp_pct
					ally.armor_struct = ally.max_hp.armor
		if p.has("lateral_shield_share"):
			for ally in _allies(k, s, CELL):
				if ally != s and absf(ally.body.position.z-s.body.position.z)<CELL*.5:
					# Do not pass another projector's borrowed power down the line.
					var power: float = k._power(ally, false) - float(ally.skill_memory.get("extra_shield", 0.))
					m.extra_shield = m.get("extra_shield", 0.) + power * p.lateral_shield_share
		if p.has("redirect"):
			for ally in _allies(k, s):
				if ally != s and ally.skill_memory.get("equipment",[]).any(func(q):return q.has("protect")):
					m.redirect_id = ally.id
					break


## Snapshot all emitters before any recipient regenerates, regardless of fleet order.
static func refresh_cap_auras(k) -> void:
	for ship: EveShip in k.sim.ships:
		ship.skill_memory.erase("aura_cap")
	for ship: EveShip in k.sim.ships:
		var m := ship.skill_memory
		if not ship.alive or not m.has("cap_aura_rate") or m.get("expires", INF) <= k.sim.elapsed: continue
		for ally: EveShip in _allies(k, ship, CELL):
			ally.skill_memory.aura_cap = float(ally.skill_memory.get("aura_cap", 0.)) + float(m.cap_aura_rate)


static func tick(k, s: EveShip) -> void:
	var m := s.skill_memory
	var now: float = k.sim.elapsed
	# A hit can expire temporary equipment while this tick is still running.
	for p: Dictionary in m.equipment.duplicate():
		if p.has("per_enemy_armor"): _reactive_armor(k, s, p)
		if p.has("cap_step"): observe_cap(s)
		if not p.has("_timer_key"): continue
		var period := float(p.get("interval",1.))
		var first := 0. if p.has("opening_attacks") or p.has("level_per_link") else period
		var due := float(m.timers.get(p._timer_key, first))
		if now + .000001 < due: continue
		m.timers[p._timer_key] = due + period
		var c: Dictionary = k._proc(s, &"equipment")
		if p.has("burn_flat"):
			for t in _near(k,s,false):
				k._hit(c,t,p.burn_flat+p.burn_self_hp*s.total_max_hp(),"burn",false)
				k._effect(c,t,"recovery_down",p.duration,p.anti_heal)
		if p.has("opening_attacks"):
			var t: EveShip = k.aim.nearest(s,s.body.position)
			if t:
				for j in p.opening_attacks: _queue(k,s,t,0.,"attack",j*.1)
		if p.has("cleanse"):
			m.mods.shield_dmg_flat = m.mods.get("shield_dmg_flat", 0.) + p.gain_shield_dmg
			k.clear_ignite(s)
			for key in DEBUFFS: s.skill_effects.erase(key)
			restore_armor(s, INF)
			s.jam_disabled = 0.
		if p.has("periodic_shield"): k._barrier(c,s,&"shield",s.total_max_hp()*p.periodic_shield,INF)
		if p.has("weakest_shield_ratio"):
			var enemies: Array = k.aim.around(s,s.body.position)
			enemies.sort_custom(func(a,b):return a.total_hp()<b.total_hp())
			if enemies.size(): k._hit(c,enemies[0],p.weakest_shield_ratio*k._power(s,false),"impact",false)
		if p.has("level_per_link"): Adapter.apply_mid_combat_temp_level(s,_links(k,s).size()*p.level_per_link)
		if p.has("heal_flat"): k._heal_total(c,s,p.heal_flat+p.heal_pct*s.total_max_hp())
		if p.has("orbital_targets"):
			var pool := []
			for unit in k.sim.ships:
				if unit.alive and unit != s: pool.append(unit)
			for j in mini(p.orbital_targets,pool.size()):
				var other: EveShip = pool.pop_at(k.sim.rng.randi_range(0,pool.size()-1))
				k._hit(c,other,other.total_max_hp()*p.target_hp,"impact",false)
		if p.has("aura_heal"):
			for ally in _allies(k, s, CELL):
				ally.skill_memory.get_or_add("aura_until_by_src", {})[s.id] = now+p.linger
			for ally in _allies(k, s):
				if float(ally.skill_memory.get("aura_until_by_src", {}).get(s.id, 0.)) >= now:
					k._charge(c,ally,p.aura_cap_regen)
					k._heal_total(c,ally,ally.total_max_hp()*p.aura_heal)


static func _royal_passive_active(s: EveShip, p: Dictionary) -> bool:
	if p.get("exclusive_pool", "") != "amarr_royal": return false
	if s.faction == EveShip.Faction.AMARR: return true
	return bool(s.get_meta(&"royal_all_factions", false))


static func cast(k, s: EveShip) -> void:
	var m := s.skill_memory
	if m.has("ecm"):
		var src: EveShip = k.sim._ship_by_id.get(m.ecm.id)
		var p: Dictionary = m.ecm.params
		if src and src.alive:
			k._effect(k._proc(src),s,"cap_lock",p.duration)
			for i in roundi(p.duration/p.interval): _queue(k,src,s,p.shield_ratio*k._power(src,false),"hit",(i+1)*p.interval)
	for p in m.equipment:
		if p.has("shield_per_cast") and s.skill_casts <= p.stacks:
			m.mods.shield_dmg_pct = m.mods.get("shield_dmg_pct",0.)+p.shield_per_cast
		if p.has("disable_per_cap"):
			var cost: int = p.melee_cap if s.range_cells <= 1 else p.disable_per_cap
			m.spent = m.get("spent",0.)+s.skill_cap_max
			while m.spent >= cost:
				m.spent -= cost
				var pool: Array = k.aim.around(s,s.body.position)
				if pool.size(): k._effect(k._proc(s),pool[k.sim.rng.randi_range(0,pool.size()-1)],"disarm",p.duration)
		if p.has("royal_cast_immune_sec") and _royal_passive_active(s, p):
			k._effect(k._proc(s, &"equipment"), s, "immune", float(p.royal_cast_immune_sec))
		if p.has("royal_combo_casts") and _royal_passive_active(s, p) and not m.has("echoing"):
			if int(m.get("royal_combo_used", 0)) < int(p.get("royal_combo_limit", 1)):
				var seen: int = int(m.get("royal_combo_seen", 0)) + 1
				var need: int = int(p.royal_combo_casts)
				if seen >= need:
					if not m.has("echo"):
						m.royal_combo_seen = 0
						m.royal_combo_used = int(m.get("royal_combo_used", 0)) + 1
						m.royal_combo_pending = need
						m.echo = true
					else:
						# Hold at threshold-1 when another effect already armed an echo this cast.
						m.royal_combo_seen = maxi(0, need - 1)
				else:
					m.royal_combo_seen = seen
	for p in m.equipment:
		if p.has("repeat_cast") and not m.has("echo") and not m.has("echoing"):
			var chance := minf(p.melee_limit if s.range_cells <= 1 else 1.,p.repeat_cast+floorf(k._sc_level(s)/7.)*p.per_7_levels)
			if k.sim.rng.randf() < chance: m.echo = true


static func attack(k, s: EveShip, t: EveShip) -> void:
	var m := s.skill_memory
	for p in m.equipment:
		if p.has("clone_chance") and k.sim.rng.randf() < p.clone_chance:
			summon(k,s,k._sc_level(s)-1,s.body.position+Vector3.RIGHT*CELL*.5,p)
		if p.has("basic_weak_targets"):
			var pool: Array = k.aim.around(s,s.body.position)
			pool.sort_custom(func(a,b):return a.total_hp()<b.total_hp())
			for target in pool.slice(0,p.basic_weak_targets): _queue(k,s,target,p.armor_ratio*k._power(s,true))


static func outgoing(k, s: EveShip, t: EveShip, raw: float, basic: bool) -> float:
	var m := s.skill_memory
	for p in m.equipment:
		if p.has("shielded_bonus") and s.skill_barriers.any(func(b):return b.layer==&"shield" and b.left>0.): raw *= 1.+p.shielded_bonus
		if p.has("alone_bonus"):
			if _near(k,s,true).size() == 1: raw *= 1.+p.alone_bonus
			raw *= 1.+minf(p.limit,floorf(s.damage_taken/s.total_max_hp()/p.taken_step)*p.dmg_step)
	if basic and m.has("heavy"):
		raw *= m.heavy.heavy_ratio
		k._effect(k._proc(s),t,"stun",m.heavy.stun)
		m.erase("heavy")
	return raw


static func incoming(k, s: EveShip, t: EveShip, raw: float, basic: bool) -> float:
	var m := t.skill_memory
	for p in m.equipment:
		if p.has("basic_guard") and basic and k.sim.elapsed <= p.duration:
			raw *= 1.-(p.fast_guard if k.attack_speed(s)/s.weapon_cycle >= p.fast_threshold else p.basic_guard)
		if p.has("dmg_reduce") and t.total_hp() > t.total_max_hp()*p.get("hp_above",0.): raw *= 1.-p.dmg_reduce
		if p.has("royal_dmg_reduce") and _royal_passive_active(t, p): raw *= 1. - float(p.royal_dmg_reduce)
	return raw


# Finish the existing hit after mitigation and damage sharing, before revives.
# A second damage dispatch would split the execute and publish two deaths.
static func resolve_execute(s: EveShip, t: EveShip, result: Dictionary, damage_origin: StringName) -> void:
	if damage_origin != &"skill" or result.applied <= 0. or not s.alive or s.team == t.team:
		return
	if not t.alive or t.total_hp() <= 0. or t.skill_memory.has("executing"):
		return
	for p in s.skill_memory.get("equipment", []):
		if not p.has("royal_skill_execute") or not _royal_passive_active(s, p):
			continue
		if t.total_hp() > t.total_max_hp() * float(p.royal_skill_execute):
			continue
		t.skill_memory.executing = true
		for layer in EveCombatCore.LAYERS:
			var left := float(t.hp[layer])
			if left <= 0.: continue
			t.hp[layer] = 0.
			result.applied += left
			result.applied_by_layer[layer] = result.applied_by_layer.get(layer, 0.) + left
			result.breaks.append(layer)
		t.skill_barriers.clear()
		t.skill_memory.erase("executing")
		return


static func hit(k, s: EveShip, t: EveShip, applied: float, basic: bool) -> void:
	if applied <= 0. or not s.alive or t.team == s.team: return
	var m := s.skill_memory
	var c: Dictionary = k._proc(s)
	var leech := float(m.mods.get("lifesteal",0.))
	for p in m.equipment:
		if p.has("ignite_threshold") and m.get("shield_hit",false) and m.get("shield_applied",applied) > t.max_hp.shield*p.ignite_threshold and not m.has("gear_dot"):
			k._effect(c, t, "ignite", p.duration)
			if t.skill_effects.get("ignite", {}).get("serial") == c.serial:
				for i in p.duration: _queue(k,s,t,k._power(s,false)*p.dot_shield,"gear_dot",(i+1)*p.interval)
		if p.has("shield_lifesteal") and m.get("shield_hit",false): leech += p.shield_lifesteal
		if p.has("armor_lifesteal") and not m.get("shield_hit",false):
			leech += p.armor_lifesteal*(p.low_hp_mult if s.total_hp()<s.total_max_hp()*p.hp_below else 1.)
		if p.has("split_heal"):
			var pool: Array = k.aim.around(s,s.body.position,INF,true).filter(func(a):return a.faction==s.faction)
			for ally in pool: k._heal_total(c,ally,applied*p.split_heal/pool.size())
		if p.has("basic_anti_heal"): k._effect(c,t,"recovery_down",p.duration,p.basic_anti_heal if basic else p.anti_heal)
		if p.has("shield_hit_dual_flat") and m.get("shield_hit", false):
			m.painter_gain = m.get("painter_gain", 0.) + p.shield_hit_dual_flat
		if p.has("mark_sec") and m.get("shield_hit", false):
			_mark_for_death(s, t, p, k.sim.elapsed)
		if p.has("max_hp_down") and not t.skill_memory.has("eroded"):
			t.skill_memory.eroded = true
			for layer in EveCombatCore.LAYERS:
				t.max_hp[layer] *= 1.-p.max_hp_down
				t.hp[layer] = minf(t.hp[layer],t.max_hp[layer])
		if not basic: continue
		if p.has("stun_every"):
			var counts: Dictionary = m.get_or_add("stun_counts",{})
			counts[t.id] = counts.get(t.id,0)+1
			if counts[t.id]%p.stun_every == 0: k._effect(c,t,"stun",p.stun)
		if p.has("basic_hp_steal"):
			var value: float = t.total_max_hp()*p.basic_hp_steal*(p.melee_mult if s.range_cells<=1 else 1.)
			_queue(k,s,t,value)
			k._heal_total(c,s,value)
		if p.has("armor_flat_reduce") and t.total_hp() > 0. and not t.skill_memory.has("debuff_immune"):
			var removed := minf(t.hp.armor, p.armor_flat_reduce)
			if removed > 0.:
				t.hp.armor -= removed
				t.skill_memory.get_or_add("armor_strips", []).append({"until":k.sim.elapsed + p.duration, "amount":removed})
			if t.hp.armor <= 0. and m.get("armor_was_up", removed > 0.) and not t.skill_memory.has("armor_broken"):
				t.skill_memory.armor_broken = true
				_queue(k, s, t, t.total_max_hp() * p.armor_break_hp, "armor_break")
		if p.has("slow") and not t.skill_memory.has("slow_immune"):
			var stacks := mini(p.stacks,t.skill_effects.get("move_slow",{}).get("stacks",0)+1)
			k._effect(c,t,"move_slow",p.duration,p.slow*stacks)
			if t.skill_effects.get("move_slow", {}).get("serial") != c.serial: continue
			t.skill_effects.move_slow.stacks = stacks
			if stacks==p.stacks and k.sim.elapsed>=t.skill_memory.get("slow_ready",0.):
				k._effect(c,t,"vulnerable",p.duration,p.vulnerability)
				t.skill_memory.slow_ready = k.sim.elapsed+p.cooldown
	if leech > 0.: k._heal_total(c,s,applied*leech)


static func _mark_for_death(s: EveShip, t: EveShip, p: Dictionary, now: float) -> void:
	t.skill_memory.death_mark = {"id":s.id, "until":now + p.mark_sec, "ratio":p.death_shield_ratio}


static func on_kill(k: Variant, s: EveShip, t: EveShip, basic: bool) -> void:
	var m := s.skill_memory
	var skill_kill := not basic and not m.has("secondary_hit")
	for p: Dictionary in m.get("equipment", []):
		if p.has("warp_on_kill"): _warp(k, s, p)
		if p.has("mark_sec") and skill_kill and not m.get("shield_hit", false):
			_mark_for_death(s, t, p, k.sim.elapsed)


static func restore_armor(t: EveShip, now: float) -> void:
	if not t.skill_memory.has("armor_strips"): return
	var strips: Array = t.skill_memory.armor_strips
	while not strips.is_empty() and strips.front().until <= now + .000001:
		t.hp.armor = minf(t.max_hp.armor, t.hp.armor + strips.pop_front().amount)
	if strips.is_empty(): t.skill_memory.erase("armor_strips")


static func received(k, s: EveShip, t: EveShip, applied: float, basic: bool) -> void:
	var m := t.skill_memory
	var c: Dictionary = k._proc(t)
	for p in m.equipment:
		if p.has("fatal_cloak_sec") and t.total_hp() <= 0. and not m.has("cloaked"):
			m.cloaked = true
			t.hp[&"hull" if t.max_hp.get(&"hull",0.) > 0. else &"armor"] = 1.
			k._effect(c,t,"untargetable",p.fatal_cloak_sec)
		if applied <= 0.: continue
		if p.has("reflect_true") and not m.has("reflecting"):
			_queue(k,t,s,applied*p.reflect_true,"reflect")
		if p.has("retaliate_slow") and basic:
			k._effect(c,s,"slow",p.duration,p.retaliate_slow)
			var hits: Dictionary = m.get_or_add("retaliate",{})
			hits[s.id] = hits.get(s.id,0)+1
			if hits[s.id]%p.stun_every_received == 0: k._effect(c,s,"stun",p.stun*(p.melee_mult if s.range_cells<=1 else 1.))
		if p.has("crit_per_hit"):
			m.mods.crit_rate += p.crit_per_hit
			_check_reactor_speed(t, p)
		if p.has("cap_on_hit") and m.get("battery",0) < p.cap_limit:
			m.battery = m.get("battery",0)+p.cap_on_hit
			k._charge(c,t,p.cap_on_hit)
			if m.battery >= p.cap_limit and t.total_hp()>0.: k._heal_total(c,t,p.heal_at_limit*t.total_max_hp())
		if p.has("hit_aura_heal") and k.sim.elapsed >= m.get("repair_ready",0.) and t.total_hp()>0.:
			for ally in _near(k,t,true): k._heal_total(c,ally,p.hit_aura_heal*ally.total_max_hp())
			m.repair_ready = k.sim.elapsed+p.cooldown
		if p.has("break_stun") and t.hp.shield<=0. and m.get("old_shield",0.)>0.:
			for enemy in _near(k,t,false): k._effect(c,enemy,"stun",p.break_stun*(p.breaker_mult if enemy==s else 1))
	m.old_shield = t.hp.shield


static func death(k, t: EveShip) -> void:
	var m := t.skill_memory
	if m.has("death_mark") and m.death_mark.until >= k.sim.elapsed:
		var src: EveShip = k.sim._ship_by_id.get(m.death_mark.id)
		if src:
			for enemy in k.aim.around(src,t.body.position,CELL):
				if enemy!=t: _queue(k,src,enemy,k._power(src,false)*m.death_mark.ratio,"death")
	for p in m.get("equipment",[]):
		if p.has("death_target_armor"):
			for enemy in _near(k,t,false): _queue(k,t,enemy,enemy.max_hp.armor*p.death_target_armor,"detonation")
		if p.has("death_level_share"):
			var pool := _links(k,t)
			pool.erase(t)
			for ally in pool: Adapter.apply_mid_combat_temp_level(ally,floori(k._sc_level(t)*p.death_level_share/pool.size()))


## Summons use independent combat bodies and IDs, without a persistent card,
## draft listeners or a second active skill. They share the simulator clock.
static func summon(k, s: EveShip, level: int, at: Vector3, params := {}) -> EveShip:
	var unit := Adapter.build_fleet([{"id":s.ship_key,"level":1,"temp_level":level}],s.team)[0]
	unit.remove_meta(&"sc_card_ref")
	unit.set_meta(&"sc_summon",true)
	unit.id = 105 + k.sim.ships.size()
	while k.sim._ship_by_id.has(unit.id): unit.id += 1
	unit.body.position = at
	unit.body.previous_position = at
	unit.body.aim_dir = s.body.aim_dir
	unit.skill_memory.mods = {"damage":float(params.get("outgoing",1.))-1.}
	unit.skill_memory.equipment = [params] if params.has("clone_chance") else []
	unit.skill_memory.timers = {}
	unit.skill_memory.silenced = true
	unit.skill_cap_max = 0.
	unit.incoming_mult = params.get("incoming",1.)
	unit.is_ew = false
	unit.logistics_repair = 0.
	unit.logistics_repair_secondary = 0.
	if params.has("duration"): unit.skill_memory.expires = k.sim.elapsed+params.duration
	k.sim.ships.append(unit)
	k.sim._ship_by_id[unit.id] = unit
	k.sim._stations[unit.id] = at
	return unit
