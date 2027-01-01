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
signal request_failed(kind: String, msg: String)

const POLL_INTERVAL := 1.0
const POLL_HIDDEN_INTERVAL := 2.0
## 关键上行（战报 / 推进回执 / 抢头彩钱包）在网络抖动时自动重试。
## [WHY] 服务端这三个接口都是幂等的；旧版一次失败就出队并永久停在下发等待，
##       表现为玩家整局卡死、像掉线。
const RETRY_KINDS := ["report", "ack", "wallet"]
const RETRY_DELAY_MS := 800
const RETRY_DELAY_MAX_MS := 3000

var code := ""
var _v := 0
var _poll_http: HTTPRequest
var _act_http: HTTPRequest
var _polling := false
var _acting := false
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
	code = room_code.strip_edges().to_upper()
	_stopped = false
	_gone = false
	_v = 0
	_ensure_http()
	set_process(true)
	_poll_accum = _poll_interval
	_poll_now()


func stop() -> void:
	_stopped = true
	_actions.clear()
	set_process(false)


func is_gone() -> bool:
	return _gone


func _ensure_http() -> void:
	if _poll_http == null:
		_poll_http = HTTPRequest.new()
		_poll_http.name = "PollHttp"
		# 必须明显短于服务端 DISCONNECT_DETECT_MS（8s），否则一次超时就会先被判掉线。
		_poll_http.timeout = 4.0
		add_child(_poll_http)
	if _act_http == null:
		_act_http = HTTPRequest.new()
		_act_http.name = "ActHttp"
		_act_http.timeout = 12.0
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


func _poll_now() -> void:
	if _polling or _stopped or _gone or code.is_empty():
		return
	_ensure_http()
	var url := ACCOUNT.api_base() + "/match/state?code=" + code.uri_encode() + "&v=" + str(_v)
	_polling = true
	var err := _poll_http.request(url, _headers(), HTTPClient.METHOD_GET)
	if err != OK:
		_polling = false
		request_failed.emit("state", "无法发起网络请求")
		return
	var res: Array = await _poll_http.request_completed
	_polling = false
	if _stopped:
		return
	var result := int(res[0])
	var http_code := int(res[1])
	var raw := (res[3] as PackedByteArray).get_string_from_utf8()
	if result != HTTPRequest.RESULT_SUCCESS:
		request_failed.emit("state", "网络连接不稳定，正在重试…")
		return
	var parsed: Variant = JSON.parse_string(raw)
	var data: Dictionary = parsed as Dictionary if typeof(parsed) == TYPE_DICTIONARY else {}
	if http_code == 200 and bool(data.get("ok", false)):
		last_ok_ms = Time.get_ticks_msec()
		if bool(data.get("same", false)):
			state_same.emit(float(data.get("server_now", 0)))
		else:
			_v = int(data.get("v", _v))
			state_received.emit(data)
	elif http_code == 404:
		_gone = true
		request_failed.emit("gone", str(data.get("error", "对局不存在或已失效")))
	else:
		request_failed.emit("state", str(data.get("error", "同步状态失败")))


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
	var http := HTTPRequest.new()
	http.timeout = timeout_sec
	add_child(http)
	var err := http.request(ACCOUNT.api_base() + path, _headers(), HTTPClient.METHOD_POST, JSON.stringify(body))
	if err != OK:
		http.queue_free()
		return {"ok": false, "code": 0, "error": "无法发起网络请求"}
	var res: Array = await http.request_completed
	http.queue_free()
	var code_http := int(res[1])
	var raw := (res[3] as PackedByteArray).get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(raw)
	var data: Dictionary = parsed as Dictionary if typeof(parsed) == TYPE_DICTIONARY else {}
	var ok := int(res[0]) == HTTPRequest.RESULT_SUCCESS and code_http >= 200 and code_http < 300
	return {"ok": ok, "code": code_http, "data": data, "error": str(data.get("error", ""))}


## 玩家主动离开对局（设置里返回主菜单等）：停止轮询并等服务器确认离场，避免旧房间继续把人拉回对局。
func leave_now(timeout_sec := 2.5) -> void:
	_stopped = true
	_actions.clear()
	set_process(false)
	await _request_once("/match/leave", {"code": code}, timeout_sec)


## 房主解散当前房间（等待窗口/对局中均可）；成功后服务端会清空所有成员的 room_code 并删除账本。
func dissolve_room_now(timeout_sec := 3.0) -> Dictionary:
	var res := await _request_once("/lobby/rooms/dissolve", {"code": code}, timeout_sec)
	if bool(res.get("ok", false)):
		_stopped = true
		_actions.clear()
		set_process(false)
	return res


func _drain_actions() -> void:
	if _acting or _actions.is_empty() or _stopped or _gone:
		return
	_acting = true
	_send_next()


func _retry_delay(act: Dictionary) -> void:
	var n := maxi(1, int(act.get("retry", 1)))
	var ms := mini(RETRY_DELAY_MAX_MS, int(round(float(RETRY_DELAY_MS) * pow(1.7, n - 1))))
	await get_tree().create_timer(float(ms) / 1000.0, true, false, true).timeout


func _finish_action(failed: bool, kind: String, msg: String, http_code: int) -> void:
	_actions.pop_front()
	if failed:
		request_failed.emit(kind, msg)
		if http_code == 404:
			_gone = true
		# 出价被服务器拒绝（如被抢先加价）时版本号不变，清掉本地缓存版本强制下一拍拿全量状态纠正
		if kind == "bid" or kind == "wallet":
			_v = 0
	# 上行成功后马上补一拍状态，减少等下一拍
	_poll_accum = _poll_interval
	if _actions.is_empty():
		_acting = false
	else:
		_send_next()


func _send_next() -> void:
	if _stopped or _gone or _actions.is_empty():
		_acting = false
		return
	_ensure_http()
	var act: Dictionary = _actions[0]
	var kind := str(act.get("kind", ""))
	var err := _act_http.request(ACCOUNT.api_base() + str(act.get("path", "")), _headers(), HTTPClient.METHOD_POST, JSON.stringify(act.get("body", {})))
	if err != OK:
		if kind in RETRY_KINDS:
			act["retry"] = int(act.get("retry", 0)) + 1
			await _retry_delay(act)
			if _stopped:
				_acting = false
				return
			_send_next()
			return
		_finish_action(true, kind, "无法发起网络请求", 0)
		return
	var res: Array = await _act_http.request_completed
	if _stopped:
		_acting = false
		return
	var result := int(res[0])
	var http_code := int(res[1])
	var raw := (res[3] as PackedByteArray).get_string_from_utf8()
	var ok := result == HTTPRequest.RESULT_SUCCESS and http_code >= 200 and http_code < 300
	if ok:
		_finish_action(false, kind, "", http_code)
		return
	var msg := ""
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) == TYPE_DICTIONARY:
		msg = str((parsed as Dictionary).get("error", ""))
	if msg.is_empty():
		msg = "请求失败（%d）" % http_code
	# 只对瞬时错误自动重试：网络层失败 / 限流 / 5xx。4xx 业务错误交给状态轮询和上层纠偏。
	var transient := result != HTTPRequest.RESULT_SUCCESS or http_code == 429 or http_code >= 500
	if kind in RETRY_KINDS and transient:
		act["retry"] = int(act.get("retry", 0)) + 1
		await _retry_delay(act)
		if _stopped:
			_acting = false
			return
		_send_next()
		return
	_finish_action(true, kind, msg, http_code)
