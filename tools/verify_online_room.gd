extends Node
## 联机房间与「首回合倒计时内重选指挥官」验收（无头）。
## 钉住：
##   1) 联机首回合 PREP 且倒计时 >0 时可打开重选面板；
##   2) 面板打开时倒计时继续走（不暂停）；
##   3) 选定新指挥官后本地席位/指挥官 HUD/待上行阵容立即更新，旧指挥官卡与母巢卡被清理；
##   4) 倒计时归零或进入战斗/后续回合后锁定，不能再换；
##   5) 房主看到「解散房间」按钮、访客看不到；设置返回主菜单已接联机离开拦截。

const CONTEXT := preload("res://scripts/starchess/sc_context.gd")
const BATTLE_SCENE := preload("res://scenes/starchess/sc_battle.tscn")
const KITS := preload("res://scripts/starchess/sc_commander_kits.gd")

var _pass := 0
var _fail := 0


func _ok(cond: bool, what: String) -> void:
	if cond:
		_pass += 1
		print("PASS  " + what)
	else:
		_fail += 1
		print("FAIL  " + what)


func _seats(phase: String = "PREP") -> Array:
	var out: Array = []
	for i in 6:
		out.append({"slot": i, "display_id": ("玩家%d" % i if i > 0 else "我"), "is_ai": i > 0,
			"hp": 60, "alive": true, "round": 1, "phase": phase, "rank": null, "rank_locked": false,
			"settle_hp": null, "forfeited": false})
	return out


func _prep_state(rem_ms: int = 30000) -> Dictionary:
	return {
		"ok": true, "v": 1, "ended": false, "seats": _seats("PREP"),
		"me": {"slot": 0, "phase": "PREP", "round": 1, "hp": 60, "alive": true, "rank": null,
			"rank_locked": false, "wait_stage": 0,
			"table": {"id": "T1", "round": 1, "phase": "PREP", "is_mirror": false, "mirror_target": null,
				"opponent_slot": 1, "opponent_name": "电脑1", "opponent_is_ai": true, "team0_slot": 0,
				"seed": 4242, "prep_remaining_ms": rem_ms, "battle_remaining_ms": 0, "opp_fleet": null, "result": null}},
		"auction": null,
	}


func _boot_host() -> Node:
	CONTEXT.reset()
	CONTEXT.online_mode = true
	CONTEXT.online_role = "host"
	CONTEXT.online_slot = 0
	CONTEXT.online_room_code = "ROOMFIX1"
	CONTEXT.online_room_mode = "casual"
	CONTEXT.online_ai_fill = true
	CONTEXT.online_members = [{"user_id": "u1"}]
	CONTEXT.online_user_id = "u1"
	CONTEXT.account_token = "dummy"
	var s: Node = BATTLE_SCENE.instantiate()
	add_child(s)
	await get_tree().create_timer(0.6).timeout
	if s._online_client != null:
		s._online_client.stop()
	return s


func _ready() -> void:
	OS.set_environment("STAR_CHESS_API_BASE", "http://127.0.0.1:1/design/api/game")
	var scene := await _boot_host()
	scene._online_on_state(_prep_state(30000))
	await get_tree().process_frame
	scene._update_online_room_controls(0.0)
	_ok(str(scene._online_phase) == "PREP" and float(scene.time_left) > 29.0, "进入首回合 PREP，倒计时约 30 秒")
	_ok(scene._online_can_reselect_commander(), "首回合倒计时内允许重选指挥官")
	_ok(scene._online_cmdr_btn != null and scene._online_cmdr_btn.visible, "「重选指挥官」按钮可见")
	_ok(scene._online_dissolve_btn != null and scene._online_dissolve_btn.visible, "房主可见「解散房间」按钮")
	_ok(scene._settings.exit_intercept.is_valid(), "设置菜单已挂接联机离场拦截")

	var roster: Array = KITS.playable_commanders()
	var start_idx: int = int(scene._seats[0].get("commander_index", -1))
	_ok(start_idx >= 0 and start_idx < roster.size(), "开局已有默认指挥官")
	scene._online_cmdr_btn.pressed.emit()
	await get_tree().process_frame
	_ok(scene._online_cmdr_layer != null and scene._online_cmdr_layer.visible, "点击按钮打开重选面板")
	_ok(scene._online_cmdr_panel != null and scene._online_cmdr_panel.find_children("PickCommander*", "Button", true, false).size() == roster.size(), "面板列出全部可选指挥官")

	# 面板开着时倒计时继续走（不暂停树、不冻结）。
	var before: float = float(scene.time_left)
	scene._process(0.5)
	await get_tree().process_frame
	_ok(float(scene.time_left) < before - 0.35 and scene._online_cmdr_layer.visible, "选择面板打开时倒计时继续走")

	# 换到另一个指挥官。
	var target_idx: int = (start_idx + 1) % roster.size()
	var target_id: String = str(roster[target_idx].id)
	var old_id: String = str(roster[start_idx].id)
	scene._on_online_pick_commander(target_idx)
	await get_tree().process_frame
	_ok(int(scene._seats[0].get("commander_index", -1)) == target_idx, "席位 commander_index 更新为新的指挥官")
	_ok(str((scene._seats[0].get("commander", {}) as Dictionary).get("id", "")) == target_id, "席位 commander 字典更新")
	_ok(str((scene._seats[0].get("kit", {}) as Dictionary).get("id", "")) == target_id, "席位 kit 已换成新指挥官")
	_ok(str(scene.commanders[0].get("id", "")) == target_id, "本地 commanders[0] 已更新")
	_ok(not scene._online_cmdr_layer.visible, "选完后选择面板关闭")
	var keeper_cards := 0
	for card in scene._seats[0].tactics:
		if typeof(card) == TYPE_DICTIONARY and (card as Dictionary).has("commander_id") and str((card as Dictionary).get("commander_id", "")) == old_id:
			keeper_cards += 1
	_ok(keeper_cards == 0, "旧指挥官的指挥官牌已从手牌/策略区清除")
	if old_id == KITS.MOTHERHIVE and target_id != KITS.MOTHERHIVE:
		var hive_left := 0
		for u in scene._hand:
			if typeof(u) == TYPE_DICTIONARY and scene._match.is_motherhive(u as Dictionary):
				hive_left += 1
		_ok(hive_left == 0, "换下母巢指挥官后母巢卡已移除")
	_ok(float(scene.time_left) < 30.0 and float(scene.time_left) > 0.0, "换指挥官不重置倒计时")
	_ok(scene._online_can_reselect_commander() and scene._online_cmdr_btn.visible, "换完后倒计时结束前仍可再次重选")
	var snap: Dictionary = scene._online_fleet_snapshot()
	_ok(str((snap.get("commander", {}) as Dictionary).get("id", "")) == target_id, "待上行阵容快照携带新指挥官")
	var queued_cmd := ""
	for a in scene._online_client._actions:
		if typeof(a) == TYPE_DICTIONARY and str((a as Dictionary).get("kind", "")) == "fleet":
			var body: Dictionary = (a as Dictionary).get("body", {}) as Dictionary
			queued_cmd = str(((body.get("fleet", {}) as Dictionary).get("commander", {}) as Dictionary).get("id", ""))
	_ok(queued_cmd == target_id, "换指挥官后立即向服务器排队上行新阵容快照")

	# 访客看不到房主专用的解散按钮。
	scene._online_role = "guest"
	scene._update_online_room_controls(0.0)
	_ok(not scene._online_dissolve_btn.visible, "非房主看不到「解散房间」按钮")
	scene._online_role = "host"
	scene._update_online_room_controls(0.0)

	# 倒计时归零 → 锁定，按钮隐藏，强行调用也不能再换。
	scene._online_prep_timer_end()
	scene._update_online_room_controls(0.0)
	_ok(not scene._online_can_reselect_commander(), "倒计时结束后锁定重选")
	_ok(not scene._online_cmdr_btn.visible, "锁定后「重选指挥官」按钮隐藏")
	scene._online_cmdr_layer.visible = true
	scene._on_online_pick_commander((target_idx + 1) % roster.size())
	_ok(int(scene._seats[0].get("commander_index", -1)) == target_idx, "锁定后即使调用也不能换指挥官")
	scene._online_cmdr_layer.visible = false

	# 进入下一回合（即使倒计时仍显示 >0）同样不能再换。
	scene._online_prep_timeout_sent = false
	scene._round = 2
	scene._online_phase = "PREP"
	scene.time_left = 10.0
	_ok(not scene._online_can_reselect_commander(), "第 2 回合后不再允许重选指挥官")
	scene._round = 1

	scene.queue_free()
	await get_tree().process_frame
	print("═══ ONLINE_ROOM RESULT passed=%d failed=%d ═══" % [_pass, _fail])
	get_tree().quit(0 if _fail == 0 else 1)
