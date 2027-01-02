extends Node2D

## 艾玛皇权流星动效：金色流星从皇权纪念碑顶端飞向被赋予等级的舰船。
## 主色调黄色：外层宽淡光晕 + 中层暖金光束 + 中央亮白核心，拖尾向尾部渐隐，抵达后扩散金环与 +N 等级提示。

## 流星真正飞到目标（t 越过 FLY_TIME）时发出，供战斗场景在该刻放开被压住的等级显示。
signal meteor_landed(target_id: int, amount: int)

var _arena: Node = null
var _meteors: Array[Dictionary] = []
var _font: Font = null

const FLY_TIME := 0.62
const FADE_TIME := 0.68


func setup(arena_node: Node) -> void:
	_arena = arena_node
	_font = ThemeDB.fallback_font


func _ready() -> void:
	z_index = 35


## items: [{ "visual": Node (EveShipVisual), "world": Vector3, "amount": int }]
func play_meteors(from_world: Vector3, items: Array, base_delay := 0.0, stagger := 0.16) -> void:
	if from_world == Vector3.INF or items.is_empty():
		return
	for i in items.size():
		var it: Dictionary = items[i]
		_meteors.append({
			"t": -(base_delay + i * stagger),
			"from_world": from_world,
			"visual": it.get("visual", null),
			"to_world": it.get("world", Vector3.INF),
			"amount": maxi(1, int(it.get("amount", 1))),
			"target_id": int(it.get("target_id", -1)),
			"hit": false,
		})
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	if _meteors.is_empty():
		set_process(false)
		return
	for i in range(_meteors.size() - 1, -1, -1):
		var m: Dictionary = _meteors[i]
		m["t"] = float(m["t"]) + delta
		if not bool(m["hit"]) and float(m["t"]) >= FLY_TIME:
			m["hit"] = true
			meteor_landed.emit(int(m.get("target_id", -1)), int(m.get("amount", 0)))
		if float(m["t"]) > FLY_TIME + FADE_TIME:
			_meteors.remove_at(i)
	queue_redraw()


func _project(world_pos: Vector3) -> Vector2:
	if _arena == null or not is_instance_valid(_arena) or _arena.get("camera") == null:
		return Vector2(-99999.0, -99999.0)
	var cam: Camera3D = _arena.get("camera")
	if not is_instance_valid(cam) or not cam.is_inside_tree():
		return Vector2(-99999.0, -99999.0)
	if not world_pos.is_finite() or cam.is_position_behind(world_pos):
		return Vector2(-99999.0, -99999.0)
	var local := cam.unproject_position(world_pos)
	return get_global_transform_with_canvas().affine_inverse() * local


func _target_world(m: Dictionary) -> Vector3:
	var visual: Variant = m.get("visual", null)
	if is_instance_valid(visual) and visual is Node and visual.is_inside_tree() and visual.has_method("fx_center_world"):
		return visual.fx_center_world()
	return m.get("to_world", Vector3.INF)


static func _bez(p0: Vector2, p1: Vector2, p2: Vector2, u: float) -> Vector2:
	var inv := 1.0 - u
	return p0 * (inv * inv) + p1 * (2.0 * inv * u) + p2 * (u * u)


static func _ease_out(p: float) -> float:
	return 1.0 - pow(1.0 - clampf(p, 0.0, 1.0), 3.0)


func _draw() -> void:
	for m: Dictionary in _meteors:
		var t: float = float(m["t"])
		if t < 0.0:
			continue
		var p0 := _project(m["from_world"])
		var p2 := _project(_target_world(m))
		if not p0.is_finite() or not p2.is_finite():
			continue
		if p0.x < -9000.0 or p2.x < -9000.0 or (p0.distance_to(p2) < 8.0 and t < FLY_TIME):
			continue
		# 发射点金色蓄光脉冲（前几颗流星出发时照亮皇权碑顶）
		if t < 0.55:
			var lt := 1.0 - t / 0.55
			draw_circle(p0, 34.0 * (1.15 - lt * 0.4), Color(1.0, 0.80, 0.28, 0.10 * lt))
			draw_circle(p0, 16.0 * (1.1 - lt * 0.3), Color(1.0, 0.88, 0.50, 0.24 * lt))

		var dist := p0.distance_to(p2)
		var ctrl := (p0 + p2) * 0.5 + Vector2(0.0, -minf(165.0, dist * 0.24))

		if t <= FLY_TIME:
			var r := clampf(t / FLY_TIME, 0.0, 1.0)
			# 加速下坠的流星头：前段缓、后段快
			var head_u := 0.32 * r + 0.68 * r * r
			var tail_u := maxf(0.0, head_u - 0.38)
			const SEGS := 26
			var pts := PackedVector2Array()
			for k in range(SEGS + 1):
				# k=0 尾部末端，k=SEGS 流星头
				var u := lerpf(tail_u, head_u, float(k) / float(SEGS))
				pts.append(_bez(p0, ctrl, p2, u))

			# ① 外层大范围柔和黄光（四周淡）
			for k in range(SEGS):
				var f := float(k) / float(SEGS - 1)
				draw_line(pts[k], pts[k + 1], Color(1.0, 0.70, 0.15, 0.085 * f * f), lerpf(4.0, 44.0, f), true)
			# ② 中层暖金色光带
			for k in range(SEGS):
				var f := float(k) / float(SEGS - 1)
				draw_line(pts[k], pts[k + 1], Color(1.0, 0.83, 0.28, 0.34 * f), lerpf(2.0, 17.0, f), true)
			# ③ 中央高亮亮核（中间高亮，向尾部渐淡）
			for k in range(SEGS):
				var f := float(k) / float(SEGS - 1)
				draw_line(pts[k], pts[k + 1], Color(1.0, 0.97, 0.80, 0.95 * pow(f, 0.8)), lerpf(0.8, 4.6, f), true)

			# 流星头高亮金球与细碎星火
			var hp: Vector2 = pts[SEGS]
			draw_circle(hp, 26.0, Color(1.0, 0.80, 0.25, 0.10))
			draw_circle(hp, 14.0, Color(1.0, 0.88, 0.45, 0.30))
			draw_circle(hp, 6.5, Color(1.0, 0.95, 0.75, 0.88))
			draw_circle(hp, 2.8, Color(1.0, 0.99, 0.92, 1.0))
			for sp in 5:
				var su := clampf(head_u - 0.04 - float(sp) * 0.045, tail_u, 1.0)
				var spos := _bez(p0, ctrl, p2, su)
				var off := sin(float(sp) * 12.7 + t * 31.0) * (3.0 + sp * 1.6)
				var dir := (p2 - p0).normalized() if dist > 1.0 else Vector2.RIGHT
				var perp := Vector2(-dir.y, dir.x)
				draw_circle(spos + perp * off, maxf(0.8, 2.2 - sp * 0.3), Color(1.0, 0.88, 0.42, 0.55 - sp * 0.09))
		else:
			# 抵达：金色扩散环 + 暖黄闪光 + 上浮 +N 等级提示
			var p := clampf((t - FLY_TIME) / FADE_TIME, 0.0, 1.0)
			var fade := 1.0 - p
			var ring_r := 10.0 + 58.0 * _ease_out(p)
			draw_circle(p2, 34.0 * (1.0 - p * 0.55), Color(1.0, 0.82, 0.30, 0.32 * fade * fade))
			draw_arc(p2, ring_r, 0.0, TAU, 56, Color(1.0, 0.88, 0.42, 0.85 * fade), 3.2 * fade + 0.8, true)
			if p < 0.55:
				var pr := p / 0.55
				draw_arc(p2, 8.0 + 28.0 * pr, 0.0, TAU, 40, Color(1.0, 0.95, 0.70, 0.55 * (1.0 - pr)), 2.0, true)
			if _font != null:
				var label := "+%d" % int(m["amount"])
				var pos := p2 + Vector2(0.0, -18.0 - 34.0 * _ease_out(p))
				draw_string_outline(_font, pos, label, HORIZONTAL_ALIGNMENT_CENTER, -1, 20, 5, Color(0.08, 0.05, 0.01, 0.85 * fade))
				draw_string(_font, pos, label, HORIZONTAL_ALIGNMENT_CENTER, -1, 20, Color(1.0, 0.90, 0.48, fade))
