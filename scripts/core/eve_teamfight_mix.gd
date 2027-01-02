extends RefCounted

## One mix per live encounter. All sources share presentation seconds, independent
## of simulation speed. A pause freezes the windows along with the voices.
const FOCUS_LIMIT := 6
const ENEMY_DB := -4.
const FIRE_LIMIT := 2
const WEAPON := &"CombatWeapon"
const ENEMY_WEAPON := &"CombatWeaponEnemy"
const SUPPORT := &"CombatSkill"
const ENEMY_SUPPORT := &"CombatSkillEnemy"

var time := 0.
var local_team := 0
var teams := {}
var booms: Array[AudioStreamPlayer] = []
var ally_pan: Array = []
var enemy_pan: Array = []
var _recent := {}
var _limiter := AudioEffectHardLimiter.new()
var _rumble := AudioEffectHighPassFilter.new()


func _init(ships: Array[EveShip], p_local_team := 0) -> void:
	local_team = p_local_team
	for ship in ships:
		teams[ship.id] = ship.team
	# Support is already high-passed at 180 Hz. Roll off just the deep
	# rumble of full-band flagship volleys before they hit the Skill limiter.
	_rumble.cutoff_hz = 75.
	_rumble.resonance = .707
	var bus := AudioServer.get_bus_index(&"Skill")
	if bus >= 0:
		AudioServer.add_bus_effect(bus, _rumble, 0)
	# Limit the final sum including music, UI and the full-band destruction bus.
	_limiter.ceiling_db = -1.5
	AudioServer.add_bus_effect(0, _limiter)


func close() -> void:
	var bus := AudioServer.get_bus_index(&"Skill")
	if bus >= 0:
		_remove_effect(bus, _rumble)
	_remove_effect(0, _limiter)


func _remove_effect(bus: int, effect: AudioEffect) -> void:
	if bus < 0: return
	for i in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, i) == effect:
			AudioServer.remove_bus_effect(bus, i)
			break


func enemy(source: int) -> bool:
	return teams.get(source, local_team) != local_team


func tier(source: int, cost: int) -> int:
	if cost == 5:
		return 0
	if enemy(source):
		return 2 if cost == 4 else 3
	return 1 if cost >= 3 else 2


## Entries are shared with their slots. Weight the first duplicate only and
## anchor the window to the onset so continuous bursts still have a pulse.
func merge(key: String, seconds: float) -> bool:
	var entry: Dictionary = _recent.get(key, {})
	if entry.is_empty() or time - float(entry.onset) >= seconds - .000001:
		return false
	if not entry.weighted:
		entry.weighted = true
		entry.db += 1.25
		if not is_instance_valid(entry.voice):
			return true
		var voice: AudioStreamPlayer = entry.voice
		if not is_instance_valid(voice.stream) or not voice.playing:
			return true
		var playback := voice.get_stream_playback()
		if is_instance_valid(playback) and playback.get_instance_id() == entry.playback:
			voice.volume_db += 1.25
	return true


func remember(key: String, voice: AudioStreamPlayer, slot: Dictionary) -> void:
	if not is_instance_valid(voice) or not is_instance_valid(voice.stream) or not voice.playing:
		return
	var playback := voice.get_stream_playback()
	if not is_instance_valid(playback):
		return
	slot.onset = time
	slot.weighted = false
	slot.voice = voice
	slot.playback = playback.get_instance_id()
	_recent[key] = slot


func boom_count() -> int:
	for i in range(booms.size() - 1, -1, -1):
		if not is_instance_valid(booms[i]) or not booms[i].playing:
			booms.remove_at(i)
	return booms.size()
