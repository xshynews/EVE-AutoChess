extends Node3D

# World coordinates are in board units. A cell is 2.5 units across.
const CELL := 2.5
const FLOOR_Y := -1.26
const HORIZONTAL := Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP)
const TRANSVERSE := Basis(Vector3.FORWARD, Vector3.UP, Vector3.RIGHT)
const SPACE := preload("space.gdshader")
const PLOT := preload("plot.gdshader")
const FLARE := preload("flare.gdshader")
const RING := preload("ring.gdshader")
const RIBBON := preload("ribbon.gdshader")
const BEAM := preload("beam.gdshader")
const LANE := preload("lane.gdshader")
const SHELL := preload("shell.gdshader")
const ASH := preload("ash.gdshader")
const THERMAL := preload("thermal.gdshader")
const MISSILE := preload("missile.gdshader")

var board_preview := false
var camera: Camera3D:
	get:
		if not camera: camera = Camera3D.new()
		return camera
var view: Transform3D
const Binding := preload("live.gd")
var combat: Binding
var fleet := Node3D.new()
var t := 0.0
var caster: Vector3
var muzzle: Vector3
var extent: Vector3
var hull_points := PackedVector3Array()
var enemies: Array[Vector3] = []
var neutral_camera: Transform3D

var _quad := QuadMesh.new()
var _ball := SphereMesh.new()
var _tube := CylinderMesh.new()
var _pool := {}
var _used := {}
var _graded_hulls := {}
var _lights: Array[OmniLight3D] = []
var _lit := 0
var _lines := ImmediateMesh.new()
var _line_material := ShaderMaterial.new()
var _drawing := false


func build_field() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("04070c")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(.51, .63, .77)
	env.ambient_light_energy = .49
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_hdr_threshold = 1.0
	env.glow_intensity = .55
	env.glow_bloom = .18
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	world.environment = env
	add_child(world)
	_sun(Vector3(-.48, -.66, 1.), Color(.88, .935, 1), 1.54)
	_sun(Vector3(.8, -.44, -.93), Color(.43, .68, .81), .64)
	add_child(camera)
	camera.current = true
	camera.fov = 38.0
	camera.near = .2
	camera.far = 160.
	_build_geometry(true)


## Live skills borrow the arena camera and draw only the transient layers.
## Never install a second world, background, light rig or preview fleet.
var live := false


func build_live(arena_camera: Camera3D) -> void:
	camera = arena_camera
	_build_geometry(false)


func _build_geometry(preview: bool) -> void:
	add_child(fleet)
	_quad.size = Vector2(2, 2)
	_ball.radius = 1.
	_ball.height = 2.
	_ball.radial_segments = 64
	_ball.rings = 32
	_tube.height = 1.
	_tube.top_radius = 1.
	_tube.bottom_radius = 1.
	_tube.radial_segments = 48
	_tube.rings = 160
	_tube.cap_top = false
	_tube.cap_bottom = false
	if preview:
		var sky := _instance(_quad, SPACE)
		sky.position = Vector3.DOWN*80.
		sky.extra_cull_margin = 100.
		var plot := _instance(_quad, PLOT)
		plot.transform = Transform3D(HORIZONTAL.scaled(Vector3.ONE*36.), Vector3.UP*FLOOR_Y)
	var strips := _instance(_lines, RIBBON)
	_line_material = strips.material_override


func _sun(direction: Vector3, color: Color, intensity: float) -> void:
	var lamp := DirectionalLight3D.new()
	add_child(lamp)
	lamp.look_at(direction)
	lamp.light_color = color
	lamp.light_energy = intensity


func _instance(mesh: Mesh, shader: Shader) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = shader
	instance.material_override = mat
	add_child(instance)
	return instance


func frame_camera(focus: Vector3, distance: float, yaw: float, pitch: float) -> void:
	if live: return
	var dir := Vector3.BACK.rotated(Vector3.RIGHT, -deg_to_rad(pitch))
	camera.position = focus + distance*dir.rotated(Vector3.UP, deg_to_rad(yaw))
	camera.look_at(focus)
	neutral_camera = camera.transform
	update_view()


func update_view() -> void:
	view = (global_transform.affine_inverse()*camera.global_transform).orthonormalized() if live else camera.transform


func skin(marker: Node3D, mat: ShaderMaterial) -> void:
	if live:
		combat.skin(marker,mat)
		return
	for part: MeshInstance3D in hull_meshes(marker):
		part.material_overlay = mat


func hull_meshes(marker: Node3D) -> Array:
	if live: return combat.parts(marker)
	var meshes := marker.find_children("*","MeshInstance3D",true,false)
	if marker is MeshInstance3D: meshes.push_front(marker)
	return meshes


func part_transform(part: MeshInstance3D) -> Transform3D:
	return global_transform.affine_inverse()*part.global_transform if live else part.global_transform


func ship(id: StringName, center: Vector3, size: float, heading: Vector3, is_caster := false) -> void:
	if live:
		combat.bind_ship(id,center,size,is_caster)
		return
	# Use the GLB path explicitly (SOF is the gameplay loader's default).
	var model := EveShipModel.instantiate(id, true, false)
	fleet.add_child(model)
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	if model is MeshInstance3D:
		meshes.push_front(model)
	var first := meshes[0] as MeshInstance3D
	var axes := first.global_basis.orthonormalized()
	var from := Basis.looking_at(axes*EveShipYawTable.bow_axis(id), axes*EveShipYawTable.up_axis(id))
	var aligned := Basis.looking_at(heading)*from.inverse()
	model.basis = aligned*model.basis
	var bounds := first.global_transform*first.get_aabb()
	for part: MeshInstance3D in meshes:
		bounds = bounds.merge(part.global_transform*part.get_aabb())
		# Grade private material instances without changing the shared loader cache.
		for surface in part.mesh.get_surface_count():
			var shared := part.get_active_material(surface) as ShaderMaterial
			if not shared:
				continue
			if not _graded_hulls.has(shared):
				var local := shared.duplicate() as ShaderMaterial
				local.set_shader_parameter("albedo_lift", 1.52)
				local.set_shader_parameter("albedo_gain", .82)
				_graded_hulls[shared] = local
			part.set_surface_override_material(surface, _graded_hulls[shared])
	var factor := size/bounds.get_longest_axis_size()
	model.scale *= factor
	model.position = center+(model.position-bounds.get_center())*factor
	if not is_caster:
		enemies.append(center)
		return
	caster = center
	extent = bounds.size*factor*.5
	# Refine the AABB tip with actual vertices, particularly for asymmetric bows.
	hull_points.clear()
	for part: MeshInstance3D in meshes:
		for surface in part.mesh.get_surface_count():
			var vertices: PackedVector3Array = part.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			hull_points.append_array(part.global_transform*vertices)
	var tip := Vector3.ZERO
	var count := 0
	for p in hull_points:
		if p.x > center.x+extent.x*.96:
			tip += p
			count += 1
	muzzle = tip/maxi(1, count) if count else center
	muzzle.x = center.x+extent.x+.012


func hardpoint(relative: Vector3) -> Vector3:
	if live: return combat.hardpoint(relative)
	var target := caster+relative*extent
	var closest := muzzle
	var best := INF
	for p in hull_points:
		var d := p.distance_squared_to(target)
		if d < best:
			closest = p
			best = d
	return closest


# Pool transparent geometry per shader. All live uniforms are overwritten on
# reuse, so scrubbing or switching shots has no dependency on previous frames.
func begin_frame() -> void:
	if not live:
		camera.transform = neutral_camera
		update_view()
	_used.clear()
	_lit = 0
	_lines.clear_surfaces()
	_line_material.set_shader_parameter("clock", t)
	_drawing = false


func end_frame() -> void:
	if _drawing:
		_lines.surface_end()
	for shader: Shader in _pool:
		var pool: Array = _pool[shader]
		for i in range(_used.get(shader, 0), pool.size()):
			pool[i].visible = false
	for i in range(_lit, _lights.size()):
		_lights[i].visible = false


func layer(shader: Shader, point: Vector3, axes: Basis, size: Vector3, gain: float,
		shape: Mesh = null) -> ShaderMaterial:
	var pool: Array = _pool.get_or_add(shader, [])
	var index: int = _used.get(shader, 0)
	if index == pool.size():
		var mesh: Mesh = _quad
		if shape != null:
			mesh = shape
		elif shader == SHELL or shader == MISSILE:
			mesh = _ball
		elif shader == BEAM:
			mesh = _tube
		pool.append(_instance(mesh, shader))
	_used[shader] = index+1
	var instance: MeshInstance3D = pool[index]
	instance.visible = true
	instance.transform = Transform3D(axes*Basis.from_scale(size), point)
	var mat: ShaderMaterial = instance.material_override
	if shader == MISSILE:
		return mat
	mat.set_shader_parameter("gain", gain)
	if shader != SHELL and shader != FLARE:
		mat.set_shader_parameter("clock", t)
	return mat


func flash(p: Vector3, tint: Color, power: float, radius: float) -> void:
	if power < .01:
		return
	if _lit == _lights.size():
		var lamp := OmniLight3D.new()
		add_child(lamp)
		_lights.append(lamp)
	var light := _lights[_lit]
	_lit += 1
	light.visible = true
	light.position = p
	light.light_color = tint
	# Several lights can hit one hull even when their FX meshes are faint.
	light.light_energy = minf(power * .5, 3.) * combat.accent if live else power
	light.omni_range = radius * (combat.unit if live else 1.)


func _linear(color: Color) -> Vector3:
	var c := color.srgb_to_linear()
	return Vector3(c.r,c.g,c.b)


func ring(p: Vector3, radius: float, tint: Color, gain: float, style := 1, phase := 0., axes := HORIZONTAL) -> void:
	if radius < .01 or gain <= .001:
		return
	var mat := layer(RING, p, axes, Vector3.ONE*(radius*1.22), gain)
	mat.set_shader_parameter("tint", _linear(tint))
	mat.set_shader_parameter("style", style)
	mat.set_shader_parameter("phase", phase)


func flare(p: Vector3, radius: float, tint: Color, gain: float, spikes := .6) -> void:
	if gain <= .002 or radius <= .01:
		return
	var mat := layer(FLARE, p, view.basis, Vector3.ONE*radius, gain)
	mat.set_shader_parameter("tint", _linear(tint))
	mat.set_shader_parameter("phase", t*8.+p.x)
	mat.set_shader_parameter("spikes", spikes)


func shield(p: Vector3, radii: Vector3, tint: Color, gain: float, phase: float, cells := 1., recipient := -1, victim := -1) -> void:
	if gain <= .001:
		return
	var axes := Basis.IDENTITY
	if live and (recipient >= 0 or victim >= 0):
		var id := victim if victim >= 0 else combat.receiver(recipient)
		axes = combat.facing(id)
		radii = combat.radii(id)
	var mat := layer(SHELL, p, axes, radii, gain)
	mat.set_shader_parameter("tint", _linear(tint))
	mat.set_shader_parameter("phase", phase)
	mat.set_shader_parameter("cells", cells)


# A local wave per impact. The envelope stays attached to its recipient even
# when the next missile lands before the previous sweep has crossed the hull.
func restore_shield(center: Vector3, radii: Vector3, age: float, tint: Color, recipient := -1) -> void:
	if age < 0. or age >= .42:
		return
	var phase := age/.42
	var pulse := exp(-age*13.)
	var energy := (1.-smoothstep(.12,.42,age))*(.71+1.46*pulse)
	shield(center,radii,tint,energy,phase,1.84,recipient)
	shield(center,radii*1.009,Color("c3faff"),pulse*.82,phase,.45,recipient)
	flash(center+Vector3.UP*radii.y,tint,pulse*4.2,radii.x*1.65)


func _vertex(p: Vector3, u: float, v: float, tint: Color, gain: float, gaps: float) -> void:
	_lines.surface_set_uv(Vector2(u,v))
	_lines.surface_set_uv2(Vector2(gain,gaps))
	_lines.surface_set_color(tint)
	_lines.surface_add_vertex(p)


# Joined camera-facing strips have shared edge positions at each bend.
func ribbon(points: PackedVector3Array, radius: float, tint: Color, gain: float, tail := 1., head := 1., gaps := -.1) -> void:
	if live:
		radius *= .72
		gain *= combat.accent
	if gain < .002 or points.size() < 2:
		return
	if not _drawing:
		_lines.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		_drawing = true
	var prev := Vector3.ZERO
	var last := Vector3.ZERO
	var last_u := 0.
	var previous_color := tint
	var n := points.size()-1
	for i in points.size():
		var tangent := points[mini(n,i+1)]-points[maxi(0,i-1)]
		var u := float(i)/n
		var fade := lerpf(tail,head,u)
		var p := points[i]
		var side := tangent.cross(view.origin-p).normalized()*radius*(.24+.76*fade)
		var color := Color(tint, sqrt(fade))
		if i > 0:
			_vertex(prev-last,last_u,-1.,previous_color,gain,gaps)
			_vertex(prev+last,last_u,1.,previous_color,gain,gaps)
			_vertex(p+side,u,1.,color,gain,gaps)
			_vertex(p+side,u,1.,color,gain,gaps)
			_vertex(p-side,u,-1.,color,gain,gaps)
			_vertex(prev-last,last_u,-1.,previous_color,gain,gaps)
		prev = p
		last = side
		last_u = u
		previous_color = color


func segment(a: Vector3, b: Vector3, radius: float, tint: Color, gain: float, tail := .08) -> void:
	ribbon(PackedVector3Array([a,b]),radius,tint,gain,tail)


static func rand01(n: float) -> float:
	return fposmod(sin(n*17.239+1.857)*25731.1,1.)


static func radial(i: float) -> Vector3:
	var phi := rand01(i+76.)*TAU
	var y := rand01(3.*i+4.)*2.-1.
	var r := sqrt(1.-y*y)
	return Vector3(r*cos(phi),y,r*sin(phi))


static func window(time: float, start: float, full: float, fall: float, stop: float) -> float:
	return smoothstep(start,full,time)*(1.-smoothstep(fall,stop,time))


static func ground(p: Vector3) -> Vector3:
	return Vector3(p.x,FLOOR_Y+.02,p.z)


func burst(origin: Vector3, age: float, tint: Color, count: int, reach: float, seed_id: int, push := Vector3.ZERO) -> void:
	if age < 0. or age >= 1.:
		return
	for i in count:
		var k := seed_id*53+i
		var f := age/(.46+.54*rand01(k))
		if f >= 1.:
			continue
		var v := (radial(k)+push)*reach*(.3+.7*rand01(k+29.))
		var end := origin+v*(.08+1.-pow(1.-f,3.))
		var size := .024+.047*rand01(k+73.)
		var len := .016+.32*pow(1.-f,3.)
		segment(end-v*len,end,size,tint,(.62+rand01(k+61.)*1.55)*(1.-f))


func plasma_lance(source: Vector3, reach: float, width: float, power: float, frame: Basis, heat: Color, gold: Color) -> void:
	if live:
		# Keep a hot filament along the shot without filling the firing lane.
		width *= .55
		power *= .64
	var axis := frame.x
	for i in 3:
		var r: float = [.116,.57,1.51][i]*width
		var mat := layer(BEAM,source+axis*reach*.5,frame*Basis(Vector3.BACK,Vector3.RIGHT,Vector3.UP),
				Vector3(r,reach,r),power)
		mat.set_shader_parameter("layer",i)
		mat.set_shader_parameter("length_world",reach)
	# Free helical strands break the perimeter of the plasma sheath.
	for i in 7:
		var points := PackedVector3Array()
		for j in 106:
			var x := minf(25.,reach)*j/105.
			var a := x*(1.03+rand01(i)*.55)-t*(14.+i)+i*TAU/7.
			var r := (.48+.28*sin(x*.81+2.*i-t*8.)+.22*rand01(i))*width*smoothstep(0.,1.,x)
			points.append(source+frame*Vector3(x,cos(a)*r,sin(a)*r))
		ribbon(points,.047+.057*rand01(i),heat,power*(.36+.39*rand01(i+11)),.21,.45)
	for i in 5:
		var x := fposmod((t-.65)*23.+i*5.4,27.)
		if x < reach:
			var radius := width*(1.04+.26*sin(x*1.2))
			ring(source+axis*x,radius,gold,1.35*power,1,0.,frame*TRANSVERSE)
			ring(source+axis*(x+.24),radius*.8,gold,.75*power,1,0.,frame*TRANSVERSE)


func _fractal(a: Vector3, b: Vector3, steps: int, key: int, spread: float) -> PackedVector3Array:
	var path := PackedVector3Array([a,b])
	var axis := (b-a).normalized()
	for depth in steps:
		var next := PackedVector3Array([a])
		for i in path.size()-1:
			var noise := radial(key*149+depth*41+i)
			var v := noise-axis*axis.dot(noise)
			var mid := path[i].lerp(path[i+1],.41+.18*rand01(key+depth*53+i))
			next.append(mid+v*spread)
			next.append(path[i+1])
		spread *= .595
		path = next
	return path


func lightning_arc(a: Vector3, b: Vector3, index: int, cadence: int, power: float, back: float, ozone: Color, arc: Color, frost: Color, return_step: float) -> void:
	var id := cadence*47+index*821
	var dist := a.distance_to(b)
	var width := .254 if index == 0 else .206
	# Keep the large bends fixed. Only the small forks flicker at 20 Hz.
	var path := _fractal(a,b,5,index*821+87,dist*.127)
	for k in range(1,path.size()-1):
		path[k] += radial(id+k)*minf(.092,dist*.036)
	var gaps := smoothstep(2.25,2.64,t)*1.2-.1
	var strength := power*(.82+.18*rand01(id+63))
	ribbon(path,width*2.48,ozone,strength*.55,1.,.8,gaps)
	ribbon(path,width,arc,strength*2.14,1.,.85,gaps)
	if back >= 0. and back < return_step:
		# Return stroke runs back over the same leaders, from ship 5 to 1.
		var tip := roundi(32.*(1.-back/return_step))
		ribbon(path.slice(tip,mini(33,tip+11)),width*1.68,frost,2.7,1.,.07)
		flare(path[tip],2.24,frost,2.43)
	for j in 4:
		var ix := 2+floori(rand01(id+39*j)*22.)
		var start := path[ix]
		var tip := path[ix+6]+radial(id*17+j)*(.73+dist*.114)
		var branch := _fractal(start,tip,3,id+j*53,.37)
		ribbon(branch,width*.39,arc,strength*(.65+.63*rand01(id+j)),1.,.025,gaps)
		if j%2 == 0:
			var sub := _fractal(branch[4],tip+radial(id+j),2,id*3+j,.2)
			ribbon(sub,.048,ozone,strength*.84,.87,.015,gaps)
	# Shorter parallel leaders pulse beside the path between branch points.
	for j in 2:
		var leader := _fractal(path[j*12],path[j*12+18],4,id*7+j,.42)
		ribbon(leader,.068,arc,strength*.79,.12,.79,gaps)
