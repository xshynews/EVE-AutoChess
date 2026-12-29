extends RefCounted

## 星舰万象棋 —— 场景间传参单例。
##
## [WHY] Godot 的 change_scene_to_file() 带不了参数，
##   而大厅选的指挥官 / 玩家人数必须传给对局场景。
##
## [WHY 用 static var 而不是 autoload] ⚠️ 这是踩过的坑，别改回去：
##   autoload 的名字在**引擎启动那一刻**就定死了，
##   `load_resource_pack()` 只挂文件系统，**不重新注册 autoload**。
##   ⇒ 老客户端（完整包里没有这个 autoload）加载到引用它的脚本时，
##     GDScript 编译期直接报 `Identifier "ScContext" not declared`
##     ⇒ 整个脚本加载失败 ⇒ **黑屏**。
##
##   这就是 2026-11-07 的 b39 事故（见 docs/事故-b39黑屏-2026-11-07.md），
##   也是 tools/check_hotfix_safe.py 那道闸门存在的原因。
##
##   `static var` 是类内状态，**不依赖引擎注册表**，
##   纯脚本随 pck 热更即可生效 —— 老客户端也能安全拿到。
##
## [⚠️ 刻意不写 class_name] 全局类表（`.godot/global_script_class_cache.cfg`）
##   同样是**引擎启动时**读的，和 autoload 一个毛病。
##   所以这里不注册全局名，使用方一律走路径 preload：
##
##       const Context := preload("res://scripts/starchess/sc_context.gd")
##       Context.commander_index = 3
##
##   preload 是**路径解析**，编译期就绑定到文件，不查任何全局表 —— 最安全。

const PLAYER_NAMES := ["星舰V小鱼", "让我取暖", "风住雨停雾散尽", "只在须臾", "你很认真", "无知又无畏"]

static var won := false
static var commander_index: int = 0
static var player_picks: Array = []
static var seed_value: int = 20261101
static var selected_board: String = ""
## 游戏账号会话（P1）。不随 CONTEXT.reset() 清空：切场景/回主菜单仍保持登录。
## account_token 为空 = 未登录（离线单机）。由 sc_account_panel.gd 读写。
static var account_token: String = ""
static var account_user: Dictionary = {}
## P3 联机对局会话（联机大厅 match_started 写入；reset() 清空）。
static var online_mode := false
static var online_role := ""
static var online_slot := 0
static var online_room_code := ""
static var online_room_mode := "casual"
static var online_ai_fill := true
static var online_members: Array = []
static var online_user_id := ""
static var online_rank_label := ""

const BATTLE := "res://scenes/starchess/sc_battle.tscn"


# Live above the outgoing and incoming scenes, below the recording cursor.
# Keep full coverage until scene_changed, even on a cold battle load.
class Transit extends CanvasLayer:
	const SC_ICONS := preload("res://scripts/starchess/sc_icons.gd")
	const VISOR_BOLD := preload("res://assets/fonts/XingjianSansSC-Bold.otf")
	var veil := Control.new()
	var progress := 0.
	var _visor_font: FontVariation
	# 真实加载进度：target_ratio 由加载阶段写入，shown_ratio 平滑追赶并在 100% 停留后再揭开。
	var target_ratio := 0.0
	var shown_ratio := 0.0

	func _ready() -> void:
		layer = 90
		_visor_font = FontVariation.new()
		_visor_font.base_font = VISOR_BOLD
		_visor_font.spacing_glyph = 2
		_visor_font.opentype_features = {"tnum": 1, "kern": 0}
		add_child(veil)
		veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		veil.draw.connect(_paint)

	func _advance(t: float) -> void:
		progress = t
		veil.queue_redraw()

	func _process(delta: float) -> void:
		if not is_equal_approx(shown_ratio, target_ratio):
			if shown_ratio < target_ratio:
				var speed := maxf(1.2, (target_ratio - shown_ratio) * 5.0)
				shown_ratio = minf(target_ratio, shown_ratio + delta * speed)
			else:
				shown_ratio = target_ratio
			veil.queue_redraw()

	func _paint() -> void:
		var area := veil.size
		var closing := progress <= 1.
		var u := clampf(progress, 0., 1.) if closing else clampf(2. - progress, 0., 1.)
		# Silky optical shutter curve with full coverage guaranteed at u >= 0.995 during scene swap.
		var curved := u * u * (3. - 2. * u)
		var shutter := 1. if u >= .995 else smoothstep(0., 1., pow(curved, .82))
		var mid_y := roundf(area.y * .5) + .5
		var half_h := area.y * .5 * shutter
		var bg_col := Color("04080e", 1. if u >= .995 else clampf(.24 + .76 * shutter, 0., 1.))
		if half_h > .5:
			veil.draw_rect(Rect2(0., 0., area.x, half_h + 1.), bg_col, true)
			veil.draw_rect(Rect2(0., area.y - half_h - 1., area.x, half_h + 1.), bg_col, true)
			# Feathered smoked inner optical lip along the moving shutter edges (zero radial bloom).
			if u < .985 and half_h > 20.:
				var lip := minf(26., half_h * .35)
				var c_solid := Color("020509", .46 * (1. - shutter * .5))
				var c_clear := Color("020509", 0.)
				veil.draw_polygon(PackedVector2Array([
					Vector2(0., half_h - lip), Vector2(area.x, half_h - lip),
					Vector2(area.x, half_h), Vector2(0., half_h)
				]), PackedColorArray([c_clear, c_clear, c_solid, c_solid]))
				var bot_y := area.y - half_h
				veil.draw_polygon(PackedVector2Array([
					Vector2(0., bot_y), Vector2(area.x, bot_y),
					Vector2(area.x, bot_y + lip), Vector2(0., bot_y + lip)
				]), PackedColorArray([c_solid, c_solid, c_clear, c_clear]))

		# Precision cryo-ice horizon traces, asymmetric Vernier telemetry ticks & tracked micro-readout.
		var seam_a := sin(PI * clampf(u, 0., 1.))
		if seam_a > .015 or (u > .84):
			var line_a := maxf(seam_a * .84, (.42 if u > .84 else 0.))
			var reach := smoothstep(.02, .74, u)
			var span := area.x * (.28 + .64 * reach)
			var cx := roundf(area.x * .5)
			var top_seam := roundf(half_h) + .5
			var bot_seam := roundf(area.y - half_h) - .5
			var cryo := Color("68b5d6").lerp(Color("eef5fa"), .46)
			var slate := Color("8fa5b6")

			# Tapered 1px horizon seam hairlines.
			for sy: float in ([top_seam, bot_seam] if absf(bot_seam - top_seam) > 1.5 else [mid_y]):
				var x0 := cx - span * .5
				var x3 := cx + span * .5
				var tap := minf(120., span * .18)
				veil.draw_polyline_colors(
					PackedVector2Array([Vector2(x0, sy), Vector2(x0 + tap, sy), Vector2(x3 - tap, sy), Vector2(x3, sy)]),
					PackedColorArray([Color(cryo, 0.), Color(cryo, line_a), Color(cryo, line_a), Color(cryo, 0.)]),
					1.0, false)

			# Left Wing: Dense graduated Vernier scale ticks along the visor seam.
			for ti in 12:
				var major := (ti % 4) == 0
				var tx := roundf(cx - (38. + ti * 26.) * reach) + .5
				var th := 5.5 if major else 2.8
				var ta := line_a * (.78 - ti * .048)
				if ta > .02:
					veil.draw_line(Vector2(tx, top_seam - th), Vector2(tx, top_seam), Color(cryo, ta), 1.0, false)
					if absf(bot_seam - top_seam) > 2.:
						veil.draw_line(Vector2(tx, bot_seam), Vector2(tx, bot_seam + th), Color(cryo, ta * .75), 1.0, false)

			# Right Wing: Asymmetric long-baseline architectural range brackets.
			var stops := [84., 196., 324.]
			for si in stops.size():
				var rx := roundf(cx + float(stops[si]) * reach) + .5
				var ra := line_a * (.76 - si * .18)
				if ra > .02:
					veil.draw_polyline(PackedVector2Array([
						Vector2(rx - 7., top_seam - 5.), Vector2(rx, top_seam - 5.), Vector2(rx, top_seam)
					]), Color(cryo, ra), 1.0, false)
					if absf(bot_seam - top_seam) > 2.:
						veil.draw_polyline(PackedVector2Array([
							Vector2(rx - 7., bot_seam + 5.), Vector2(rx, bot_seam + 5.), Vector2(rx, bot_seam)
						]), Color(cryo, ra * .72), 1.0, false)

			# Center optical aperture diamond & horizontal micro-calipers.
			var r := lerpf(15., 5.5, smoothstep(.14, .96, u))
			var cal_c := Color("eef5fa", line_a * .92)
			veil.draw_polyline(PackedVector2Array([
				Vector2(cx, mid_y - r), Vector2(cx + r, mid_y),
				Vector2(cx, mid_y + r), Vector2(cx - r, mid_y), Vector2(cx, mid_y - r)
			]), cal_c, 1.15, true)
			for side_s: float in [-1., 1.]:
				var bx := cx + side_s * (r + 7.)
				veil.draw_polyline(PackedVector2Array([
					Vector2(bx + side_s * 4., mid_y - 4.), Vector2(bx, mid_y - 4.),
					Vector2(bx, mid_y + 4.), Vector2(bx + side_s * 4., mid_y + 4.)
				]), Color(cryo, line_a * .64), 1.0, false)

		# 加载进度读数：只在幕布紧闭时满亮显示「加载进度 XX%」，到 100% 停留 0.2s 后再随幕布揭开淡出。
		# 不再使用假合拢百分比、「加载中…」跳变或 √ 图标。
		if _visor_font != null:
			var readout_a := smoothstep(.88, 1., u)
			if readout_a > .005:
				var center_x := roundf(area.x * .5)
				var pct_text := "加载进度  %d%%" % clampi(roundi(shown_ratio * 100.), 0, 100)
				var text_pos := Vector2(center_x - 140., mid_y + 48.)
				veil.draw_string_outline(_visor_font, text_pos, pct_text,
						HORIZONTAL_ALIGNMENT_CENTER, 280., 16, 3, Color(0.01, 0.03, 0.06, .92 * readout_a))
				veil.draw_string(_visor_font, text_pos, pct_text,
						HORIZONTAL_ALIGNMENT_CENTER, 280., 16, Color("d8ecf7", readout_a))
				var bar_y := mid_y + 62.
				veil.draw_rect(Rect2(center_x - 104., bar_y, 208., 2.), Color("68b5d6", .26 * readout_a), true)
				var fill_w := 208. * clampf(shown_ratio, 0., 1.)
				if fill_w > 0.5:
					veil.draw_rect(Rect2(center_x - 104., bar_y, fill_w, 2.), Color("b9ecff", .96 * readout_a), true)

	func cross(source: Control, path: String, duration: float) -> void:
		var tree := get_tree()
		set_process(true)
		target_ratio = 0.08
		var close := create_tween()
		close.tween_method(_advance, 0., 1., duration).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN_OUT)
		await close.finished
		if not is_instance_valid(source) or not source.is_inside_tree():
			queue_free()
			return
		# 幕布已紧闭：百分比只跟真实场景加载与首屏资源就绪走。
		progress = 1.
		veil.queue_redraw()
		target_ratio = 0.24
		await tree.process_frame
		await tree.process_frame
		if tree.change_scene_to_file(path) == OK:
			await tree.scene_changed
			var scene := tree.current_scene
			if scene != null and scene.has_method(&"get_entry_progress") and scene.has_method(&"is_entry_ready"):
				# 大厅：接 3D 指挥官与真实头像烘焙的真实完成比例，未就绪前保持黑幕。
				var wait_start := Time.get_ticks_msec()
				while is_instance_valid(scene) and Time.get_ticks_msec() - wait_start < 20000:
					var real_p := clampf(float(scene.call(&"get_entry_progress")), 0., 1.)
					target_ratio = lerpf(0.24, 1.0, real_p)
					veil.queue_redraw()
					if bool(scene.call(&"is_entry_ready")) and real_p >= 0.999:
						break
					await tree.process_frame
			else:
				# 对局等场景：场景树同步加载完成后，再等两帧完成首屏模型/材质构建。
				await tree.process_frame
				await tree.process_frame
				target_ratio = 0.86
				await tree.process_frame
		else:
			push_error("Unable to open " + path)
		# 先推进并完整显示「加载进度  100%」，停留 0.2 秒后再揭开进游戏。
		target_ratio = 1.0
		var cap_start := Time.get_ticks_msec()
		while shown_ratio < 0.999 and Time.get_ticks_msec() - cap_start < 1500:
			veil.queue_redraw()
			await tree.process_frame
		shown_ratio = 1.0
		veil.queue_redraw()
		await tree.create_timer(0.2).timeout
		veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var opening := create_tween()
		opening.tween_method(_advance, 1., 2., .34).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		opening.tween_callback(queue_free)


static func transition(source: Control, path: String, duration := .32) -> void:
	source.get_viewport().gui_release_focus()
	var transit := Transit.new()
	source.get_tree().root.add_child(transit)
	await transit.cross(source, path, duration)


# Both natural settlement and skip publish the final meter before releasing
# the simulator. Keep this ledger on the match, independent of UI visibility.
static func record_result(battle: Node) -> void:
	var sim: EveBattleSimulator = battle.get("_sim")
	if not sim or not sim.finished:
		return
	var ledger: Dictionary = battle.get_meta("match_totals", {
			"round": 0, "wins": 0, "damage": 0., "ships": {}})
	var round_no: int = battle.get("_round")
	if ledger.round >= round_no:
		return
	ledger.round = round_no
	ledger.wins += int(sim.winner_team == 0)
	for row in battle.get("damage").values():
		var id := String(row.key)
		ledger.damage += row.total
		ledger.ships[id] = ledger.ships.get(id, 0.) + row.total
	battle.set_meta("match_totals", ledger)


static func reset() -> void:
	won = false
	commander_index = 0
	player_picks = []
	seed_value = 20261101
	selected_board = ""
	online_mode = false
	online_role = ""
	online_slot = 0
	online_room_code = ""
	online_room_mode = "casual"
	online_ai_fill = true
	online_members = []
	online_user_id = ""
	online_rank_label = ""
