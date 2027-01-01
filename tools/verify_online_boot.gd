extends Node
## 联机模式启动冒烟：sc_battle 在 online_mode 下能进入服务器驱动流程（不本地倒计时/开战）。
## 跑法：godot --headless --path . res://tools/verify_online_boot.tscn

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


func _ready() -> void:
	CONTEXT.reset()
	CONTEXT.online_mode = true
	CONTEXT.online_role = "host"
	CONTEXT.online_slot = 0
	CONTEXT.online_room_code = "BOOT01"
	CONTEXT.online_room_mode = "casual"
	CONTEXT.online_ai_fill = true
	CONTEXT.online_members = [{"user_id": "boot_u1"}, {"user_id": "boot_u2"}]
	CONTEXT.online_user_id = "boot_u1"
	CONTEXT.account_token = "dummy"
	var scene: Node = BATTLE_SCENE.instantiate()
	add_child(scene)
	await get_tree().create_timer(1.2).timeout
	_ok(scene._online_active == true, "online_active 生效")
	_ok(scene._online_client != null, "HTTP 客户端已挂载")
	_ok(str(scene._online_phase) == "QUEUE", "初始阶段 QUEUE（未配对不本地开战）：" + str(scene._online_phase))
	_ok(not scene.fighting, "未本地开战")
	_ok(scene._online_wait_label != null and scene._online_wait_label.visible, "等待提示可见")
	_ok(float(scene.time_left) > 0.0, "匹配中倒计时冻结")
	scene.queue_free()
	await get_tree().process_frame
	print("RESULT pass=%d fail=%d" % [_pass, _fail])
	get_tree().quit(0 if _fail == 0 else 1)
