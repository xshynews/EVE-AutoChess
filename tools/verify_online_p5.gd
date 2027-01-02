extends Node
## 联机 P5 无头验收：淘汰名次面板（暂定→锁定）、继续观战、终局权威名次摘要、断线重连补回合/拍卖预发。
## 跑法：godot --headless --path . res://tools/verify_online_p5.tscn

const CONTEXT := preload("res://scripts/starchess/sc_context.gd")
const BATTLE_SCENE := preload("res://scenes/starchess/sc_battle.tscn")

var _pass := 0
var _fail := 0


func _ok(cond: bool, what: String) -> void:
	if cond:
		_pass += 1
		print("PASS  " + what)
	else:
		_fail += 1
		print("FAIL  " + what)


func _make_seats(me_phase: String, alive: Array, ranks: Array, locked: bool, phases: Array = []) -> Array:
	var out: Array = []
	for i in 6:
		out.append({
			"slot": i, "display_id": ("玩家%d" % i), "is_ai": i > 0,
			"hp": (60 - i * 10) if bool(alive[i]) else 0, "alive": bool(alive[i]),
			"round": 3, "phase": (me_phase if i == 0 else (str(phases[i]) if i < phases.size() else ("QUEUE" if bool(alive[i]) else "ELIMINATED"))),
			"rank": ranks[i], "rank_locked": locked, "settle_hp": (null if bool(alive[i]) else -3), "forfeited": false,
		})
	return out


func _elim_state(me_rank: int, locked: bool, alive: Array, ranks: Array, phases: Array = []) -> Dictionary:
	return {
		"ok": true, "v": 9, "ended": false, "seats": _make_seats("ELIMINATED", alive, ranks, locked, phases),
		"me": {"slot": 0, "phase": "ELIMINATED", "round": 3, "hp": 0, "alive": false,
			"rank": me_rank, "rank_locked": locked, "wait_stage": 0, "table": null},
		"auction": null,
	}


func _boot() -> Node:
	var s: Node = BATTLE_SCENE.instantiate()
	add_child(s)
	await get_tree().create_timer(0.6).timeout
	if s.get("_online_client") != null:
		s._online_client.stop()
	s._online_exiting = false
	return s


func _ready() -> void:
	# 纯离线合成状态测试：禁止测试期客户端去连正式服/因 dummy token 触发自动退房
	OS.set_environment("STAR_CHESS_API_BASE", "http://127.0.0.1:1/design/api/game")
	CONTEXT.reset()
	CONTEXT.online_mode = true
	CONTEXT.online_role = "host"
	CONTEXT.online_slot = 0
	CONTEXT.online_room_code = "P50001"
	CONTEXT.online_room_mode = "ranked"
	CONTEXT.online_ai_fill = false
	CONTEXT.online_members = [{"user_id": "p5_u1"}]
	CONTEXT.online_user_id = "p5_u1"
	CONTEXT.account_token = "dummy"

	# 1) 淘汰面板：同回合未打完时显示暂定名次与 6 人榜单
	var scene := await _boot()
	var alive_all := [false, true, true, true, true, true]
	var ranks_prov := [6, 1, 2, 3, 4, 5]
	scene._online_on_state(_elim_state(6, false, alive_all, ranks_prov))
	await get_tree().process_frame
	_ok(scene._online_elim_panel != null and scene._online_elim_panel.visible, "淘汰后弹出名次面板")
	_ok(str(scene._online_elim_title.text) == "你已被淘汰", "面板标题为「你已被淘汰」")
	_ok(str(scene._online_elim_sub.text).contains("暂定第 6 名") and str(scene._online_elim_sub.text).contains("锁定"), "未锁定名次标为「暂定第 6 名」并提示等待锁定")
	var lines0: PackedStringArray = str(scene._online_elim_body.text).split("\n")
	_ok(lines0.size() == 6 and str(scene._online_elim_body.text).contains("玩家1") and str(scene._online_elim_body.text).contains("已淘汰"), "面板列出 6 名玩家血量与存活状态")

	# 2) 同回合结算后名次锁定：面板从暂定切到最终
	var alive_one_dead := [false, true, true, true, true, false]
	var ranks_lock := [5, 1, 2, 3, 4, 6]
	scene._online_on_state(_elim_state(5, true, alive_one_dead, ranks_lock))
	await get_tree().process_frame
	_ok(str(scene._online_elim_sub.text) == "最终第 5 名", "名次锁定后显示「最终第 5 名」")
	_ok(str(scene._online_elim_body.text).contains("玩家5") and str(scene._online_elim_body.text).contains("第 6 名"), "榜单同步更新淘汰者与名次")

	# 3) 继续观战：隐藏面板，之后状态刷新不再弹回面板
	scene._online_elim_dismiss()
	await get_tree().process_frame
	_ok(not scene._online_elim_panel.visible, "点「继续观战」收起名次面板")
	_ok(scene._online_wait_label != null and scene._online_wait_label.visible and str(scene._online_wait_label.text).contains("观战中"), "收起后顶部显示观战提示")
	scene._online_on_state(_elim_state(5, true, alive_one_dead, ranks_lock))
	await get_tree().process_frame
	_ok(not scene._online_elim_panel.visible and str(scene._online_phase) == "ELIMINATED", "观战中后续状态刷新不再弹回面板")

	# 4) 终局权威名次摘要（结算页用）：名次与名字取服务器，不按本地血量重排
	var st_end := _elim_state(5, true, alive_one_dead, ranks_lock)
	st_end["ended"] = true
	st_end["winner_slot"] = 1
	st_end["result"] = {"winner_slot": 1, "ranks": [
		{"slot": 1, "rank": 1, "display_id": "玩家1", "alive": true},
		{"slot": 2, "rank": 2, "display_id": "玩家2", "alive": true},
		{"slot": 3, "rank": 3, "display_id": "玩家3", "alive": true},
		{"slot": 4, "rank": 4, "display_id": "玩家4", "alive": true},
		{"slot": 0, "rank": 5, "display_id": "玩家0", "alive": false},
		{"slot": 5, "rank": 6, "display_id": "玩家5", "alive": false},
	]}
	scene._online_state = st_end
	var summary: Dictionary = scene._online_build_summary(false)
	var standings: Array = summary.get("standings", [])
	_ok(int(summary.get("rank", 0)) == 5 and bool(summary.get("won", true)) == false, "终局摘要采用服务器名次（第 5 名，不算获胜）")
	_ok(standings.size() == 6 and int(standings[0].get("rank", 0)) == 1 and str(standings[0].get("name", "")) == "玩家1", "结算榜单第 1 名为服务器冠军「玩家1」")
	_ok(int(standings[4].get("seat", -1)) == 0 and int(standings[4].get("rank", 0)) == 5, "本人席位（本地 0）落在第 5 名")
	_ok(int(summary.get("eliminated", 0)) == 2, "终局摘要统计已淘汰人数为 2")
	scene.queue_free()
	await get_tree().process_frame

	# 5) 断线重连回原席位：R1 初始状态收到 R4 的 PREP，本地补进第 4 轮并沿用服务器桌与倒计时
	var scene2 := await _boot()
	scene2._round = 1
	var st_prep := {
		"ok": true, "v": 21, "ended": false,
		"seats": _make_seats("PREP", [true, true, true, true, true, true], [2, 1, 3, 4, 5, 6], false,
			["PREP", "BATTLE", "BATTLE", "QUEUE", "QUEUE", "QUEUE"]),
		"me": {"slot": 0, "phase": "PREP", "round": 4, "hp": 52, "alive": true, "rank": 2, "rank_locked": false, "wait_stage": 0,
			"table": {"id": "T4", "round": 4, "phase": "PREP", "is_mirror": false, "mirror_target": null, "opponent_slot": 1,
				"opponent_name": "玩家1", "opponent_is_ai": false, "team0_slot": 0, "seed": 4242,
				"prep_remaining_ms": 21000, "battle_remaining_ms": 0, "opp_fleet": null, "result": null}},
		"auction": null,
	}
	scene2._online_on_state(st_prep)
	await get_tree().process_frame
	_ok(int(scene2._round) == 4, "重连 PREP：本地回合补到 R4 原席位")
	_ok(str(scene2._online_phase) == "PREP" and str(scene2._online_table_id) == "T4", "重连 PREP：沿用服务器原桌 ID")
	_ok(absf(float(scene2.time_left) - 21.0) < 0.6, "重连 PREP：剩余倒计时按服务器 prep_remaining_ms 恢复")
	scene2.queue_free()
	await get_tree().process_frame

	# 6) 断线重连到抢头彩等待大厅：R1 初始状态收到 me.round=4 的 AUCTION_WAIT，按 R4 预发收入并上报钱包（只一次）
	var scene3 := await _boot()
	scene3._round = 1
	var e_before := int(scene3._energy)
	var st_wait := {
		"ok": true, "v": 31, "ended": false,
		"seats": _make_seats("AUCTION_WAIT", [true, true, true, true, true, true], [2, 1, 3, 4, 5, 6], false,
			["AUCTION_WAIT", "AUCTION_WAIT", "BATTLE", "AUCTION_WAIT", "AUCTION_WAIT", "AUCTION_WAIT"]),
		"me": {"slot": 0, "phase": "AUCTION_WAIT", "round": 4, "hp": 52, "alive": true, "rank": 2, "rank_locked": false, "wait_stage": 1, "table": null},
		"auction": null,
	}
	scene3._online_on_state(st_wait)
	await get_tree().process_frame
	_ok(int(scene3._round) == 3 and str(scene3._online_phase) == "AUCTION_WAIT", "重连 AUCTION_WAIT：对齐到上一回合 R3 并进入等待大厅")
	_ok(int(scene3._energy) == e_before + 8, "重连 AUCTION_WAIT：按 R4 标准预发星币 +8")
	_ok(int(scene3._online_wallet_sent_round) == 4, "重连 AUCTION_WAIT：已上报 R4 钱包场次")
	scene3.queue_free()
	await get_tree().process_frame

	# 7) 先打完的玩家进入下一回合 QUEUE：本地立刻回到可买牌整备界面，不等其他玩家、不黑屏；
	#    配到对手下发 PREP 后沿用本地已买好的阵容和货架，只切共享倒计时并上传。
	var scene4 := await _boot()
	scene4._online_client = null
	scene4._round = 1
	var e_lobby := int(scene4._energy)
	var st_q := {
		"ok": true, "v": 40, "ended": false,
		"seats": _make_seats("QUEUE", [true, true, true, true, true, true], [2, 1, 3, 4, 5, 6], false,
			["QUEUE", "QUEUE", "QUEUE", "QUEUE", "QUEUE", "QUEUE"]),
		"me": {"slot": 0, "phase": "QUEUE", "round": 2, "hp": 52, "alive": true, "rank": 2, "rank_locked": false, "wait_stage": 0, "table": null},
		"auction": null,
	}
	for sd in st_q.seats:
		(sd as Dictionary)["round"] = 2
	scene4._online_on_state(st_q)
	await get_tree().process_frame
	_ok(int(scene4._round) == 2 and str(scene4._online_phase) == "QUEUE" and int(scene4._seats[0].get("started_round", 0)) == 2,
		"下一回合 QUEUE：本地立刻进入第 2 轮整备")
	_ok(scene4.can_edit_prep() and scene4.can_open_shop() and scene4.can_trade_shop(),
		"QUEUE 匹配等待期间允许买牌/刷店/摆阵")
	_ok(int(scene4._energy) == e_lobby + scene4.energy_income(2),
		"QUEUE 进入第 2 轮只发一次正常回合收入")
	var q_time := float(scene4.time_left)
	_ok(q_time > 0.0 and scene4._deck.visible, "QUEUE 整备界面可见、未进倒计时")
	await get_tree().create_timer(0.2).timeout
	_ok(is_equal_approx(float(scene4.time_left), q_time), "QUEUE 等待匹配时本地倒计时冻结")
	# 在 QUEUE 直接买一张牌（与玩家实际点商店走同一入口）
	var e_before_buy := int(scene4._energy)
	var offer_before := str(scene4._offers[0].get("id", ""))
	var hand_before := (scene4._seats[0].get("hand", []) as Array).size()
	scene4._deck.shop_open = true
	scene4._on_buy(0)
	var bought := int(scene4._energy) < e_before_buy or (scene4._seats[0].get("hand", []) as Array).size() > hand_before
	_ok(bought, "QUEUE 等待期间能实际买船（扣费/入手成功）")
	var e_after_q := int(scene4._energy)
	var offer_after := str(scene4._offers[0].get("id", ""))
	var hand_after := (scene4._seats[0].get("hand", []) as Array).size()
	var st_q_prep := {
		"ok": true, "v": 41, "ended": false,
		"seats": _make_seats("PREP", [true, true, true, true, true, true], [2, 1, 3, 4, 5, 6], false,
			["PREP", "PREP", "QUEUE", "QUEUE", "QUEUE", "QUEUE"]),
		"me": {"slot": 0, "phase": "PREP", "round": 2, "hp": 52, "alive": true, "rank": 2, "rank_locked": false, "wait_stage": 0,
			"table": {"id": "TQ2", "round": 2, "phase": "PREP", "is_mirror": false, "mirror_target": null, "opponent_slot": 1,
				"seed": 4242, "prep_remaining_ms": 25000, "battle_remaining_ms": 0, "opp_fleet": null, "result": null}},
		"auction": null,
	}
	for sd in st_q_prep.seats:
		(sd as Dictionary)["round"] = 2
	scene4._online_on_state(st_q_prep)
	await get_tree().process_frame
	_ok(str(scene4._online_phase) == "PREP" and str(scene4._online_table_id) == "TQ2" and absf(float(scene4.time_left) - 25.0) < 0.6,
		"配对成功切 PREP：沿用同一回合并同步共享倒计时")
	_ok(int(scene4._energy) == e_after_q and int(scene4._seats[0].get("started_round", 0)) == 2,
		"切 PREP 不重进回合、不重复发星币")
	_ok((scene4._seats[0].get("hand", []) as Array).size() == hand_after
		and str(scene4._offers[0].get("id", "")) == offer_after,
		"切 PREP 保留 QUEUE 期间买的牌与当前货架")
	_ok(float(scene4._online_prep_sync_accum) >= 0.6 and str(scene4._online_last_fleet_sig) == "",
		"切 PREP 后立即准备上传整套整备快照")
	_ok(not scene4._online_wait_label.visible, "切 PREP 后隐藏匹配等待提示")
	scene4.queue_free()
	await get_tree().process_frame

	print("RESULT pass=%d fail=%d" % [_pass, _fail])
	get_tree().quit(0 if _fail == 0 else 1)
