extends Node
## 联机异步方案（v2）验收：脚本编译 + 服务器账本接口 + sc_online_client 轮询/上行。
## 离线只验编译；带 STAR_CHESS_ONLINE_VERIFY=1 + 本地 server.js 时跑实时链路：
##   STAR_CHESS_API_BASE=http://127.0.0.1:3498/design/api/game STAR_CHESS_TEST_INVITE=TESTINV
##   godot --headless --path . res://tools/verify_online_async.tscn

const CLIENT := preload("res://scripts/starchess/sc_online_client.gd")
const BATTLE := preload("res://scripts/starchess/sc_battle.gd")
const CONTEXT := preload("res://scripts/starchess/sc_context.gd")
const ACCOUNT := preload("res://scripts/starchess/sc_account_panel.gd")

var _pass := 0
var _fail := 0


func _ok(cond: bool, what: String) -> void:
	if cond:
		_pass += 1
		print("PASS  " + what)
	else:
		_fail += 1
		print("FAIL  " + what)


func _req(method: int, path: String, body: Variant = null, token := "") -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = 8.0
	add_child(http)
	var headers := PackedStringArray(["Content-Type: application/json"])
	if not token.is_empty():
		headers.append("Authorization: Bearer " + token)
	var payload := "" if body == null else JSON.stringify(body)
	var err := http.request(ACCOUNT.api_base() + path, headers, method, payload)
	if err != OK:
		http.queue_free()
		return {}
	var res: Array = await http.request_completed
	http.queue_free()
	var code := int(res[1])
	var raw := (res[3] as PackedByteArray).get_string_from_utf8()
	if code == 0:
		print("[http] " + path + " result=" + str(res[0]) + " raw_len=" + str(raw.length()))
	var parsed: Variant = JSON.parse_string(raw)
	var d: Dictionary = parsed as Dictionary if typeof(parsed) == TYPE_DICTIONARY else {}
	d["_status"] = code
	return d


func _ready() -> void:
	_ok(CLIENT != null and BATTLE != null, "sc_battle.gd / sc_online_client.gd 编译通过")
	if OS.get_environment("STAR_CHESS_ONLINE_VERIFY").strip_edges() != "1":
		print("RESULT pass=%d fail=%d (skip live)" % [_pass, _fail])
		get_tree().quit(0 if _fail == 0 else 1)
		return
	var login_id := "gdv%d" % (Time.get_ticks_msec() % 100000)
	var reg := await _req(HTTPClient.METHOD_POST, "/register", {
		"login_id": login_id, "display_id": "验证%d" % (Time.get_ticks_msec() % 900 + 100),
		"password": "password123", "invite": OS.get_environment("STAR_CHESS_TEST_INVITE")})
	var token := str(reg.get("token", ""))
	_ok(not token.is_empty(), "注册测试账号")
	var room := await _req(HTTPClient.METHOD_POST, "/lobby/rooms/create", {"mode": "casual", "ai_fill": true, "name": "引擎验证"}, token)
	var room_d: Dictionary = room.get("room", {}) as Dictionary if typeof(room.get("room", null)) == TYPE_DICTIONARY else {}
	var code := str(room_d.get("code", ""))
	_ok(not code.is_empty(), "创建房间 " + code)
	var st := await _req(HTTPClient.METHOD_POST, "/lobby/rooms/start", {}, token)
	_ok(bool(st.get("ok", false)), "房主开始对局")
	if code.is_empty():
		print("RESULT pass=%d fail=%d" % [_pass, _fail])
		get_tree().quit(1)
		return
	CONTEXT.account_token = token
	var c: Node = CLIENT.new()
	add_child(c)
	var got: Array = []
	c.state_received.connect(func(s: Dictionary): got.append(s))
	c.request_failed.connect(func(k: String, m: String): print("[client-fail] " + k + " " + m))
	c.start(code)
	var t0 := Time.get_ticks_msec()
	while got.is_empty() and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
		await get_tree().create_timer(0.05).timeout
	_ok(not got.is_empty(), "客户端收到服务器对局状态")
	if not got.is_empty():
		var s0: Dictionary = got[0]
		_ok(typeof(s0.get("seats", null)) == TYPE_ARRAY and (s0["seats"] as Array).size() == 6, "状态含 6 席")
		var me: Dictionary = s0.get("me", {}) as Dictionary if typeof(s0.get("me", null)) == TYPE_DICTIONARY else {}
		var ph := str(me.get("phase", ""))
		_ok(ph == "PREP" or ph == "QUEUE", "本人阶段来自服务器：" + ph)
		c.request_fleet(1, {"units": [], "supports": [], "tactics": [], "kit": {}, "commander": {}, "level": 1, "round": 1})
		await get_tree().create_timer(1.8).timeout
		_ok(int(c.last_ok_ms) > 0, "轮询心跳正常")
	c.stop()
	var lv := await _req(HTTPClient.METHOD_POST, "/match/leave", {"code": code}, token)
	_ok(bool(lv.get("ok", false)), "主动退出（弃权）接口可用")
	print("RESULT pass=%d fail=%d" % [_pass, _fail])
	get_tree().quit(0 if _fail == 0 else 1)
