extends "res://scripts/starchess/sc_surface.gd"

## Physical 3D Command Recon Probes for the local commander and active rival.
## Right-click anywhere on the 3D battlefield to pilot your Command Probe with
## banking turns, ion thruster flare and waypoint beacons. Both probes carry
## their commander's live overhead HP bar and absorb post-combat damage volleys.
const SHIP_VISUAL_SCRIPT := preload("res://scripts/visual/eve_ship_visual.gd")
const PROBE_HULLS := {
	"caldari": &"bantam",
	"gallente": &"navitas",
	"amarr": &"executioner",
	"minmatar": &"slasher",
}
const ALLY_CYAN := Color("62cbf5")
const ENEMY_AMBER := Color("f08264")
const CRITICAL_RED := Color("ed4c5c")
const Bar := preload("res://scripts/ui/eve_unit_bar.gd")
const Level := preload("res://scripts/ui/eve_level_badge.gd")
const LEVEL_FX := preload("res://scripts/starchess/sc_level_fx.gd")

var game: Node
var arena: EveBattleArena
var _rig_3d: Node3D
var _ally: Dictionary = {}
var _enemy: Dictionary = {}
var _waypoint_ring: MeshInstance3D
var _waypoint_mat: StandardMaterial3D
var _waypoint_age := 9.0
var _waypoint_pos := Vector3.ZERO
var _time := 0.0
var _promotion: LEVEL_FX.CommanderPulse


func setup(battle: Node, battle_arena: EveBattleArena) -> void:
	game = battle
	arena = battle_arena
	size = BASE
	mouse_filter = MOUSE_FILTER_IGNORE
	_build_3d_rig()
	sync_round(true)


func _exit_tree() -> void:
	if is_instance_valid(_rig_3d):
		_rig_3d.queue_free()
		_rig_3d = null


static func _release_sof_recursive(_node: Node) -> void:
	pass


func _build_3d_rig() -> void:
	if not is_instance_valid(arena):
		return
	_rig_3d = Node3D.new()
	_rig_3d.name = "CommandProbes3D"
	arena.add_child(_rig_3d)

	_waypoint_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.79
	torus.outer_radius = 0.83
	torus.rings = 32
	torus.ring_segments = 12
	_waypoint_ring.mesh = torus
	_waypoint_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_waypoint_mat = StandardMaterial3D.new()
	_waypoint_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_waypoint_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_waypoint_mat.albedo_color = Color(ALLY_CYAN, 0.0)
	_waypoint_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_waypoint_ring.material_override = _waypoint_mat
	_waypoint_ring.visible = false
	_rig_3d.add_child(_waypoint_ring)

	_ally = _create_probe(true)
	_enemy = _create_probe(false)


func _create_probe(is_ally: bool) -> Dictionary:
	var root := Node3D.new()
	root.name = "AllyCommandProbe" if is_ally else "EnemyCommandProbe"
	_rig_3d.add_child(root)

	var body := Node3D.new()
	body.name = "ProbeBody"
	root.add_child(body)

	var hull_mount := Node3D.new()
	hull_mount.name = "HullMount"
	body.add_child(hull_mount)

	var tint := ALLY_CYAN if is_ally else ENEMY_AMBER

	# Rotating inclined 3D holographic lidar sensor ring around the recon probe.
	var sensor_ring := MeshInstance3D.new()
	var s_torus := TorusMesh.new()
	s_torus.inner_radius = 0.90
	s_torus.outer_radius = 0.97
	s_torus.rings = 36
	s_torus.ring_segments = 10
	sensor_ring.mesh = s_torus
	sensor_ring.position = Vector3(0.0, 0.24, 0.0)
	sensor_ring.rotation.x = 0.22
	sensor_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.albedo_color = Color(tint.lightened(0.25), 0.72)
	ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	sensor_ring.material_override = ring_mat
	body.add_child(sensor_ring)

	# Dorsal telemetry scanner beacon core.
	var beacon := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.14
	sph.height = 0.28
	beacon.mesh = sph
	beacon.position = Vector3(0.0, 0.42, -0.05)
	beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var beacon_mat := StandardMaterial3D.new()
	beacon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beacon_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beacon_mat.albedo_color = Color(tint.lightened(0.45), 0.92)
	beacon.material_override = beacon_mat
	body.add_child(beacon)

	# Reactive 3D ion thruster plume along +Z (stern).
	var plume := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.02
	cone.bottom_radius = 0.21
	cone.height = 1.15
	cone.radial_segments = 14
	plume.mesh = cone
	plume.rotation.x = PI * 0.5
	plume.position = Vector3(0.0, 0.04, 1.05)
	plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var plume_mat := StandardMaterial3D.new()
	plume_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	plume_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	plume_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	plume_mat.albedo_color = Color(tint.lightened(0.35), 0.65)
	plume.material_override = plume_mat
	body.add_child(plume)

	# Ground-projected telemetry anchor ring on the board deck plane.
	var ground := MeshInstance3D.new()
	var g_torus := TorusMesh.new()
	g_torus.inner_radius = 0.76
	g_torus.outer_radius = 0.84
	g_torus.rings = 32
	g_torus.ring_segments = 8
	ground.mesh = g_torus
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var g_mat := StandardMaterial3D.new()
	g_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	g_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g_mat.albedo_color = Color(tint, 0.34)
	ground.material_override = g_mat
	root.add_child(ground)

	# 3D electromagnetic shield impact flash dome when taking post-combat commander damage.
	var shield := MeshInstance3D.new()
	var sh_mesh := SphereMesh.new()
	sh_mesh.radius = 1.28
	sh_mesh.height = 2.05
	shield.mesh = sh_mesh
	shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sh_mat := StandardMaterial3D.new()
	sh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sh_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sh_mat.albedo_color = Color(CRITICAL_RED, 0.0)
	shield.material_override = sh_mat
	shield.visible = false
	body.add_child(shield)

	return {
		"is_ally": is_ally,
		"seat": 0 if is_ally else 1,
		"empire": "",
		"root": root,
		"body": body,
		"hull_mount": hull_mount,
		"sensor_ring": sensor_ring,
		"beacon": beacon,
		"plume": plume,
		"plume_mat": plume_mat,
		"ground": ground,
		"shield": shield,
		"shield_mat": sh_mat,
		"pos": Vector3.ZERO,
		"vel": Vector3.ZERO,
		"target": Vector3.ZERO,
		"yaw": 0.0 if is_ally else PI,
		"bank": 0.0,
		"pitch": 0.0,
		"unit_scale": 1.0,
		"hp": 60.0,
		"trail_hp": 60.0,
		"hit_age": 9.0,
		"last_loss": 0,
	}


func _load_probe_hull(probe: Dictionary, empire: String) -> void:
	var emp := empire if PROBE_HULLS.has(empire) else "caldari"
	if probe.empire == emp and probe.hull_mount.get_child_count() > 0:
		return
	probe.empire = emp
	for c in probe.hull_mount.get_children():
		_release_sof_recursive(c)
		c.queue_free()
	var sid: StringName = PROBE_HULLS[emp]
	var model := EveShipModel.instantiate(sid, true, true)
	if model == null:
		return
	var sof := EveSofShip.controller_of(model)
	if sof != null:
		sof.set_lighting(0.76, 0.84, 1.20)
	probe.hull_mount.add_child(model)
	if not model.has_meta(&"sof_canonical_axes"):
		var legacy := SHIP_VISUAL_SCRIPT.zero_pose_basis(sid) * SHIP_VISUAL_SCRIPT.mesh_rot_of(sid).inverse()
		model.basis = Basis(Vector3.UP, PI) * legacy
	else:
		# Canonical +Z is bow; align bow to local -Z forward so yaw=0 faces across the board (-Z).
		model.basis = Basis(Vector3.UP, PI)
	var bounds := _calc_aabb(model, Transform3D.IDENTITY)
	var max_dim := maxf(0.1, maxf(bounds.size.x, bounds.size.z))
	var fit := 1.75 / max_dim
	model.scale *= fit
	model.position = (model.position - bounds.get_center()) * fit


static func _calc_aabb(node: Node3D, parent_xf: Transform3D) -> AABB:
	var xf := parent_xf * node.transform
	var box := AABB()
	if node is MeshInstance3D:
		box = xf * (node as MeshInstance3D).get_aabb()
	for child in node.get_children():
		if child is Node3D:
			var sub := _calc_aabb(child, xf)
			if sub.has_surface():
				box = box.merge(sub) if box.has_surface() else sub
	return box


func _home_berth(is_ally: bool) -> Vector3:
	if not is_instance_valid(arena) or not is_instance_valid(arena.board):
		return Vector3(-18.0, 1.8, 10.0) if is_ally else Vector3(18.0, 1.8, -10.0)
	var b := arena.board
	var c := maxf(1.0, b.cell)
	var base := b.global_position
	# Mid-left outer apron for Player Probe, right-midline outer apron for Rival Probe — clear of hand cards, portrait & cells.
	if is_ally:
		return base + Vector3(-c * 4.75, c * 0.28, c * 0.35)
	return base + Vector3(c * 5.35, c * 0.28, c * 0.65)


func sync_round(snap_home := false) -> void:
	if not is_instance_valid(game) or _ally.is_empty() or game.commanders.is_empty():
		return
	var c_step := maxf(1.0, arena.board.cell) if (is_instance_valid(arena) and is_instance_valid(arena.board)) else 6.0
	var p_scale := c_step * 0.36
	for probe in [_ally, _enemy]:
		probe.unit_scale = p_scale
		(probe.body as Node3D).scale = Vector3.ONE * p_scale
		(probe.ground as Node3D).scale = Vector3.ONE * p_scale
	_ally.seat = 0
	_enemy.seat = clampi(int(game.opponent), 1, maxi(1, game._life.size() - 1))

	var emp0 := String(game.commanders[0].get("empire", "amarr")) if game.commanders.size() > 0 else "amarr"
	var emp1 := String(game.commanders[_enemy.seat].get("empire", "caldari")) if _enemy.seat < game.commanders.size() else "caldari"
	_load_probe_hull(_ally, emp0)
	_load_probe_hull(_enemy, emp1)

	_ally.hp = float(game._life[0])
	_enemy.hp = float(game._life[_enemy.seat])
	if snap_home:
		_ally.trail_hp = _ally.hp
		_enemy.trail_hp = _enemy.hp
		_ally.pos = _home_berth(true)
		_ally.target = _ally.pos
		_ally.vel = Vector3.ZERO
		_ally.yaw = -0.35
	_enemy.trail_hp = _enemy.hp
	_enemy.pos = _home_berth(false)
	_enemy.target = _enemy.pos
	_enemy.vel = Vector3.ZERO
	_enemy.yaw = PI - 0.35
	_pose_probe(_ally, 0.0)
	_pose_probe(_enemy, 0.0)


func command_ally_to_screen(screen_pos: Vector2) -> bool:
	if not is_instance_valid(arena) or not is_instance_valid(arena.camera) or _ally.is_empty():
		return false
	var cam := arena.camera
	var origin := cam.project_ray_origin(screen_pos)
	var dir := cam.project_ray_normal(screen_pos)
	var deck_y := arena.board.global_position.y if is_instance_valid(arena.board) else 0.0
	var hit = Plane(Vector3.UP, deck_y).intersects_ray(origin, dir)
	if hit == null:
		return false
	var pt: Vector3 = hit
	var b := arena.board
	var c := maxf(1.0, b.cell)
	var max_x := b.half + c * 1.15
	var max_z := b.half + c * 0.95
	var rel := pt - b.global_position
	rel.x = clampf(rel.x, -max_x, max_x)
	rel.z = clampf(rel.z, -max_z, max_z)
	var dst := b.global_position + Vector3(rel.x, c * 0.28, rel.z)
	_ally.target = dst
	_waypoint_pos = b.global_position + Vector3(rel.x, 0.06, rel.z)
	_waypoint_age = 0.0
	_waypoint_ring.visible = true
	_waypoint_ring.global_position = _waypoint_pos
	EveUiAudio.play("fleet.move")
	return true


func level_up_fx(tier: int, awakening: bool) -> void:
	if not is_inside_tree() or _ally.is_empty():
		return
	_promotion = LEVEL_FX.CommanderPulse.new(tier, awakening)
	queue_redraw()


func impact_seat(seat: int, loss: int) -> void:
	var probe := _ally if seat == 0 else _enemy
	if probe.is_empty():
		return
	probe.hit_age = 0.0
	probe.last_loss = loss
	probe.hp = float(maxi(0, int(game._life[seat])))
	# Physical knockback impulse away from center battlefield.
	var push := Vector3(-1.0, 0.0, 0.75).normalized() if seat == 0 else Vector3(1.0, 0.0, -0.75).normalized()
	probe.vel += push * (probe.unit_scale * 7.5)


func probe_screen_point(seat: int) -> Vector2:
	var probe := _ally if seat == 0 else _enemy
	if probe.is_empty() or not is_instance_valid(arena) or not is_instance_valid(arena.camera):
		return Vector2(360, 680) if seat == 0 else Vector2(1520, 220)
	var world: Vector3 = probe.pos + Vector3(0.0, probe.unit_scale * 0.35, 0.0)
	if arena.camera.is_position_behind(world):
		return Vector2(360, 680) if seat == 0 else Vector2(1520, 220)
	var pt := arena.camera.unproject_position(world)
	return get_global_transform_with_canvas().affine_inverse() * pt


func _process(delta: float) -> void:
	if _promotion and not _promotion.advance(delta):
		_promotion = null
		queue_redraw()
	if not is_instance_valid(game) or not is_instance_valid(arena) or _ally.is_empty():
		return
	_time += delta
	visible = game.get("_desk") == null
	if is_instance_valid(_rig_3d):
		_rig_3d.visible = visible
	if not visible:
		return

	var opp := clampi(int(game.opponent), 1, maxi(1, game._life.size() - 1))
	if opp != _enemy.seat:
		sync_round(false)

	_ally.hp = float(maxi(0, int(game._life[0])))
	_enemy.hp = float(maxi(0, int(game._life[_enemy.seat])))

	# Subtle autonomous tactical patrol drift for the rival probe so it feels piloted too.
	var e_home := _home_berth(false)
	var drift_r := float(_enemy.unit_scale) * 1.15
	_enemy.target = e_home + Vector3(sin(_time * 0.52) * drift_r * 0.7, 0.0, cos(_time * 0.39) * drift_r)

	_step_probe(_ally, delta)
	_step_probe(_enemy, delta)

	if _waypoint_age < 0.72:
		_waypoint_age += delta
		var u := clampf(_waypoint_age / 0.72, 0.0, 1.0)
		var sc := float(_ally.unit_scale) * lerpf(0.45, 1.35, 1.0 - pow(1.0 - u, 3.0))
		_waypoint_ring.scale = Vector3(sc, sc * 0.3, sc)
		_waypoint_mat.albedo_color = Color(ALLY_CYAN.lightened(0.25), (1.0 - u) * 0.36)
	elif is_instance_valid(_waypoint_ring) and _waypoint_ring.visible:
		_waypoint_ring.visible = false

	queue_redraw()


func _step_probe(probe: Dictionary, delta: float) -> void:
	var u_scale := float(probe.unit_scale)
	var p_pos: Vector3 = probe.pos
	var p_vel: Vector3 = probe.vel
	var to_dst: Vector3 = (probe.target as Vector3) - p_pos
	to_dst.y = 0.0
	var dist := to_dst.length()
	var max_speed := u_scale * 9.8
	var desired_vel := Vector3.ZERO
	if dist > 0.03:
		var brake := clampf(dist / (u_scale * 2.1), 0.14, 1.0)
		desired_vel = (to_dst / dist) * (max_speed * brake)
	p_vel = p_vel.lerp(desired_vel, 1.0 - exp(-9.5 * delta))
	p_pos += p_vel * delta

	var deck_y := arena.board.global_position.y if is_instance_valid(arena.board) else 0.0
	var hover_bob := sin(_time * 2.3 + (0.0 if bool(probe.is_ally) else 2.1)) * (u_scale * 0.08)
	p_pos.y = deck_y + u_scale * 0.64 + hover_bob
	probe.pos = p_pos
	probe.vel = p_vel

	var speed_ratio := clampf(Vector2(p_vel.x, p_vel.z).length() / maxf(0.01, max_speed), 0.0, 1.0)
	var target_yaw := float(probe.yaw)
	if speed_ratio > 0.04:
		target_yaw = atan2(-p_vel.x, -p_vel.z)
	elif bool(probe.is_ally):
		# Gently orient toward the center of the tactical board when hovering idle.
		var to_center: Vector3 = (arena.board.global_position if is_instance_valid(arena.board) else Vector3.ZERO) - p_pos
		if Vector2(to_center.x, to_center.z).length() > 0.5:
			target_yaw = atan2(-to_center.x, -to_center.z)
	var yaw_err := wrapf(target_yaw - float(probe.yaw), -PI, PI)
	probe.yaw = wrapf(float(probe.yaw) + yaw_err * (1.0 - exp(-10.0 * delta)), -PI, PI)
	var target_bank := clampf(-yaw_err * 0.72 * (0.35 + 0.65 * speed_ratio), -0.52, 0.52)
	probe.bank = lerpf(float(probe.bank), target_bank, 1.0 - exp(-11.0 * delta))
	probe.pitch = lerpf(float(probe.pitch), -0.14 * speed_ratio, 1.0 - exp(-9.0 * delta))

	if probe.hit_age < 9.0:
		probe.hit_age += delta
	if probe.trail_hp > probe.hp:
		var hold_dt := maxf(0.0, delta if probe.hit_age > 0.22 else 0.0)
		probe.trail_hp = move_toward(float(probe.trail_hp), float(probe.hp), hold_dt * 26.0)
	else:
		probe.trail_hp = probe.hp

	_pose_probe(probe, speed_ratio)


func _pose_probe(probe: Dictionary, speed_ratio: float) -> void:
	var root := probe.root as Node3D
	var body := probe.body as Node3D
	var ground := probe.ground as Node3D
	var deck_y := arena.board.global_position.y if is_instance_valid(arena.board) else 0.0
	root.global_position = probe.pos
	ground.global_position = Vector3(probe.pos.x, deck_y + 0.04, probe.pos.z)

	var recoil_shake := 0.0
	if probe.hit_age < 0.45:
		var u := 1.0 - float(probe.hit_age) / 0.45
		recoil_shake = sin(float(probe.hit_age) * 58.0) * u * u * 0.18
	body.rotation = Vector3(float(probe.pitch) + recoil_shake * 0.5, float(probe.yaw), float(probe.bank) + recoil_shake)

	var ring := probe.sensor_ring as MeshInstance3D
	ring.rotation.y = _time * (1.8 if probe.is_ally else -1.5)
	ring.rotation.z = sin(_time * 1.2) * 0.16

	var plume := probe.plume as MeshInstance3D
	var flare := 0.55 + 1.55 * speed_ratio + 0.12 * sin(_time * 18.0)
	plume.scale = Vector3(0.85 + 0.35 * speed_ratio, flare, 0.85 + 0.35 * speed_ratio)
	plume.position.z = 0.62 + 0.48 * flare
	var p_mat := probe.plume_mat as StandardMaterial3D
	var base_c := ALLY_CYAN if probe.is_ally else ENEMY_AMBER
	p_mat.albedo_color = Color(base_c.lightened(0.32 + 0.25 * speed_ratio), clampf(0.38 + 0.54 * speed_ratio, 0.0, 0.95))

	var sh := probe.shield as MeshInstance3D
	if probe.hit_age < 0.46:
		sh.visible = true
		var sh_a := pow(1.0 - float(probe.hit_age) / 0.46, 2.2)
		(probe.shield_mat as StandardMaterial3D).albedo_color = Color(CRITICAL_RED.lerp(Color.WHITE, 0.28 * sh_a), 0.18 * sh_a)
	elif sh.visible:
		sh.visible = false


func set_exchange_hidden(hidden: bool) -> void:
	visible = not hidden
	if is_instance_valid(_rig_3d):
		_rig_3d.visible = not hidden


func get_occluder_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	if not is_visible_in_tree() or _ally.is_empty() or _enemy.is_empty():
		return rects
	var xf := get_global_transform_with_canvas()
	for probe in [_ally, _enemy]:
		var r: Rect2 = probe.get("plate_rect", Rect2())
		if r.size.x > 0.0:
			rects.append(xf * r.grow(4.0))
	return rects


func _draw() -> void:
	if not is_instance_valid(game) or not is_instance_valid(arena) or not is_instance_valid(arena.camera):
		return
	if _ally.is_empty() or _enemy.is_empty():
		return
	if _promotion:
		_draw_promotion(_promotion)
	_draw_probe_overhead(_enemy)
	_draw_probe_overhead(_ally)


func _draw_promotion(pulse: LEVEL_FX.CommanderPulse) -> void:
	# Project the live foot of the probe so movement and camera changes track
	# through both waves. Field draws below the draft and its hit controls.
	var ground := _ally.get("ground") as Node3D
	if not is_instance_valid(ground) or not ground.is_inside_tree() or not arena.camera.is_inside_tree():
		return
	if arena.camera.is_position_behind(ground.global_position):
		return
	var xf := get_global_transform_with_canvas()
	if is_zero_approx(xf.determinant()):
		return
	var base := xf.affine_inverse() * arena.camera.unproject_position(ground.global_position)
	var alpha := pulse.envelope()
	if alpha <= .001 or not base.is_finite():
		return
	var height := (140. + pulse.tier * 9.) * (1. - pow(1. - clampf(pulse.age / .78, 0., 1.), 3.))
	var top := base + Vector2.UP * height
	var flare := pulse.flare()
	var ink := pulse.ink
	var core := ink.lerp(HOLO_ICE, flare)
	draw_line(base, top, Color(ink, (.08 + .09 * flare) * alpha), 32.)
	draw_line(base, top, Color(core, (.17 + .28 * flare) * alpha), 4.)
	draw_line(base, top, Color(HOLO_ICE, .8 * alpha), 1.)
	for side: float in [-1., 1.]:
		var offset := Vector2(16. * side, 0.)
		draw_line(base + offset, top + offset, Color(ink, .52 * alpha), 1.)
		vernier_scale(self, base + offset, Vector2.UP, height, 10., 4, ink, .58 * alpha, 4., side)
	draw_line(top - Vector2(25, 0), top + Vector2(25, 0), Color(core, alpha), 1.6)

	draw_set_transform(base, 0., Vector2(1., .58))
	for wave in 2:
		var t := (pulse.age - wave * LEVEL_FX.CommanderPulse.ECHO) / (LEVEL_FX.CommanderPulse.LIFETIME - LEVEL_FX.CommanderPulse.ECHO)
		if t <= 0. or t >= 1.:
			continue
		var radius := 24. + (106. + pulse.tier * 5.) * (1. - (1. - t) * (1. - t))
		var opacity := smoothstep(0., .06, t) * (1. - smoothstep(.38, 1., t))
		var rim := HOLO_ICE if wave == 1 and pulse.awakening else ink
		draw_arc(Vector2.ZERO, radius, 0., TAU, 96, Color(rim, .50 * opacity), 1.5, true)
		for sector in 8:
			var angle := sector * TAU / 8. + (.18 if wave == 0 else -.18) * t
			var axis := Vector2.from_angle(angle)
			draw_arc(Vector2.ZERO, radius - 4., angle + .04, angle + .31, 10, Color(rim, opacity), 2., true)
			draw_line(axis * (radius - 7.), axis * (radius + 5.), Color(HOLO_ICE, opacity), 1.5, true)
	draw_set_transform(Vector2.ZERO)


func _is_covered_by_modal(local_box: Rect2) -> bool:
	if not is_instance_valid(game):
		return false
	var global_box := get_global_transform_with_canvas() * local_box
	var deck = game.get("_deck")
	if is_instance_valid(deck) and deck.is_visible_in_tree():
		if deck.shop_open and not game.fighting:
			for offer in deck.offers:
				if is_instance_valid(offer) and offer.is_visible_in_tree() and offer.get_global_rect().grow(6.0).intersects(global_box):
					return true
		if deck.hand_layer.is_visible_in_tree():
			for card in deck.hand:
				if is_instance_valid(card) and card.is_visible_in_tree() and card.get_global_rect().grow(4.0).intersects(global_box):
					return true
	var rail = game.get("_tactical_rail")
	if is_instance_valid(rail) and rail.is_visible_in_tree():
		for r: Rect2 in rail.get_occluder_rects():
			if r.intersects(global_box):
				return true
	var cmd_hud = game.get("_commander_hud")
	if is_instance_valid(cmd_hud) and cmd_hud.is_visible_in_tree():
		if cmd_hud.get_global_rect().grow(4.0).intersects(global_box):
			return true
		if cmd_hud.is_selector_open():
			for r: Rect2 in cmd_hud.get_occluder_rects():
				if r.intersects(global_box):
					return true
	var hud = game.get("_hud")
	if is_instance_valid(hud) and hud.is_visible_in_tree():
		var right_rail: Rect2 = hud.get_global_transform_with_canvas() * Rect2(1584, 72, 336, 360)
		if right_rail.intersects(global_box):
			return true
	var insp = game.get("_inspector")
	if is_instance_valid(insp) and (insp.is_visible_in_tree() or insp.dossier.is_visible_in_tree()):
		for r: Rect2 in insp.get_occluder_rects():
			if r.intersects(global_box):
				return true
	return false


func _draw_probe_overhead(probe: Dictionary) -> void:
	var head_world: Vector3 = probe.pos + Vector3(0.0, probe.unit_scale * 1.05, 0.0)
	if arena.camera.is_position_behind(head_world):
		probe["plate_rect"] = Rect2()
		return
	var screen_pt := arena.camera.unproject_position(head_world)
	var anchor := get_global_transform_with_canvas().affine_inverse() * screen_pt
	var in_view := Rect2(Vector2(68, 52), BASE - Vector2(120, 96)).has_point(anchor)
	var bar_w := 76
	var bar_h := Bar.HP_HEIGHT
	var hit_u := clampf(1.0 - float(probe.hit_age) / 0.42, 0.0, 1.0)
	if not in_view and hit_u <= 0.01:
		var fade_out := move_toward(float(probe.get("plate_alpha", 0.0)), 0.0, get_process_delta_time() * 12.0)
		probe["plate_alpha"] = fade_out
		if fade_out <= 0.01:
			probe["plate_rect"] = Rect2()
			return
	var bar_pos := (anchor.clamp(Vector2(68, 55), BASE - Vector2(52, 24)) - Vector2(bar_w * 0.5, bar_h + 6)).round()
	var seat: int = probe.seat
	var tier_val := maxi(1, int(game.shop_tier(seat)))
	var digits := str(tier_val)
	var font := Level.tabular_font()
	var fs := 12
	var dig_w := ceilf(font.get_string_size(digits, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	var badge := Rect2(bar_pos.x - dig_w - 10, bar_pos.y + (bar_h - 11) * 0.5, dig_w + 6, 11)
	var box := badge.merge(Rect2(bar_pos, Vector2(bar_w, bar_h)))
	probe["plate_rect"] = box
	var target_a := 1.0
	if not in_view and hit_u <= 0.01:
		target_a = 0.0
	elif _is_covered_by_modal(box) and hit_u <= 0.01:
		target_a = 0.12
	var plate_a := move_toward(float(probe.get("plate_alpha", target_a)), target_a, get_process_delta_time() * 10.0)
	probe["plate_alpha"] = plate_a
	if plate_a <= 0.01:
		return

	var ink := Color("d8f3ff") if probe.is_ally else Color("ffd8dc")
	if tier_val >= 6: ink = Color("fff2cb")
	var baseline := Vector2(badge.position.x, badge.get_center().y + 4)
	draw_rect(badge, Color(0.016, 0.033, 0.056, 0.46 * plate_a))
	draw_rect(Rect2(badge.position.x, bar_pos.y + 1, 1, 4), Color(ink, 0.62 * plate_a))
	draw_string_outline(font, baseline, digits, HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, fs, 2,
			Color(0.012, 0.027, 0.047, 0.95 * plate_a))
	draw_string(font, baseline, digits, HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, fs, Color(ink, plate_a))

	var max_hp := 60.0
	var end := clampi(roundi(bar_w * clampf(float(probe.hp) / max_hp, 0.0, 1.0)), 3 if probe.hp > 0.0 else 0, bar_w)
	var trail_end := clampi(roundi(bar_w * clampf(float(probe.trail_hp) / max_hp, 0.0, 1.0)), end, bar_w)
	var empty := bar_pos + Vector2(end, 0)
	if end < bar_w:
		draw_rect(Rect2(empty, Vector2(bar_w - end, bar_h)), Color(Bar.TROUGHS[0 if probe.is_ally else 1], plate_a))
		draw_rect(Rect2(empty, Vector2(bar_w - end, 1)), Color(0.012, 0.035, 0.078, 0.58 * plate_a))
	if trail_end > end:
		Bar._segment(self, empty, trail_end - end, Color("f2c94c", 0.90 * plate_a))
		draw_rect(Rect2(bar_pos + Vector2(trail_end - 1, 0), Vector2(1, bar_h)), Color("fff7e7", 0.86 * plate_a))
	var fill := Color("45cdf6") if probe.is_ally else Color("ed4854")
	if probe.is_ally and probe.hp <= 15.0: fill = CRITICAL_RED
	Bar._segment(self, bar_pos, end, Color(fill.lerp(Color.WHITE, hit_u * 0.35), plate_a))
	for hp in range(10, 60, 10):
		var tick := Bar.MAJOR_TICK if hp == 30 else Bar.MINOR_TICK
		var at := bar_pos + Vector2(roundi(bar_w * hp / max_hp), 0)
		draw_rect(Rect2(at, Vector2(1, 4 if hp == 30 else 3)), Color(tick, tick.a * plate_a))
	if probe.hit_age < 1.15 and int(probe.last_loss) > 0:
		var alpha := plate_a * (1.0 - smoothstep(0.52, 1.15, float(probe.hit_age)))
		var origin := bar_pos - Vector2(0, 6 + roundf(smoothstep(0.0, 0.35, float(probe.hit_age)) * 14))
		var loss := "−%d" % int(probe.last_loss)
		draw_string_outline(font, origin, loss, HORIZONTAL_ALIGNMENT_CENTER, bar_w, 16, 2, Color(Bar.INK, alpha))
		draw_string(font, origin, loss, HORIZONTAL_ALIGNMENT_CENTER, bar_w, 16, Color(CRITICAL_RED.lightened(0.24), alpha))
