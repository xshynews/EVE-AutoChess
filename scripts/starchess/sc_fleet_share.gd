extends RefCounted

## 星舰万象棋 · 舰队构成分享码文案（沿用王者万象棋格式，换我方抬头）
##
## [格式] 【星舰万象棋】【作者】【构成名】{17位纯数字分享码}【复制构成码后，打开我的构成，点击导入按钮使用】
## [口径] 纯数字码由服务器生成（15–20 位，当前 17 位）；王者码（含【王者万象棋】）导入时直接拒绝。
## [WHY] 不写 class_name / autoload；调用方 preload 本路径。

const GAME_TAG := "星舰万象棋"
const OTHER_GAME_TAG := "王者万象棋"
const GUIDE_TEXT := "复制构成码后，打开我的构成，点击导入按钮使用"
const CODE_MIN_DIGITS := 15
const CODE_MAX_DIGITS := 20


static func is_valid_code(raw: String) -> bool:
	var code := str(raw).strip_edges()
	if code.length() < CODE_MIN_DIGITS or code.length() > CODE_MAX_DIGITS:
		return false
	for i in code.length():
		var ch := code.unicode_at(i)
		if ch < 48 or ch > 57:
			return false
	return true


static func normalize_code(raw: String) -> String:
	return str(raw).strip_edges().replace(" ", "").replace("\n", "").replace("\r", "").replace("\t", "")


static func format_share_text(author: String, plan_name: String, code: String) -> String:
	return "【%s】【%s】【%s】%s【%s】" % [GAME_TAG, author.strip_edges().replace("】", "】】"), plan_name.strip_edges().replace("】", "】】"), normalize_code(code), GUIDE_TEXT]


static func _take_bracket(s: String) -> Array:
	if not s.begins_with("【"):
		return ["", s]
	var end := s.find("】", 1)
	while end >= 0 and s.substr(end, 2) == "】】":
		end = s.find("】", end + 2)
	if end < 0:
		return ["", s]
	return [s.substr(1, end - 1).replace("】】", "】"), s.substr(end + 1)]


## 解析剪贴板文本 / 纯数字码。返回：
## {ok, code, author, name, pure, reason}
## reason ∈ "" / "empty" / "other_game" / "invalid_game" / "invalid_format" / "invalid_code"
static func parse_share_text(text: String) -> Dictionary:
	var s := str(text).strip_edges()
	var fail := {"ok": false, "code": "", "author": "", "name": "", "pure": false, "reason": ""}
	if s.is_empty():
		fail["reason"] = "empty"
		return fail
	if s.begins_with("【%s】" % OTHER_GAME_TAG):
		fail["reason"] = "other_game"
		return fail

	var normalized := normalize_code(s)
	if is_valid_code(normalized):
		fail["ok"] = true
		fail["code"] = normalized
		fail["pure"] = true
		return fail

	var head := "【%s】" % GAME_TAG
	if not s.begins_with(head):
		fail["reason"] = "invalid_game"
		return fail
	var rest := s.substr(head.length())
	var a := _take_bracket(rest)
	var author := str(a[0]).strip_edges()
	rest = str(a[1])
	var b := _take_bracket(rest)
	var plan_name := str(b[0]).strip_edges()
	rest = str(b[1])
	if plan_name.is_empty():
		fail["reason"] = "invalid_format"
		return fail
	var n := 0
	while n < rest.length():
		var ch := rest.unicode_at(n)
		if ch < 48 or ch > 57:
			break
		n += 1
	var code := rest.substr(0, n)
	if not is_valid_code(code):
		fail["reason"] = "invalid_code"
		return fail
	return {"ok": true, "code": code, "author": author, "name": plan_name, "pure": false, "reason": ""}


## 从任意文本里提取我方分享码；没有返回 ""。
static func extract_code(text: String) -> String:
	var parsed := parse_share_text(text)
	return str(parsed.get("code", "")) if bool(parsed.get("ok", false)) else ""
