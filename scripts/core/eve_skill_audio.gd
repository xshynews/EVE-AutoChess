extends Node

## Presentation clock only. Call advance once per frame after submitting all casts.
## Keys are (ship instance, cast serial), independent of simulator RNG and player order.
signal duck_changed(weapon_db: float, music_db: float)

const ROOT := "res://assets/audio/skills/"
const PAN_BUSES := [&"Skill_L2", &"Skill_L1", &"Skill_C", &"Skill_R1", &"Skill_R2"]
const IMPACT := [6, 7, 8, 10, 11, 12, 13, 14, 15, 16, 18]
const TARGET := [1, 11, 12, 13, 14, 16, 18, 23]
const MAIN_END := 12
const HIT_END := 19
const SUB := 23
const CAPACITY := 24
const Weapons := preload("res://scripts/core/eve_weapon_audio.gd")
const Teamfight := preload("res://scripts/core/eve_teamfight_mix.gd")
const CUES := ROOT + "v4/cues.json"
const ROUND_TRACKS := ["rack", "launch", "shot", "dive", "impact", "eject", "jump"]
const ROUND_GROUPS := {
	"rokh": ["rack", "launch", "impact", "repair"],
	"typhoon": ["jump", "impact", "repair", "return"],
	"corax": ["rack", "launch", "shield", "impact"],
	"talwar": ["launch", "block"],
	"catalyst": ["deploy", "land", "impact"],
}
const COUNTS := {"requested": 0, "played": 0, "merged": 0, "throttled": 0, "late": 0,
	"stolen": 0, "full": 0, "missing": 0, "muted": 0, "cancelled": 0, "protected_loss": 0,
	"focus": 0, "focus_merged": 0, "peak": 0, "sub": 0}

var enabled := true
var use_v4 := true
var gain_db := 0.0
var cues: Dictionary = {}
var routes := PAN_BUSES.duplicate()
var panning := true
var ducking := true
var sub_enabled := true
var replay_seed := 5152
var project_ship: Callable  # Live board projection. Preview uses normalized positions.
var catalog: Dictionary = {}
var stats := COUNTS.duplicate()
var trace_enabled := false
var trace: Array[Dictionary] = []
var voices: Array[AudioStreamPlayer] = []
var _slots: Array[Dictionary] = []
var _active := {}
# Only authored manifest/cue paths enter this cache. Keep misses as well as WAVs
# across scheduler lifetimes. The local lookup also supports audition overrides.
static var _shared_clips: Dictionary[String, AudioStreamWAV] = {}
static var _pending_clips: Dictionary[String, String] = {}
var _clips: Dictionary[String, AudioStreamWAV] = {}
var _prefetched: Dictionary[String, bool] = {}
var _casts: Dictionary = {}
var _recent: Array[Dictionary] = []
var _ducks: Dictionary = {}
var _time := 0.0
var _wall := 0.0
var _rate := 1.0
var _duck := Vector2.ZERO
var mix: Teamfight
var support_duck_db := 0.
var _deep_start := -1.0
var _recover_until := 0.0
var _boom_until := 0.0
var _foreground_until := 0.0
var _foreground_count := 0
var _rng := RandomNumberGenerator.new()


static func _bus(label: StringName, parent: StringName) -> int:
	var idx := AudioServer.get_bus_index(label)
	if idx < 0:
		AudioServer.add_bus()
		idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, label)
		AudioServer.set_bus_send(idx, parent)
	return idx


static func ensure_routes() -> void:
	_bus(&"SFX", &"Master")
	_bus(&"Weapon", &"SFX")
	var skill := _bus(&"Skill", &"SFX")
	AudioServer.set_bus_volume_db(skill, -6.0)
	if AudioServer.get_bus_effect_count(skill) == 0:
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = -1.5
		AudioServer.add_bus_effect(skill, limiter)
	_pan_routes(PAN_BUSES, &"Skill")


static func _pan_routes(names: Array, parent: StringName) -> void:
	for i in names.size():
		var idx := _bus(names[i], parent)
		if i != 2 and AudioServer.get_bus_effect_count(idx) == 0:
			var effect := AudioEffectPanner.new()
			effect.pan = (i - 2) * .175
			AudioServer.add_bus_effect(idx, effect)


func begin_teamfight(live: Teamfight) -> void:
	stop_all()
	mix = live
	# Child buses send to an earlier parent. The original full-band panners
	# remain available for flagship cues and unmodified solo audition.
	for pair in [[Teamfight.WEAPON, Teamfight.ENEMY_WEAPON, &"Weapon"],
			[Teamfight.SUPPORT, Teamfight.ENEMY_SUPPORT, &"Skill"]]:
		var bed := _bus(pair[0], pair[2])
		if AudioServer.get_bus_effect_count(bed) == 0:
			var hp := AudioEffectHighPassFilter.new()
			hp.cutoff_hz = 180.
			AudioServer.add_bus_effect(bed, hp)
			if pair[0] == Teamfight.WEAPON:
				# Leave room for the unfiltered edge of a skill onset.
				AudioServer.set_bus_volume_db(bed, -3.)
				var soft := AudioEffectLowPassFilter.new()
				soft.cutoff_hz = 11000.
				AudioServer.add_bus_effect(bed, soft)
		var distant := _bus(pair[1], pair[0])
		if AudioServer.get_bus_effect_count(distant) == 0:
			var lp := AudioEffectLowPassFilter.new()
			lp.cutoff_hz = 6500.
			AudioServer.add_bus_effect(distant, lp)
	for label in PAN_BUSES:
		mix.ally_pan.append(StringName("Ally_" + String(label)))
		mix.enemy_pan.append(StringName("Enemy_" + String(label)))
	_pan_routes(mix.ally_pan, Teamfight.SUPPORT)
	_pan_routes(mix.enemy_pan, Teamfight.ENEMY_SUPPORT)


func route_preview(parent: StringName) -> void:
	routes = PAN_BUSES.map(func(label): return StringName(String(parent) + "_" + String(label)))
	_pan_routes(routes, parent)


static func screen_u(camera: Camera3D, at: Vector3) -> float:
	if not is_instance_valid(camera) or not camera.is_inside_tree() or not at.is_finite():
		return .5
	var rect := camera.get_viewport().get_visible_rect()
	if rect.size.x <= 0 or camera.is_position_behind(at):
		return .5
	return clampf((camera.unproject_position(at).x - rect.position.x) / rect.size.x, 0, 1)


func _ready() -> void:
	ensure_routes()
	if FileAccess.file_exists(ROOT + "manifest.json"):
		var data = JSON.parse_string(FileAccess.get_file_as_string(ROOT + "manifest.json"))
		if data is Dictionary:
			catalog = data
	if FileAccess.file_exists(CUES):
		cues = JSON.parse_string(FileAccess.get_file_as_string(CUES))
	for i in CAPACITY:
		_new_voice()


func _clip(file: String, queue_only := false) -> AudioStreamWAV:
	if _clips.has(file):
		return _clips[file]
	var path := file if file.begins_with("res://") else ROOT + file
	if not _shared_clips.has(path):
		var stream: AudioStreamWAV = null
		if _pending_clips.has(path):
			if queue_only:
				return null
			stream = ResourceLoader.load_threaded_get(path) as AudioStreamWAV
			_pending_clips.erase(path)
		elif ResourceLoader.exists(path):
			if queue_only and ResourceLoader.load_threaded_request(path, "AudioStreamWAV") == OK:
				_pending_clips[path] = file
				return null
			stream = load(path) as AudioStreamWAV
		_shared_clips[path] = stream
		if stream == null:
			push_warning("Missing skill sound: " + file)
	_clips[file] = _shared_clips[path]
	return _clips[file]


func _cue_files(ship: String) -> PackedStringArray:
	var files := PackedStringArray()
	for track: Dictionary in cues[ship].tracks.values():
		for take: Dictionary in track.takes:
			files.append(take.file)
		if track.has("final"):
			files.append(track.final.file)
		for detail: Dictionary in track.get("details", {}).values():
			files.append(detail.file)
	return files


# Overlap first-use WAV loading with synchronous 3D placement. Drain every
# accepted request, even when another take in the same track was missing.
func prefetch(ship: String) -> void:
	if not use_v4:
		prepare(ship)
	elif not _prefetched.has(ship) and cues.has(ship) and catalog.get("ships", {}).has(ship):
		for file in _cue_files(ship):
			_clip(file, true)
		_prefetched[ship] = true


func finish_prefetch() -> void:
	for file: String in _pending_clips.values():
		_clip(file)


func _new_voice() -> int:
	var player := AudioStreamPlayer.new()
	player.name = "Skill%d" % voices.size()
	add_child(player)
	voices.append(player)
	_slots.append({})
	return voices.size() - 1


func prepare(ship: String) -> bool:
	if not catalog.get("ships", {}).has(ship):
		return false
	if use_v4:
		if not cues.has(ship):
			return false
		for file in _cue_files(ship):
			if _clip(file) == null:
				return false
		return true
	var ok := true
	for tr in catalog.ships[ship].tracks:
		for file in catalog.sources[tr.source].clips.values():
			if _clip(file) == null:
				ok = false
	if ship == "abaddon" and _clip(catalog.sub) == null:
		ok = false
	return ok


func _sample(tr: Dictionary, mode: String) -> AudioStreamWAV:
	var clips: Dictionary = catalog.sources[tr.source].clips
	var sample := _clip(clips.get(mode, clips.main))
	return sample if sample != null else _clip(clips.main)


## Live casts use the V4 manual path. Only authored preparation / mechanical
## accents are clocked here. No preview impacts, fake incoming fire or default
## recipient count can leak into the simulation's contact stream.
const LIVE_ACCENTS := ["rack","aim","portal","weld","charge","boost","land","deploy","lock","mark"]


func on_battle_event(e: Dictionary) -> void:
	if bool(e.get("extend", false)): return
	var id := Vector2i(e.source_id,e.serial)
	if e.kind == "start":
		if not begin_cast(e.ship,id.x,id.y,.5,.5,e.target_id,{"targets":e.targets.size()},true):
			return
		var cast: Dictionary = _casts[id]
		if mix and ducking:
			_live_focus(cast)
		cast.accents = []
		cast.duration = e.get("duration", 0.)
		cast.events = {}
		cast.recipients = e.targets
		var bank: Dictionary = cues[e.ship].tracks
		for key in bank:
			var tr: Dictionary = bank[key]
			if tr.side != "phase" and not key in LIVE_ACCENTS:
				continue
			# A re-lock or a retarget is supplied by the real shot.
			if key in ["aim","lock"] and e.ship in ["thorax","maelstrom"]:
				continue
			var n: int = tr.times_ms.size()
			if tr.has("targets") and e.ship != "rokh":
				n = mini(n,e.targets.size())
			for i in n:
				cast.accents.append({"at":float(tr.times_ms[i])*.001,"key":key,"index":i,"count":n})
		cast.accents.sort_custom(func(a,b): return a.at > b.at)
		_live_accents(cast, 0.)
		return
	if not _casts.has(id): return
	var c: Dictionary = _casts[id]
	if e.kind == "cancel":
		cancel_cast(id.x,id.y)
		return
	_live_accents(c, e.elapsed)
	if e.kind == "end":
		# Live.draw_at keeps the authored release after a normal completion.
		# A truncated cast has no release. Never pre-schedule recipient hits.
		if e.elapsed >= c.duration - .06 and e.ship not in ["inquisitor", "raven", "tristan", "stabber"]:
			if e.ship == "typhoon":
				# The arc retraces only confirmed contacts, once the chain ends.
				var hits := int(c.events.get("impact", 0))
				var returns: Array = cues.typhoon.tracks["return"].times_ms
				var gap := float(returns[1] - returns[0]) * .001
				var lag := float(returns[0] - cues.typhoon.tracks.impact.times_ms.back()) * .001
				for j in hits:
					c.accents.append({"at":e.elapsed + lag + gap*j, "key":"return",
						"index":j, "count":hits, "tail":true})
				c.accents.sort_custom(func(a,b): return a.at > b.at)
			while not c.accents.is_empty():
				var a: Dictionary = c.accents.pop_back()
				if a.get("tail", false) or cues[c.ship].tracks[a.key].side == "phase":
					c.points.append(_point(c, a.key, a.at, a.index, a.count, false, c.target_id))
		c.erase("accents")
		end_cast(id.x,id.y)
		return
	var tracks: Dictionary = cues[e.ship].tracks
	var key: String = e.kind
	var count := int(e.get("count",-1))
	match key:
		"drone":
			# Dominix summons one drone. Its visual gun bursts don't deal
			# separate damage, so only the muzzle track follows this clock.
			if e.ship == "dominix":
				var fire: Array = tracks.shot.times_ms
				for j in fire.size():
					c.accents.append({"at":float(fire[j])*.001, "key":"shot",
						"index":j, "count":fire.size(), "tail":true})
				c.accents.sort_custom(func(a,b): return a.at > b.at)
			return
		"shot":
			if e.ship == "thorax" and c.get("aim_id",-1) != e.target_id:
				trigger_event(id.x,id.y,"aim",0,1,false,e.target_id)
				c.aim_id = e.target_id
			if e.ship == "ferox" and e.index == 0: return
			if e.ship == "maelstrom":
				trigger_event(id.x,id.y,"lock",e.index,count,false,e.target_id)
				key = "dive"
			if tracks.has("launch"): key = "launch"
			elif tracks.has("jump"): key = "jump"
			if e.ship == "stabber": trigger_event(id.x,id.y,"eject",e.index)
		"impact", "detonate":
			key = "impact"
			if e.ship in ["drake","maller"]: key = "pulse"
			if e.ship == "corax": trigger_event(id.x,id.y,"shield",e.index,count,false,e.target_id)
			if e.ship == "vexor": count *= 3
			if e.ship == "brutix" and e.elapsed >= float(tracks.heavy.times_ms[0]) * .001:
				key = "heavy"
			if e.ship == "abaddon": trigger_event(id.x,id.y,"shard",c.events.get("impact",0),count,false,e.target_id)
			if e.ship in ["slasher","talwar","maller","osprey"]:
				count = -1
		"status":
			if e.effect != "stun": return
			key = "stun"
		"block":
			if tracks.has("incoming"): trigger_event(id.x,id.y,"incoming",0,-1,false,e.target_id)
			if e.ship == "tristan": key = "impact"
		"barrier":
			key = "repair" if e.ship == "myrmidon" else "shield"
		"charge":
			if e.amount >= 0: return
			key = "drain"
		"repair":
			if tracks.has("recharge"): key = "recharge"
		"field":
			if e.get("existing",false): return
			key = "pillar"
		"burn": key = "burn"
		"link": key = "link"
		_: return
	if not tracks.has(key): return
	var i := int(c.events.get(key,0))
	c.events[key] = i+1
	if i >= count: count = -1
	trigger_event(id.x,id.y,key,i,count,false,e.target_id)


func _live_accents(c: Dictionary, age: float) -> void:
	while not c.accents.is_empty() and c.accents.back().at <= age + .000001:
		var p: Dictionary = c.accents.pop_back()
		var recipient: int = c.recipients[p.index % c.recipients.size()]
		trigger_event(c.id.x,c.id.y,p.key,p.index,p.count,false,recipient)


## The start signal has one target ID. Living recipients bound the default
## preview only on distinct-target tracks. A salvo against one hull can still
## release every round. A resolver with actual contacts can use trigger_event.
func begin_battle_cast(source: EveShip, serial: int, target_id: int, ships: Array) -> bool:
	var key := String(source.ship_key)
	var counts := {}
	if not ships.is_empty() and cues.has(key):
		var tracks: Dictionary = cues[key].tracks
		if tracks.values().any(func(tr): return tr.has("targets")):
			var friendly := key in ["exequror", "augoror", "myrmidon"]
			var available := 0
			for ship in ships:
				if ship.alive and ship.id != source.id and (ship.team == source.team) == friendly:
					available += 1
			counts.targets = available
	return begin_cast(key, source.id, serial, .5, .5, target_id, counts)


## Default counts follow the preview. "targets" limits distinct recipients per
## wave. "rounds" links projectile tracks. An event key overrides just that track
## (e.g. {"rounds": 3, "impact": 2}). Manual casts have no automatic cues.
func begin_cast(ship: String, source: int, serial: int, origin_u := .5, target_u := .5,
		target_id := -1, counts: Dictionary = {}, manual := false) -> bool:
	var id := Vector2i(source, serial)
	if not enabled or _casts.has(id) or (manual and not use_v4):
		return false
	if not catalog.get("ships", {}).has(ship) or (use_v4 and not prepare(ship)):
		stats.missing += 1
		return false
	var data: Dictionary = catalog.ships[ship]
	var c := {"id": id, "ship": ship, "data": data, "start": _time, "next": 0,
		"v4": use_v4, "manual": manual, "points": [] if use_v4 else data.points, "draws": {},
		"origin": origin_u, "target": target_u, "target_id": target_id, "notified": false}
	if use_v4 and not manual:
		_schedule(c, counts)
	_casts[id] = c
	return true


func _point(c: Dictionary, key: String, at: float, index: int, count: int,
		is_final: bool, target_id: int) -> Dictionary:
	var tr: Dictionary = cues[c.ship].tracks[key]
	var last := is_final or (count > 0 and index == count - 1)
	if not c.manual and count == 1 and tr.times_ms.size() == 1:
		last = false  # A unique phase has no accent in the reference mix.
	var focus: String = tr.get("focus", "")
	var accent := (focus == "first" and index == 0) or (focus == "last" and last)
	return {"t": at, "event": key, "hit": index, "count": count, "final": last,
		"target_id": target_id, "priority": 6 - int(c.data.cost) if accent else 3}


func _schedule(c: Dictionary, counts: Dictionary) -> void:
	var tracks: Dictionary = cues[c.ship].tracks
	var linked: Array = ROUND_GROUPS.get(c.ship, ROUND_TRACKS)
	for key: String in tracks:
		var tr: Dictionary = tracks[key]
		var times: Array = tr.times_ms
		var n := times.size()
		if counts.has("rounds") and key in linked:
			n = int(counts.rounds)
			if c.ship == "ferox" and key == "jump":
				n -= 1  # The initial contact precedes the first jump.
		if c.ship == "rokh" and key == "repair":
			n = int(counts.get("impact", n))
		n = int(counts.get(key, n))
		if tr.has("targets") and counts.has("targets") and times.size() == int(tr.targets):
			n = mini(n, int(counts.targets))
		elif tr.has("targets") and counts.has("targets"):
			# Keep each recipient's original time in every wave, even when
			# several rail paths interleave or two targets land on one frame.
			var selected := []
			for j in times.size():
				var recipient := int(tr.recipients[j]) if tr.has("recipients") else j % int(tr.targets)
				if recipient < int(counts.targets):
					selected.append(times[j])
			times = selected
			n = mini(n, times.size())
		if n <= 0:
			continue
		var stride := float(times[-1]) - float(times[-2]) if times.size() > 1 else 0.0
		for i in n:
			var ms := float(times[i]) if i < times.size() else float(times[-1]) + stride * (1+i-times.size())
			c.points.append(_point(c, key, ms * .001, i, n, false, c.target_id))
	c.points.sort_custom(func(a, b): return a.t < b.t)
	# A continuous transformation has just one cue at t=0. Its preview
	# remains cancellable through the full phase, including on replay.
	if c.points.size() == 1 and tracks[c.points[0].event].side == "phase":
		c.phase_end = c.start + float(cues[c.ship].duration_ms)*.001


## Use manual=true for resolved events. Queue only real occurrences. The next
## advance() applies pause/mute and starts even simultaneous hits independently.
func trigger_event(source: int, serial: int, event: String, index := 0, count := -1,
		is_final := false, target_id := -1) -> bool:
	var c: Dictionary = _casts.get(Vector2i(source, serial), {})
	if not c.get("manual", false) or not cues[c.ship].tracks.has(event):
		return false
	if index < 0 or (count >= 0 and index >= count):
		return false
	c.points.append(_point(c, event, _time - c.start, index, count, is_final,
		c.target_id if target_id < 0 else target_id))
	return true


## Drain any queued events and let their voices ring out.
func end_cast(source: int, serial: int) -> void:
	var c: Dictionary = _casts.get(Vector2i(source, serial), {})
	if not c.is_empty():
		c.manual = false


func update_position(source: int, serial: int, origin_u: float, target_u: float) -> void:
	var c: Dictionary = _casts.get(Vector2i(source, serial), {})
	if not c.is_empty():
		c.origin = origin_u
		c.target = target_u


func cancel_cast(source: int, serial: int) -> void:
	var id := Vector2i(source, serial)
	if _casts.has(id):
		var c: Dictionary = _casts[id]
		stats.cancelled += c.points.size() - c.next
		_casts.erase(id)
	# Stop sustained cast phases. Already fired transients finish naturally.
	for i in _active.keys():
		if _slots[i].get("id") == id and _slots[i].get("phase", true):
			_release(i)
	_recent = _recent.filter(func(item): return item.id != id)
	_ducks.erase(id)
	_mix_ducks()


func notify_boom() -> void:
	_boom_until = _wall + .14
	_release(SUB)


func play_destruction(voice: AudioStreamPlayer, sample: AudioStream, pitch: float) -> void:
	# Keep the final kill ringing through the round-end clear of skill phases.
	# Two simultaneous blasts share the same six places as the skill players.
	if mix.boom_count() >= 2:
		mix.booms.pop_front().stop()
	_make_room(0, true)
	voice.stream = sample
	voice.volume_db = -3.
	voice.pitch_scale = pitch
	voice.play()
	mix.booms.append(voice)
	mix.remember("boom", voice, {"db": voice.volume_db})
	stats.peak = maxi(stats.peak, _active.size() + mix.boom_count())


func _make_room(tier: int, accent: bool) -> bool:
	if _active.size() + mix.boom_count() < Teamfight.FOCUS_LIMIT:
		return true
	# Dictionary iteration retains admission order even when reusing a slot.
	var victim := -1
	for i in _active:
		var slot := _slots[i]
		if slot.tier < tier:
			continue
		# A rack, flyby or trailing shell must not cut off the authored
		# discharge within the same tier, even in a six-flagship volley.
		if slot.tier == tier and not accent and _wall < slot.protect_until:
			continue
		if victim < 0 or slot.tier > _slots[victim].tier:
			victim = i
	if victim < 0:
		return false
	# Stream playback stop ramps the old buffer to silence in AudioServer.
	# Reuse its slot immediately, without a seventh player or a late tween.
	_release(victim)
	stats.stolen += 1
	return true


func _release(i: int) -> void:
	if _slots[i].is_empty():
		return
	voices[i].stop()
	if mix:
		voices[i].playback_type = AudioServer.PLAYBACK_TYPE_DEFAULT
	voices[i].stream_paused = false
	voices[i].stream = null
	_slots[i] = {}
	_active.erase(i)


func _set_duck(value: Vector2) -> void:
	if value != _duck:
		_duck = value
		duck_changed.emit(value.x, value.y)


func clear_duck() -> void:
	_ducks.clear()
	support_duck_db = 0.
	_deep_start = -1.0
	_recover_until = 0.0
	_set_duck(Vector2.ZERO)


func _mix_ducks() -> void:
	var depth := Vector2.ZERO
	support_duck_db = 0.
	for id in _ducks.keys():
		var request: Dictionary = _ducks[id]
		var age := _wall - float(request.at)
		if age >= request.hold + .22:
			_ducks.erase(id)
			continue
		var strength := minf(smoothstep(-.035, -.01, age),
			1.0 - smoothstep(request.hold, request.hold + .22, age))
		var amount := Vector2(4, 3) if request.cost == 5 else Vector2(2, 1)
		if mix:
			amount = Vector2(9, 4) if request.cost == 5 else Vector2(7, 0)
			if request.cost == 5:
				support_duck_db = minf(support_duck_db, -5. * strength)
		depth = depth.max(amount * strength)
	if mix:
		_set_duck(-depth)
		return
	if depth.x >= 3.5 and _wall >= _recover_until:
		if _deep_start < 0:
			_deep_start = _wall
		elif _wall - _deep_start >= .35:
			_recover_until = _wall + .15
			_deep_start = -1
	else:
		_deep_start = -1
	if _wall < _recover_until:
		depth = depth.min(Vector2(2, 1))
	_set_duck(-depth)


func _request_focus(c: Dictionary, p: Dictionary, remaining: float) -> void:
	if c.notified or not ducking or remaining > .035 or remaining < -.12:
		return
	var cost := int(c.data.cost)
	if not (p.priority == 1 or (cost == 4 and p.priority == 2 and (c.v4 or int(p.event) in IMPACT))):
		return
	c.notified = true
	if c.v4 or _sample(c.data.tracks[p.track], p.variant) != null:
		# A continuous transformation can have its accent inside the recording.
		if c.v4:
			remaining += float(cues[c.ship].tracks[p.event].get("focus_ms", 0)) * .001 / _rate
		_ducks[c.id] = {"at": _wall + remaining, "cost": cost,
			"hold": .31 if c.ship == "megathron" else .12}


func _live_focus(c: Dictionary, hold := .18) -> void:
	# Refresh on real contacts. Concurrent casts request the maximum depth,
	# and a later shot cannot shorten a sustained flagship accent.
	var cost := int(c.data.cost)
	var until := _wall + maxf(hold, .36 if cost == 5 else .18)
	if _ducks.has(c.id):
		until = maxf(until, _ducks[c.id].at + _ducks[c.id].hold)
	_ducks[c.id] = {"at": _wall, "cost": cost, "hold": until - _wall}


func _release_finished(silent: bool) -> void:
	for i in _active.keys():
		var slot := _slots[i]
		# The mixer runs on a different clock. Never stop an audible tail
		# because the presentation advanced past a predicted duration.
		var finished: bool
		if slot.has("v4"):
			finished = not voices[i].stream_paused and not voices[i].playing
		else:
			finished = _time >= slot.end
		if silent or finished:
			_release(i)


func _update_voices(paused: bool) -> void:
	# Hits within a cast are already balanced together. Only independent
	# casts share headroom. A new hit never ducks an earlier one in its cast.
	var owners := {}
	for i in _active:
		var slot := _slots[i]
		if slot.has("v4"):
			owners[slot.id] = true
	var headroom := linear_to_db(1.0 / sqrt(float(owners.size()))) if owners.size() > 1 else 0.0
	for i in _active:
		var slot := _slots[i]
		var voice: AudioStreamPlayer = voices[i]
		if voice.stream_paused != paused:
			voice.stream_paused = paused
		var pitch := float(slot.pitch) * _rate
		if not is_equal_approx(voice.pitch_scale, pitch):
			voice.pitch_scale = pitch
		var trim := 0.0
		if slot.has("v4"):
			trim = headroom + gain_db
			if mix and slot.cost <= 3:
				trim += support_duck_db
		elif slot.priority >= 3:
			trim = _duck.x * (1.75 if slot.priority == 4 else 1.25)
		var level := float(slot.db) + trim
		if not is_equal_approx(voice.volume_db, level):
			voice.volume_db = level
	stats.peak = maxi(stats.peak, _active.size() + (mix.boom_count() if mix else 0))


func advance(delta: float, rate := 1.0, paused := false, silent := false) -> void:
	if not enabled or delta < 0:
		stop_all()
		return
	if paused or rate <= 0:
		_set_duck(Vector2.ZERO)
		support_duck_db = 0.
		_update_voices(true)
		return
	_rate = maxf(.05, rate)
	_time += delta * _rate
	_wall += delta
	if mix:
		mix.time += delta
	_release_finished(silent)
	var due: Array[Dictionary] = []
	for id in _casts.keys():
		var c: Dictionary = _casts[id]
		if c.has("accents"):
			_live_accents(c, _time - c.start)
		var points: Array = c.points
		while c.next < points.size():
			var p: Dictionary = points[c.next]
			var at := float(c.start) + float(p.t)
			if not silent and not mix:
				_request_focus(c, p, (at - _time) / _rate)
			if at > _time + .000001:
				break
			c.next += 1
			stats.requested += 1
			if silent:
				stats.muted += 1
			elif c.v4:
				_play_event(c, p, at)
			elif p.priority >= 3 and (_time - at) / _rate > .15:
				stats.late += 1
			else:
				due.append({"c": c, "p": p, "at": at})
		if c.next == points.size():
			if c.manual:
				points.clear()
				c.next = 0
			elif _time + .000001 >= c.get("phase_end",0.):
				_casts.erase(id)
	if silent or not ducking:
		clear_duck()
	else:
		_mix_ducks()
	while not _recent.is_empty() and _time - float(_recent.front().at) > .1 + delta * _rate:
		_recent.pop_front()
	due.sort_custom(_before)
	for item in due:
		_admit(item.c, item.p, item.at)
	_update_voices(false)


func _event_pan(c: Dictionary, p: Dictionary, tr: Dictionary) -> int:
	if not panning or tr.side == "phase":
		return 2
	var target: bool = tr.side == "target"
	var u := float(c.target if target else c.origin)
	if project_ship.is_valid():
		u = float(project_ship.call(p.target_id if target else c.id.x))
	var pan := clampi(roundi(4*u), 1, 3) if is_finite(u) else 2
	if p.event == "launch":
		pan += -1 if int(p.hit) % 2 == 0 else 1
	return pan


## Separate streams keep a missed hit from changing the next launch.
func _draw(c: Dictionary, event: String, size: int) -> Dictionary:
	if not c.draws.has(event):
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([replay_seed, c.id, c.ship, event])
		c.draws[event] = {"rng": rng, "pick": -1}
	var draw: Dictionary = c.draws[event]
	var last: int = draw.pick
	if size == 1:
		draw.pick = 0
	elif last < 0:
		draw.pick = draw.rng.randi_range(0, size - 1)
	else:
		draw.pick = (last + draw.rng.randi_range(1, size - 1)) % size
	return draw


# A recorded accent shares the event's voice, pan, pitch, cancellation and
# admission decision. Its mix level is independent of the random base take.
func _layer(base: AudioStreamWAV, detail: Dictionary, levels: Vector2) -> AudioStream:
	var pair := AudioStreamSynchronized.new()
	pair.stream_count = 2
	pair.set_sync_stream(0, base)
	pair.set_sync_stream(1, _clip(detail.file))
	pair.set_sync_stream_volume(0, levels.x)
	pair.set_sync_stream_volume(1, levels.y)
	return pair


func _play_event(c: Dictionary, p: Dictionary, at: float) -> void:
	var bank: Dictionary = cues[c.ship]
	var tr: Dictionary = bank.tracks[p.event]
	var index := int(p.hit)
	var final: bool = p.final
	var finish: bool = final and tr.has("final")
	var vary: bool = tr.side != "phase" and (tr.times_ms.size() > 1 or p.event == "launch" or p.count != 1)
	var draw := _draw(c, p.event, tr.takes.size()) if vary else {}
	var take: Dictionary = tr.final if finish else tr.takes[draw.get("pick", 0)]
	var file: String = take.file
	var sample: AudioStream = _clip(file)
	if sample == null:
		stats.missing += 1
		return
	var level := float(tr.end_db if finish else tr.level_db)
	level += float(bank.gain_db) + float(take.db)
	if final and not finish and tr.side != "phase":
		level += 1.2
	var sequence: int = index % tr.times_ms.size()
	if final and tr.times_ms.size() > 1 and (p.count > 1 or tr.has("final")):
		sequence = tr.times_ms.size() - 1
	if tr.has("offset_db"):
		level += float(tr.offset_db[sequence])
	var detail: Dictionary = tr.get("details", {}).get(str(sequence), {})
	if not detail.is_empty():
		var levels := Vector2(level, float(detail.db))
		level = maxf(levels.x, levels.y)
		sample = _layer(sample, detail, levels - Vector2.ONE * level)
	var pitch := 1.0
	if vary:
		pitch = draw.rng.randf_range(.98, 1.02)
		level += draw.rng.randf_range(-.6, .6)
	var pan := _event_pan(c, p, tr)
	var bus: StringName = routes[pan]
	var tier := 0
	var category := ""
	var cost := int(c.data.cost)
	var peak_time := 0.
	if mix:
		var enemy := mix.enemy(c.id.x)
		var drone: bool = c.ship in ["inquisitor", "algos", "vexor", "dominix", "armageddon"] \
				and p.event in ["shot", "impact"]
		tier = 4 if drone else mix.tier(c.id.x, cost)
		category = "drone_" + p.event if drone else "%s/%s/%s" % [c.ship, p.event, enemy]
		if mix.merge(category, .12 if drone else .10):
			stats.merged += 1
			return
		if not _make_room(tier, p.priority == 1):
			stats.full += 1
			return
		if enemy and tier != 0:
			level += Teamfight.ENEMY_DB
		if drone:
			bus = Teamfight.ENEMY_WEAPON if enemy else Teamfight.WEAPON
			level -= 12. # Includes the 6 dB trim normally provided by Skill.
		elif tier != 0:
			bus = mix.enemy_pan[pan] if enemy else mix.ally_pan[pan]
		peak_time = float(tr.get("focus_ms", 0)) * .001 / _rate
		if ducking and not drone:
			_live_focus(c, peak_time + .18)
	# Solo V4 grows to actual overlap. Only live admissions compete above.
	var i := 0
	while i < _slots.size() and (i == SUB or not _slots[i].is_empty()):
		i += 1
	if i == _slots.size():
		i = _new_voice()
	var voice: AudioStreamPlayer = voices[i]
	voice.bus = bus
	if mix:
		voice.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	voice.stream = sample
	voice.pitch_scale = pitch * _rate
	voice.volume_db = level + gain_db
	voice.play()
	_active[i] = true
	_slots[i] = {"id": c.id, "v4": true, "phase": tr.side == "phase", "priority": p.priority,
		"pitch": pitch, "db": level, "tier": tier, "cost": cost}
	if mix:
		_slots[i].protect_until = _wall + peak_time + .3 if p.priority == 1 else 0.
		mix.remember(category, voice, _slots[i])
	stats.played += 1
	stats.focus += int(p.priority == 1)
	if trace_enabled:
		trace.append({"id": c.id, "ship": c.ship, "event": p.event, "hit": index, "count": p.count,
			"final": final, "file": file, "slot": i, "pitch": pitch, "gain_db": level, "pan": pan,
			"priority": p.priority, "at": at, "delay": (_time - at) / _rate})


# V1 reference scheduler and its historical voice budget.
func _before(a: Dictionary, b: Dictionary) -> bool:
	if a.p.priority != b.p.priority:
		return a.p.priority < b.p.priority
	if a.c.data.cost != b.c.data.cost:
		return a.c.data.cost > b.c.data.cost
	if a.at != b.at:
		return a.at < b.at
	if a.c.id != b.c.id:
		return a.c.id < b.c.id
	if a.p.track != b.p.track:
		return a.p.track < b.p.track
	return a.p.hit < b.p.hit


func _pan(c: Dictionary, p: Dictionary) -> int:
	if not panning:
		return 2
	var target := int(p.event) in TARGET
	var u := float(c.target if target else c.origin)
	if project_ship.is_valid():
		u = float(project_ship.call(c.target_id if target else c.id.x))
	if not is_finite(u):
		return 2
	var band := clampi(roundi(4*u), 0, 4)
	if p.event == 20:
		band = clampi(band + (1 if int(p.hit)%2 else -1), 0, 4)
	if p.variant != "short" and int(p.event) in [2, 3, 4, 5, 9, 11, 12, 13, 15, 21, 22, 24]:
		band = clampi(band, 1, 3)
	return band


func _limited(c: Dictionary, p: Dictionary, at: float, pan: int, transient: bool) -> bool:
	var count := 0
	var same := 0
	var competition := false
	for old in _recent:
		var dt := absf(at - old.at)
		if dt < .1 and old.transient == transient and old.priority >= 3:
			count += 1
			competition = competition or old.id != c.id
		if old.event != p.event or old.pan != pan or dt >= .05:
			continue
		var identical: bool = dt < .00001 and old.source == c.data.tracks[p.track].source
		if p.priority <= 1 and (not identical or old.priority > p.priority):
			continue
		same += 1
		if identical or (old.id == c.id and dt < .035 - .000001) or same >= 2:
			stats.merged += 1
			if p.priority == 1:
				stats.focus_merged += 1
			if trace_enabled:
				trace.append({"id": c.id, "at": at, "represented_by": old.id, "event": p.event})
			return true
	if competition and p.priority == 4 and count >= (6 if transient else 2):
		stats.throttled += 1
		return true
	return false


func _choose(first: int, end: int, priority: int) -> int:
	var best := -1
	var score := -INF
	for i in range(first, end):
		var s := _slots[i]
		if s.is_empty():
			return i
		if s.has("v4") or s.priority < priority or (s.priority <= 1 and _wall < s.protect_until):
			continue
		var rank := float(s.priority)*1000 - float(s.db) - (float(s.end)-_time)*10
		if rank > score:
			best = i
			score = rank
	return best


func _admit(c: Dictionary, p: Dictionary, at: float) -> void:
	var tr: Dictionary = c.data.tracks[p.track]
	var pan := _pan(c, p)
	var transient := int(p.event) in IMPACT
	var priority := int(p.priority)
	if _limited(c, p, at, pan, transient):
		return
	var slot := -1
	if priority <= 2:
		slot = _choose(0, MAIN_END, priority)
	if slot == -1:
		slot = _choose(MAIN_END, HIT_END, priority) if transient else _choose(HIT_END, SUB, priority)
	if slot == -1:
		stats.full += 1
		if priority <= 1:
			stats.protected_loss += 1
		return
	var mode := String(p.variant)
	var level := float(tr.gain_db) + float(p.trim_db)
	if priority == 1:
		if _wall >= _foreground_until:
			_foreground_count = 0
			_foreground_until = _wall + .12
		_foreground_count += 1
		if _foreground_count > 2 or (_wall < _boom_until and transient):
			mode = "short"
			level -= 4
	var sample := _sample(tr, mode)
	if sample == null:
		stats.missing += 1
		return
	if priority == 1:
		stats.focus += 1
	_rng.seed = hash([replay_seed, c.id, p.track, p.hit])
	var jitter := float(tr.get("pitch_jitter", 0))
	var pitch := clampf(1 + float(tr.get("pitch_step", 0))*float(p.hit) +
		_rng.randf_range(-jitter, jitter), .5, 2)
	_start(slot, sample, c.id, PAN_BUSES[pan], level, pitch, priority)
	stats.played += 1
	_recent.append({"id": c.id, "event": p.event, "source": tr.source, "pan": pan, "at": at,
		"priority": priority, "transient": transient})
	if trace_enabled:
		trace.append({"id": c.id, "event": p.event, "at": at, "slot": slot, "pan": pan,
			"ship": c.ship, "track": p.track, "hit": p.hit, "variant": mode, "gain_db": level,
			"pitch": pitch, "priority": priority, "delay": (_time - at)/_rate})
	if sub_enabled and p.event == 18 and mode == "wide" and _wall >= _boom_until and _slots[SUB].is_empty():
		var layer := _clip(catalog.sub)
		if layer:
			_start(SUB, layer, c.id, &"Skill", level, pitch, priority)
			stats.sub += 1


func _start(i: int, sample: AudioStreamWAV, id: Vector2i, bus: StringName,
		level: float, pitch: float, priority: int, offset := 0.0) -> void:
	if not _slots[i].is_empty():
		stats.stolen += 1
		_release(i)
	var voice: AudioStreamPlayer = voices[i]
	voice.bus = bus
	voice.stream = sample
	voice.pitch_scale = pitch * _rate
	voice.volume_db = level + (_duck.x * (1.75 if priority == 4 else 1.25) if priority >= 3 else 0.0)
	voice.play(offset)
	_active[i] = true
	_slots[i] = {"id": id, "priority": priority, "pitch": pitch, "db": level,
		"end": _time + (sample.get_length()-offset)/pitch, "protect_until": _wall + .12}


func stop_all() -> void:
	_casts.clear()
	_recent.clear()
	clear_duck()
	_boom_until = 0
	_foreground_until = 0
	_time = 0
	_wall = 0
	for i in _active.keys():
		_release(i)


func reset_stats() -> void:
	stats = COUNTS.duplicate()
	trace.clear()
