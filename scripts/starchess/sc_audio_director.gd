extends Node

## Mount one director under the scene that owns the presentation. Send events
## when their visuals start. No simulation state, global buses or RNG are changed.
## play_event accepts the IDs below, or a keyword-engine event's kind and payload.
## Returns true once per admitted cue, irrespective of its number of layers.
## Use support_open for the full boot including grade, support_reveal for a
## standalone reveal. Send tactic_target_lock only on entering a valid hull.
## Send commander_awakening for Lv.6, commander_secret for the card unlock.

const MAX_VOICES := 10
const SILENCE_DB := -70.0
const INJECT_HIT_MS := 205  # sc_trigger_fx.gd INJECT_HIT
const LATCH_HZ := 30.0
const LATCH_START_MS := 1000.0 / LATCH_HZ + 50.0  # Rail stamp, then a frozen 50 ms.
enum Priority { TICK, ACTION, FOCUS, MILESTONE }

# Cooldown keys are bounded. In particular, ship, target, empire and chain
# index never partition a burst. The optics batch advances every 65 ms.
const COOLDOWN_MS := {
	"support_open": 240, "support_reveal": 100, "support_hover": 85,
	"support_picked": 150, "support_refresh": 220, "support_collapse": 100, "support_expand": 100,
	"tactic_generated": 85, "tactic_armed": 80, "tactic_target_lock": 90, "tactic_injected": 95,
	"equipment_drop": 110, "forging_open": 220, "forging_hover": 85, "equipment_forged": 220,
	"equipment_mounted": 85, "equipment_salvage": 100,
	"commander_skill": 180, "commander_secret": 300, "commander_awakening": 600,
	"t2_upgrade": 420, "refit": 420, "prepare": 65, "keyword": 65,
	"resonance": 65, "harmonic": 55, "royalty": 130,
	"cast_10": 85, "cast_40": 120, "cast_100": 210,
}

# Full import paths keep this bank independent of the UI selection manifest.
const CLAMP := "res://assets/audio/ui/clips/shop_lock.wav"
const SLIDE := "res://assets/audio/ui/clips/fleet_move.wav"
const DROP := "res://assets/audio/ui/clips/round_damage.wav"
const SUB := "res://assets/audio/sfx/hit_structure_02.ogg"
const PLATE := "res://assets/audio/sfx/hit_armor_01.ogg"
const SHELL := "res://assets/audio/sfx/hit_armor_03.ogg"
const RADIO := "res://assets/audio/sfx/hit_shield_02.ogg"
const RACK := "res://assets/audio/skills/v4/rokh_rack_1.wav"
const CONTACT := "res://assets/audio/skills/v4/stabber_eject_1.wav"
const SHUTTER := "res://assets/audio/skills/v4/thrasher_phase_04_1.wav"
const SWEEP := "res://assets/audio/skills/v4/scorpion_phase_01_1.wav"
const WELD := "res://assets/audio/skills/v4/rupture_weld_1.wav"
const HULL := "res://assets/audio/skills/v4/rupture_phase_02_1.wav"
const PULSE := "res://assets/audio/skills/v4/prophecy_phase_04_1.wav"
const TELEMETRY := "res://assets/audio/skills/v4/drake_pulse_1.wav"
const SEAL := "res://assets/audio/skills/v4/abaddon_phase_01_1.wav"
const OPTICAL := "res://assets/audio/skills/v4/maller_pulse_1.wav"
const MISSILE := "res://assets/audio/skills/v4/corax_rack_1.wav"
const DRONE := "res://assets/audio/skills/v4/vexor_shot_1.wav"
const PROJECTILE := "res://assets/audio/skills/v4/stabber_shot_1.wav"

const TACTIC_IDS := {
	"核心": "core", "高级核心": "core_adv", "起义": "uprising", "舰船升级": "ship_upgrade",
	"电容管理": "cap_mgmt", "舰船遴选": "ship_select", "临时装甲附甲板": "temp_armor_plate",
	"折跃空投": "warp",
}
const EMPIRES := {"艾玛": "amarr", "加达里": "caldari", "盖伦特": "gallente", "米玛塔尔": "minmatar"}


class Layer:
	var path: String
	var pitch: float
	var trim_db: float
	var due_ms: int
	var max_late_ms: int
	var event: String
	var bus: StringName
	var priority: int

	func _init(clip: String, rate: float, db: float, delay_ms: int = 0, tolerance_ms: int = 160) -> void:
		path = clip
		pitch = rate
		trim_db = db
		due_ms = delay_ms
		max_late_ms = tolerance_ms


class Voice extends AudioStreamPlayer:
	var priority: int
	var order: int


var _voices: Array[Voice] = []
var _streams: Dictionary[String, AudioStream] = {}
var _pending: Array[Layer] = []
var _last_frame: Dictionary[String, int] = {}
var _last_ms: Dictionary[String, int] = {}
var _serial := 0


func _ready() -> void:
	set_process(false)


func on_support_draft_opened(grade: String) -> bool:
	return play_event("support_open", {"grade": grade})


func on_support_picked(grade: String) -> bool:
	return play_event("support_picked", {"grade": grade})


func on_forging_opened() -> bool:
	return play_event("forging_open")


func on_equipment_forged(tier: int) -> bool:
	return play_event("equipment_forged", {"tier": tier})


func on_equipment_mounted(slot_idx: int) -> bool:
	return play_event("equipment_mounted", {"slot_idx": slot_idx})


func on_tactic_injected(tactic_id: String) -> bool:
	return play_event("tactic_injected", {"tactic_id": tactic_id})


func on_t2_upgrade(empire: String, is_refit: bool) -> bool:
	return play_event("t2_upgrade", {"empire": empire, "is_refit": is_refit})


func on_keyword_trigger(keyword: String, empire: String, chain_idx: int) -> bool:
	return play_event("keyword", {"keyword": keyword, "empire": empire, "chain_idx": chain_idx})


func on_resonance_pulse(empire: String, chain_idx: int) -> bool:
	return play_event("resonance", {"empire": empire, "chain_idx": chain_idx})


func on_evolved_cast(ship_id: String, empire: String, evo_tier: int) -> bool:
	return play_event("evolved_cast", {"ship_id": ship_id, "empire": empire, "evo_tier": evo_tier})


func on_commander_skill(cmd_id: String, is_secret: bool) -> bool:
	return play_event("commander_skill", {"cmd_id": cmd_id, "is_secret": is_secret})


func _event_key(event_id: String, params: Dictionary) -> String:
	var key := event_id.replace(".", "_")
	match key:
		"support_draft_opened": return "support_open"
		"forging_opened": return "forging_open"
		"resonance_pulse": return "resonance"
		"keyword", "keyword_trigger":
			var tag := str(params.get("keyword", params.get("tag", ""))).trim_prefix("【").trim_suffix("】")
			if tag.begins_with("共振") or bool(params.get("is_resonance", false)):
				return "resonance"
			match tag.to_lower():
				"预备", "prepare": return "prepare"
				"谐波", "harmonic": return "harmonic"
				"resonance": return "resonance"
				"艾玛皇权", "royalty": return "royalty"
				"": return ""
			return "keyword"
		"tactic_grant": return "tactic_generated"
		"tactic_cast": return "tactic_injected"
		"tactic_target_lock":
			if not bool(params.get("valid", true)): return ""
		"commander_skill":
			if bool(params.get("is_secret", false)): return "commander_secret"
		"t2_upgrade":
			if bool(params.get("is_refit", false)) or params.get("tag") == "REFIT" \
					or params.get("ship_id") == "abaddon":
				return "refit"
		"evolved_cast":
			var tier := int(params.get("evo_tier", params.get("milestone", 0)))
			# Only evo_tier accepts ordinal ranks. A raw level below 10 is silent.
			if params.has("evo_tier") and tier in [1, 2, 3]:
				tier = [10, 40, 100][tier - 1]
			if tier >= 100: return "cast_100"
			if tier >= 40: return "cast_40"
			if tier >= 10: return "cast_10"
			return ""
	return key


func play_event(event_id: String, params: Dictionary = {}) -> bool:
	if not is_inside_tree() or is_queued_for_deletion() or not _output_available():
		return false
	var key := _event_key(event_id, params)
	if not COOLDOWN_MS.has(key):
		return false
	# Closing the surface also ends its choreography if the closing sound
	# itself is muted or rate limited. Other pending cues keep their timing.
	match key:
		"support_picked", "support_collapse", "support_refresh":
			_cancel_pending("support_open")
		"equipment_forged", "equipment_mounted":
			_cancel_pending("forging_open")
	var frame := _frame_id()
	var now := _now_ms()
	if _last_frame.get(key, -1) == frame or now - int(_last_ms.get(key, -10000)) < int(COOLDOWN_MS[key]):
		return false
	var bus := &"Ambience" if key in ["support_open", "commander_awakening"] else &"SFX"
	if AudioServer.get_bus_index(bus) < 0:
		bus = &"Master"
	if not _audible(bus):
		return false

	var layers := _score(key, params)
	var priority := _priority(key)
	var admitted := false
	for layer: Layer in layers:
		layer.bus = bus
		layer.priority = priority
		if layer.due_ms == 0:
			if _start(layer):
				admitted = true
		elif admitted:
			layer.event = key
			layer.due_ms += now
			_pending.append(layer)
	if admitted:
		_last_frame[key] = frame
		_last_ms[key] = now
		set_process(not _pending.is_empty())
	return admitted


func _cancel_pending(event: String) -> void:
	for i: int in range(_pending.size() - 1, -1, -1):
		if _pending[i].event == event:
			_pending.remove_at(i)
	set_process(not _pending.is_empty())


func _priority(key: String) -> int:
	match key:
		"support_hover", "forging_hover", "tactic_target_lock", "keyword", "harmonic":
			return Priority.TICK
		"support_picked", "equipment_forged", "tactic_injected", "commander_skill", "cast_40":
			return Priority.FOCUS
		"t2_upgrade", "refit", "cast_100", "commander_awakening", "commander_secret":
			return Priority.MILESTONE
	return Priority.ACTION


# Match sc_tactical_rail_ui._latch: first step at F5, then every two 60 Hz
# frames. A missed tick expires before the next one can stack on top of it.
func _latch_ms(step: int) -> int:
	return roundi(LATCH_START_MS + step * 1000.0 / LATCH_HZ)


func _score(key: String, p: Dictionary) -> Array[Layer]:
	if key.begins_with("support_"):
		return _support(key, str(p.get("grade", p.get("quality", 1))).to_lower())
	if key.begins_with("tactic_"):
		return _tactic(key, str(p.get("tactic_id", p.get("tag", ""))))
	match key:
		"equipment_drop": return [Layer.new(DROP, 1.18, -14)]
		"forging_open":
			# One moving carriage, then one dry contact per schematic branch.
			var unfold: Array[Layer] = [Layer.new(SLIDE, 0.88, -13)]
			for branch: int in 4:
				unfold.append(Layer.new(CONTACT, 0.89 + 0.055 * branch, -16, _latch_ms(branch + 1), 32))
			return unfold
		"forging_hover": return [Layer.new(PLATE, 1.19, -16)]
		"equipment_forged":
			var tier := clampi(int(p.get("tier", 1)), 1, 3)
			return [Layer.new(WELD, 1.13 - tier * 0.06, -12), Layer.new(CLAMP, 1.02 - tier * 0.05, -13, 235)]
		"equipment_mounted":
			var slot := clampi(int(p.get("slot_idx", 0)), 0, 2)
			return [Layer.new(CLAMP, 0.90 + 0.08 * slot, -12), Layer.new(SHELL, 1.0, -15, 25)]
		"equipment_salvage":
			return [Layer.new(SLIDE, 0.83, -13), Layer.new(RADIO, 0.77, -16, 60)]
		"commander_skill", "commander_secret", "commander_awakening":
			var faction := str(p.get("cmd_id", "")).get_slice("_", 0)
			var command: Array[Layer] = [_discharge(faction), Layer.new(CLAMP, 0.87, -12, 39)]
			if key == "commander_secret":
				command.append(Layer.new(SWEEP, 1.08, -11, 75))
				command.append(Layer.new(SHUTTER, 1.0, -13, 280))
			elif key == "commander_awakening":
				command.append(Layer.new(SUB, 0.59, -14))
				command.append(Layer.new(SEAL, 0.91, -11, 86))
				command.append(Layer.new(HULL, 0.91, -11, 225))
			return command
	return _combat(key, p)


func _support(key: String, grade: String) -> Array[Layer]:
	var rank := 0
	match grade:
		"silver", "银", "白银", "银阶", "2": rank = 1
		"gold", "金", "黄金", "金阶", "3": rank = 2
	match key:
		"support_hover": return [Layer.new(CONTACT, 1.09, -16)]
		"support_picked":
			return [Layer.new(CLAMP, 1.04 - 0.075 * rank, -11), Layer.new(SHELL, 1.08 - 0.10 * rank, -14, 32)]
		"support_refresh":
			return [Layer.new(SLIDE, 1.14, -13), Layer.new(RADIO, 0.87, -16, 45)]
		"support_collapse": return [Layer.new(SLIDE, 0.84, -14)]
		"support_expand": return [Layer.new(SLIDE, 1.18, -14)]

	var layers: Array[Layer] = []
	var reveal_ms := 0
	if key == "support_open":
		layers.append(Layer.new(SLIDE, 1.05, -13))
		layers.append(Layer.new(SUB, 0.5, -16, roundi(1000.0 / LATCH_HZ)))
		reveal_ms = _latch_ms(0)
	match rank:
		0: layers.append(Layer.new(PLATE, 1.04, -11, reveal_ms))
		1:
			layers.append(Layer.new(SHELL, 0.95, -13, reveal_ms))
			layers.append(Layer.new(RADIO, 1.16, -16, reveal_ms))
		2:
			layers.append(Layer.new(HULL, 1.09, -12, reveal_ms))
			layers.append(Layer.new(SHUTTER, 0.95, -14, reveal_ms))
	if key == "support_open":
		for step: int in range(1, 4):
			layers.append(Layer.new(CONTACT, 0.90 + 0.05 * step, -16, _latch_ms(step), 32))
		layers.append(Layer.new(CLAMP, 0.86, -12, _latch_ms(4)))
	return layers


func _tactic(key: String, id: String) -> Array[Layer]:
	match key:
		"tactic_generated": return [Layer.new(RADIO, 1.18, -16)]
		"tactic_armed": return [Layer.new(SLIDE, 0.93, -13)]
		"tactic_target_lock": return [Layer.new(SHUTTER, 1.13, -16)]

	# The emitter fires now. Only the receiving hull gets the card signature.
	var layers: Array[Layer] = [Layer.new(CONTACT, 0.96, -14)]
	var card := str(TACTIC_IDS.get(id, id))
	var hit := INJECT_HIT_MS
	match card:
		"core": layers.append(Layer.new(SHELL, 1.11, -12, hit))
		"core_adv":
			layers.append(Layer.new(PULSE, 0.94, -13, hit))
			layers.append(Layer.new(SHELL, 0.88, -14, hit + 51))
		"uprising":
			layers.append(Layer.new(SHELL, 0.92, -12, hit))
			layers.append(Layer.new(SHELL, 1.10, -13, hit + 98))
		"ship_upgrade", "ship_upgrade_adv":
			layers.append(Layer.new(CLAMP, 0.84, -12, hit))
			layers.append(Layer.new(PLATE, 1.14, -13, hit + 28))
		"cap_mgmt", "cap_mgmt_adv":
			layers.append(Layer.new(TELEMETRY, 1.17, -11, hit))
			layers.append(Layer.new(RADIO, 0.91, -16, hit + 39))
		"ship_select", "ship_select_adv":
			layers.append(Layer.new(RADIO, 1.16, -16, hit))
			layers.append(Layer.new(SLIDE, 1.17, -13, hit + 70))
		"temp_armor_plate", "temp_armor_plate_adv":
			layers.append(Layer.new(PLATE, 1.12, -12, hit))
			layers.append(Layer.new(CLAMP, 0.79, -12, hit + 51))
		"warp":
			layers.append(Layer.new(SUB, 0.84, -15, hit))
			layers.append(Layer.new(SWEEP, 1.17, -11, hit + 64))
		_: layers.append(Layer.new(PULSE, 1.0, -14, hit))
	return layers


func _discharge(empire: String, pitch: float = 1.0) -> Layer:
	match str(EMPIRES.get(empire, empire)).to_lower():
		"amarr": return Layer.new(OPTICAL, 1.06 * pitch, -11)
		"caldari": return Layer.new(MISSILE, 1.02 * pitch, -15)
		"gallente": return Layer.new(DRONE, 0.96 * pitch, -16)
		"minmatar": return Layer.new(PROJECTILE, 0.89 * pitch, -16)
	return Layer.new(RACK, pitch, -13)


func _combat(key: String, p: Dictionary) -> Array[Layer]:
	var empire := str(p.get("empire", ""))
	var step := maxi(0, int(p.get("chain_idx", 0)))
	var pitch := minf(1.22, 1.0 + 0.035 * step)
	match key:
		"prepare": return [Layer.new(RACK, 1.08, -13), Layer.new(PLATE, 0.98, -15)]
		"keyword": return [Layer.new(CONTACT, 1.0, -16)]
		"resonance":
			# One local pulse, independent of the number of recipients.
			return [Layer.new(PULSE, pitch, -14), Layer.new(OPTICAL, 0.94, -15)]
		"harmonic": return [Layer.new(TELEMETRY, pitch, -12)]
		"royalty": return [Layer.new(SEAL, 0.96, -11), Layer.new(SHELL, 0.78, -14)]
		"t2_upgrade", "refit":
			# Cross-section travels from 65 to 1120 ms. Account for the clips'
			# attack times so both parts of the lock crest at the upper edge.
			var scan: Array[Layer] = [Layer.new(RACK, 0.94, -14)]
			var mark := _discharge(empire)
			if key == "refit":
				mark = Layer.new(SEAL, 0.96, -11)
			mark.due_ms = 65
			scan.append(mark)
			scan.append(Layer.new(SWEEP, 1.07, -11, 430))
			if key == "refit":
				scan.append(Layer.new(SUB, 0.62, -15, 955))
			scan.append(Layer.new(HULL, 0.95, -13, 1038))
			scan.append(Layer.new(SHUTTER, 1.03, -14, 1060))
			return scan
		"cast_10", "cast_40", "cast_100":
			# Stable hull variation without touching simulation randomness.
			var variation := (str(p.get("ship_id", "")).hash() % 5 - 2) * 0.005
			var cast: Array[Layer] = [_discharge(empire, 1.0 + variation)]
			if key == "cast_40":
				cast.append(Layer.new(PULSE, 0.91, -15))
			elif key == "cast_100":
				cast.append(Layer.new(SUB, 0.68, -15))
				cast.append(Layer.new(SHUTTER, 1.06, -14))
			return cast
	return []


func _output_available() -> bool:
	return DisplayServer.get_name() != "headless" and AudioServer.get_driver_name() != "Dummy"


func _now_ms() -> int:
	return Time.get_ticks_msec()


func _frame_id() -> int:
	return Engine.get_process_frames()


func _audible(bus: StringName) -> bool:
	for route: StringName in [bus, &"Master"]:
		var index := AudioServer.get_bus_index(route)
		if index < 0 or AudioServer.is_bus_mute(index) or AudioServer.get_bus_volume_db(index) <= SILENCE_DB:
			return false
	return true


func _voice_for(layer: Layer) -> Voice:
	var idle: Voice
	var oldest: Voice
	for voice: Voice in _voices:
		if not voice.playing:
			idle = voice
			continue
		# Only one sub transient at a time, even across unrelated milestones.
		if layer.path == SUB and voice.stream == _streams.get(SUB):
			return voice if voice.priority <= layer.priority else null
		if oldest == null or voice.priority < oldest.priority \
				or (voice.priority == oldest.priority and voice.order < oldest.order):
			oldest = voice
	if idle != null:
		return idle
	if _voices.size() < MAX_VOICES:
		var fresh := Voice.new()
		fresh.max_polyphony = 1
		add_child(fresh)
		_voices.append(fresh)
		return fresh
	return oldest if oldest.priority <= layer.priority else null


func _start(layer: Layer) -> bool:
	if not _streams.has(layer.path):
		var stream := ResourceLoader.load(layer.path) as AudioStream
		if stream == null:
			return false
		_streams[layer.path] = stream
	var voice := _voice_for(layer)
	if voice == null:
		return false
	voice.stop()
	voice.stream = _streams[layer.path]
	voice.bus = layer.bus
	voice.pitch_scale = layer.pitch
	voice.volume_db = layer.trim_db
	voice.priority = layer.priority
	_serial += 1
	voice.order = _serial
	voice.play()
	return true


func _process(_delta: float) -> void:
	var now := _now_ms()
	var i := 0
	while i < _pending.size():
		var layer := _pending[i]
		if now - layer.due_ms > layer.max_late_ms or not _audible(layer.bus):
			_pending.remove_at(i)
		elif now >= layer.due_ms:
			_pending.remove_at(i)
			_start(layer)
		else:
			i += 1
	set_process(not _pending.is_empty())


func _exit_tree() -> void:
	set_process(false)
	_pending.clear()
	for voice: Voice in _voices:
		voice.stop()
		voice.stream = null
	_streams.clear()
	_last_ms.clear()
	_last_frame.clear()
