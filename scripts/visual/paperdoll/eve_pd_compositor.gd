extends Node
class_name EvePdCompositor

## EVE PaperDoll A/B 乒乓 GPU 纹理合成器。
## 4 个通道（diffuse / specular / normal / mask）并行乒乓推进，烘焙完成后转为静态 ImageTexture，
## 角色渲染期间零每帧合成开销；D3D12 与 GLES3 逐像素一致。

const COMP_SHADER := preload("res://scripts/visual/paperdoll/pd_composite.gdshader")


class _PingPongChannel:
	var vp_a: SubViewport
	var vp_b: SubViewport
	var mat_a: ShaderMaterial
	var mat_b: ShaderMaterial
	var cur_is_a := true # cur = 上一次写入（本轮作为 dst_tex 读取）
	var steps: Array = []
	var cursor := 0
	var size := Vector2i(1024, 512)
	var gen_mips := true

	func setup(parent: Node, w: int, h: int, mips: bool) -> void:
		size = Vector2i(w, h)
		gen_mips = mips
		vp_a = _make_vp(parent, w, h)
		vp_b = _make_vp(parent, w, h)
		mat_a = _attach_quad(vp_a, w, h)
		mat_b = _attach_quad(vp_b, w, h)

	func _make_vp(parent: Node, w: int, h: int) -> SubViewport:
		var vp := SubViewport.new()
		vp.size = Vector2i(w, h)
		vp.transparent_bg = true
		vp.handle_input_locally = false
		vp.gui_disable_input = true
		vp.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		vp.disable_3d = true
		parent.add_child(vp)
		return vp

	func _attach_quad(vp: SubViewport, w: int, h: int) -> ShaderMaterial:
		var cr := ColorRect.new()
		cr.position = Vector2.ZERO
		cr.size = Vector2(w, h)
		cr.color = Color.WHITE
		var m := ShaderMaterial.new()
		m.shader = COMP_SHADER
		cr.material = m
		vp.add_child(cr)
		return m

	func resize(w: int, h: int) -> void:
		if size.x == w and size.y == h:
			return
		size = Vector2i(w, h)
		for vp in [vp_a, vp_b]:
			vp.size = size
			var cr := vp.get_child(0) as ColorRect
			if cr != null:
				cr.size = Vector2(w, h)

	func has_more() -> bool:
		return cursor < steps.size()

	func queue_next(stub_tex: Texture2D) -> void:
		var st: Dictionary = steps[cursor]
		cursor += 1
		var target_vp := vp_b if cur_is_a else vp_a
		var target_mat := mat_b if cur_is_a else mat_a
		var read_vp := vp_a if cur_is_a else vp_b
		_apply_step(target_mat, read_vp.get_texture(), st, stub_tex, size)
		target_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		cur_is_a = not cur_is_a

	func finish_texture() -> ImageTexture:
		var read_vp := vp_a if cur_is_a else vp_b
		var img := read_vp.get_texture().get_image()
		if img == null or img.is_empty():
			img = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
			img.fill(Color(0.5, 0.5, 1.0, 0.0) if not gen_mips else Color(0.5, 0.5, 0.5, 1.0))
		if img.get_format() != Image.FORMAT_RGBA8:
			img.convert(Image.FORMAT_RGBA8)
		if gen_mips:
			img.generate_mipmaps()
		return ImageTexture.create_from_image(img)

	func _apply_step(m: ShaderMaterial, dst: Texture2D, st: Dictionary, stub: Texture2D, sz: Vector2i) -> void:
		m.set_shader_parameter("dst_tex", dst)
		m.set_shader_parameter("op_mode", int(st.get("op", 0)))
		m.set_shader_parameter("texel_size", Vector2(1.0 / maxf(1.0, float(sz.x)), 1.0 / maxf(1.0, float(sz.y))))
		var sr: Array = st.get("subrect", [0.0, 0.0, 1.0, 1.0])
		m.set_shader_parameter("subrect_uv", Vector4(sr[0], sr[1], sr[2], sr[3]))
		var suv: Array = st.get("source_uvs", [0.0, 0.0, 1.0, 1.0])
		m.set_shader_parameter("source_uvs", Vector4(suv[0], suv[1], suv[2], suv[3]))
		var cc: Array = st.get("clear_color", [0.0, 0.0, 0.0, 0.0])
		m.set_shader_parameter("clear_color", Color(cc[0], cc[1], cc[2], cc[3]))

		var src_e: Dictionary = st.get("src", {})
		var mask_e: Dictionary = st.get("mask", {})
		var zone_e: Dictionary = st.get("zone", {})
		var ov_e: Dictionary = st.get("overlay", {})

		m.set_shader_parameter("src_tex", _tex_or(src_e, stub))
		m.set_shader_parameter("mask_tex", _tex_or(mask_e, stub))
		m.set_shader_parameter("zone_tex", _tex_or(zone_e, stub))
		m.set_shader_parameter("overlay_tex", _tex_or(ov_e, stub))

		m.set_shader_parameter("src_rev_uv", _cutout(src_e))
		m.set_shader_parameter("mask_rev_uv", _cutout(mask_e))
		m.set_shader_parameter("zone_rev_uv", _cutout(zone_e))
		m.set_shader_parameter("overlay_rev_uv", _cutout(ov_e))

		m.set_shader_parameter("src_l8", bool(src_e.get("l8", false)))
		m.set_shader_parameter("src_l8a8", bool(src_e.get("l8a8", false)))
		m.set_shader_parameter("mask_l8", bool(mask_e.get("l8", false)))
		m.set_shader_parameter("mask_l8a8", bool(mask_e.get("l8a8", false)))
		m.set_shader_parameter("zone_l8", bool(zone_e.get("l8", false)))

		m.set_shader_parameter("blit_as_normal", bool(st.get("blit_as_normal", false)))
		m.set_shader_parameter("use_mask", bool(st.get("use_mask", false)))
		m.set_shader_parameter("mult_alpha", bool(st.get("mult_alpha", false)))
		m.set_shader_parameter("skip_alpha", bool(st.get("skip_alpha", false)))
		m.set_shader_parameter("add_alpha", bool(st.get("add_alpha", false)))
		m.set_shader_parameter("use_alpha_test", bool(st.get("use_alpha_test", false)))
		m.set_shader_parameter("strength", float(st.get("strength", 1.0)))
		m.set_shader_parameter("alpha_mult", float(st.get("alpha_mult", 1.0)))

		var cols: Array = st.get("colors", [[0.5, 0.5, 0.5, 1.0], [0.5, 0.5, 0.5, 1.0], [0.5, 0.5, 0.5, 1.0]])
		m.set_shader_parameter("color1", _col(cols, 0))
		m.set_shader_parameter("color2", _col(cols, 1))
		m.set_shader_parameter("color3", _col(cols, 2))

		var pat_id := String(st.get("pattern", ""))
		if not pat_id.is_empty():
			var pt := EvePdCatalog.get_pattern_texture(pat_id)
			m.set_shader_parameter("pattern_tex", pt if pt != null else stub)
			var pc: Array = st.get("pattern_colors", [])
			m.set_shader_parameter("pattern_color1", _col(pc, 0))
			m.set_shader_parameter("pattern_color2", _col(pc, 1))
			m.set_shader_parameter("pattern_color3", _col(pc, 2))
			var px: Array = st.get("pattern_transform", [0.0, 0.0, 1.0, 1.0])
			m.set_shader_parameter("pattern_transform", Vector4(px[0], px[1], px[2], px[3]))
			m.set_shader_parameter("pattern_rotation", float(st.get("pattern_rotation", 0.0)))

	func _tex_or(entry: Dictionary, fb: Texture2D) -> Texture2D:
		if entry.is_empty():
			return fb
		var t := EvePdCatalog.load_texture(String(entry.get("path", "")))
		return t if t != null else fb

	func _cutout(entry: Dictionary) -> Vector4:
		var c: Array = entry.get("cutout", [0.0, 0.0, 1.0, 1.0])
		if c.size() >= 4:
			return Vector4(float(c[0]), float(c[1]), float(c[2]), float(c[3]))
		return Vector4(0.0, 0.0, 1.0, 1.0)

	func _col(arr: Array, idx: int) -> Color:
		if idx < arr.size() and arr[idx] is Array and (arr[idx] as Array).size() >= 4:
			var c: Array = arr[idx]
			return Color(float(c[0]), float(c[1]), float(c[2]), float(c[3]))
		return Color(0.5, 0.5, 0.5, 1.0)


var _channels: Dictionary = {}
var _stub: Texture2D = null
var _busy_gen := 0


func _release_channels() -> void:
	for ch in _channels.values():
		for vp in [ch.vp_a, ch.vp_b]:
			if is_instance_valid(vp) and not vp.is_queued_for_deletion():
				vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
				vp.queue_free()
	_channels.clear()


func _exit_tree() -> void:
	cancel()


func cancel() -> void:
	_busy_gen += 1
	_release_channels()


func _ensure_channels(color_size: Vector2i, mask_size: Vector2i) -> void:
	if _stub == null:
		var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.0, 0.0, 0.0, 0.0))
		_stub = ImageTexture.create_from_image(img)
	if _channels.is_empty():
		for k in ["diffuse", "specular", "normal", "mask"]:
			var ch := _PingPongChannel.new()
			var sz := mask_size if k == "mask" else color_size
			ch.setup(self, sz.x, sz.y, k != "mask")
			_channels[k] = ch
	else:
		for k in ["diffuse", "specular", "normal", "mask"]:
			var sz := mask_size if k == "mask" else color_size
			(_channels[k] as _PingPongChannel).resize(sz.x, sz.y)


## 异步烘焙 4 张图集贴图，返回 {"diffuse": ImageTexture, "specular": ..., "normal": ..., "mask": ...}。
func bake_all(step_map: Dictionary, color_size: Vector2i = Vector2i(1024, 512), mask_size: Vector2i = Vector2i(512, 256)) -> Dictionary:
	_busy_gen += 1
	var my_gen := _busy_gen
	if not is_inside_tree():
		return _make_fallback(color_size, mask_size)
	if DisplayServer.get_name() == "headless":
		return _make_fallback(color_size, mask_size)

	_ensure_channels(color_size, mask_size)
	for k in ["diffuse", "specular", "normal", "mask"]:
		var ch := _channels[k] as _PingPongChannel
		ch.steps = step_map.get(k, [])
		ch.cursor = 0
		ch.cur_is_a = true

	while true:
		if my_gen != _busy_gen or not is_inside_tree():
			return {}
		var any := false
		for k in ["diffuse", "specular", "normal", "mask"]:
			var ch := _channels[k] as _PingPongChannel
			if ch.has_more():
				ch.queue_next(_stub)
				any = true
		if not any:
			break
		await RenderingServer.frame_post_draw
		if not is_instance_valid(self) or not is_inside_tree() or is_queued_for_deletion():
			return {}

	if my_gen != _busy_gen or not is_inside_tree():
		return {}
	var out := {}
	for k in ["diffuse", "specular", "normal", "mask"]:
		out[k] = (_channels[k] as _PingPongChannel).finish_texture()
	_release_channels()
	return out


func _make_fallback(color_size: Vector2i, mask_size: Vector2i) -> Dictionary:
	var out := {}
	for k in ["diffuse", "specular", "normal", "mask"]:
		var sz := mask_size if k == "mask" else color_size
		var img := Image.create(sz.x, sz.y, false, Image.FORMAT_RGBA8)
		if k == "normal":
			img.fill(Color(0.5, 0.5, 1.0, 0.0))
		elif k == "mask":
			img.fill(Color(1.0, 1.0, 1.0, 1.0))
		elif k == "specular":
			img.fill(Color(0.25, 0.25, 0.25, 0.35))
		else:
			img.fill(Color(0.65, 0.52, 0.44, 1.0))
		out[k] = ImageTexture.create_from_image(img)
	return out
