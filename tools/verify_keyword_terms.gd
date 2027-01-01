extends SceneTree

## 星舰万象棋 · 王者关键词残留自检
## 遍历 scripts 下的 .gd 源码：跳过注释与 ref_name（王者原型参考名）字段，
## 确认玩家可见文案里不再出现王者口径关键词。

const ROOTS := ["res://scripts/data", "res://scripts/starchess", "res://scripts/ui", "res://scripts/core"]
const BANNED := ["登场", "整备", "开团", "牺牲", "古币", "阿科米亚", "战术牌", "锦囊", "闪现", "棋手", "天赋", "上阵人数", "觉醒", "英雄", "凯旋", "败阵", "退场"]

var _pass := 0
var _fail := 0
var _scanned := 0
var _hits: Array[String] = []
var _ref_re := RegEx.new()


func _init() -> void:
	_ref_re.compile("\"ref_name\"\\s*:\\s*\"(?:[^\"\\\\]|\\\\.)*\"")
	_run.call_deferred()


func _ok(cond: bool, label: String) -> void:
	if cond:
		_pass += 1
		print("PASS  " + label)
	else:
		_fail += 1
		print("FAIL  " + label)


func _run() -> void:
	for root in ROOTS:
		_scan_dir(root)
	_ok(_scanned > 0, "已扫描 .gd 文件 %d 个" % _scanned)
	_ok(_hits.is_empty(), "玩家可见文案无王者关键词残留（命中 %d 处）" % _hits.size())
	for h in _hits:
		print("  HIT " + h)
	print("KEYWORD_TERMS RESULT passed=%d failed=%d" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


func _scan_dir(path: String) -> void:
	var d := DirAccess.open(path)
	if d == null:
		return
	d.list_dir_begin()
	var entry := d.get_next()
	while entry != "":
		if entry.begins_with("."):
			entry = d.get_next()
			continue
		var full := path.path_join(entry)
		if d.current_is_dir():
			_scan_dir(full)
		elif entry.ends_with(".gd"):
			_scan_file(full)
		entry = d.get_next()
	d.list_dir_end()


func _scan_file(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	_scanned += 1
	var line_no := 0
	while not f.eof_reached():
		line_no += 1
		var line := f.get_line()
		if line.strip_edges().begins_with("#"):
			continue
		var cleaned := _ref_re.sub(line, "", true)
		cleaned = _strip_comment(cleaned)
		for word: String in BANNED:
			if cleaned.contains(word):
				_hits.append("%s:%d [%s]" % [path.replace("res://", ""), line_no, word])
				break
	f.close()


func _strip_comment(line: String) -> String:
	var out := ""
	var in_str := false
	var escaped := false
	for i in line.length():
		var c := line[i]
		if in_str:
			out += c
			if escaped:
				escaped = false
			elif c == "\\":
				escaped = true
			elif c == "\"":
				in_str = false
		else:
			if c == "\"":
				in_str = true
				out += c
			elif c == "#":
				break
			else:
				out += c
	return out
