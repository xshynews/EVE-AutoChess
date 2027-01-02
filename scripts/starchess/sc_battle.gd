extends Control

## Star Chess owns its round clock, wallets and formations. The exchange has
## its own clock and suspends preparation until the player accepts the receipt.
const SC_ICONS := preload("res://scripts/starchess/sc_icons.gd")
const CONTEXT := preload("res://scripts/starchess/sc_context.gd")
const SEAT_PROFILE_PANEL := preload("res://scripts/starchess/sc_seat_profile_panel.gd")
const LOBBY := preload("res://scripts/starchess/sc_lobby.gd")
# Inside the inspector's 48 px right inset, above both the rail and the deck.
const SETTINGS_RECT := Rect2(1868, 8, 44, 56)
const PAUSE_RECT := Rect2(1816, 8, 44, 56)


func _top_btn_rects() -> Array:
	var k := SURFACE.mobile_ui_k()
	if k <= 1.001:
		return [PAUSE_RECT, SETTINGS_RECT]
	var w := SETTINGS_RECT.size.x * k
	var h := SETTINGS_RECT.size.y * k
	var s := Rect2(SETTINGS_RECT.end.x - w, SETTINGS_RECT.position.y, w, h)
	var gap := (SETTINGS_RECT.position.x - PAUSE_RECT.end.x) * k
	var p := Rect2(s.position.x - gap - w, PAUSE_RECT.position.y, w, h)
	return [p, s]
const CMDS_KITS := preload("res://scripts/starchess/sc_commander_kits.gd")
const COMMANDER_HUD := preload("res://scripts/starchess/sc_commander_hud.gd")
const COMMAND_PROBE := preload("res://scripts/starchess/sc_command_probe.gd")
const AUDIO_DIRECTOR := preload("res://scripts/starchess/sc_audio_director.gd")
const TELEMETRY := preload("res://scripts/starchess/sc_round_telemetry_ui.gd")
const AI_STRATEGIST := preload("res://scripts/starchess/sc_ai_strategist.gd")
const AI_DUEL := preload("res://scripts/starchess/sc_ai_duel.gd")
const OVER := preload("res://scripts/starchess/sc_over.gd")
const ADAPTER := preload("res://scripts/starchess/sc_ship_adapter.gd")
const MATCH_SYSTEMS := preload("res://scripts/starchess/sc_match_systems.gd")
const KEYWORD_ENGINE := preload("res://scripts/starchess/sc_keyword_engine.gd")
const TACTICAL_RAIL := preload("res://scripts/starchess/sc_tactical_rail_ui.gd")
const TRIGGER_FX := preload("res://scripts/starchess/sc_trigger_fx.gd")
const SURFACE := preload("res://scripts/starchess/sc_surface.gd")
const FIELD := preload("res://scripts/starchess/sc_field.gd")
const DECK := preload("res://scripts/starchess/sc_deck.gd")
const INSTRUMENTS := preload("res://scripts/starchess/sc_instruments.gd")
const BANNER := preload("res://scripts/starchess/sc_phase_banner.gd")
const INSPECTOR := preload("res://scripts/starchess/sc_inspector.gd")
const FLEET_HUD := preload("res://scripts/starchess/sc_fleet_battle_hud.gd")
const BOOK := preload("res://scripts/core/eve_auction_system.gd")
const EFFECT_TABLE := preload("res://scripts/data/sc_effect_card_table.gd")
const EFFECT_CARDS := preload("res://scripts/starchess/sc_effect_cards.gd")
const DESK := preload("res://scripts/ui/panels/eve_auction_panel.gd")
const HOVER_CAPTION := preload("res://scripts/starchess/sc_hover_caption.gd")
const PAUSE_CONTROLLER := preload("res://scripts/starchess/sc_pause_controller.gd")
const ROYALTY_MONUMENT := preload("res://scripts/starchess/sc_royalty_monument.gd")
const ROYALTY_METEOR_FX := preload("res://scripts/starchess/sc_royalty_meteor_fx.gd")
const TUNING := preload("res://scripts/starchess/sc_tuning.gd")
const SkillMeta := preload("res://scripts/starchess/sc_skill_meta.gd")

const PLAYER_NAMES := CONTEXT.PLAYER_NAMES
const ONLINE_CLIENT := preload("res://scripts/starchess/sc_online_client.gd")
const ONLINE_MATCH := preload("res://scripts/starchess/sc_online_match.gd")
const REMOTE_BOOK := preload("res://scripts/starchess/sc_online_auction_book.gd")
const DEFAULT_MATCH_SEED: int = 20261101
const SHOP_SLOTS := 4
const SHIP_COST := 3
const START_ENERGY := 6
const REROLL_COST := 1
const MERGE_BONUS := ADAPTER.MERGE_BONUS
const BOARD_CAP := MATCH_SYSTEMS.BASE_BOARD_CAP
const ONLINE_DAMAGE_SURVIVORS := 12  # match_core.MAX_DAMAGE_SURVIVORS
const ONLINE_SEAT_KEYS := [
	"units", "hand", "offers", "armory", "shop_discounts", "supports", "totems", "tactics",
	"pending_support_drafts", "kit", "commander", "level", "round", "hp", "coins",
	"shop_locked", "free_rerolls", "free_rerolls_expiring", "xp", "support_refresh_left",
	"capacity_bonus", "amarr_royalty", "deploy_locked", "drafted_through", "started_round",
	"wins", "streak", "settled_round", "last_win", "no_royalty_distribution",
	"free_track_active", "commander_damage_penalty", "auction_offers", "auction_reward_round",
	"rebate_progress", "played", "next_energy", "prediction", "desperation_count",
]
# 准备时间按《王者万象棋》S2 备战表（秒）：R1-3 30 / R4 45 / R5 50 / R6-7 55 /
# R8-11 70 / R12 85 / R13 80 / R14-17 75 / R18+ 65。
const PREP_TIME := 30.0
const PREP_SCHEDULE := [30.0, 30.0, 30.0, 45.0, 50.0, 55.0, 55.0, 70.0,
		70.0, 70.0, 70.0, 85.0, 80.0, 75.0, 75.0, 75.0, 75.0]
const PREP_TIME_LATE := 65.0
# 正赛战斗时限分三段：前期 R1-3 45s / 中期 R4-10 60s / 后期 R11+ 75s。
const BATTLE_TIME_EARLY := 45.0
const BATTLE_TIME_MID := 60.0
const BATTLE_TIME_LATE := 75.0
const RESULT_TIME := 1.8
const COMBAT_INTRO_HOLD := 1.4
const CELL_TACTICS := ["target_cell", "spring", "rift"]

var _royalty_monument: Node3D = null
var _royalty_meteor_fx: Node2D = null
var _tuning_bar: ColorRect = null
var _tuning_label: Label = null
var _tuning_poll := 0.0
var _tuning_local_t := 0.0
var _tuning_sync_btn: Button = null
var _tuning_ui_t := 0.0


# The strategist drafts, deploys and shops inside a single synchronous turn.
class BattleMatch extends MATCH_SYSTEMS:
	signal lethal_ai_pick(s: Dictionary)

	func _apply_tactic_effect(s: Dictionary, token: Dictionary, u: Dictionary, rng: RandomNumberGenerator,
			choice_idx: int, target_cell: Vector2i) -> Dictionary:
		var outcome := super._apply_tactic_effect(s, token, u, rng, choice_idx, target_cell)
		if outcome.ok and token.get("spec", {}).get("kind") == "desperation":
			s.desperation_count = int(s.get("desperation_count", 0)) + 1
		return outcome

	func _affordable(s: Dictionary, cost: int) -> bool:
		if cost > 0 and s.get("seat", 0) > 0 and s.get("ai_round", 0) == s.round:
			var kit: Dictionary = s.get("kit", {})
			# Reserve even before the first ship deploys. begin_round advances
			# the kit's round before auto_cast charges the actual skill cost.
			if kit.get("id") == CMDS_KITS.EMPRESS and kit.round < s.round and kit.cast_round < s.round:
				return s.coins >= cost + CMDS_KITS.active_cost(kit)
		return super._affordable(s, cost)

	func _commander_copy(s: Dictionary, id: String, rng: RandomNumberGenerator, target: Dictionary = {}) -> bool:
		var required := CMDS_KITS.MIMIC if id == "copy_ship" else CMDS_KITS.MERCHANT
		if s.get("kit", {}).get("id", "") != required:
			return false
		return super._commander_copy(s, id, rng, target)

	func pick_support_offer(s: Dictionary, offer_idx: int, rng: RandomNumberGenerator) -> Dictionary:
		var picked: Dictionary = super.pick_support_offer(s, offer_idx, rng)
		if s.seat > 0 and s.hp <= 0:
			var more_drafts: bool = not s.pending_support_drafts.is_empty()
			lethal_ai_pick.emit(s)
			# The strategist iterates the original queue length. Stop it
			# before it indexes a second draft after elimination cleared it.
			if more_drafts:
				return {}
		return picked


class TacticPicker extends SURFACE:
	signal picked(index: int)

	const FACE := DECK.CARD.FACE
	const GAP := 28.

	var generation: int

	func present(token: Dictionary, options: Array) -> void:
		mouse_filter = MOUSE_FILTER_STOP
		z_index = 2000
		var span := options.size() * (FACE.x + GAP) - GAP
		var origin := ((size - Vector2(span, FACE.y)) * .5).round()
		accessibility_name = str(token.name)
		draw.connect(_backdrop.bind(origin, span))
		for i in options.size():
			var rect := Rect2(origin + Vector2(i * (FACE.x + GAP), 0), FACE)
			var option: Variant = options[i]
			var label := ""
			var description := ""
			var has_face := false
			if option is Dictionary:
				var data: Dictionary = option.duplicate(true)
				label = str(data.get("name", data.get("id", "")))
				description = str(data.get("desc", ""))
				if data.has("quality") or data.has("faction_cn"):
					data.card_kind = "equip" if data.has("quality") else "ship"
					var face := DECK.CARD.new()
					face.in_hand = true
					face._snapshot = true
					face.configure(data, 0, false)
					face.tooltip_text = ""
					mount(face, rect)
					has_face = true
			else:
				label = str(option)
			var hit := button("PickChoice%d" % i, rect, "", picked.emit.bind(i))
			hit.accessibility_name = label
			hit.draw.connect(_frame.bind(hit, "" if has_face else label, description))
		var back := button("PickBack", Rect2(origin + Vector2(span - 40., -64.), Vector2(40, 40)),
				"", picked.emit.bind(-1))
		back.accessibility_name = "取消"
		back.set_meta(&"hover_label", "取消")
		back.draw.connect(func() -> void:
			SC_ICONS.draw_t2(back, Rect2(4, 4, 32, 32), &"back_menu", HOLO_ICE if back.is_hovered() else TEXT))

	func _backdrop(origin: Vector2, span: float) -> void:
		draw_rect(Rect2(Vector2.ZERO, size).grow(1024.), Color("020710", .86))
		var header := origin - Vector2(0, 44)
		SC_ICONS.draw_t2(self, Rect2(header - Vector2(0, 16), Vector2(32, 32)), &"hand", HOLO_ICE)
		draw_line(origin - Vector2(0, 16), origin + Vector2(span, -16), Color(HOLO_ICE, .36))

	func _frame(hit: Button, label: String, description: String) -> void:
		var hot := hit.is_hovered() or hit.has_focus()
		var ink := HOLO_ICE if hot else STEEL
		if not label.is_empty():
			holo_glass(hit, Rect2(Vector2.ZERO, hit.size), ink, .24, 6., hot, .94)
			SC_ICONS.draw_t2(hit, Rect2(92, 68, 40, 40), &"protocol", ink)
			hit.draw_string(_font_header, Vector2(8, 159), label, CENTER, FACE.x - 16., 21, TEXT)
			hit.draw_multiline_string(_font_body, Vector2(16, 198), description, CENTER, FACE.x - 32., 15, 4, ink)
		holo_brackets(hit, Rect2(Vector2.ZERO, hit.size).grow(5.), ink, 18., hot, 1.5, hot)
		if hot:
			SC_ICONS.draw_t3(hit, Rect2(100, 316, 24, 24), &"check", ink)


# Keep the trigger bus's original event data for audio, telemetry and replays.
# Only its floating captions change in the battle scene.
class BattleCues extends TRIGGER_FX:
	func _tag(lock: Rect2, title: String, detail: String, ink: Color, accent: Color,
			hero := false, receipt := false) -> void:
		var value := (title if receipt else detail).trim_suffix(" Lv")
		var key := &"skill"
		if title.begins_with("T2 "):
			key = &"t2_evo"
		elif title.begins_with("舾装突破"):
			key = &"level"
			value = "+40"
		elif value.contains("盾"):
			key = &"shield"
		elif value.is_valid_int() or value == "+Lv":
			key = &"level"
		elif hero:
			key = &"check"
		if not value.is_valid_int():
			value = ""
		var side := 22. if hero else 18.
		var dims := Vector2(side + (8. if value.is_empty() else 60.), side + 4.)
		var x := lock.end.x - dims.x if receipt else lock.position.x + 22.
		var y := lock.end.y + 8. if receipt else lock.position.y - dims.y - 48.
		var box := _allocate(Rect2(Vector2(x, y), dims))
		if not box.has_area():
			return
		draw_colored_polygon(chamfer_path(box, 4.), Color(.024, .043, .068, .84 * _readout_alpha))
		SC_ICONS.draw_t3(self, Rect2(box.position + Vector2(4, 2), Vector2.ONE * side),
				key, Color(ink, _readout_alpha))
		if not value.is_empty():
			txt(box.position.x + side + 8., box.get_center().y, 48., value, 14, Color(accent, _readout_alpha), true)

	func _compact_receipt(contact: Rect2, value: String, ink: Color) -> void:
		var amount := value.trim_suffix(" Lv")
		if amount.is_valid_int():
			super._compact_receipt(contact, amount, ink)
			return
		var area := Rect2(contact.end + Vector2(-20., 4.), Vector2(16, 16))
		if _screen().encloses(area) and _clear_of_readouts(area):
			_slots.append(area)
			var key := &"shield" if value.contains("盾") else (&"level" if value == "+Lv" else &"skill")
			SC_ICONS.draw_t3(self, area, key, Color(ink, _readout_alpha))


var _round := 1
var _energy := START_ENERGY
var _level := 1
var _free_rerolls := 0
var _life := [60, 60, 60, 60, 60, 60]
var _match_ended := false
var _hand := []
var _units := []
var _offers := []
var shop_locked := false
var _kept_offers := false
var _opponent_energy := [0, START_ENERGY, START_ENERGY, START_ENERGY, START_ENERGY, START_ENERGY]
var _opponent_levels := [1, 1, 1, 1, 1, 1]
var _prepared_round := 0
var _match := BattleMatch.new()
var _keywords := KEYWORD_ENGINE.new()
var _seats: Array[Dictionary] = []
var _support_minimized := false
var _capacity_before_action := 0
var _rng := RandomNumberGenerator.new()
var _score: EveAudio
var _settings: LOBBY.SettingsMenu
var _settings_button: Button
var _pause_controller: Node
var _pause_button: Button
var _paused := false
var _warning_icons: Array = []
var _desk: DESK
var _last_auction := 0
var _auction_income_for_round := -1
var _ai_auction_income_for_round := -1
var _idle_ai_settled_round := 0
var _in_standalone_auction := false
var _auction_stage := 1
var _auction_prize_ship := false
var _hand_serial := 0
var _armed_hand_index := -1
var _picker: TacticPicker
var _picker_generation: int = 0
var _armed_hand_ref := {}
var _pending_forge := {}
var _rack_item := {}
var _presented_hand: Array = []
var _fleet_hud: Variant = null
var _fleet_panel_open := false
var _auction_lot := {}

var commanders: Array[Dictionary] = []
var enemies: Array[Dictionary] = []
var opponent := 1:
	set(value):
		opponent = value
		# Directors select a seat before replacing its preview in place.
		if value >= 0 and value < _seats.size():
			enemies = _seats[value].units
var _sim: EveBattleSimulator
var _combat_seats: Array[Dictionary] = []
var _local_team := 0
var _result_left := 0.0
var _result_age := 0.
var _combat_intro := 0.0
var _loser := -1
var _loss := 0
var speed: float:
	get:
		return 1.0
var combat_time := 0.0
var _overtime_accum := 0.0
var in_overtime := false
var overtime_left := 0.0
var result := ""
var damage := {}
var fighting := false:
	set(value):
		if fighting == value: return
		fighting = value
		if not fighting and is_node_ready():
			_combat_panel_contrast()
var time_left := PREP_TIME
# 联机对局状态（方案 v2：服务器裁判 + 异步推进；仅 CONTEXT.online_mode 时启用，单机路径不受影响）
var _online_client: Node
var _online_active := false
var _online_role := ""
var _online_my_slot := 0
var _online_human_count := 0
var _online_state: Dictionary = {}
var _online_phase := "QUEUE"        # 服务器下发的本人阶段：QUEUE/PREP/BATTLE/AUCTION_WAIT/AUCTION/ELIMINATED/END
var _online_table_id := ""
var _online_battle_table := ""
var _online_empty_lock_units: Array = []
var _online_reported_table := ""
var _online_acked_table := ""
var _online_table_seed := 0
var _online_table_round := 0
var _online_opp_is_mirror := false
var _online_prep_sync_accum := 0.0
var _online_last_fleet_sig := ""
var _online_prep_timeout_sent := false
var _online_out: Dictionary = {}      # 本场战斗结果摘要（上报用）
var _online_raw_loss := 0
var _online_wait_label: Label
var _online_elim_layer: CanvasLayer
var _online_elim_panel: Panel
var _online_elim_title: Label
var _online_elim_sub: Label
var _online_elim_body: Label
var _online_elim_dismissed := false
var _online_exiting := false
var _online_dissolving := false
var _online_finished_tables: Dictionary = {}
var _online_battle_context: Dictionary = {}
var _online_pending_state: Dictionary = {}
var _online_verdict: Dictionary = {}
var _online_settling_sim: EveBattleSimulator
var _online_claimed_stage := 0
var _online_toast_id := 0
var _r1_commander_locked := false
var _online_auction_book: EveAuctionSystem
var _online_wallet_sent_round := 0
var _online_started_once := false
var _online_finish_called := false
var _online_dissolve_btn: Button
var _online_cmdr_layer: Control
var _online_cmdr_panel: PanelContainer
var _online_cmdr_buttons: Array[Button] = []
var _online_cmdr_action_btn: Button
var _online_cmdr_status: Label
var _online_cmdr_roster_box: VBoxContainer
var _online_cmdr_picked := -1
var _online_cmdr_seats: Array = []
var _online_cmdr_me: Dictionary = {}
var _online_cmdr_error := ""
var _online_cmdr_group: ButtonGroup
var _online_dissolve_armed_until := 0

const ONLINE_CMDR_FONT := preload("res://assets/fonts/XingjianSansSC-Regular.otf")
const ONLINE_CMDR_BOLD := preload("res://assets/fonts/XingjianSansSC-Bold.otf")

## PC 星舰战斗「卡死/闪退」诊断面包屑：每秒写一次 user://，下次启动由 EveReport 随崩溃报告上传。
## [WHY] 上报通道只带最后 120 行 stdout，且 [SHIELD] 之后无脚本报错；需要知道崩溃前
##       所处的阶段、回合、战斗时间、舰船视觉数量与显存，才能在下一版定位。
const CRASH_TRACE_PATH := "user://starchess_crash_trace.txt"
var _trace_timer: Timer

@onready var arena: EveBattleArena = $Arena
@onready var _canvas: SURFACE = $Surface
@onready var _field: FIELD = $Surface/Field
@onready var _deck: DECK = $Surface/CommandDeck
@onready var _hud: INSTRUMENTS = $Surface/Instruments
@onready var _banner := BANNER.new()
@onready var _inspector := INSPECTOR.new()
@onready var _tactical_rail := TACTICAL_RAIL.new()
@onready var _trigger_fx := BattleCues.new()
@onready var _audio_director := AUDIO_DIRECTOR.new()
@onready var _commander_hud := COMMANDER_HUD.new()
@onready var _telemetry_ui := TELEMETRY.new()


func _enter_tree() -> void:
	SURFACE.FONT.load_from_settings()


func _seat_seed() -> int:
	return hash([CONTEXT.seed_value, _online_my_slot]) if _online_active else CONTEXT.seed_value


func _ready() -> void:
	var settings := EveSettingsStore.load_all()
	_online_active = bool(CONTEXT.online_mode)
	# 单人开局全部是 AI：支援牌与效应牌不分段位，全部进入抽取池。
	_match.unlock_all_cards = not _online_active
	TUNING.set_online_lock(_online_active)
	_match.refresh_tuning_cards()
	if _online_active:
		_online_role = str(CONTEXT.online_role)
		_online_my_slot = int(CONTEXT.online_slot)
		_online_human_count = clampi(maxi(CONTEXT.online_human_count, CONTEXT.online_members.size()), 1, 6)
	_canvas.setup_tips()
	_field.draw.connect(_draw_warning_icons)
	_field._warning.timeout.connect(func(): _field.accessibility_description = "")
	# The shared Skip skin draws a caption. Use its custom-symbol path instead.
	_field.skip.name = &"PickSkip"
	_field.skip.draw.connect(_draw_skip)
	if _online_active:
		# Field control animations also set visibility while sliding in.
		_field.skip.visibility_changed.connect(_field.skip.hide)
	add_child(_audio_director)
	# The arena HUD already handles both "start" and "begin" on skill_event.
	# Share its clock and emitter so a cast produces just one aperture.
	_trigger_fx.manual_clock = true
	_canvas.add_child(_trigger_fx)
	_trigger_fx.setup(arena)
	_royalty_meteor_fx = ROYALTY_METEOR_FX.new()
	_canvas.add_child(_royalty_meteor_fx)
	_royalty_meteor_fx.setup(arena)
	_royalty_meteor_fx.meteor_landed.connect(_on_royalty_meteor_landed)
	arena.unit_hud._cast_fx = _trigger_fx
	arena.unit_hud.ui_occluders = _collect_ui_occluders
	_canvas.add_child(_tactical_rail)
	_tactical_rail.support_picked.connect(_pick_support)
	_tactical_rail.support_refreshed.connect(_refresh_support)
	_tactical_rail.support_minimized_toggled.connect(_minimize_support)
	_tactical_rail.tactic_activated.connect(_play_tactic)
	_tactical_rail.equip_forged.connect(_forge)
	_tactical_rail.equip_mounted.connect(_mount)
	_tactical_rail.unit_equip_removed.connect(_unmount)
	_tactical_rail.forging_opened.connect(_on_forging_opened)
	_tactical_rail.support_draft_opened.connect(_on_support_draft_opened)
	_tactical_rail.bound_forge_requested.connect(_forge_bound)
	_tactical_rail.bound_forge_closed.connect(func(): _pending_forge = {})
	_tactical_rail.armory_pressed.connect(_rack_press)
	_tactical_rail.armory_clicked.connect(_rack_click)
	_tactical_rail.armory_dragged.connect(_rack_drag)
	_tactical_rail.armory_cancelled.connect(func():
		_rack_item = {}
		_field.cancel_drag())
	_canvas.add_child(_commander_hud)
	_commander_hud.life_provider = func() -> int: return int(_life[0])
	_commander_hud.protocol_requested.connect(_play_protocol)
	_commander_hud.selector_opened.connect(_on_selector_opened)
	_commander_hud.selector_changed.connect(func(_open: bool) -> void: _sync_upgrade_prompt())
	_commander_hud.upgrade_requested.connect(_on_upgrade)
	_canvas.add_child(_inspector)
	_inspector.setup(self)
	_telemetry_ui.attach_to_battle(self)
	# P4 舰队构成局内 HUD：入口/追踪条、关注提醒动效、右下关注栏、详情关注条
	_fleet_hud = FLEET_HUD.new()
	_fleet_hud.name = "ScFleetBattleHud"
	_canvas.add_child(_fleet_hud)
	_fleet_hud.setup(self)
	_royalty_monument = ROYALTY_MONUMENT.new()
	arena.add_child(_royalty_monument)
	_royalty_monument.setup(arena.board)
	_sync_royalty_monument()
	# 战斗界面按钮统一悬浮名称提示（紧贴按钮的即时光板，由按钮 meta "hover_label" 驱动）
	_canvas.add_child(HOVER_CAPTION.new())
	_canvas.add_child(_banner)
	_score = EveAudio.new()
	_score.volume_master = settings.master
	_score.volume_music = settings.music
	_score.volume_sfx = settings.sfx
	_score.volume_amb = settings.amb
	_score.muted = settings.muted
	add_child(_score)
	_score.enable_skill_audio()
	_score.play_music("prep")
	_settings = LOBBY.SettingsMenu.new(_score)
	add_child(_settings)
	_settings.visibility_changed.connect(_sync_settings_input)
	if _online_active:
		_settings.exit_intercept = Callable(self, "_on_online_settings_back")
	var top_rects := _top_btn_rects()
	_settings_button = _canvas.button("Settings", top_rects[1], "设置  [Esc] · 返回主菜单", _settings.toggle)
	_settings_button.set_meta(&"hover_label", "设置")
	_settings_button.process_mode = Node.PROCESS_MODE_ALWAYS
	_settings_button.draw.connect(_draw_settings_gear)
	# 调试暂停：F10 或右上角暂停键（位于回合日志与设置之间的空白处，不遮挡任何界面）。
	_pause_controller = PAUSE_CONTROLLER.new()
	add_child(_pause_controller)
	_pause_controller.pause_changed.connect(_on_pause_changed)
	_pause_button = Button.new()
	_pause_button.name = "Pause"
	_pause_button.text = ""
	_pause_button.tooltip_text = ""
	_pause_button.accessibility_name = "暂停 (F10)"
	_pause_button.focus_mode = Control.FOCUS_NONE
	_pause_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_pause_button.process_mode = Node.PROCESS_MODE_ALWAYS
	var pause_empty := StyleBoxEmpty.new()
	for pause_state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		_pause_button.add_theme_stylebox_override(pause_state, pause_empty)
	_pause_button.position = top_rects[0].position
	_pause_button.size = top_rects[0].size
	_pause_button.pressed.connect(_pause_controller.toggle)
	_pause_button.draw.connect(_draw_pause_button)
	_pause_button.mouse_entered.connect(_pause_button.queue_redraw)
	_pause_button.mouse_exited.connect(_pause_button.queue_redraw)
	_pause_button.set_meta(&"hover_label", "暂停 (F10)")
	_canvas.add_child(_pause_button)
	_pause_button.visible = not _online_active
	if _online_active:
		_deck.start.disabled = true
	# The lobby supplies a lineup but leaves the reset seed in place.
	# Share one fresh seed across the match, preserving scripted seeds.
	if not _online_active and not CONTEXT.player_picks.is_empty() and CONTEXT.seed_value == DEFAULT_MATCH_SEED:
		_rng.randomize()
		CONTEXT.seed_value = _rng.seed
	else:
		_rng.seed = _seat_seed()
	_match.support_rng.seed = _seat_seed()
	_match.lethal_ai_pick.connect(_eliminate_ai)
	var roster := CMDS_KITS.playable_commanders()
	for i in _life.size():
		var pick := CMDS_KITS.pick_index(CONTEXT.commander_index if i == 0 else i)
		if i < CONTEXT.player_picks.size():
			pick = CMDS_KITS.pick_index(CONTEXT.player_picks[i], pick)
		if _online_active and i == 0:
			pick = CMDS_KITS.pick_index(CONTEXT.commander_index)
		elif _online_active:
			pick = CMDS_KITS.pick_index(ONLINE_MATCH.local_to_host(i, _online_my_slot))
		commanders.append(roster[pick])
		var seat := _match.new_seat(i, commanders[i])
		seat.commander_index = pick
		seat.kit = CMDS_KITS.new_state(commanders[i].id, i, _seat_seed())
		seat.events = []
		_seats.append(seat)
	_setup_crash_trace()
	time_left = _prep_time_limit()
	if not _start_prep():
		return
	resized.connect(_resize)
	_resize(true)
	if not _refresh_shop():
		return
	_prepare_enemies()
	if _match_ended:
		return
	_refresh_all()
	_deck.collapse(false)
	_hud.arrive()
	_banner.announce(BANNER.Phase.PREP, _round, _hud.CLOCK)
	EveUiAudio.play("round.prep")
	if TUNING.dev_enabled():
		_build_tuning_bar()
		if not _online_active: TUNING.start_fetch(self, false, Callable(self, "_on_tuning_refreshed"))
	if _online_active:
		_online_setup_network()
		_setup_online_room_controls()
	_write_crash_trace("battle_ready")


func _exit_tree() -> void:
	if is_instance_valid(_online_client):
		_online_client.stop()
	TUNING.set_online_lock(false)
	if _sim:
		_keywords.unbind_combat_hooks(_sim)
	# An abandoned battle has no successor to crossfade into. Release even
	# freshly queued layers on the persistent music host before mixer shutdown.
	if is_queued_for_deletion() and is_instance_valid(_score):
		_score.stop_all()
	# 离开战斗场景时释放跨场景常驻的舰船贴图/模型/材质缓存，避免连开多局后显存累积。
	EveSofCatalog.clear_texture_cache()
	EveShipModel.clear_cache()
	EveShipMaterial.clear_cache()


func _setup_crash_trace() -> void:
	_write_crash_trace("battle_ready")
	if _trace_timer != null:
		return
	_trace_timer = Timer.new()
	_trace_timer.name = "CrashTraceTimer"
	_trace_timer.wait_time = 1.0
	_trace_timer.autostart = true
	_trace_timer.timeout.connect(func() -> void: _write_crash_trace("tick"))
	add_child(_trace_timer)


## 写一份体积极小的现场快照；每行 key=value，崩溃报告直接用整段文本。
func _write_crash_trace(event: String) -> void:
	var f := FileAccess.open(CRASH_TRACE_PATH, FileAccess.WRITE)
	if f == null:
		return
	var phase := "prep"
	if _match_ended:
		phase = "ended"
	elif fighting:
		phase = "battle"
	elif _desk != null:
		phase = "auction"
	elif _online_active:
		phase = "online_" + String(_online_phase).to_lower()
	var visuals := -1
	var pooled := -1
	if is_instance_valid(_field) and is_instance_valid(_field.arena):
		var nodes: Dictionary = _field.arena.fx_ship_nodes()
		visuals = nodes.size()
		var vp: Variant = _field.get("_visual_pool")
		if typeof(vp) == TYPE_DICTIONARY:
			pooled = 0
			for bucket: Variant in (vp as Dictionary).values():
				if typeof(bucket) == TYPE_ARRAY:
					pooled += (bucket as Array).size()
	var sim_ships := -1
	if _sim != null and is_instance_valid(_sim):
		sim_ships = _sim.ships.size()
	f.store_line("written_at=%d" % int(Time.get_unix_time_from_system()))
	f.store_line("mono_ms=%d" % Time.get_ticks_msec())
	f.store_line("event=%s" % event)
	f.store_line("phase=%s" % phase)
	f.store_line("round=%d" % _round)
	f.store_line("fighting=%s" % str(fighting))
	f.store_line("in_overtime=%s" % str(in_overtime))
	f.store_line("combat_time=%.1f" % combat_time)
	f.store_line("sim_ships=%d" % sim_ships)
	f.store_line("allies=%d" % (_field.allies.size() if is_instance_valid(_field) else 0))
	f.store_line("hostiles=%d" % (_field.hostiles.size() if is_instance_valid(_field) else 0))
	f.store_line("units=%d" % _units.size())
	f.store_line("hand=%d" % _hand.size())
	f.store_line("online=%s" % str(_online_active))
	f.store_line("online_phase=%s" % _online_phase)
	f.store_line("visuals=%d" % visuals)
	f.store_line("pool=%d" % pooled)
	f.store_line("nodes=%d" % int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
	f.store_line("resources=%d" % int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)))
	f.store_line("tex_cache=%d" % EveSofCatalog.texture_cache_size())
	f.store_line("model_cache=%d" % EveShipModel.cache_size())
	if is_instance_valid(_field) and _field.has_method("shield_cache_count"):
		f.store_line("shield_patches=%d" % int(_field.shield_cache_count()))
	f.store_line("static_mem_kb=%d" % int(OS.get_static_memory_usage() / 1024))
	f.store_line("video_mem_mb=%.1f" % (Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0))
	f.store_line("texture_mem_mb=%.1f" % (Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0))
	f.store_line("fps=%.1f" % Engine.get_frames_per_second())
	f.close()


func _draw_top_icon_button(b: Button, icon_id: StringName, label: String, hot: bool, active := false) -> void:
	var ink := SURFACE.HOLO_ICE if hot else SURFACE.TEXT
	var face := Rect2(Vector2.ZERO, b.size).grow(-1.)
	SURFACE.holo_glass(b, face, ink, .26 if active else .16, 5., hot, .66 if active else .44)
	var q := b.size.y / 56.0
	var icon_rect := Rect2((b.size.x - 26. * q) * .5, 7. * q, 26. * q, 26. * q)
	SC_ICONS.draw_t2(b, icon_rect, icon_id, ink)
	b.draw_string(SURFACE.BOLD, Vector2(0., 47. * q), label, HORIZONTAL_ALIGNMENT_CENTER, b.size.x, roundi(13. * q), ink)


func _draw_settings_gear() -> void:
	var hot := _settings_button.is_hovered() or _settings_button.has_focus()
	_draw_top_icon_button(_settings_button, &"settings", "设置", hot)


func _draw_pause_button() -> void:
	var b := _pause_button
	if b == null:
		return
	var hot := b.is_hovered() or _paused
	var ink := SURFACE.HOLO_ICE if hot else SURFACE.TEXT
	var face := Rect2(Vector2.ZERO, b.size).grow(-1.)
	SURFACE.holo_glass(b, face, ink, .26 if _paused else .16, 5., hot, .66 if _paused else .44)
	var q := b.size.y / 56.0
	var c := Vector2(face.get_center().x, 20. * q)
	if _paused:
		SURFACE.solid(b, c + Vector2(1., 0.), [0, -8, 10, 0, 0, 8], ink, q)
	else:
		b.draw_rect(Rect2(c.x - 7.5 * q, c.y - 8. * q, 5. * q, 16. * q), ink)
		b.draw_rect(Rect2(c.x + 2.5 * q, c.y - 8. * q, 5. * q, 16. * q), ink)
	b.draw_string(SURFACE.BOLD, Vector2(0., 47. * q), "暂停", HORIZONTAL_ALIGNMENT_CENTER, b.size.x, roundi(13. * q), ink)


func _on_pause_changed(value: bool) -> void:
	_paused = value
	if _pause_button == null or not is_instance_valid(_pause_button):
		return
	var label := "继续 (F10)" if value else "暂停 (F10)"
	_pause_button.accessibility_name = label
	_pause_button.set_meta(&"hover_label", label)
	_pause_button.queue_redraw()


func _draw_skip() -> void:
	var button := _field.skip
	var ink := SURFACE.ACCENT if button.is_hovered() or button.has_focus() else SURFACE.TEXT
	var face := Rect2(Vector2.ZERO, button.size).grow(-2.)
	SURFACE.holo_glass(button, face, ink, .22, 4., button.button_pressed, .52)
	SC_ICONS.draw_t2(button, Rect2(face.get_center() - Vector2(16, 16), Vector2(32, 32)), &"skip", ink)


func is_modal_blocking_input() -> bool:
	if _online_exiting or (_settings != null and _settings.visible) or _picker != null or _fleet_panel_open \
			or (_online_cmdr_layer != null and _online_cmdr_layer.visible) or SEAT_PROFILE_PANEL.is_open() \
			or (is_instance_valid(_fleet_hud) and bool(_fleet_hud.get("_detail_open"))) \
			or get_node_or_null("/root/BugFeedbackDialog") != null:
		return true
	var focus := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	return focus is LineEdit or focus is TextEdit


func _sync_settings_input() -> void:
	# Block surface shortcuts (including S) while the settings layer and audio stay live.
	# Online banners and combat effects must keep advancing behind modal panels.
	var disable := _online_exiting or (not _online_active and (_settings.visible or _picker != null))
	_canvas.process_mode = PROCESS_MODE_DISABLED if disable else PROCESS_MODE_INHERIT
	_sync_upgrade_prompt()


func _input(event: InputEvent) -> void:
	if _online_exiting:
		get_viewport().set_input_as_handled()
		return
	if SEAT_PROFILE_PANEL.is_open():
		return
	# 局内舰队构成页（P4）打开时：页面自己处理 Esc/点击，对局输入整体让路
	if _fleet_panel_open:
		return
	if _picker:
		if LOBBY.SettingsMenu.is_cancel(event) or (event is InputEventMouseButton \
				and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT):
			get_viewport().set_input_as_handled()
			_close_picker()
		return
	if _armed_hand_ref.get("id") in CELL_TACTICS and event is InputEventMouseButton \
			and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
			and get_viewport().gui_get_hovered_control() == _field and not is_modal_blocking_input():
		var cell := arena.screen_to_cell(event.position)
		if cell.x >= 0:
			get_viewport().set_input_as_handled()
			play_hand_card(_ref_index(hand_cards(), _armed_hand_ref), cell, -1, event.position)
			return
	# Children see _input first. The exchange owns its entire phase, including the receipt.
	if _desk or not LOBBY.SettingsMenu.is_cancel(event):
		return
	if not _settings.visible:
		if _cancel_before_settings():
			get_viewport().set_input_as_handled()
			return
		# A focused shop card releases focus in its own _gui_input.
		var focus: Control = get_viewport().gui_get_focus_owner()
		if event.is_action_pressed("ui_cancel") and focus is DECK.CARD and focus in _deck.offers:
			return
		if _deck.shop_open and can_open_shop():
			_deck.toggle_shop()
			get_viewport().set_input_as_handled()
			return
	get_viewport().set_input_as_handled()
	_settings.toggle()


func _cancel_before_settings() -> bool:
	# 选指挥官阶段 Esc 不关闭选将界面（可由设置菜单盖在上面，关闭设置后恢复显示）。
	if _online_phase != "COMMANDER" and is_instance_valid(_online_cmdr_layer) and _online_cmdr_layer.visible:
		_online_cmdr_layer.hide()
		return true
	# A tactic dragged back over the hand has neither a field preview nor a sale zone.
	for card in _deck.hand:
		if card._press.is_finite():
			_field.cancel_drag()
			return true
	# Cover non-keyboard ui_cancel, pointer presses and previews without a pinned ship.
	if _tactical_rail._rack_idx >= 0:
		_tactical_rail.cancel_rack_drag()
	elif _field._start.is_finite() or _field._preview >= 0 or _deck.sale_zone.visible \
			or _armed_hand_index >= 0 or not _field._equip_checks.is_empty():
		cancel_card_target()
		_field.cancel_drag()
	elif _tactical_rail._mode != TACTICAL_RAIL.Mode.IDLE:
		_tactical_rail._show_mode(TACTICAL_RAIL.Mode.IDLE)
	elif _tactical_rail._expanded():
		_tactical_rail._toggle_draft()
	elif _commander_hud.is_selector_open():
		_commander_hud.set_selector_open(false)
	elif _inspector.selected >= 0:
		_inspector.dismiss()
	elif _inspector.hovered or _inspector.dossier.visible:
		_inspector.clear_preview()
	else:
		return false
	return true


func _resize(reset_pose := false) -> void:
	_canvas.fit(size)
	if _picker:
		_picker.fit(size)
	_inspector.dossier.layout()
	_field.frame_view(reset_pose)


func _combat_panel_contrast() -> void:
	_tactical_rail.modulate = Color.WHITE
	_commander_hud.modulate = Color.WHITE
	_deck.modulate = Color.WHITE
	if fighting:
		_deck.hand_layer.modulate = Color.WHITE


## P4 局内舰队构成：本局我方指挥官 id（供 HUD 读取当前指挥官对应的 active_plan）。
func fleet_commander_id() -> String:
	if commanders.is_empty():
		return ""
	return str(commanders[0].get("id", ""))


func _process(delta: float) -> void:
	if _online_exiting:
		return
	_sync_royalty_monument()
	_update_online_room_controls(delta)
	if _online_active:
		var locked := not fighting and not can_edit_prep()
		_field.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED if locked else Control.MOUSE_BEHAVIOR_INHERITED
	if _tuning_bar != null and is_instance_valid(_tuning_bar):
		_tuning_bar.visible = TUNING.dev_enabled() and not _online_active and not _match_ended
		_tuning_ui_t += delta
		if _tuning_ui_t >= 0.5:
			_tuning_ui_t = 0.0
			_tuning_label.text = TUNING.summary_text()
			if is_instance_valid(_tuning_sync_btn): _tuning_sync_btn.text = "重载本地" if TUNING.local_file_active else "同步线上"
	if TUNING.dev_enabled() and not _online_active:
		_tuning_local_t += delta
		if _tuning_local_t >= 1.0:
			_tuning_local_t = 0.0
			if TUNING.check_local_file(): _on_tuning_refreshed(true)
	if TUNING.dev_enabled() and not TUNING.local_file_active and not _online_active and not fighting and not _match_ended:
		_tuning_poll += delta
		if _tuning_poll >= 5.0:
			_tuning_poll = 0.0
			TUNING.start_fetch(self, false, Callable(self, "_on_tuning_refreshed"))
	if _match_ended or _desk or (not _online_active and (_settings.visible or _picker or _fleet_panel_open)):
		return
	if fighting:
		_combat_panel_contrast()
		if _sim.finished:
			arena.advance_hit_feedback(delta)
			if _field.advance_volley(delta):
				_apply_loss(true)
			_result_age += delta
			var prior_left := _result_left
			_result_left -= delta
			# The director can extend the hold without moving the impact.
			var after_contact := _result_age - FIELD.CONTACT
			if after_contact >= -BANNER.RESULT_LEAD:
				_banner.resolve_round(_result_title(), _local_winner(), after_contact, _result_left)
			if prior_left > BANNER.RESULT_EXIT and _result_left <= BANNER.RESULT_EXIT:
				_hud.depart()
				_deck.slide(false, Vector2.ZERO, 0., .42)
			if _result_left <= 0.:
				_advance_round()
		else:
			_advance_combat(delta)
		return
	if _online_active and _online_tick(delta):
		return
	arena.advance_hit_feedback(delta)
	var prior := time_left
	time_left = maxf(0, time_left - delta)
	var second := ceili(time_left)
	if second > 0 and second <= 5 and second < ceili(prior):
		EveUiAudio.play("round.count%d" % second if second <= 3 else "round.tick")
	if ceili(prior * 10) != ceili(time_left * 10):
		_hud.queue_redraw()
	if time_left <= 0:
		if _online_active:
			_online_prep_timer_end()
		else:
			_on_battle()


# Scene tools can replace the formation or edit the wallet directly. Import
# at the boundary of each action, and publish changes before refreshing UI.
func _sync_seat0_in() -> Dictionary:
	var s := _seats[0]
	s.units = _units
	s.hand = _hand
	s.offers = _offers
	s.shop_locked = shop_locked
	s.round = _round
	s.level = _level
	s.coins = _energy
	s.energy = _energy
	s.free_rerolls = _free_rerolls
	s.hp = _life[0]
	if not fighting and not _desk:
		_capacity_before_action = _match.board_capacity(s)
	return s


func _sync_royalty_monument() -> void:
	if _royalty_monument == null or not is_instance_valid(_royalty_monument) or not _royalty_monument.has_method("sync_display"): return
	if _seats.is_empty() or _units == null: return
	var s: Dictionary = _seats[0]
	var has_amarr := _units.any(func(u): return _match._faction(u) == "艾玛")
	var show_it := not _match_ended and _desk == null and has_amarr
	_royalty_monument.sync_display(show_it, int(s.get("amarr_royalty", 0)))


static func prep_time_for_round(round_no: int) -> float:
	var r := maxi(1, round_no)
	if r <= PREP_SCHEDULE.size():
		return float(PREP_SCHEDULE[r - 1])
	return PREP_TIME_LATE


static func battle_time_for_round(round_no: int) -> float:
	var r := maxi(1, round_no)
	if r <= 3:
		return BATTLE_TIME_EARLY
	if r <= 10:
		return BATTLE_TIME_MID
	return BATTLE_TIME_LATE


func _prep_time_limit() -> float:
	return prep_time_for_round(_round)


func _battle_time_limit() -> float:
	# 开发调参的 battleTimeLimit 只在确实改离默认 45s 时才覆盖分段时限；
	# 线上默认值 45s 不再把 R4+ 的 60/75s 压回去。
	if TUNING.is_active() and TUNING.has_battle_time_override():
		return TUNING.battle_time_limit()
	return battle_time_for_round(_round)


func _overtime_speed() -> float:
	var progress := 1.0 - clampf(overtime_left / EveBattleSimulator.OVERTIME_SECONDS, 0.0, 1.0)
	return lerpf(EveBattleSimulator.OVERTIME_SPEED_START,
			EveBattleSimulator.OVERTIME_SPEED_END, progress)


func _begin_overtime() -> void:
	if in_overtime:
		return
	in_overtime = true
	_overtime_accum = 0.0
	overtime_left = EveBattleSimulator.OVERTIME_SECONDS
	if _sim:
		_sim.set_overtime(true)
	_hud.queue_redraw()


func _build_tuning_bar() -> void:
	if is_instance_valid(_tuning_bar): return
	var panel := ColorRect.new()
	panel.name = &"TuningQuickBar"
	panel.color = Color(0.04, 0.08, 0.14, 0.80)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.position = Vector2(24, 16)
	panel.size = Vector2(286, 56)
	add_child(panel)
	panel.visible = not _online_active
	_tuning_bar = panel
	var b_open := Button.new()
	b_open.text = "节奏调参"
	b_open.tooltip_text = "打开网页版「舰船属性与战斗节奏快调」（改完保存到服务器，游戏内自动同步）"
	b_open.position = Vector2(6, 5)
	b_open.size = Vector2(96, 25)
	b_open.add_theme_font_size_override("font_size", 13)
	b_open.pressed.connect(func(): OS.shell_open(TUNING.PAGE_URL))
	panel.add_child(b_open)
	var b_sync := Button.new()
	_tuning_sync_btn = b_sync
	b_sync.text = "重载本地"
	b_sync.tooltip_text = "本地文件模式：立即重读本机调参文件；非本地模式：拉取线上参数"
	b_sync.position = Vector2(106, 5)
	b_sync.size = Vector2(64, 25)
	b_sync.add_theme_font_size_override("font_size", 13)
	b_sync.pressed.connect(func():
		if TUNING.local_file_active:
			_on_tuning_refreshed(TUNING.force_reload_local_file())
			return
		_tuning_label.text = "正在拉取线上调参…"
		TUNING.start_fetch(self, true, Callable(self, "_on_tuning_refreshed"))
	)
	panel.add_child(b_sync)
	var hint := Label.new()
	hint.text = "改参仅单机生效"
	hint.position = Vector2(176, 7)
	hint.size = Vector2(108, 22)
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color(0.65, 0.78, 0.92))
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(hint)
	_tuning_label = Label.new()
	_tuning_label.text = TUNING.summary_text()
	_tuning_label.position = Vector2(6, 31)
	_tuning_label.size = Vector2(276, 22)
	_tuning_label.add_theme_font_size_override("font_size", 12)
	_tuning_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.45))
	_tuning_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(_tuning_label)


func _on_tuning_refreshed(changed: bool) -> void:
	if _online_active or not TUNING.dev_enabled() or not is_instance_valid(_match):
		if is_instance_valid(_tuning_label): _tuning_label.text = TUNING.summary_text()
		return
	_match.refresh_tuning_cards()
	var display_keys := ["shield", "armor", "hull", "hp", "atk", "atk_armor", "dmg_shield", "dmg_armor", "atk_speed", "atk_interval", "dps", "range", "speed"]
	for u in _units:
		var fresh: Dictionary = ADAPTER.find_card(str(u.get("id", "")))
		if fresh.is_empty(): continue
		for k in display_keys: u[k] = fresh[k]
		var d := SkillMeta.design(str(u.get("id", "")))
		if not d.is_empty():
			u["t2_name"] = d.get("t2_name", u.get("t2_name", ""))
			u["break_type"] = d.get("break_type", u.get("break_type", "T2"))
	if changed and not fighting and is_instance_valid(_field) and not bool(_field.get("_dragging")):
		_field.stage()
	if is_instance_valid(_tactical_rail): _sync_rail()
	if is_instance_valid(_tuning_label): _tuning_label.text = TUNING.summary_text()


func _prep_unavailable() -> bool:
	return _match_ended or _online_exiting or _life[0] <= 0 or fighting or _desk != null


func can_edit_prep() -> bool:
	if _prep_unavailable():
		return false
	if not _online_active:
		return true
	return _online_started_once and not _online_prep_timeout_sent and time_left > 0.0 \
			and int(_seats[0].get("started_round", 0)) >= _round \
			and (_online_phase == "PREP" or _online_phase == "QUEUE")


func _prep_blocked() -> bool:
	return not can_edit_prep()


## 右下能量/商店开关：备战与战斗期间都显示、可点开（抢头彩、结算、死亡等除外）。
func can_open_shop() -> bool:
	if _match_ended or _online_exiting or _desk != null or _life.is_empty() or _life[0] <= 0:
		return false
	if can_edit_prep():
		return true
	return fighting


## 战斗期间只放开单机商店的打开、买牌、刷新与锁定；放牌/卖牌/技能等仍只在备战可用。
func can_trade_shop() -> bool:
	if can_edit_prep():
		return true
	return fighting and not _online_active and not _match_ended and not _online_exiting \
		and _desk == null and not _life.is_empty() and _life[0] > 0


func _lock_r1_commander() -> void:
	if _online_active and _round == 1:
		_r1_commander_locked = true
		_update_online_room_controls(0.0)


func _sync_seat0_out() -> bool:
	var s := _seats[0]
	# Shared deployment and merge callbacks can record a ship on any kit.
	if _online_active and s.kit.id != CMDS_KITS.MIMIC:
		s.kit.last_ship = ""
	var previous_level := _level
	_energy = s.coins
	s.energy = _energy
	_level = s.level
	_free_rerolls = s.free_rerolls
	_life[0] = s.hp
	# HP trades settle synchronously. Stop the caller before it stages more UI
	# or starts another action on the salvaged fleet.
	if _life[0] <= 0:
		if _online_active and not fighting:
			_online_push_fleet(true)
			return false
		_advance_round()
		return false
	# Publish paid and effect-driven promotions once, before the next rail snapshot.
	if _level > previous_level and not fighting and not _desk:
		_support_minimized = false
		_commander_promoted(_match.board_capacity(s) - _capacity_before_action)
	return true


func _commander_promoted(cap_delta: int) -> void:
	if not is_inside_tree():
		return
	var awakening := _level == 6
	if awakening and is_instance_valid(_audio_director):
		_audio_director.play_event("commander_awakening", {"cmd_id":_seats[0].kit.id})
	if is_instance_valid(_field):
		var probes := _field._probes as COMMAND_PROBE
		if is_instance_valid(probes):
			probes.level_up_fx(_level, awakening)
	if is_instance_valid(_commander_hud):
		_commander_hud.level_up_fx(_level, awakening, cap_delta)
	if is_instance_valid(_hud) and _hud.is_node_ready():
		_hud.promoted(0, _level)
	if is_instance_valid(_deck) and _deck.is_node_ready():
		_deck.upgraded()


func _start_prep() -> bool:
	if _prep_unavailable():
		return false
	cancel_card_target()
	var s := _sync_seat0_in()
	_begin_seat_round(s, _rng)
	if s.hp > 0:
		_begin_commander_round(s)
	return _sync_seat0_out()


func seat_display_name(i: int) -> String:
	if _online_active and i >= 0 and i < _seats.size():
		var display := str(_seats[i].get("display_name", ""))
		if not display.is_empty():
			return display
	return CONTEXT.seat_name(i)


func commander_portrait(seat: int) -> int:
	return _seats[seat].commander_index


func _begin_seat_round(s: Dictionary, rng: RandomNumberGenerator) -> void:
	# Support and keyword listeners also read last_win during round start.
	s.last_win = s.get("settled_round", -1) == _round - 1 and s.get("last_win", false)
	# Match resets temporary state before support replays. Native prep then stacks on them.
	_match.on_round_start(s, _round, rng)
	if s.hp > 0:
		_keywords.on_prep_start(s, rng)


func _begin_commander_round(s: Dictionary) -> void:
	if s.hp <= 0 or s.get("eliminated", false):
		return
	var won: bool = s.get("settled_round", -1) == _round - 1 and s.get("last_win", false)
	# The kit pays for its own AI auto-cast against this seat's live wallet.
	CMDS_KITS.bind_match(s.kit, _match)
	var casts := int(s.kit.casts)
	var secrets := int(s.kit.played)
	CMDS_KITS.begin_round(s.kit, s.units, _round, s.level, won, s.armory)
	if s.seat > 0:
		if s.kit.casts > casts and CMDS_KITS.KITS[s.kit.id].skill.has("card_id"):
			_publish_commander_card(s, CMDS_KITS._hand_card(s.kit, false))
		for i in range(secrets, s.kit.played):
			_publish_commander_card(s, CMDS_KITS._hand_card(s.kit, true))
	_match.deliver_commander_rewards(s)
	if s.seat == 0:
		CMDS_KITS.sync_hand(s.kit, s.tactics, true)
	if s.seat > 0 and s.kit.id in [CMDS_KITS.MERCHANT, CMDS_KITS.MIMIC]:
		for i in range(s.tactics.size()-1, -1, -1):
			if s.tactics[i].id in ["small_invest","invest_genius"]:
				_match.use_tactic(s, i, -1, _rng)
		CMDS_KITS.sync_fleet(s.kit, s.units)
		if s.kit.cards > 0 and CMDS_KITS.play_secret(s.kit, s.units):
			_publish_commander_card(s, CMDS_KITS._hand_card(s.kit, true))
			_match.deliver_commander_rewards(s)


func _publish_commander_card(s: Dictionary, token: Dictionary) -> void:
	var played := int(s.get("tactics_this_round", 0))
	MATCH_SYSTEMS.SUPPORT_FX.on_tactic_played(_match, s.seat, token.id, {}, {"seat":s, "rng":_rng, "token":token})
	# Count a multi-hit effect once, including when a support already resonated.
	if s.get("tactics_this_round", 0) == played:
		KEYWORD_ENGINE._ensure(s)
		s.tactics_this_round += 1
		KEYWORD_ENGINE._resonate(s, "谐波", {"target":-1, "strategy":false, "core":false})


func _on_selector_opened() -> void:
	if _prep_blocked():
		return
	_inspector.clear_preview()
	_inspector.dismiss()
	cancel_card_target()
	_tactical_rail._show_mode(TACTICAL_RAIL.Mode.IDLE)
	_support_minimized = true
	_sync_rail()


func _play_protocol(card: Dictionary, branch: String) -> void:
	# A cancelled or stale chooser must never spend a different copy.
	var idx := _ref_index(_seats[0].tactics, card)
	_play_tactic(idx, -1, Vector2.INF, branch)


func _play_commander_card(s: Dictionary, token: Dictionary, screen: Vector2, branch: String) -> void:
	if _prep_blocked():
		return
	var kit: Dictionary = s.kit
	if token.commander_id != kit.id or kit.round != _round or _ref_index(s.tactics, token) < 0:
		return
	var secret: bool = token.effect.kind == "commander_secret"
	if secret and token.id == "protocol" and branch.is_empty():
		_deck.settle_gain(token)
		_commander_hud.open_protocol(token)
		return
	var levels := _units.map(func(unit: Dictionary) -> int: return int(unit.get("level", 1)))
	if secret:
		var choice: String = branch if token.id == "protocol" else token.id
		if not CMDS_KITS.play_secret(kit, _units, choice):
			_reject("没有可用的协议或符合条件的友舰")
			return
	else:
		var cost := CMDS_KITS.active_cost(kit)
		if not _match._affordable(s, cost):
			_reject("能量不足")
			return
		if token.expires != _round or not CMDS_KITS.can_cast(kit, _units):
			_reject("技能已使用或尚未部署友舰")
			return
		if cost > 0 and not _match.spend(s, cost):
			_reject("能量不足")
			return
		if not CMDS_KITS.cast_active(kit, _units):
			return
	_lock_r1_commander()
	s.tactics.remove_at(_ref_index(s.tactics, token))
	_publish_commander_card(s, token)
	_match.deliver_commander_rewards(s)
	if not _sync_seat0_out():
		return
	_audio_director.on_commander_skill(kit.id, secret)
	_commander_hud.react("cast")
	# Only the secrets have localized entries in the round log's catalog.
	_telemetry_ui.record_tactic(str(token.id if secret else token.name), _round)
	var origin := _deck.play_effect(token, token.duplicate(true), screen)
	_field.stage()
	for i in _units.size():
		if _units[i].get("level", 1) > levels[i]:
			_inject(i, token.name, false, origin)
	if kit.id == CMDS_KITS.MOTHERHIVE:
		_trigger_fx.play_keyword(Vector3.ZERO, token.name, "")
	_refresh_all()


func _on_forging_opened() -> void:
	_audio_director.on_forging_opened()


func _on_support_draft_opened(quality: int) -> void:
	if not _desk and not fighting:
		_commander_hud.set_selector_open(false)
		_inspector.clear_preview()
		_inspector.dismiss()
		if _telemetry_ui.expanded:
			_telemetry_ui.set_expanded(false)
		_audio_director.on_support_draft_opened(str(quality))


func _refresh_shop(automatic := true) -> bool:
	if _prep_unavailable() and not (fighting and can_trade_shop()):
		return false
	var s := _sync_seat0_in()
	_offers.assign(_match.roll_shop(_level, SHOP_SLOTS, _rng, commanders[0].flow, [], EFFECT_TABLE.shop_pool()))
	_match.on_shop_refresh(s, _offers, _rng, automatic)
	return _sync_seat0_out()


func _play_events(s: Dictionary, fleet: Array) -> void:
	if s.events.is_empty():
		return
	var cues: Array = []
	var royalty_events: Array = []
	for event: Dictionary in s.events:
		var tag: String = event.get("tag", "")
		# 基础接触已有武器音效、命中与数字。
		if tag == "普攻":
			continue
		var idx := int(event.get("unit_index", -1))
		var empire := str(s.get("commander", {}).get("empire", ""))
		if idx >= 0 and idx < s.units.size():
			empire = s.units[idx].get("faction_cn", empire)
		match event.get("kind", "keyword"):
			"t2_upgrade":
				_audio_director.on_t2_upgrade(empire, tag == "REFIT")
			"resonance":
				_audio_director.on_resonance_pulse(empire, cues.size())
			"keyword", "royalty":
				_audio_director.on_keyword_trigger(tag, empire, cues.size())
			"equip_proc":
				pass
			_:
				continue
		cues.append(event)
		if event.get("kind", "") == "royalty" and not (event.get("target_indices", []) as Array).is_empty():
			royalty_events.append(event)
	_trigger_fx.play_batch(cues, fleet)
	_spawn_royalty_meteors(s, fleet, royalty_events)
	s.events.clear()


## 艾玛皇权分配等级时，从皇权纪念碑向每艘被赋予等级的舰船发出金色流星（同一艘船同批合并）。
func _spawn_royalty_meteors(s: Dictionary, fleet: Array, royalty_events: Array) -> void:
	if _royalty_meteor_fx == null or royalty_events.is_empty() or s.get("seat", 0) != 0:
		return
	# 注意：战斗首帧 _play_events 早于纪念碑淡入（visible 尚为 false），不做 visible 拦截；
	# 流星本身有 base_delay，起飞时碑顶金标已显示。
	if _royalty_monument == null or not is_instance_valid(_royalty_monument):
		return
	var amounts := {}
	var order: Array[int] = []
	for event: Dictionary in royalty_events:
		for idx_v in event.get("target_indices", []):
			var idx := int(idx_v)
			if idx < 0 or idx >= fleet.size():
				continue
			if not amounts.has(idx):
				amounts[idx] = 0
				order.append(idx)
			amounts[idx] = int(amounts[idx]) + maxi(0, int(event.get("delta_level", 0)))
	if order.is_empty():
		return
	var banner_wait := maxf(0.0, BANNER.DURATION - _banner.age) if _banner.phase == BANNER.Phase.BATTLE else BANNER.DURATION
	var base_delay := (maxf(_combat_intro, banner_wait) + 0.3) if fighting else 0.2
	var from_world: Vector3 = _royalty_monument.crown_world() if _royalty_monument.has_method("crown_world") \
			else _royalty_monument.global_position + Vector3(0.0, 16.0, 0.0)
	var items: Array = []
	for idx in order:
		var ship: Variant = fleet[idx]
		var visual: Node = arena.get_ship_visual(int(ship.get("id"))) if ship != null else null
		var world_pos := Vector3.INF
		if visual != null and visual.has_method("fx_center_world"):
			world_pos = visual.fx_center_world()
		elif ship is Node3D and is_instance_valid(ship):
			world_pos = (ship as Node3D).global_position
		if world_pos == Vector3.INF and visual == null:
			continue
		var amount := maxi(1, int(amounts[idx]))
		var target_id := -1
		var held := 1
		var has_level := false
		if ship != null and is_instance_valid(ship):
			var sid_v: Variant = ship.get("id")
			target_id = int(sid_v) if sid_v != null else -1
			has_level = int(ship.get_meta(&"starchess_level", 0)) > 0
			held = maxi(1, int(ship.get_meta(&"starchess_level", 1)) - amount)
		items.append({"visual": visual, "world": world_pos, "amount": amount,
				"target_id": target_id, "_held": held, "_has_level": has_level})
	# 只有流星真的会起飞时才按住等级数字，避免特效被跳过时显示卡在旧等级。
	if from_world == Vector3.INF or items.is_empty():
		return
	# 节奏对齐：等级数字在流星飞行期间先按住为发放前的值，等流星落地那一刻再跳级并弹 +N。
	if is_instance_valid(arena.unit_hud):
		for it: Dictionary in items:
			if int(it.get("target_id", -1)) >= 0 and bool(it.get("_has_level", false)):
				arena.unit_hud.hold_level(int(it["target_id"]), int(it.get("_held", 1)))
	_royalty_meteor_fx.play_meteors(from_world, items, base_delay, 0.16)


## 流星落地：放开该舰船被按住的等级显示，HUD 自行检测到等级变化后播放 +N 级与徽章跳字。
func _on_royalty_meteor_landed(target_id: int, _amount: int) -> void:
	if target_id < 0 or not is_instance_valid(arena) or not is_instance_valid(arena.unit_hud):
		return
	arena.unit_hud.release_level_hold(target_id)


func _on_skill_event(event: Dictionary) -> void:
	if event.kind not in ["start", "begin"] or bool(event.get("extend", false)):
		return
	var ship: EveShip = _sim._ship_by_id.get(event.source_id)
	if not ship or not ship.alive:
		return
	var milestone := int(event.get("milestone", ship.get_meta(&"starchess_level", 0)))
	if milestone >= 10:
		var card: Dictionary = ship.get_meta(&"sc_card_ref", {})
		_audio_director.on_evolved_cast(ship.ship_key, card.get("faction_cn", ""), milestone)


func _collect_ui_occluders(journal: TELEMETRY = null, omit_inspector := false, omit_hand := false) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if _desk != null or not is_inside_tree():
		return out
	var canvas_xf := _canvas.get_global_transform_with_canvas()
	out.append(canvas_xf * _top_btn_rects()[1].grow(4.))
	if _hud.is_visible_in_tree():
		out.append(canvas_xf * Rect2(784, 8, 352, 92))
		out.append(canvas_xf * _hud.RIGHT_RAIL)
	out.append_array(_field.probe_occluder_rects())
	out.append_array(_tactical_rail.get_occluder_rects())
	out.append_array(_commander_hud.get_occluder_rects())
	# The journal wraps this provider while attached and restores it on exit.
	if journal:
		out.append_array(journal.get_occluder_rects())
	if _deck.is_visible_in_tree():
		if _deck.shop_open and _deck.shop_layer.is_visible_in_tree():
			for offer in _deck.offers:
				if offer.is_visible_in_tree():
					out.append(offer.get_global_rect().grow(6.))
		if not omit_hand and _deck.hand_layer.is_visible_in_tree():
			for card in _deck.hand:
				if card.is_visible_in_tree() and not card.ship.is_empty():
					out.append(card.get_global_rect().grow(4.))
		for ctl in [_deck.upgrade, _deck.reroll, _deck.start, _deck.toggle, _deck.wallet,
				_deck.lock_shop, _deck.fleet, _deck.previous, _deck.next, _deck.hand_button, _deck.sale_zone, _deck.shop_box, _deck.prob_box]:
			if is_instance_valid(ctl) and ctl.is_visible_in_tree():
				out.append(ctl.get_global_rect().grow(4.))
	var panels := [_field.skip, _field._survivors, _online_dissolve_btn, _online_cmdr_panel]
	if not omit_inspector:
		panels.append_array([_inspector, _inspector.dossier, _inspector._outgoing])
	for panel in panels:
		if is_instance_valid(panel) and panel.is_visible_in_tree():
			out.append(panel.get_global_rect().grow(4.))
	return out


func _inspector_obstacles() -> Array[Rect2]:
	return _collect_ui_occluders(_telemetry_ui, true)


func _sync_rail(publish := true) -> void:
	if _match_ended:
		return
	_tactical_rail.visible = _desk == null
	_commander_hud.visible = _desk == null
	if is_instance_valid(_telemetry_ui):
		_telemetry_ui.visible = _desk == null
	if _desk:
		return
	var s := _seats[0]
	var awakening_hive: bool = s.kit.id == CMDS_KITS.MOTHERHIVE and _level == 6 and not s.kit.awakened
	CMDS_KITS.sync_fleet(s.kit, _units, _level)
	if awakening_hive and not fighting and _ref_index(_units, s.kit.hive) >= 0:
		_field.stage()
	_match.deliver_commander_rewards(s)
	if not fighting:
		CMDS_KITS.sync_hand(s.kit, s.tactics, true)
	# Transfer the unique fitting once. Normal mount, recall, salvage and
	# merge paths then own the same item, just like a forged module.
	if not s.kit.link.is_empty():
		s.armory.append(s.kit.link)
		s.kit.link = {}
	_commander_hud.set_combat_locked(fighting)
	_commander_hud.sync_state(CMDS_KITS.snapshot(s.kit, _units))
	var snapshot := _match.build_ui_snapshot(s)
	snapshot.round = _round
	snapshot.shop_open = _deck.shop_open
	snapshot.support_minimized = _support_minimized or fighting
	for i in _units.size():
		snapshot.deployed_units[i].range = _units[i].get("range", 1)
		snapshot.deployed_units[i].no_equipment = _units[i].get("no_equipment", false)
	_tactical_rail.set_combat_locked(fighting)
	if not _pending_forge.is_empty() and not _forge_valid():
		cancel_card_target()
	_tactical_rail.sync_state(snapshot)
	if publish and not fighting:
		_publish_hand(false)
	_sync_upgrade_prompt()


func _publish_hand(force_refresh: bool, reveal_last := false, excluded: Dictionary = {}) -> void:
	var current := hand_cards()
	var changed := current.size() != _presented_hand.size()
	var added: Array = []
	for i in current.size():
		var card: Dictionary = current[i]
		if not changed and not is_same(card, _presented_hand[i]):
			changed = true
		if not is_same(card, excluded) and not is_same(card, _auction_lot) and _ref_index(_presented_hand, card) < 0:
			added.append(card)
	_presented_hand = current
	_deck.sync_gains(current, added)
	if not _auction_lot.is_empty():
		# Keep the prize in view even if a tactic or fitting follows it onto another page.
		reveal_last = false
	elif not added.is_empty() and not reveal_last and _deck.transfer_card.is_empty() and not _deck.sale_zone.visible:
		var latest := _ref_index(current, added.back())
		reveal_last = latest >= _deck.PAGE * (_deck.page + 1) and latest == current.size() - 1
	if force_refresh or changed:
		_deck.refresh(reveal_last)


func _refresh_all(reveal_last := false, excluded: Dictionary = {}) -> void:
	if _match_ended:
		return
	# A direct match effect can enqueue a draft before the usual action sync.
	var s := _seats[0]
	if not fighting and not _desk and (s.hp <= 0 or (s.level > _level and not s.pending_support_drafts.is_empty())):
		if not _sync_seat0_out():
			return
	_sync_seat0_in()
	_sync_rail(false)
	if fighting or _desk:
		_deck.refresh(reveal_last)
	else:
		_publish_hand(true, reveal_last, excluded)
	_hud.refresh()
	_sync_upgrade_prompt()
	_field.queue_redraw()
	if not _desk:
		_play_events(_seats[0], _field.allies)


func _cap() -> int:
	var tier := clampi(_level, 1, BOARD_CAP.size())
	return int(BOARD_CAP[tier - 1]) + int(_seats[0].capacity_bonus)


func _level_cost() -> int:
	_seats[0].level = _level
	return _match.upgrade_cost(_seats[0])


# 当前回合玩家能量收入（阶段递增；不含支援/天赋等额外来源）。
func energy_income(round_no: int) -> int:
	return MATCH_SYSTEMS.energy_income(round_no)


# 升级按钮不再常驻商店：只有备战中、未满级且能量足够时，才在指挥官头像上方弹出提示牌。
func _sync_upgrade_prompt() -> void:
	if not is_instance_valid(_commander_hud) or not _commander_hud.is_node_ready() or _seats.is_empty():
		return
	var level := clampi(_level, 1, BOARD_CAP.size())
	var quote: Dictionary = _seats[0].duplicate()
	quote.level = level
	quote.coins = _energy
	quote.energy = _energy
	var cost := _match.upgrade_cost(quote)
	var maxed := cost < 0 or level >= BOARD_CAP.size()
	var settings_open := is_instance_valid(_settings) and _settings.visible
	var allowed := not _prep_blocked() and not settings_open and _picker == null \
			and not _commander_hud.is_selector_open()
	var affordable := not maxed and _match._affordable(quote, cost)
	var need := 0
	if not maxed:
		var base: Dictionary = quote.duplicate()
		base.xp = 0
		need = _match.upgrade_cost(base)
	var next_level := mini(level + 1, BOARD_CAP.size())
	var cap_delta := 0
	if not maxed:
		cap_delta = int(BOARD_CAP[next_level - 1]) - int(BOARD_CAP[level - 1])
	_commander_hud.set_upgrade_offer({
		"show": allowed and affordable,
		"level": level,
		"next": next_level,
		"cost": maxi(0, cost),
		"xp": int(quote.get("xp", 0)),
		"need": maxi(0, need),
		"cap_delta": cap_delta,
	})


func shop_cost(idx: int) -> int:
	var base_price := SHIP_COST
	if idx >= 0 and idx < _offers.size() and _offers[idx].get("is_effect_card", false):
		base_price = int(_offers[idx].get("buy_cost", SHIP_COST))
	return _match.shop_cost(_seats[0], idx, base_price)


func deployed(id: String) -> bool:
	return _units.any(func(unit): return unit.id == id and (not unit.get("summon", false) \
			or MATCH_SYSTEMS.is_motherhive(unit)))


func _reject(msg: String, cell := Vector2i(-1, -1), sound := "ui.reject") -> void:
	EveUiAudio.play(sound)
	_show_rejection(msg, cell)


func _show_rejection(reason: String, cell := Vector2i(-1, -1)) -> void:
	# Match-system failures also arrive here. Never forward arbitrary prose to the field.
	_warning_icons = []
	var message := ""
	match reason:
		"能量不足":
			_warning_icons = [&"energy", &"arrow_down"]
		"请先解锁商店":
			_warning_icons = [&"lock", &"warning"]
		"舰船已售罄":
			_warning_icons = [&"shop_open", &"empty_slot"]
		"编队已满":
			_warning_icons = [&"overcap", &"warning"]
		"需要我方空格", "仅可在我方区域部署":
			_warning_icons = [&"deploy", &"ally", &"empty_slot"]
		"请选择舰船", "请选择其他舰船", "请拖至我方舰船":
			_warning_icons = [&"fleet", &"target", &"ally"]
		"装备槽已满":
			_warning_icons = [&"overcap", &"equip_slot"]
		"无法拆卸":
			_warning_icons = [&"lock", &"equip_slot"]
		"暂无舰船":
			_warning_icons = [&"fleet", &"empty_slot"]
		"装备不存在", "未知装备", "装备或目标不存在", "目标不存在", "舰船不存在", "策略牌不存在", "装备或舰船已变化":
			_warning_icons = [&"hand", &"target", &"refresh_pip"]
		"没有可用的协议或符合条件的友舰":
			_warning_icons = [&"protocol", &"ally", &"warning"]
		"技能已使用或尚未部署友舰":
			_warning_icons = [&"hand", &"skill", &"used"] if not _units.is_empty() else [&"fleet", &"empty_slot"]
		"无法铸造成该装备":
			_warning_icons = [&"hand", &"merge", &"warning"]
		"此单位不可穿戴装备":
			_warning_icons = [&"fleet", &"equip_slot", &"warning"]
		"当前目标或资源不满足条件":
			_warning_icons = [&"hand", &"target", &"warning"]
		"本回合贷款逾期，无法部署":
			_warning_icons = [&"coin", &"lock", &"warning"]
		"唯一装备不可重复穿戴":
			_warning_icons = [&"equip_slot", &"lock", &"warning"]
		"仅加达里舰船可穿戴":
			_warning_icons = [&"equip_slot", &"ally", &"warning"]
		"仅1-3阶", "仅远程", "势力不符", "本轮已有预言", "皇权等级不足":
			_warning_icons = [&"warning", &"lock"]
		MATCH_SYSTEMS.HIVE_SALE_REASON, "召唤单位不可出售", "该单位不可出售":
			_warning_icons = [&"sell", &"unsellable"]
		"能量已满":
			_warning_icons = [&"energy", &"overcap"]
		_:
			_warning_icons = [&"hand", &"warning"]
	_field.accessibility_description = reason
	_field.reject(message, cell)


func _draw_warning_icons() -> void:
	# Reuse the field's warning lifetime, invalid-cell flash and dismissal on stage changes.
	var timer := _field._warning
	if fighting or _warning_icons.is_empty() or not timer or timer.is_stopped() or not _field._rejection.is_empty():
		return
	var enter := 1. - pow(1. - clampf((timer.wait_time - timer.time_left) / .20, 0., 1.), 5.)
	var alpha := enter * smoothstep(0., .26, timer.time_left)
	var y := roundf(726. + (1. - enter) * 6.)
	var x := 960. - 16. - 14. * (_warning_icons.size() - 1)
	for i in _warning_icons.size():
		var key: StringName = _warning_icons[i]
		var rect := Rect2(x, y - 16., 32., 32.) if i == 0 else Rect2(x + 40. + (i - 1) * 28., y - 11., 22., 22.)
		var tint := Color(Color.WHITE if i == 0 else SURFACE.RED, alpha)
		if key in SC_ICONS._T2_IDS:
			SC_ICONS.draw_t2(_field, rect, key, tint)
		elif key in SC_ICONS._T3_IDS:
			SC_ICONS.draw_t3(_field, rect, key, tint)


func _on_buy(idx: int) -> void:
	if not can_trade_shop() or not _deck.shop_open or idx < 0 or idx >= _offers.size():
		return
	var s := _sync_seat0_in()
	var bought_offer: Dictionary = _offers[idx].duplicate(true)
	var is_fx: bool = bought_offer.get("is_effect_card", false)
	if bought_offer.is_empty() or (not is_fx and _match.pool.get(bought_offer.id, 0) == 0):
		_reject("舰船已售罄")
		return
	# buy_ship rechecks price and reserves a print before spending. It also
	# handles credit, purchase streaks and rebates from active supports.
	var receipt := {}
	if not _match.buy_ship(s, idx, _rng, receipt):
		_reject("能量不足", Vector2i(-1, -1), "shop.insufficient")
		return
	_lock_r1_commander()
	if idx < s.shop_discounts.size():
		s.shop_discounts[idx] = 0
	if not _sync_seat0_out():
		return
	if is_fx:
		_deck.purchase_effect(idx)
	else:
		_deck.purchase(idx, receipt.card)
	# 商店即买即补：买走一格舰船或效应牌后，该格马上补刷另一张新卡，不留「已售罄」或空槽。
	_restock_offer_slot(idx, bought_offer)
	if is_instance_valid(_commander_hud):
		_commander_hud.react("order")
	EveUiAudio.play("shop.buy")
	if is_fx:
		_refresh_all()
		if idx < _deck.offers.size() and not _offers[idx].is_empty():
			_deck.offers[idx].deal(0.06)
	else:
		_refresh_all(true, receipt.card)


func _restock_offer_slot(idx: int, prev_offer: Dictionary) -> bool:
	if idx < 0 or idx >= _offers.size():
		return false
	# 若支援牌等购买钩子已向刚清空的槽位塞入新卡，尊重其结果不覆盖。
	if not _offers[idx].is_empty():
		return false
	var other_ships: Array = []
	var other_fx: Array = []
	for j in _offers.size():
		if j == idx or _offers[j].is_empty():
			continue
		if _offers[j].get("is_effect_card", false):
			other_fx.append(str(_offers[j].get("effect_card_id", _offers[j].get("id", ""))))
		else:
			other_ships.append(str(_offers[j].get("id", "")))
	# 排除刚买走的那张卡，保证补进来的是「另外一艘 / 另外一张」。
	if not prev_offer.is_empty():
		if prev_offer.get("is_effect_card", false):
			other_fx.append(str(prev_offer.get("effect_card_id", prev_offer.get("id", ""))))
		else:
			other_ships.append(str(prev_offer.get("id", "")))
	var fresh: Dictionary = _match.roll_offer_slot(_level, _rng, commanders[0].flow, other_ships, EFFECT_TABLE.shop_pool(), other_fx)
	_offers[idx] = fresh
	_seats[0].offers[idx] = fresh
	return not fresh.is_empty()


func toggle_lock() -> void:
	if not can_trade_shop() or not _deck.shop_open:
		return
	shop_locked = not shop_locked
	_seats[0].shop_locked = shop_locked
	EveUiAudio.play("shop.lock" if shop_locked else "shop.unlock")
	_deck.sync_lock()


func _on_reroll() -> void:
	if not can_trade_shop() or not _deck.shop_open:
		return
	# 锁定只保留回合结束时的自动刷新，不拦截手动刷新（照常扣免费次数或 1 能量）。
	var s := _sync_seat0_in()
	if not s.get("free_track_active", false):
		if s.free_rerolls > 0:
			s.free_rerolls -= 1
			s.free_rerolls_expiring = maxi(0, int(s.get("free_rerolls_expiring", 0)) - 1)
		elif not _match.spend(s, REROLL_COST):
			_reject("能量不足", Vector2i(-1, -1), "shop.insufficient")
			return
	_lock_r1_commander()
	if not _sync_seat0_out() or not _refresh_shop(false):
		return
	_deck.rerolled()
	EveUiAudio.play("shop.refresh")
	_refresh_all()


func _on_upgrade() -> void:
	if _prep_blocked():
		return
	var cost := _level_cost()
	if cost < 0:
		return
	# upgrade_commander spends XP and calls on_level_up once for this tier.
	if not _match.upgrade_commander(_sync_seat0_in(), _rng):
		_reject("能量不足", Vector2i(-1, -1), "shop.insufficient")
		return
	_lock_r1_commander()
	# The same promotion hook reopens a minimized draft for purchases and card effects.
	if not _sync_seat0_out():
		return
	EveUiAudio.play("shop.upgrade")
	_refresh_all()


func _pick_support(idx: int) -> void:
	if _prep_blocked():
		return
	var s := _sync_seat0_in()
	var tactics_before: int = s.tactics.size()
	var levels := _units.map(func(u): return int(u.get("level", 1)) + int(u.get("temp_level", 0)))
	var picked := _match.pick_support_offer(s, idx, _rng)
	if picked.is_empty():
		return
	_lock_r1_commander()
	if not _sync_seat0_out():
		return
	_support_minimized = false
	_audio_director.on_support_picked(str(picked.quality))
	var changed: Array[int] = []
	for i in _units.size():
		var unit: Dictionary = _units[i]
		if i >= levels.size() or int(unit.get("level", 1)) + int(unit.get("temp_level", 0)) != levels[i]:
			changed.append(i)
	if not changed.is_empty() or levels.size() != _units.size():
		_field.stage()
	if not s.events.is_empty():
		_play_events(s, _field.allies)
	_refresh_all()
	_tactical_rail.confirm_support(tactics_before)
	_confirm_support_fleet(s.supports.back(), changed)


func _confirm_support_fleet(protocol: Dictionary, targets: Array[int]) -> void:
	# A passive battle-start buff has no changed levels yet. Acknowledge it
	# on the strongest eligible hulls without changing simulation state.
	var effect: Dictionary = protocol.effect
	if targets.is_empty() and (effect.kind in ["battle_start", "basic_attack", "play_t2", "fleet_attacks",
			"wager", "ship_level", "faction_level"] or TACTICAL_RAIL._category(protocol) == "战斗"):
		for i in mini(_units.size(), _field.allies.size()):
			var unit: Dictionary = _units[i]
			if effect.has("faction") and effect.faction != unit.get("faction_cn", ""):
				continue
			if effect.has("min_count") and effect.has("tiers") and unit.tier not in effect.tiers:
				continue
			targets.append(i)
		targets.sort_custom(func(a: int, b: int): return _field.allies[a].attack > _field.allies[b].attack)
	var beams := 0
	for i in targets:
		if i >= _field.allies.size():
			continue
		var visual := arena.get_ship_visual(_field.allies[i].id) as EveShipVisual
		if not visual:
			continue
		_trigger_fx.play_tactical_injection(Vector2(160, 168), visual.fx_center_world(), protocol.name, "support")
		beams += 1
		if beams == 3:
			break


func _refresh_support() -> void:
	if _prep_blocked() or not _match.refresh_support_draft(_sync_seat0_in(), _rng):
		return
	_audio_director.play_event("support_refresh")
	_lock_r1_commander()
	_refresh_all()


func _minimize_support(minimized: bool) -> void:
	if not _prep_blocked():
		if minimized:
			_audio_director.play_event("support_collapse")
		else:
			_commander_hud.set_selector_open(false)
		_support_minimized = minimized
		_sync_rail()


func hand_cards() -> Array:
	var combined: Array = []
	for c in _hand:
		if c is Dictionary and not c.is_empty():
			c["card_kind"] = "ship"
			if not c.has("_hand_seq"):
				_hand_serial += 1
				c["_hand_seq"] = _hand_serial
			combined.append(c)
	if not _seats.is_empty():
		var s0: Dictionary = _seats[0]
		for i in s0.get("tactics", []).size():
			var t: Dictionary = s0.tactics[i]
			if t.is_read_only():
				t = t.duplicate(true)
				s0.tactics[i] = t
			if t is Dictionary and not t.is_empty():
				t["card_kind"] = "tactic"
				if not t.has("_hand_seq"):
					_hand_serial += 1
					t["_hand_seq"] = _hand_serial
				combined.append(t)
		for i in s0.get("armory", []).size():
			var eq: Dictionary = s0.armory[i]
			if eq.is_read_only():
				eq = eq.duplicate(true)
				s0.armory[i] = eq
			if eq is Dictionary and not eq.is_empty():
				eq["card_kind"] = "equip"
				if not eq.has("_hand_seq"):
					_hand_serial += 1
					eq["_hand_seq"] = _hand_serial
				combined.append(eq)
	combined.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("_hand_seq", 0)) < int(b.get("_hand_seq", 0)))
	return combined


func _ref_index(cards: Array, item: Dictionary) -> int:
	return cards.find_custom(func(c): return is_same(c, item))


func cancel_card_target() -> void:
	_armed_hand_index = -1
	_armed_hand_ref = {}
	if not _pending_forge.is_empty():
		_pending_forge = {}
		_tactical_rail._show_mode(TACTICAL_RAIL.Mode.IDLE)


func _rack_press(idx: int) -> void:
	var cards := hand_cards()
	var rack: Array = _seats[0].armory
	_rack_item = rack[idx] if idx >= 0 and idx < rack.size() else {}
	if _ref_index(cards, _rack_item) >= 0:
		_deck.settle_gain(_rack_item)


func _rack_click(idx: int) -> void:
	var rack: Array = _seats[0].armory
	if idx >= 0 and idx < rack.size() and (_rack_item.is_empty() or is_same(rack[idx], _rack_item)):
		play_hand_card(_ref_index(hand_cards(), rack[idx]))
	_rack_item = {}


func _rack_drag(point: Vector2, released: bool, origin: Vector2) -> void:
	var idx := _ref_index(hand_cards(), _rack_item)
	if _prep_blocked() or idx < 0:
		_tactical_rail.cancel_rack_drag()
		_field.cancel_drag()
		return
	cancel_card_target()
	_field.drag_from_hand(idx, point, released, origin)
	if released:
		_rack_item = {}


func _forge_valid() -> bool:
	if _prep_blocked() or _pending_forge.is_empty():
		return false
	return _ref_index(_seats[0].armory, _pending_forge.core) == _pending_forge.index and _ref_index(_units, _pending_forge.ship) == _pending_forge.target


func _equip_at(idx: int, target: int, screen: Vector2) -> void:
	if target < 0 or target >= _units.size():
		_reject("请拖至我方舰船")
		return
	var core: Dictionary = _seats[0].armory[idx]
	var ship: Dictionary = _units[target]
	var info := _match.equipment_target_info(ship, core)
	if not info.ok:
		_reject(info.reason)
		return
	if not info.forge:
		_mount(idx, target, screen)
		return
	_inspector.clear_preview()
	_inspector.dismiss()
	_sync_rail()
	# Identify the actual target even when two deployed hulls share a portrait.
	var cell: Vector2i = ship.get("cell", Vector2i(-1, -1))
	var label := "(%02d, %02d)" % [cell.x, cell.y] if cell.x >= 0 else "%02d" % (target + 1)
	_pending_forge = {"index":idx, "target":target, "core":core, "ship":ship, "screen":screen}
	if not _forge_valid() or not _tactical_rail.open_bound_forge(idx, target, label, info.blocked):
		cancel_card_target()
		_reject("装备或舰船已变化")


func _forge_bound(idx: int, branch: String, target: int) -> void:
	if not _forge_valid() or _pending_forge.index != idx or _pending_forge.target != target:
		cancel_card_target()
		_reject("装备或舰船已变化")
		return
	var pending := _pending_forge
	var outcome := _match.forge_and_equip(_sync_seat0_in(), idx, branch, target)
	cancel_card_target()
	if not outcome.ok:
		_reject(outcome.reason)
		return
	_lock_r1_commander()
	_audio_director.on_equipment_forged(outcome.item.quality)
	_telemetry_ui.record_forge(branch, _round)
	_finish_mount(target, pending.core, pending.screen)


func play_hand_card(hand_idx: int, cell := Vector2i(-1, -1), target_ally := -1, release_screen := Vector2.INF) -> void:
	if _prep_blocked() or _picker:
		return
	var cards := hand_cards()
	if hand_idx < 0 or hand_idx >= cards.size():
		return
	var card: Dictionary = cards[hand_idx]
	var kind := str(card.get("card_kind", "ship"))
	cancel_card_target()
	_deck.settle_gain(card)
	if kind == "ship":
		var ship_idx := _hand.find_custom(func(c): return is_same(c, card))
		if ship_idx >= 0:
			_on_deploy(ship_idx, cell)
		return
	if kind == "tactic":
		var tac_idx: int = _seats[0].tactics.find_custom(func(c): return is_same(c, card))
		if tac_idx < 0:
			return
		var tmode := str(card.get("target_mode", "none"))
		if card.id in CELL_TACTICS:
			if cell == Vector2i(-1, -1) and target_ally >= 0 and target_ally < _units.size():
				cell = _units[target_ally].cell
			if cell == Vector2i(-1, -1) and not release_screen.is_finite():
				_armed_hand_index = hand_idx
				_armed_hand_ref = card
			elif arena.board.is_mine_zone(cell.x) and arena.board.is_placeable(cell.x, cell.y):
				_play_tactic(tac_idx, -1, release_screen, "", -1, cell)
			else:
				_reject("仅可在我方区域部署", cell)
		elif tmode in ["none", "global"]:
			_play_tactic(tac_idx, -1, release_screen)
		elif target_ally >= 0 and target_ally < _units.size():
			_play_tactic(tac_idx, target_ally, release_screen)
		else:
			_armed_hand_index = hand_idx
			_armed_hand_ref = card
			_show_rejection("请选择舰船")
		return
	if kind == "equip":
		var arm_idx: int = _seats[0].armory.find_custom(func(c): return is_same(c, card))
		if arm_idx < 0:
			return
		if target_ally < 0 and not release_screen.is_finite():
			for i in mini(_units.size(), _field.allies.size()):
				if _field.allies[i].alive and _field.allies[i].id == _inspector.selected:
					target_ally = i
					break
			if target_ally < 0:
				_armed_hand_index = hand_idx
				_armed_hand_ref = card
				_show_rejection("请选择舰船")
				return
		_equip_at(arm_idx, target_ally, release_screen)


func try_apply_tactical_target(idx: int) -> bool:
	if _prep_blocked():
		return false
	if _armed_hand_index >= 0:
		var hi := _ref_index(hand_cards(), _armed_hand_ref)
		cancel_card_target()
		if hi < 0:
			return false
		play_hand_card(hi, Vector2i(-1, -1), idx)
		return true
	return _tactical_rail.try_apply_armed_to_unit(idx)


func _inject(idx: int, label: String, equip := false, origin := Vector2.INF) -> void:
	if idx < 0 or idx >= _field.allies.size():
		return
	var visual := arena.get_ship_visual(_field.allies[idx].id) as EveShipVisual
	if visual:
		if not origin.is_finite():
			origin = _canvas.get_global_transform_with_canvas() * Vector2(960, 920)
		_trigger_fx.play_tactical_injection(origin, visual.fx_center_world(), label, "equip" if equip else "core")


func _close_picker() -> void:
	if not _picker:
		return
	var closing := _picker
	_picker = null
	closing.hide()
	closing.queue_free()
	_sync_settings_input()


func _choice_options(s: Dictionary, idx: int) -> Array:
	var token: Dictionary = s.tactics[idx]
	var options := _match.tactic_choices(s, idx, _rng)
	if not options.is_empty():
		return options
	for key: String in ["choices", "branches"]:
		if token.get(key) is Array and not token[key].is_empty():
			return token[key].duplicate(true)
	return []


func _open_picker(token: Dictionary, aimed: Dictionary, screen: Vector2, options: Array) -> void:
	_inspector.clear_preview()
	_inspector.dismiss()
	_deck.settle_gain(token)
	_picker_generation += 1
	_picker = TacticPicker.new()
	_picker.generation = _picker_generation
	add_child(_picker)
	_picker.fit(size)
	_picker.present(token, options)
	_picker.picked.connect(_choose_tactic.bind(token, aimed, screen, options, _round, _picker.generation),
			CONNECT_ONE_SHOT)
	_sync_settings_input()


func _choose_tactic(choice: int, token: Dictionary, aimed: Dictionary, screen: Vector2,
		options: Array, offered_round: int, generation: int) -> void:
	if not _picker or _picker.generation != generation:
		return
	_close_picker()
	if choice < 0 or choice >= options.size() or _prep_blocked() or offered_round != _round:
		return
	# Hand order and deployment slots can change independently of the offer index.
	var idx := _ref_index(_seats[0].tactics, token)
	var target := _ref_index(_units, aimed)
	if idx < 0 or (not aimed.is_empty() and target < 0):
		return
	if _choice_options(_seats[0], idx) != options:
		return
	_play_tactic(idx, target, screen, "", choice)


func _play_tactic(idx: int, target: int, release_screen := Vector2.INF, branch := "",
		choice_idx := -1, cell := Vector2i(-1, -1)) -> void:
	if _prep_blocked() or _picker or idx < 0 or idx >= _seats[0].tactics.size():
		return
	var s := _sync_seat0_in()
	var token: Dictionary = s.tactics[idx]
	if token.has("commander_id"):
		_play_commander_card(s, token, release_screen, branch)
		return
	var count := _units.size()
	var next_picker_options: Array = []
	var aimed: Dictionary = _units[target] if target >= 0 and target < count else {}
	if choice_idx < 0 and (token.id == "ship_select_adv" or token.has("offers") \
			or token.has("choices") or token.has("branches")):
		var options := _choice_options(s, idx)
		if not options.is_empty():
			_open_picker(token, aimed, release_screen, options)
			return
	var data := token.duplicate(true)
	if token.category == "support_token" or token.get("is_effect_card", false) or token.id == "ship_select_adv" or choice_idx >= 0:
		# MatchSystems publishes harmonics for qualifying effects once, after success.
		var outcome := _match.use_tactic(s, idx, target, _rng, choice_idx, cell)
		if outcome.get("needs_choice", false):
			_open_picker(token, aimed, release_screen, outcome.choices)
			return
		if not outcome.ok:
			_reject(outcome.reason)
			return
		if outcome.get("open_options") is Array and not (outcome.open_options as Array).is_empty():
			next_picker_options = outcome.open_options
		if _units.size() > count:
			target = count
			for spawned in _units.slice(count):
				var deployed_idx := _ref_index(_units, spawned)
				if deployed_idx >= 0 and not spawned.get("_entry_settled", false):
					_keywords.on_deploy(s, deployed_idx, _rng)
					spawned["_entry_settled"] = true
	elif not _keywords.play_tactical_card(s, idx, target, _rng):
		_reject("当前目标或资源不满足条件")
		return
	_lock_r1_commander()
	if not _sync_seat0_out():
		return
	if is_instance_valid(_commander_hud):
		_commander_hud.react("order")
	if is_instance_valid(_telemetry_ui):
		_telemetry_ui.record_tactic(str(token.id), _round)
	_audio_director.on_tactic_injected(token.id)
	_field.stage()
	if not aimed.is_empty():
		target = _ref_index(_units, aimed)
	var origin := _deck.play_effect(token, data, release_screen, _ref_index(s.tactics, token) < 0)
	_inject(target, token.name, false, origin)
	_refresh_all()
	if not next_picker_options.is_empty():
		_open_picker(token, aimed, release_screen, next_picker_options)


func _forge(idx: int, target_id: String) -> void:
	if _prep_blocked():
		return
	var prev_seq := 0
	if idx >= 0 and idx < _seats[0].armory.size():
		prev_seq = int(_seats[0].armory[idx].get("_hand_seq", 0))
	var outcome := _match.forge_equipment(_sync_seat0_in(), idx, target_id)
	if not outcome.ok:
		_reject(outcome.reason)
		return
	if idx >= 0 and idx < _seats[0].armory.size() and prev_seq > 0:
		_seats[0].armory[idx]["_hand_seq"] = prev_seq
		_seats[0].armory[idx]["card_kind"] = "equip"
	_lock_r1_commander()
	_audio_director.on_equipment_forged(outcome.item.quality)
	_refresh_all(false, outcome.item)


func _mount(idx: int, target: int, screen := Vector2.INF) -> void:
	if _prep_blocked():
		return
	var outcome := _match.equip_to_unit(_sync_seat0_in(), idx, target)
	if not outcome.ok:
		_reject(outcome.reason)
		return
	_finish_mount(target, _units[target].equips.back(), screen)


func _finish_mount(target: int, item: Dictionary, screen: Vector2) -> void:
	_lock_r1_commander()
	var origin := _deck.play_effect(item, item.duplicate(true), screen)
	_audio_director.on_equipment_mounted(_units[target].equips.size() - 1)
	if is_instance_valid(_commander_hud):
		_commander_hud.react("order")
	_field.stage()
	_inject(target, _units[target].equips.back().name, true, origin)
	_refresh_all()


func _unmount(idx: int, slot: int) -> void:
	if _prep_blocked():
		return
	var outcome := _match.unequip_from_unit(_sync_seat0_in(), idx, slot)
	if not outcome.ok:
		_reject(outcome.reason)
		return
	EveUiAudio.play("fleet.reserve")
	_field.stage()
	_refresh_all(false, _seats[0].armory.back())


func _merge(s: Dictionary, idx: int, card: Dictionary, rng: RandomNumberGenerator) -> void:
	var unit: Dictionary = s.units[idx]
	var upgraded: bool = unit.get("tech_upgraded", false)
	# MatchSystems transfers copies, equipment and level bonuses (including
	# support modifiers). The spent card now has zero copies, so on_merge
	# dispatches listeners without counting those prints a second time.
	_match.merge_units(s, unit, card, rng)
	if not upgraded and unit.get("tech_upgraded", false):
		var design := _keywords.ship_design(unit.id)
		unit.t2_name = design.t2_name
		unit.break_type = design.break_type
		unit.elite = unit.get("t2", false)
		unit.kw_effects = design.t2_kw if unit.elite else design.kw_effects
		s.events.append({"kind":"t2_upgrade", "unit_index":idx, "tag":unit.break_type,
				"t2_name":unit.t2_name})
	_keywords.on_merge(s, idx, rng, card)
	CMDS_KITS.on_merge(s.kit, unit, card)
	if card.has("module"):
		unit.atk += card.module_power
		unit.module_power = unit.get("module_power", 0) + card.module_power
		unit.module = "%s · %s" % [unit.module, card.module] if unit.has("module") else card.module


func _on_deploy(idx: int, cell := Vector2i(-1, -1)) -> void:
	if _prep_blocked() or idx < 0 or idx >= _hand.size():
		return
	if cell.x >= 0 and not arena.board.is_mine_zone(cell.x):
		_reject("仅可在我方区域部署", cell, "fleet.invalid")
		return
	var s := _sync_seat0_in()
	if s.get("deploy_locked", false):
		_reject("本回合贷款逾期，无法部署", cell, "fleet.invalid")
		return
	var card: Dictionary = _hand[idx]
	card.get_or_add("copies", 1)
	card.get_or_add("equips", [])
	card.get_or_add("level", 1)
	for i in _units.size():
		var unit: Dictionary = _units[i]
		if unit.id != card.id or unit.get("summon", false):
			continue
		var previous: int = unit.get("level", 1)
		var visual_idx := _ref_index(hand_cards(), card)
		_hand.remove_at(idx)
		_lock_r1_commander()
		_match.on_manual_ship_played(s, card, false)
		_merge(s, i, card, _rng)
		# Resolve indexed merge cues against the old fleet before its slots shift.
		if _match.finish_t2_return(s):
			if _ref_index(_hand, unit) >= 0:
				unit.erase("_entry_settled")
			_play_events(s, _field.allies)
		if not _sync_seat0_out():
			return
		_hud.merged(0, unit.id)
		_field.stage()
		if _ref_index(_units, unit) >= 0:
			_field.surge(unit, previous)
		_deck.merged(visual_idx, unit, previous)
		_refresh_all()
		return
	if _units.size() >= _cap():
		_reject("编队已满", cell, "fleet.invalid")
		return
	if cell.x >= 0:
		if not arena.board.is_placeable(cell.x, cell.y) \
				or _units.any(func(unit): return unit.cell == cell):
			_reject("需要我方空格", cell, "fleet.invalid")
			return
		card.cell = cell
	else:
		_field.assign_cell(card, _units)
	_units.append(card)
	_hand.remove_at(idx)
	_lock_r1_commander()
	_match.on_manual_ship_played(s, card, false)
	EveUiAudio.play("fleet.deploy")
	_field.stage()
	_field.surge(card, card.level)
	var already_settled := bool(card.get("_entry_settled", false))
	var before_entry: int = s.tactics.size()
	if not already_settled:
		# Both listeners inspect the flag. Settle only after the first dispatch.
		_match.on_ship_played(s, card, _rng)
		var deployed_idx := _ref_index(_units, card)
		if deployed_idx >= 0:
			_keywords.on_deploy(s, deployed_idx, _rng)
			if _ref_index(_units, card) >= 0:
				card["_entry_settled"] = true
	if not _sync_seat0_out():
		return
	if not s.events.is_empty() or not s.supports.is_empty():
		_field.stage()
	_refresh_all()
	# Ferox's entry creates a redeemable token. Cancelling leaves it in hand.
	if not already_settled and card.id == "ferox" and card.get("t2", false):
		for i in range(before_entry, s.tactics.size()):
			if s.tactics[i].id == "discover":
				_play_tactic(i, -1)
				break


func recall(idx: int) -> void:
	if _prep_blocked() or idx < 0 or idx >= _units.size():
		return
	_field.cancel_drag()
	EveUiAudio.play("fleet.reserve")
	_field.recall_flash(idx)
	var card: Dictionary = _units.pop_at(idx)
	card["_entry_settled"] = true
	_hand.append(card)
	_field.stage()
	_deck.transfer_card = _hand.back()
	_refresh_all(true, _hand.back())


func salvage_value(card: Dictionary) -> int:
	if _prep_blocked() or _seats.is_empty():
		return 0
	return maxi(0, _match.salvage_amount(_seats[0], card))


func salvage_block_reason(card: Dictionary) -> String:
	if MATCH_SYSTEMS.is_motherhive(card):
		return MATCH_SYSTEMS.HIVE_SALE_REASON
	if card.get("summon", false):
		return "召唤单位不可出售"
	return "该单位不可出售"


func salvage(idx: int, from_hand: bool) -> void:
	if _prep_blocked():
		return
	if not from_hand:
		_field.cancel_drag()
	var ship_idx := idx
	if from_hand:
		var cards := hand_cards()
		if idx < 0 or idx >= cards.size():
			return
		var item: Dictionary = cards[idx]
		if item.card_kind == "tactic":
			var seat := _sync_seat0_in()
			if not _match.sell_tactic(seat, _ref_index(seat.tactics, item), _rng):
				_deck.discard_staged_salvage()
				return
			_lock_r1_commander()
			cancel_card_target()
			if not _sync_seat0_out():
				return
			_refresh_all()
			_deck.refunded(0)
			EveUiAudio.play("shop.sell")
			return
		if item.card_kind != "ship":
			return
		ship_idx = _ref_index(_hand, item)
	var source := _hand if from_hand else _units
	if ship_idx < 0 or ship_idx >= source.size():
		return
	var amount := salvage_value(source[ship_idx])
	if amount <= 0:
		_reject(salvage_block_reason(source[ship_idx]))
		return
	var card: Dictionary = source[ship_idx]
	var s := _sync_seat0_in()
	# salvage calls on_unit_salvaged, which unmounts and returns every print.
	if _match.salvage(s, ship_idx, from_hand, _rng) <= 0:
		_deck.discard_staged_salvage()
		return
	_lock_r1_commander()
	if not from_hand:
		_keywords.on_board_salvage(s, card, _rng)
		if _inspector.selected == _field.allies[ship_idx].id:
			_inspector.dismiss()
		_field.stage()
	if not _sync_seat0_out():
		return
	_refresh_all()
	_deck.refunded(amount)
	EveUiAudio.play("shop.sell")


func strength(unit: Dictionary) -> int:
	return roundi(_field.allies[_units.find(unit)].attack)


func power() -> int:
	var total := 0
	for u in _units:
		total += strength(u)
	return total


func shop_tier(seat: int) -> int:
	return _level if seat == 0 else _opponent_levels[seat]


## 让本回合没和玩家交手的 AI 两两对打，并套用同样的回合末/伤害/淘汰流程。
func _settle_idle_ai_battles() -> void:
	if _online_active or _life[0] <= 0 or _idle_ai_settled_round == _round:
		return
	_idle_ai_settled_round = _round
	var idle: Array[int] = []
	for i in range(1, _life.size()):
		if i != opponent and _life[i] > 0:
			idle.append(i)
	if idle.size() < 2:
		return
	var shift: int = (_round - 1) % idle.size()
	var order: Array[int] = []
	for i in idle.size():
		order.append(idle[(i + shift) % idle.size()])
	for i in range(0, order.size() - 1, 2):
		_settle_idle_ai_pair(order[i], order[i + 1])


func _settle_idle_ai_pair(a_idx: int, b_idx: int) -> void:
	var a := _seats[a_idx]
	var b := _seats[b_idx]
	a.hp = _life[a_idx]
	b.hp = _life[b_idx]
	var duel: Dictionary = AI_DUEL.duel(a, b, _round, CONTEXT.seed_value)
	var winner_idx: int = int(duel.winner_seat)
	var loser_idx: int = int(duel.loser_seat)
	var winner := _seats[winner_idx]
	var loser := _seats[loser_idx]
	var raw: int = _match.defeat_damage(_round, int(duel.survivors))
	var taken: int = _match.commander_damage(loser, raw)
	var applied: int = mini(int(loser.hp), taken)
	winner.damage_dealt = applied
	winner.damage_taken = 0
	loser.damage_dealt = 0
	loser.damage_taken = applied
	_match.on_round_end(winner, true, _rng, false)
	_match.on_round_end(loser, false, _rng, false)
	_life[winner_idx] = winner.hp
	_life[loser_idx] = maxi(0, int(loser.hp) - taken)
	loser.hp = _life[loser_idx]
	_opponent_energy[winner_idx] = winner.coins
	_opponent_energy[loser_idx] = loser.coins
	if loser.hp <= 0:
		_eliminate_ai(loser)

func _eliminate_ai(s: Dictionary) -> void:
	s.hp = 0
	s.deploy_locked = true
	s.pending_support_drafts.clear()
	s.erase("pending_t2_returns")
	s.erase("_pending_support_ships")
	s.tactics.clear()
	s.get("events", []).clear()
	s.get("offers", []).clear()
	s.erase("combat_cards")
	s.erase("combat_prepared")
	if is_same(_seats[s.seat], s):
		_life[s.seat] = 0
		_opponent_energy[s.seat] = s.coins
	_match.on_seat_eliminated(s, _match.seats.values().filter(func(other: Dictionary) -> bool:
		return other.hp > 0))


func _ensure_live_opponent(resolve_drafts: bool = false) -> bool:
	var remaining := range(1, _life.size()).filter(func(i): return _life[i] > 0)
	while not remaining.is_empty():
		if opponent not in remaining:
			opponent = remaining[(_round - 1) % remaining.size()]
		var s := _seats[opponent]
		# A late support pick can also eliminate a replacement opponent.
		if resolve_drafts and s.hp > 0 and not s.pending_support_drafts.is_empty():
			s.hp = _life[opponent]
			_match.auto_resolve_pending_drafts(s, _rng)
			_life[opponent] = s.hp
		if s.hp > 0 and not s.get("eliminated", false):
			return true
		if _life[opponent] > 0:
			_eliminate_ai(s)
		remaining.erase(opponent)
	_advance_round()
	return false


func _prepare_enemies(stage_preview := true) -> void:
	# Keep each AI's actual cards between rounds. Rebuilding a preview must
	# never buy more prints, grant a second draft, or replay a merge.
	var ai_from := 1
	if _online_active:
		ai_from = maxi(1, _online_human_count)
	var seats := range(ai_from, _life.size()).filter(func(i): return _life[i] > 0)
	if seats.is_empty():
		if _online_active:
			_prepared_round = _round
			if stage_preview:
				_field.prepare_round(hash([CONTEXT.seed_value, _round]))
			return
		_advance_round()
		return
	opponent = seats[(_round - 1) % seats.size()]
	for seat: int in seats:
		var s := _seats[seat]
		if s.get("started_round", 0) >= _round:
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([CONTEXT.seed_value, _round, seat])
		# AI 与玩家共用升级费用/经验规则：进回合前记录真实等级，行动后再同步排名与升级特效。
		var level_before := int(s.level)
		s.hp = _life[seat]
		s.coins = _opponent_energy[seat]
		# Auction wallets already include income. Ordinary income precedes the debt check.
		if _round > 1 and _ai_auction_income_for_round != _round and s.get("ai_round", 0) < _round \
				and s.get("auction_reward_round", 0) != _round and not s.get("eliminated", false):
			s.coins += energy_income(_round)
		_begin_seat_round(s, rng)
		if s.hp <= 0:
			_eliminate_ai(s)
			continue
		# Idle seats don't regenerate commander HP between duels.
		if seat != opponent:
			s.hp = _life[seat]
		var turn := AI_STRATEGIST.take_turn(s, _match, rng)
		_opponent_levels[seat] = clampi(int(s.level), 1, BOARD_CAP.size())
		if _round > _prepared_round and _opponent_levels[seat] > level_before:
			_hud.promoted(seat, _opponent_levels[seat])
		if s.get("eliminated", false):
			continue
		_begin_commander_round(s)
		# Lead the enemy preview with the last refit still in service.
		# Its assigned cell, gear and commander directive travel with it.
		if _round > 1:
			var merged: Array = turn.get("merged", [])
			merged.reverse()
			for id in merged:
				var index: int = s.units.find_custom(func(u): return u.id == id)
				if index >= 0:
					s.units.push_front(s.units.pop_at(index))
					_hud.merged(seat, id)
					break
		_life[seat] = s.hp
		_opponent_energy[seat] = s.coins
		s.events.clear()
	_prepared_round = _round
	if not _online_active:
		if not _ensure_live_opponent():
			return
	if stage_preview:
		_field.prepare_round(hash([CONTEXT.seed_value, _round]))


func _combat_cards(s: Dictionary) -> Array:
	# prepare_combat normally auto-picks. Keep the player's queue separate
	# for the duration of the synchronous preparation, including refresh state.
	var pending: Array = s.pending_support_drafts
	if s.seat == 0 or _online_active:
		s.pending_support_drafts = []
	var remote: bool = _online_active and int(s.get("seat", 0)) != 0
	var cards := _match.prepare_combat(s, _sim.rng if _online_active else _rng, null if remote else _rng, remote)
	s.pending_support_drafts = pending
	for card in cards:
		# Numeric preview only. Adapter and MatchSkills apply the live gear.
		card.equip_bonuses = _match.compute_unit_equip_bonuses(card, cards)
	return cards


func _on_battle(server_start := false) -> void:
	if _prep_unavailable() or (_online_active and not server_start):
		return
	if not _online_active and not _ensure_live_opponent(true):
		return
	_close_picker()
	if is_instance_valid(_fleet_hud) and bool(_fleet_hud.get("_detail_open")):
		_fleet_hud._close_detail()
	cancel_card_target()
	_deck.settle_card_fx()
	fighting = true
	_write_crash_trace("battle_start")
	time_left = _battle_time_limit()
	combat_time = 0.0
	in_overtime = false
	overtime_left = 0.0
	_combat_intro = COMBAT_INTRO_HOLD
	result = ""
	damage.clear()
	var own := _sync_seat0_in()
	CMDS_KITS.sync_hand(own.kit, own.tactics, false)
	var other := _seats[opponent]
	other.units = enemies
	other.hp = _life[opponent]
	other.round = _round
	other.level = shop_tier(opponent)
	own.rank = 1 + _life.filter(func(h): return h > own.hp).size()
	other.rank = 1 + _life.filter(func(h): return h > other.hp).size()
	if _online_active:
		var frozen_ranks: Variant = _online_battle_context.get("ranks", null)
		if frozen_ranks is Dictionary and not (frozen_ranks as Dictionary).is_empty():
			var rm: Dictionary = frozen_ranks
			var own_r: Variant = rm.get(str(_online_my_slot), rm.get(_online_my_slot, null))
			var opp_slot_h := int(_online_battle_context.get("opp_slot", -1))
			var opp_r: Variant = rm.get(str(opp_slot_h), rm.get(opp_slot_h, null))
			if own_r != null:
				own.rank = maxi(1, int(own_r))
			if opp_r != null:
				other.rank = maxi(1, int(opp_r))
	var prep_temps := _units.map(func(u): return int(u.get("temp_level", 0)))
	_sim = EveBattleSimulator.new()
	_sim.set_seed(hash([_online_table_seed, _round]) if _online_active else hash([CONTEXT.seed_value, _round, opponent]))
	# Stage in server order. build_board_fleet derives ship IDs (and hence opening
	# firing offsets) from the staged team. Never re-key a ship after visual binding.
	var enemy_first := _online_active and _online_my_slot != int(_online_battle_context.get("team0_slot", _online_my_slot))
	_local_team = int(enemy_first)
	_combat_seats.assign([other, own] if enemy_first else [own, other])
	var first := _combat_seats[0]
	var second := _combat_seats[1]
	var first_cards := _combat_cards(first)
	var second_cards := _combat_cards(second)
	if not _sync_seat0_out():
		return
	_field.stage(first_cards, second_cards)
	_sim.setup(_field.allies, _field.hostiles)
	_sim.set_time_limit(_battle_time_limit())
	# 星舰万象棋超时不再按 3× 时限强行比血量：正赛结束后 15s 加时，
	# 加时打满仍未分胜负由 _advance_combat 强制平局（双方各扣 3）。
	_sim.set_no_timeout(true)
	_match.on_combat_start(_sim, first, second, _sim.rng if _online_active else _rng)
	CMDS_KITS.attach_combat(_sim, first.kit, second.kit)
	_keywords.bind_combat_hooks(_sim, {0:first, 1:second})
	if enemy_first:
		# Only the presentation changes sides. Physics, IDs and hooks stay canonical.
		var local_fleet := _field.hostiles
		_field.hostiles = _field.allies
		_field.allies = local_fleet
		var orbit := arena.orion_cam
		orbit.drive_pose(orbit.yaw + PI, orbit.pitch, orbit.zoom, orbit.get_focus())
	_sync_summons()
	if not _sync_seat0_out():
		return
	arena.bind_combat(_sim, _score, true, _local_team)
	_sim.skill_event.connect(_on_skill_event)
	_sim.unit_destroyed.connect(_destroyed)
	_play_events(own, _field.allies)
	_play_events(other, _field.hostiles)
	_score.enter_combat(_round >= 11)
	EveUiAudio.play("round.battle")
	_field.enter_combat()
	if _online_active:
		_field.skip.hide()
		_field.skip.disabled = true
	_deck.collapse(true)
	_tactical_rail._show_mode(TACTICAL_RAIL.Mode.IDLE)
	_support_minimized = true
	_sync_rail()
	_combat_panel_contrast()
	if not own.supports.is_empty():
		_sync_support_bars(prep_temps)
	_hud.arrive()
	var faces := Vector2i(commander_portrait(0), commander_portrait(opponent))
	_banner.announce(BANNER.Phase.BATTLE, _round, _hud.CLOCK, faces)
	_update_meter()
	if is_instance_valid(_telemetry_ui):
		_telemetry_ui.observe_combat()


func _sync_support_bars(prep_temps: Array) -> void:
	# bind_combat calls begin(), which snapshots already-boosted ships. Seed
	# only the presentation baseline so the existing +N surge sees the gain.
	var hud := arena.unit_hud
	for i in mini(prep_temps.size(), _field.allies.size()):
		var ship: EveShip = _field.allies[i]
		var gain := int(ship.get_meta(&"sc_temp_level", 0)) - int(prep_temps[i])
		if gain > 0:
			hud._levels[ship.id] = int(ship.get_meta(&"starchess_level", 1)) - gain
	# Project post-modifier HP, shields and levels before the combat intro.
	hud._process(0.)


func _sync_summons() -> void:
	# Combat-only hulls never enter a seat's deployed array or print ledger.
	# The arena interpolates existing visuals only, so register new arrivals.
	for ship: EveShip in _sim.ships:
		if not ship.has_meta(&"sc_summon") or arena.get_ship_visual(ship.id):
			continue
		_field.register_summon(ship)
		if _local_team == 1:
			# register_summon appends by simulation team, the field indexes by viewer.
			var local := _field.allies if ship.team == _local_team else _field.hostiles
			var remote := _field.hostiles if ship.team == _local_team else _field.allies
			local.append(remote.pop_back())


func _destroyed(ship: EveShip) -> void:
	arena.fx_destroy_ship(ship)
	_score.set_clock(_sim.elapsed)
	_score.play_boom()


func toggle_speed() -> void:
	# Compatibility for callers of the retired battle speed control.
	pass


func _advance_combat(delta: float) -> void:
	if _banner.phase == BANNER.Phase.BATTLE and _banner.age < BANNER.DURATION:
		arena.sync_combat(_sim, 0.0, 0.0)
		_field.sync_enemy_reveal(delta)
		arena.advance_hit_feedback(delta)
		return
	if _combat_intro > 0.0:
		_combat_intro = maxf(0.0, _combat_intro - delta)
		arena.sync_combat(_sim, 0.0, 0.0)
		_field.sync_enemy_reveal(delta)
		arena.advance_hit_feedback(delta)
		return
	_field.clear_enemy_reveal()
	var count := _sim.ships.size()
	if not _advance_combat_clock(maxf(0.0, delta)):
		return
	if _sim.ships.size() != count:
		_sync_summons()
	arena.sync_combat(_sim, delta, _sim.interp_alpha())
	_score.advance_skills(delta, speed, false)
	arena.advance_hit_feedback(delta)
	_play_events(_seats[0], _field.allies)
	_play_events(_seats[opponent], _field.hostiles)
	_update_meter()
	if _sim.finished:
		_resolve()


func _advance_combat_clock(seconds: float, skip := false) -> bool:
	var scale := TUNING.battle_speed()
	if not skip:
		var max_real := (EveBattleSimulator.FIXED_STEP * EveBattleSimulator.MAX_TICKS_PER_STEP) / maxf(0.01, scale)
		seconds = minf(seconds, max_real)
	if not in_overtime:
		var normal := minf(seconds, time_left)
		time_left -= normal
		combat_time += normal
		seconds -= normal
		if not _step_simulation(normal * scale, skip):
			return false
		if _sim.finished or time_left > 0.0:
			return true
		_begin_overtime()
	# Sample the speed ramp on the same real-time grid during playback and skip.
	const STEP := EveBattleSimulator.FIXED_STEP
	_overtime_accum += seconds
	while overtime_left > 0.0 and not _sim.finished:
		var dt := minf(STEP, overtime_left)
		if _overtime_accum + 0.0000001 < dt:
			break
		_overtime_accum -= dt
		overtime_left -= dt
		combat_time += dt
		if not _step_simulation(dt * scale * _overtime_speed(), skip):
			return false
	if overtime_left <= 0.0 and not _sim.finished:
		_sim.force_draw()
	return true


func _step_simulation(dt: float, skip := false) -> bool:
	# Tie passive triggers to actual 30 Hz ticks, including on skip.
	# A fractional frame must not advance immunity or summon timers.
	const STEP := EveBattleSimulator.FIXED_STEP
	_sync_seat0_in()
	var cap_dt := maxf(STEP * EveBattleSimulator.MAX_TICKS_PER_STEP,
			STEP * TUNING.battle_speed() * (_overtime_speed() if in_overtime else 1.0) + 0.00001)
	var left := dt if skip else minf(dt, cap_dt)
	while left > 0.0000001 and not _sim.finished and _seats[0].hp > 0:
		var before := _sim.tick
		_sim.step(minf(STEP, left))
		left -= STEP
		if _sim.tick != before and not _sim.finished:
			for seat in _combat_seats:
				_keywords.on_combat_tick(_sim, STEP, seat)
	return _sync_seat0_out()


func _update_meter() -> void:
	if _sim.finished or floori(combat_time * 5.) != floori(_sim.elapsed * 5.):
		for card in _seats[0].supports:
			_tactical_rail.update_support_telemetry(card.id, _match.get_card_live_telemetry(0, card.id))
	# Fast-forward skips visual spawns. The simulator retains dead bodies too.
	for s: EveShip in _sim.ships:
		if s.team != _local_team:
			continue
		var portrait_key: StringName = &"drone_nest" if s.get_meta(&"sc_motherhive", false) else s.ship_key
		var key := portrait_key
		# The fleet builder marks the machine on its card and borrows Tristan's model.
		var card: Dictionary = s.get_meta(&"sc_card_ref", {})
		if s.get_meta(&"sc_core_machine", false) or card.get("core_machine", false):
			key = &"core_machine"
			portrait_key = &"tristan"
		damage[s.id] = {"name":s.ship_name, "key":key, "total":s.damage_dealt,
				"portrait_key":portrait_key,
				"taken":s.damage_taken, "healed":s.repaired_total}
	_hud.queue_redraw()
	_field.queue_redraw()


func finish_battle() -> void:
	if not fighting:
		return
	if _online_active and _online_verdict.is_empty():
		_online_verdict = _online_table_result(_online_pending_state)
		if _online_verdict.is_empty():
			_online_verdict = _online_table_result(_online_state)
		if _online_verdict.is_empty():
			return
	_combat_intro = 0.0
	EveUiAudio.play("battle.skip")
	_crossfade_skip()
	var skipped := not _sim.finished
	if skipped:
		# Detach presentation only. Blocking the simulator's signals would
		# also suppress keyword casts, death rewards and revivals.
		arena.damage_numbers.clear()
		var viewers := [self, arena, arena.unit_hud, arena.battle_fx, _score, _score.skills]
		for channel: Signal in [_sim.attack_resolved, _sim.skill_event, _sim.missile_launched,
				_sim.missile_cancelled, _sim.electronic_state_changed, _sim.electronic_attempted,
				_sim.unit_destroyed, _sim.battle_finished]:
			for link in channel.get_connections():
				if link.callable.get_object() in viewers:
					channel.disconnect(link.callable)
		var remaining := overtime_left if in_overtime else time_left + EveBattleSimulator.OVERTIME_SECONDS
		if not _advance_combat_clock(remaining, true):
			return
		_update_meter()
		_resolve(true)
	_advance_round(skipped)


func _crossfade_skip() -> void:
	# Skip must replace the board, deck and simulator in this very call.
	# Only this shortcut needs a still of the outgoing frame.
	if DisplayServer.get_name() == "headless":
		return
	var frame := get_viewport().get_texture().get_image()
	if not frame or frame.is_empty():
		return
	var still := TextureRect.new()
	still.mouse_filter = MOUSE_FILTER_IGNORE
	still.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	still.texture = ImageTexture.create_from_image(frame)
	still.z_index = 10
	add_child(still)
	still.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var fade := still.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	fade.tween_property(still, "modulate:a", 0., .44)
	fade.tween_callback(still.queue_free)


func _local_winner() -> int:
	return -1 if _sim.winner_team < 0 else int(_sim.winner_team != _local_team)


func _result_title() -> String:
	# Preview a lethal volley without committing HP before contact.
	var lethal: bool = _loser >= 0 and _life[_loser] == _loss
	if _local_winner() == 0:
		if not lethal and _life[opponent] > 0:
			return "本轮胜利"
		for seat in range(1, _life.size()):
			if seat != opponent and _life[seat] > 0:
				return "对手出局"
		return "最终胜利"
	if _local_winner() == 1:
		return "我方出局" if lethal or _life[0] <= 0 else "本轮战败"
	return "战局平分"


func _result_music(winner: int) -> void:
	_score.resolve_music("victory" if winner == 0 else ("defeat" if winner == 1 else "resolved"))


func _resolve(skipped := false) -> void:
	var winner := _local_winner()
	CONTEXT.record_result(self)
	# battle_finished unbinds and runs on_combat_end for both teams.
	_keywords.unbind_combat_hooks(_sim)
	_sync_seat0_in()
	for team in 2:
		var s := _combat_seats[team]
		if not _online_active:
			_match.on_round_end(s, winner == team, _rng, winner < 0)
		s.events.clear()
	if not _sync_seat0_out():
		return
	_life[opponent] = _seats[opponent].hp
	_opponent_energy[opponent] = _seats[opponent].coins
	var survivors := _sim.ships.filter(func(s): return s.alive and s.team == _sim.winner_team)
	var damage_count := mini(survivors.size(), ONLINE_DAMAGE_SURVIVORS) if _online_active else survivors.size()
	_field.leave_combat()
	_hud.select(false)
	if not skipped:
		_banner.dismiss()
		_result_music(winner)
		_deck.show_result()
	result = "平局"
	if winner >= 0:
		_loser = opponent if winner == 0 else 0
		var incoming: int = _match.defeat_damage(_round, damage_count)
		var taken := _match.commander_damage(_seats[_loser], incoming)
		_loss = mini(_life[_loser], taken)
		if not skipped:
			EveUiAudio.play("round.win" if winner == 0 else "round.lose")
		result = "胜利" if winner == 0 else "战败"
		if skipped or survivors.is_empty():
			_apply_loss(false)
		else:
			_field.launch_volley(survivors, _field.probe_screen_point(_loser), _loser)
	else:
		_apply_draw_loss(skipped)
	if _online_active:
		_online_capture_outcome(winner, damage_count)
	_result_age = 0.
	_result_left = RESULT_TIME
	if is_instance_valid(_telemetry_ui):
		_telemetry_ui.observe_combat()
	_hud.refresh()
	_field.queue_redraw()


func _apply_loss(animate: bool) -> void:
	if _loser < 0:
		return
	var struck_seat := _loser
	var loss_amt := _loss
	if _online_active and struck_seat != 0:
		# 镜像对手不扣血：血量账本由房主维护
		_loser = -1
		_hud.refresh()
		_field.queue_redraw()
		return
	_life[struck_seat] -= loss_amt
	_seats[struck_seat].hp = _life[struck_seat]
	var struck_name := seat_display_name(struck_seat)
	_banner.commander_damage(struck_name, loss_amt, _life[struck_seat])
	result += "     %s  −%d" % [struck_name, loss_amt]
	if struck_seat == 0 and animate:
		EveUiAudio.play("round.damage")
	_field.impact_probe(struck_seat, loss_amt)
	if struck_seat == 0 and is_instance_valid(_commander_hud):
		_commander_hud.react("hit")
	if animate:
		_hud.impact(struck_seat, loss_amt)
	_loser = -1
	_hud.refresh()
	_field.queue_redraw()


# 王者万象棋平局规则：双方各受 3 点伤害（吃各自指挥官减伤），席位同步播 -X 飘字与延迟重排。
func _apply_draw_loss(skipped := false) -> void:
	if not skipped:
		EveUiAudio.play("round.draw")
	var raw: int = _match.DRAW_DAMAGE
	if _online_active:
		var loss_self := mini(_life[0], _match.commander_damage(_seats[0], raw))
		_life[0] -= loss_self
		_seats[0].hp = _life[0]
		if loss_self > 0:
			_field.impact_probe(0, loss_self)
			if is_instance_valid(_commander_hud):
				_commander_hud.react("hit")
			if not skipped:
				EveUiAudio.play("round.damage")
		_hud.refresh()
		_field.queue_redraw()
		result = "平局     我方 −%d" % loss_self
		return
	var loss_self := mini(_life[0], _match.commander_damage(_seats[0], raw))
	var loss_opp := mini(_life[opponent], _match.commander_damage(_seats[opponent], raw))
	_life[0] -= loss_self
	_seats[0].hp = _life[0]
	_life[opponent] -= loss_opp
	_seats[opponent].hp = _life[opponent]
	if loss_self > 0:
		_field.impact_probe(0, loss_self)
		if is_instance_valid(_commander_hud):
			_commander_hud.react("hit")
		if not skipped:
			EveUiAudio.play("round.damage")
	if loss_opp > 0:
		_field.impact_probe(opponent, loss_opp)
	_hud.refresh()
	_field.queue_redraw()
	result = "平局     我方 −%d   %s −%d" % [loss_self, CONTEXT.seat_name(opponent), loss_opp]


func _advance_round(skipped := false) -> void:
	if _match_ended:
		return
	_write_crash_trace("round_end")
	# Skip can land between the last lethal hit and the commander's impact.
	_apply_loss(false)
	_field.clear_volley()
	_inspector.dismiss()
	fighting = false
	_trigger_fx.clear()
	if is_instance_valid(_royalty_meteor_fx):
		if _royalty_meteor_fx.has_method("clear"):
			_royalty_meteor_fx.clear()
		else:
			_royalty_meteor_fx._meteors.clear()
			_royalty_meteor_fx.queue_redraw()
	arena.fx_clear()
	arena.battle_fx.set_timing(false, 1.)
	_score.stop_all(true)
	if _sim and not _sim.finished:
		_keywords.unbind_combat_hooks(_sim)
	if _local_team == 1:
		var orbit := arena.orion_cam
		orbit.drive_pose(orbit.yaw - PI, orbit.pitch, orbit.zoom, orbit.get_focus())
	_local_team = 0
	_combat_seats.clear()
	if _online_active:
		# MatchSystems holds a weak battle_ref for round-end equipment and rewards.
		_online_settling_sim = _sim
	_sim = null
	in_overtime = false
	overtime_left = 0.0
	if _online_active:
		_online_after_battle(skipped)
		return
	_settle_idle_ai_battles()
	var finished: bool = _life[0] <= 0 or _life.slice(1).max() <= 0
	if finished:
		_match_ended = true
		# Salvage clears both arrays and detaches fittings in place.
		CONTEXT.won = _life[0] > 0
		var context: Script = CONTEXT
		context.set_meta(&"match_summary", OVER.capture_summary(self, CONTEXT.won))
	for i in _life.size():
		if _life[i] <= 0:
			_match.on_seat_eliminated(_seats[i], _seats.filter(func(s): return _life[s.seat] > 0))
	if finished:
		_score.fade_out_music(.32)
		get_tree().change_scene_to_file("res://scenes/starchess/sc_over.tscn")
		return
	# 抢头彩是独立环节：第 3/7/11 回合战斗结束后立即开启，不占回合数、不发下一回合收入、
	# 不动锁定货架；关闭抢头彩面板后才正式进入第 4/8/12 回合整备。
	if _round in BOOK.ROUNDS and _last_auction != _round:
		_auction(_round_to_auction_stage(_round))
		if skipped:
			_score.play_stinger("resolved")
		return
	_enter_next_round_prep(skipped)


func _round_to_auction_stage(round_num: int) -> int:
	return clampi(int(BOOK.ROUNDS.find(round_num)) + 1, 1, 3)


func _enter_next_round_prep(skipped := false) -> void:
	_support_minimized = false
	_round += 1
	_write_crash_trace("next_round_prep")
	time_left = _prep_time_limit()
	# 抢头彩入场时已预发下一回合星币，正式开整备不再重复发放同一笔收入。
	if _auction_income_for_round != _round:
		_energy += energy_income(_round)
	_seats[0].coins = _energy
	if not skipped:
		EveUiAudio.play("economy.income")
	if not _start_prep():
		return
	_kept_offers = shop_locked
	shop_locked = false
	if not _kept_offers and not _refresh_shop():
		return
	if _online_active and _online_human_count < _seats.size():
		_online_ensure_ai_ready(_online_human_count)
	else:
		_prepare_enemies()
	_refresh_all()
	_resume()


func _auction(stage := 1) -> void:
	if _desk != null or fighting or _match_ended or _life[0] <= 0:
		return
	_close_picker()
	_last_auction = _round
	_auction_stage = clampi(stage, 1, 3)
	_in_standalone_auction = true
	_auction_prize_ship = false
	_inspector.dismiss()
	_inspector.clear_preview()
	# 进入抢头彩即按下一回合（R4/R8/R12）标准给所有存活玩家发星币；正式进该回合整备时不重复发放。
	var next_round_no := _round + 1
	var auction_income := energy_income(next_round_no)
	_auction_income_for_round = next_round_no
	_ai_auction_income_for_round = next_round_no
	_energy += auction_income
	_seats[0].coins = _energy
	_seats[0].energy = _energy
	for ai_i in range(1, _life.size()):
		if _life[ai_i] > 0:
			_opponent_energy[ai_i] += auction_income
			_seats[ai_i].coins = _opponent_energy[ai_i]
	var rows := []
	var level_map := {}
	for i in _life.size():
		if _life[i] <= 0:
			continue
		var likes := [commanders[i].empire_cn]
		if i == 0:
			for unit in _units:
				likes.append(unit.faction_cn)
		# 钱包已包含上面预发的下一回合收入，抢头彩结束后直接按该钱包结算余款与分红。
		var credit := _match._effects(_seats[i], "credit")
		rows.append({"id": i, "name": seat_display_name(i), "hp":_life[i], "ai": i>0,
				"level": int(_seats[i].level),
				"commander": commander_portrait(i), "credit_limit":0 if credit.is_empty() else int(credit[0].limit),
				"coin":_energy if i==0 else _opponent_energy[i], "likes": likes})
		level_map[i] = int(_seats[i].level)
	# Filter before quoting. Never substitute a different ship after a bid.
	var model := BOOK.new(rows, _round, CONTEXT.seed_value, func(ship: Dictionary) -> bool:
		return _match.pool.get(str(ship.get("ship_key", ship.get("id", ""))), 0) > 0,
		_auction_stage, _match._by_tier, EFFECT_TABLE.auction_pool(), level_map)
	model.reserve_ship = _match.take_from_pool
	model.next_income = auction_income
	_desk = DESK.new()
	if is_instance_valid(_fleet_hud) and bool(_fleet_hud.get("_detail_open")):
		_fleet_hud._close_detail()
	_settings_button.hide()
	_desk.phase_clock = true
	_canvas.add_child(_desk)
	_desk.open(model, 0, _score, _inspector)
	_banner.announce(BANNER.Phase.AUCTION, _round, Vector2(960, 67))
	model.settled.connect(_clear_auction, CONNECT_ONE_SHOT)
	_desk.closed.connect(_resume, CONNECT_ONE_SHOT)
	# Normal settlement has already faded the deck. A direct skip retains
	# its pixels in the crossfade while removing all card targets immediately.
	cancel_card_target()
	_tactical_rail.cancel_rack_drag()
	_deck.settle_card_fx()
	_deck.shop_open = false
	_deck.visible = false
	_commander_hud.set_selector_open(false)
	_sync_rail()
	_hud.depart()
	_field.slide(false, Vector2.ZERO, 0., .42)
	_field.set_exchange(true)
	arena.background.apply_system(hash([CONTEXT.seed_value, _round]))


func _clear_auction() -> void:
	if _desk == null:
		return
	_banner.dismiss()
	# 先同步玩家手上数组引用（s.hand / s.tactics），结算过程中不动下回合货架与回合号。
	var player := _sync_seat0_in()
	_deck.transfer_card = {}
	_auction_lot = {}
	_auction_prize_ship = false

	# 本轮拍品快照供「头彩重现」使用（含效应牌拍品），先写入所有 seat 再触发支援事件。
	var lot_views: Array = []
	for lot: Dictionary in _desk.book.lots:
		if str(lot.get("kind", "ship")) == "effect":
			var edef: Dictionary = lot.get("effect", {})
			lot_views.append({"id": str(edef.id), "effect_card_id": str(edef.id), "is_effect_card": true,
					"name": str(edef.name), "tier": int(edef.tier), "desc": str(edef.get("text", "")),
					"card_kind": "tactic", "category": "effect"})
		else:
			lot_views.append(_match._fresh(str(lot.ship.ship_key)))

	for id: int in _desk.book.receipts:
		var receipt: Dictionary = _desk.book.receipts[id]
		var lot: Dictionary = receipt.lot
		var s: Dictionary = _seats[id]
		s.round = _round
		s.coins = int(receipt.balance)
		s.energy = s.coins
		s["auction_offers"] = lot_views.duplicate(true)
		s["auction_stage"] = _auction_stage
		s["auction_won"] = ""
		var won := false
		if not lot.is_empty():
			if str(lot.get("kind", "ship")) == "effect":
				var ed: Dictionary = lot.get("effect", {})
				var tok := EFFECT_CARDS.grant_to(_match, s, str(ed.id), _rng)
				if not tok.is_empty():
					won = true
					s["auction_won"] = str(ed.id)
					s["auction_receipt"] = {"id": str(ed.id), "is_effect_card": true, "name": str(ed.name)}
			else:
				# 新规则：第 1、2 次抢头彩只给舰船本身，不再附带拍卖模块。
				var card := _match._fresh(str(lot.ship.ship_key))
				if not card.is_empty():
					won = true
					s.get_or_add("hand", []).append(card)
					s["auction_won"] = str(card.id)
					s["auction_receipt"] = card
					if id == 0:
						_auction_lot = card
						_auction_prize_ship = true
						_deck.transfer_card = card
		if id != 0:
			_opponent_energy[id] = s.coins
		# on_auction_end 内部记录竞拍消费、触发「头彩好手」等支援事件、给中标者基础装备。
		_match.on_auction_end(s, _rng, int(receipt.paid), won)

	player.deploy_locked = _match._has(player, "credit") and player.get("coins", 0) < 0
	_sync_seat0_out()
	_refresh_all()


func _resume() -> void:
	_support_minimized = false
	if _online_active and _desk:
		_online_on_auction_closed()
		return
	if _match_ended:
		return
	var from_auction := _in_standalone_auction
	_in_standalone_auction = false
	var won_lot: bool = _auction_prize_ship and str(_auction_lot.get("card_kind", "ship")) == "ship"
	if _desk:
		_field.slide(true, Vector2.ZERO, 0., .54)
	_desk = null
	if from_auction:
		# 独立抢头彩结束，现在正式进入下一回合（第 4/8/12 回合）整备。
		_enter_next_round_prep(false)
		return
	_settings_button.show()
	_field.set_exchange(false)
	_deck.collapse(false, won_lot, not _kept_offers)
	_sync_rail()
	if won_lot:
		_deck.deliver_auction_prize()
	_auction_lot = {}
	_auction_prize_ship = false
	_play_events(_seats[0], _field.allies)
	_hud.arrive()
	_refresh_all()
	_banner.announce(BANNER.Phase.PREP, _round, _hud.CLOCK)
	_score.play_music("prep")
	EveUiAudio.play("round.prep")


# ───────────────────────── P3 联机（房主权威 + 镜像对手 MVP）─────────────────────────

func _online_units_from(src: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if typeof(src) == TYPE_ARRAY:
		for u in src as Array:
			if typeof(u) == TYPE_DICTIONARY:
				out.append((u as Dictionary).duplicate(true))
	return out


func _online_setup_network() -> void:
	_online_client = ONLINE_CLIENT.new()
	_online_client.name = "ScOnlineClient"
	add_child(_online_client)
	_online_client.state_received.connect(_online_on_state)
	_online_client.report_confirmed.connect(_online_on_report_confirmed)
	_online_client.request_failed.connect(_online_on_request_failed)
	_online_client.start(str(CONTEXT.online_room_code))
	_online_phase = "QUEUE"
	time_left = _prep_time_limit()
	_online_show_wait("连接对局服务器…")


func _online_on_request_failed(kind: String, msg: String) -> void:
	if _match_ended:
		return
	if kind == "gone" and _online_dissolving:
		_online_complete_exit(false)
		return
	if _online_exiting:
		return
	if kind in ["commander", "ready", "start"]:
		_online_cmdr_error = msg
		_refresh_online_cmdr_ui()
		return
	if kind == "auth":
		ONLINE_CLIENT.ACCOUNT.clear_session()
		_online_force_return_to_lobby("登录已失效，请重新登录")
		return
	if kind == "gone":
		_online_force_return_to_lobby("房间已解散，正在返回大厅…")
		return
	# [WHY] report/ack/wallet 由客户端自动重试瞬时网络失败；若最终仍失败（例如 4xx / 对局已变化），
	# 必须清掉“已发送”标记，否则状态轮询永远不会再补发，整局会卡在等待阶段。
	if kind == "report":
		_online_reported_table = ""
	elif kind == "ack":
		_online_acked_table = ""
	elif kind == "wallet":
		_online_wallet_sent_round = 0
	if (kind == "report" or kind == "ack") and (_online_phase == "TRANSITION" or _online_phase == "BATTLE"):
		_online_show_wait("同步战斗结果失败，正在重试…")
	elif kind == "fleet" and _online_phase == "PREP":
		_online_last_fleet_sig = ""  # 下一拍整备同步循环会重传最新快照


func _online_capture_outcome(winner: int, survivor_count: int) -> void:
	var out := {"draw": winner < 0, "winner_team": winner, "survivors": survivor_count, "self_dmg": 0, "opp_dmg": 0}
	if winner < 0:
		out["draw"] = true
		out["self_dmg"] = maxi(0, _match.commander_damage(_seats[0], _match.DRAW_DAMAGE))
		out["opp_dmg"] = maxi(0, _match.commander_damage(_seats[opponent], _match.DRAW_DAMAGE))
	else:
		var loser_seat := opponent if winner == 0 else 0
		var incoming: int = _match.defeat_damage(_round, survivor_count)
		_online_raw_loss = maxi(1, _match.commander_damage(_seats[loser_seat], incoming))
		if loser_seat == 0:
			out["self_dmg"] = _online_raw_loss
		else:
			out["opp_dmg"] = _online_raw_loss
	_online_out = out




func _online_push_fleet(force: bool) -> void:
	if not _online_started_once or _online_exiting or _online_client == null or _online_phase != "PREP":
		return
	var snap: Dictionary = _online_wire(_online_fleet_snapshot())
	var sig := str(hash(JSON.stringify(snap)))
	if not force and sig == _online_last_fleet_sig:
		return
	_online_last_fleet_sig = sig
	_online_client.request_fleet(_round, snap)


func _online_prep_timer_end() -> void:
	if not _online_active:
		return
	time_left = 0.0
	if _online_phase != "PREP" or _online_prep_timeout_sent:
		return
	_online_prep_timeout_sent = true
	_cancel_online_interaction()
	_online_push_fleet(true)
	_online_show_wait("阵容已锁定，等待开战…")


func _make_online_bar_button(label_text: String, rect: Rect2, cb: Callable) -> Button:
	var b := Button.new()
	b.text = label_text
	b.position = rect.position
	b.size = rect.size
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", ONLINE_CMDR_BOLD)
	b.add_theme_font_size_override("font_size", 17)
	b.add_theme_color_override("font_color", Color("dbe8f2"))
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color("68b5d6"))
	for state_name in ["normal", "hover", "pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.025, 0.05, 0.085, 0.9)
		if state_name == "hover":
			sb.bg_color = Color(0.07, 0.14, 0.21, 0.96)
		elif state_name == "pressed":
			sb.bg_color = Color(0.04, 0.1, 0.16, 0.96)
		elif state_name == "disabled":
			sb.bg_color = Color(0.025, 0.05, 0.085, 0.45)
		sb.border_color = Color("68b5d6") if state_name in ["normal", "hover"] else Color("3c5060")
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(6)
		b.add_theme_stylebox_override(state_name, sb)
	EveTouchUI.min_button(b)
	b.pressed.connect(cb)
	return b


func _setup_online_room_controls() -> void:
	if not _online_active:
		return
	if _online_dissolve_btn == null:
		_online_dissolve_btn = _make_online_bar_button("解散房间", Rect2(1340, 16, 128, 44), _on_online_dissolve_pressed)
		_online_dissolve_btn.name = "OnlineDissolveRoom"
		_online_dissolve_btn.accessibility_name = "解散房间"
		_online_dissolve_btn.tooltip_text = "房主解散房间，所有成员回到大厅后可以重新开房"
		_canvas.add_child(_online_dissolve_btn)
	_update_online_room_controls(0.0)


func _update_online_room_controls(_delta: float) -> void:
	if not _online_active:
		return
	if _online_cmdr_layer != null and is_instance_valid(_online_cmdr_layer):
		if _online_phase == "COMMANDER":
			# 选将阶段界面常驻；仅设置菜单打开或离场时让位，关闭设置后自动恢复。
			if not _online_cmdr_layer.visible and not _online_exiting and not _settings.visible:
				_online_cmdr_layer.visible = true
		elif _online_cmdr_layer.visible:
			_online_cmdr_layer.visible = false
	if _online_dissolve_btn != null and is_instance_valid(_online_dissolve_btn):
		_online_dissolve_btn.visible = _online_role == "host" and CONTEXT.online_room_mode != "ranked" \
				and _online_human_count <= 1 \
				and not _match_ended and not _fleet_panel_open and not _desk and not _settings.visible and not _picker
		_online_dissolve_btn.disabled = _online_exiting
		_online_dissolve_btn.text = "确认解散" if int(Time.get_ticks_msec()) < _online_dissolve_armed_until else "解散房间"


func _ensure_online_cmdr_panel() -> void:
	if _online_cmdr_layer != null and is_instance_valid(_online_cmdr_layer):
		return
	_online_cmdr_layer = Control.new()
	_online_cmdr_layer.name = "OnlineCommanderPicker"
	_online_cmdr_layer.position = Vector2.ZERO
	_online_cmdr_layer.size = SURFACE.BASE
	_online_cmdr_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	_online_cmdr_layer.z_index = 120
	_online_cmdr_layer.visible = false
	_canvas.add_child(_online_cmdr_layer)
	var scrim := ColorRect.new()
	scrim.color = Color(0.01, 0.02, 0.04, 0.72)
	scrim.size = SURFACE.BASE
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	_online_cmdr_layer.add_child(scrim)

	# 中央选将面板
	_online_cmdr_panel = PanelContainer.new()
	_online_cmdr_panel.position = Vector2(480, 96)
	_online_cmdr_panel.size = Vector2(880, 888)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.035, 0.055, 0.085, 0.98)
	sb.border_color = Color("68b5d6")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 28.0
	sb.content_margin_right = 28.0
	sb.content_margin_top = 22.0
	sb.content_margin_bottom = 22.0
	_online_cmdr_panel.add_theme_stylebox_override("panel", sb)
	_online_cmdr_layer.add_child(_online_cmdr_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_online_cmdr_panel.add_child(box)
	var title := Label.new()
	title.text = "选择指挥官"
	title.add_theme_font_override("font", ONLINE_CMDR_BOLD)
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color("eef5fa"))
	box.add_child(title)
	var hint := Label.new()
	hint.text = "每位玩家各自选择，可重复选择同一位指挥官；点「确定」后锁定。"
	hint.add_theme_font_override("font", ONLINE_CMDR_FONT)
	hint.add_theme_font_size_override("font_size", 15)
	hint.add_theme_color_override("font_color", Color("9fb3c4"))
	box.add_child(hint)
	_online_cmdr_status = Label.new()
	_online_cmdr_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_online_cmdr_status.custom_minimum_size = Vector2(0.0, 52.0)
	_online_cmdr_status.add_theme_font_override("font", ONLINE_CMDR_FONT)
	_online_cmdr_status.add_theme_font_size_override("font_size", 17)
	_online_cmdr_status.add_theme_color_override("font_color", Color("e2be78"))
	box.add_child(_online_cmdr_status)
	var roster := CMDS_KITS.playable_commanders()
	_online_cmdr_group = ButtonGroup.new()
	_online_cmdr_buttons.clear()
	for i in roster.size():
		var cmd_row: Dictionary = roster[i]
		var btn := Button.new()
		btn.name = "PickCommander%d" % i
		btn.text = "%s  ·  %s  ·  %s\n%s" % [str(cmd_row.get("name", "")), str(cmd_row.get("empire_cn", "")), str(cmd_row.get("bias", "")), str(cmd_row.get("desc", ""))]
		btn.toggle_mode = true
		btn.button_group = _online_cmdr_group
		btn.custom_minimum_size = Vector2(820.0, 88.0)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_override("font", ONLINE_CMDR_FONT)
		btn.add_theme_font_size_override("font_size", 16)
		_apply_online_cmdr_card_style(btn)
		btn.pressed.connect(_on_online_cmdr_card_pressed.bind(i))
		box.add_child(btn)
		_online_cmdr_buttons.append(btn)
	_online_cmdr_action_btn = Button.new()
	_online_cmdr_action_btn.name = "OnlineCommanderAction"
	_online_cmdr_action_btn.custom_minimum_size = Vector2(0.0, 54.0)
	_online_cmdr_action_btn.focus_mode = Control.FOCUS_NONE
	_online_cmdr_action_btn.add_theme_font_override("font", ONLINE_CMDR_BOLD)
	_online_cmdr_action_btn.add_theme_font_size_override("font_size", 20)
	_online_cmdr_action_btn.pressed.connect(_on_online_cmdr_action_pressed)
	box.add_child(_online_cmdr_action_btn)

	# 右侧本局指挥官记录表（AI 也列入）
	var rp := PanelContainer.new()
	rp.name = "OnlineCommanderRoster"
	rp.position = Vector2(1388, 96)
	rp.size = Vector2(500, 888)
	var rsb := StyleBoxFlat.new()
	rsb.bg_color = Color(0.03, 0.048, 0.075, 0.96)
	rsb.border_color = Color("3c5060")
	rsb.set_border_width_all(1)
	rsb.set_corner_radius_all(8)
	rsb.content_margin_left = 18.0
	rsb.content_margin_right = 18.0
	rsb.content_margin_top = 18.0
	rsb.content_margin_bottom = 18.0
	rp.add_theme_stylebox_override("panel", rsb)
	_online_cmdr_layer.add_child(rp)
	var rbox := VBoxContainer.new()
	rbox.add_theme_constant_override("separation", 10)
	rp.add_child(rbox)
	var rtitle := Label.new()
	rtitle.text = "本局指挥官记录"
	rtitle.add_theme_font_override("font", ONLINE_CMDR_BOLD)
	rtitle.add_theme_font_size_override("font_size", 22)
	rtitle.add_theme_color_override("font_color", Color("eef5fa"))
	rbox.add_child(rtitle)
	_online_cmdr_roster_box = VBoxContainer.new()
	_online_cmdr_roster_box.add_theme_constant_override("separation", 8)
	_online_cmdr_roster_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rbox.add_child(_online_cmdr_roster_box)


func _apply_online_cmdr_card_style(btn: Button) -> void:
	for state_name in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.05, 0.085, 0.13, 0.95)
		if state_name == "hover" or state_name == "hover_pressed":
			sb.bg_color = Color(0.08, 0.14, 0.2, 0.98)
		elif state_name == "pressed":
			sb.bg_color = Color(0.12, 0.22, 0.3, 0.98)
		elif state_name == "disabled":
			sb.bg_color = Color(0.04, 0.06, 0.09, 0.7)
		sb.border_color = Color("68b5d6") if state_name in ["pressed", "hover_pressed"] else Color("3c5060")
		sb.set_border_width_all(2 if state_name in ["pressed", "hover_pressed"] else 1)
		sb.set_corner_radius_all(6)
		sb.content_margin_left = 16.0
		sb.content_margin_right = 16.0
		btn.add_theme_stylebox_override(state_name, sb)


func _online_show_commander_stage(me: Dictionary, seats: Array) -> void:
	_hide_online_wait()
	_ensure_online_cmdr_panel()
	_online_cmdr_seats = seats.duplicate(true)
	_online_cmdr_me = me.duplicate(true)
	var me_cmd: Variant = me.get("commander", null)
	if me_cmd != null:
		_online_cmdr_picked = int(me_cmd)
	if _online_cmdr_layer != null:
		_online_cmdr_layer.visible = true
	_refresh_online_cmdr_ui()


func _online_hide_commander_stage() -> void:
	_online_cmdr_error = ""
	if _online_cmdr_layer != null and is_instance_valid(_online_cmdr_layer):
		_online_cmdr_layer.visible = false


func _refresh_online_cmdr_ui() -> void:
	if _online_cmdr_layer == null or not is_instance_valid(_online_cmdr_layer):
		return
	var locked := bool(_online_cmdr_me.get("commander_locked", false))
	var is_host := bool(_online_cmdr_me.get("is_host", _online_role == "host"))
	var ready := bool(_online_cmdr_me.get("ready", false))
	var picked := _online_cmdr_picked
	if locked and picked < 0:
		var mc: Variant = _online_cmdr_me.get("commander", null)
		if mc != null:
			picked = int(mc)
	for i in _online_cmdr_buttons.size():
		var b: Button = _online_cmdr_buttons[i]
		b.disabled = locked
		b.button_pressed = (i == picked)
	var pending := 0
	for sd in _online_cmdr_seats:
		if typeof(sd) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = sd
		if not bool(d.get("alive", false)) or bool(d.get("is_ai", false)) or bool(d.get("is_host", false)):
			continue
		if not bool(d.get("ready", false)):
			pending += 1
	if _online_cmdr_action_btn != null:
		_online_cmdr_action_btn.disabled = false
		if not locked:
			_online_cmdr_action_btn.text = "确定"
			_online_cmdr_action_btn.disabled = picked < 0
		elif is_host:
			_online_cmdr_action_btn.text = "开始"
			_online_cmdr_action_btn.disabled = pending > 0
		elif ready:
			_online_cmdr_action_btn.text = "已准备"
			_online_cmdr_action_btn.disabled = true
		else:
			_online_cmdr_action_btn.text = "准备"
	if _online_cmdr_status != null:
		var msg := ""
		if not _online_cmdr_error.is_empty():
			msg = _online_cmdr_error
		elif not locked:
			msg = "请选择一位指挥官，点击「确定」锁定。"
		elif is_host:
			if pending > 0:
				msg = "已锁定。等待其他玩家准备（还剩 %d 人）…" % pending
			else:
				msg = "所有玩家（含 AI）已准备，可以点击「开始」。"
		elif ready:
			msg = "已准备，等待房主开始…"
		else:
			msg = "指挥官已锁定，点击「准备」等待房主开始。"
		_online_cmdr_status.text = msg
		_online_cmdr_status.add_theme_color_override("font_color", Color("e2be78") if _online_cmdr_error.is_empty() else Color("ff8a80"))
	_refresh_online_cmdr_roster()


func _refresh_online_cmdr_roster() -> void:
	if _online_cmdr_roster_box == null or not is_instance_valid(_online_cmdr_roster_box):
		return
	for ch in _online_cmdr_roster_box.get_children():
		_online_cmdr_roster_box.remove_child(ch)
		ch.queue_free()
	var roster := CMDS_KITS.playable_commanders()
	for sd in _online_cmdr_seats:
		if typeof(sd) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = sd
		if str(d.get("phase", "")) == "OUT":
			continue
		var is_me := int(d.get("slot", -1)) == _online_my_slot
		var row := PanelContainer.new()
		var rsb := StyleBoxFlat.new()
		rsb.bg_color = Color(0.07, 0.12, 0.18, 0.95) if is_me else Color(0.045, 0.065, 0.095, 0.9)
		rsb.border_color = Color("68b5d6") if is_me else Color("2c3e4e")
		rsb.set_border_width_all(1)
		rsb.set_corner_radius_all(5)
		rsb.content_margin_left = 12.0
		rsb.content_margin_right = 12.0
		rsb.content_margin_top = 8.0
		rsb.content_margin_bottom = 8.0
		row.add_theme_stylebox_override("panel", rsb)
		_online_cmdr_roster_box.add_child(row)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 2)
		row.add_child(vb)
		var tags: Array = []
		if bool(d.get("is_host", false)):
			tags.append("房主")
		if bool(d.get("is_ai", false)):
			tags.append("AI")
		if is_me:
			tags.append("你")
		var tag_txt := ""
		if not tags.is_empty():
			tag_txt = " [" + "/".join(PackedStringArray(tags)) + "]"
		var top := Label.new()
		top.text = "%d号位  %s%s" % [int(d.get("slot", 0)) + 1, str(d.get("display_id", "")), tag_txt]
		top.add_theme_font_override("font", ONLINE_CMDR_BOLD)
		top.add_theme_font_size_override("font_size", 16)
		top.add_theme_color_override("font_color", Color("eef5fa"))
		vb.add_child(top)
		var cmd_txt := "未选择"
		var cmd_color := Color("8fa3b5")
		var mc: Variant = d.get("commander", null)
		if mc != null and int(mc) >= 0 and int(mc) < roster.size():
			var cmd_row: Dictionary = roster[int(mc)]
			cmd_txt = "指挥官：%s（%s）" % [str(cmd_row.get("name", "")), str(cmd_row.get("empire_cn", ""))]
			cmd_color = Color("e2be78")
		var mid := Label.new()
		mid.text = cmd_txt
		mid.add_theme_font_override("font", ONLINE_CMDR_FONT)
		mid.add_theme_font_size_override("font_size", 14)
		mid.add_theme_color_override("font_color", cmd_color)
		vb.add_child(mid)
		var st_txt := "选择中…"
		if bool(d.get("is_ai", false)) or bool(d.get("ready", false)):
			st_txt = "已准备"
		elif bool(d.get("commander_locked", false)):
			st_txt = "已锁定"
		var bottom := Label.new()
		bottom.text = st_txt
		bottom.add_theme_font_override("font", ONLINE_CMDR_FONT)
		bottom.add_theme_font_size_override("font_size", 12)
		bottom.add_theme_color_override("font_color", Color("7fd1a0") if st_txt == "已准备" else Color("9fb3c4"))
		vb.add_child(bottom)


func _on_online_cmdr_card_pressed(idx: int) -> void:
	if bool(_online_cmdr_me.get("commander_locked", false)):
		return
	if idx < 0 or idx >= _online_cmdr_buttons.size():
		return
	_online_cmdr_picked = idx
	_online_cmdr_error = ""
	EveUiAudio.play("commander.select")
	_refresh_online_cmdr_ui()


func _on_online_cmdr_action_pressed() -> void:
	if _online_client == null or _online_exiting:
		return
	_online_cmdr_error = ""
	var locked := bool(_online_cmdr_me.get("commander_locked", false))
	var is_host := bool(_online_cmdr_me.get("is_host", _online_role == "host"))
	var ready := bool(_online_cmdr_me.get("ready", false))
	if not locked:
		if _online_cmdr_picked < 0:
			return
		if _online_cmdr_action_btn != null:
			_online_cmdr_action_btn.disabled = true
		_online_client.request_commander(_online_cmdr_picked)
	elif is_host:
		if _online_cmdr_action_btn != null:
			_online_cmdr_action_btn.disabled = true
		_online_client.request_match_start()
	elif not ready:
		if _online_cmdr_action_btn != null:
			_online_cmdr_action_btn.disabled = true
		_online_client.request_match_ready()


func _online_apply_commanders_from_state(seats: Array, include_ai := true) -> void:
	var roster := CMDS_KITS.playable_commanders()
	if roster.is_empty():
		return
	var ai_changed := false
	for sd in seats:
		if typeof(sd) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = sd
		var slot := int(d.get("slot", -1))
		if slot < 0 or slot >= _seats.size():
			continue
		var mc: Variant = d.get("commander", null)
		if mc == null:
			continue
		var c := int(mc)
		if c < 0 or c >= roster.size():
			continue
		var li := int(ONLINE_MATCH.host_to_local(slot, _online_my_slot))
		if li < 0 or li >= _seats.size():
			continue
		if int(_seats[li].get("commander_index", -1)) == c:
			continue
		var new_cmd: Dictionary = roster[c].duplicate(true)
		var new_id := str(new_cmd.get("id", ""))
		if li == 0:
			_apply_online_seat0_commander(c, new_cmd)
		elif li >= _online_human_count:
			if not include_ai:
				continue
			_rebuild_online_ai_seat(li, c, new_cmd)
			ai_changed = true
		else:
			commanders[li] = new_cmd
			_seats[li]["commander"] = new_cmd
			_seats[li]["commander_index"] = c
			_seats[li]["kit"] = CMDS_KITS.new_state(new_id, li, _seat_seed())
	if ai_changed:
		_prepare_enemies(true)


func _apply_online_seat0_commander(c: int, new_cmd: Dictionary) -> void:
	var new_id := str(new_cmd.get("id", ""))
	var old_cmd: Dictionary = _seats[0].get("commander", {}) as Dictionary if typeof(_seats[0].get("commander", {})) == TYPE_DICTIONARY else {}
	var old_id := str(old_cmd.get("id", ""))
	_drop_hive_cards_for_commander_change(old_id, new_id)
	var s := _sync_seat0_in()
	for i in range(s.tactics.size() - 1, -1, -1):
		var card: Dictionary = s.tactics[i]
		if card.has("commander_id") or card.get("commander_tag") == "专属" or card.id in ["copy_ship", "small_invest", "invest_genius"]:
			s.tactics.remove_at(i)
	commanders[0] = new_cmd
	_seats[0]["commander"] = new_cmd
	_seats[0]["commander_index"] = c
	CONTEXT.commander_index = c
	var new_kit: Dictionary = CMDS_KITS.new_state(new_id, 0, _seat_seed())
	s.kit = new_kit
	if new_id == CMDS_KITS.MOTHERHIVE:
		_hand.append(new_kit.hive)
	_sync_online_commander()
	_begin_commander_round(s)
	_sync_seat0_out()
	_refresh_all()
	if is_instance_valid(_commander_hud):
		_commander_hud.sync_state(CMDS_KITS.snapshot(s.kit, _units))
	_online_last_fleet_sig = ""


func _rebuild_online_ai_seat(li: int, c: int, new_cmd: Dictionary) -> void:
	var new_id := str(new_cmd.get("id", ""))
	var old_name := str(_seats[li].get("display_name", ""))
	var seat: Dictionary = _match.new_seat(li, new_cmd)
	seat.commander_index = c
	seat.commander = new_cmd
	seat.kit = CMDS_KITS.new_state(new_id, li, _seat_seed())
	seat.events = []
	seat.hp = _life[li]
	if not old_name.is_empty():
		seat.display_name = old_name
	_seats[li] = seat
	commanders[li] = new_cmd
	_opponent_energy[li] = START_ENERGY
	_opponent_levels[li] = 1


func _drop_hive_cards_for_commander_change(old_id: String, new_id: String) -> void:
	if old_id != CMDS_KITS.MOTHERHIVE or new_id == CMDS_KITS.MOTHERHIVE:
		return
	for i in range(_hand.size() - 1, -1, -1):
		if typeof(_hand[i]) == TYPE_DICTIONARY and MATCH_SYSTEMS.is_motherhive(_hand[i] as Dictionary):
			_hand.remove_at(i)
	var removed_unit := false
	for i in range(_units.size() - 1, -1, -1):
		if typeof(_units[i]) == TYPE_DICTIONARY and MATCH_SYSTEMS.is_motherhive(_units[i] as Dictionary):
			_units.remove_at(i)
			removed_unit = true
	if removed_unit:
		_field.stage()


func _cancel_online_interaction() -> void:
	if is_instance_valid(_online_cmdr_layer):
		_online_cmdr_layer.hide()
	_close_picker()
	cancel_card_target()
	_tactical_rail.cancel_rack_drag()
	_field.cancel_drag()
	_commander_hud.set_selector_open(false)
	_inspector.dismiss()
	_inspector.clear_preview()


func _sync_online_commander() -> void:
	if is_instance_valid(_field._probes):
		_field._probes.sync_round(true)
	if is_instance_valid(_fleet_hud):
		_fleet_hud._commander_id = fleet_commander_id()
		_fleet_hud._reload_active_plan()


func _on_online_dissolve_pressed() -> void:
	if _online_role != "host" or _online_exiting or CONTEXT.online_room_mode == "ranked" or _desk or _fleet_panel_open:
		return
	var now := int(Time.get_ticks_msec())
	if now >= _online_dissolve_armed_until:
		_online_dissolve_armed_until = now + 3000
		if _online_dissolve_btn != null:
			_online_dissolve_btn.text = "确认解散"
		_online_toast("再点一次「确认解散」解散房间")
		return
	_online_dissolve_armed_until = 0
	_online_dissolve_now.call_deferred()


func _online_dissolve_now() -> void:
	if _online_exiting or _match_ended or CONTEXT.online_room_mode == "ranked":
		return
	_online_dissolving = true
	_begin_online_exit("正在解散房间…")
	var res: Dictionary = await _online_client.dissolve_room_now(3.0)
	if not is_inside_tree() or not _online_dissolving:
		return
	var status := int(res.get("code", 0))
	if status == 401:
		ONLINE_CLIENT.ACCOUNT.clear_session()
		_online_complete_exit(false)
	elif res.get("ok", false) or status == 404:
		_online_complete_exit(false)
	else:
		_online_exit_failed("解散失败", res)


func _online_toast(text: String) -> void:
	_online_show_wait(text)
	var toast_id := _online_toast_id
	await get_tree().create_timer(3.0).timeout
	if is_inside_tree() and toast_id == _online_toast_id:
		_hide_online_wait()


func _online_show_wait(text: String) -> void:
	_online_toast_id += 1
	if _online_wait_label == null or not is_instance_valid(_online_wait_label):
		_online_wait_label = Label.new()
		_online_wait_label.name = "OnlineWait"
		_online_wait_label.add_theme_font_override("font", SURFACE.BOLD)
		_online_wait_label.add_theme_font_size_override("font_size", 24)
		_online_wait_label.add_theme_color_override("font_color", Color("e2be78"))
		_online_wait_label.add_theme_color_override("font_outline_color", Color(0.01, 0.03, 0.06, 0.92))
		_online_wait_label.add_theme_constant_override("outline_size", 6)
		_online_wait_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_online_wait_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_online_wait_label.position = Vector2(460., 30.)
		_online_wait_label.size = Vector2(1000., 40.)
		_canvas.add_child(_online_wait_label)
	_online_wait_label.text = text
	_online_wait_label.visible = true


func _hide_online_wait() -> void:
	if _online_wait_label != null and is_instance_valid(_online_wait_label):
		_online_wait_label.visible = false


func _ensure_online_elim_panel() -> void:
	if _online_elim_panel != null and is_instance_valid(_online_elim_panel):
		return
	var p := Panel.new()
	p.name = "OnlineElimPanel"
	p.position = Vector2(650., 300.)
	p.size = Vector2(620., 440.)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.035, 0.055, 0.095, 0.96)
	sb.border_color = Color("e2be78")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	p.add_theme_stylebox_override("panel", sb)
	# 独立高层 CanvasLayer：确保名次面板盖在商店/手牌等局内 HUD 之上，不被卡牌反压
	_online_elim_layer = CanvasLayer.new()
	_online_elim_layer.name = "OnlineElimLayer"
	_online_elim_layer.layer = 70
	add_child(_online_elim_layer)
	_online_elim_layer.add_child(p)
	_online_elim_panel = p
	var v := VBoxContainer.new()
	v.position = Vector2(28., 22.)
	v.size = Vector2(564., 396.)
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	_online_elim_title = Label.new()
	_online_elim_title.text = "你已被淘汰"
	_online_elim_title.add_theme_font_override("font", SURFACE.BOLD)
	_online_elim_title.add_theme_font_size_override("font_size", 30)
	_online_elim_title.add_theme_color_override("font_color", Color("e2be78"))
	_online_elim_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_online_elim_title)
	_online_elim_sub = Label.new()
	_online_elim_sub.add_theme_font_override("font", SURFACE.BOLD)
	_online_elim_sub.add_theme_font_size_override("font_size", 20)
	_online_elim_sub.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98))
	_online_elim_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_online_elim_sub)
	_online_elim_body = Label.new()
	_online_elim_body.add_theme_font_size_override("font_size", 17)
	_online_elim_body.add_theme_color_override("font_color", Color(0.78, 0.85, 0.94))
	_online_elim_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_online_elim_body)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24)
	v.add_child(row)
	var stay_btn := Button.new()
	stay_btn.name = "StayBtn"
	stay_btn.text = "继续观战"
	stay_btn.custom_minimum_size = Vector2(160., 42.)
	stay_btn.pressed.connect(_online_elim_dismiss)
	row.add_child(stay_btn)
	var exit_btn := Button.new()
	exit_btn.name = "ExitBtn"
	exit_btn.text = "退出到大厅"
	exit_btn.custom_minimum_size = Vector2(160., 42.)
	exit_btn.pressed.connect(_online_exit_to_lobby)
	row.add_child(exit_btn)
	p.visible = false


func _online_refresh_elim_panel(me: Dictionary, seats: Array) -> void:
	_ensure_online_elim_panel()
	var rank := int(me.get("rank", 0)) if me.get("rank", null) != null else 0
	var locked := bool(me.get("rank_locked", false)) if me.get("rank_locked", null) != null else false
	if rank > 0:
		if locked:
			_online_elim_sub.text = "最终第 %d 名" % rank
		else:
			_online_elim_sub.text = "暂定第 %d 名 · 本回合全部对局结束后锁定" % rank
	else:
		_online_elim_sub.text = "正在结算名次…"
	var rows: Array = []
	for sd in seats:
		if typeof(sd) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = sd
		if str(d.get("phase", "")) == "OUT":
			continue
		rows.append(d)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra := int(a.get("rank", 0)) if a.get("rank", null) != null else 99
		var rb := int(b.get("rank", 0)) if b.get("rank", null) != null else 99
		if ra != rb:
			return ra < rb
		if int(a.get("hp", 0)) != int(b.get("hp", 0)):
			return int(a.get("hp", 0)) > int(b.get("hp", 0))
		return int(a.get("slot", 0)) < int(b.get("slot", 0)))
	var lines: Array = []
	for d in rows:
		var rk := int(d.get("rank", 0)) if d.get("rank", null) != null else 0
		var alive := bool(d.get("alive", false))
		lines.append("第 %d 名   %s   %d 血   %s" % [rk, str(d.get("display_id", "?")), int(d.get("hp", 0)), ("存活" if alive else "已淘汰")])
	_online_elim_body.text = "\n".join(lines)


func _online_enter_eliminated(me: Dictionary, seats: Array) -> void:
	_online_phase = "ELIMINATED"
	time_left = 0.0
	_hide_online_wait()
	_online_refresh_elim_panel(me, seats)
	if _online_elim_panel != null and is_instance_valid(_online_elim_panel):
		_online_elim_panel.visible = not _online_elim_dismissed
	if _online_elim_dismissed:
		_online_show_wait("观战中 · 等待终局结算…")


func _online_elim_dismiss() -> void:
	_online_elim_dismissed = true
	if _online_elim_panel != null and is_instance_valid(_online_elim_panel):
		_online_elim_panel.visible = false
	_online_show_wait("观战中 · 等待终局结算…")


func _begin_online_exit(text: String) -> void:
	_online_exiting = true
	if _desk:
		_online_clear_exchange()
	_score.stop_all()
	_canvas.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	_sync_settings_input()
	_online_show_wait(text)
	_online_wait_label.move_to_front()
	_online_wait_label.z_index = 100


func _online_complete_exit(to_menu: bool) -> void:
	_online_dissolving = false
	_online_exiting = true
	if is_instance_valid(_online_client):
		_online_client.stop()
	_score.stop_all()
	CONTEXT.reset()
	CONTEXT.transition(self, "res://scenes/main_menu.tscn" if to_menu else "res://scenes/starchess/sc_lobby.tscn", 0.2)


func _online_exit_failed(prefix: String, res: Dictionary) -> void:
	_online_dissolving = false
	_online_exiting = false
	_canvas.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
	_sync_settings_input()
	_online_client.start(CONTEXT.online_room_code)
	_online_last_fleet_sig = ""
	_online_reported_table = ""
	_online_acked_table = ""
	_online_wallet_sent_round = 0
	if fighting:
		_score.enter_combat(_round >= 11)
	else:
		_score.play_music("prep")
	var reason := str(res.get("error", "")).strip_edges()
	_online_toast(prefix + "：" + ("网络异常，请重试" if reason.is_empty() else reason))


func _online_exit_to_lobby() -> void:
	if not _online_exiting:
		_leave_online(false)


func _leave_online(to_menu: bool) -> void:
	_begin_online_exit("正在离开房间…")
	var res: Dictionary = {}
	for attempt in 2:
		res = await _online_client.leave_now(2.0)
		if not is_inside_tree():
			return
		var status := int(res.get("code", 0))
		if res.get("ok", false) or status in [401, 403, 404]:
			if status == 401:
				ONLINE_CLIENT.ACCOUNT.clear_session()
			_online_complete_exit(to_menu and status != 403)
			return
		if status > 0 and status < 500 and status != 429:
			break
	_online_exit_failed("离开失败", res)


func _online_force_return_to_lobby(text: String) -> void:
	if _online_exiting:
		return
	_begin_online_exit(text)
	_online_client.stop()
	await get_tree().create_timer(0.9).timeout
	if is_inside_tree():
		_online_complete_exit(false)


func _on_online_settings_back() -> bool:
	if not _online_active or _match_ended:
		return false
	if not _online_exiting:
		_settings.call("_close")
		_leave_online(true)
	return true


func _online_build_summary(won: bool) -> Dictionary:
	var summary: Dictionary = OVER.capture_summary(self, won)
	var st: Dictionary = _online_state
	var st_seats: Array = st.get("seats", []) as Array if typeof(st.get("seats", [])) == TYPE_ARRAY else []
	var by_local := {}
	var alive_count := 0
	var total := 0
	for sd in st_seats:
		if typeof(sd) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = sd
		if str(d.get("phase", "")) == "OUT":
			continue
		total += 1
		if bool(d.get("alive", false)):
			alive_count += 1
		var li := int(ONLINE_MATCH.host_to_local(int(d.get("slot", 0)), _online_my_slot))
		if li >= 0 and li < _seats.size():
			by_local[li] = d
	var places: Array = []
	var my_rank := 0
	for li in _seats.size():
		if not by_local.has(li):
			continue
		var ds: Dictionary = by_local[li]
		var rk := int(ds.get("rank", 0)) if ds.get("rank", null) != null else 0
		if li == 0:
			my_rank = rk
		var row := {"seat": li, "rank": rk, "hp": int(ds.get("hp", 0)),
				"round": int(ds.get("round", _round)), "name": str(ds.get("display_id", ""))}
		var seat_local: Dictionary = _seats[li]
		if seat_local.has("commander_index"):
			row["commander_index"] = int(seat_local["commander_index"])
		places.append(row)
	places.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra := int(a.get("rank", 99))
		var rb := int(b.get("rank", 99))
		if ra != rb:
			return ra < rb
		return int(a.get("seat", 0)) < int(b.get("seat", 0)))
	if my_rank > 0:
		summary["rank"] = my_rank
		summary["won"] = my_rank == 1
	summary["standings"] = places
	summary["eliminated"] = maxi(0, total - alive_count)
	var me_s: Dictionary = st.get("me", {}) as Dictionary if typeof(st.get("me", {})) == TYPE_DICTIONARY else {}
	if me_s.has("round"):
		summary["round"] = int(me_s.get("round", _round))
	return summary


func _online_tick(delta: float) -> bool:
	if not _online_active:
		return false
	if _online_phase == "PREP" and not fighting:
		if _online_prep_timeout_sent:
			return true
		_online_prep_sync_accum += delta
		if _online_prep_sync_accum >= (0.1 if time_left <= 1.0 else 0.6):
			_online_prep_sync_accum = 0.0
			_online_push_fleet(false)
		return false
	# QUEUE / AUCTION_WAIT / AUCTION / 等待结果：冻结本地倒计时，不本地开战
	return true


func _online_table_result(st: Dictionary) -> Dictionary:
	var tb: Variant = st.get("me", {}).get("table")
	if tb is Dictionary and str(tb.get("id", "")) == _online_battle_table and tb.get("result") is Dictionary:
		return tb.result
	return {}


## 服务器状态入口：先同步血量/席位，再按服务器下发的阶段推进本地流程
func _online_on_state(st: Dictionary) -> void:
	if _match_ended or not _online_active or _online_exiting:
		return
	if int(st.get("v", 0)) < int(_online_state.get("v", 0)):
		return
	if fighting:
		if int(st.get("v", 0)) < int(_online_pending_state.get("v", 0)):
			return
		var verdict := _online_table_result(st)
		if not verdict.is_empty():
			_online_verdict = verdict
		_online_pending_state = st
		return
	var me: Dictionary = st.get("me", {})
	var slot := int(me.get("slot", _online_my_slot))
	if slot < 0 or slot >= _seats.size():
		return
	_online_my_slot = slot
	CONTEXT.online_slot = slot
	CONTEXT.online_room_mode = str(st.get("mode", CONTEXT.online_room_mode))
	var ph := str(me.get("phase", "QUEUE"))
	if ph != "COMMANDER":
		_online_hide_commander_stage()
	var my_round := int(me.get("round", _round))
	var ended := bool(st.get("ended", false)) or ph == "END"
	if not ended and my_round < _round:
		return
	_online_state = st
	var au_now: Dictionary = st.auction if st.get("auction") is Dictionary else {}
	if _desk != null:
		_online_pending_state = st
		if _online_auction_book != null and not au_now.is_empty():
			_online_auction_book.sync_view(au_now, _online_hydrate_auction_lot)
		if not ended and ph != "ELIMINATED" and not (au_now.get("phase") == "DONE" and ph == "BATTLE"):
			return
		_online_clear_exchange()
		_online_pending_state = {}
	var tb: Dictionary = me.table if me.get("table") is Dictionary else {}
	var active_tid := str(tb.get("id", ""))
	var tb_round := int(tb.get("round", my_round))
	var entering_battle := ph == "BATTLE" and not active_tid.is_empty() and tb_round >= _round \
			and not _online_finished_tables.has(active_tid)
	if entering_battle and not tb.get("result") is Dictionary:
		# The last accepted fleet is frozen at lock. No income, drafts or shop refresh in BATTLE.
		var locked: Variant = tb.get("locked_fleet", me.get("locked_fleet", me.get("fleet")))
		if locked is Dictionary and not locked.is_empty():
			var ld: Dictionary = locked
			if not ld.has("hand") and not ld.has("offers"):
				# Server-synthesized emptyFleet (prep upload timed out): stash purchased units for next prep, fight empty this round.
				if _online_empty_lock_units.is_empty() and not _units.is_empty():
					_online_empty_lock_units = _units.duplicate(true)
				_units.clear()
				_seats[0].units = []
				_seats[0].erase("combat_prepared")
				_seats[0].erase("combat_cards")
			else:
				_online_restore_fleet(ld, tb_round, true)
	elif not _online_started_once and me.get("fleet") is Dictionary and not me.fleet.is_empty():
		_online_restore_fleet(me.fleet, my_round)
	# Settle previous round AFTER restoring the pre-battle fleet on reconnect so restored fields never clobber settlement.
	var lr: Dictionary = me.last_result if me.get("last_result") is Dictionary else {}
	if not lr.is_empty() and lr.has("winner_slot"):
		var lr_round := int(lr.get("round", 0))
		if lr_round > 0 and lr_round >= _round:
			_online_settle_table(lr_round, lr)
	if ph == "BATTLE" and not active_tid.is_empty() and tb_round >= _round:
		_round = tb_round
		if tb.get("result") is Dictionary:
			_online_settle_table(tb_round, tb.result)
	for finished in _online_finished_tables:
		if finished != active_tid:
			_online_finished_tables[finished] = {}
	var seats: Array = st.get("seats", []) as Array if typeof(st.get("seats", [])) == TYPE_ARRAY else []
	if seats.size() >= 6:
		_online_apply_seats(seats)
		if ph != "COMMANDER":
			# 兜底：若锁定/开始之间没来得及处理 COMMANDER 状态（或断线重连），仍按服务器指挥官对齐本地席位。
			_online_apply_commanders_from_state(seats, _round <= 1)
	_online_started_once = true
	if au_now.get("phase") == "DONE" and int(au_now.get("stage", 0)) > _online_claimed_stage:
		_online_present_auction(au_now)
	if ended:
		var wslot := int(st.winner_slot) if st.get("winner_slot") != null else -1
		_online_finish_from_server(wslot == _online_my_slot)
		return
	# 断线重连进入拍卖汇合/拍卖时，把本地回合对齐到上一回合（预发收入与回执都按 me.round 走）
	if (ph == "AUCTION_WAIT" or ph == "AUCTION") and my_round - 1 > _round:
		_round = my_round - 1
	if ph == "BATTLE":
		if tb_round < _round or active_tid.is_empty():
			return
		if tb.get("result") is Dictionary:
			_online_ack_table(active_tid)
		elif _online_finished_tables.has(active_tid):
			_online_send_result(active_tid)
		elif active_tid != _online_battle_table:
			_online_start_battle(tb)
		return
	match ph:
		"COMMANDER":
			_online_phase = "COMMANDER"
			_online_table_id = ""
			time_left = 0.0
			_online_apply_commanders_from_state(seats)
			_online_show_commander_stage(me, seats)
		"QUEUE":
			# 上一轮打完、服务器已放行到下一回合但还没配到对手：先在本地进入整备
			# （买牌/升级/摆阵/看商店，不跑倒计时），等配对成功下发 PREP 再切共享倒计时并上传阵容。
			if my_round > _round or int(_seats[0].get("started_round", 0)) < my_round:
				_online_enter_round(my_round)
			_online_phase = "QUEUE"
			_online_table_id = ""
			time_left = _prep_time_limit()
			_online_show_wait("匹配对手中… 可继续整备")
		"PREP":
			if tb.is_empty():
				return
			if tb_round < _round or _online_finished_tables.has(active_tid):
				return
			if tb_round > _round or int(_seats[0].get("started_round", 0)) < tb_round:
				_online_enter_round(tb_round)
			if _online_phase != "PREP" or _online_table_id != active_tid:
				_online_phase = "PREP"
				_online_table_id = active_tid
				_online_battle_table = ""
				_online_reported_table = ""
				_online_acked_table = ""
				_online_prep_timeout_sent = false
				_online_prep_sync_accum = 1.0
				_online_last_fleet_sig = ""
				_online_table_seed = int(tb.get("seed", 0))
				_refresh_all()
				_hide_online_wait()
			time_left = maxf(0.0, float(tb.get("prep_remaining_ms", 0)) / 1000.0)
			if time_left <= 0.0:
				_online_prep_timer_end()
		"AUCTION_WAIT":
			_online_phase = "AUCTION_WAIT"
			_online_table_id = ""
			# 进入拍卖大厅先按下一回合标准预发星币（正式进该回合时不再重复发放），并把钱包报给服务器
			var next_no := _round + 1
			_online_grant_auction_income(next_no)
			if _online_wallet_sent_round != next_no:
				_online_wallet_sent_round = next_no
				_online_send_wallet()
			var arrived := 0
			var alive_n := 0
			for s in seats:
				if typeof(s) == TYPE_DICTIONARY and bool((s as Dictionary).get("alive", false)):
					alive_n += 1
					if str((s as Dictionary).get("phase", "")) in ["AUCTION_WAIT", "AUCTION"]:
						arrived += 1
			time_left = 0.0
			_online_show_wait("等待其他玩家进入抢头彩（%d / %d）…" % [arrived, alive_n])
		"AUCTION":
			_online_phase = "AUCTION"
			_online_grant_auction_income(my_round)
			time_left = 0.0
			if au_now.is_empty():
				return
			if _online_auction_book == null:
				_online_present_auction(au_now)
			else:
				_online_auction_book.sync_view(au_now, Callable(self, "_online_hydrate_auction_lot"))
		"ELIMINATED":
			_online_enter_eliminated(me, seats)
		_:
			_online_phase = ph


func _online_enter_round(next_round: int) -> void:
	if next_round < _round or next_round <= int(_seats[0].get("started_round", 0)) or _match_ended or int(_life[0]) <= 0:
		return
	_online_phase = "QUEUE"
	_online_table_id = ""
	_online_battle_table = ""
	_online_reported_table = ""
	_online_acked_table = ""
	_online_last_fleet_sig = ""
	_online_prep_timeout_sent = false
	_round = next_round - 1
	_enter_next_round_prep(true)


func _online_ensure_ai_ready(ai_local: int) -> void:
	if ai_local < _online_human_count or ai_local >= _seats.size():
		return
	var target := _round
	for round_no in range(_prepared_round + 1, target + 1):
		_round = round_no
		_prepare_enemies(round_no == target)
	_round = target


func _online_start_battle(t: Dictionary) -> void:
	if fighting or _match_ended or _online_exiting or _desk or int(_life[0]) <= 0:
		return
	var tid := str(t.get("id", ""))
	if tid.is_empty() or _online_finished_tables.has(tid) or int(t.get("round", -1)) != _round:
		return
	var raw_slot: Variant = t.get("opponent_slot")
	if not (raw_slot is int or raw_slot is float) or int(raw_slot) != raw_slot:
		return
	var opp_h := int(raw_slot)
	if opp_h < 0 or opp_h >= _seats.size() or opp_h == _online_my_slot:
		return
	var opp_local := int(ONLINE_MATCH.host_to_local(opp_h, _online_my_slot))
	_online_table_id = tid
	_online_battle_table = tid
	_online_table_seed = int(t.get("seed", 0))
	_online_table_round = _round
	_online_opp_is_mirror = bool(t.get("is_mirror", false))
	_online_verdict = {}
	_online_settling_sim = null
	var raw_ranks: Variant = t.get("ranks", null)
	_online_battle_context = {"tid": tid, "round": _round, "opp_slot": opp_h, "my_slot": _online_my_slot,
			"team0_slot": int(t.get("team0_slot", _online_my_slot)),
			"ranks": (raw_ranks as Dictionary).duplicate(true) if raw_ranks is Dictionary else {},
			"is_mirror": _online_opp_is_mirror, "seed": _online_table_seed}
	_online_battle_context.make_read_only()
	_cancel_online_interaction()
	if bool(t.get("opponent_is_ai", false)):
		_online_ensure_ai_ready(opp_local)
	else:
		var fleet: Dictionary = _online_wire(t.opp_fleet, true) if t.get("opp_fleet") is Dictionary else {}
		_online_apply_fleet_to_seat(opp_local, fleet)
	opponent = opp_local
	enemies = _seats[opponent].units
	_online_out = {}
	_online_prep_timeout_sent = false
	_hide_online_wait()
	_online_phase = "BATTLE"
	time_left = 0.0
	_on_battle(true)


func _online_build_report(ctx: Dictionary) -> Dictionary:
	var drawn := bool(_online_out.get("draw", false))
	var won := int(_online_out.get("winner_team", 0)) == 0
	var damages := {}
	if drawn or not won:
		damages[ctx.my_slot] = maxi(0, int(_online_out.get("self_dmg", 0)))
	if not ctx.is_mirror and (drawn or won):
		damages[ctx.opp_slot] = maxi(0, int(_online_out.get("opp_dmg", 0)))
	var winner_slot := -1 if drawn else int(ctx.my_slot if won else ctx.opp_slot)
	return {"table_id": ctx.tid, "winner_slot": winner_slot, "draw": drawn,
			"survivors": int(_online_out.get("survivors", 0)), "damages": damages}


func _online_send_result(tid: String) -> void:
	var payload: Dictionary = _online_finished_tables.get(tid, {})
	if _online_client == null or payload.is_empty() or _online_exiting:
		return
	if _online_reported_table != tid:
		_online_reported_table = tid
		_online_client.report_result(payload)


func _online_on_report_confirmed(tid: String, verdict: Dictionary) -> void:
	if _online_exiting or _match_ended or tid != _online_table_id or not _online_finished_tables.has(tid):
		return
	_online_settle_table(_online_table_round, verdict)
	if not bool(verdict.get("ended", false)) and not bool(_online_state.get("ended", false)):
		_online_ack_table(tid)


func _online_settle_table(tb_round: int, verdict: Dictionary) -> void:
	# Polls, report responses and reconnects can all deliver the same verdict.
	if not verdict.has("winner_slot") or int(_seats[0].get("settled_round", -1)) >= tb_round:
		return
	_cancel_online_interaction()
	if not _online_empty_lock_units.is_empty():
		_units.assign(_online_empty_lock_units)
		_seats[0].units = _units
		_online_empty_lock_units.clear()
	var winner_slot := int(verdict.winner_slot)
	var drawn := winner_slot < 0
	var won := winner_slot == _online_my_slot
	var own := _sync_seat0_in()
	own.round = tb_round
	_match.on_round_end(own, won, _rng, drawn)
	own.events.clear()
	if _online_settling_sim != null:
		var other := _seats[opponent]
		_match.on_round_end(other, not won and not drawn, _rng, drawn)
		other.events.clear()
		_opponent_energy[opponent] = other.coins
		_online_settling_sim = null
	# The offline ledger assumes team zero is local. Publish confirmed wins online.
	var totals: Dictionary = get_meta("match_totals", {"round": 0, "wins": 0, "damage": 0., "ships": {}})
	totals.get_or_add("damage", 0.)
	totals.get_or_add("ships", {})
	totals.wins = int(own.get("wins", 0))
	totals.round = tb_round
	set_meta("match_totals", totals)
	_sync_seat0_out()


func _online_ack_table(tid: String) -> void:
	_online_finished_tables[tid] = {}
	_online_phase = "TRANSITION"
	_online_table_id = ""
	_hide_online_wait()
	if _online_acked_table != tid and _online_client != null:
		_online_acked_table = tid
		_online_client.ack(tid)


func _online_replay_pending() -> void:
	var pending := _online_pending_state
	_online_pending_state = {}
	if not pending.is_empty():
		_online_on_state(pending)


func _online_after_battle(_skipped: bool) -> void:
	if _match_ended or _online_exiting or _online_battle_context.is_empty():
		return
	var context := _online_battle_context
	_online_battle_context = {}
	var tid := str(context.tid)
	_online_finished_tables[tid] = _online_build_report(context)
	_online_out = {}
	_online_phase = "TRANSITION"
	_online_battle_table = ""
	time_left = 0.0
	_online_show_wait("正在同步战斗结果…")
	if not _online_verdict.is_empty():
		_online_settle_table(_online_table_round, _online_verdict)
		if _online_pending_state.is_empty():
			_online_ack_table(tid)
		_online_verdict = {}
	# A poll may already contain a result, elimination, next table or final state.
	if not _online_pending_state.is_empty():
		_online_replay_pending()
	else:
		_online_send_result(tid)


func _online_finish_from_server(won: bool) -> void:
	if _online_exiting or _match_ended or _online_finish_called:
		return
	_online_finish_called = true
	if _desk:
		_online_clear_exchange()
	_match_ended = true
	_online_phase = "END"
	if _online_client != null:
		_online_client.stop()
	for i in _life.size():
		if int(_life[i]) <= 0:
			_match.on_seat_eliminated(_seats[i], _seats.filter(func(s): return int(_life[s.seat]) > 0))
	CONTEXT.won = won
	var context: Script = CONTEXT
	context.set_meta(&"match_summary", _online_build_summary(CONTEXT.won))
	_score.fade_out_music(.25)
	await get_tree().create_timer(.2).timeout
	if is_inside_tree():
		get_tree().change_scene_to_file("res://scenes/starchess/sc_over.tscn")


# JSON has no Vector2i. Only decode coordinate fields, leaving ordinary arrays intact.
static func _online_wire(value: Variant, decode := false, key := "") -> Variant:
	# PCG state is a signed 64-bit integer. JSON numbers lose bits in JavaScript.
	if key == "rng_state":
		return int(str(value)) if decode else str(value)
	if value is Vector2i:
		return value if decode else [value.x, value.y]
	if decode and value is float and is_finite(value) and value == floor(value) and absf(value) <= 9007199254740991.0:
		return int(value)
	if decode and key in ["cell", "target_cell"]:
		if value is Dictionary and value.has("row") and value.has("col"):
			return Vector2i(int(value.row), int(value.col))
		if value is Array and value.size() == 2:
			return Vector2i(int(value[0]), int(value[1]))
		if value is String:
			var parts := str(value).strip_edges().trim_prefix("(").trim_suffix(")").split(",")
			if parts.size() == 2 and parts[0].strip_edges().is_valid_int() and parts[1].strip_edges().is_valid_int():
				return Vector2i(int(parts[0]), int(parts[1]))
	if value is Dictionary:
		var result := {}
		for k in value:
			if str(k) != "_match_ref" and not value[k] is WeakRef and not value[k] is Callable:
				result[k] = _online_wire(value[k], decode, str(k))
		return result
	if value is Array:
		var items := []
		for item in value:
			items.append(_online_wire(item, decode))
		return items
	return value


func _online_restore_fleet(raw: Dictionary, current_round: int, locked := false) -> void:
	var fleet: Dictionary = _online_wire(raw, true)
	var s := _seats[0]
	_round = current_round if locked else clampi(int(fleet.get("round", current_round)), 1, current_round)
	# Rebuild AI purchases before restoring the pool, which already reflects those draws.
	_online_ensure_ai_ready(_online_human_count)
	_online_apply_fleet_to_seat(0, fleet)
	for key in ONLINE_SEAT_KEYS:
		match key:
			"units", "supports", "totems", "tactics", "pending_support_drafts", "kit", "commander", "level", "round", "hp":
				continue  # Combat objects are rebound above. HP belongs to the server ledger.
			"hand", "offers", "armory", "shop_discounts":
				# Keep the scene aliases and the typed armory bound to grant_equip_fn.
				s[key].assign(fleet.get(key, []))
			_:
				if fleet.has(key):
					s[key] = fleet[key]
				elif key in ["prediction", "auction_offers"]:
					s.erase(key)
	_units.assign(s.units)
	_energy = int(s.coins)
	_level = int(s.level)
	s.drafted_through = int(fleet.get("drafted_through", _level))
	_free_rerolls = int(fleet.get("free_rerolls", 0))
	_hand_serial = int(fleet.get("hand_serial", 0))
	if fleet.get("pool") is Dictionary:
		for key in _match.pool:
			if fleet.pool.has(key):
				_match.pool[key] = maxi(0, int(fleet.pool[key]))
	shop_locked = bool(fleet.get("shop_locked", false))
	_online_claimed_stage = maxi(_online_claimed_stage, int(fleet.get("claimed_stage", 0)))
	_r1_commander_locked = bool(fleet.get("commander_locked", true))
	CONTEXT.commander_index = int(s.commander_index)
	_sync_seat0_in()
	_sync_online_commander()
	if not locked:
		_field.stage()
		_refresh_all()


func _online_fleet_snapshot() -> Dictionary:
	var s := _sync_seat0_in()
	if not fighting and not s.get("combat_prepared", false) and not s.get("supports", []).is_empty():
		_match._support_event(s, "sync", {}, _rng)
		s = _sync_seat0_in()
	var fleet := {
		"hand_serial": _hand_serial, "pool": _match.pool,
		"claimed_stage": _online_claimed_stage, "commander_locked": _r1_commander_locked,
		"drafted_through": _level, "started_round": _round, "desperation_count": 0,
		"no_royalty_distribution": false, "commander_damage_penalty": 0,
		"wins": 0, "streak": 0, "free_rerolls_expiring": 0, "deploy_locked": false,
	}
	for key in ONLINE_SEAT_KEYS:
		if s.has(key):
			fleet[key] = s[key]
	return fleet.duplicate(true)


func _online_apply_fleet_to_seat(seat_idx: int, fleet: Dictionary) -> void:
	if seat_idx < 0 or seat_idx >= _seats.size():
		return
	var other: Dictionary = _seats[seat_idx]
	other.amarr_royalty = int(fleet.get("amarr_royalty", 0))
	other.no_royalty_distribution = bool(fleet.get("no_royalty_distribution", false))
	other.commander_damage_penalty = int(fleet.get("commander_damage_penalty", 0))
	other.coins = int(fleet.get("coins", 0))
	other.energy = other.coins
	other.desperation_count = int(fleet.get("desperation_count", 0))
	other.erase("opponent_penalty")
	other["units"] = _online_units_from(fleet.get("units", []))
	other["supports"] = (fleet.get("supports", []) as Array).duplicate(true) if typeof(fleet.get("supports", [])) == TYPE_ARRAY else []
	other["totems"] = (fleet.get("totems", []) as Array).duplicate(true) if typeof(fleet.get("totems", [])) == TYPE_ARRAY else []
	other["tactics"] = (fleet.get("tactics", []) as Array).duplicate(true) if typeof(fleet.get("tactics", [])) == TYPE_ARRAY else []
	other["pending_support_drafts"] = (fleet.get("pending_support_drafts", []) as Array).duplicate(true) if typeof(fleet.get("pending_support_drafts", [])) == TYPE_ARRAY else []
	if fleet.get("kit") is Dictionary and CMDS_KITS.KITS.has(fleet.kit.get("id", "")):
		other["kit"] = (fleet.get("kit", {}) as Dictionary).duplicate(true)
	if typeof(fleet.get("commander", null)) == TYPE_DICTIONARY:
		var other_cmd: Dictionary = (fleet.get("commander", {}) as Dictionary).duplicate(true)
		if not other_cmd.is_empty():
			other["commander"] = other_cmd
		var other_cid := str(other_cmd.get("id", ""))
		if not other_cid.is_empty():
			var roster := CMDS_KITS.playable_commanders()
			for oi in roster.size():
				if str(roster[oi].id) == other_cid:
					other["commander_index"] = oi
					if seat_idx < commanders.size():
						commanders[seat_idx] = roster[oi].duplicate(true)
					break
	other.kit.seat = seat_idx
	for u_dir in other["units"]:
		if u_dir is Dictionary and u_dir.get("directive") is Dictionary and (u_dir.directive as Dictionary).has("seat"):
			u_dir.directive.seat = seat_idx
	CMDS_KITS.bind_match(other.kit, _match)
	if other.kit.id == CMDS_KITS.MOTHERHIVE:
		var cards: Array = other.units.duplicate()
		cards.append_array(fleet.get("hand", []))
		for card in cards:
			if MATCH_SYSTEMS.is_motherhive(card):
				other.kit.hive = card
				break
	other["level"] = clampi(int(fleet.get("level", 1)), 1, BOARD_CAP.size())
	other["round"] = int(fleet.get("round", _round))
	other.erase("combat_prepared")
	other.erase("combat_cards")
	if seat_idx < _opponent_levels.size():
		_opponent_levels[seat_idx] = clampi(int(fleet.get("level", 1)), 1, BOARD_CAP.size())


func _online_apply_seats(seats: Array) -> void:
	var eliminated: Array[int] = []
	var alive_seats: Array[Dictionary] = []
	for slot in _seats.size():
		var sd: Dictionary = seats[slot] if seats[slot] is Dictionary else {}
		var li := ONLINE_MATCH.host_to_local(slot, _online_my_slot)
		var s := _seats[li]
		var was_alive := bool(s.get("alive", true))
		var hp := int(sd.get("hp", 0))
		var alive := bool(sd.get("alive", true)) and hp > 0
		s.display_name = str(sd.get("display_id", ""))
		s.server_phase = str(sd.get("phase", ""))
		s.rank = sd.get("rank", null)
		s.alive = alive
		_life[li] = hp if alive else 0
		s.hp = _life[li]
		if alive:
			s.eliminated = false
			alive_seats.append(s)
		elif _online_started_once and was_alive:
			eliminated.append(li)
		else:
			s.eliminated = true
	# The hook sets eliminated itself. Compute every survivor before firing any rewards.
	for li in eliminated:
		_match.on_seat_eliminated(_seats[li], alive_seats)
	_hud.queue_redraw()
	_field.queue_redraw()


# ───────────────────────── 联机抢头彩（服务器判定，面板复用单机 UI）─────────────────────────

func _online_grant_auction_income(next_no: int) -> void:
	# 进抢头彩即按下一回合（R4/R8/R12）标准预发星币；正式进该回合整备时不重复发放
	if _auction_income_for_round == next_no:
		return
	_auction_income_for_round = next_no
	_energy += energy_income(next_no)
	_seats[0].coins = _energy
	_seats[0].energy = _energy
	_refresh_all()


func _online_send_wallet() -> void:
	if not _online_started_once or _online_client == null:
		return
	var climit := 0
	var credit: Variant = _match._effects(_seats[0], "credit")
	if credit is Array and not (credit as Array).is_empty() and typeof((credit as Array)[0]) == TYPE_DICTIONARY:
		climit = int(((credit as Array)[0] as Dictionary).get("limit", 0))
	_online_client.send_wallet(_energy, climit)


func _online_hydrate_auction_lot(desc: Dictionary) -> Dictionary:
	var kind := str(desc.get("kind", "ship"))
	if kind == "effect":
		var eid := str(desc.get("effect_id", ""))
		var def: Dictionary = {}
		for c: Dictionary in EFFECT_TABLE.auction_pool():
			if str(c.get("id", "")) == eid:
				def = c.duplicate(true)
				break
		if def.is_empty():
			def = {"id": eid, "name": str(desc.get("name", "")), "tier": 6, "type": "通用", "text": ""}
		var shell := {"ship_key": "", "id": str(def.get("id", eid)), "name": str(def.get("name", "")), "cost": 6,
				"tier": 6, "faction_cn": str(def.get("type", "通用"))}
		return {"kind": "effect", "effect": def, "ship": shell, "module": {}, "tier": 6, "faction": "",
				"price": 0, "leader": -1, "previous_leader": -1, "previous_price": 0}
	var key := str(desc.get("ship_key", ""))
	var card: Dictionary = {}
	if _match._cards.has(key):
		card = (_match._cards[key] as Dictionary).duplicate(true)
	else:
		for cid in _match._cards:
			var c2: Dictionary = _match._cards[cid]
			if str(c2.get("ship_key", cid)) == key or str(cid) == key:
				card = c2.duplicate(true)
				break
	if card.is_empty():
		card = {"id": key, "ship_key": key, "name": str(desc.get("name", key)),
				"tier": int(desc.get("tier", 1)), "cost": int(desc.get("tier", 1)),
				"faction_cn": str(desc.get("faction", ""))}
	card["ship_key"] = str(card.get("ship_key", card.get("id", key)))
	return {"kind": "ship", "ship": card, "module": {}, "tier": int(desc.get("tier", card.get("tier", 1))),
			"faction": str(desc.get("faction", card.get("faction_cn", ""))),
			"price": 0, "leader": -1, "previous_leader": -1, "previous_price": 0}


func _online_on_bid_requested(index: int, price: int) -> void:
	if _online_client != null:
		_online_client.place_bid(index, price)


func _online_present_auction(au: Dictionary) -> void:
	if _desk != null:
		return
	_close_picker()
	_inspector.dismiss()
	_inspector.clear_preview()
	_auction_stage = int(au.get("stage", 1))
	_last_auction = _round
	_in_standalone_auction = false
	_auction_prize_ship = false
	_auction_lot = {}
	_online_auction_book = REMOTE_BOOK.new()
	_online_auction_book.bid_requested.connect(_online_on_bid_requested)
	_online_auction_book.settled.connect(_online_on_auction_settled)
	_online_auction_book.sync_view(au, _online_hydrate_auction_lot)
	# 拍卖面板底部展示的「下回合可得」：与进入抢头彩时预发的正常回合收入一致。
	_online_auction_book.next_income = energy_income(maxi(1, _online_auction_book.round_no))
	if au.get("phase") == "DONE" or not _online_auction_book.receipts.is_empty() or not _online_auction_book.seats.has(_online_my_slot):
		_online_auction_book = null
		return
	# 面板用整数肖像索引画头像：服务器席位号 → 本地席位肖像
	var seats_d: Dictionary = _online_auction_book.seats
	for slot_key in seats_d:
		var slot := int(slot_key)
		var li := int(ONLINE_MATCH.host_to_local(slot, _online_my_slot))
		if li >= 0 and li < _seats.size() and typeof(seats_d[slot_key]) == TYPE_DICTIONARY:
			(seats_d[slot_key] as Dictionary)["commander"] = int(_seats[li].get("commander_index", 0))
	_desk = DESK.new()
	if is_instance_valid(_fleet_hud) and bool(_fleet_hud.get("_detail_open")):
		_fleet_hud._close_detail()
	_settings_button.hide()
	_desk.phase_clock = true
	_canvas.add_child(_desk)
	_desk.open(_online_auction_book, _online_my_slot, _score, _inspector)
	_banner.announce(BANNER.Phase.AUCTION, _round, Vector2(960, 67))
	_desk.closed.connect(_online_on_auction_closed, CONNECT_ONE_SHOT)
	cancel_card_target()
	_tactical_rail.cancel_rack_drag()
	_deck.settle_card_fx()
	_deck.shop_open = false
	_deck.visible = false
	_commander_hud.set_selector_open(false)
	_sync_rail()
	_hud.depart()
	_field.slide(false, Vector2.ZERO, 0., .42)
	_field.set_exchange(true)
	arena.background.apply_system(hash([CONTEXT.seed_value, _round]))
	_hide_online_wait()


func _online_on_auction_settled() -> void:
	# 服务器回执落地：同步钱包、发放拍品、触发头彩好手等支援事件（只给本人席位结算）
	if _online_auction_book == null or _online_auction_book.receipts.is_empty():
		return
	if not _online_auction_book.receipts.has(_online_my_slot):
		return
	var r: Dictionary = _online_auction_book.receipts[_online_my_slot]
	if _online_claimed_stage >= _online_auction_book.stage:
		return
	_online_claimed_stage = _online_auction_book.stage
	_auction_income_for_round = _online_auction_book.round_no
	var player := _sync_seat0_in()
	player.round = _round
	_energy = int(r.get("balance", _energy))
	_seats[0].coins = _energy
	_seats[0].energy = _energy
	_auction_stage = int(_online_auction_book.stage)
	_auction_lot = {}
	_auction_prize_ship = false
	_deck.transfer_card = {}
	# 本轮拍品快照供「头彩重现」使用
	var lot_views: Array = []
	for lot: Dictionary in _online_auction_book.lots:
		if str(lot.get("kind", "ship")) == "effect":
			var edef: Dictionary = lot.get("effect", {})
			lot_views.append({"id": str(edef.get("id", "")), "effect_card_id": str(edef.get("id", "")), "is_effect_card": true,
					"name": str(edef.get("name", "")), "tier": int(edef.get("tier", 6)), "desc": str(edef.get("text", "")),
					"card_kind": "tactic", "category": "effect"})
		else:
			var sh: Dictionary = lot.get("ship", {})
			var key := str(sh.get("ship_key", sh.get("id", "")))
			lot_views.append(_match._fresh(key) if _match._cards.has(key) else sh.duplicate(true))
	player["auction_offers"] = lot_views
	player["auction_stage"] = _auction_stage
	player["auction_won"] = ""
	var won := false
	var lot_idx := int(r.get("lot", -1))
	if lot_idx >= 0 and lot_idx < _online_auction_book.lots.size():
		var lot2: Dictionary = _online_auction_book.lots[lot_idx]
		if str(lot2.get("kind", "ship")) == "effect":
			var ed2: Dictionary = lot2.get("effect", {})
			var tok := EFFECT_CARDS.grant_to(_match, _seats[0], str(ed2.get("id", "")), _rng)
			if not tok.is_empty():
				won = true
				player["auction_won"] = str(ed2.get("id", ""))
				player["auction_receipt"] = {"id": str(ed2.get("id", "")), "is_effect_card": true, "name": str(ed2.get("name", ""))}
		else:
			var key := str((lot2.get("ship", {}) as Dictionary).get("ship_key", ""))
			var card := _match._fresh(key) if _match._cards.has(key) else {}
			if not card.is_empty():
				won = true
				if not _match.take_from_pool(card.id):
					card.extra_copies = 1
				player.get_or_add("hand", []).append(card)
				player["auction_won"] = str(card.id)
				player["auction_receipt"] = card
				_auction_lot = card
				_auction_prize_ship = true
				_deck.transfer_card = card
	# on_auction_end 记录竞拍消费、触发「头彩好手」等支援事件、给中标者基础装备
	_match.on_auction_end(_seats[0], _rng, int(r.get("paid", 0)), won)
	player.deploy_locked = _match._has(player, "credit") and player.get("coins", 0) < 0
	_sync_seat0_out()
	_refresh_all()


func _online_clear_exchange() -> void:
	_inspector.clear_preview()
	_banner.dismiss()
	if is_instance_valid(_desk):
		_desk.hide()
		_desk.queue_free()
	_desk = null
	_online_auction_book = null
	_field.set_exchange(false)
	_field.slide(true, Vector2.ZERO, 0., .54)
	_deck.show()
	_settings_button.show()
	_hud.arrive()
	_sync_rail()


func _online_on_auction_closed() -> void:
	_online_clear_exchange()
	if _match_ended or _online_exiting:
		return
	_online_phase = "QUEUE"
	if _online_pending_state.is_empty():
		_online_pending_state = _online_state
	_online_replay_pending()
