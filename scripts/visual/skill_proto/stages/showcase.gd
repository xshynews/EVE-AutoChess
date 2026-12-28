extends "res://scripts/visual/skill_proto/field.gd"

const SHIPS := ["apocalypse", "raven", "typhoon"]
const LENGTHS := [3.2, 3.8, 3.4]
const GOLD := Color(1.,.62,.14)
const HEAT := Color(.88,.28,.04)
const ICE := Color(.20,.65,1.)
const IRON := Color(1.,.42,.12)
const FROST := Color(.28,.78,1.)
const ARC := Color(.18,.78,1.)
const OZONE := Color(.32,.44,1.)
const TUNGSTEN := Color(1.,.68,.24)
const PERIMETER := 5
const INDUCTION := 6
const WAVEFRONT := 7
const ARC_FLIGHT := .059
const ARC_RETURN := 1.68
const RETURN_STEP := .092
const RAVEN_SHIELD := preload("res://scripts/visual/skill_proto/raven_shield.gdshader")
const RAVEN_CRUST := preload("res://scripts/visual/skill_proto/raven_crust.gdshader")
const RAVEN_ASH := preload("res://scripts/visual/skill_proto/raven_ash.gdshader")
const RAVEN_FIRE := preload("res://scripts/visual/skill_proto/raven_fire.gdshader")
var domain := Vector3(5.5,FLOOR_Y+.05,0)
const HOSTILES := ["brutix","drake","hyperion","hurricane","megathron"]
const FORMATIONS := [
	[Vector3(2.0,.08,-.34), Vector3(6.6,-.18,.38), Vector3(11.45,.21,-.11),
		Vector3(4.4,.1,-5.35), Vector3(7.3,.13,5.3)],
	[Vector3(3.25,.12,-1.83),Vector3(7.64,.17,-2.04),Vector3(7.24,.35,1.93),
		Vector3(3.35,-.14,2.08)],
	[Vector3(1.65,.25,.15),Vector3(4.2,.64,-5.4),Vector3(10.45,.28,-2.55),
		Vector3(8.85,-.22,4.24),Vector3(2.85,.52,5.74)]
]

var skill := -1
var playing := true
var mounts: Array[Vector3] = []
var raven_film: MeshInstance3D
var _curve_points := CurveBuffer.new(28)
var _feed := PackedVector3Array()
var _loop := PackedVector3Array()
var _return_path := PackedVector3Array()
var _strips := StripBuffer.new()

# Only seed-dependent inputs are shared. Preserve double precision for
# rates, phases and amplitudes until the original Vector3 conversion.
static var _noise := PackedFloat64Array()
static var _mote_axes := PackedVector3Array()
static var _wave_axes := PackedVector3Array()
static var _mote_lengths := PackedVector3Array()


static func prewarm_samples() -> void:
	if not _noise.is_empty(): return
	for i in 448: _noise.append(rand01(i))
	for i in 68:
		var angle := TAU*_noise[48+i]
		_mote_axes.append(Vector3(3.62*cos(angle),0.,1.93*sin(angle)))
		_mote_lengths.append(Vector3.UP*(.06+.21*_noise[i+16]))
	for i in 32:
		_wave_axes.append(Vector3.RIGHT.rotated(Vector3.UP,TAU*_noise[57+i]))


class Bolt:
	const Field := preload("res://scripts/visual/skill_proto/field.gd")
	var seed_id: int
	var points := PackedVector3Array()
	var directions := PackedVector3Array()
	var weights := PackedFloat64Array()

	# Each slot has a fixed depth. Cache only the seed-dependent part of
	# Field._fractal. Reproject onto the current axis at every subdivision.
	# Write midpoints directly at their final indices, coarse to fine.
	func displace(a: Vector3, b: Vector3, steps: int, key: int, spread: float) -> void:
		var count := 1 << steps
		if points.is_empty():
			points.resize(count+1)
			directions.resize(count)
			weights.resize(count)
			seed_id = key-1
		var refresh := seed_id != key
		seed_id = key
		points[0] = a
		points[count] = b
		var axis := (b-a).normalized()
		for depth in steps:
			var half := count >> (depth+1)
			for i in (1 << depth):
				var j := (2*i+1)*half
				if refresh:
					directions[j] = Field.radial(key*149+depth*41+i)
					weights[j] = .41+.18*Field.rand01(key+depth*53+i)
				var noise := directions[j]
				var v := noise-axis*axis.dot(noise)
				var mid := points[j-half].lerp(points[j+half],weights[j])
				points[j] = mid+v*spread
			spread *= .595

	func jitter(offsets: PackedVector3Array, scale: float) -> void:
		for k in range(1,32):
			points[k] += offsets[k]*scale


class Strike:
	const Field := preload("res://scripts/visual/skill_proto/field.gd")
	var cadence := -1
	var sparks := PackedVector3Array()
	var jitter := PackedVector3Array()
	var corona := PackedVector3Array()
	var fork_offsets := PackedVector3Array()
	var branch_offsets := PackedVector3Array()
	var main := Bolt.new()
	var forks: Array[Bolt] = []
	var branches: Array[Bolt] = []
	var leaders: Array[Bolt] = []

	func _init() -> void:
		jitter.resize(33)
		corona.resize(3*17)
		fork_offsets.resize(4)
		branch_offsets.resize(2)
		for j in 4:
			forks.append(Bolt.new())
		for j in 2:
			branches.append(Bolt.new())
			leaders.append(Bolt.new())

	func refresh(index: int, bucket: int) -> void:
		if cadence == bucket: return
		if sparks.is_empty():
			for j in 16: sparks.append(Field.radial(index*41+j))
		cadence = bucket
		var id := cadence*47+index*821
		for k in range(1,32):
			jitter[k] = Field.radial(id+k)
		for j in 4:
			fork_offsets[j] = Field.radial(id*17+j)
		for j in 2:
			branch_offsets[j] = Field.radial(id+j*2)
		for j in 3:
			for k in 17:
				corona[j*17+k] = Field.radial(index*231+cadence*62+j*23+k)*.17


var _strikes: Array[Strike] = []
var _crawls: Array[Bolt] = []
var _vents: Array[Bolt] = []


# Field.burst uses a fixed launch distribution for the life of a spray.
# Keep the original double precision for the timing and fade coefficients.
class Spray:
	const Field := preload("res://scripts/visual/skill_proto/field.gd")
	var velocities := PackedVector3Array()
	var durations := PackedFloat64Array()
	var widths := PackedFloat64Array()
	var gains := PackedFloat64Array()
	var reach: float
	var push: Vector3

	func _init(count: int, distance: float, seed_id: int, bias: Vector3) -> void:
		reach = distance
		push = bias
		velocities.resize(count)
		durations.resize(count)
		widths.resize(count)
		gains.resize(count)
		for i in count:
			var k := seed_id*53+i
			durations[i] = .46+.54*Field.rand01(k)
			velocities[i] = (Field.radial(k)+push)*reach*(.3+.7*Field.rand01(k+29.))
			widths[i] = .024+.047*Field.rand01(k+73.)
			gains[i] = .62+Field.rand01(k+61.)*1.55


# Successive widths of a young missile trail often cover exactly the
# same interval. Reuse only if all controls and both limits match.
class CurveBuffer:
	var points := PackedVector3Array()
	var _a: Vector3
	var _b: Vector3
	var _c: Vector3
	var _d: Vector3
	var _start := -INF
	var _stop := -INF

	func _init(steps: int) -> void:
		points.resize(steps+1)

	func sample(a: Vector3, b: Vector3, c: Vector3, d: Vector3, start: float, stop: float) -> PackedVector3Array:
		if start == _start and stop == _stop and a == _a and b == _b and c == _c and d == _d:
			return points
		_start = start
		_stop = stop
		_a = a
		_b = b
		_c = c
		_d = d
		var steps := points.size()-1
		for k in points.size():
			points[k] = a.bezier_interpolate(b,c,d,lerpf(start,stop,float(k)/steps))
		return points


# Shared by showcase and live batch 1. Each cast keeps its own upload arrays.
class StripBuffer:
	var mesh := ArrayMesh.new()
	var _arrays: Array = []
	var _positions := PackedVector3Array()
	var _colors := PackedColorArray()
	var _uv := PackedVector2Array()
	var _uv2 := PackedVector2Array()
	var _indices := PackedInt32Array()
	var _vertex_count := 0
	var _index_count := 0
	var _lengths := PackedInt32Array()
	var _valid_runs := 0
	var _run := 0
	var _sprays: Dictionary[Vector2i, Spray] = {}

	func _init() -> void:
		_arrays.resize(Mesh.ARRAY_MAX)

	func _resize_edges(count: int) -> void:
		_positions.resize(count)
		_colors.resize(count)
		_uv.resize(count)
		_uv2.resize(count)

	# The UVs and diagonal depend only on the ordered strip lengths. A changed
	# length invalidates all later offsets, even when the vertex total matches.
	func _reserve(n: int) -> void:
		var end := _vertex_count + 2*(n+1)
		if end > _positions.size():
			_resize_edges(ceili(end/256.)*256)
		if _index_count + 6*n > _indices.size():
			_indices.resize(ceili((_index_count + 6*n)/768.)*768)
		if _run >= _valid_runs or _lengths[_run] != n:
			_valid_runs = _run
			if _run == _lengths.size():
				_lengths.append(n)
			else:
				_lengths[_run] = n
			var k := _index_count
			for i in n+1:
				var j := _vertex_count+i*2
				var u := float(i)/n
				_uv[j] = Vector2(u,-1.)
				_uv[j+1] = Vector2(u,1.)
				if i == 0: continue
				_indices[k] = j-2
				_indices[k+1] = j-1
				_indices[k+2] = j+1
				_indices[k+3] = j+1
				_indices[k+4] = j
				_indices[k+5] = j-2
				k += 6
		_run += 1
		_index_count += 6*n

	func segment(a: Vector3, b: Vector3, radius: float, tint: Color, gain: float, tail: float, eye: Vector3) -> void:
		if gain < .002: return
		_reserve(1)
		var j := _vertex_count
		var delta := b-a
		var side := delta.cross(eye-a).normalized()*radius*(.24+.76*tail)
		_positions[j] = a-side
		_positions[j+1] = a+side
		side = delta.cross(eye-b).normalized()*radius
		_positions[j+2] = b-side
		_positions[j+3] = b+side
		var color := Color(tint,sqrt(tail))
		_colors[j] = color
		_colors[j+1] = color
		color = Color(tint,1.)
		_colors[j+2] = color
		_colors[j+3] = color
		var energy := Vector2(gain,-.1)
		_uv2[j] = energy
		_uv2[j+1] = energy
		_uv2[j+2] = energy
		_uv2[j+3] = energy
		_vertex_count += 4

	func ribbon(points: PackedVector3Array, radius: float, tint: Color, gain: float,
			tail: float, head: float, gaps: float, eye: Vector3) -> void:
		var n := points.size()-1
		if gain < .002 or n < 1: return
		_reserve(n)
		var energy := Vector2(gain,gaps)
		for i in points.size():
			var tangent := points[mini(n,i+1)]-points[maxi(0,i-1)]
			var fade := lerpf(tail,head,float(i)/n)
			var p := points[i]
			var side := tangent.cross(eye-p).normalized()*radius*(.24+.76*fade)
			var color := Color(tint,sqrt(fade))
			var j := _vertex_count
			_positions[j] = p-side
			_positions[j+1] = p+side
			_colors[j] = color
			_colors[j+1] = color
			_uv2[j] = energy
			_uv2[j+1] = energy
			_vertex_count += 2

	func burst(origin: Vector3, age: float, tint: Color, count: int, reach: float, seed_id: int, push: Vector3, eye: Vector3, live: bool, accent: float) -> void:
		if age < 0. or age >= 1.: return
		var key := Vector2i(seed_id,count)
		var spray: Spray = _sprays.get(key)
		if not spray or spray.reach != reach or spray.push != push:
			spray = Spray.new(count,reach,seed_id,push)
			_sprays[key] = spray
		for i in count:
			var f := age/spray.durations[i]
			if f >= 1.: continue
			var v := spray.velocities[i]
			var decay := pow(1.-f,3.)
			var end := origin+v*(.08+1.-decay)
			var radius := spray.widths[i]
			var gain := spray.gains[i]*(1.-f)
			if live:
				radius *= .72
				gain *= accent
			segment(end-v*(.016+.32*decay),end,radius,tint,gain,.08,eye)

	func flush() -> void:
		if mesh.get_surface_count(): mesh.clear_surfaces()
		_valid_runs = _run
		_run = 0
		if _index_count == 0: return
		_resize_edges(_vertex_count)
		_indices.resize(_index_count)
		_arrays[Mesh.ARRAY_VERTEX] = _positions
		_arrays[Mesh.ARRAY_COLOR] = _colors
		_arrays[Mesh.ARRAY_TEX_UV] = _uv
		_arrays[Mesh.ARRAY_TEX_UV2] = _uv2
		_arrays[Mesh.ARRAY_INDEX] = _indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arrays)
		# Drop the upload references so next frame's writes stay in place.
		_arrays.fill(null)
		_vertex_count = 0
		_index_count = 0


func _init() -> void:
	prewarm_samples()
	_feed.resize(21)
	_loop.resize(17)


func _instance(mesh: Mesh, shader: Shader) -> MeshInstance3D:
	return super._instance(_strips.mesh if mesh == _lines else mesh,shader)


func segment(a: Vector3, b: Vector3, radius: float, tint: Color, gain: float, tail := .08) -> void:
	if live:
		radius *= .72
		gain *= combat.accent
	_strips.segment(a,b,radius,tint,gain,tail,view.origin)


func ribbon(points: PackedVector3Array, radius: float, tint: Color, gain: float,
		tail := 1., head := 1., gaps := -.1) -> void:
	if live:
		radius *= .72
		gain *= combat.accent
	_strips.ribbon(points,radius,tint,gain,tail,head,gaps,view.origin)


func burst(origin: Vector3, age: float, tint: Color, count: int, reach: float, seed_id: int, push := Vector3.ZERO) -> void:
	_strips.burst(origin,age,tint,count,reach,seed_id,push,view.origin,live,combat.accent if live else 1.)


func _ready() -> void:
	if live: return
	build_field()
	select_skill(0)


func select_skill(index: int) -> void:
	if skill != index:
		skill = index
		for child in fleet.get_children():
			fleet.remove_child(child)
			child.queue_free()
		enemies.clear()
		mounts.clear()
		ship(SHIPS[index],Vector3(-8.65,0,0),[7.9,6.2,7.15][index],Vector3.RIGHT,true)
		for i in FORMATIONS[index].size():
			var p: Vector3 = FORMATIONS[index][i]
			if board_preview and index == 1 and i == 2:
				p.x += .16
			var heading := (caster-p).normalized().rotated(Vector3.UP, .14 if i%2 == 0 else -.13)
			ship(HOSTILES[i],p,[3.38,3.83,4.04,3.76,3.91][i],heading)
		match skill:
			0:
				frame_camera(Vector3(-.95,0.,0.),24.,-31.,36.)
			1:
				frame_camera(Vector3(-1.62,.62,0.),23.65,-21.,36.)
				# Keep this sphere out of the shared shield material pool.
				raven_film = _instance(_ball,RAVEN_SHIELD)
				raven_film.reparent(fleet,false)
				raven_film.position = caster
				raven_film.scale = extent+Vector3(.58,.72,.31)
				var film := raven_film.material_override as ShaderMaterial
				film.render_priority = -1
			2:
				frame_camera(Vector3(-1.,0.,0.),24.3,-26.,37.)
		for i in 12:
			var flank := -1. if i%2 == 0 else 1.
			var x := -.7+.23*floorf(i*.5)
			if skill == 1:
				x = -.6+.13*floorf(i*.5)
			mounts.append(hardpoint(Vector3(x,.72,flank*(.42 if skill == 1 else .57))))
	t = 0.
	playing = true
	advance(0.)
	if live: combat.grades_layers = true


# All showcase geometry is either pooled, the separate Raven film, or a
# ribbon with gain in UV2. Write the final gain once, without walking the
# entire tree, restoring last frame's gain and immediately overwriting it.
var _ring_style := 0
var _flare_spikes: Dictionary[ShaderMaterial, float] = {}
var _fire_phase: Dictionary[ShaderMaterial, float] = {}
var _fire_age: Dictionary[ShaderMaterial, float] = {}
var _layer_gain: Dictionary[ShaderMaterial, float] = {}


func layer(shader: Shader, point: Vector3, axes: Basis, size: Vector3, gain: float,
		shape: Mesh = null) -> ShaderMaterial:
	if not live:
		return super.layer(shader,point,axes,size,gain,shape)
	if not _pool.has(shader): _pool[shader] = []
	var pool: Array = _pool[shader]
	var index: int = _used.get(shader,0)
	if index == pool.size():
		var geometry: Mesh = _quad
		if shape: geometry = shape
		elif shader == SHELL or shader == MISSILE: geometry = _ball
		elif shader == BEAM: geometry = _tube
		pool.append(_instance(geometry,shader))
	_used[shader] = index+1
	var instance: MeshInstance3D = pool[index]
	if not instance.visible: instance.show()
	var pose := Transform3D(axes*Basis.from_scale(size),point)
	if instance.transform != pose: instance.transform = pose
	var mat := instance.material_override as ShaderMaterial
	if shader == MISSILE: return mat
	if combat.grades_layers:
		combat._gains[mat] = gain
		var film := shader == RAVEN_ASH or shader == RAVEN_CRUST
		if shader == RING and skill == 1 and _ring_style == PERIMETER:
			film = instance.global_basis.x.length() >= Binding.CELL
		gain *= Binding.FILM_OPACITY if film else combat.accent
	# Guide filtering can attenuate a ring or replace a beam/lane shader.
	if shader == RING or shader == BEAM or shader == LANE or _layer_gain.get(mat,INF) != gain:
		mat.set_shader_parameter(&"gain",gain)
		_layer_gain[mat] = gain
	if shader != SHELL and shader != FLARE:
		mat.set_shader_parameter(&"clock",t)
	return mat


func ring(p: Vector3, radius: float, tint: Color, gain: float, style := 1, phase := 0., axes := HORIZONTAL) -> void:
	_ring_style = style
	super.ring(p,radius,tint,gain,style,phase,axes)


func flare(p: Vector3, radius: float, tint: Color, gain: float, spikes := .6) -> void:
	if gain <= .002 or radius <= .01: return
	var mat := layer(FLARE,p,view.basis,Vector3.ONE*radius,gain)
	mat.set_shader_parameter(&"tint",_linear(tint))
	mat.set_shader_parameter(&"phase",t*8.+p.x)
	if live and combat.suppress_spikes: spikes = 0.
	if _flare_spikes.get(mat,INF) != spikes:
		_flare_spikes[mat] = spikes
		mat.set_shader_parameter(&"spikes",spikes)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	match event.keycode:
		KEY_1, KEY_2, KEY_3:
			select_skill(event.keycode-KEY_1)
		KEY_SPACE:
			select_skill(skill)
		KEY_R:
			t = 0.
			playing = false
			advance(0.)


func _process(delta: float) -> void:
	if playing:
		advance(delta)
		if t > LENGTHS[skill]+.6:
			select_skill(skill)


func advance(delta: float) -> void:
	if live:
		domain = ground(to_local(combat.first.to / Binding.METRES))
	t += delta
	begin_frame()
	if not live:
		var marker := PERIMETER if skill in [1,2] else 3
		ring(ground(caster),extent.x*.98,Color(.25,.52,.8),.21,marker)
		for p in enemies:
			ring(ground(p),1.64,Color(.83,.37,.25),.175,marker)
	match skill:
		0: _annihilation()
		1: _barrage()
		2: _thunder()
	_strips.flush()
	end_frame()


func _annihilation() -> void:
	var charge := window(t,.0,.58,.66,.98)
	var release := window(t,.645,.68,.71,.92)
	var firing := window(t,.651,.784,2.05,2.29)
	var trail := window(t,.7,1.05,2.19,3.16)
	var focus := charge+firing*.82+release*1.6
	var shake := deg_to_rad(.31)*release
	if not live:
		camera.rotate_object_local(Vector3.RIGHT,shake*sin(t*141.))
		camera.rotate_object_local(Vector3.UP,shake*cos(t*163.))
		update_view()
	var source := muzzle
	var lane_length := 14.35-source.x if board_preview else 35.
	var axis := source.direction_to(combat.target()) if live else Vector3.RIGHT
	if axis.is_zero_approx(): axis = Vector3.RIGHT
	var frame := Basis(axis,Vector3.UP,axis.cross(Vector3.UP)).orthonormalized()
	if live: lane_length = source.distance_to(combat.target()) + 5.
	var panel := layer(LANE,ground(source)+axis*lane_length*.5,
			frame*HORIZONTAL,Vector3(lane_length*.5,CELL*1.8,1.),.56*window(t,.02,.28,.74,2.33))
	panel.set_shader_parameter("length_world",lane_length)
	panel.set_shader_parameter("burn",trail)
	segment(source,source+axis*lane_length,.056,GOLD,charge*.85,.92)
	# Converging feed from both flanks. Offset the controls so that strands
	# briefly leave the armor and read against the void.
	if charge > 0.:
		for i in mounts.size():
			var start := mounts[i]
			var side := -1. if i%2 == 0 else 1.
			var bow := start+Vector3(1.,.65+rand01(i),side*(1.5+rand01(i)*1.7))
			var c := source+Vector3(-.71,cos(i*1.5+t*6.)*1.32,side*.8)
			var u := fposmod(t*1.83+rand01(i*6.),1.)
			_curve(start,bow,c,source,0.,1.,.032,GOLD,charge*.45)
			_curve(start,bow,c,source,maxf(0.,u-.34),u,.061,GOLD,charge*1.2)
			flare(start.bezier_interpolate(bow,c,source,u),.37,GOLD,.54*charge)
	var contraction := 1.-smoothstep(.15,.69,t)
	for i in 3:
		var r := .53+i*.31+contraction*(.56+.31*i)
		var x := (.24+i*.61)*(.41+contraction)
		var spin := (1. if i%2 else -1.)*(t*(.32+.14*i)+.04*i)
		ring(source+axis*x,r,GOLD,charge*1.46+firing*.57,0,spin,frame*TRANSVERSE)
	if t >= .65 and t < 1.15:
		var elapsed := (t-.65)/.50
		ring(source+axis*(.25+5.*elapsed),.83+4.2*elapsed,
				GOLD,2.25*pow(1.-elapsed,2.),1,0.,frame*TRANSVERSE)
		burst(source,elapsed,HEAT,72,4.,31,Vector3(.47,0.,0.))
	flare(source,2.3+charge*1.35+release*3.8,GOLD,1.45*focus,1.)
	flash(source+Vector3(-.52,.83,.0),GOLD,focus*3.6+release*7.,6.)
	shield(source,Vector3.ONE*(.08+focus*.27),GOLD,2.25*focus,.6,0.)
	if firing > 0.:
		var reach := maxf(.03,lane_length*smoothstep(.65,.85,t))
		var width := (.055+.945*window(t,.655,.79,2.045,2.25))*(1.+release*.49)
		plasma_lance(source,reach,width,firing,frame,HEAT,GOLD)
	for i in (1 if live else 3):
		_beam_hit(i,source,trail)
	if trail > 0.:
		for i in 142:
			var age := fposmod(rand01(i)+t*.67,1.)
			var x := rand01(501+i)*minf(21.,lane_length-4.)+(1.-pow(1.-age,3.))*4.
			var drift := radial(i)*age*(.64+rand01(i+37)*2.91)
			var p := source+axis*x+drift
			var len := .072+rand01(i+140)*(.19+firing*.51)*(1.-age)
			var power := sin(PI*age)*trail
			segment(p-axis*len,p,.037+.047*rand01(i+47),HEAT,power*1.52)
			if i%5 == 0:
				flare(p,.42,HEAT,power*.67,.12)


func _curve(a: Vector3,b: Vector3,c: Vector3,d: Vector3,from: float,to: float,
		width: float,tint: Color,power: float) -> void:
	if power*(combat.accent if live else 1.) < .002: return
	ribbon(_curve_points.sample(a,b,c,d,from,to),width,tint,power,.025)


func _lance(source: Vector3, reach: float, width: float, power: float) -> void:
	plasma_lance(source, reach, width, power, Basis.IDENTITY, HEAT, GOLD)


func _beam_hit(i: int, source: Vector3, trail: float) -> void:
	var p := enemies[i]
	var age := t-(.71+.023*i)
	if age < 0. or t >= 3.14:
		return
	var pulse := fposmod(age*2.45,1.)
	var life := window(age,0.,.04,1.36-.03*i,1.58-.03*i)
	var hit := life*(.61+.69*pow(1.-pulse,3.))
	var point := combat.contact(i) if live else Vector3(p.x+.82,source.y,source.z)+Vector3.UP*.32
	flare(point,2.43+hit,GOLD,hit*1.33)
	shield(p,Vector3(2.09,1.19,1.19),GOLD,hit*.89+.24*trail,pulse,.6,i)
	flash(p+Vector3(.1,1.04,.67),GOLD,hit*4.+trail*1.1,4.)
	if t < 2.45:
		ring(point,.33+pulse*1.98,HEAT,(1.-pulse)*life*1.8,1,0.,TRANSVERSE)
	for j in 5:
		burst(point,(age-.32*j)/.87,IRON,45,3.1,17*i+j,Vector3(.69,0.,0.))


func _barrage() -> void:
	var lock := window(t,0.,.24,1.09,1.63)
	var target_radius := (combat.cell() if live else CELL)*2.+.81*(1.-smoothstep(.05,.36,t))
	ring(domain,target_radius,ICE,lock*.91,PERIMETER,t*.046)
	for i in mounts.size():
		_missile(i)
	_domain()
	var recover := window(t,1.05,1.36,2.06,2.62)+.82*window(t,2.61,2.81,3.04,3.65)
	var sweep := fposmod((t-1.07)*1.46,1.)
	raven_film.visible = recover > .001
	if raven_film.visible:
		var film := raven_film.material_override as ShaderMaterial
		if live and combat.grades_layers:
			combat._gains[film] = recover
			film.set_shader_parameter(&"gain",recover*combat.accent)
		else:
			film.set_shader_parameter(&"gain",recover)
		film.set_shader_parameter("phase",sweep)
		film.set_shader_parameter("clock",t)
	ring(ground(caster),3.17+sweep*.95,FROST,.39*recover*(1.-sweep),PERIMETER)
	flash(caster+Vector3(.6,2.21,1.17),Color(.32,.69,1.),recover*5.8,5.)


func _missile(i: int) -> void:
	var launch := .45+i*.061
	var flight := .61+.16*rand01(i+15.)+.048*(i%3)
	var age := t-launch
	var u := age/flight
	var side := -1. if i%2 == 0 else 1.
	var a := mounts[i]+Vector3(0.,.056,side*.045)
	var ping := window(age,-.39,-.14,.0,.18)
	flare(a,.81,ICE,ping*(.62+.48*sin(t*33.+i*.63)))
	flash(a+Vector3.UP*.24,ICE,ping*.32,1.41)
	if age < 0.:
		return
	var target: Vector3 = combat.shot(i) if live else enemies[[0,2,1,3,1,2,0,3,0,2,1,3][i]]
	var d := target+Vector3.UP*.41+radial(42+i)*.59
	if u <= 1.68:
		# Separate salvos in elevation. Both handles advance along the shot
		# so even the aft launchers clear the deck without looping back.
		var loft := 2.45+.74*(i%4)+.44*rand01(i+9)
		var spread := side*(1.75+.98*rand01(i+38))
		var b := a.lerp(d,.19)+Vector3(0.,loft,spread)
		var c := a.lerp(d,.78)+Vector3(0.,loft*.83,spread*.39)
		var head := minf(1.,u)
		var power := 1.-smoothstep(.94,1.68,u)
		var end := a.bezier_interpolate(b,c,d,head)
		_curve(a,b,c,d,maxf(0.,u-.77),head,.341,Color(.076,.34,1.),power*.56)
		_curve(a,b,c,d,maxf(0.,u-.69),head,.164,Color(.17,.56,1.),power*1.34)
		if u < 1.43:
			_curve(a,b,c,d,maxf(0.,u-.43),head,.069,Color(.68,.89,1.),power*1.18)
		if u < 1.:
			var dir := a.bezier_derivative(b,c,d,head).normalized()
			var cross := dir.cross(Vector3.UP).normalized()
			layer(MISSILE,end+dir*.19,Basis(cross,dir,cross.cross(dir)),Vector3(.056,.263,.056),1.)
			flare(end,1.09,FROST,1.46,.4)
			segment(end-dir*.48,end,.09,Color(.82,.94,1.),2.05)
		if age < .18:
			flare(a,1.87,ICE,1.48*(1.-age/.18))
	var impact := age-flight
	if impact < 0.:
		return
	# Leave a burning vent at the actual impact, even as the blast fades.
	var heat := window(impact,.018,.23,.41,1.63)*(1.-smoothstep(3.05,3.79,t))
	if heat > .001:
		var root := ground(d)+Vector3.UP*.055
		var pressure := .9+.21*sin(t*8.6+i*3.7)
		var height := (3.43+rand01(i+34)*1.66)*pressure*(.53+.47*heat)
		_ash_plume(root,height,.87+.24*rand01(i+73),heat*.89,40+i)
		var vent := root+Vector3.RIGHT.rotated(Vector3.UP,i*2.4)*.43
		_ash_plume(vent,height*.72,.74,heat*.62,54+i)
	if impact > .93:
		return
	var blast := exp(-impact*6.7)
	var radiance := .42*exp(-impact*3.4)+blast
	if impact < .52:
		var radius := .62+1.26*(1.-exp(-impact*10.))
		var bloom := layer(RAVEN_FIRE,d,view.basis,Vector3.ONE*radius,blast*1.26)
		_fire_sample(bloom,i*4.78,impact/.52)
	flare(d,1.59+blast*2.63,IRON,1.95*radiance)
	flare(d,1.38,Color(1.,.83,.56),2.7*blast,.39)
	flash(d+Vector3.UP*.66,Color(1.,.54,.18),blast*7.1,4.72)
	ring(d,.26+2.4*(1.-exp(-impact*6.)),IRON,1.39*exp(-impact*4.9),WAVEFRONT)
	var echo := impact-.073-.04*rand01(i)
	if echo > 0.:
		ring(d-Vector3.UP*.22,.21+1.94*(1.-exp(-echo*7.4)),Color(1.,.69,.19),1.12*exp(-echo*5.2),WAVEFRONT)
	shield(target,Vector3(1.94,1.08,1.15),IRON,blast*.74,impact*3.,.23,i)
	burst(d,impact/.87,IRON,44,3.25,50+i,Vector3(.08,.54,0.))


func _domain() -> void:
	var life := window(t,1.06,1.36,3.18,3.8)
	if live and combat.ignited and t >= 3.18: life = 1.
	if life <= 0.:
		return
	var ignite := window(t,2.57,2.68,2.74,3.13)
	var wave := smoothstep(2.65,3.16,t)
	var snap := smoothstep(2.39,2.65,t)*(1.-smoothstep(2.65,2.82,t))
	var spread := .14+.86*smoothstep(1.04,1.49,t)
	var radius := (combat.cell() * 1.32 if live else CELL * 2.) * spread
	var rim := radius*(1.-snap*.47)
	var mat := layer(RAVEN_CRUST,domain,HORIZONTAL,Vector3.ONE*(radius*1.04),life)
	mat.render_priority = -3
	mat.set_shader_parameter("ignition",ignite)
	mat.set_shader_parameter("spread",spread)
	ring(domain,rim*1.018,FROST,life*(.77+snap*.31),PERIMETER,t*.033)
	_ash_vents(radius,life,ignite)
	if t >= 2.65:
		var shock := (1.-wave)*life
		ring(domain,radius*(.53+1.14*pow(wave,.41)),FROST.lerp(IRON,minf(1.,wave*2.7)),1.2*shock,WAVEFRONT)
		ring(domain,radius*(.51+wave*1.04),IRON,shock*.91,WAVEFRONT)
		for i in enemies.size():
			var p := enemies[i]
			var age := t-2.65-rand01(i)*.063
			var heat := window(age,.0,.067,.102,.47)
			var height := (4.64+1.85*rand01(i+23))*heat
			if height > .01:
				var foot := ground(p)+Vector3(.4,0.,.48)
				for j in 4:
					var id := 4*i+j
					var offset := Vector3.RIGHT.rotated(Vector3.UP,id*2.4)*(.19+.13*j)
					var lift := height*(.5+.62*rand01(id+71))
					_ash_plume(foot+offset,lift,.81+.46*rand01(id),heat*.62,id)
				flare(p+Vector3.UP*.72,2.91,IRON,heat*1.23)
				flash(p+Vector3.UP*1.1,IRON,heat*4.4,4.88)
			burst(p,age/.85,IRON,38,3.3,i+67,Vector3(0.,.89,0.))
	var ember_count := 64 if live else 218
	for i in ember_count:
		var u := fposmod(t*(.4+.31*_noise[i+24])+_noise[i],1.)
		var a := i*2.4+t*.27
		var p := domain+Vector3(cos(a),0.,sin(a))*radius*sqrt(_noise[i+76])
		p.y += (2.29+_noise[i+16]*2.11)*u
		p += Vector3(.53*sin(a+u*4.),.0,.37*cos(a-u*6.))*u
		var power := life*sin(PI*u)*(.72+1.14*_noise[i+26])
		segment(p,p+Vector3(.041,.045+.19*_noise[i+30],.018),.048,IRON,power)
		if i%4 == 0:
			flare(p,.31,IRON,power*.62,.1)


func _fire_sample(mat: ShaderMaterial, phase: float, age: float) -> void:
	# A plume and a bloom may exchange pool slots as salvos land.
	if _fire_phase.get(mat,INF) != phase:
		mat.set_shader_parameter(&"phase",phase)
		_fire_phase[mat] = phase
	if _fire_age.get(mat,INF) != age:
		mat.set_shader_parameter(&"age",age)
		_fire_age[mat] = age


func _ash_plume(foot: Vector3, height: float, width: float, heat: float, id: int) -> void:
	var lean := .17*sin(1.73*id+t*4.6)+.14*rand01(id+47)
	var right := view.basis.x
	var rise := (Vector3.UP+right*lean).normalized()
	var face := Basis(right,rise,right.cross(rise).normalized())
	var plume := layer(RAVEN_FIRE,foot+rise*height*.5,face,Vector3(width,height*.5,1.),heat)
	_fire_sample(plume,id*3.71,-1.)
	# Extra receivers can extend the normal 0..65 plume range.
	while _noise.size() <= id*5+122: _noise.append(rand01(_noise.size()))
	# Corkscrew embers follow the updraft, then peel off the flame tip.
	for j in 5:
		var key := id*5+j
		var u := fposmod(_noise[key]+t*(.81+.67*_noise[key+118]),1.)
		var angle := key*2.4+u*5.
		var drift := Vector3.RIGHT.rotated(Vector3.UP,angle)*width*(.13+.47*u)
		var head := foot+rise*height*u+drift
		var tail := head-rise*(.08+.21*_noise[key+22])-Vector3.UP.cross(drift)*.34
		segment(tail,head,.039,IRON,heat*sin(PI*u)*3.1)


func _ash_vents(radius: float, life: float, ignite: float) -> void:
	var vent_count := 7 if live else 19
	var scale_f := 0.72 if live else 1.0
	for i in vent_count:
		var offset := Vector3.RIGHT.rotated(Vector3.UP,i*2.4)*radius*sqrt(_noise[i+54])*.82
		var root := domain+offset
		var pulse := .59+.26*sin(t*6.+i*1.4)+.15*cos(t*13.+i)
		var heat := life*(pulse+.36*ignite)
		var height := (1.36+heat*(1.54+2.29*_noise[36+i])) * scale_f
		_ash_plume(root,height,(.71+_noise[i]*.43)*scale_f,heat*.76,i+16)
		var drift := Vector3(.48*sin(t+i),.69+.56*pulse,.34*cos(t+i)) * scale_f
		var cloud := layer(RAVEN_ASH,root+drift,view.basis,Vector3(1.94+pulse,1.46,1.)*scale_f,life*.65)
		# Let the nearest billows overlap the fire without burying the hot cores.
		cloud.render_priority = 0
		cloud.set_shader_parameter("phase",3.63*i)


func _thunder() -> void:
	var charge := window(t,.0,.4,.5,.77)
	var discharge := window(t,.485,.521,.56,.83)
	var dominance := window(t,.54,.79,2.46,3.39)
	var cadence := floori(t*20.+.00001)
	if _crawls.is_empty():
		for i in 8: _crawls.append(Bolt.new())
		for i in 11: _vents.append(Bolt.new())
	while _strikes.size() < enemies.size():
		_strikes.append(Strike.new())
	var size := 3.87+1.41*(1.-smoothstep(.03,.49,t))
	var aura := .23+.09*sin(14.*t)
	ring(ground(caster),size,ARC,charge*1.18+dominance*aura,INDUCTION,t*.34)
	ring(ground(caster),size*.82,OZONE,charge*.81+dominance*.23,INDUCTION,-t*.19)
	for i in 8:
		var index := (i*5+cadence)%mounts.size()
		var a := mounts[index]+Vector3.UP*.058
		var b := mounts[(index+3)%mounts.size()]+Vector3.UP*.16
		var power := (charge+dominance*.52)*rand01(cadence*37+i)
		_crawls[i].displace(a,b,3,cadence*29+i,.34)
		ribbon(_crawls[i].points,.09,ARC,power*1.84)
		flare(a,.68,ARC,power*.78)
	_charge_motes(charge,dominance)
	_induction(charge,discharge)
	flash(caster+Vector3.UP*1.66,ARC,charge*1.47+discharge*10.+dominance*.75,6.8)
	flare(caster+Vector3.UP*.91,4.9,ARC,discharge*1.81)
	if t >= .5 and t < 1.27:
		var elapsed := t-.5
		var radius := 1.7+elapsed*38.5
		var power := 1.-smoothstep(.30,.77,elapsed)
		ring(ground(caster),radius,ARC,1.71*power,WAVEFRONT,t*.02)
		ring(ground(caster)+Vector3.UP*.18,radius*.88,OZONE,.63*power,WAVEFRONT,t*.05)
		for i in 32:
			var dir := _wave_axes[i]
			var p := ground(caster)+dir*radius
			var trail := p-dir*(.28+_noise[64+i]*1.06)
			var drift := Vector3.UP.cross(dir)*(.14+_noise[i]*.14)
			segment(trail+drift,p,.027,ARC,power*_noise[i]*.74)
	for i in enemies.size():
		var start := muzzle if i == 0 else enemies[i-1]+Vector3.UP*.78
		var end := enemies[i]+Vector3.UP*.78
		var age := t-.748-.178*i
		if age < 0.:
			break
		_strikes[i].refresh(i,cadence)
		var touched := age-ARC_FLIGHT
		var back := t-ARC_RETURN-(enemies.size()-1-i)*RETURN_STEP
		var surge := window(back,-.032,0.,.038,.19)
		var strike := window(age,0.,.033,1.56-.178*i,1.93-.159*i)
		if strike > 0.:
			var contact := start.lerp(end,clampf(age/ARC_FLIGHT,.0,1.))
			var front := 1.-smoothstep(.016,.178,touched)
			_lightning(start,contact,i,cadence,strike*(.32+front+surge*.69),back)
		if touched >= 0.:
			_corona(i,end,touched,cadence)
			restore_shield(caster,extent+Vector3(.52,1.12,.62),touched,ARC)
	var load_level := window(t,1.54,1.96,2.29,2.94)
	var phase := fposmod((t-1.38)*1.39,1.)
	var shell_size := Vector3(extent.x+.52,extent.y+1.12,extent.z+.62)
	shield(caster,shell_size,ARC,load_level*.43+.11*dominance,1.-phase,.28)
	restore_shield(caster,shell_size,t-ARC_RETURN-RETURN_STEP*enemies.size(),FROST)
	flare(muzzle,2.54,ARC,window(t,.67,.83,2.28,2.64)*1.18)
	flash(muzzle+Vector3(-.93,.71,.07),ARC,2.65*dominance,4.2)


func _induction(charge: float, discharge: float) -> void:
	if charge+discharge < .001:
		return
	# Opposing banks wind towards a common focus just above the bow.
	var core := muzzle+Vector3.UP*.68
	var focus := smoothstep(.04,.5,t)
	for i in 4:
		var socket := mounts[i]
		for k in 21:
			var u := k*.05*focus
			var a := i*PI*.5+u*3.9-t*7.2
			var loop := Vector3(0,.84+.93*cos(a),1.63*sin(a))
			_feed[k] = socket.lerp(core,u)+loop*sin(u*PI)
		ribbon(_feed,.103,ARC,charge*1.29,.08)
		flare(_feed[-1],.74,FROST,charge*focus)
	flare(core,1.92,FROST,focus*charge*1.52,.95)
	if t < .5:
		return
	# The coil vents into the expanding front. Leave the middle open.
	var u := clampf((t-.5)/.33,0.,1.)
	for i in 11:
		var axis := Vector3.RIGHT.rotated(Vector3.UP,TAU*i/11.+.24)
		var foot := caster+axis*(1.7+(t-.5)*38.5)
		var root := core.lerp(foot,u*.92)
		_vents[i].displace(root,ground(foot),4,91*i+floori(t*12.),.59)
		ribbon(_vents[i].points,.149,OZONE,discharge*1.46,.17)
		flare(ground(foot),1.08,ARC,discharge*1.17)


func _charge_motes(charge: float, dominance: float) -> void:
	var energy := .99*charge+dominance*.41
	for i in 68:
		var u := fposmod(t*(1.27+.4*_noise[i])+_noise[i+11],1.)
		var axis := _mote_axes[i]
		axis.y = u*2.81-1.24
		var p := caster+axis*(1.1-u*.34)
		segment(p-_mote_lengths[i],p,.037,ARC,sin(PI*u)*energy)


func _lightning(a: Vector3, b: Vector3, index: int, cadence: int, power: float, back: float) -> void:
	var cached := _strikes[index]
	var id := cadence*47+index*821
	var dist := a.distance_to(b)
	var width := .254 if index == 0 else .206
	cached.main.displace(a,b,5,index*821+87,dist*.127)
	cached.main.jitter(cached.jitter,minf(.092,dist*.036))
	var path := cached.main.points
	var gaps := smoothstep(2.25,2.64,t)*1.2-.1
	var strength := power*(.82+.18*rand01(id+63))
	ribbon(path,width*2.48,OZONE,strength*.55,1.,.8,gaps)
	ribbon(path,width,ARC,strength*2.14,1.,.85,gaps)
	if back >= 0. and back < RETURN_STEP:
		var tip := roundi(32.*(1.-back/RETURN_STEP))
		_return_path.resize(mini(33-tip,11))
		for k in _return_path.size():
			_return_path[k] = path[tip+k]
		ribbon(_return_path,width*1.68,FROST,2.7,1.,.07)
		flare(path[tip],2.24,FROST,2.43)
	for j in 4:
		var ix := 2+floori(rand01(id+39*j)*22.)
		var start := path[ix]
		var tip := path[ix+6]+cached.fork_offsets[j]*(.73+dist*.114)
		var fork := cached.forks[j]
		fork.displace(start,tip,3,id+j*53,.37)
		ribbon(fork.points,width*.39,ARC,strength*(.65+.63*rand01(id+j)),1.,.025,gaps)
		if j%2 == 0:
			var sub := cached.branches[j >> 1]
			sub.displace(fork.points[4],tip+cached.branch_offsets[j >> 1],2,id*3+j,.2)
			ribbon(sub.points,.048,OZONE,strength*.84,.87,.015,gaps)
	for j in 2:
		var leader := cached.leaders[j]
		leader.displace(path[j*12],path[j*12+18],4,id*7+j,.42)
		ribbon(leader.points,.068,ARC,strength*.79,.12,.79,gaps)


func _corona(i: int, point: Vector3, age: float, cadence: int) -> void:
	var envelope := window(age,.025,.067,1.57-i*.16,2.06-i*.14)
	var u := fposmod(age*1.85,1.)
	var bite := exp(-age*14.)
	var hit := envelope*(.34+.47*pow(1.-u,3.))+1.48*bite
	var center := enemies[i]
	flash(point+Vector3.UP*.64,ARC,hit*4.5,4.75)
	flare(point,1.84+hit,ARC,hit*1.13)
	ring(center,.42+2.39*(1.-exp(-age*9.)),FROST,bite*2.74,WAVEFRONT)
	burst(point,age/.39,FROST,31,2.63,i+135,Vector3.UP*.81)
	ring(center,.89+u*1.39,ARC,envelope*1.12*(1.-u),WAVEFRONT)
	shield(center,Vector3(2.,1.18,1.16),ICE,hit*.48,u,.32,i)
	if envelope*1.51*(combat.accent if live else 1.) >= .002:
		var offsets := _strikes[i].corona
		for j in 3:
			for k in 17:
				var theta := age*5.6+j*TAU/3.+.091*k
				_loop[k] = center+Vector3(cos(theta)*1.83,.47*sin(theta*2.+i),sin(theta)*1.1)+offsets[j*17+k]
			ribbon(_loop,.059,ARC,envelope*1.51,1.,.04)
	for j in 3:
		var start := j*.451
		if start < 1.68-.147*i:
			burst(point,(age-start)/.91,TUNGSTEN,36,3.18,i*4+j,Vector3(.25,.51,.32))
	var flicker_gain := window(t,.78+.18*i,1.12+.18*i,2.53,3.38)
	for j in 16:
		var k := i*41+j
		var drift := _strikes[i].sparks[j]*(.84+age*.86)
		var p := point+drift
		var flicker := .28+.72*rand01(k+cadence)
		segment(p,p+drift.normalized()*.11,.048,ARC,flicker*flicker_gain)
