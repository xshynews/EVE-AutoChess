extends RefCounted

## All geometry is in simulation metres, independent of camera and model scale.
const CELL := EveShipDatabase.CELL_METERS
var ships: Array[EveShip]
var rng: RandomNumberGenerator


func _init(fleet: Array[EveShip], random: RandomNumberGenerator) -> void:
	ships = fleet
	rng = random


static func valid(s: EveShip) -> bool:
	return s != null and s.alive and not s.skill_effects.has("untargetable")


static func reach(s: EveShip, rule: Dictionary) -> float:
	if rule.has("reach"):
		return INF if rule.reach < 0 else CELL * float(rule.reach)
	return s.optimal_range + s.falloff


func around(s: EveShip, center: Vector3, distance := INF, friendly := false) -> Array:
	var list := []
	for other in ships:
		if (s.team == other.team) == friendly and valid(other) and center.distance_to(other.body.position) <= distance:
			list.append(other)
	return list


func nearest(s: EveShip, center: Vector3, distance := INF, friendly := false, far := false, skip: EveShip = null) -> EveShip:
	var best: EveShip
	var score := -INF
	for other: EveShip in around(s, center, distance, friendly):
		if other == skip:
			continue
		var value := center.distance_squared_to(other.body.position) * (1 if far else -1)
		if value > score:
			score = value
			best = other
	return best


func allies(s: EveShip, layer: String, limit: int, damaged := false) -> Array:
	var list := around(s, s.body.position, INF, true)
	if damaged:
		list = list.filter(func(a): return a.hp[layer] < a.max_hp[layer])
	list.sort_custom(func(a, b): return a.hp[layer] < b.hp[layer])
	return list.slice(0, limit)


func line(s: EveShip, a: Vector3, b: Vector3) -> Array:
	var list := []
	for other: EveShip in around(s, a):
		var p := other.body.position
		var contact := Geometry3D.get_closest_point_to_segment(p, a, b)
		if p.distance_to(contact) <= CELL * .5:
			list.append(other)
	list.sort_custom(func(x,y): return a.distance_squared_to(x.body.position) < a.distance_squared_to(y.body.position))
	return list


func cluster(s: EveShip, candidates: Array, radius: float, skip: EveShip = null) -> EveShip:
	var best: EveShip
	var score := -1
	for other: EveShip in candidates:
		if other == skip:
			continue
		var n := around(s, other.body.position, radius).size()
		if n > score:
			score = n
			best = other
	return best


func thrasher_line(s: EveShip, distance: float) -> Array:
	var origin := s.body.position
	var candidates := around(s, origin, distance)
	var ships_only := candidates.filter(func(t: EveShip) -> bool: return not t.has_meta(&"sc_summon"))
	if not ships_only.is_empty(): candidates = ships_only
	var farthest: EveShip
	var best := -1.
	for t: EveShip in candidates:
		var d := origin.distance_squared_to(t.body.position)
		if d > best:
			farthest = t
			best = d
	# Summons can still intercept a shot aimed at a ship.
	return line(s, origin, farthest.body.position) if farthest else []


func select(s: EveShip, r: Dictionary, current: EveShip) -> Array:
	var origin := s.body.position
	var distance := reach(s, r)
	var candidates := around(s, origin, distance)
	var mode: String = r.get("pick", "current")
	match mode:
		"shield", "armor":
			return allies(s, mode, r.get("links", 1), s.ship_key == &"bantam")
		"highest":
			var team := around(s, origin, INF, true)
			if s.has_meta(&"sc_v21"):
				# The adapter updates starchess_level after every temporary level change.
				team.sort_custom(func(a: EveShip, b: EveShip) -> bool:
					return int(a.get_meta(&"starchess_level", 1)) > int(b.get_meta(&"starchess_level", 1)))
				return team.slice(0, r.get("drones", 1))
			team.sort_custom(func(a,b): return a.star > b.star)
			return team.slice(0, 1)
		"fleet":
			return around(s, origin, r.radius * CELL, true)
		"self_damage":
			return [s] if s.total_hp() < s.total_max_hp() else []
	if candidates.is_empty():
		return []
	match mode:
		"all":
			return candidates
		"cluster":
			var center := cluster(s, candidates, r.radius * CELL)
			var group := around(s, center.body.position, r.radius * CELL)
			group.erase(center)
			group.push_front(center)
			return group
		"random":
			var result := []
			for i in int(r.get("drones", 1)):
				result.append(candidates[rng.randi_range(0, candidates.size()-1)])
			return result
		"line":
			var best := []
			for target: EveShip in candidates:
				var ray := line(s, origin, origin + origin.direction_to(target.body.position) * distance)
				if ray.size() > best.size():
					best = ray
					best.erase(target)
					best.push_front(target)
			return best
		"weak":
			candidates.sort_custom(func(a,b): return a.total_hp() < b.total_hp())
			return [candidates[0]]
		"near", "far":
			if s.ship_key == &"thrasher":
				var path := thrasher_line(s, distance)
				return path if r.has("decay") else path.slice(0,1)
			var chosen := nearest(s, origin, distance, false, mode == "far")
			if s.ship_key == &"hurricane":
				return line(s, origin, chosen.body.position)
			return [chosen]
	if not current in candidates:
		return []
	if r.has("cone"):
		var axis := origin.direction_to(current.body.position)
		var result := [current]
		for other: EveShip in candidates:
			if other != current and axis.angle_to(origin.direction_to(other.body.position)) <= deg_to_rad(r.cone * .5):
				result.append(other)
		return result
	return [current]
