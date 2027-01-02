extends Node

## 联机关键上行自动重试自检（自建本地 HTTP mock，不依赖外网/Node 服务）。
## 钉住：
##   1) report / ack / wallet 遇到 5xx 或网络失败会自动重试并最终成功；
##   2) 瞬时失败的自动重试不触发 request_failed（不误报“同步失败”）；
##   3) 4xx 业务错误不重试，并立即上报 request_failed；
##   4) 联机客户端心跳进程不受暂停树影响，轮询超时小于服务端 8 秒判离线阈值。

const CLIENT := preload("res://scripts/starchess/sc_online_client.gd")
const CONTEXT := preload("res://scripts/starchess/sc_context.gd")

var _pass := 0
var _fail := 0
var _port := 0
var _server: TCPServer
var _pending: Array = []
var _counts: Dictionary = {"report": 0, "ack": 0, "wallet": 0, "state": 0, "bad": 0}
var _fail_first: Dictionary = {"report": 2, "ack": 2, "wallet": 1}
var _events: Array = []


func _ok(cond: bool, what: String) -> void:
	if cond:
		_pass += 1
		print("PASS  " + what)
	else:
		_fail += 1
		print("FAIL  " + what)


func _ready() -> void:
	_server = TCPServer.new()
	var err := _server.listen(0, "127.0.0.1")
	if err != OK:
		print("FAIL  mock listen err=", err)
		get_tree().quit(1)
		return
	_port = _server.get_local_port()
	_run.call_deferred()


func _process(_delta: float) -> void:
	if _server == null:
		return
	while _server.is_connection_available():
		_pending.append({"peer": _server.take_connection(), "buf": PackedByteArray()})
	for i in range(_pending.size() - 1, -1, -1):
		var item: Dictionary = _pending[i]
		var peer: StreamPeerTCP = item["peer"]
		peer.poll()
		if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			_pending.remove_at(i)
			continue
		var avail := peer.get_available_bytes()
		if avail > 0:
			var chunk := peer.get_data(avail)
			var buf: PackedByteArray = item["buf"]
			if int(chunk[0]) == OK:
				buf.append_array(chunk[1] as PackedByteArray)
				item["buf"] = buf
		var text := (item["buf"] as PackedByteArray).get_string_from_utf8()
		var hdr_end := text.find("\r\n\r\n")
		if hdr_end < 0:
			continue
		var head := text.substr(0, hdr_end)
		var body := text.substr(hdr_end + 4)
		var clen := 0
		for line in head.split("\r\n"):
			if line.to_lower().begins_with("content-length:"):
				clen = int(line.substr(15).strip_edges())
		if body.to_utf8_buffer().size() < clen:
			continue
		_pending.remove_at(i)
		_handle(peer, head, body.substr(0, clen))


func _respond(peer: StreamPeerTCP, code: int, body: String) -> void:
	var code_txt := "200 OK" if code == 200 else ("400 Bad Request" if code == 400 else "503 Service Unavailable")
	var raw := "HTTP/1.1 %s\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" % [code_txt, body.to_utf8_buffer().size(), body]
	peer.put_data(raw.to_utf8_buffer())
	peer.disconnect_from_host()


func _handle(peer: StreamPeerTCP, head: String, body: String) -> void:
	var first := head.split("\r\n")[0]
	var parts := first.split(" ")
	var method := parts[0] if parts.size() > 0 else ""
	var path := parts[1] if parts.size() > 1 else ""
	var seg := path.get_file()
	if method == "GET" or seg == "state":
		_counts["state"] += 1
		_respond(peer, 200, JSON.stringify({"ok": true, "same": true, "v": 1, "server_now": 1}))
		return
	var data: Dictionary = {}
	var parsed: Variant = JSON.parse_string(body)
	if typeof(parsed) == TYPE_DICTIONARY:
		data = parsed as Dictionary
	if seg == "ack" and str(data.get("table_id", "")) == "BAD400":
		_counts["bad"] += 1
		_respond(peer, 400, JSON.stringify({"error": "这一桌不存在"}))
		return
	if not _counts.has(seg):
		_counts[seg] = 0
	_counts[seg] += 1
	if int(_counts[seg]) <= int(_fail_first.get(seg, 0)):
		_respond(peer, 503, JSON.stringify({"error": "mock busy"}))
		return
	_respond(peer, 200, JSON.stringify({"ok": true}))


func _wait_until(cond: Callable, timeout_ms: int) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < timeout_ms:
		if cond.call():
			return true
		await get_tree().create_timer(0.05).timeout
	return bool(cond.call())


func _run() -> void:
	await get_tree().process_frame
	OS.set_environment("STAR_CHESS_API_BASE", "http://127.0.0.1:%d/design/api/game" % _port)
	CONTEXT.account_token = "dummy"
	var c: Node = CLIENT.new()
	add_child(c)
	c.request_failed.connect(func(k: String, m: String): _events.append(k + ":" + m))
	_ok(c.process_mode == Node.PROCESS_MODE_ALWAYS, "联机心跳节点暂停时仍处理")
	c.start("TESTROOM")
	await get_tree().process_frame
	_ok(float(c.get("_poll_http").timeout) <= 4.0 and float(c.get("_poll_http").timeout) > 0.0, "状态轮询超时<=4秒（明显小于服务端8秒判离线）")
	c.report_result({"round": 1})
	c.ack("T1")
	c.send_wallet(100, 20)
	var done := await _wait_until(func():
		var inflight: Variant = c.get("_inflight_action")
		var idle := (inflight is Dictionary and (inflight as Dictionary).is_empty()) or inflight == null
		return int(_counts.get("report", 0)) >= 3 and int(_counts.get("ack", 0)) >= 3 and int(_counts.get("wallet", 0)) >= 2 and idle, 15000)
	_ok(done, "关键上行在重试后全部完成")
	_ok(int(_counts.get("report", 0)) == 3, "战报遇 503 自动重试（共 3 次：2 失败 + 1 成功）实际=%d" % int(_counts.get("report", 0)))
	_ok(int(_counts.get("ack", 0)) == 3, "推进回执遇 503 自动重试（共 3 次）实际=%d" % int(_counts.get("ack", 0)))
	_ok(int(_counts.get("wallet", 0)) == 2, "抢头彩钱包上报遇 503 自动重试（共 2 次）实际=%d" % int(_counts.get("wallet", 0)))
	_ok((c.get("_actions") as Array).is_empty(), "重试完成后发送队列清空")
	_ok(_events.is_empty(), "瞬时失败自动重试不误报同步失败：" + str(_events))

	c.ack("BAD400")
	var done_bad := await _wait_until(func(): return int(_counts.get("bad", 0)) >= 1 and _events.size() > 0, 3000)
	_ok(done_bad, "4xx 业务错误会立即上报失败")
	var bad_ack_count := int(_counts.get("bad", 0))
	await get_tree().create_timer(1.2).timeout
	_ok(int(_counts.get("bad", 0)) == bad_ack_count, "4xx 业务错误不自动重试（仍为 %d 次）" % bad_ack_count)
	_ok(not _events.is_empty() and str(_events[0]).begins_with("ack:"), "失败事件带 ack 类型：" + str(_events))
	await c.leave_now(1.5)
	_ok(int(_counts.get("leave", 0)) == 1, "leave_now 向服务端上报 /match/leave（离开旧房间）")
	var dry: Dictionary = await c.dissolve_room_now(1.5)
	_ok(bool(dry.get("ok", false)) and int(_counts.get("dissolve", 0)) == 1, "dissolve_room_now 调用房主解散接口成功")
	c.stop()
	print("═══ ONLINE_RETRY RESULT passed=%d failed=%d ═══" % [_pass, _fail])
	get_tree().quit(1 if _fail > 0 else 0)
