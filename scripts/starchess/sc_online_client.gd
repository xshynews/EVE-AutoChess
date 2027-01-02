extends Node
## 星舰万象棋 · 联机对局 HTTP 客户端（服务器裁判，方案 v2）
## [WHY] 2027-01-01 起联机不再由房主用 WebSocket 发号施令：客户端每秒轮询
##   服务器账本 /match/state（带版本号，未变化只回 same），并把阵容快照 / 战报 /
##   推进确认 / 退出排成串行队列上行。所有阶段（QUEUE/PREP/BATTLE/AUCTION_WAIT…）
##   都由服务器下发，本地只负责演出与操作。
## [接口] 路径前缀 = sc_account_panel.api_base()（…/design/api/game），复用 CONTEXT.account_token。

const CONTEXT := preload("res://scripts/starchess/sc_context.gd")
const ACCOUNT := preload("res://scripts/starchess/sc_account_panel.gd")

signal state_received(state: Dictionary)
signal state_same(server_now: float)
signal report_confirmed(table_id: String, result: Dictionary)
signal request_failed(kind: String, msg: String)

const POLL_INTERVAL := 1.0
const POLL_HIDDEN_INTERVAL := 2.0
## 关键上行（战报 / 推进回执 / 抢头彩钱包）在网络抖动时自动重试。
## [WHY] 服务端这三个接口都是幂等的；旧版一次失败就出队并永久停在下发等待，
##       表现为玩家整局卡死、像掉线。
const RETRY_KINDS := ["report", "ack", "wallet", "fleet", "commander", "ready", "start"]
const MAX_RETRIES := 2
const RETRY_DELAY_MS := 800
const RETRY_DELAY_MAX_MS := 3000

var code := ""
var _v := 0
var _poll_http: HTTPRequest
var _act_http: HTTPRequest
var _polling := false
var _inflight_action: Dictionary = {}
var _req_id := 0
var _gen := 0
var _resync_id := 0
var _once_http: HTTPRequest
var _table_id := ""
var _phase := ""
var _round := 0
var _poll_accum := 0.0
var _poll_interval := POLL_INTERVAL
var _actions: Array = []
var _stopped := false
var _gone := false
var last_ok_ms := 0


func _ready() -> void:
	# [WHY] 暂停菜单（F10）会暂停整棵场景树；联机心跳必须继续，否则服务端会按掉线处理。
	process_mode = Node.PROCESS_MODE_ALWAYS


func start(room_code: String) -> void:
	stop()
	_phase = ""
	_table_id = ""
	_round = 0
	code = room_code.strip_edges().to_upper()
	_stopped = false
	_gone = false
	_v = 0
	_ensure_http()
	set_process(true)
	_poll_accum = _poll_interval
	_poll_now()


func stop() -> void:
	_gen += 1
	_stopped = true
	_polling = false
	for http in [_poll_http, _act_http, _once_http]:
		if is_instance_valid(http):
			http.cancel_request()
			http.queue_free()
	_poll_http = null
	_act_http = null
	_once_http = null
	_inflight_action = {}
	_actions.clear()
	set_process(false)


func is_gone() -> bool:
	return _gone


func _ensure_http() -> void:
	if _poll_http == null:
		_poll_http = HTTPRequest.new()
		_poll_http.name = "PollHttp"
		# 必须明显短于服务端 DISCONNECT_DETECT_MS（8s），否则一次超时就会先被判掉线。
		_poll_http.timeout = 2.5
		add_child(_poll_http)
	if _act_http == null:
		_act_http = HTTPRequest.new()
		_act_http.name = "ActHttp"
		_act_http.timeout = 4.0
		add_child(_act_http)


func _headers() -> PackedStringArray:
	var h := PackedStringArray(["Content-Type: application/json"])
	var tok := str(CONTEXT.account_token)
	if not tok.is_empty():
		h.append("Authorization: Bearer " + tok)
	return h


func _process(delta: float) -> void:
	if _stopped:
		return
	if not _polling:
		_poll_accum += delta
		if _poll_accum >= _poll_interval:
			_poll_accum = 0.0
			_poll_now()
	_drain_actions()


func _handle_match_status(status: int, data: Dictionary) -> bool:
	# /match/* rejects a departed seat with 403 even when its login is valid.
	if status not in [401, 403, 404]:
		return false
	stop()
	_gone = status != 401
	var fallback := "对局不存在或已失效" if _gone else "登录已失效"
	request_failed.emit("gone" if _gone else "auth", str(data.get("error", fallback)))
	return true


func _poll_now() -> void:
	if not is_inside_tree() or _polling or _stopped or _gone or code.is_empty():
		return
	_ensure_http()
	var url := ACCOUNT.api_base() + "/match/state?code=" + code.uri_encode() + "&v=" + str(_v)
	_polling = true
	var err := _poll_http.request(url, _headers(), HTTPClient.METHOD_GET)
	if err != OK:
		_polling = false
		request_failed.emit("state", "无法发起网络请求")
		return
	var generation := _gen
	var sync_id := _resync_id
	var res: Array = await _poll_http.request_completed
	if generation != _gen or not is_inside_tree() or _stopped:
		return
	_polling = false
	if sync_id != _resync_id:
		_poll_accum = _poll_interval
		return
	var result := int(res[0])
	var http_code := int(res[1])
	var raw := (res[3] as PackedByteArray).get_string_from_utf8()
	if result != HTTPRequest.RESULT_SUCCESS:
		request_failed.emit("state", "网络连接不稳定，正在重试…")
		return
	var parsed: Variant = JSON.parse_string(raw) if not raw.is_empty() else null
	var data: Dictionary = parsed as Dictionary if typeof(parsed) == TYPE_DICTIONARY else {}
	if http_code == 200 and bool(data.get("ok", false)):
		last_ok_ms = Time.get_ticks_msec()
		if bool(data.get("same", false)):
			state_same.emit(float(data.get("server_now", 0)))
		else:
			_v = int(data.get("v", _v))
			var me: Dictionary = data.get("me", {})
			var table: Variant = me.get("table")
			_table_id = str(table.get("id", "")) if table is Dictionary else ""
			_phase = str(me.get("phase", ""))
			_round = int(me.get("round", 0))
			_actions = _actions.filter(_still_relevant)
			state_received.emit(data)
	elif not _handle_match_status(http_code, data):
		request_failed.emit("state", str(data.get("error", "同步状态失败")))


## 开局选指挥官阶段：锁定所选指挥官（可重复选同一位，服务端不校验唯一性）。
func request_commander(index: int) -> void:
	for i in range(_actions.size() - 1, -1, -1):
		if str(_actions[i].get("kind", "")) == "commander":
			_actions.remove_at(i)
	_actions.append({"kind": "commander", "path": "/match/commander", "body": {"code": code, "commander": index}})
	_drain_actions()


## 非房主：锁定指挥官后点「准备」。
func request_match_ready() -> void:
	for i in range(_actions.size() - 1, -1, -1):
		if str(_actions[i].get("kind", "")) == "ready":
			_actions.remove_at(i)
	_actions.append({"kind": "ready", "path": "/match/ready", "body": {"code": code}})
	_drain_actions()


## 房主：全员（含 AI）准备后点「开始」。
func request_match_start() -> void:
	for i in range(_actions.size() - 1, -1, -1):
		if str(_actions[i].get("kind", "")) == "start":
			_actions.remove_at(i)
	_actions.append({"kind": "start", "path": "/match/start", "body": {"code": code}})
	_drain_actions()


func request_fleet(round_no: int, fleet: Dictionary) -> void:
	# 尚未发出的旧阵容快照直接丢弃，只保留最新一版（防抖，避免刷请求）
	for i in range(_actions.size() - 1, -1, -1):
		if str(_actions[i].get("kind", "")) == "fleet":
			_actions.remove_at(i)
	_actions.append({"kind": "fleet", "path": "/match/fleet", "body": {"code": code, "round": round_no, "fleet": fleet}})
	_drain_actions()


func send_wallet(coins: int, credit_limit: int) -> void:
	# 抢头彩大厅报到：上报含下回合预发收入的可用星币，服务器集齐后才开拍
	for i in range(_actions.size() - 1, -1, -1):
		if str(_actions[i].get("kind", "")) == "wallet":
			_actions.remove_at(i)
	_actions.append({"kind": "wallet", "path": "/match/wallet", "body": {"code": code, "coins": coins, "credit_limit": credit_limit}})
	_drain_actions()


func place_bid(item: int, price: int) -> void:
	for i in range(_actions.size() - 1, -1, -1):
		if str(_actions[i].get("kind", "")) == "bid":
			_actions.remove_at(i)
	_actions.append({"kind": "bid", "path": "/match/bid", "body": {"code": code, "item": item, "price": price}})
	_drain_actions()


func report_result(payload: Dictionary) -> void:
	var body := payload.duplicate(true)
	body["code"] = code
	_actions.append({"kind": "report", "path": "/match/report", "body": body})
	_drain_actions()


func ack(table_id: String) -> void:
	_actions.append({"kind": "ack", "path": "/match/ack", "body": {"code": code, "table_id": table_id}})
	_drain_actions()


func leave() -> void:
	_actions.append({"kind": "leave", "path": "/match/leave", "body": {"code": code}})
	_drain_actions()


## 单次独立请求（不排队、不被停轮询影响）；用于「返回主菜单/解散房间」这类离场操作。
func _request_once(path: String, body: Dictionary, timeout_sec: float) -> Dictionary:
	if not is_inside_tree():
		return {"ok": false}
	var generation := _gen
	var http := HTTPRequest.new()
	_once_http = http
	http.timeout = timeout_sec
	add_child(http)
	var err := http.request(ACCOUNT.api_base() + path, _headers(), HTTPClient.METHOD_POST, JSON.stringify(body))
	if err != OK:
		http.queue_free()
		return {"ok": false, "code": 0, "error": "无法发起网络请求"}
	var res: Array = await http.request_completed
	if generation != _gen or not is_inside_tree():
		return {"ok": false}
	http.queue_free()
	_once_http = null
	var code_http := int(res[1])
	var raw := (res[3] as PackedByteArray).get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(raw) if not raw.is_empty() else null
	var data: Dictionary = parsed as Dictionary if typeof(parsed) == TYPE_DICTIONARY else {}
	var ok := int(res[0]) == HTTPRequest.RESULT_SUCCESS and code_http >= 200 and code_http < 300 and bool(data.get("ok", false))
	return {"ok": ok, "code": code_http, "data": data, "error": str(data.get("error", ""))}


## 玩家主动离开对局（设置里返回主菜单等）：停止轮询并等服务器确认离场，避免旧房间继续把人拉回对局。
func leave_now(timeout_sec := 2.5) -> Dictionary:
	stop()
	var generation := _gen
	var res := await _request_once("/match/leave", {"code": code}, timeout_sec)
	if generation != _gen or not is_inside_tree():
		return {"ok": false}
	return res


func dissolve_room_now(timeout_sec := 3.0) -> Dictionary:
	stop()
	var generation := _gen
	var res := await _request_once("/lobby/rooms/dissolve", {"code": code}, timeout_sec)
	if generation != _gen or not is_inside_tree():
		return {"ok": false}
	return res


func _still_relevant(act: Dictionary) -> bool:
	if _phase.is_empty():
		return true
	match act.kind:
		"commander", "ready", "start":
			return _phase == "COMMANDER"
		"report", "ack":
			return act.body.table_id == _table_id
		"fleet":
			return _phase == "PREP" and act.body.round == _round
		"bid":
			return _phase == "AUCTION"
		"wallet":
			return _phase == "AUCTION_WAIT"
	return true


func _drain_actions() -> void:
	if not _inflight_action.is_empty() or _stopped or _gone or not is_inside_tree():
		return
	while not _actions.is_empty():
		var act: Dictionary = _actions.pop_front()
		if not _still_relevant(act):
			continue
		_req_id += 1
		_inflight_action = act
		_send_next(act, _gen, _req_id)
		return


func _send_next(act: Dictionary, generation: int, rid: int) -> void:
	_ensure_http()
	var kind := str(act.kind)
	var msg := ""
	for attempt in range(MAX_RETRIES + 1):
		if attempt > 0:
			var delay := mini(RETRY_DELAY_MAX_MS, RETRY_DELAY_MS * attempt)
			await get_tree().create_timer(delay / 1000.0, true, false, true).timeout
			if not is_inside_tree() or generation != _gen or rid != _req_id:
				return
			if not _still_relevant(act) or (kind == "fleet" and _actions.any(func(a): return a.kind == "fleet")):
				msg = ""
				break
		var err := _act_http.request(ACCOUNT.api_base() + str(act.path), _headers(), HTTPClient.METHOD_POST, JSON.stringify(act.body))
		var status := 0
		var data: Dictionary = {}
		var transport_ok := false
		if err == OK:
			var res: Array = await _act_http.request_completed
			if not is_inside_tree() or generation != _gen or rid != _req_id:
				return
			status = int(res[1])
			transport_ok = int(res[0]) == HTTPRequest.RESULT_SUCCESS
			var raw := (res[3] as PackedByteArray).get_string_from_utf8()
			var parsed: Variant = JSON.parse_string(raw) if not raw.is_empty() else null
			if parsed is Dictionary:
				data = parsed
		if _handle_match_status(status, data):
			return
		# Both an accepted report and a conflict can carry the final server verdict.
		if transport_ok and kind == "report" and data.get("result") is Dictionary and data.result.has("winner_slot"):
			var verdict: Dictionary = data.result
			if bool(data.get("ended", false)):
				verdict = verdict.duplicate()
				verdict["ended"] = true
			report_confirmed.emit(str(act.body.get("table_id", "")), verdict)
			msg = ""
			break
		if transport_ok and status >= 200 and status < 300 and bool(data.get("ok", false)):
			msg = ""
			break
		msg = str(data.get("error", ""))
		if msg.is_empty():
			msg = "请求失败（%d）" % status
		if kind not in RETRY_KINDS or (transport_ok and status != 429 and status < 500):
			break
	_inflight_action = {}
	_poll_accum = _poll_interval
	if not msg.is_empty():
		# Discard an older poll in flight and request the full state after a failure.
		_v = 0
		_resync_id += 1
		request_failed.emit(kind, msg)
	_drain_actions()
