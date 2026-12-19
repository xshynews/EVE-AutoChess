extends RefCounted
class_name EveSofMath

## EVE Online Serenity 24.01 ShipCosmetics / SKINR 精确数学端口。
## 忠实对照 GrassRootAI/src/SpaceV2/Scene/Native/ShipCosmetics/ShipCosmeticsDefinitions.cpp
## 与 EveCustomMask.cpp。

const MIN_PATTERN_SCALE := 0.1
const MAX_PATTERN_SCALE := 3.6
const DEFAULT_SCALING_RATIO := 0.5
const DEFAULT_FALLBACK_FACTION_ID := 500003 # Amarr

## 17 派系 AREA_MAPS（[Primary, Secondary, Tertiary, TechArea] -> 1..4 船体材质槽）
const FACTION_AREA_MAPS := {
	500001: [3, 2, 4, 1], # Caldari
	500002: [4, 3, 2, 1], # Minmatar
	500003: [4, 1, 2, 3], # Amarr
	500004: [4, 3, 1, 2], # Gallente
	500014: [4, 2, 3, 1], # ORE
	500010: [3, 4, 2, 1], # Guristas
	500019: [3, 4, 1, 2], # Sansha
	500011: [1, 2, 4, 3], # Angel Cartel
	500012: [3, 4, 1, 2], # Blood Raiders
	500020: [3, 4, 1, 2], # Serpentis
	500016: [3, 4, 1, 2], # Sisters of EVE
	500018: [3, 4, 1, 2], # Mordu's Legion
	500026: [3, 4, 2, 1], # Triglavian
	500027: [3, 2, 4, 1], # EDENCOM
	500017: [3, 2, 4, 1], # Society of Conscious Thought
	500029: [3, 4, 2, 1], # The Deathless Circle
	500034: [3, 2, 4, 1], # Solarflare Lab
}

const SKINR_SLOT_INDEX := {
	"primary_nanocoating": 0,
	"secondary_nanocoating": 1,
	"tertiary_nanocoating": 2,
	"tech_area": 3,
}

const BLEND_MODE_IDS := {
	"overlay": 0,
	"subtract": 1,
	"exclusion": 2,
	"nested": 3,
	"nested_inverted": 4,
}

## ProjectionTypeToAddressMode: 0=clamp(TA_BORDER), 1=repeat(TA_WRAP), 2=border(TA_CLAMP)
const PROJ_MODE_IDS := {
	"clamp": 0,
	"repeat": 1,
	"border": 2,
}


static func map_faction_material_slot(faction_id: int, slot_name: String) -> int:
	if not SKINR_SLOT_INDEX.has(slot_name):
		return 0
	var idx: int = SKINR_SLOT_INDEX[slot_name]
	var arr: Array = FACTION_AREA_MAPS.get(faction_id, FACTION_AREA_MAPS[DEFAULT_FALLBACK_FACTION_ID])
	return int(arr[idx])


static func blend_mode_to_int(name: String) -> int:
	return int(BLEND_MODE_IDS.get(name.to_lower(), 0))


static func proj_mode_to_int(name: String) -> int:
	return int(PROJ_MODE_IDS.get(name.to_lower(), 0))


static func ratio_to_pattern_scale(ratio: float, scaling_multiplier: float = 1.0) -> float:
	return scaling_multiplier * (MIN_PATTERN_SCALE + ratio * ratio * MAX_PATTERN_SCALE)


static func pattern_scale_to_ratio(scale: float, scaling_multiplier: float = 1.0) -> float:
	if scaling_multiplier <= 0.0:
		return DEFAULT_SCALING_RATIO
	return sqrt(maxf(0.0, (scale / scaling_multiplier - MIN_PATTERN_SCALE) / MAX_PATTERN_SCALE))


static func calc_dirt_level_from_age(last_clean_100ns: int, now_100ns: int) -> float:
	var delta_ms: float = float(now_100ns - last_clean_100ns) / 10000.0 if now_100ns > last_clean_100ns else 0.0
	var weeks: float = maxf(0.0, delta_ms) / 604800000.0
	return 0.7 - 1.0 / (pow(weeks, 0.65) + 1.0 / 2.7)


static func _python_mod(a: float, b: float) -> float:
	var r := fmod(a, b)
	if r == 0.0:
		return 0.0
	if (r < 0.0) != (b < 0.0):
		return r + b
	return r


## DirectXMath XMQuaternionMultiply(a, b)（行向量顺序：先 a 后 b）
static func quat_mul_dx(a: Quaternion, b: Quaternion) -> Quaternion:
	return Quaternion(
		b.w * a.x + b.x * a.w + b.y * a.z - b.z * a.y,
		b.w * a.y - b.x * a.z + b.y * a.w + b.z * a.x,
		b.w * a.z + b.x * a.y - b.y * a.x + b.z * a.w,
		b.w * a.w - b.x * a.x - b.y * a.y - b.z * a.z
	)


static func quat_from_ypr(yaw: float, pitch: float, roll: float) -> Quaternion:
	var sy := sin(yaw * 0.5)
	var cy := cos(yaw * 0.5)
	var sp := sin(pitch * 0.5)
	var cp := cos(pitch * 0.5)
	var sr := sin(roll * 0.5)
	var cr := cos(roll * 0.5)
	return Quaternion(
		sy * cp * sr + cy * sp * cr,
		sy * cp * cr - cy * sp * sr,
		cy * cp * sr - sy * sp * cr,
		cy * cp * cr + sy * sp * sr
	)


static func quat_rotation_arc(v1: Vector3, v2: Vector3) -> Quaternion:
	var a := v1.normalized() if v1.length_squared() > 0.0 else Vector3.ZERO
	var b := v2.normalized() if v2.length_squared() > 0.0 else Vector3.ZERO
	var out := quat_mul_dx(Quaternion(a.x, a.y, a.z, 0.0), Quaternion(-b.x, -b.y, -b.z, 0.0))
	if out.w + 0.99999 < 0.0:
		var axis := Vector3(out.x * 1e6, out.y * 1e6, out.z * 1e6)
		if axis.length_squared() < 1e-12:
			return Quaternion(1.0, 0.0, 0.0, 0.0)
		axis = axis.normalized()
		return Quaternion(axis.x, axis.y, axis.z, 0.0)
	out.w += 1.0
	return out.normalized()


static func quat_transform_vec3(q: Quaternion, v: Vector3) -> Vector3:
	var xx := q.x * q.x
	var yy := q.y * q.y
	var zz := q.z * q.z
	var ww := q.w * q.w
	var xy := q.x * q.y
	var xz := q.x * q.z
	var yz := q.y * q.z
	var wx := q.w * q.x
	var wy := q.w * q.y
	var wz := q.w * q.z
	return Vector3(
		v.x * (ww + xx - yy - zz) + 2.0 * (v.y * (xy - wz) + v.z * (xz + wy)),
		v.y * (ww - xx + yy - zz) + 2.0 * (v.x * (xy + wz) + v.z * (yz - wx)),
		v.z * (ww - xx - yy + zz) + 2.0 * (v.x * (xz - wy) + v.y * (yz + wx))
	)


## 精确端口：ShipCosmeticsDefinitions.cpp:342-412 ComputePatternProjection
## 返回 {"position": Vector3, "rotation": Quaternion}
static func compute_pattern_projection(
	ellipsoid_center: Vector3,
	ellipsoid_radii: Vector3,
	offset_x: float,
	offset_y: float,
	yaw: float,
	pitch: float,
	twist: float
) -> Dictionary:
	var max_r := maxf(ellipsoid_radii.x, maxf(ellipsoid_radii.y, ellipsoid_radii.z))
	if max_r <= 0.0:
		return {"position": Vector3.ZERO, "rotation": Quaternion.IDENTITY}
	var abs_pitch := absf(pitch)
	var yaw_rad := yaw * PI
	var pitch_sign := -1.0 if pitch < 0.0 else 1.0
	var raw_dir := Vector3(
		sin(yaw_rad) * ellipsoid_radii.x * (1.0 - abs_pitch),
		abs_pitch * ellipsoid_radii.y * pitch_sign,
		cos(yaw_rad) * -ellipsoid_radii.z * (1.0 - abs_pitch)
	)
	var intersection := (raw_dir.normalized() if raw_dir.length_squared() > 0.0 else Vector3.ZERO) * max_r
	var projector_pos := ellipsoid_center + intersection

	var dir_scaler := ellipsoid_radii / max_r
	var proj_norm := projector_pos.normalized() if projector_pos.length_squared() > 0.0 else Vector3.ZERO
	var offset_at_pos := proj_norm * ellipsoid_radii * dir_scaler * 0.2

	var target_point := ellipsoid_center + offset_at_pos
	var lerp_val := pow(minf(1.0, 1.2 * abs_pitch), 2.0)
	target_point = target_point.lerp(ellipsoid_center, lerp_val)
	var dir_norm := (target_point - projector_pos)
	dir_norm = dir_norm.normalized() if dir_norm.length_squared() > 0.0 else Vector3(0.0, 0.0, -1.0)
	var looking_left := dir_norm.x > 0.0
	var rot_q := quat_rotation_arc(Vector3.UP, dir_norm)

	var dir_yaw := -(atan2(dir_norm.z, dir_norm.x) + PI * 0.5)
	var yaw_mod_pi := _python_mod(dir_yaw, PI)
	var horiz := yaw_mod_pi / PI
	if looking_left:
		horiz = 1.0 - horiz * 0.5
	else:
		horiz = 0.5 - horiz * 0.5
	var flip := PI if yaw_mod_pi == 0.0 else 0.0
	var roll_val := horiz * 2.0 * -PI + flip
	var roll_q := quat_from_ypr(0.0, roll_val, 0.0)
	var y2z := Quaternion(0.0, 0.0, 0.7071, 0.7071)
	rot_q = quat_mul_dx(y2z, rot_q)
	rot_q = quat_mul_dx(roll_q, rot_q)

	var scaled_off := Vector3(0.0, offset_x, -offset_y) * (max_r * 0.75)
	var xy_off := quat_transform_vec3(rot_q, scaled_off)
	var pos := projector_pos + xy_off

	var twist_q := quat_from_ypr(0.0, twist * PI, 0.0)
	var final_rot := quat_mul_dx(twist_q, rot_q).normalized()
	return {"position": pos, "rotation": final_rot}


## EveCustomMask 逆变换矩阵：T * R * S 的逆（Godot Transform3D 列向量约定）
static func build_inv_mask_transform(position: Vector3, rotation: Quaternion, scaling: Vector3) -> Transform3D:
	var safe_s := Vector3(
		scaling.x if absf(scaling.x) > 1e-5 else 1.0,
		scaling.y if absf(scaling.y) > 1e-5 else 1.0,
		scaling.z if absf(scaling.z) > 1e-5 else 1.0
	)
	var q := rotation.normalized() if rotation.length_squared() > 1e-12 else Quaternion.IDENTITY
	var b := Basis(q) * Basis.from_scale(safe_s)
	var xform := Transform3D(b, position)
	return xform.affine_inverse()
