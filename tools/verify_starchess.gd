extends Node

## 星舰万象棋 —— 真实操作链路验收（无头）。
##
## [WHY] 直接调 _on_buy() 只能证明函数能跑，证明不了**信号接对了**。
##   本文件走真实链路：card_pressed.emit() / btn.pressed.emit()，
##   也就是玩家真的点下去时那条路。
##
## 跑法：
##   godot --headless --path . res://tools/verify_starchess.tscn

const BATTLE := "res://scenes/starchess/sc_battle.tscn"
const BATTLE_SCRIPT := preload("res://scripts/starchess/sc_battle.gd")
const LOBBY := "res://scenes/starchess/sc_lobby.tscn"
const CARD := preload("res://scripts/starchess/sc_shop_card.gd")

var _pass: int = 0
var _fail: int = 0
var _scene: Node = null


func _ok(cond: bool, what: String) -> void:
	if cond:
		_pass += 1
		print("PASS  %s" % what)
	else:
		_fail += 1
		push_warning("[verify_sc] FAIL  %s" % what)
		print("FAIL  %s" % what)


func _ready() -> void:
	# 必须等一帧：_ready 期间 current_scene 还在装配子节点，
	# 此时 root.add_child() 会被拒绝（"Parent node is busy setting up children"）。
	await get_tree().process_frame
	_run()


func _run() -> void:
	await _step_lobby()
	await _step_battle_buy()
	await _step_battle_deploy()
	await _step_reroll()
	await _step_upgrade()
	await _step_merge()
	await _step_battle_round()
	await _step_milestones()
	await _step_combat_hand()
	_step_effects()
	_step_movement_rules()
	_step_t2_copy()
	_step_round_timers()
	_step_aug30_rules()
	_step_copy_and_ephemeral_rules()
	await _step_commanders()
	await _step_copy_battle_flow()
	await _step_kestrel_entry_rules()
	_step_t2_keyword_rules()
	_step_algos_stacking_rules()
	_step_algos_multicast_rules()
	_step_drone_death_rules()
	_step_inquisitor_design_rules()
	_step_vexor_drone_rules()
	await _step_ai_duels()
	# Release the looping score and persistent UI voices before closing the mixer.
	if is_instance_valid(_scene):
		_scene.queue_free()
	await get_tree().process_frame
	for player in EveUiAudio._players:
		player.stop()
	await _wait(.35)
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_ok(orphans == 0, "zero orphan nodes (%d)" % orphans)
	if orphans:
		Node.print_orphan_nodes()
	print("RESULT passed=%d failed=%d" % [_pass, _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _load(path: String) -> Node:
	if _scene != null:
		_scene.queue_free()
		_scene = null
	var ps := load(path) as PackedScene
	_scene = ps.instantiate()
	get_tree().root.add_child(_scene)
	await _wait(0.25)
	return _scene


## ── 大厅：选指挥官 + 进对局
func _step_lobby() -> void:
	print("[1] 大厅：选指挥官 / 60 秒倒计时 / 可重复选")
	var s := await _load(LOBBY)
	_ok(s != null, "大厅场景可实例化")
	_ok(s.get("_picked") != null, "大厅有 _picked 状态")
	_ok(s.get("_time_left") != null and float(s.get("_time_left")) > 0.0,
			"倒计时在跑（剩余 %.1f）" % float(s.get("_time_left")))
	_ok(s._choices.size() == 4 and s._picked.size() == 6,
			"大厅展示四位指挥官和六个玩家席位")
	var first: Rect2 = s._choices.front().get_rect()
	var last: Rect2 = s._choices.back().get_rect()
	_ok(first.position.x >= 0.0 and last.end.x <= s._go.position.x
			and not last.intersects(s._go.get_rect()), "四个选择槽排布规整，避开进入对局按钮")
	s._choices[2].pressed.emit()
	var picked: Array = s.get("_picked")
	_ok(int(picked[0]) == 2, "点选指挥官生效（picked[0]=%d）" % int(picked[0]))
	# 重复选：再点同一个必须仍然合法（不排除已选）
	s._choices[2].pressed.emit()
	_ok(int((s.get("_picked") as Array)[0]) == 2, "指挥官允许重复选")
	s._inspect(1)
	_ok(int(s.get("_preview")) == 2, "锁定指挥官后鼠标划过其他指挥官不再切换展示（preview=%d）" % int(s.get("_preview")))
	s._clear_preview(2)
	_ok(int(s.get("_preview")) == 2, "锁定指挥官后鼠标离开也不回退预览（preview=%d）" % int(s.get("_preview")))
	s._choices[0].pressed.emit()
	_ok(int((s.get("_picked") as Array)[0]) == 0 and int(s.get("_preview")) == 0,
			"锁定后重新点击其他指挥官仍可改选并展示")
	s._choices[2].pressed.emit()
	for i in range(1, 6):
		s._ai_pick(i)
	_ok(picked == [2,1,2,3,0,1], "五位 AI 轮转选用四位指挥官")


## ── 对局：买卡
func _step_battle_buy() -> void:
	print("[2] 买卡：点商店卡 -> 能量 -3 -> 进手牌")
	var s := await _load(BATTLE)
	_ok(s != null, "对局场景可实例化")
	var shop: Array = s.get("_deck").offers
	var deck = s.get("_deck")
	var hud = s._hud
	_ok(s.commanders.size() == 6 and s.PLAYER_NAMES.size() == 6 and hud._pilots.size() == 6
			and s.commanders[4] == s.commanders[0] and s.commanders[5] == s.commanders[1],
			"六个战斗席位复用四位指挥官")
	_ok(hud._hp_color(0) == hud.ACCENT and hud._hp_color(s.opponent) == hud._hp_color(5)
			and hud._hp_color(5) != hud.ACCENT, "我方高亮，健康对手统一配色")
	s._life[5] = 15
	_ok(hud._hp_color(5) == hud.CRITICAL, "生命降至四分之一触发警示色")
	s._life[5] = 60
	_ok(deck.shop_open and deck.shop_layer.is_visible_in_tree() and deck.shop_box.is_visible_in_tree(),
			"进游戏整备默认打开加速轨道（%s）" % str(deck.shop_open))
	_ok(s.get("_royalty_meteor_fx") != null, "已挂载艾玛皇权流星特效节点")
	_ok(shop != null and shop.size() == 4,
			"商店 4 张卡（实际 %d）" % (shop.size() if shop != null else -1))
	# 默认已打开时点击左区切回手牌，再点一次重新打开轨道
	deck.box_shop_zone.pressed.emit()
	await _wait(.55)
	_ok(not deck.shop_open, "点击右下双区框左侧可切回手牌层")
	deck.box_shop_zone.pressed.emit()
	await _wait(.55)
	_ok(deck.shop_open and deck.shop_layer.is_visible_in_tree(), "再次点击右下双区框左侧重新打开加速轨道")
	var e0 := int(s.get("_energy"))
	var hand0 := (s.get("_hand") as Array).size()
	var card: Node = shop[0]
	# ★ 真实链路：发卡片自己的信号（玩家点击走的就是这条路）
	card.emit_signal("card_pressed", 0)
	await _wait(0.1)
	_ok(int(s.get("_energy")) == e0 - 3,
			"买卡扣 3 能量（%d -> %d）" % [e0, int(s.get("_energy"))])
	_ok((s.get("_hand") as Array).size() == hand0 + 1,
			"买卡进手牌（%d -> %d）" % [hand0, (s.get("_hand") as Array).size()])
	# 能量不足时必须拒绝
	s.set("_energy", 1)
	var hand1 := (s.get("_hand") as Array).size()
	if shop.size() > 1:
		shop[1].emit_signal("card_pressed", 1)
		await _wait(0.1)
	_ok((s.get("_hand") as Array).size() == hand1, "能量不足时买卡被拒绝")
	deck.box_shop_zone.pressed.emit()
	await _wait(.55)
	_ok(not deck.shop_open and not deck.shop_layer.is_visible_in_tree() and deck.hand[0].is_visible_in_tree()
			and deck._received < 1., "收起商店，购买闪光抵达手牌")


## ── 对局：上阵
func _step_battle_deploy() -> void:
	print("[3] 上阵：点手牌 -> 进入上阵区")
	var s := _scene
	var hand: Array = s.get("_hand")
	_ok(hand.size() > 0, "手牌里有卡（%d 张）" % hand.size())
	var holder: Array = s.get("_deck").hand
	var units0 := (s.get("_units") as Array).size()
	# 注意：hand 与 _hand 是**同一个数组**（GDScript 的 Array 是引用类型），
	# 所以上阵后 hand.size() 也会变 —— 必须在调用前记下快照值。
	var hand_before := hand.size()
	# 手牌区同时展示舰船与指挥官战术牌，挑选第一张常规舰船卡测试部署
	var target: Node = null
	for c in holder:
		if c.visible and c is CARD and str(c.ship.get("card_kind", "ship")) == "ship" \
				and not bool(c.ship.get("summon", false)):
			target = c
			break
	_ok(target != null, "手牌区存在可点击舰船卡片")
	if target != null:
		s.play_hand_card(target.index)
		await _wait(0.1)
	_ok((s.get("_units") as Array).size() == units0 + 1,
			"上阵生效（%d -> %d）" % [units0, (s.get("_units") as Array).size()])
	_ok((s.get("_hand") as Array).size() == hand_before - 1,
			"上阵后手牌减少（%d -> %d）"
					% [hand_before, (s.get("_hand") as Array).size()])


## ── 刷新：免费一次，之后 1 费
func _step_reroll() -> void:
	print("[4] 刷新：首次免费，之后扣 1")
	var s := _scene
	s.set("_free_rerolls", 1)
	s.set("_energy", 5)
	s._deck.toggle.pressed.emit()
	await _wait(.55)
	_ok(s._deck.shop_open and s._deck.hand_layer.visible and s._deck.reroll.visible, "展开商店恢复刷新且手牌保持可见")
	var btn: Button = s.get("_deck").reroll
	_ok(btn != null, "刷新按钮存在")
	btn.emit_signal("pressed")
	await _wait(0.1)
	_ok(int(s.get("_energy")) == 5, "首次刷新免费（能量仍 %d）" % int(s.get("_energy")))
	_ok(int(s.get("_free_rerolls")) == 0, "免费次数已用完")
	btn.emit_signal("pressed")
	await _wait(0.1)
	_ok(int(s.get("_energy")) == 4, "第二次刷新扣 1（能量 %d）" % int(s.get("_energy")))
	# 锁定只锁回合末自动刷新：锁定后手动刷新照常可用，且不解除锁定
	s._deck.lock_shop.pressed.emit()
	await _wait(0.05)
	_ok(bool(s.get("shop_locked")) and not btn.disabled, "锁定后刷新按钮仍可点（未禁用）")
	s._energy = 10
	btn.emit_signal("pressed")
	await _wait(0.1)
	_ok(int(s.get("_energy")) == 9 and bool(s.get("shop_locked")), "锁定中手动刷新照常扣 1 且不解除锁定（能量 %d）" % int(s.get("_energy")))
	s._deck.lock_shop.pressed.emit()
	await _wait(0.05)
	_ok(not bool(s.get("shop_locked")), "再次点击解除锁定")
	# 右侧上下顺序：上锁定、下刷新；左侧有紧凑概率小组
	_ok(s._deck.lock_shop.position.y < s._deck.reroll.position.y and is_instance_valid(s._deck.prob_box),
			"上锁定、下刷新且概率小组存在")


## ── 升级
func _step_upgrade() -> void:
	print("[5] 升级：扣能量 -> 等级 +1 -> 上阵上限提高")
	var s := _scene
	s._energy = 40
	_ok(s._deck._income() == s.energy_income(s._round + 1), "下回合收入按阶段显示（不设能量上限）")
	s.set("_energy", 20)
	var lv0 := int(s.get("_level"))
	var cap0 := int(s.call("_cap"))
	var ubtn: Button = s.get("_deck").upgrade
	_ok(ubtn != null, "升级按钮存在")
	ubtn.emit_signal("pressed")
	await _wait(0.1)
	_ok(int(s.get("_level")) == lv0 + 1, "升级生效（Lv%d -> Lv%d）" % [lv0, int(s.get("_level"))])
	# BASE_BOARD_CAP = [5, 5, 6, 6, 7, 7]，升至 Lv3 时人口上限提高
	ubtn.emit_signal("pressed")
	await _wait(0.1)
	_ok(int(s.call("_cap")) == cap0 + 1, "升至 Lv3 后上阵上限提高（%d -> %d）" % [cap0, int(s.call("_cap"))])


## ── 合流：同名再买一次 -> +3
func _step_merge() -> void:
	print("[6] 合流：同名舰船 -> +3 级")
	var s := _scene
	var units: Array = s.get("_units")
	_ok(units.size() > 0, "已有上阵单位")
	if units.is_empty():
		return
	var first: Dictionary = units[0]
	var lv0 := int(first.get("level", 1))
	# 直接塞一张同名进手牌，再点它（跳过母巢，保证测试常规舰船合流）
	for u in units:
		if not bool(u.get("summon", false)):
			first = u
			lv0 = int(first.get("level", 1))
			break
	var hand: Array = s.get("_hand")
	var copy: Dictionary = first.duplicate()
	copy.erase("_hand_seq")
	copy.erase("_entry_settled")
	hand.append(copy)
	s.call("_refresh_all", true)
	if s._deck.shop_open:
		s._deck.toggle.pressed.emit()
	await _wait(.55)
	var holder: Array = s.get("_deck").hand
	var idx_in_hand: int = s._ref_index(s.hand_cards(), copy)
	var target: Node = null
	for c in holder:
		if c.visible and c is CARD and c.index == idx_in_hand:
			target = c
			break
	if target != null:
		s.play_hand_card(idx_in_hand)
		await _wait(0.1)
	var after: Dictionary = first
	for u in (s.get("_units") as Array):
		if u.id == first.id and not bool(u.get("summon", false)):
			after = u
			break
	_ok(int(after.get("level", 1)) == lv0 + 3,
			"合流 +3 级（%d -> %d）" % [lv0, int(after.get("level", 1))])
	var event: Dictionary = s._hud._toasts[0].back()
	_ok(event.ship == first.id and EveShipArt.has_portrait(event.ship) and not event.has("text"),
			"合流提示使用舰船立绘，不显示文字")


func _step_milestones() -> void:
	const ADAPTER := preload("res://scripts/starchess/sc_ship_adapter.gd")
	const FX := preload("res://scripts/starchess/sc_level_fx.gd")
	var game := await _load(BATTLE)
	var deck = game._deck
	deck.toggle.pressed.emit()
	await _wait(.55)
	for level in [4,10,40,100]:
		game._seats[0].tactics.clear()
		game._seats[0].armory.clear()
		var base := ADAPTER.find_card("drake")
		base.level = level-3
		game._hand.assign([base,ADAPTER.find_card("drake")])
		game._refresh_all()
		game.play_hand_card(0)
		var deploy = game._field.get_child(-1)
		_ok(deploy is FX and deploy.level==base.level and deploy.gain==0 and deploy.milestone==0,
				"deployment reports Lv.%d without replaying breakthroughs" % base.level)
		game.play_hand_card(0)
		var burst = game._field.get_child(-1)
		await _wait(.1)
		var expected: int = 0 if level==4 else level
		_ok(burst is FX and burst.milestone==expected and burst.level==level and burst.gain==3
				and burst.progress>0. and burst.ring is MeshInstance3D and burst.ring.visible,
				"Lv.%d merge animates the correct tier and rising ring" % level)
		game.recall(0)
		var recalled_idx: int = game._ref_index(game.hand_cards(), game._hand.back())
		var recalled_card = deck.hand[recalled_idx] if recalled_idx >= 0 and recalled_idx < deck.hand.size() else deck.hand[0]
		_ok(recalled_card.ship.level==level and recalled_card.tooltip_text.contains("Lv.%d" % level),
				"recalled Lv.%d hull retains its badge" % level)
		await get_tree().process_frame
		await get_tree().process_frame
		_ok(not is_instance_valid(burst),"recall releases the Lv.%d effect" % level)
	_ok(ADAPTER.LEVEL.breakthrough(7,13)==10 and ADAPTER.LEVEL.breakthrough(37,43)==40
			and ADAPTER.LEVEL.breakthrough(97,103)==100 and ADAPTER.LEVEL.breakthrough(100,103)==0,
			"crossed thresholds count once even when an upgraded copy skips the exact level")


func _step_combat_hand() -> void:
	var game = _scene
	var deck = game._deck
	game.set_process(false)
	game._hud._toasts.clear()
	game._round = 8
	var ai_alive: Array = range(1, game._life.size()).filter(func(i): return game._life[i] > 0)
	var expected_opponent: int = ai_alive[(game._round - 1) % ai_alive.size()]
	var target_ai: Dictionary = game._seats[expected_opponent]
	if not target_ai.units.is_empty():
		# 预置一张场上同名船进 AI 手牌，保证 _deploy_hand 走真实合流链路，不受随机商店影响
		target_ai.hand.append(game._match._fresh(str(target_ai.units[0].id)))
	game._prepare_enemies()
	var toasts: Array = game._hud._toasts.get(game.opponent, [])
	var merge_toast: Dictionary = {}
	for t in toasts:
		if (t as Dictionary).has("ship"):
			merge_toast = t
	_ok(not merge_toast.is_empty() and merge_toast.get("ship") == game.enemies[0].id and EveShipArt.has_portrait(merge_toast.get("ship", "")),
			"AI 合流使用对应舰船立绘")
	while game._hand.size() < deck.PAGE + 1:
		game._hand.append(game.ADAPTER.find_card("osprey"))
	game._refresh_all(true)
	deck.start.pressed.emit()
	await _wait(.45)
	_ok(deck.page == 1 and deck.hand[0].index == deck.PAGE and deck.previous.is_visible_in_tree(),
			"从手牌区开战保留当前页")
	deck.previous.pressed.emit()
	await _wait(.75)
	var card = deck.hand[0]
	var motion := InputEventMouseMotion.new()
	motion.position = card.get_global_rect().get_center()
	motion.global_position = motion.position
	get_viewport().push_input(motion, true)
	await _wait(.28)
	_ok(card.read_only and card.lift > .9 and card.tooltip_text.contains("幼龙级"),
			"战斗中可翻页并悬停查看手牌")
	game._deck.show_result()
	await _wait(.25)
	_ok(card.get_global_rect().end.y < game._field.get_global_transform().origin.y
			+ 975. * game._field.get_global_transform().get_scale().y, "手牌避开结算文字")
	game.finish_battle()


func _drag(field, idx: int, cell: Vector2i) -> void:
	var start: Vector2 = field.get_global_transform() * field._bounds(idx, false).get_center() \
			if idx >= 0 else _scene._deck.hand[0].get_global_rect().get_center()
	var end: Vector2 = field.arena.world_to_screen(field.arena.board_cell_to_meters(cell.x, cell.y))
	var button := InputEventMouseButton.new()
	button.position = start
	button.global_position = start
	button.button_index = MOUSE_BUTTON_LEFT
	button.pressed = true
	get_viewport().push_input(button, true)
	for point in [start.lerp(end, .3), end]:
		var motion := InputEventMouseMotion.new()
		motion.position = point
		motion.global_position = point
		motion.relative = point - start
		motion.screen_relative = motion.relative
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		get_viewport().push_input(motion, true)
		start = point
	button = button.duplicate()
	button.position = end
	button.global_position = end
	button.pressed = false
	get_viewport().push_input(button, true)


func _step_battle_round() -> void:
	const ADAPTER := preload("res://scripts/starchess/sc_ship_adapter.gd")
	var game = _scene
	var arena: EveBattleArena = game.arena
	var field = game._field
	_ok(arena.board.visible and arena.background.composition != null and arena.camera.current
			and game._score.stats().music_current == "prep", "3D deployment, seeded sky, camera and prep music")
	_ok(int(field.allies[0].get_meta(ADAPTER.LEVEL.META, 1)) == 4 and field.hostiles.size() == game.enemies.size(),
			"merged fleet and opponent staged")
	var own := arena.get_ship_visual(field.allies[0].id) as EveShipVisual
	var foe := arena.get_ship_visual(field.hostiles[0].id) as EveShipVisual
	_ok(own.model_root and foe.model_root and own.team_ring != null and foe.team_ring != null
			and own.team_ring.material_override.get_shader_parameter("tint") !=
			foe.team_ring.material_override.get_shader_parameter("tint"), "real models and distinct team rings")
	game._support_minimized = true
	game._sync_rail()
	await get_tree().process_frame
	var target := Vector2i(8, 6)
	if game._units[0].cell == target:
		target = Vector2i(8, 5)
	_drag(field, 0, target)
	_ok(game._units[0].cell == target and own.position == arena.board.cell_center(target.x, target.y),
			"pointer drag repositions hull")
	_drag(field, 0, Vector2i(3, 5))
	_ok(game._units[0].cell == target and own.position == arena.board.cell_center(target.x, target.y),
			"cannot deploy into enemy ranks")
	game._seats[0].tactics.clear()
	game._seats[0].armory.clear()
	game._hand.assign([ADAPTER.find_card("drake")])
	game._refresh_all()
	_drag(field, -1, Vector2i(8, 3))
	_ok(game._hand.is_empty() and game._units.size() == 2 and game._units[1].cell == Vector2i(8, 3),
			"hand drag deploys on selected 3D cell")
	for key in ["osprey", "megathron", "typhoon", "raven", "rokh"]:
		if game._units.size() < game._cap():
			game._hand.append(ADAPTER.find_card(key))
			game._on_deploy(0)
	game._hand.append(ADAPTER.find_card("caracal"))
	game._on_deploy(0)
	_ok(field.allies.size() == game._cap() and game._hand.size() == 1, "full board rejects overflow")
	var second: Vector2i = game._units[1].cell
	_drag(field, 0, second)
	_ok(game._units[0].cell == second and game._units[1].cell == target, "occupied cells swap")
	game.set_process(false)
	game._energy = 0
	var seat: int = game.opponent
	game._deck.toggle.pressed.emit()
	game._deck.start.pressed.emit()
	await _wait(.4)
	var sim: EveBattleSimulator = game._sim
	var deck = game._deck
	_ok(game.fighting and not deck.shop_open and sim is EveBattleSimulator and arena.unit_hud.combat
			and game._score.stats().music_current == "border", "开战 runs live simulator, HUD and combat score")
	var reserve = deck.hand[0]
	_ok(reserve.is_visible_in_tree() and not deck.shop_layer.visible and not deck.start.visible
			and not deck.upgrade.visible and not deck.toggle.visible and not deck.fleet.visible
			and reserve.get_mouse_filter_with_override() == Control.MOUSE_FILTER_STOP
			and reserve.tooltip_text.contains(game._hand[0].name) and not reserve.tooltip_text.contains("拖入"),
			"战斗中保留可查看的手牌，隐藏整备控件")
	var held: Array = game._hand.duplicate(true)
	_drag(field, -1, Vector2i(8, 4))
	reserve.card_pressed.emit(0)
	_ok(game._hand == held and reserve._press == Vector2.INF and not deck.sale_zone.visible
			and field._preview == -1, "战斗中不可拖动、部署或拆解手牌")
	var meters := arena.unit_hud.rows
	var ally_lv := int(field.allies[0].get_meta(ADAPTER.LEVEL.META, 1))
	var foe_lv := int(field.hostiles[0].get_meta(ADAPTER.LEVEL.META, 1))
	_ok(ally_lv >= 4
			and int(meters.get(field.allies[0].id,{}).get(&"state",{}).get("level", 0)) == ally_lv
			and int(meters.get(field.hostiles[0].id,{}).get(&"state",{}).get("level", 0)) == foe_lv,
			"combat carries both fleets' actual levels through the HUD reset")
	_ok(sim.ships[0].body.position == arena.board_cell_to_meters(second.x, second.y),
			"combat starts from the player's actual formation")
	game._process(.1)
	_ok(sim.tick == 0, "combat holds engagement while opening banner and pre-combat intro finish")
	game._banner.age = game.BANNER.DURATION
	game._process(game.COMBAT_INTRO_HOLD)
	game._process(.1)
	_ok(sim.tick == 3 and not field.speed.visible and is_equal_approx(game.speed, 1.0)
			and sim.no_timeout, "1x fixed clock advances cleanly with retired 2x speed control hidden + timeout draw mode")
	var saw_skill := false
	var saw_death := false
	var saw_healing := false
	while not sim.finished and sim.elapsed < 50.:
		game._process(.05)
		saw_skill = saw_skill or not arena.battle_fx.live_skills.is_empty()
		for ship in sim.ships:
			if not ship.alive:
				saw_death = true
				var visual := arena.get_ship_visual(ship.id) as EveShipVisual
				if visual.team_ring.is_visible_in_tree():
					_ok(false, "dead ship has a ring")
					return
			if ship.team == 0 and ship.repaired_total > 0.:
				saw_healing = game.damage[ship.id].healed == ship.repaired_total
		if sim.tick % 30 == 0:
			await get_tree().process_frame
	_ok(saw_skill and game._score.skills.stats.requested > 0 and game._score.skills.stats.missing == 0,
			"live casts spawn effects and request V4 audio")
	_ok(game.damage.values().any(func(r): return r.total > 0 and r.taken > 0),
			"live damage, tanking and repair telemetry")
	var live := sim.ships.filter(func(s): return s.alive and s.team == 0).size()
	_ok(sim.finished and live > 0 and game._life[seat] == 60
			and (field._launches.is_empty() or field._destination == field.probe_screen_point(seat)
				or field._destination == game._hud.portrait_point(seat)),
			"each survivor fires at the matched target before HP changes")
	game._process(field.CONTACT)
	var exp_loss: int = game._match.defeat_damage(2, live)
	_ok(saw_death and sim.finished and sim.winner_team == 0 and game._life[0] == 60 and game._life[seat] == 60-exp_loss
			and field._launches.is_empty() and game._hud._struck == seat,
			"simulated win damages the matched commander and removes wreck rings")
	game._process(game.RESULT_TIME)
	_ok(game._life[seat] == 60-exp_loss and arena.unit_hud.kills.is_empty(), "damage committed once and kills reset")
	_ok(game._round == 2 and game._energy == 6 and game._free_rerolls == 0 and game._sim == null
		and arena.board.visible and game._units[0].cell == second, "next prep restores formation, energy and reroll")
	_ok(deck.shop_box.is_visible_in_tree() and deck.box_fight_zone.is_visible_in_tree() and not deck.start.visible and not reserve.read_only and is_equal_approx(deck.hand_layer.scale.x, deck.HAND_SCALE),
			"下一轮重新启用商店和手牌操作")
	while not game._units.is_empty():
		game.recall(0)
	game._process(game.PREP_TIME)
	game._banner.age = game.BANNER.DURATION
	game._process(game.COMBAT_INTRO_HOLD)
	game._process(.1)
	var incoming: int = field._launches.size()
	_ok(incoming > 0 and field._destination == game._hud.portrait_point(0) and game._life[0] == 60,
			"enemy volley targets the player")
	game.finish_battle()
	_ok(game._round == 3 and game._life[0] == 60-game._match.defeat_damage(2, incoming) and field._launches.is_empty(),
			"skip during incoming volley commits loss once")
	game._on_deploy(0)
	game._on_battle()
	game._begin_overtime()
	_ok(game.in_overtime and is_equal_approx(game.overtime_left, EveBattleSimulator.OVERTIME_SECONDS)
			and game._sim.overtime_mode and game._sim.healing_multiplier() == EveBattleSimulator.OVERTIME_HEAL_MULT
			and is_equal_approx(game._overtime_speed(), EveBattleSimulator.OVERTIME_SPEED_START)
			and is_equal_approx(game._battle_time_limit(), 45.0) and is_equal_approx(game._prep_time_limit(), 30.0),
			"正赛归零进入 15s 加时（加速 %.1f× / 治疗 -75%%），R3 时限 45s / 准备 30s" % game._overtime_speed())
	game.finish_battle()
	var desk = game._desk
	var energy_after_auction_grant: int = game._energy
	_ok(game._round == 3 and desk != null and arena.background.visible and not arena.unit_hud.visible,
			"第3回合结束后进入独立抢头彩环节，当前回合号保持第3回合不占用回合数")
	_ok(desk.book.stage == 1 and desk.book.seats.size() == 6 and not deck.visible,
			"第一次抢头彩：六位存活玩家均进入，抢头彩期间收起手牌")
	var lots_ok: bool = desk.book.lots.size() == 6
	var facs_seen := {}
	for lot in desk.book.lots:
		var t := int(lot.ship.get("tier", 99))
		if str(lot.get("kind", "ship")) != "ship" or t < 1 or t > 4 or not (lot.module as Dictionary).is_empty():
			lots_ok = false
		facs_seen[str(lot.ship.get("faction_cn", ""))] = true
	_ok(lots_ok, "第一次抢头彩全部拍品为舰船、品阶≤4、无附加模块")
	_ok(facs_seen.size() == 4, "第一次抢头彩四个势力全覆盖（实际 %d）" % facs_seen.size())
	var energy_income_4: int = game.energy_income(4)
	_ok(int(desk.book.seats[0].coin) == energy_after_auction_grant and energy_after_auction_grant >= energy_income_4,
			"进入抢头彩钱包已含预发的第4回合星币（%d，第4回合收入 %d）" % [int(desk.book.seats[0].coin), energy_income_4])
	desk.auto_tick = false
	desk.book.seats[0].coin = 99
	for s_i in range(1, desk.book.seats.size()):
		desk.book.seats[s_i].coin = 0
	desk.book.bid(0, 0)
	desk.book.tick(30.)
	await _wait(.35)
	_ok(game._round == 3 and game._desk != null, "抢头彩结算完仍在独立环节，未提前进入第4回合")
	var prize: Dictionary = game._hand.back()
	_ok(not prize.has("module_power") and not prize.has("module"), "中标舰船不再携带拍卖模块加成")
	var expected_balance := int(desk.book.receipts.get(0, {}).get("balance", int(desk.book.seats[0].coin)))
	var free_before_resume := int(game._free_rerolls)
	desk.resume.pressed.emit()
	await _wait(.15)
	_ok(game._round == 4 and game._desk == null and game._free_rerolls >= free_before_resume,
			"点击返回整备后进入第4回合，免费刷新跨拍卖保留且可叠加失败新增次数（实际免费次数 %d）" % game._free_rerolls)
	_ok(game._energy == expected_balance,
			"抢头彩归来不重复发第4回合收入，星币等于出价扣款加分红后的余额（%d）" % game._energy)
	var prize_idx: int = game._hand.find(prize)
	game._on_deploy(prize_idx if prize_idx >= 0 else game._hand.size() - 1)
	game._on_battle()
	var winner_ships: Array = field.allies.filter(func(ship): return ship.ship_key == prize.id)
	var winner_ship: EveShip = winner_ships.front() if not winner_ships.is_empty() else null
	_ok(winner_ship != null and game._sim != null and game._sim.ships.has(winner_ship),
			"抢头彩所得舰船正常上阵进入下一回合模拟器")
	game.finish_battle()


func _step_effects() -> void:
	print("[fx] 商店效应牌两层摇 / 购买打出 / 赛点与头彩池规则")
	const MS := preload("res://scripts/starchess/sc_match_systems.gd")
	const TABLE := preload("res://scripts/data/sc_effect_card_table.gd")
	const FX := preload("res://scripts/starchess/sc_effect_cards.gd")
	var ms = MS.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261229
	var pool_defs: Array = TABLE.shop_pool()
	# 王者万象棋扣血规则：固定伤害 + 2×存活数 + 上限分段，平局固定 3 点。
	_ok(MS.defeat_damage(1, 1) == 3 and MS.defeat_damage(3, 5) == 5 and MS.defeat_damage(3, 2) == 5,
			"扣血上限：1–3 回合基础1、上限5")
	_ok(MS.defeat_damage(4, 2) == 6 and MS.defeat_damage(7, 4) == 10 and MS.defeat_damage(7, 8) == 10,
			"扣血上限：4–7 回合基础2、上限10")
	_ok(MS.defeat_damage(8, 4) == 12 and MS.defeat_damage(11, 6) == 15,
			"扣血上限：8–11 回合基础4、上限15")
	_ok(MS.defeat_damage(12, 5) == 16 and MS.defeat_damage(15, 6) == 20,
			"扣血上限：12–15 回合基础6起每回合+2、上限20")
	_ok(MS.defeat_damage(16, 1) == 16 and MS.defeat_damage(16, 9) == 32 and MS.DRAW_DAMAGE == 3,
			"扣血上限：16 回合基础14起无上限，平局伤害=3")
	_ok(pool_defs.size() == 30 and TABLE.auction_pool().size() == 15, "效应牌池就绪：加速轨道30张、6阶头彩15张")
	for lvl in [1, 2, 3, 6]:
		var n := 12000
		var fx_count := 0
		var bad_card := false
		for r in n:
			var offers: Array = ms.roll_shop(lvl, 1, rng, "", [], pool_defs)
			for o: Dictionary in offers:
				if o.get("is_effect_card", false):
					fx_count += 1
				if str(o.get("id", "")).begins_with("sp_") or str(o.get("category", "")) == "strategy":
					bad_card = true
		var rate := float(fx_count) / float(n)
		var expect := 0.10 if lvl <= 2 else 0.15
		_ok(absf(rate - expect) < 0.015 and not bad_card,
				"Lv%d 商店效应牌出现率≈%d%%（实测 %.2f%%），且无支援牌/策略牌本体" % [lvl, roundi(expect * 100.0), rate * 100.0])
	# 单人离线（全部是 AI）解锁全部支援牌与效应牌：不再按等级段位限制品质。
	ms.unlock_all_cards = true
	var draft_qualities := {}
	for n in 300:
		for card: Dictionary in ms._offers({"supports": [], "pending_support_drafts": []}, 1, rng):
			draft_qualities[int(card.get("quality", 1))] = true
	_ok(draft_qualities.size() == 3 and draft_qualities.has(1) and draft_qualities.has(3),
			"全 AI 对局：Lv1 支援牌草稿可抽到全部 1–3 段支援牌")
	var unlocked_tiers := {}
	for n in 8000:
		var rolled: Array = ms.roll_shop(1, 1, rng, "", [], pool_defs)
		for o: Dictionary in rolled:
			if o.get("is_effect_card", false):
				unlocked_tiers[int(o.get("tier", 1))] = true
	_ok(unlocked_tiers.size() == 5 and unlocked_tiers.has(1) and unlocked_tiers.has(5),
			"全 AI 对局：Lv1 商店效应牌可抽到全部 1–5 阶，不再受品阶段位限制")
	ms.unlock_all_cards = false
	# Buy an effect offer into tactics and play it via use_tactic.
	var seat: Dictionary = ms.new_seat(0)
	seat.coins = 50
	seat.energy = 50
	var fx_def: Dictionary = pool_defs[0]
	seat.offers = [FX.make_offer(fx_def)]
	var tactics_before: int = (seat.tactics as Array).size()
	var bought: bool = ms.buy_ship(seat, 0, rng)
	_ok(bought and (seat.tactics as Array).size() == tactics_before + 1 and (seat.offers as Array)[0].is_empty(),
			"购买商店效应牌后进入战术手牌并清空原槽位")
	# 商店不摆「已售罄」：指定品阶库存全 0 时仍补出其他有货品阶；单格补货可排除刚买走的卡。
	var saved_t1: Array = []
	for c in ms._by_tier[1]:
		saved_t1.append([c.id, int(ms.pool.get(c.id, 0))])
		ms.pool[c.id] = 0
	var restock_clean := true
	for n in 120:
		var ro: Dictionary = ms.roll_offer_slot(1, rng, "", [], pool_defs, [])
		if ro.is_empty() or ro.get("sold_out", false) or (not ro.get("is_effect_card", false) and int(ms.pool.get(ro.id, 0)) <= 0):
			restock_clean = false
	for pair in saved_t1:
		ms.pool[pair[0]] = pair[1]
	_ok(restock_clean, "商店不产「已售罄」卡：1 阶库存耗尽时自动补其他有货品阶或效应牌")
	var deck_roll: Array = ms.roll_shop(3, 4, rng, "", [], pool_defs)
	var unique_ids := true
	var seen_shop := {}
	for d in deck_roll:
		var key := str(d.get("id", ""))
		if seen_shop.has(key) or d.get("sold_out", false):
			unique_ids = false
		seen_shop[key] = true
	_ok(deck_roll.size() == 4 and unique_ids, "整页刷新 4 格卡均非空、无售罄占位且互不重复")

	# 席位 ID 与本地头像：仅存 user://，改名与自定义头像生效且可恢复默认。
	const CTX_SEAT := preload("res://scripts/starchess/sc_context.gd")
	var had_prof_file := FileAccess.file_exists(CTX_SEAT.SEAT_PROFILE_PATH)
	var prof_backup := ""
	if had_prof_file:
		prof_backup = FileAccess.get_file_as_string(CTX_SEAT.SEAT_PROFILE_PATH)
	var old_avatar_bytes: Array = []
	for si in 6:
		var ap: String = CTX_SEAT.seat_avatar_path(si)
		old_avatar_bytes.append(FileAccess.get_file_as_bytes(ap) if FileAccess.file_exists(ap) else PackedByteArray())
	CTX_SEAT.reset_all_seat_profiles()
	var default_n0: String = CTX_SEAT.seat_name(0)
	CTX_SEAT.set_seat_name(0, "我的测试舰长")
	CTX_SEAT.set_seat_name(2, "隔壁老王")
	var long_ok: bool = CTX_SEAT.seat_name(0) == "我的测试舰长" and CTX_SEAT.seat_name(2) == "隔壁老王"
	CTX_SEAT.set_seat_name(3, "一二三四五六七八九十一二三四五六七八九十")
	long_ok = long_ok and CTX_SEAT.seat_name(3).length() == 16
	var test_src := "user://_test_seat_avatar_src.png"
	var src_img := Image.create(240, 120, false, Image.FORMAT_RGBA8)
	src_img.fill(Color("d0483c"))
	src_img.save_png(test_src)
	var av_res: Dictionary = CTX_SEAT.save_seat_avatar_from_file(0, test_src)
	var av_tex := CTX_SEAT.seat_avatar_texture(0)
	_ok(long_ok and av_res.get("ok", false) and av_tex != null and av_tex.get_size() == Vector2(128, 128),
			"本地席位资料：自定义 ID、长度上限与本地头像裁切保存（128×128）")
	# 头像录入校验：超 2MB 拒绝、非 PNG/JPG/WebP 拒绝；联机模式不读取本地头像（回退默认指挥官头像）。
	var big_src := "user://_test_seat_avatar_big.png"
	var big_f := FileAccess.open(big_src, FileAccess.WRITE)
	if big_f != null:
		big_f.store_buffer(PackedByteArray())
		big_f.seek(CTX_SEAT.AVATAR_MAX_BYTES + 16)
		big_f.store_8(0)
		big_f.close()
	var big_res: Dictionary = CTX_SEAT.save_seat_avatar_from_file(1, big_src)
	var bad_ext_src := "user://_test_seat_avatar_bad.gif"
	var bad_f := FileAccess.open(bad_ext_src, FileAccess.WRITE)
	if bad_f != null:
		bad_f.store_buffer(src_img.save_png_to_buffer())
		bad_f.close()
	var bad_res: Dictionary = CTX_SEAT.save_seat_avatar_from_file(1, bad_ext_src)
	CTX_SEAT.online_mode = true
	var online_tex := CTX_SEAT.seat_avatar_texture(0)
	CTX_SEAT.online_mode = false
	var offline_tex := CTX_SEAT.seat_avatar_texture(0)
	_ok(not big_res.get("ok", true) and not bad_res.get("ok", true) and online_tex == null and offline_tex != null,
			"头像上传限缩小 2MB 与非图片后缀拒绝；联机模式不读取本地头像（仅默认指挥官头像）")
	CTX_SEAT.reset_all_seat_profiles()
	_ok(CTX_SEAT.seat_name(0) == default_n0 and CTX_SEAT.seat_name(2) == CTX_SEAT.PLAYER_NAMES[2]
			and CTX_SEAT.seat_avatar_texture(0) == null, "恢复默认后席位 ID 与头像回到默认状态")
	# 还原本机原有资料（若测试前存在）
	var fw := FileAccess.open(CTX_SEAT.SEAT_PROFILE_PATH, FileAccess.WRITE)
	if fw != null:
		fw.store_string(prof_backup if had_prof_file else "{\"names\": {}}")
		fw.close()
	for si in 6:
		var ap: String = CTX_SEAT.seat_avatar_path(si)
		if not (old_avatar_bytes[si] as PackedByteArray).is_empty():
			var fa := FileAccess.open(ap, FileAccess.WRITE)
			if fa != null:
				fa.store_buffer(old_avatar_bytes[si])
				fa.close()
	CTX_SEAT._seat_prof_loaded = false
	CTX_SEAT._seat_tex_cache.clear()
	if FileAccess.file_exists(test_src):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(test_src))
	for tmp_p in ["user://_test_seat_avatar_big.png", "user://_test_seat_avatar_bad.gif"]:
		if FileAccess.file_exists(tmp_p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_p))
	# Play an untargeted high-pool effect to ensure executor runs cleanly without strategy cards.
	var sample: Dictionary = seat.tactics[seat.tactics.size() - 1]
	sample.target_mode = "none"
	if not sample.has("offers"):
		var played: Dictionary = ms.use_tactic(seat, seat.tactics.size() - 1, -1, rng)
		_ok(played.get("ok", false), "打出生成的效应牌成功执行（%s）" % str(sample.name))
	else:
		var played2: Dictionary = ms.use_tactic(seat, seat.tactics.size() - 1, -1, rng, 0)
		_ok(played2.get("ok", false), "打出带选项的效应牌成功执行（%s）" % str(sample.name))
	var high_pool: Array = TABLE.high_pool(4, 5)
	var high_clean := true
	for h: Dictionary in high_pool:
		if str(h.name).contains("策略") or int(h.tier) < 4:
			high_clean = false
	_ok(not high_pool.is_empty() and high_clean, "赛点高阶效应牌池为非策略4~5阶池（%d张）" % high_pool.size())


## ── 移动规则：进入射程停船开火、路线被挡侧向绕行 ──
func _step_movement_rules() -> void:
	print("[7a] 移动规则：射程内停船 / 挡路绕行")
	var sim := EveBattleSimulator.new()
	var a := EveShipDatabase.instantiate_by_id("rupture", 0, 91001)
	var b := EveShipDatabase.instantiate_by_id("tempest", 1, 91002)
	a.body.position = Vector3.ZERO
	b.body.position = Vector3(0, 0, -a.optimal_range * 0.8)
	sim.setup([a], [b])
	for i in 60:
		sim.step(EveBattleSimulator.FIXED_STEP)
	_ok(a.body.position.distance_to(Vector3.ZERO) < 80.0 and a.body.velocity.length() < 20.0,
			"敌方进入射程后断崖级原地停船开火（位移 %.1f / 速度 %.1f）" % [
				a.body.position.distance_to(Vector3.ZERO), a.body.velocity.length()])
	var sim2 := EveBattleSimulator.new()
	var mover := EveShipDatabase.instantiate_by_id("rupture", 0, 91003)
	var blocker := EveShipDatabase.instantiate_by_id("tempest", 0, 91004)
	var far := EveShipDatabase.instantiate_by_id("tempest", 1, 91005)
	mover.body.position = Vector3.ZERO
	blocker.body.position = Vector3(0, 0, -3000)
	far.body.position = Vector3(0, 0, -60000)
	sim2.setup([mover, blocker], [far])
	var lateral := 0.0
	for i in 45:
		sim2.step(EveBattleSimulator.FIXED_STEP)
		lateral = maxf(lateral, absf(mover.body.position.x))
	_ok(lateral > 300.0, "前进路线被友舰挡住时侧向绕行（最大横移 %.0f m）" % lateral)


## ── T2 舰船：升级后整段替换基础舰效果，不做追加 ──
func _step_t2_copy() -> void:
	print("[7b] T2 舰船效果替换与详情描述")
	const META := preload("res://scripts/starchess/sc_card_meta_view.gd")
	var base := {"id": "tempest", "name": "狂暴级", "t2": false, "break_type": "T2"}
	var t2 := {"id": "tempest", "name": "恶狼级", "t2": true, "break_type": "T2", "tech_upgraded": true}
	var base_proto: Dictionary = META.protocols(base)
	var t2_proto: Dictionary = META.protocols(t2)
	_ok(str(t2_proto.effect) == str(META.ship("tempest").t2_effect)
			and not str(t2_proto.effect).contains("【技能升级】")
			and str(t2_proto.effect) != str(base_proto.effect),
			"恶狼级协议效果整段替换狂暴级（不追加【技能升级】）")
	_ok(META.skill_name(t2) == "堡垒形态" and META.skill_text(t2).contains("堡垒形态")
			and not META.skill_text(t2).contains("连续射击")
			and META.skill_text(base).contains("连续射击"),
			"恶狼级详情技能替换为堡垒形态，不再显示狂暴级突击形态")
	var tip := CARD.details(t2)
	_ok(tip.contains("堡垒形态") and not tip.contains("连续射击") and not tip.contains("【技能升级】"),
			"T2 详情 tooltip 使用替换后的技能描述")
	var append_leak := false
	var t2_without_copy := []
	for id: String in META.SHIPS:
		var row: Dictionary = META.SHIPS[id]
		if str(row.get("break_type", "")) != "T2":
			continue
		var upgraded := {"id": id, "name": str(row.get("t2_name", "")), "t2": true, "break_type": "T2"}
		if str(META.protocols(upgraded).effect).contains("【技能升级】"):
			append_leak = true
		if row.has("t2_skill") and (str(row.t2_skill).is_empty() or str(row.t2_skill) == str(row.get("skill_text", ""))):
			t2_without_copy.append(id)
	_ok(not append_leak, "全部 T2 舰船协议效果均为替换，无旧版【技能升级】追加")
	_ok(t2_without_copy.is_empty(), "T2 技能替换文案均完整且区别于基础舰（%s）" % str(t2_without_copy))
	var mael: Dictionary = META.protocols({"id": "maelstrom", "name": "死亡漩涡级舰队型", "t2": true, "break_type": "T2"})
	_ok(str(mael.effect) == "【核心】牌提升的等级+2", "死亡漩涡级舰队型 T2 协议效果已替换为【核心】牌提升的等级+2")


## ── 回合时间：王者备战表 / 分段战斗时限 / 加时减疗与强制平局 ──
func _step_round_timers() -> void:
	print("[7c] 回合时间与加时规则")
	var prep_expect := [30.0, 30.0, 30.0, 45.0, 50.0, 55.0, 55.0, 70.0, 70.0,
		70.0, 70.0, 85.0, 80.0, 75.0, 75.0, 75.0, 75.0, 65.0, 65.0]
	var prep_ok := true
	for i in prep_expect.size():
		if not is_equal_approx(BATTLE_SCRIPT.prep_time_for_round(i + 1), float(prep_expect[i])):
			prep_ok = false
	_ok(prep_ok, "备战时间对齐王者 S2 表（R1 30 / R4 45 / R12 85 / R18+ 65）")
	var battle_ok := true
	var battle_expect := {1: 45.0, 3: 45.0, 4: 60.0, 10: 60.0, 11: 75.0, 18: 75.0}
	for r in battle_expect.keys():
		if not is_equal_approx(BATTLE_SCRIPT.battle_time_for_round(int(r)), float(battle_expect[r])):
			battle_ok = false
	_ok(battle_ok, "正赛战斗时限分段：前期 R1-3 45s / 中期 R4-10 60s / 后期 R11+ 75s")

	var sim := EveBattleSimulator.new()
	var a := EveShipDatabase.instantiate_by_id("rupture", 0, 92001)
	var b := EveShipDatabase.instantiate_by_id("tempest", 1, 92002)
	sim.setup([a], [b])
	sim.set_time_limit(45.0)
	sim.set_no_timeout(true)
	sim.set_overtime(true)
	sim.step(EveBattleSimulator.FIXED_STEP)
	a.hp[&"shield"] = 0.0
	var gained: float = a._repair_layer(a, &"shield", 40.0)
	_ok(sim.healing_multiplier() == EveBattleSimulator.OVERTIME_HEAL_MULT
			and absf(a.healing_scale - 0.25) < 0.001 and absf(gained - 10.0) < 0.1,
			"加时治疗 -75%%（40 点修盾只回 %.1f）" % gained)
	var sim2 := EveBattleSimulator.new()
	var c := EveShipDatabase.instantiate_by_id("rupture", 0, 92003)
	var d := EveShipDatabase.instantiate_by_id("tempest", 1, 92004)
	sim2.setup([c], [d])
	sim2.set_time_limit(45.0)
	sim2.set_no_timeout(true)
	sim2.force_draw()
	_ok(sim2.finished and sim2.winner_team == -1,
			"加时打满仍未分胜负时按平局收场（winner=-1，结算各扣 3）")

	# 反甲（armor_shred）把每层到期时间存成 Array，状态图标必须按层数显示，不能把 Array 当 int 传。
	var STATUS := preload("res://scripts/ui/eve_status_icons.gd")
	var status = STATUS.new()
	var victim := EveShipDatabase.instantiate_by_id("tempest", 0, 92005)
	victim.skill_effects[&"armor_shred"] = {"until": 100.0, "value": 4.0, "serial": 1,
			"stacks": [80.0, 90.0], "points": 2}
	var effects: Dictionary = status.active(victim, 50.0)
	var shred_state: Dictionary = effects.get("armor_shred", {})
	_ok(int(shred_state.get("stacks", 0)) == 2,
			"armor_shred 的 Array 层数在状态图标里正常显示为 2 层（不会因类型报错闪退）")


## ── 指挥官表：必须在 scripts/ 下，不能依赖 data/（data 有 .gdignore 不进包）
func _step_aug30_rules() -> void:
	print("[aug30] 免费刷新累计 / 3次合流(4艘)科技升级门槛 / 威洛普复制扣费与记忆 / 拍卖均分红")
	const MS = preload("res://scripts/starchess/sc_match_systems.gd")
	const CMDS = preload("res://scripts/starchess/sc_commander_kits.gd")
	const TACT = preload("res://scripts/data/sc_tactical_cards.gd")
	const AUCTION = preload("res://scripts/core/eve_auction_system.gd")
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261230

	# ① 免费刷新累计：失败 +1 叠加，普通次数跨回合保留；「过期不候」限定次数过期清零
	var ms = MS.new()
	var st: Dictionary = ms.new_seat(1, "")
	st.settled_round = 1
	st.last_win = false
	st.free_rerolls = 3
	st.free_rerolls_expiring = 1
	ms.on_round_start(st, 2, rng)
	_ok(int(st.free_rerolls) == 3 and int(st.free_rerolls_expiring) == 0,
			"免费刷新累计：未用2次保留 + 失败新增1次 - 1次过期不候清零（实际 %d）" % int(st.free_rerolls))
	st.settled_round = 2
	st.last_win = true
	ms.on_round_start(st, 3, rng)
	_ok(int(st.free_rerolls) == 3, "胜利回合不清空未用免费刷新，仍可跨回合累计")

	# ② 科技升级要累计 3 次合流（4 艘同名）：2 艘、3 艘合流不升 T2 回手，第 4 艘合流才升 T2 回手
	var s2: Dictionary = ms.new_seat(1, "")
	var u: Dictionary = ms._fresh("punisher")
	u.cell = Vector2i(0, 0)
	s2.units.append(u)
	var c2: Dictionary = ms._fresh("punisher")
	ms.merge_units(s2, u, c2, rng)
	ms.finish_t2_return(s2)
	_ok(s2.units.has(u) and not s2.hand.has(u) and int(u.get("copies", 0)) == 2 \
			and int(u.get("tech_progress", 0)) == 1 and not u.get("tech_upgraded", false),
			"两艘同名船合流后仍在场上（copies=2，进度1/3），不升 T2 回手")
	var c3: Dictionary = ms._fresh("punisher")
	ms.merge_units(s2, u, c3, rng)
	ms.finish_t2_return(s2)
	_ok(s2.units.has(u) and not s2.hand.has(u) and int(u.get("copies", 0)) == 3 \
			and int(u.get("tech_progress", 0)) == 2 and not u.get("tech_upgraded", false),
			"第3艘同名船合流（第2次合流）后仍在场上（copies=3，进度2/3），不升 T2 回手")
	var c4: Dictionary = ms._fresh("punisher")
	ms.merge_units(s2, u, c4, rng)
	ms.finish_t2_return(s2)
	_ok(s2.hand.has(u) and not s2.units.has(u) and u.get("tech_upgraded", false) and u.t2,
			"第4艘同名船合流（第3次合流）后升 T2 并回手（t2=%s）" % str(u.get("t2")))
	# 两艘同名船即使科技进度被支援/定时补满也不提前回手
	var s2b: Dictionary = ms.new_seat(1, "")
	var b: Dictionary = ms._fresh("punisher")
	b.cell = Vector2i(0, 0)
	s2b.units.append(b)
	ms.merge_units(s2b, b, ms._fresh("punisher"), rng)
	ms.finish_t2_return(s2b)
	ms._progress(s2b, b, 1, false)
	ms._progress(s2b, b, 1, false)
	_ok(s2b.units.has(b) and not s2b.hand.has(b) and int(b.get("tech_progress", 0)) == 3 \
			and not b.get("tech_upgraded", false), "两艘同名船即使科技进度被额外补满也不提前回手")

	# ④ 拍卖分红：星币汇聚平均分配，向下取整可为 0，余数补足到最多那一份且总账守恒
	var rows: Array = []
	for i in 6:
		rows.append({"id": i, "hp": 60 - i, "coin": 10 + i})
	var book = AUCTION.new(rows, 3, 77, Callable(), 1)
	book.pool = 5
	var d5: Dictionary = book.dividends()
	var sum5 := 0
	for k in d5: sum5 += int(d5[k])
	var d5_sorted: Array = d5.values()
	d5_sorted.sort()
	_ok(sum5 == 5 and d5_sorted == [0, 1, 1, 1, 1, 1], "池5币6人：向下取整可为0，余数补1（合计5）")
	book.pool = 14
	var d14: Dictionary = book.dividends()
	var sum14 := 0
	for k in d14: sum14 += int(d14[k])
	_ok(sum14 == 14 and int(d14[5]) == 3 and int(d14[4]) == 3 and int(d14[0]) == 2,
			"池14币6人：每人保底2，余2补给星币最多的玩家（合计14）")



## ── 威洛普复制牌 + 普通策略牌瞬消 + 米玛塔尔核心例外 ─────────────────────
func _step_copy_and_ephemeral_rules() -> void:
	print("[aug30b] 威洛普复制形态 / 复制牌跨回合 / 策略牌瞬消 / 核心例外")
	const MS = preload("res://scripts/starchess/sc_match_systems.gd")
	const CMDS = preload("res://scripts/starchess/sc_commander_kits.gd")
	const KEYWORDS = preload("res://scripts/starchess/sc_keyword_engine.gd")
	const EFFECTS = preload("res://scripts/starchess/sc_effect_cards.gd")
	var rng := RandomNumberGenerator.new()
	rng.seed = 20270102
	var ms = MS.new()

	# ① 施放复制手操：先扣费，再得到一张未复制的复制牌（可跨回合）
	var kit: Dictionary = CMDS.new_state(CMDS.MIMIC, 0, 123)
	var sm: Dictionary = ms.new_seat(0, CMDS.MIMIC)
	sm.kit = kit
	sm.coins = 10
	CMDS.begin_round(kit, sm.units, 1, 1, false, sm.armory)
	CMDS.bind_match(kit, ms)
	_ok(CMDS.active_cost(kit) == 1, "威洛普复制手操初始费用为 1 能量")
	kit.casts = 4
	_ok(CMDS.active_cost(kit) == 2, "威洛普复制手操每施放 4 次费用 +1（4次后=%d）" % CMDS.active_cost(kit))
	kit.casts = 0
	_ok(CMDS.can_cast(kit, sm.units), "未打出舰船时也可施放复制手操")
	_ok(ms.spend(sm, CMDS.active_cost(kit)) and int(sm.coins) == 9, "施放复制手操先扣 1 星币")
	_ok(CMDS.cast_active(kit, sm.units), "扣费后成功施放复制手操")
	ms.deliver_commander_rewards(sm)
	_ok(sm.tactics.size() == 1 and sm.tactics[0].id == "copy_ship", "施放后获得一张未复制的【复制】牌")
	_ok(not sm.tactics[0].has("expires"), "未复制的【复制】牌不按瞬消过期")
	ms._token(sm, "copy_ship")
	var blocked := ms.use_tactic(sm, 0, -1, rng)
	_ok(not blocked.get("ok", true), "未复制的【复制】牌不能直接当策略牌使用")
	ms.on_manual_ship_played(sm, ms._fresh("tempest"), true)
	_ok(sm.tactics.filter(func(t): return t.id == "copy_ship").size() == 2, "自动上阵的舰船不触发复制牌绑定")

	# ② 手动打出正常舰船：所有未复制牌一起变为该舰船的复制形态
	ms._give_ship(sm, "punisher")
	_ok(ms.deploy_from_hand(sm, sm.hand.size() - 1, Vector2i(9, 5), rng), "手动上阵 punisher")
	var mirrors: Array = sm.hand.filter(func(c): return c.get("_mirror_copy", false) and not c.get("_mirror_consumed", false))
	_ok(sm.tactics.filter(func(t): return t.id == "copy_ship").is_empty(), "手动出舰后两张未复制牌全部离开未复制形态")
	_ok(mirrors.size() == 2 and mirrors.all(func(c): return c.id == "punisher"),
			"两张复制牌一起变成 punisher 的复制形态（实际 %d 张）" % mirrors.size())
	_ok(not sm.hand.any(func(c): return c.get("expires", 0) > 0), "复制舰船牌不按瞬消过期")
	# 再打出一张别的正常舰船，已复制的 punisher 不应被改写
	ms._give_ship(sm, "tempest")
	_ok(ms.deploy_from_hand(sm, sm.hand.size() - 1, Vector2i(9, 6), rng), "再手动上阵 tempest")
	var still: Array = sm.hand.filter(func(c): return c.get("_mirror_copy", false) and not c.get("_mirror_consumed", false))
	_ok(still.size() == 2 and still.all(func(c): return c.id == "punisher"), "已复制的牌保持原舰船，直到被打出")

	# ③ 打出一张复制舰船：其余复制牌全部回到未复制形态
	var mirror_idx: int = sm.hand.find_custom(func(c): return c.get("_mirror_copy", false) and not c.get("_mirror_consumed", false))
	_ok(ms.deploy_from_hand(sm, mirror_idx, Vector2i(9, 7), rng), "打出一张复制 punisher")
	var rebound: Array = sm.tactics.filter(func(t): return t.id == "copy_ship")
	_ok(rebound.size() == 1 and not rebound[0].has("expires"), "打出一张后其余复制牌全部重置为未复制的【复制】并保留")
	_ok(sm.hand.filter(func(c): return c.get("_mirror_copy", false) and not c.get("_mirror_consumed", false)).is_empty(),
			"重置后手里不再有未打出的复制舰船形态")

	# ④ 普通策略牌瞬消：关键词直发 / _token / 效应牌都带当前回合 expires，下回合清理
	var ms2 = MS.new()
	var st: Dictionary = ms2.new_seat(0, "")
	st.round = 1
	st.started_round = 1
	ms2._token(st, "ship_upgrade")
	_ok(int(st.tactics.back().get("expires", -1)) == 1, "普通策略牌生成时带 expires=当前回合")
	_ok(KEYWORDS.grant_tactic(st, "ship_select"), "关键词直发策略牌")
	_ok(int(st.tactics.back().get("expires", -1)) == 1, "关键词直发的策略牌同样带 expires=当前回合")
	st.settled_round = 1
	st.last_win = true
	ms2.on_round_start(st, 2, rng)
	_ok(not st.tactics.any(func(t): return t.id in ["ship_upgrade", "ship_select"]), "普通策略牌下回合开始全部过期清理")

	var st_eff: Dictionary = ms2.new_seat(0, "")
	st_eff.round = 1
	st_eff.started_round = 1
	var fx: Dictionary = EFFECTS.grant_to(ms2, st_eff, "fx_mxt0oetrc336", rng)
	_ok(not fx.is_empty() and int(fx.get("expires", -1)) == 1, "带【瞬消】的效应牌生成时带 expires=当前回合")
	st_eff.settled_round = 1
	st_eff.last_win = true
	ms2.on_round_start(st_eff, 2, rng)
	_ok(not st_eff.tactics.any(func(t): return t.get("id", "") == "fx_mxt0oetrc336"), "【瞬消】效应牌下回合开始清理")

	# ⑤ 米玛塔尔核心例外：战斗中产生的核心多看一回合，下回合不用才清理
	var st_core: Dictionary = ms2.new_seat(0, "")
	st_core.round = 1
	st_core.started_round = 1
	st_core.combat_prepared = true
	ms2._token(st_core, "core")
	_ok(int(st_core.tactics.back().get("expires", -1)) == 2, "战斗阶段产生的核心 expires=下一回合")
	st_core.settled_round = 1
	st_core.last_win = true
	ms2.on_round_start(st_core, 2, rng)
	_ok(st_core.tactics.any(func(t): return t.id == "core"), "战斗产生的核心保留到下一回合整备")
	st_core.settled_round = 2
	st_core.last_win = true
	ms2.on_round_start(st_core, 3, rng)
	_ok(not st_core.tactics.any(func(t): return t.id == "core"), "核心到下一回合仍未使用则消失")
	var st_core2: Dictionary = ms2.new_seat(0, "")
	st_core2.round = 1
	st_core2.started_round = 1
	ms2._token(st_core2, "core")
	_ok(int(st_core2.tactics.back().get("expires", -1)) == 1, "整备阶段产生的核心只在本回合有效")


## ── 威洛普复制实战链路：主动技能 -> 现金 -> 复制牌 -> 手动出舰 -> 复制形态 -> 打出重置 ──
func _step_copy_battle_flow() -> void:
	print("[aug30c] 实战链路：施放复制手操 → 手动上舰 → 复制牌变形 → 打出重置")
	const CMDS = preload("res://scripts/starchess/sc_commander_kits.gd")
	const CONTEXT = preload("res://scripts/starchess/sc_context.gd")
	var prev_cmd: int = CONTEXT.commander_index
	CONTEXT.commander_index = 3
	var s := await _load(BATTLE)
	CONTEXT.commander_index = prev_cmd
	var s0: Dictionary = s._seats[0]
	_ok(s0.kit.id == CMDS.MIMIC, "测试对局以威洛普开局")
	var cards: Array = s.hand_cards()
	var active_idx: int = cards.find_custom(func(c): return c.get("id", "") == "manual_copy")
	_ok(active_idx >= 0, "回合开始即可见【复制手操】（不要求先有舰船）")
	var energy0: int = int(s._energy)
	s.play_hand_card(active_idx)
	await _wait(0.25)
	_ok(int(s._energy) == energy0 - 1, "点击【复制手操】先扣 1 星币（%d → %d）" % [energy0, int(s._energy)])
	_ok(s0.tactics.any(func(t): return t.id == "copy_ship"), "施放后获得未复制的【复制】牌")
	s._match._token(s0, "copy_ship")
	s._hand.append(s._match._fresh("punisher"))
	s._refresh_all()
	await get_tree().process_frame
	cards = s.hand_cards()
	var ship_idx: int = cards.find_custom(func(c): return c.get("id", "") == "punisher")
	s.play_hand_card(ship_idx)
	await _wait(0.3)
	var mirrors: Array = s._hand.filter(func(c): return c.get("_mirror_copy", false) and not c.get("_mirror_consumed", false))
	_ok(mirrors.size() == 2 and mirrors.all(func(c): return c.id == "punisher"), "手动上阵 punisher 后两张复制牌一起变成其复制形态（%d）" % mirrors.size())
	cards = s.hand_cards()
	var mirror_idx: int = cards.find_custom(func(c): return c.get("_mirror_copy", false) and not c.get("_mirror_consumed", false))
	s.play_hand_card(mirror_idx)
	await _wait(0.3)
	_ok(s._hand.filter(func(c): return c.get("_mirror_copy", false) and not c.get("_mirror_consumed", false)).is_empty(), "打出一张复制舰船后不再有未打出的复制形态")
	_ok(s0.tactics.filter(func(t): return t.id == "copy_ship").size() == 1, "打出一张复制后其余复制牌重置为未复制形态")


## ── 茶隼级入场：普通上阵 / 升级蝎尾怪后继续合流也必须发免费刷新 ─────────
func _step_kestrel_entry_rules() -> void:
	print("[kestrel] 茶隼级入场：普通上阵 / 升级蝎尾怪后继续合流")
	const MS = preload("res://scripts/starchess/sc_match_systems.gd")
	const KW = preload("res://scripts/starchess/sc_keyword_engine.gd")
	const CONTEXT = preload("res://scripts/starchess/sc_context.gd")
	var rng := RandomNumberGenerator.new()
	rng.seed = 20270102
	var ms = MS.new()
	var st: Dictionary = ms.new_seat(0, "")
	st.round = 1
	var unit: Dictionary = ms._fresh("kestrel")
	unit.cell = Vector2i(9, 5)
	st.units.append(unit)
	KW.on_deploy(st, 0, rng)
	_ok(int(st.free_rerolls) == 1, "茶隼级普通上阵触发入场：免费刷新 +1")
	unit.t2 = true
	unit.tech_upgraded = true
	unit.copies = 1
	unit._entry_settled = true
	var incoming: Dictionary = ms._fresh("kestrel")
	st.hand.append(incoming)
	var merged: bool = ms.deploy_from_hand(st, 0, Vector2i(9, 6), rng)
	KW.on_merge(st, 0, rng, incoming)
	_ok(merged and int(st.free_rerolls) == 3, "合流进蝎尾怪时按合流后的品阶补发 2 次免费刷新")
	# 真实战场链路：先打出蝎尾怪，再打茶隼级合流
	var prev: int = CONTEXT.commander_index
	CONTEXT.commander_index = 0
	var game := await _load(BATTLE)
	CONTEXT.commander_index = prev
	var t2: Dictionary = game._match._fresh("kestrel")
	t2.t2 = true
	t2.tech_upgraded = true
	t2.copies = 1
	t2.break_type = "T2"
	t2.elite = true
	game._hand.append(t2)
	game._refresh_all()
	await _wait(0.12)
	var cards: Array = game.hand_cards()
	var t2_idx: int = cards.find_custom(func(c): return is_same(c, t2))
	var before: int = int(game._free_rerolls)
	game.play_hand_card(t2_idx)
	await _wait(0.3)
	var after_t2: int = int(game._free_rerolls)
	_ok(after_t2 - before == 2, "直接打出蝎尾怪（T2）触发入场：免费刷新 +2")
	var base: Dictionary = game._match._fresh("kestrel")
	game._hand.append(base)
	game._refresh_all()
	await _wait(0.12)
	cards = game.hand_cards()
	var base_idx: int = cards.find_custom(func(c): return is_same(c, base))
	game.play_hand_card(base_idx)
	await _wait(0.3)
	_ok(int(game._free_rerolls) - after_t2 == 2, "蝎尾怪站场后再打茶隼级合流，按合流后品阶补发 2 次免费刷新")


## ── 其他T2船打普通型：入场 / 阵营监听 / 合流关键词在合流时都要触发 ─────────
func _step_t2_keyword_rules() -> void:
	print("[t2kw] 已升级舰船再打普通型：其他入场 / 矮脚鸡·启示 / 合流关键词")
	const MS = preload("res://scripts/starchess/sc_match_systems.gd")
	const KW = preload("res://scripts/starchess/sc_keyword_engine.gd")
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242

	# 刽子手（入场：自身及艾玛皇权+3）普通型合流进 T2
	var ms = MS.new()
	var s: Dictionary = ms.new_seat(0, "")
	s.round = 1
	var ex: Dictionary = ms._fresh("executioner")
	ex.cell = Vector2i(9, 5)
	ex.level = 10
	ex.t2 = true
	ex.tech_upgraded = true
	ex.copies = 1
	ex._entry_settled = true
	s.units.append(ex)
	var ex_in: Dictionary = ms._fresh("executioner")
	s.hand.append(ex_in)
	ms.deploy_from_hand(s, 0, Vector2i(9, 6), rng)
	var ex_mid := int(ex.level)
	KW.on_merge(s, 0, rng, ex_in)
	_ok(int(ex.level) - ex_mid == 6 and int(s.amarr_royalty) == 6,
			"刽子手普通型合流入T2：按合流后品阶给自身+6级与皇权+6")

	# 矮脚鸡 T2 在场：打出普通加达里牌合流入已有 T2，仍触发「加达里」等级监听
	var ms2 = MS.new()
	var s2: Dictionary = ms2.new_seat(0, "")
	s2.round = 1
	var b: Dictionary = ms2._fresh("bantam")
	b.cell = Vector2i(9, 0)
	b.t2 = true
	b.tech_upgraded = true
	b.copies = 1
	b._entry_settled = true
	s2.units.append(b)
	var kt: Dictionary = ms2._fresh("kestrel")
	kt.cell = Vector2i(9, 5)
	kt.t2 = true
	kt.tech_upgraded = true
	kt.copies = 1
	kt._entry_settled = true
	s2.units.append(kt)
	for nm in ["condor", "corax", "moa", "raven"]:
		var x: Dictionary = ms2._fresh(nm)
		x.cell = Vector2i(9, 1 + s2.units.size())
		s2.units.append(x)
	var kin: Dictionary = ms2._fresh("kestrel")
	s2.hand.append(kin)
	ms2.deploy_from_hand(s2, 0, Vector2i(9, 6), rng)
	var before: Array = []
	for u in s2.units:
		before.append(int(u.get("level", 1)))
	KW.on_merge(s2, 1, rng, kin)
	var boosted := 0
	var wrong := 0
	for i in s2.units.size():
		var diff := int(s2.units[i].get("level", 1)) - int(before[i])
		if diff == 2: boosted += 1
		elif diff != 0: wrong += 1
	_ok(boosted == 3 and wrong == 0 and int(s2.free_rerolls) == 2,
			"矮脚鸡T2监听：合流打出加达里牌仍令最低3艘+2（%d/3），同时茶隼按合流后品阶+2刷新" % boosted)

	# 启示级 T2 在场：打出普通艾玛牌合流仍触发皇权+6
	var ms3 = MS.new()
	var s3: Dictionary = ms3.new_seat(0, "")
	s3.round = 1
	var om: Dictionary = ms3._fresh("omen")
	om.cell = Vector2i(9, 0)
	om.t2 = true
	om.tech_upgraded = true
	om.copies = 1
	om._entry_settled = true
	s3.units.append(om)
	var et: Dictionary = ms3._fresh("executioner")
	et.cell = Vector2i(9, 5)
	et.t2 = true
	et.tech_upgraded = true
	et.copies = 1
	et._entry_settled = true
	s3.units.append(et)
	var ain: Dictionary = ms3._fresh("maller")
	s3.hand.append(ain)
	var roy0 := int(s3.amarr_royalty)
	ms3.deploy_from_hand(s3, 0, Vector2i(9, 6), rng)
	KW.on_merge(s3, 1, rng, ain)
	_ok(int(s3.amarr_royalty) - roy0 == 6, "启示级T2监听：合流打出艾玛牌仍令皇权+6")

	# 因卡萨斯「合流」关键词仍在合流时触发（合流的那艘额外+1级）
	var ms4 = MS.new()
	var s4: Dictionary = ms4.new_seat(0, "")
	s4.round = 1
	var inc4: Dictionary = ms4._fresh("incursus")
	inc4.cell = Vector2i(9, 0)
	s4.units.append(inc4)
	var kt4: Dictionary = ms4._fresh("kestrel")
	kt4.cell = Vector2i(9, 5)
	kt4.copies = 1
	kt4._entry_settled = true
	s4.units.append(kt4)
	var kin4: Dictionary = ms4._fresh("kestrel")
	s4.hand.append(kin4)
	ms4.deploy_from_hand(s4, 0, Vector2i(9, 6), rng)
	var kv_mid := int(kt4.get("level", 1))
	KW.on_merge(s4, 1, rng, kin4)
	_ok(int(kt4.get("level", 1)) - kv_mid == 1 and int(s4.free_rerolls) == 1,
			"因卡萨斯合流关键词仍生效（合流舰额外+1级），茶隼入场也生效")


## ── 阿尔格斯级：每次施法独立 10 秒倒计时，允许叠加 ───────────────────
func _step_algos_stacking_rules() -> void:
	print("[algos] 技能叠加：两次施法各自计时，旧无人机到期不关闭新无人机")
	const MS = preload("res://scripts/starchess/sc_match_systems.gd")
	const KW = preload("res://scripts/starchess/sc_keyword_engine.gd")
	const ADAPTER = preload("res://scripts/starchess/sc_ship_adapter.gd")
	const STATUS = preload("res://scripts/ui/eve_status_icons.gd")
	var rng := RandomNumberGenerator.new()
	rng.seed = 20270102
	var ms = MS.new()
	var own: Dictionary = ms.new_seat(0, "")
	var algos_card: Dictionary = ADAPTER.find_card("algos").duplicate(true)
	algos_card.cell = Vector2i(6, 1)
	algos_card["level"] = 1
	algos_card["temp_level"] = 0
	algos_card["equips"] = []
	own.units.append(algos_card)
	var ally_card: Dictionary = ADAPTER.find_card("moa").duplicate(true)
	ally_card.cell = Vector2i(6, 3)
	ally_card["level"] = 1
	ally_card["temp_level"] = 0
	ally_card["equips"] = []
	own.units.append(ally_card)
	var foe: Dictionary = ms.new_seat(1, "")
	var foe_card: Dictionary = ADAPTER.find_card("abaddon").duplicate(true)
	foe_card.cell = Vector2i(1, 1)
	foe_card["level"] = 1
	foe_card["temp_level"] = 0
	foe_card["equips"] = []
	foe.units.append(foe_card)
	var sim = EveBattleSimulator.new()
	sim.set_seed(20270102)
	ms.setup_combat(sim, own, foe, rng)
	KW.bind_combat_hooks(sim, {0: own, 1: foe})
	var status = STATUS.new()
	sim.skill_event.connect(status.on_skill)
	for sh in sim.ships:
		for layer in sh.hp.keys():
			sh.max_hp[layer] = 1000000.0
			sh.hp[layer] = 1000000.0
	var algos: EveShip = null
	for sh in sim.ships:
		if sh.team == 0 and sh.ship_key == &"algos":
			algos = sh
	if algos == null:
		_ok(false, "阿尔格斯级叠加测试：找到阿尔格斯级")
		return
	var first: Dictionary = {}
	var second: Dictionary = {}
	var first_start := -1.0
	var second_start := -1.0
	var first_end := -1.0
	var second_end := -1.0
	var max_active := 0
	var overlap_stacks := -1
	var after_first_stacks := -1
	for i in 7000:
		sim.step(0.01)
		var active_n: int = (1 if sim.skills.casts.has(algos.id) else 0) 			+ (sim.skills.extra_casts.get(algos.id, []) as Array).size()
		max_active = maxi(max_active, active_n)
		if int(algos.skill_casts) == 1 and second.is_empty():
			algos.skill_cap = algos.skill_cap_max
		if int(algos.skill_casts) >= 2 and second.is_empty():
			var extra: Array = sim.skills.extra_casts.get(algos.id, [])
			if not extra.is_empty():
				first = extra[0]
				second = sim.skills.casts[algos.id]
				first_start = float(first.start)
				second_start = float(second.start)
				overlap_stacks = int(status.active(algos, sim.elapsed).get("drone", {}).get("stacks", 0))
		if not second.is_empty():
			algos.skill_cap = 0.0
		if not first.is_empty() and first_end < 0.0 and not sim.skills._is_cast_live(first):
			first_end = sim.elapsed
			after_first_stacks = int(status.active(algos, sim.elapsed).get("drone", {}).get("stacks", 0))
			_ok(sim.skills._is_cast_live(second), "阿尔格斯级旧技能到期时，新技能仍保持活跃")
		if not second.is_empty() and second_end < 0.0 and not sim.skills._is_cast_live(second):
			second_end = sim.elapsed
			break
	var overlapped: bool = not first.is_empty() and not second.is_empty() and max_active == 2
	_ok(overlapped, "阿尔格斯级再次施放时允许叠加，同时存在 2 组无人机")
	_ok(overlapped and second_start > first_start and second_start < first_end,
		"阿尔格斯级第二次施法早于第一次技能结束（独立叠加而不是替换）")
	_ok(first_end > 0.0 and absf((first_end - first_start) - 10.155) < 0.06
		and int(first.cursor) == first.events.size(),
		"阿尔格斯级第一组无人机从自身施法起点计满约 10.155 秒后自然到期")
	_ok(second_end > 0.0 and absf((second_end - second_start) - 10.155) < 0.06
		and int(second.cursor) == second.events.size() and int(algos.skill_casts) == 2,
		"阿尔格斯级第二组无人机独立计满约 10.155 秒，第一组到期不会中断第二组")
	_ok(overlap_stacks == 2, "阿尔格斯级叠加期间状态图标显示 2 组无人机（实际 %d）" % overlap_stacks)
	_ok(after_first_stacks == 1, "第一组到期后状态图标保留第二组（实际 %d）" % after_first_stacks)


## ── 无人机本体损毁后继续存活：阿尔格斯/狂怒者/特里斯坦/检察官 ─────────
func _drone_case_sim(owner_id: String, owner_level: int = 1) -> Dictionary:
	const MS = preload("res://scripts/starchess/sc_match_systems.gd")
	const KW = preload("res://scripts/starchess/sc_keyword_engine.gd")
	const ADAPTER = preload("res://scripts/starchess/sc_ship_adapter.gd")
	var ms = MS.new()
	var own: Dictionary = ms.new_seat(0, "")
	for spec in [[owner_id, owner_level, Vector2i(6, 1)], ["moa", 1, Vector2i(6, 3)]]:
		var card: Dictionary = ADAPTER.find_card(spec[0]).duplicate(true)
		card["cell"] = spec[2]
		card["level"] = spec[1]
		card["temp_level"] = 0
		card["equips"] = []
		own.units.append(card)
	var foe: Dictionary = ms.new_seat(1, "")
	var enemy_card: Dictionary = ADAPTER.find_card("abaddon").duplicate(true)
	enemy_card["cell"] = Vector2i(1, 1)
	enemy_card["level"] = 1
	enemy_card["temp_level"] = 0
	enemy_card["equips"] = []
	foe.units.append(enemy_card)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20270102
	var sim = EveBattleSimulator.new()
	sim.set_seed(20270102)
	ms.setup_combat(sim, own, foe, rng)
	KW.bind_combat_hooks(sim, {0: own, 1: foe})
	var owner: EveShip = null
	var ally: EveShip = null
	var enemy: EveShip = null
	var owner_hp0 := 0.0
	var owner_armor0 := 0.0
	var owner_hull0 := 0.0
	var cell := EveShipDatabase.CELL_METERS
	var oi := 0
	for sh in sim.ships:
		if sh.team == 0 and sh.ship_key == StringName(owner_id) and owner == null:
			owner_hp0 = sh.total_max_hp()
			owner_armor0 = sh.max_hp.armor
			owner_hull0 = sh.max_hp.hull
		for layer in sh.hp.keys():
			sh.max_hp[layer] = 1000000.0
			sh.hp[layer] = 1000000.0
		if sh.team == 0:
			var pos := Vector3((-0.6 + 1.2 * oi) * cell, 0, cell * 1.1)
			oi += 1
			sh.body.position = pos
			sh.body.previous_position = pos
			sim._stations[sh.id] = pos
			if owner == null and sh.ship_key == StringName(owner_id): owner = sh
			elif ally == null: ally = sh
		else:
			enemy = sh
			sh.body.position = Vector3(0, 0, -cell * 1.1)
			sh.body.previous_position = sh.body.position
			sim._stations[sh.id] = sh.body.position
			sh.weapon_damage = 0.0
			sh.skill_cap_max = 0.0
			sh.skill_cap = 0.0
	if ally != null:
		ally.weapon_damage = 0.0
		ally.weapon_cycle = 9999.0
		ally.skill_cap_max = 0.0
		ally.skill_cap = 0.0
	return {"sim": sim, "ms": ms, "owner": owner, "ally": ally, "enemy": enemy, "owner_hp0": owner_hp0,
		"owner_armor0": owner_armor0, "owner_hull0": owner_hull0}


func _drone_case_cast(bag: Dictionary) -> void:
	var sim = bag.sim
	var owner: EveShip = bag.owner
	for i in 800:
		if owner.skill_casts > 0: return
		owner.skill_cap = owner.skill_cap_max
		sim.step(0.01)


func _drone_case_kill(sim, victim: EveShip, killer: EveShip) -> bool:
	for layer in victim.hp.keys(): victim.hp[layer] = 1.0
	sim.skills._hit(sim.skills._proc(killer), victim, 1e9, "impact", false)
	return not victim.alive


func _drone_case_boost(unit: EveShip) -> void:
	for layer in unit.hp.keys():
		unit.max_hp[layer] = 1000000.0
		unit.hp[layer] = 1000000.0


func _step_drone_death_rules() -> void:
	print("[drone] 无人机本体损毁后继续存活，直到自身倒计时结束或被击毁")
	# 阿尔格斯级：技能事件在主人死后按原倒计时继续治疗/攻击。
	var b: Dictionary = _drone_case_sim("algos", 1)
	var sim = b.sim
	var owner: EveShip = b.owner
	var enemy: EveShip = b.enemy
	_drone_case_cast(b)
	var cast_a: Dictionary = sim.skills.casts.get(owner.id, {})
	var start_a := float(cast_a.start)
	var damage_a0: float = enemy.damage_taken
	var killed_a := _drone_case_kill(sim, owner, enemy)
	_ok(killed_a and not owner.alive and sim.skills._is_cast_live(cast_a),
		"阿尔格斯级本体损毁后，已派出的无人机技能不取消且独立计时")
	owner.skill_cap = 0.0
	for i in 120:
		owner.skill_cap = 0.0
		sim.step(0.01)
	_ok(sim.skills._is_cast_live(cast_a) and int(cast_a.cursor) > 0,
		"阿尔格斯级本体损毁 1.2 秒后无人机仍在计时并继续结算事件")
	var end_a := -1.0
	for i in 1200:
		owner.skill_cap = 0.0
		sim.step(0.01)
		if not sim.skills._is_cast_live(cast_a):
			end_a = sim.elapsed
			break
	_ok(end_a > 0.0 and absf((end_a - start_a) - 10.155) < 0.08
		and int(cast_a.cursor) == cast_a.events.size() and enemy.damage_taken > damage_a0,
		"阿尔格斯级无人机按自身剩余 10 秒走完倒计时并继续造成伤害")

	# 狂怒者级：已发出的无人机在主人死后完成剩余齐射轮次。
	b = _drone_case_sim("vexor", 1)
	sim = b.sim
	owner = b.owner
	enemy = b.enemy
	_drone_case_cast(b)
	var cast_v: Dictionary = sim.skills.casts.get(owner.id, {})
	var damage_v0: float = enemy.damage_taken
	var killed_v := _drone_case_kill(sim, owner, enemy)
	owner.skill_cap = 0.0
	for i in 350:
		owner.skill_cap = 0.0
		sim.step(0.01)
	_ok(killed_v and not sim.skills._is_cast_live(cast_v) and int(cast_v.cursor) == cast_v.events.size()
		and enemy.damage_taken > damage_v0,
		"狂怒者级本体损毁后，已发射的无人机继续完成 3 轮齐射并自行结束")

	# 特里斯坦级：护卫无人机不被主人死亡清理，按自己的 20 秒到期。
	b = _drone_case_sim("tristan", 1)
	sim = b.sim
	owner = b.owner
	enemy = b.enemy
	_drone_case_cast(b)
	var guard_list: Array = owner.skill_memory.get("guard_units", [])
	if guard_list.is_empty():
		_ok(false, "特里斯坦级本体损毁后无人机仍存活到 20 秒倒计时结束（未生成无人机）")
	else:
		var drone_t: EveShip = guard_list[0]
		_drone_case_boost(drone_t)
		var exp_t := float(drone_t.skill_memory.get("expires", -1.0))
		var killed_t := _drone_case_kill(sim, owner, enemy)
		_ok(killed_t and drone_t.alive and exp_t - sim.elapsed > 19.5,
			"特里斯坦级本体损毁后，无人机仍存活并保留自身 20 秒倒计时")
		owner.skill_cap = 0.0
		for i in 100:
			owner.skill_cap = 0.0
			sim.step(0.01)
		_ok(drone_t.alive, "特里斯坦级本体损毁 1 秒后无人机仍存活")
		for i in 2300:
			if sim.elapsed >= exp_t + 0.1: break
			owner.skill_cap = 0.0
			sim.step(0.01)
		_ok(not drone_t.alive and sim.elapsed >= exp_t,
			"特里斯坦级无人机靠自身倒计时归零消失，不是随本体死亡被清除")

	# 检察官级：机翼无人机在本体死后继续攻击，全部被击毁后才结束技能。
	b = _drone_case_sim("inquisitor", 10)
	sim = b.sim
	owner = b.owner
	enemy = b.enemy
	_drone_case_cast(b)
	var cast_i: Dictionary = sim.skills.casts.get(owner.id, {})
	var wing: Array = owner.skill_memory.get("wing", [])
	if wing.is_empty():
		_ok(false, "检察官级本体损毁后机翼无人机仍存活并继续攻击（未生成无人机）")
	else:
		for entry: Dictionary in wing: _drone_case_boost(entry.unit)
		var unit_i: EveShip = wing[0].unit
		var shots_i0 := int(cast_i.get("shots", 0))
		var killed_i := _drone_case_kill(sim, owner, enemy)
		_ok(killed_i and unit_i.alive and sim.skills._is_cast_live(cast_i),
			"检察官级本体损毁后，机翼无人机仍存活且技能不中断")
		owner.skill_cap = 0.0
		for i in 100:
			owner.skill_cap = 0.0
			sim.step(0.01)
		_ok(unit_i.alive and int(cast_i.get("shots", 0)) > shots_i0,
			"检察官级本体损毁 1 秒后机翼无人机仍在攻击")
		for entry: Dictionary in wing:
			if entry.unit.alive: _drone_case_kill(sim, entry.unit, enemy)
		owner.skill_cap = 0.0
		for i in 5: sim.step(0.01)
		_ok(not sim.skills._is_cast_live(cast_i),
			"检察官级机翼无人机全部被击毁后，孤儿技能才结束")

## ── 检察官级 / 米莱狄机械仆从：面板、伤害公式、攻速与 Lv40 重放 ─────────
func _step_inquisitor_design_rules() -> void:
	print("[inquisitor] 无人机继承 100% 对甲伤害；每击 30+20%/50% 甲伤；Lv40 额外 200% 甲伤装甲、满编改为回满生命")
	const HP_RATIO := 455.0 / 1080.0
	# Lv1：1 架实体仆从，每击 30 + 20% 对甲伤害；不再使用无敌的虚拟无人机。
	var b: Dictionary = _drone_case_sim("inquisitor", 1)
	var sim = b.sim
	var owner: EveShip = b.owner
	_drone_case_cast(b)
	var c: Dictionary = sim.skills.casts.get(owner.id, {})
	var wing1: Array = owner.skill_memory.get("wing", [])
	_ok(wing1.size() == 1 and not owner.skill_memory.has("drone"),
		"检察官级基础等级召唤 1 架可被击毁的实体无人机（不再使用虚拟无人机）")
	if not wing1.is_empty():
		var d1: EveShip = wing1[0].unit
		var dmg1: float = float(c.rule.get("servant_damage", 0.0))
		var expected1: float = sim.skills._power(owner, true) * .2 + float(c.rule.get("flat", 0.0))
		_ok(absf(dmg1 - .2) < 0.001 and absf(float(c.rule.get("flat", 0.0)) - 30.0) < 0.001
			and absf(sim.skills._servant_total_attack(c, d1) - sim.skills._power(owner, true)) < 0.01
			and absf(sim.skills._servant_total_attack(c, d1) * dmg1 + float(c.rule.get("flat", 0.0)) - expected1) < 0.01,
			"检察官级基础每击 = 30固伤 + 20%对甲伤害（继承自身100%对甲伤害）")
		_ok(absf(d1.total_max_hp() - float(b.owner_hp0) * HP_RATIO) < 0.02,
			"检察官级仆从基础生命约为本体 42.1%%（%.1f / %.1f）" % [d1.total_max_hp(), float(b.owner_hp0)])
	# Lv10：2 架，50% 伤害，攻速按 0.6→1.0 的比例；满编重放 60% 加速 5 秒。
	b = _drone_case_sim("inquisitor", 10)
	sim = b.sim
	owner = b.owner
	_drone_case_cast(b)
	c = sim.skills.casts.get(owner.id, {})
	var wing10: Array = owner.skill_memory.get("wing", [])
	_ok(wing10.size() == 2, "检察官级 Lv10 每次召唤 2 架无人机")
	if wing10.size() == 2:
		var d10: EveShip = wing10[0].unit
		var ratio10: float = float(c.rule.get("servant_damage", 0.0))
		var expected10: float = sim.skills._power(owner, true) * .5 + float(c.rule.get("flat", 0.0))
		_ok(absf(ratio10 - .5) < 0.001 and absf(sim.skills._servant_total_attack(c, d10) * ratio10 + float(c.rule.get("flat", 0.0)) - expected10) < 0.01,
			"检察官级 Lv10 每击 = 30固伤 + 50%对甲伤害")
		_ok(absf(d10.weapon_cycle - owner.weapon_cycle * .6) < 0.02 and d10.weapon_cycle < owner.weapon_cycle,
			"检察官级仆从攻速按 0.6→1.0 比例（%.2f 秒/击）" % d10.weapon_cycle)
		_ok(d10.total_max_hp() < float(b.owner_hp0) * .6,
			"检察官级 Lv10 仆从血量远低于本体（%.1f < %.1f）" % [d10.total_max_hp(), float(b.owner_hp0) * .6])
		for i in 300:
			owner.skill_cap = owner.skill_cap_max
			sim.step(0.01)
			if owner.skill_casts >= 2: break
		var wing_after10: Array = owner.skill_memory.get("wing", [])
		_ok(owner.skill_casts >= 2 and wing_after10.size() == 2 and float(wing_after10[0].boost) > sim.elapsed,
			"检察官级满编后再次施放：不新增仆从，改为 60% 攻速提升 5 秒")
	# Lv40：额外装甲 = 200% 对甲伤害（加在装甲层）；满编重放改为回满生命，不再加攻速。
	b = _drone_case_sim("inquisitor", 40)
	sim = b.sim
	owner = b.owner
	_drone_case_cast(b)
	c = sim.skills.casts.get(owner.id, {})
	var wing40: Array = owner.skill_memory.get("wing", [])
	if wing40.is_empty():
		_ok(false, "检察官级 Lv40 生成无人机")
	else:
		var d40: EveShip = wing40[0].unit
		var base_armor40: float = float(b.owner_armor0) * HP_RATIO
		var expected_extra40: float = 2.0 * sim.skills._power(owner, true)
		_ok(absf((d40.max_hp.armor - base_armor40) - expected_extra40) < 0.05
			and absf(d40.hp.armor - d40.max_hp.armor) < 0.05
			and absf(d40.max_hp.hull - float(b.owner_hull0) * HP_RATIO) < 0.05,
			"检察官级 Lv40 额外装甲 = 200%%对甲伤害并加在装甲层（%.1f）" % expected_extra40)
		for layer in d40.hp.keys(): d40.hp[layer] = d40.max_hp[layer] * 0.5
		for i in 300:
			owner.skill_cap = owner.skill_cap_max
			sim.step(0.01)
			if owner.skill_casts >= 2: break
		var healed := true
		for layer in d40.hp.keys():
			if absf(d40.hp[layer] - d40.max_hp[layer]) > 0.01: healed = false
		_ok(owner.skill_casts >= 2 and healed and float(wing40[0].boost) <= sim.elapsed,
			"检察官级 Lv40 满编重放改为恢复全部生命（不再加攻速）")

## ── 阿尔格斯级：Lv10 连发3次 / Lv40 连发5次，一次电容，延长可累计 ─────────
func _step_algos_multicast_rules() -> void:
	print("[algos] 连续发动：Lv10=3次 / Lv40=5次；优先派驻空闲友军，全员已有无人机后累计延长最早的一架")
	const STATUS = preload("res://scripts/ui/eve_status_icons.gd")
	for spec in [[10, 3, 15155.0], [40, 5, 25155.0]]:
		var level: int = spec[0]
		var expected_casts: int = spec[1]
		var expected_until_ms: float = spec[2]
		var b: Dictionary = _drone_case_sim("algos", level)
		var sim = b.sim
		var owner: EveShip = b.owner
		var starts: Array = []
		var listener := func(e: Dictionary) -> void:
			if int(e.get("source_id", -1)) == owner.id and e.get("kind", "") == "start":
				starts.append(e)
		sim.skill_event.connect(listener)
		var status = STATUS.new()
		sim.skill_event.connect(status.on_skill)
		_drone_case_cast(b)
		var max_status_duration := 0.0
		for cast_entry: Dictionary in status.casts.get(owner.id, {}).values():
			max_status_duration = maxf(max_status_duration, float(cast_entry.get("duration", 0.0)))
		_ok(absf(max_status_duration - expected_until_ms / 1000.0) < 0.02,
			"阿尔格斯级 Lv%d 状态图标的无人机倒计时同步延长到 %.2fs（实际 %.2f）" % [level, expected_until_ms / 1000.0, max_status_duration])
		var cast_count: int = int(sim.skills._rule(owner).get("cast_count", 1))
		var primary: Dictionary = sim.skills.casts.get(owner.id, {})
		var extras: Array = sim.skills.extra_casts.get(owner.id, [])
		_ok(cast_count == expected_casts and int(owner.skill_casts) == expected_casts and starts.size() == expected_casts,
			"阿尔格斯级 Lv%d 一次触发连续发动 %d 次独立施法（实际 cast_count=%d skill_casts=%d starts=%d）" % [level, expected_casts, cast_count, owner.skill_casts, starts.size()])
		_ok(absf(owner.skill_cap) < 0.01,
			"阿尔格斯级 Lv%d 连续 %d 次施法只消耗一次电容（剩余 %.2f）" % [level, expected_casts, owner.skill_cap])
		var extended: Dictionary = extras[0] if not extras.is_empty() else {}
		_ok(not extended.is_empty() and not primary.is_empty() and extras.size() == 1,
			"阿尔格斯级 Lv%d 两次施法覆盖 2 名友军（%d 个额外施法记录）" % [level, extras.size()])
		if not extended.is_empty():
			_ok(absf(float(extended.get("until", 0.0)) - expected_until_ms) < 1.0,
				"阿尔格斯级 Lv%d 多余次数累计延长最早无人机至 %.0fms（实际 %.0fms）" % [level, expected_until_ms, float(extended.until)])
		var start_t: float = float(primary.get("start", sim.elapsed))
		var live_after_10 := 0
		for i in 1100:
			owner.skill_cap = 0.0
			sim.step(0.01)
		live_after_10 = (1 if sim.skills.casts.has(owner.id) else 0) + (sim.skills.extra_casts.get(owner.id, []) as Array).size()
		_ok(live_after_10 == 1,
			"阿尔格斯级 Lv%d 普通无人机约10秒到期后，被累计延长的那一架仍存活（剩余 %d 组）" % [level, live_after_10])
		var end_t := -1.0
		for i in 2600:
			owner.skill_cap = 0.0
			sim.step(0.01)
			var live_n: int = (1 if sim.skills.casts.has(owner.id) else 0) + (sim.skills.extra_casts.get(owner.id, []) as Array).size()
			if live_n == 0:
				end_t = sim.elapsed
				break
		_ok(end_t > 0.0 and absf((end_t - start_t) - expected_until_ms / 1000.0) < 0.08,
			"阿尔格斯级 Lv%d 延长后的无人机独立走到自身累计后的终点（%.2fs）" % [level, end_t - start_t])
		sim.skill_event.disconnect(listener)


## ── 狂怒者级：Lv100 一次触发连续释放两次技能（每次3架×3轮，第二段+10%） ──
func _step_vexor_drone_rules() -> void:
	print("[vexor] 狂怒者级 Lv100：连续释放2次技能（每次3架×3轮=9发，第二段吃+10%成长）")
	# Lv40：仍为单次释放、3架无人机、9发。
	var b40: Dictionary = _drone_case_sim("vexor", 40)
	var sim40 = b40.sim
	var owner40: EveShip = b40.owner
	var shots40: Array = []
	var listen40 := func(e: Dictionary) -> void:
		if int(e.get("source_id", -1)) == owner40.id and e.get("kind", "") == "shot":
			shots40.append(e)
	sim40.skill_event.connect(listen40)
	_drone_case_cast(b40)
	var c40: Dictionary = sim40.skills.casts.get(owner40.id, {})
	owner40.skill_cap = 0.0
	for i in 500:
		owner40.skill_cap = 0.0
		sim40.step(0.01)
	_ok(int(c40.get("targets", []).size()) == 3 and shots40.size() == 9 and owner40.skill_casts == 1,
		"狂怒者级 Lv40 仍是 1 次技能、每次 3 架 × 3 轮 = 9 发")
	sim40.skill_event.disconnect(listen40)
	# Lv100：一次触发连续释放2次；每次3架×3轮，共18发；第二次吃10%成长。
	var b: Dictionary = _drone_case_sim("vexor", 100)
	var sim = b.sim
	var owner: EveShip = b.owner
	var starts: Array = []
	var shots: Array = []
	var impacts := {}
	var listener := func(e: Dictionary) -> void:
		if int(e.get("source_id", -1)) != owner.id: return
		if e.get("kind", "") == "start": starts.append(e)
		elif e.get("kind", "") == "shot": shots.append(e)
		elif e.get("kind", "") == "impact":
			var ser := int(e.get("serial", 0))
			if not impacts.has(ser): impacts[ser] = []
			impacts[ser].append(float(e.get("amount", 0.0)))
	sim.skill_event.connect(listener)
	_drone_case_cast(b)
	var primary: Dictionary = sim.skills.casts.get(owner.id, {})
	var extras: Array = sim.skills.extra_casts.get(owner.id, [])
	var cast_count: int = int(sim.skills._rule(owner).get("cast_count", 1))
	_ok(cast_count == 2 and int(owner.skill_casts) == 2 and starts.size() == 2 and extras.size() == 1,
		"狂怒者级 Lv100 一次触发连续释放 2 次独立技能（cast_count=%d skill_casts=%d starts=%d）" % [cast_count, owner.skill_casts, starts.size()])
	_ok(absf(owner.skill_cap) < 0.01,
		"狂怒者级 Lv100 连续 2 次技能只消耗一次电容（剩余 %.2f）" % owner.skill_cap)
	_ok(int(primary.get("targets", []).size()) == 3 and not extras.is_empty() and int(extras[0].get("targets", []).size()) == 3,
		"狂怒者级 Lv100 每次技能仍是 3 架无人机（不再一次出 5 架）")
	var first_serial := int(extras[0].get("serial", 0)) if not extras.is_empty() else -1
	var second_serial := int(primary.get("serial", 0))
	owner.skill_cap = 0.0
	for i in 500:
		owner.skill_cap = 0.0
		sim.step(0.01)
	var drone_ids := {}
	for sh in shots: drone_ids[int(sh.get("drone", -1))] = true
	_ok(shots.size() == 18 and drone_ids.size() == 3,
		"狂怒者级 Lv100 两次独立施法共发射 18 发（3 架 × 3 轮 × 2 次，实际 %d 发 / %d 个无人机位）" % [shots.size(), drone_ids.size()])
	var avg1 := 0.0
	var avg2 := 0.0
	var n1: Array = impacts.get(first_serial, [])
	var n2: Array = impacts.get(second_serial, [])
	for a in n1: avg1 += float(a)
	if not n1.is_empty(): avg1 /= float(n1.size())
	for a in n2: avg2 += float(a)
	if not n2.is_empty(): avg2 /= float(n2.size())
	_ok(n1.size() == 9 and n2.size() == 9 and avg1 > 0.0 and absf(avg2 / avg1 - 1.1) < 0.01,
		"狂怒者级 Lv100 第二次施法吃 +10%% 成长（首段均值 %.2f → 次段均值 %.2f）" % [avg1, avg2])
	sim.skill_event.disconnect(listener)


## ── 未上场 AI 互战：不再只有玩家单方面掉血 ──────────────────────────────
func _step_ai_duels() -> void:
	print("[ai] 未上场 AI 两两结算 / 淘汰")
	var s := await _load(BATTLE)
	var idle: Array[int] = []
	for i in range(1, s._life.size()):
		if i != int(s.opponent) and int(s._life[i]) > 0:
			idle.append(i)
	_ok(idle.size() == 4, "初始 5 个 AI 中 4 个未与玩家交手（实际 %d）" % idle.size())
	var before: Array = s._life.duplicate()
	var opp_before: int = int(s._life[s.opponent])
	s._settle_idle_ai_battles()
	var dropped: int = 0
	for i in idle:
		if int(s._life[i]) < int(before[i]):
			dropped += 1
	_ok(dropped == 2, "两个 AI 对局各自造成一次掉血（%d 个 AI 掉血）" % dropped)
	_ok(int(s._life[0]) == int(before[0]) and int(s._life[s.opponent]) == opp_before,
			"AI 互战不影响玩家与当前对手血量")
	var after: Array = s._life.duplicate()
	s._settle_idle_ai_battles()
	_ok(s._life == after, "同一回合重复调用不会二次扣血")
	for i in idle:
		s._life[i] = 1
		s._seats[i].hp = 1
	s._idle_ai_settled_round = 0
	s._settle_idle_ai_battles()
	var eliminated: int = 0
	for i in idle:
		if int(s._life[i]) <= 0 and bool(s._seats[i].get("eliminated", false)):
			eliminated += 1
	_ok(eliminated >= 1, "AI 互战可将低血 AI 淘汰（本次淘汰 %d 个）" % eliminated)

func _step_commanders() -> void:
	print("[8] 指挥官表：4 条 / 字段齐全 / 不依赖 data/")
	const CMD := preload("res://scripts/starchess/sc_commanders.gd")
	var rows: Array = CMD.all()
	_ok(rows.size() == 4, "指挥官 4 条（实际 %d）" % rows.size())
	_ok(CMD.validate().is_empty(), "指挥官表自检通过（%s）" % str(CMD.validate()))
	# ★ 锁死坑：这张表必须**不在** data/ 下
	var path := String((CMD as Script).resource_path)
	_ok(not path.contains("/data/"), "指挥官表不在 data/ 下（%s）" % path)
	# 拿到的必须是副本，改它不能污染源表
	if not rows.is_empty():
		(rows[0] as Dictionary)["name"] = "被改过"
		_ok(str((CMD.all()[0] as Dictionary).get("name", "")) != "被改过",
				"all() 返回副本，不会污染源表")
