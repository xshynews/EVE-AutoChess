extends Node
## 联机抢头彩 · 客户端链路无头验收（不依赖网络，直接喂服务器状态）：
## 等待大厅预发收入 → 开拍打开面板（服务器拍品水合 / 跳过等待隐藏）→ 出价乐观更新
## → 收到别人加价同步 → 服务器结算回执落地（钱包、效应牌/舰船入账）→ 关面板进下一回合不重复发收入。
## 跑法：godot --headless --path . res://tools/verify_online_auction.tscn

const CONTEXT := preload("res://scripts/starchess/sc_context.gd")
const BATTLE_SCENE := preload("res://scenes/starchess/sc_battle.tscn")
const EFFECT_TABLE := preload("res://scripts/data/sc_effect_card_table.gd")

var _pass := 0
var _fail := 0
var _scene: Node


func _ok(cond: bool, what: String) -> void:
	if cond:
		_pass += 1
		print("PASS  " + what)
	else:
		_fail += 1
		print("FAIL  " + what)


func _seats(phase: String, me_phase: String) -> Array:
	var out: Array = []
	for i in 6:
		out.append({
			"slot": i, "display_id": ("我" if i == 0 else ("AI%d" % i)),
			"is_ai": i > 0, "hp": 60 if i < 6 else 0, "alive": i < 5,
			"round": 4, "phase": (me_phase if i == 0 else phase),
			"rank": null, "settle_hp": null, "forfeited": false,
		})
	return out


func _auction_state(lots: Array, pool: int, receipts: Variant = null, remaining_ms: int = 20000) -> Dictionary:
	var au := {
		"stage": 1, "round": 4, "phase": ("DONE" if receipts != null else "ACTIVE"),
		"remaining_ms": (0 if receipts != null else remaining_ms), "duration_ms": 24000,
		"lots": lots, "pool": pool,
		"seats": {
			"0": {"id": 0, "name": "01", "hp": 60, "coin": 16, "credit_limit": 0, "ai": false},
			"1": {"id": 1, "name": "02", "hp": 60, "coin": 16, "credit_limit": 0, "ai": true},
		},
		"receipts": receipts,
	}
	return {
		"ok": true, "v": 3, "ended": false, "seats": _seats("AUCTION", "AUCTION"),
		"me": {"slot": 0, "phase": "AUCTION", "round": 4, "hp": 60, "alive": true, "rank": null, "wait_stage": 1, "table": null},
		"auction": au,
	}


func _ready() -> void:
	# 纯离线合成状态测试：禁止测试期客户端去连正式服/因 dummy token 触发自动退房
	OS.set_environment("STAR_CHESS_API_BASE", "http://127.0.0.1:1/design/api/game")
	CONTEXT.reset()
	CONTEXT.online_mode = true
	CONTEXT.online_role = "host"
	CONTEXT.online_slot = 0
	CONTEXT.online_room_code = "AUC001"
	CONTEXT.online_room_mode = "casual"
	CONTEXT.online_ai_fill = true
	CONTEXT.online_members = [{"user_id": "auc_u1"}]
	CONTEXT.online_user_id = "auc_u1"
	CONTEXT.account_token = "dummy"
	_scene = BATTLE_SCENE.instantiate()
	add_child(_scene)
	await get_tree().create_timer(0.6).timeout
	if _scene.get("_online_client") != null:
		_scene._online_client.stop()
	_scene._online_exiting = false
	_scene._round = 3  # 模拟打完 R3 进抢头彩

	# 1) AUCTION_WAIT：预发 R4 收入（8）+ 上报钱包
	var e0 := int(_scene._energy)
	var st_wait := {
		"ok": true, "v": 2, "ended": false, "seats": _seats("AUCTION_WAIT", "AUCTION_WAIT"),
		"me": {"slot": 0, "phase": "AUCTION_WAIT", "round": 4, "hp": 60, "alive": true, "wait_stage": 1, "table": null},
		"auction": null,
	}
	_scene._online_on_state(st_wait)
	await get_tree().process_frame
	_ok(str(_scene._online_phase) == "AUCTION_WAIT", "进入抢头彩等待大厅")
	_ok(int(_scene._energy) == e0 + 8, "等待大厅按下一回合标准预发星币（+8）")
	_ok(int(_scene._auction_income_for_round) == 4, "记录已预发回合，防止进 R4 重复发钱")
	_ok(_scene._online_wallet_sent_round == 4, "已向服务器上报本轮可用钱包（只报一次）")

	# 2) 开拍：服务器下发拍品（1 舰船 + 1 效应牌），客户端水合后打开单机同一套面板
	var fx_id := str((EFFECT_TABLE.auction_pool()[0] as Dictionary).get("id", ""))
	var lots := [
		{"kind": "ship", "ship_key": "cormorant", "name": "海燕级", "tier": 2, "faction": "加达里",
			"price": 0, "leader": -1, "previous_leader": -1, "previous_price": 0},
		{"kind": "effect", "effect_id": fx_id, "name": "一分为四", "tier": 6, "faction": "",
			"price": 0, "leader": -1, "previous_leader": -1, "previous_price": 0},
	]
	_scene._online_on_state(_auction_state(lots, 0))
	await get_tree().process_frame
	await get_tree().process_frame
	_ok(_scene._desk != null, "服务器进入 AUCTION → 自动打开抢头彩面板")
	_ok(_scene._online_auction_book != null and _scene._online_auction_book.lots.size() == 2, "远程账本载入 2 件拍品")
	var lot0: Dictionary = _scene._online_auction_book.lots[0]
	_ok(str((lot0.get("ship", {}) as Dictionary).get("name", "")) == "海燕级", "舰船拍品按 ship_key 水合出完整数据")
	var lot1: Dictionary = _scene._online_auction_book.lots[1]
	_ok(str((lot1.get("effect", {}) as Dictionary).get("id", "")) == fx_id and str((lot1.get("ship", {}) as Dictionary).get("name", "")) != "", "效应牌拍品按 effect_id 水合")
	_ok(not _scene._desk.has_method("_pass_round") and _scene._desk.get("pass_btn") == null, "拍卖面板已移除单机「跳过等待」按钮，联机/单机只剩落槌后的返回确认")
	_ok(_scene._desk.book.seats.has(0) and int((_scene._desk.book.seats[0] as Dictionary).get("coin", -1)) == 16, "面板账本含服务器下发的席位钱包")

	# 3) 出价：本地乐观落价 + 通过客户端队列发 /match/bid
	var got_bid: Array = []
	_scene._online_auction_book.bid_requested.connect(func(i: int, p: int): got_bid.append([i, p]))
	var ok_bid: bool = _scene._online_auction_book.bid(0, 0, 1)
	_ok(ok_bid and int(lot0.get("price", 0)) == 1 and int(lot0.get("leader", -1)) == 0 and int(_scene._online_auction_book.pool) == 1, "点加价本地立即乐观落价")
	_ok(got_bid.size() == 1 and int(got_bid[0][0]) == 0 and int(got_bid[0][1]) == 1, "出价请求已交给 HTTP 客户端队列")
	_ok(not _scene._online_auction_book.bid(0, 1, 1), "已持有拍品不能继续出价")

	# 4) 服务器同步：AI 顶价到 2
	var lots2 := [
		{"kind": "ship", "ship_key": "cormorant", "name": "海燕级", "tier": 2, "faction": "加达里",
			"price": 2, "leader": 1, "previous_leader": 0, "previous_price": 1},
		{"kind": "effect", "effect_id": fx_id, "name": "一分为四", "tier": 6, "faction": "",
			"price": 0, "leader": -1, "previous_leader": -1, "previous_price": 0},
	]
	_scene._online_auction_book.sync_view(_auction_state(lots2, 2)["auction"], Callable(_scene, "_online_hydrate_auction_lot"))
	_ok(int(lot0.get("price", 0)) == 2 and int(lot0.get("leader", -1)) == 1, "服务器加价同步覆盖本地状态（AI 顶到 2）")

	# 5) 服务器结算回执：我拿到效应牌（lot 1，免费分配），钱包 = 16 - 0 + 分红 1 = 17
	var lots3 := [
		{"kind": "ship", "ship_key": "cormorant", "name": "海燕级", "tier": 2, "faction": "加达里",
			"price": 2, "leader": 1, "previous_leader": 0, "previous_price": 1},
		{"kind": "effect", "effect_id": fx_id, "name": "一分为四", "tier": 6, "faction": "",
			"price": 0, "leader": 0, "previous_leader": -1, "previous_price": 0},
	]
	var receipts := {
		"0": {"lot": 1, "paid": 0, "dividend": 1, "balance": 17},
		"1": {"lot": 0, "paid": 2, "dividend": 1, "balance": 15},
	}
	var st_done := _auction_state(lots3, 2, receipts)
	# 服务器到点即把本人阶段切回 QUEUE（面板还开着）
	st_done["me"]["phase"] = "QUEUE"
	st_done["seats"] = _seats("AUCTION", "QUEUE")
	st_done["me"]["round"] = 4
	_scene._online_on_state(st_done)
	await get_tree().process_frame
	_ok(_scene._online_auction_book.receipts.size() == 2, "收到服务器结算回执")
	_ok(int(_scene._energy) == 17 and int(_scene._seats[0].coins) == 17, "钱包按服务器回执落地（17）")
	var tactics: Array = _scene._seats[0].get("tactics", [])
	_ok(tactics.any(func(t: Dictionary) -> bool: return str(t.get("effect_card_id", t.get("id", ""))) == fx_id), "中标效应牌已入账（tactics 含该效应牌）")
	_ok(_scene._desk != null and str(_scene._online_phase) == "AUCTION", "面板未关时暂不进入 R4 整备（防止被面板挡住）")

	# 6) 玩家关面板 → 进 R4 整备，且不重复发 R4 收入
	_scene._desk.resume.disabled = false
	_scene._desk._close()
	await get_tree().process_frame
	await get_tree().create_timer(0.3).timeout
	_ok(_scene._desk == null, "面板关闭并清理引用")
	_ok(int(_scene._round) == 4, "关闭面板后进入第 4 轮")
	_ok(int(_scene._energy) == 17, "进入 R4 不再重复发收入（钱包仍 17）")
	_ok(str(_scene._online_phase) == "QUEUE", "进入 R4 后处于 QUEUE 匹配中")
	_scene.queue_free()
	await get_tree().process_frame
	print("RESULT pass=%d fail=%d" % [_pass, _fail])
	get_tree().quit(0 if _fail == 0 else 1)
