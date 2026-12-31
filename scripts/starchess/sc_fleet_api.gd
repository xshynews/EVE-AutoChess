extends Node

## 星舰万象棋 · 舰队构成网络客户端
## [WHY] 不写 class_name / autoload（热更铁律）；调用方 preload 本路径，new() 后 add_child 使用。
## [口径] 服务器接口前缀 /design/api/game（见 星舰万象棋设计台/server.js 的 handleFleetPlans）；
##        api_base 沿用 sc_account_panel.gd 的 STAR_CHESS_API_BASE 测试钩子，登录态读 CONTEXT.account_token。

const CONTEXT := preload("res://scripts/starchess/sc_context.gd")
const ACCOUNT := preload("res://scripts/starchess/sc_account_panel.gd")
const Share := preload("res://scripts/starchess/sc_fleet_share.gd")

const DEFAULT_TIMEOUT := 12.0


func api_base() -> String:
	return ACCOUNT.api_base()


func _auth_headers(with_auth: bool) -> PackedStringArray:
	var headers := PackedStringArray()
	if with_auth and not CONTEXT.account_token.is_empty():
		headers.append("Authorization: Bearer " + CONTEXT.account_token)
	return headers


static func _net_error(result: int) -> String:
	match result:
		HTTPRequest.RESULT_TIMEOUT:
			return "连接服务器超时，请检查网络后重试"
		HTTPRequest.RESULT_CANT_RESOLVE, HTTPRequest.RESULT_CANT_CONNECT:
			return "无法连接服务器，请检查网络后重试"
		HTTPRequest.RESULT_NO_RESPONSE:
			return "服务器没有响应，请稍后重试"
		_:
			return "网络异常，请稍后重试（%d）" % result


## 通用请求。返回 {ok, status, data, error}；HTTP 非 2xx 也返回 ok=false 并带服务端 error。
func _request(method: int, path: String, body: Variant = null, with_auth: bool = true, timeout: float = DEFAULT_TIMEOUT) -> Dictionary:
	if not is_inside_tree():
		return {"ok": false, "status": 0, "data": null, "error": "网络客户端未加入场景树"}
	var http := HTTPRequest.new()
	http.timeout = timeout
	add_child(http)
	var headers := _auth_headers(with_auth)
	var body_text := ""
	if body != null:
		headers.append("Content-Type: application/json")
		body_text = JSON.stringify(body)
	var err := http.request(api_base() + path, headers, method, body_text)
	if err != OK:
		http.queue_free()
		return {"ok": false, "status": 0, "data": null, "error": "网络请求发起失败（%s）" % error_string(err)}
	var res: Array = await http.request_completed
	if is_instance_valid(http):
		http.queue_free()
	var result := int(res[0])
	var code := int(res[1])
	var raw: PackedByteArray = res[3]
	var data: Variant = null
	if raw.size() > 0:
		data = JSON.parse_string(raw.get_string_from_utf8())
	if result != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "status": code, "data": data, "error": _net_error(result)}
	if code < 200 or code >= 300:
		var msg := ""
		if typeof(data) == TYPE_DICTIONARY:
			msg = str((data as Dictionary).get("error", ""))
		if msg.is_empty():
			msg = "请求失败（%d）" % code
		return {"ok": false, "status": code, "data": data, "error": msg}
	return {"ok": true, "status": code, "data": data, "error": ""}


## GET /fleet-plans 玩家推荐列表（按热度降序）。query 可含 commander/ship/support/effect/q。
func list_plans(query: Dictionary = {}) -> Dictionary:
	var pairs := PackedStringArray()
	for k in ["commander", "ship", "support", "effect", "q"]:
		var v := str(query.get(k, "")).strip_edges()
		if not v.is_empty():
			pairs.append("%s=%s" % [k, v.uri_encode()])
	var path := "/fleet-plans"
	if not pairs.is_empty():
		path += "?" + "&".join(pairs)
	return await _request(HTTPClient.METHOD_GET, path, null, true)


## GET /fleet-plans/code/{code} 按分享码取完整构成。
func get_by_code(raw_code: String) -> Dictionary:
	var code := Share.normalize_code(raw_code)
	if not Share.is_valid_code(code):
		return {"ok": false, "status": 0, "data": null, "error": "构成分享码格式不对", "invalid_code": true}
	return await _request(HTTPClient.METHOD_GET, "/fleet-plans/code/%s" % code, null, true)


## POST /fleet-plans/code/{code}/apply 应用并尝试计 1 次热度（未登录可调用但不计）。
func apply_code(raw_code: String) -> Dictionary:
	var code := Share.normalize_code(raw_code)
	if not Share.is_valid_code(code):
		return {"ok": false, "status": 0, "data": null, "error": "构成分享码格式不对", "invalid_code": true}
	return await _request(HTTPClient.METHOD_POST, "/fleet-plans/code/%s/apply" % code, null, true)


## POST /fleet-plans 投稿/更新自己的构成（同 local_id 复用原分享码）。
func submit_plan(local_id: String, plan: Dictionary) -> Dictionary:
	if CONTEXT.account_token.is_empty():
		return {"ok": false, "status": 401, "data": null, "error": "请先登录游戏账号"}
	return await _request(HTTPClient.METHOD_POST, "/fleet-plans", {"local_id": local_id, "plan": plan}, true)
