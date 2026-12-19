extends RefCounted
class_name EvePdCloth

## EVE PaperDoll 原生 XPBD / Verlet 动态布料与发丝物理求解器。
## 特点：
## - 不依赖 GodotPhysics3D SoftBody3D（与项目 Jolt Physics 完全兼容）、零 C#/DLL。
## - 跨 D3D12 (Forward+) 与 GLES3 (Compatibility)：仅对活动自由粒子在 CPU 做平铺 TypedArray 求解，
##   将位移（上半图）与平滑法线（下半图）打包进单张 FORMAT_RGBAH 位移贴图，顶点着色器经 VERTEX_ID 采样。
## - 焊接共点顶点（不撕裂 UV 缝）、按骨架权重 + 测地距离自动生成 NvCloth 风格 max_distance / inv_mass、
##   支持长程 pin tether、AnimDrive、Backstop 与随骨架实时更新的锥形胶囊碰撞体。

const TEX_WIDTH := 128
const WELD_FINE_CELL := 0.0005 # 0.5 mm 精确焊接容差（低面数服装直接模拟）
const PROXY_TRIGGER_VERTS := 950 # 超过该焊点数时自动启用 NvCloth 风格粗代理网格 + 3 邻域 IDW 蒙皮

const SKIP_MESH_TOKENS := [
	"shell_head", "dashape", "button", "zipper", "buckle",
	"eyelash", "eyeshadow", "eyebrow", "eyeball", "eyewet",
	"teeth", "tongue", "tearduct", "glass", "plug",
	"legsshape", "legshape", "handsshape", "feetshape",
	"boxshape", "blashape", "pcubeshape",
]

const SKIP_PART_TOKENS := [
	"bodysuit", "armorsuit", "augmentationsuit", "explorationsuit", "vanguard",
	"pants", "jeans", "shorts", "trouser", "boots", "shoes", "gloves", "bikini",
	"mohawk", "shaved", "bald", "buzz", "braidedbun", "chignon", "ragdoll",
]

const SKIP_CATEGORIES := [
	"head", "hands", "feet", "topinner", "bottominner", "toptight", "bottomtight",
	"topunderwear", "topunderweartucked", "bottomunderwear", "bottomunderweartucked",
	"socks", "sockstucked", "handsinner", "feettucked", "accessories", "makeup",
	"skintone", "skintype", "tattoo", "scars", "beard", "dependants",
]

const PROFILES := {
	"robe": {
		"group": "lower",
		"max_distance": 0.24,
		"stiffness": 0.90,
		"damping": 3.4,
		"gravity_scale": 1.0,
		"wind_scale": 1.25,
		"anim_drive": 0.04,
		"backstop": 0.008,
		"tether_slack": 1.05,
		"normal_blend": 0.28,
		"iterations": 2,
		"pin_offset_y": 0.02,
	},
	"coat": {
		"group": "lower",
		"max_distance": 0.16,
		"stiffness": 0.88,
		"damping": 4.0,
		"gravity_scale": 1.0,
		"wind_scale": 1.10,
		"anim_drive": 0.06,
		"backstop": 0.007,
		"tether_slack": 1.04,
		"normal_blend": 0.35,
		"iterations": 2,
		"pin_offset_y": 0.015,
	},
	"jacket": {
		"group": "lower",
		"max_distance": 0.075,
		"stiffness": 0.92,
		"damping": 5.0,
		"gravity_scale": 0.85,
		"wind_scale": 0.85,
		"anim_drive": 0.12,
		"backstop": 0.006,
		"tether_slack": 1.03,
		"normal_blend": 0.35,
		"iterations": 2,
		"pin_offset_y": -0.01,
	},
	"skirt": {
		"group": "lower",
		"max_distance": 0.16,
		"stiffness": 0.88,
		"damping": 3.8,
		"gravity_scale": 1.0,
		"wind_scale": 1.15,
		"anim_drive": 0.05,
		"backstop": 0.007,
		"tether_slack": 1.04,
		"normal_blend": 0.48,
		"iterations": 2,
		"pin_offset_y": 0.02,
	},
	"hair_long": {
		"group": "upper",
		"max_distance": 0.14,
		"stiffness": 0.90,
		"damping": 4.4,
		"gravity_scale": 0.85,
		"wind_scale": 1.15,
		"anim_drive": 0.08,
		"backstop": 0.0,
		"tether_slack": 1.03,
		"normal_blend": 0.0,
		"iterations": 2,
		"pin_offset_y": 0.095,
	},
	"hair_bob": {
		"group": "upper",
		"max_distance": 0.055,
		"stiffness": 0.92,
		"damping": 5.4,
		"gravity_scale": 0.70,
		"wind_scale": 0.90,
		"anim_drive": 0.14,
		"backstop": 0.0,
		"tether_slack": 1.02,
		"normal_blend": 0.0,
		"iterations": 2,
		"pin_offset_y": 0.09,
	},
}


class _CapsuleDef:
	var group: String = "lower"
	var bone_a: int = -1
	var bone_b: int = -1
	var off_a: Vector3 = Vector3.ZERO
	var off_b: Vector3 = Vector3.ZERO
	var r_a: float = 0.06
	var r_b: float = 0.06
	var wa: Vector3 = Vector3.ZERO
	var wb: Vector3 = Vector3.ZERO


class _ClothMesh:
	var respath: String = ""
	var mesh_name: String = ""
	var profile_name: String = ""
	var is_hair: bool = false
	var group: String = "lower"
	var mi: MeshInstance3D
	var materials: Array[ShaderMaterial] = []

	# 参数
	var stiffness: float = 0.90
	var damping: float = 4.0
	var gravity_scale: float = 1.0
	var wind_scale: float = 1.0
	var anim_drive: float = 0.06
	var backstop: float = 0.007
	var tether_slack: float = 1.04
	var normal_blend: float = 0.45
	var iterations: int = 2

	# Skin bind 缓存
	var bind_bone_idx: PackedInt32Array = PackedInt32Array()
	var bind_inv_poses: Array[Transform3D] = []
	var skin_mats_world: Array[Transform3D] = []
	var used_binds: PackedInt32Array = PackedInt32Array()

	# 仅存储 [0..active_count-1] 自由粒子 + [active_count..sim_count-1] 固定边界环
	var active_count: int = 0
	var sim_count: int = 0
	var rest_pos: PackedVector3Array = PackedVector3Array()
	var rest_nrm: PackedVector3Array = PackedVector3Array()
	var inv_mass: PackedFloat32Array = PackedFloat32Array()
	var max_dist: PackedFloat32Array = PackedFloat32Array()
	var use_backstop: PackedByteArray = PackedByteArray()

	# 每粒子最多 3 根骨骼蒙皮
	var sb0: PackedInt32Array = PackedInt32Array()
	var sb1: PackedInt32Array = PackedInt32Array()
	var sb2: PackedInt32Array = PackedInt32Array()
	var sw0: PackedFloat32Array = PackedFloat32Array()
	var sw1: PackedFloat32Array = PackedFloat32Array()
	var sw2: PackedFloat32Array = PackedFloat32Array()

	# 动态状态（世界空间）
	var pos: PackedVector3Array = PackedVector3Array()
	var prev_pos: PackedVector3Array = PackedVector3Array()
	var target: PackedVector3Array = PackedVector3Array()
	var target_nrm: PackedVector3Array = PackedVector3Array()
	var smooth_nrm: PackedVector3Array = PackedVector3Array()

	# 活动结构边（至少一端为自由粒子）
	var edge_a: PackedInt32Array = PackedInt32Array()
	var edge_b: PackedInt32Array = PackedInt32Array()
	var edge_rest: PackedFloat32Array = PackedFloat32Array()
	var edge_wsum: PackedFloat32Array = PackedFloat32Array()

	# 长程 pin tether（每个自由粒子指向最近固定锚点）
	var tether_idx: PackedInt32Array = PackedInt32Array()
	var tether_dist: PackedFloat32Array = PackedFloat32Array()

	# 活动三角形（用于平滑法线；仅非头发启用）
	var tri_a: PackedInt32Array = PackedInt32Array()
	var tri_b: PackedInt32Array = PackedInt32Array()
	var tri_c: PackedInt32Array = PackedInt32Array()

	# GPU 位移贴图映射（仅映射属于自由粒子的原始表面顶点）
	var tex_rows: int = 1
	var img: Image
	var tex: ImageTexture
	var out_vx: PackedInt32Array = PackedInt32Array()
	var out_vy: PackedInt32Array = PackedInt32Array()
	var out_s0: PackedInt32Array = PackedInt32Array()
	var out_s1: PackedInt32Array = PackedInt32Array()
	var out_s2: PackedInt32Array = PackedInt32Array()
	var out_w0: PackedFloat32Array = PackedFloat32Array()
	var out_w1: PackedFloat32Array = PackedFloat32Array()
	var out_w2: PackedFloat32Array = PackedFloat32Array()
	var out_flip_nrm: PackedByteArray = PackedByteArray()
	var sim_disp_local: PackedVector3Array = PackedVector3Array()
	var use_proxy: bool = false

	# 适配本服装的局部缩放后胶囊索引与半径（避免静息态鼓包）
	var col_idx: PackedInt32Array = PackedInt32Array()
	var col_ra: PackedFloat32Array = PackedFloat32Array()
	var col_rb: PackedFloat32Array = PackedFloat32Array()

	var max_last_disp: float = 0.0
	var mean_last_disp: float = 0.0


var _skeleton: Skeleton3D
var _gender: String = "female"
var _capsules: Array[_CapsuleDef] = []
var _meshes: Array[_ClothMesh] = []
var _time: float = 0.0
var _last_root_pos: Vector3 = Vector3.ZERO
var _has_root_pos: bool = false
var _headless: bool = false
var _debug_mi: MeshInstance3D = null
var _debug_mesh: ImmediateMesh = null
var _debug_enabled: bool = false

var enabled: bool = true
var wind_velocity: Vector3 = Vector3(1.1, 0.0, 0.35)
var wind_turbulence: float = 0.55
var last_step_ms: float = 0.0


func _init(skeleton: Skeleton3D, gender: String = "female") -> void:
	_skeleton = skeleton
	_gender = gender.to_lower()
	_headless = DisplayServer.get_name() == "headless"
	_build_capsules()
	if is_instance_valid(_skeleton):
		_last_root_pos = _skeleton.global_position
		_has_root_pos = true


func clear() -> void:
	for cm in _meshes:
		for sm in cm.materials:
			if is_instance_valid(sm):
				sm.set_shader_parameter("has_cloth", false)
	_meshes.clear()
	if is_instance_valid(_debug_mi):
		_debug_mi.queue_free()
		_debug_mi = null
		_debug_mesh = null


func set_enabled(v: bool) -> void:
	if enabled == v:
		return
	enabled = v
	for cm in _meshes:
		for sm in cm.materials:
			if is_instance_valid(sm):
				sm.set_shader_parameter("has_cloth", v)
	if v:
		reset()


func set_wind(vel: Vector3, turbulence: float = -1.0) -> void:
	wind_velocity = vel
	if turbulence >= 0.0:
		wind_turbulence = clampf(turbulence, 0.0, 2.0)


func set_debug_colliders(v: bool) -> void:
	_debug_enabled = v
	if not v and is_instance_valid(_debug_mi):
		_debug_mi.visible = false
	elif v and is_instance_valid(_skeleton):
		if _debug_mi == null:
			_debug_mesh = ImmediateMesh.new()
			_debug_mi = MeshInstance3D.new()
			_debug_mi.name = "_ClothColliderDebug"
			_debug_mi.mesh = _debug_mesh
			_debug_mi.top_level = true
			_debug_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = Color(0.15, 0.92, 0.85, 0.85)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.no_depth_test = true
			_debug_mi.material_override = mat
			_skeleton.add_child(_debug_mi)
		_debug_mi.visible = true
		_update_capsules()
		_redraw_debug_colliders()


func get_stats() -> Dictionary:
	var total_active := 0
	var total_edges := 0
	var max_d := 0.0
	var names: Array[String] = []
	for cm in _meshes:
		total_active += cm.active_count
		total_edges += cm.edge_a.size()
		max_d = maxf(max_d, cm.max_last_disp)
		names.append("%s:%s(%d)" % [cm.respath, cm.profile_name, cm.active_count])
	return {
		"enabled": enabled,
		"mesh_count": _meshes.size(),
		"active_particles": total_active,
		"active_edges": total_edges,
		"collider_count": _capsules.size(),
		"max_disp_m": max_d,
		"last_step_ms": last_step_ms,
		"meshes": names,
	}


func get_mesh_entries() -> Array:
	return _meshes


func reset() -> void:
	if not is_instance_valid(_skeleton):
		return
	_last_root_pos = _skeleton.global_position
	_has_root_pos = true
	_update_capsules()
	var skel_xf := _skeleton.global_transform
	for cm in _meshes:
		if not is_instance_valid(cm.mi):
			continue
		_eval_targets(cm, skel_xf)
		for i in range(cm.sim_count):
			var t := cm.target[i]
			cm.pos[i] = t
			cm.prev_pos[i] = t
		cm.max_last_disp = 0.0
		cm.mean_last_disp = 0.0
		_upload_zero(cm)


## 尝试为一个已装配的 PaperDoll MeshInstance3D 注册布料物理；不符合条件时返回 false。
func register_mesh(mi: MeshInstance3D, respath: String, category: String, mesh_name: String, override_cfg: Dictionary = {}) -> bool:
	if not is_instance_valid(_skeleton) or not is_instance_valid(mi) or mi.mesh == null:
		return false
	if override_cfg.has("enabled") and not bool(override_cfg["enabled"]):
		return false

	var mesh := mi.mesh
	var surf_count := mesh.get_surface_count()
	if surf_count <= 0:
		return false

	# 计算网格 Y 范围以辅助区分短夹克/风衣/长袍/短发/长发
	var y_min := 1e9
	var y_max := -1e9
	var total_raw_verts := 0
	var surf_offsets := PackedInt32Array()
	surf_offsets.resize(surf_count)
	var surf_arrays: Array = []
	for si in range(surf_count):
		var arr := mesh.surface_get_arrays(si)
		surf_arrays.append(arr)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		surf_offsets[si] = total_raw_verts
		total_raw_verts += vs.size()
		for v in vs:
			if v.y < y_min: y_min = v.y
			if v.y > y_max: y_max = v.y
	if total_raw_verts <= 12 or total_raw_verts > 65536:
		return false

	var hip_y := _bone_rest_y("Hips", 0.98)
	var head_y := _bone_rest_y("Head", 1.58)
	var prof_name := _classify_profile(respath, category, mesh_name, y_min, y_max, hip_y, head_y, override_cfg)
	if prof_name.is_empty():
		return false
	var cfg: Dictionary = (PROFILES[prof_name] as Dictionary).duplicate()
	for k in override_cfg.keys():
		if k != "profile" and k != "enabled":
			cfg[k] = override_cfg[k]

	var is_hair := String(cfg["group"]) == "upper"
	var cm := _ClothMesh.new()
	cm.respath = respath
	cm.mesh_name = mesh_name
	cm.profile_name = prof_name
	cm.is_hair = is_hair
	cm.group = String(cfg["group"])
	cm.mi = mi
	cm.stiffness = clampf(float(cfg["stiffness"]), 0.1, 0.999)
	cm.damping = clampf(float(cfg["damping"]), 0.2, 20.0)
	cm.gravity_scale = float(cfg["gravity_scale"])
	cm.wind_scale = float(cfg["wind_scale"])
	cm.anim_drive = clampf(float(cfg["anim_drive"]), 0.0, 0.6)
	cm.backstop = maxf(float(cfg["backstop"]), 0.0)
	cm.tether_slack = clampf(float(cfg["tether_slack"]), 1.0, 1.3)
	cm.normal_blend = clampf(float(cfg["normal_blend"]), 0.0, 1.0)
	cm.iterations = clampi(int(cfg["iterations"]), 1, 6)

	# 1. 解析 Skin bind 表
	var skin := mi.skin
	var bind_count := skin.get_bind_count() if skin != null else 0
	cm.bind_bone_idx.resize(bind_count)
	cm.bind_inv_poses.resize(bind_count)
	cm.skin_mats_world.resize(bind_count)
	for bi in range(bind_count):
		var bidx := skin.get_bind_bone(bi)
		if bidx < 0:
			var bname := String(skin.get_bind_name(bi))
			if not bname.is_empty():
				bidx = _skeleton.find_bone(bname)
		cm.bind_bone_idx[bi] = bidx
		cm.bind_inv_poses[bi] = skin.get_bind_pose(bi)
		cm.skin_mats_world[bi] = Transform3D.IDENTITY

	# 标记手臂骨骼集合（用于排除外套袖子）
	var arm_bones := {}
	for bi in range(_skeleton.get_bone_count()):
		var bn := _skeleton.get_bone_name(bi).to_lower()
		if bn.find("shoulder") >= 0 or bn.find("arm") >= 0 or bn.find("hand") >= 0:
			arm_bones[bi] = true

	# 2. 选择焊接粒度（高面数长袍/长发自动启用粗代理网格，将细滚边/内衬与主布料统一绑定并提速 4-6×）
	var raw_positions := PackedVector3Array()
	raw_positions.resize(total_raw_verts)
	var fine_set := {}
	for si in range(surf_count):
		var arr: Array = surf_arrays[si]
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var base_off := surf_offsets[si]
		for vi in range(vs.size()):
			var p := vs[vi]
			raw_positions[base_off + vi] = p
			fine_set[Vector3i(roundi(p.x * 2000.0), roundi(p.y * 2000.0), roundi(p.z * 2000.0))] = true
	var fine_wc := fine_set.size()
	var weld_cell := WELD_FINE_CELL
	if override_cfg.has("proxy_cell"):
		weld_cell = maxf(float(override_cfg["proxy_cell"]), WELD_FINE_CELL)
	elif fine_wc > PROXY_TRIGGER_VERTS:
		if is_hair:
			weld_cell = 0.022 if fine_wc < 2200 else 0.028
		elif prof_name == "robe":
			weld_cell = 0.060
		else:
			weld_cell = 0.030
	cm.use_proxy = weld_cell > 0.002
	var weld_inv := 1.0 / weld_cell

	var weld_map := {}
	var raw_to_weld := PackedInt32Array()
	raw_to_weld.resize(total_raw_verts)
	var raw_nrms := PackedVector3Array()
	raw_nrms.resize(total_raw_verts)

	var w_pos: Array[Vector3] = []
	var w_cnt: PackedInt32Array = PackedInt32Array()
	var w_nrm: Array[Vector3] = []
	var w_b0: Array[int] = []
	var w_b1: Array[int] = []
	var w_b2: Array[int] = []
	var w_w0: Array[float] = []
	var w_w1: Array[float] = []
	var w_w2: Array[float] = []
	var w_arm_w: Array[float] = []

	for si in range(surf_count):
		var arr: Array = surf_arrays[si]
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var bs: PackedInt32Array = arr[Mesh.ARRAY_BONES] if arr[Mesh.ARRAY_BONES] != null else PackedInt32Array()
		var ws_var: Variant = arr[Mesh.ARRAY_WEIGHTS]
		var ws := PackedFloat32Array()
		if ws_var is PackedFloat32Array:
			ws = ws_var as PackedFloat32Array
		elif ws_var is PackedFloat64Array:
			var w64 := ws_var as PackedFloat64Array
			ws.resize(w64.size())
			for k in range(w64.size()):
				ws[k] = float(w64[k])
		var stride := 0
		if vs.size() > 0 and bs.size() >= vs.size() * 4 and ws.size() == bs.size():
			stride = bs.size() / vs.size()
		var base_off := surf_offsets[si]
		for vi in range(vs.size()):
			var p := vs[vi]
			var n := ns[vi] if vi < ns.size() else Vector3.UP
			raw_nrms[base_off + vi] = n
			# 前开衩保护：非头发且位于正前方中线附近时按左右侧分桶，避免把开衩缝死
			var side := 0
			if not is_hair and p.z > 0.01 and absf(p.x) < maxf(weld_cell * 2.2, 0.015):
				side = 1 if p.x >= 0.0 else -1
			var key := Vector4i(roundi(p.x * weld_inv), roundi(p.y * weld_inv), roundi(p.z * weld_inv), side)
			var wi := -1
			if weld_map.has(key):
				wi = int(weld_map[key])
				w_pos[wi] += p
				w_cnt[wi] += 1
				if n.dot(w_nrm[wi]) >= -0.2:
					w_nrm[wi] += n
			else:
				wi = w_pos.size()
				weld_map[key] = wi
				w_pos.append(p)
				w_cnt.append(1)
				w_nrm.append(n)
				var jb0 := -1; var jb1 := -1; var jb2 := -1
				var jw0 := 0.0; var jw1 := 0.0; var jw2 := 0.0
				var aw := 0.0
				if stride > 0:
					var bo := vi * stride
					for k in range(stride):
						var wv := ws[bo + k]
						if wv <= 0.005:
							continue
						var jv := bs[bo + k]
						if jv >= 0 and jv < bind_count:
							var sb := cm.bind_bone_idx[jv]
							if arm_bones.has(sb):
								aw += wv
						if wv > jw0:
							jw2 = jw1; jb2 = jb1
							jw1 = jw0; jb1 = jb0
							jw0 = wv; jb0 = jv
						elif wv > jw1:
							jw2 = jw1; jb2 = jb1
							jw1 = wv; jb1 = jv
						elif wv > jw2:
							jw2 = wv; jb2 = jv
				var wsum := jw0 + jw1 + jw2
				if wsum > 1e-5:
					jw0 /= wsum; jw1 /= wsum; jw2 /= wsum
				else:
					jw0 = 1.0
				w_b0.append(jb0); w_b1.append(jb1); w_b2.append(jb2)
				w_w0.append(jw0); w_w1.append(jw1); w_w2.append(jw2)
				w_arm_w.append(aw)
			raw_to_weld[base_off + vi] = wi

	var wc := w_pos.size()
	for i in range(wc):
		if w_cnt[i] > 1:
			w_pos[i] /= float(w_cnt[i])
		var nl := w_nrm[i].length()
		w_nrm[i] = w_nrm[i] / nl if nl > 1e-5 else Vector3.UP

	# 3. 收集拓扑无向边与邻接表（必须用引用类型 Array，避免 PackedInt32Array 值语义拷贝丢失 append）
	var adj: Array = []
	adj.resize(wc)
	for i in range(wc):
		adj[i] = []
	var edge_set := {}
	var all_tris := PackedInt32Array()
	for si in range(surf_count):
		var arr: Array = surf_arrays[si]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var base_off := surf_offsets[si]
		for ti in range(0, idx.size() - 2, 3):
			var a := raw_to_weld[base_off + idx[ti]]
			var b := raw_to_weld[base_off + idx[ti + 1]]
			var c := raw_to_weld[base_off + idx[ti + 2]]
			if a == b or b == c or c == a:
				continue
			all_tris.append(a); all_tris.append(b); all_tris.append(c)
			for pair in [[a, b], [b, c], [c, a]]:
				var u: int = mini(pair[0], pair[1])
				var v: int = maxi(pair[0], pair[1])
				var ek := (u << 20) | v
				if not edge_set.has(ek):
					edge_set[ek] = true
					(adj[u] as Array).append(v)
					(adj[v] as Array).append(u)

	# 4. 计算连通分量 + 自动 Pinning（确保零孤立小碎块/发片脱落）
	var pin_y := (head_y if is_hair else hip_y) + float(cfg.get("pin_offset_y", 0.0))
	if override_cfg.has("pin_height"):
		pin_y = float(override_cfg["pin_height"])
	var max_d_cfg := maxf(float(cfg["max_distance"]), 0.005)
	var pinned := PackedByteArray()
	pinned.resize(wc)
	pinned.fill(0)

	var head_center := _bone_rest_pos("Head", Vector3(0.0, head_y, 0.0)) + Vector3(0.0, 0.075, 0.0)
	for i in range(wc):
		var p := w_pos[i]
		if is_hair:
			# 头顶半球/紧贴头皮处固定
			if p.y >= pin_y:
				pinned[i] = 1
			elif p.y >= head_y + 0.03 and Vector2(p.x - head_center.x, p.z - head_center.z).length() < 0.088 and p.z > head_center.z - 0.04:
				pinned[i] = 1
		else:
			if p.y >= pin_y or w_arm_w[i] > 0.15:
				pinned[i] = 1

	# 连通分量安全兜底：小碎块全部固定；无固定点的独立发片/衣片自动固定其最高 18% 顶点
	var comp := PackedInt32Array()
	comp.resize(wc)
	comp.fill(-1)
	var cid := 0
	var bfs := PackedInt32Array()
	for i in range(wc):
		if comp[i] >= 0:
			continue
		bfs.clear()
		bfs.append(i)
		comp[i] = cid
		var head_q := 0
		var has_pin := false
		var cy_min := 1e9
		var cy_max := -1e9
		while head_q < bfs.size():
			var u := bfs[head_q]
			head_q += 1
			if pinned[u] == 1:
				has_pin = true
			var uy := w_pos[u].y
			if uy < cy_min: cy_min = uy
			if uy > cy_max: cy_max = uy
			var nbrs: Array = adj[u]
			for v_v in nbrs:
				var v := int(v_v)
				if comp[v] < 0:
					comp[v] = cid
					bfs.append(v)
		if bfs.size() < 12:
			for u in bfs:
				pinned[u] = 1
		elif not has_pin:
			var thr := cy_max - maxf((cy_max - cy_min) * 0.22, 0.012)
			for u in bfs:
				if w_pos[u].y >= thr:
					pinned[u] = 1
		cid += 1

	# 5. 多源 Dijkstra 测地距离（从最近固定锚点出发，计算平滑 max_distance 权重与 tether 锚点）
	var geo_dist := PackedFloat32Array()
	geo_dist.resize(wc)
	geo_dist.fill(1e9)
	var anchor := PackedInt32Array()
	anchor.resize(wc)
	anchor.fill(-1)

	# 简化 Bucket/SPFA 队列（网格 ≤ 4000 节点，< 1 ms 一次构建）
	var in_q := PackedByteArray()
	in_q.resize(wc)
	in_q.fill(0)
	var q: Array[int] = []
	for i in range(wc):
		if pinned[i] == 1:
			geo_dist[i] = 0.0
			anchor[i] = i
			q.append(i)
			in_q[i] = 1
	var qi := 0
	while qi < q.size():
		var u := q[qi]
		qi += 1
		in_q[u] = 0
		var du := geo_dist[u]
		var pu := w_pos[u]
		var au := anchor[u]
		var nbrs: Array = adj[u]
		for v_v in nbrs:
			var v := int(v_v)
			var nd := du + pu.distance_to(w_pos[v])
			if nd + 1e-5 < geo_dist[v]:
				geo_dist[v] = nd
				anchor[v] = au
				if in_q[v] == 0:
					in_q[v] = 1
					q.append(v)

	var max_geo := 0.0
	for i in range(wc):
		if pinned[i] == 0 and geo_dist[i] < 1e8 and geo_dist[i] > max_geo:
			max_geo = geo_dist[i]
	if max_geo < 0.015:
		return false

	# 6. 紧致化：仅保留自由粒子 [0..active_count-1] 与相邻固定边界环 [active_count..sim_count-1]
	var weld_to_sim := PackedInt32Array()
	weld_to_sim.resize(wc)
	weld_to_sim.fill(-1)
	var sim_to_weld: Array[int] = []
	for i in range(wc):
		if pinned[i] == 0 and geo_dist[i] < 1e8 and geo_dist[i] > 0.004:
			weld_to_sim[i] = sim_to_weld.size()
			sim_to_weld.append(i)
	cm.active_count = sim_to_weld.size()
	if cm.active_count < 8:
		return false

	# 加入所有被活动边或 tether 锚点引用的固定顶点
	for si in range(cm.active_count):
		var wi := sim_to_weld[si]
		var nbrs: Array = adj[wi]
		for nb_v in nbrs:
			var nb := int(nb_v)
			if weld_to_sim[nb] < 0:
				weld_to_sim[nb] = sim_to_weld.size()
				sim_to_weld.append(nb)
		var anc := anchor[wi]
		if anc >= 0 and weld_to_sim[anc] < 0:
			weld_to_sim[anc] = sim_to_weld.size()
			sim_to_weld.append(anc)
	cm.sim_count = sim_to_weld.size()

	# 填充紧致数组
	var sc := cm.sim_count
	cm.rest_pos.resize(sc); cm.rest_nrm.resize(sc)
	cm.inv_mass.resize(sc); cm.max_dist.resize(sc); cm.use_backstop.resize(sc)
	cm.sb0.resize(sc); cm.sb1.resize(sc); cm.sb2.resize(sc)
	cm.sw0.resize(sc); cm.sw1.resize(sc); cm.sw2.resize(sc)
	cm.pos.resize(sc); cm.prev_pos.resize(sc)
	cm.target.resize(sc); cm.target_nrm.resize(sc); cm.smooth_nrm.resize(sc)
	cm.sim_disp_local.resize(sc)
	cm.tether_idx.resize(cm.active_count); cm.tether_dist.resize(cm.active_count)

	var hip_center := _bone_rest_pos("Hips", Vector3(0.0, hip_y, 0.0))
	var used_bind_set := {}
	for i in range(sc):
		var wi := sim_to_weld[i]
		var rp := w_pos[wi]
		var rn := w_nrm[wi]
		cm.rest_pos[i] = rp
		cm.rest_nrm[i] = rn
		cm.sb0[i] = w_b0[wi]; cm.sb1[i] = w_b1[wi]; cm.sb2[i] = w_b2[wi]
		cm.sw0[i] = w_w0[wi]; cm.sw1[i] = w_w1[wi]; cm.sw2[i] = w_w2[wi]
		for jb in [w_b0[wi], w_b1[wi], w_b2[wi]]:
			if jb >= 0 and jb < bind_count:
				used_bind_set[jb] = true
		if i < cm.active_count:
			var t := clampf(geo_dist[wi] / maxf(max_geo, 0.05), 0.0, 1.0)
			var ramp := pow(t, 1.35)
			cm.inv_mass[i] = lerpf(0.25, 1.0, ramp)
			cm.max_dist[i] = max_d_cfg * ramp
			if not is_hair and cm.backstop > 0.0001:
				var rad := Vector3(rp.x - hip_center.x, 0.0, rp.z - hip_center.z)
				cm.use_backstop[i] = 1 if (rad.length_squared() < 1e-6 or rn.dot(rad.normalized()) >= -0.05) else 0
			else:
				cm.use_backstop[i] = 0
			var anc := anchor[wi]
			var asim := weld_to_sim[anc] if anc >= 0 else -1
			cm.tether_idx[i] = asim
			if asim >= 0:
				var eu := rp.distance_to(w_pos[anc])
				cm.tether_dist[i] = maxf(geo_dist[wi], eu) * cm.tether_slack
			else:
				cm.tether_dist[i] = 1e6
		else:
			cm.inv_mass[i] = 0.0
			cm.max_dist[i] = 0.0
			cm.use_backstop[i] = 0

	for jb in used_bind_set.keys():
		cm.used_binds.append(int(jb))

	# 活动边
	for ek_v in edge_set.keys():
		var ek := int(ek_v)
		var wu := ek >> 20
		var wv := ek & 0xFFFFF
		var su := weld_to_sim[wu]
		var sv := weld_to_sim[wv]
		if su < 0 or sv < 0:
			continue
		if su >= cm.active_count and sv >= cm.active_count:
			continue
		var rl := w_pos[wu].distance_to(w_pos[wv])
		if rl < 1e-5:
			continue
		cm.edge_a.append(su)
		cm.edge_b.append(sv)
		cm.edge_rest.append(rl)
		cm.edge_wsum.append(cm.inv_mass[su] + cm.inv_mass[sv])

	# 粗代理模式下，仅在「不同连通分量」且空间紧邻的代理点之间补充缝合边（锁定细滚边/内衬/相邻发片，避免冗余对角边拖慢求解）
	if cm.use_proxy:
		var link_r := weld_cell * 1.30
		var link_r2 := link_r * link_r
		var grid_r := {}
		for si in range(sc):
			var sp := cm.rest_pos[si]
			var gk := Vector3i(floori(sp.x / link_r), floori(sp.y / link_r), floori(sp.z / link_r))
			if not grid_r.has(gk):
				grid_r[gk] = []
			(grid_r[gk] as Array).append(si)
		for si in range(cm.active_count):
			var wu := sim_to_weld[si]
			var cu := comp[wu]
			var sp := cm.rest_pos[si]
			var s_front := not is_hair and sp.z > 0.01 and absf(sp.x) < weld_cell * 2.2
			var gx := floori(sp.x / link_r); var gy := floori(sp.y / link_r); var gz := floori(sp.z / link_r)
			for dx in range(-1, 2):
				for dy in range(-1, 2):
					for dz in range(-1, 2):
						var bucket: Variant = grid_r.get(Vector3i(gx + dx, gy + dy, gz + dz))
						if bucket == null:
							continue
						for sj_v in (bucket as Array):
							var sj := int(sj_v)
							if sj <= si:
								continue
							var wv := sim_to_weld[sj]
							if comp[wv] == cu:
								continue
							var sq := cm.rest_pos[sj]
							if s_front and (sp.x >= 0.0) != (sq.x >= 0.0):
								continue
							var d2 := sp.distance_squared_to(sq)
							if d2 > 1e-6 and d2 <= link_r2:
								var ek := (mini(wu, wv) << 20) | maxi(wu, wv)
								if not edge_set.has(ek):
									edge_set[ek] = true
									cm.edge_a.append(si)
									cm.edge_b.append(sj)
									cm.edge_rest.append(sqrt(d2))
									cm.edge_wsum.append(cm.inv_mass[si] + cm.inv_mass[sj])

	# 活动三角形（平滑法线）
	if cm.normal_blend > 0.001:
		for ti in range(0, all_tris.size(), 3):
			var sa := weld_to_sim[all_tris[ti]]
			var sb := weld_to_sim[all_tris[ti + 1]]
			var sc_i := weld_to_sim[all_tris[ti + 2]]
			if sa >= 0 and sb >= 0 and sc_i >= 0 and (sa < cm.active_count or sb < cm.active_count or sc_i < cm.active_count):
				cm.tri_a.append(sa); cm.tri_b.append(sb); cm.tri_c.append(sc_i)

	# 7. 建立 GPU 位移贴图（上半: disp.xyz, weight; 下半: nrm.xyz, mask）
	var rows := maxi(1, ceili(float(total_raw_verts) / float(TEX_WIDTH)))
	cm.tex_rows = rows
	cm.img = Image.create(TEX_WIDTH, rows * 2, false, Image.FORMAT_RGBAH)
	cm.img.fill(Color(0.0, 0.0, 0.0, 0.0))
	cm.tex = ImageTexture.create_from_image(cm.img)

	# 映射渲染顶点 -> 模拟粒子（粗代理模式用 3 邻域 IDW 平滑插值，精确模式直接 1:1）
	if cm.use_proxy:
		var search_r := weld_cell * 2.1
		var search_r2 := search_r * search_r
		var sgrid := {}
		for si in range(sc):
			var sp := cm.rest_pos[si]
			var gk := Vector3i(floori(sp.x / search_r), floori(sp.y / search_r), floori(sp.z / search_r))
			if not sgrid.has(gk):
				sgrid[gk] = []
			(sgrid[gk] as Array).append(si)
		for rvi in range(total_raw_verts):
			var rp := raw_positions[rvi]
			var wi := raw_to_weld[rvi]
			var self_si := weld_to_sim[wi]
			var r_front := not is_hair and rp.z > 0.01 and absf(rp.x) < weld_cell * 2.2
			var gx := floori(rp.x / search_r); var gy := floori(rp.y / search_r); var gz := floori(rp.z / search_r)
			var b0 := -1; var b1 := -1; var b2 := -1
			var d0 := 1e9; var d1 := 1e9; var d2 := 1e9
			for dx in range(-1, 2):
				for dy in range(-1, 2):
					for dz in range(-1, 2):
						var bucket: Variant = sgrid.get(Vector3i(gx + dx, gy + dy, gz + dz))
						if bucket == null:
							continue
						for si_v in (bucket as Array):
							var si := int(si_v)
							var sp := cm.rest_pos[si]
							if r_front and (rp.x >= 0.0) != (sp.x >= 0.0):
								continue
							var dd := rp.distance_squared_to(sp)
							if dd > search_r2:
								continue
							if dd < d0:
								d2 = d1; b2 = b1; d1 = d0; b1 = b0; d0 = dd; b0 = si
							elif dd < d1:
								d2 = d1; b2 = b1; d1 = dd; b1 = si
							elif dd < d2:
								d2 = dd; b2 = si
			if b0 < 0 and self_si >= 0:
				b0 = self_si; d0 = 0.0
			if b0 < 0:
				continue
			if b0 >= cm.active_count and (b1 < 0 or b1 >= cm.active_count) and (b2 < 0 or b2 >= cm.active_count):
				continue
			var eps := weld_cell * 0.25
			var iw0 := 1.0 / ((sqrt(d0) + eps) * (sqrt(d0) + eps))
			var iw1 := 1.0 / ((sqrt(d1) + eps) * (sqrt(d1) + eps)) if b1 >= 0 else 0.0
			var iw2 := 1.0 / ((sqrt(d2) + eps) * (sqrt(d2) + eps)) if b2 >= 0 else 0.0
			var isum := iw0 + iw1 + iw2
			cm.out_vx.append(rvi % TEX_WIDTH)
			cm.out_vy.append(rvi / TEX_WIDTH)
			cm.out_s0.append(b0); cm.out_s1.append(b1); cm.out_s2.append(b2)
			cm.out_w0.append(iw0 / isum); cm.out_w1.append(iw1 / isum); cm.out_w2.append(iw2 / isum)
			cm.out_flip_nrm.append(1 if raw_nrms[rvi].dot(cm.rest_nrm[b0]) < -0.2 else 0)
	else:
		for rvi in range(total_raw_verts):
			var wi := raw_to_weld[rvi]
			var si := weld_to_sim[wi]
			if si >= 0 and si < cm.active_count:
				cm.out_vx.append(rvi % TEX_WIDTH)
				cm.out_vy.append(rvi / TEX_WIDTH)
				cm.out_s0.append(si); cm.out_s1.append(-1); cm.out_s2.append(-1)
				cm.out_w0.append(1.0); cm.out_w1.append(0.0); cm.out_w2.append(0.0)
				cm.out_flip_nrm.append(1 if raw_nrms[rvi].dot(w_nrm[wi]) < -0.2 else 0)

	# 8. 适配胶囊碰撞体半径（按静息态 5% 分位微缩，防止开局鼓包）
	_update_capsules()
	var skel_xf := _skeleton.global_transform
	_eval_targets(cm, skel_xf)
	for i in range(cm.sim_count):
		cm.pos[i] = cm.target[i]
		cm.prev_pos[i] = cm.target[i]

	var group_want := "upper" if is_hair else "lower"
	for ci in range(_capsules.size()):
		var cap := _capsules[ci]
		if cap.group != group_want:
			continue
		var ab := cap.wb - cap.wa
		var ab_len2 := maxf(ab.length_squared(), 1e-6)
		var min_ratio := 1.0
		var hits := 0
		for i in range(cm.active_count):
			var p := cm.target[i]
			var t := clampf((p - cap.wa).dot(ab) / ab_len2, 0.0, 1.0)
			var rad_t := lerpf(cap.r_a, cap.r_b, t)
			var d := p.distance_to(cap.wa + ab * t)
			if d < rad_t:
				hits += 1
				var ratio := (d - 0.003) / maxf(rad_t, 0.005)
				if ratio < min_ratio:
					min_ratio = ratio
		var scale_r := 1.0 if hits < 4 else clampf(min_ratio, 0.72, 1.0)
		cm.col_idx.append(ci)
		cm.col_ra.append(cap.r_a * scale_r)
		cm.col_rb.append(cap.r_b * scale_r)

	# 9. 绑定到材质（含 next_pass，使头发不透明核与半透明发丝共享同一位移图）
	mi.extra_cull_margin = maxf(mi.extra_cull_margin, max_d_cfg + 0.15)
	for si in range(surf_count):
		var mat := mi.get_surface_override_material(si)
		while mat != null:
			if mat is ShaderMaterial:
				var sm := mat as ShaderMaterial
				sm.set_shader_parameter("cloth_disp_tex", cm.tex)
				sm.set_shader_parameter("cloth_tex_width", TEX_WIDTH)
				sm.set_shader_parameter("cloth_tex_rows", rows)
				sm.set_shader_parameter("cloth_vert_offset", int(surf_offsets[si]))
				sm.set_shader_parameter("cloth_normal_blend", cm.normal_blend)
				sm.set_shader_parameter("has_cloth", enabled)
				cm.materials.append(sm)
			mat = mat.next_pass

	_meshes.append(cm)
	return true


func step_sim(raw_dt: float) -> void:
	if not enabled or _meshes.is_empty() or not is_instance_valid(_skeleton):
		last_step_ms = 0.0
		return
	var dt := clampf(raw_dt, 0.0, 1.0 / 30.0)
	if dt < 1e-5:
		return

	var t0 := Time.get_ticks_usec()
	var skel_xf := _skeleton.global_transform
	var root_pos := skel_xf.origin
	if _has_root_pos and root_pos.distance_to(_last_root_pos) > 0.65:
		reset()
		last_step_ms = float(Time.get_ticks_usec() - t0) * 0.001
		return
	_last_root_pos = root_pos
	_has_root_pos = true

	_time += dt
	_update_capsules()
	var skel_inv_basis := skel_xf.affine_inverse().basis
	var floor_y := root_pos.y + 0.008
	var dt2 := dt * dt
	var grav := Vector3(0.0, -9.8, 0.0)
	var wind_len := wind_velocity.length()
	var wind_dir := wind_velocity / wind_len if wind_len > 1e-4 else Vector3(1.0, 0.0, 0.0)
	var wind_side := Vector3(-wind_dir.z, 0.0, wind_dir.x)
	if wind_side.length_squared() < 1e-6:
		wind_side = Vector3(1.0, 0.0, 0.0)
	var tm := _time
	var turb := wind_turbulence

	for cm in _meshes:
		if not is_instance_valid(cm.mi) or not cm.mi.visible:
			continue
		_eval_targets(cm, skel_xf)
		var ac := cm.active_count
		var sc := cm.sim_count
		var pos := cm.pos
		var prev := cm.prev_pos
		var tgt := cm.target
		var tnrm := cm.target_nrm

		# 固定边界环同步到最新蒙皮目标
		for i in range(ac, sc):
			var tp := tgt[i]
			pos[i] = tp
			prev[i] = tp

		# 1. Verlet 积分 + 重力 + 湍流风场
		var damp := exp(-cm.damping * dt)
		var g_acc := grav * cm.gravity_scale
		var ws := cm.wind_scale
		var base_w := wind_velocity * (3.6 * ws)
		for i in range(ac):
			var cur := pos[i]
			var vel := (cur - prev[i]) * damp
			prev[i] = cur
			var acc := g_acc
			if wind_len > 0.01:
				var ph1 := tm * 4.3 + cur.y * 5.2 + cur.x * 3.7 - cur.z * 2.9
				var ph2 := tm * 7.9 - cur.y * 8.1 + cur.z * 5.4
				var gust := 1.0 + turb * (0.48 * sin(ph1) + 0.28 * cos(ph2))
				var flap := turb * wind_len * ws * 1.35 * sin(ph2 * 0.85)
				var face := 0.45 + 0.55 * absf(tnrm[i].dot(wind_dir))
				acc += (base_w * gust + wind_side * flap) * face
			pos[i] = cur + vel + acc * dt2

		# 2. 结构边 XPBD / 距离约束
		var ea := cm.edge_a
		var eb := cm.edge_b
		var er := cm.edge_rest
		var ews := cm.edge_wsum
		var im := cm.inv_mass
		var ec := ea.size()
		var stiff := cm.stiffness
		for _it in range(cm.iterations):
			for ei in range(ec):
				var ia := ea[ei]
				var ib := eb[ei]
				var pa := pos[ia]
				var pb := pos[ib]
				var diff := pb - pa
				var d := diff.length()
				if d < 1e-6:
					continue
				var corr := (d - er[ei]) / (d * ews[ei]) * stiff
				var cvec := diff * corr
				if ia < ac:
					pos[ia] = pa + cvec * im[ia]
				if ib < ac:
					pos[ib] = pb - cvec * im[ib]

		# 3. 长程 pin tether + AnimDrive + Backstop + MaxDistance + 胶囊碰撞 + 地板
		var tidx := cm.tether_idx
		var tdist := cm.tether_dist
		var mdist := cm.max_dist
		var ubs := cm.use_backstop
		var drive := cm.anim_drive
		var bs_d := cm.backstop
		var cidx := cm.col_idx
		var cra := cm.col_ra
		var crb := cm.col_rb
		var cc := cidx.size()

		var max_disp := 0.0
		var sum_disp := 0.0
		for i in range(ac):
			var p := pos[i]
			var ti := tidx[i]
			if ti >= 0:
				var anc_p := pos[ti]
				var td := p - anc_p
				var tl := td.length()
				var lim := tdist[i]
				if tl > lim and tl > 1e-6:
					p = anc_p + td * (lim / tl)

			var tp := tgt[i]
			if drive > 0.0001:
				p = p.lerp(tp, drive)

			if ubs[i] == 1:
				var n := tnrm[i]
				var back := (p - tp).dot(n)
				if back < -bs_d:
					p += n * (-bs_d - back)

			for k in range(cc):
				var cap := _capsules[cidx[k]]
				var wa := cap.wa
				var ab := cap.wb - wa
				var ab2 := maxf(ab.length_squared(), 1e-6)
				var u := clampf((p - wa).dot(ab) / ab2, 0.0, 1.0)
				var closest := wa + ab * u
				var rr := lerpf(cra[k], crb[k], u)
				var cd := p - closest
				var cd2 := cd.length_squared()
				if cd2 < rr * rr:
					if cd2 > 1e-10:
						p = closest + cd * (rr / sqrt(cd2))
					else:
						p = closest + tnrm[i] * rr

			if p.y < floor_y:
				p.y = floor_y

			var dp := p - tp
			var dlen := dp.length()
			var md := mdist[i]
			if dlen > md and dlen > 1e-6:
				p = tp + dp * (md / dlen)
				dlen = md

			pos[i] = p
			if dlen > max_disp:
				max_disp = dlen
			sum_disp += dlen

		cm.pos = pos
		cm.prev_pos = prev
		cm.max_last_disp = max_disp
		cm.mean_last_disp = sum_disp / maxf(float(ac), 1.0)

		# 4. 可选平滑法线（仅外套/裙袍）
		var do_nrm := cm.normal_blend > 0.001 and not cm.tri_a.is_empty()
		var sn := cm.smooth_nrm
		if do_nrm:
			for i in range(ac):
				sn[i] = Vector3.ZERO
			var ta := cm.tri_a
			var tb := cm.tri_b
			var tc := cm.tri_c
			for ti in range(ta.size()):
				var ia := ta[ti]; var ib := tb[ti]; var ic := tc[ti]
				var fn := (pos[ib] - pos[ia]).cross(pos[ic] - pos[ia])
				if ia < ac: sn[ia] += fn
				if ib < ac: sn[ib] += fn
				if ic < ac: sn[ic] += fn
			for i in range(ac):
				var sl := sn[i].length()
				if sl > 1e-8:
					sn[i] = (skel_inv_basis * (sn[i] / sl)).normalized()
				else:
					sn[i] = Vector3.ZERO
			cm.smooth_nrm = sn

		# 5. 写入 FORMAT_RGBAH 位移贴图并上传（先按代理粒子缓存骨架局部空间位移）
		if not _headless:
			var sdisp := cm.sim_disp_local
			for i in range(ac):
				sdisp[i] = skel_inv_basis * (pos[i] - tgt[i])
			for i in range(ac, sc):
				sdisp[i] = Vector3.ZERO
			cm.sim_disp_local = sdisp

			var img := cm.img
			var rows := cm.tex_rows
			var ox := cm.out_vx
			var oy := cm.out_vy
			var os0 := cm.out_s0
			var oflip := cm.out_flip_nrm
			if cm.use_proxy:
				var os1 := cm.out_s1; var os2 := cm.out_s2
				var ow0 := cm.out_w0; var ow1 := cm.out_w1; var ow2 := cm.out_w2
				for k in range(ox.size()):
					var i0 := os0[k]; var i1 := os1[k]; var i2 := os2[k]
					var dl := sdisp[i0] * ow0[k]
					if i1 >= 0: dl += sdisp[i1] * ow1[k]
					if i2 >= 0: dl += sdisp[i2] * ow2[k]
					var px := ox[k]; var py := oy[k]
					img.set_pixel(px, py, Color(dl.x, dl.y, dl.z, 1.0))
					if do_nrm:
						if oflip[k] == 1 or i0 >= ac or sn[i0].length_squared() < 1e-6:
							img.set_pixel(px, py + rows, Color(0.0, 0.0, 0.0, 0.0))
						else:
							var nn := sn[i0]
							img.set_pixel(px, py + rows, Color(nn.x, nn.y, nn.z, 1.0))
			else:
				for k in range(ox.size()):
					var si := os0[k]
					var dl := sdisp[si]
					var px := ox[k]; var py := oy[k]
					img.set_pixel(px, py, Color(dl.x, dl.y, dl.z, 1.0))
					if do_nrm:
						if oflip[k] == 1 or sn[si].length_squared() < 1e-6:
							img.set_pixel(px, py + rows, Color(0.0, 0.0, 0.0, 0.0))
						else:
							var nn := sn[si]
							img.set_pixel(px, py + rows, Color(nn.x, nn.y, nn.z, 1.0))
			cm.tex.update(img)

	if _debug_enabled and not _headless:
		_redraw_debug_colliders()

	last_step_ms = float(Time.get_ticks_usec() - t0) * 0.001


func _upload_zero(cm: _ClothMesh) -> void:
	if _headless or cm.img == null or cm.tex == null:
		return
	var rows := cm.tex_rows
	var z := Color(0.0, 0.0, 0.0, 0.0)
	for k in range(cm.out_vx.size()):
		var px := cm.out_vx[k]
		var py := cm.out_vy[k]
		cm.img.set_pixel(px, py, z)
		cm.img.set_pixel(px, py + rows, z)
	cm.tex.update(cm.img)


func _eval_targets(cm: _ClothMesh, skel_xf: Transform3D) -> void:
	var bind_idx := cm.bind_bone_idx
	var inv_poses := cm.bind_inv_poses
	var smats := cm.skin_mats_world
	for bi in cm.used_binds:
		var sbi := bind_idx[bi]
		if sbi >= 0:
			smats[bi] = skel_xf * _skeleton.get_bone_global_pose(sbi) * inv_poses[bi]
		else:
			smats[bi] = skel_xf

	var rp := cm.rest_pos
	var rn := cm.rest_nrm
	var tgt := cm.target
	var tnrm := cm.target_nrm
	var sb0 := cm.sb0; var sb1 := cm.sb1; var sb2 := cm.sb2
	var sw0 := cm.sw0; var sw1 := cm.sw1; var sw2 := cm.sw2
	var do_nrm := not cm.is_hair or wind_velocity.length_squared() > 1e-5
	var bcnt := smats.size()
	for i in range(cm.sim_count):
		var p := rp[i]
		var n := rn[i]
		var b0 := sb0[i]
		if b0 < 0 or b0 >= bcnt:
			tgt[i] = skel_xf * p
			if do_nrm:
				tnrm[i] = (skel_xf.basis * n).normalized()
			continue
		var m0 := smats[b0]
		var w0 := sw0[i]
		var out_p := (m0 * p) * w0
		var out_n := (m0.basis * n) * w0 if do_nrm else Vector3.ZERO
		var w1 := sw1[i]
		var b1 := sb1[i]
		if w1 > 0.005 and b1 >= 0 and b1 < bcnt:
			var m1 := smats[b1]
			out_p += (m1 * p) * w1
			if do_nrm:
				out_n += (m1.basis * n) * w1
			var w2 := sw2[i]
			var b2 := sb2[i]
			if w2 > 0.005 and b2 >= 0 and b2 < bcnt:
				var m2 := smats[b2]
				out_p += (m2 * p) * w2
				if do_nrm:
					out_n += (m2.basis * n) * w2
		tgt[i] = out_p
		if do_nrm:
			var nl := out_n.length()
			tnrm[i] = out_n / nl if nl > 1e-6 else Vector3.UP
	cm.target = tgt
	cm.target_nrm = tnrm


func _classify_profile(respath: String, category: String, mesh_name: String, y_min: float, _y_max: float, hip_y: float, head_y: float, override_cfg: Dictionary) -> String:
	if override_cfg.has("profile"):
		var pn := String(override_cfg["profile"]).to_lower()
		if PROFILES.has(pn):
			return pn
	var cat := category.to_lower()
	var rp := respath.to_lower()
	var mn := mesh_name.to_lower()
	for tk_v in SKIP_MESH_TOKENS:
		if mn.find(String(tk_v)) >= 0:
			return ""
	if cat in SKIP_CATEGORIES:
		return ""
	for tk_v in SKIP_PART_TOKENS:
		if rp.find(String(tk_v)) >= 0:
			return ""
	if cat == "hair":
		if rp.find("short") >= 0 and rp.find("pony") < 0:
			return ""
		if y_min < head_y - 0.06 or rp.find("long") >= 0 or rp.find("medium") >= 0 or rp.find("pony") >= 0:
			return "hair_long"
		return "hair_bob"
	if cat == "bottomouter":
		if rp.find("skirt") >= 0 or rp.find("dress") >= 0 or rp.find("kilt") >= 0 or mn.find("skirt") >= 0:
			return "skirt"
		return ""
	if cat in ["outer", "topouter", "topmiddle"]:
		var drop := hip_y - y_min
		if rp.find("robe") >= 0 or rp.find("cloak") >= 0 or rp.find("cape") >= 0 or drop > 0.55:
			return "robe"
		if rp.find("trench") >= 0 or rp.find("coat") >= 0 or mn.find("trench") >= 0 or drop > 0.22:
			return "coat"
		if drop > 0.07:
			return "jacket"
	return ""


func _bone_rest_pos(bone_name: String, fb: Vector3) -> Vector3:
	if not is_instance_valid(_skeleton):
		return fb
	var bi := _skeleton.find_bone(bone_name)
	if bi < 0:
		return fb
	return _skeleton.get_bone_global_rest(bi).origin


func _bone_rest_y(bone_name: String, fb: float) -> float:
	return _bone_rest_pos(bone_name, Vector3(0.0, fb, 0.0)).y


func _add_capsule(group: String, ba_name: String, bb_name: String, oa: Vector3, ob: Vector3, ra: float, rb: float) -> void:
	var ba := _skeleton.find_bone(ba_name)
	var bb := _skeleton.find_bone(bb_name)
	if ba < 0 or bb < 0:
		return
	var c := _CapsuleDef.new()
	c.group = group
	c.bone_a = ba; c.bone_b = bb
	c.off_a = oa; c.off_b = ob
	c.r_a = ra; c.r_b = rb
	_capsules.append(c)


func _build_capsules() -> void:
	_capsules.clear()
	if not is_instance_valid(_skeleton):
		return
	var s := 1.12 if _gender == "male" else 1.0
	# 下半身（大衣/长袍/裙摆）
	_add_capsule("lower", "LeftUpLeg", "RightUpLeg", Vector3(0, 0.02, -0.005), Vector3(0, 0.02, -0.005), 0.082 * s, 0.082 * s)
	_add_capsule("lower", "Hips", "Spine2", Vector3(0, 0.0, 0.0), Vector3(0, 0.0, 0.0), 0.095 * s, 0.100 * s)
	_add_capsule("lower", "LeftUpLeg", "LeftLeg", Vector3.ZERO, Vector3.ZERO, 0.072 * s, 0.048 * s)
	_add_capsule("lower", "RightUpLeg", "RightLeg", Vector3.ZERO, Vector3.ZERO, 0.072 * s, 0.048 * s)
	_add_capsule("lower", "LeftLeg", "LeftFoot", Vector3.ZERO, Vector3(0, 0.03, 0), 0.048 * s, 0.034 * s)
	_add_capsule("lower", "RightLeg", "RightFoot", Vector3.ZERO, Vector3(0, 0.03, 0), 0.048 * s, 0.034 * s)
	# 上半身（头发/围巾）
	_add_capsule("upper", "Head", "Head", Vector3(0.0, 0.055, 0.006), Vector3(0.0, 0.11, -0.008), 0.082 * s, 0.086 * s)
	_add_capsule("upper", "Neck", "Head", Vector3.ZERO, Vector3(0, 0.025, 0), 0.048 * s, 0.052 * s)
	_add_capsule("upper", "Spine2", "Spine3", Vector3.ZERO, Vector3(0, 0.09, 0), 0.102 * s, 0.106 * s)
	_add_capsule("upper", "LeftArm", "RightArm", Vector3.ZERO, Vector3.ZERO, 0.060 * s, 0.060 * s)
	_add_capsule("upper", "LeftArm", "LeftForeArm", Vector3.ZERO, Vector3.ZERO, 0.044 * s, 0.036 * s)
	_add_capsule("upper", "RightArm", "RightForeArm", Vector3.ZERO, Vector3.ZERO, 0.044 * s, 0.036 * s)


func _update_capsules() -> void:
	if not is_instance_valid(_skeleton):
		return
	var skel_xf := _skeleton.global_transform
	for c in _capsules:
		var pa := skel_xf * _skeleton.get_bone_global_pose(c.bone_a)
		var pb := skel_xf * _skeleton.get_bone_global_pose(c.bone_b)
		c.wa = pa.origin + skel_xf.basis * c.off_a
		c.wb = pb.origin + skel_xf.basis * c.off_b


func _redraw_debug_colliders() -> void:
	if _debug_mesh == null or not is_instance_valid(_debug_mi):
		return
	_debug_mesh.clear_surfaces()
	_debug_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for c in _capsules:
		var axis := c.wb - c.wa
		var up := axis.normalized() if axis.length_squared() > 1e-6 else Vector3.UP
		var ref := Vector3.RIGHT if absf(up.x) < 0.8 else Vector3.FORWARD
		var u := up.cross(ref).normalized()
		var v := up.cross(u).normalized()
		var segs := 12
		for i in range(segs):
			var a0 := TAU * float(i) / float(segs)
			var a1 := TAU * float(i + 1) / float(segs)
			var d0 := u * cos(a0) + v * sin(a0)
			var d1 := u * cos(a1) + v * sin(a1)
			_debug_mesh.surface_add_vertex(c.wa + d0 * c.r_a)
			_debug_mesh.surface_add_vertex(c.wa + d1 * c.r_a)
			_debug_mesh.surface_add_vertex(c.wb + d0 * c.r_b)
			_debug_mesh.surface_add_vertex(c.wb + d1 * c.r_b)
			if i % 3 == 0:
				_debug_mesh.surface_add_vertex(c.wa + d0 * c.r_a)
				_debug_mesh.surface_add_vertex(c.wb + d0 * c.r_b)
	_debug_mesh.surface_end()
