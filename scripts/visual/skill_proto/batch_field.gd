extends "field.gd"

const PHASE := preload("phase.gdshader")
const SIGIL := preload("sigil.gdshader")
const JumpIn := preload("jump_in/arrival.gd")
const WAKE := preload("wake.gdshader")
const DOME := preload("pulse_dome.gdshader")
const VORTEX := preload("vortex.gdshader")
const LENS := preload("gravity_lens.gdshader")
const SKY := Color(.17,.7,1.)
const AMBER := Color(1.,.56,.082)
const WHITE := Color(.96,.987,1.)
const JADE := Color(.055,1.,.65)
const TEAL := Color(.02,.98,.87)
const ION := Color(.11,.88,1.)
const GOLD := Color(1.,.77,.32)
const VIOLET := Color(.54,.2,1.)
const COBALT := Color(.14,.37,1.)
const FROST := Color(.54,.86,1.)
const FIRE := Color(1.,.19,.045)
const LILAC := Color(.72,.56,1.)

# Preserve a centered transform for each GLB. Only the opaque model moves.
# Phase layers share its meshes, without inheriting its visibility.
class Hull:
	var model: Node3D
	var origin: Vector3
	var offset: Vector3
	var bounds: AABB
	var parts: Array[MeshInstance3D] = []
	var copies: Array[Node3D] = []
	var used := 0
	var center: Vector3

	func pose(p: Vector3, solid := true) -> void:
		center = p
		model.position = offset+p
		model.visible = solid

	func box() -> AABB:
		return AABB(bounds.position+center,bounds.size)

var hulls: Array[Hull] = []
var mounts: Array[Vector3] = []
var _domes: Array[MeshInstance3D] = []
var _active_domes := 0
var _arrival: JumpIn


func place(id: StringName, p: Vector3, size: float, direction: Vector3) -> void:
	ship(id,p,size,direction.normalized(),hulls.is_empty())
	var h := Hull.new()
	h.model = fleet.get_child(-1)
	h.origin = p
	h.offset = h.model.position-p
	h.pose(p)
	h.parts.assign(hull_meshes(h.model).filter(Binding.valid_part))
	if live or h.parts.is_empty():
		h.bounds = AABB(-extent,extent*2.)
		if not h.parts.is_empty():
			var tr := part_transform(h.parts[0])
			h.bounds = tr*h.parts[0].get_aabb()
			h.bounds.position -= h.bounds.get_center()
		hulls.append(h)
		return
	h.bounds = h.parts[0].global_transform*h.parts[0].get_aabb()
	for part in h.parts:
		h.bounds = h.bounds.merge(part.global_transform*part.get_aabb())
	h.bounds.position -= p
	hulls.append(h)


func hulls_clear() -> bool:
	for i in hulls.size():
		var a := hulls[i]
		if not a.model.visible:
			continue
		for j in i:
			var b := hulls[j]
			if b.model.visible and a.box().grow(.04).intersects(b.box()):
				print("Hull ",i," ",a.box()," overlaps ",j," ",b.box())
				return false
	return true


func overlay(h: Hull, p: Vector3, color: Color, power: float, sweep: float, ghost := true,
		scale_factor := 1., victim := -1) -> void:
	if power < .002 or scale_factor < .01:
		return
	var candidates: Array = combat.parts(h.model,victim) if live else h.parts
	h.parts.assign(candidates.filter(Binding.valid_part))
	if h.parts.is_empty(): return
	while h.used < h.copies.size():
		var existing := h.copies[h.used]
		if is_instance_valid(existing):
			if existing.is_inside_tree() and existing.get_child_count() == h.parts.size():
				break
			existing.queue_free()
		h.copies.remove_at(h.used)
	if h.used == h.copies.size():
		var copy := Node3D.new()
		fleet.add_child(copy)
		h.copies.append(copy)
		for part in h.parts:
			var layer_mesh := _instance(part.mesh,PHASE)
			layer_mesh.reparent(copy,false)
			layer_mesh.transform = part.global_transform
			layer_mesh.position -= h.center
	var echo := h.copies[h.used]
	h.used += 1
	echo.visible = true
	echo.position = p
	echo.scale = Vector3.ONE*scale_factor
	if live:
		var tr := part_transform(h.parts[0])
		h.bounds = tr*h.parts[0].get_aabb()
		for i in range(1,h.parts.size()):
			h.bounds = h.bounds.merge(part_transform(h.parts[i])*h.parts[i].get_aabb())
		for i in h.parts.size():
			var surface: MeshInstance3D = echo.get_child(i)
			var mesh := h.parts[i]
			surface.mesh = mesh.mesh
			surface.transform = part_transform(mesh)
			surface.position -= h.bounds.get_center()
			combat.track_material(surface.material_override)
	for part: MeshInstance3D in echo.get_children():
		var mat: ShaderMaterial = part.material_override
		mat.set_shader_parameter("tint",_linear(color))
		mat.set_shader_parameter("clock",t)
		mat.set_shader_parameter("center",p)
		mat.set_shader_parameter("gain",power)
		mat.set_shader_parameter("length_x",h.bounds.size.x*scale_factor)
		mat.set_shader_parameter("sweep",sweep)
		mat.set_shader_parameter("ghost",1. if ghost else 0.)


func begin_shot() -> void:
	begin_frame()
	if _arrival:
		_arrival.visible = false
	_active_domes = 0
	for h in hulls:
		h.used = 0
		if live: h.origin = caster if h == hulls[0] else combat.target(hulls.find(h)-1)
		h.pose(h.origin)


func end_shot(allies: int) -> void:
	for i in hulls.size():
		var h := hulls[i]
		for j in range(h.used,h.copies.size()):
			if is_instance_valid(h.copies[j]): h.copies[j].visible = false
		if not live and h.model.visible:
			var tint := SKY if i <= allies else Color(.94,.32,.2)
			sigil(ground(h.center),h.bounds.get_longest_axis_size()*.51,tint,.13,5)
	for i in range(_active_domes,_domes.size()):
		_domes[i].visible = false
	end_frame()


func follow(offset: Vector3, zoom: float, amount: float) -> void:
	if live: return
	camera.position += amount*(offset-view.basis.z*zoom)
	update_view()


func sigil(p: Vector3, radius: float, tint: Color, gain: float, mode: int, spin := 0.,
		axes := HORIZONTAL) -> void:
	if radius < .01 or gain < .001:
		return
	var mat := layer(SIGIL,p,axes,Vector3.ONE*radius*1.2,gain)
	mat.set_shader_parameter("tint",_linear(tint))
	mat.set_shader_parameter("mode",mode)
	mat.set_shader_parameter("spin",spin)


func priority_lock(p: Vector3, radius: float, power: float) -> void:
	var foot := ground(p)
	var right := view.basis.x
	var plane := Basis(right,Vector3.UP.cross(right)*.88,Vector3.UP)
	var crimson := Color("ff3022")
	sigil(foot,radius,crimson,.69*power,1,0.,plane)
	# Attach two tapering verticals to the outboard intersections.
	var upright := Basis(right,Vector3.UP,right.cross(Vector3.UP))
	sigil(foot,radius,crimson,.47*power,6,0.,upright)


func dome(foot: Vector3, r: float, height: float, color: Color, power: float) -> void:
	if power < .002 or r < .01:
		return
	if _active_domes == _domes.size():
		_domes.append(_instance(_ball,DOME))
	var wave := _domes[_active_domes]
	_active_domes += 1
	wave.visible = true
	wave.position = foot
	wave.scale = Vector3(r,height,r)
	var mat: ShaderMaterial = wave.material_override
	mat.set_shader_parameter("gain",power)
	mat.set_shader_parameter("clock",t)
	mat.set_shader_parameter("tint",_linear(color))


func curve(a: Vector3, b: Vector3, c: Vector3, d: Vector3, start: float, stop: float,
		width: float, color: Color, power: float, tail := .04) -> void:
	if start >= stop or power < .002:
		return
	var points := PackedVector3Array()
	for k in 33:
		points.append(a.bezier_interpolate(b,c,d,lerpf(start,stop,k/32.)))
	ribbon(points,width,color,power,tail)


func motes(p: Vector3, color: Color, power: float, spread: Vector3, seed_id: int, count := 25) -> void:
	if power < .002:
		return
	for i in count:
		var k := i+seed_id*37
		var u := fposmod(t*(.53+rand01(k+98)*.66)+rand01(k+77),1.)
		var dir := radial(k)
		var v := Vector3(dir.x,.0,dir.z)*spread
		var at := p+v*(.67+.61*u)+Vector3.UP*spread.y*(u-.26)
		var energy := power*sin(PI*u)*(.45+.91*rand01(k+67))
		segment(at,at+Vector3.UP*(.047+.17*rand01(k+47)),.045,color,energy)
		if i%4 == 0:
			flare(at,.38,color,energy*.65,.2)


func fork(a: Vector3, b: Vector3, id: int, width: float, color: Color, power: float, bend := .14) -> void:
	if power < .005:
		return
	var path := PackedVector3Array([a,b])
	var key := floori(t*19.)*59+id*263
	var dist := a.distance_to(b)
	var axis := a.direction_to(b)
	for level in 5:
		var refined := PackedVector3Array([a])
		for k in path.size()-1:
			var noise := radial(key+k+level*117)
			var delta := (noise-axis*noise.dot(axis))*dist*bend
			refined.append(path[k].lerp(path[k+1],.5)+delta)
			refined.append(path[k+1])
		path = refined
		bend *= .58
	ribbon(path,width*1.94,color,power*.42,1.,.5)
	ribbon(path,width,color,power*1.49,1.,.81)
	for k in 4:
		var j := 2+floori(rand01(key+k)*20.)
		var branch := PackedVector3Array([path[j]])
		var v := (radial(key+k*17)+axis*.57)*dist*.27
		for n in range(1,8):
			branch.append(path[j]+v*(n/7.)+radial(key+112*k+n)*dist*.045)
		ribbon(branch,width*.53,color,power,1.,.01)


func stun(p: Vector3, power: float, index: int, radius: float, color: Color) -> void:
	if power < .002:
		return
	var top := p+Vector3.UP*1.13
	sigil(top,radius,color,.61*power,3,-t*.76+index)
	for i in 2:
		var theta := t*2.91+index+i*PI
		var arc := PackedVector3Array()
		for k in 16:
			var angle := theta+.106*k
			var noise := radial(index*371+floori(t*18.)*73+i*39+k)*.126
			arc.append(p+Vector3(cos(angle)*1.51,.42*sin(angle*3.),sin(angle))*.99*radius+noise)
		ribbon(arc,.062,color,power*1.43,1.,.06)


func cross_flare(p: Vector3, size: float, color: Color, power: float) -> void:
	flare(p,size*1.45,color,power*1.88,1.)
	for i in 4:
		var dir := view.basis.x.rotated(view.basis.z,i*PI*.5+.22)
		segment(p+dir*size*(.62 if i%2 else 1.),p,.088,color,1.85*power,.002)


# The ship materializes at PLAY 1.8. Fit the buildup into the preceding 0.6 s
# and leave the blast and afterglow at their authored speed.
func jump_in(p: Vector3, age: float, hull_length: float) -> void:
	var time := JumpIn.IMPACT + age * (3.0 if age < 0.0 else 1.0)
	if time <= 0.0 or time >= JumpIn.END:
		return
	if not _arrival:
		_arrival = JumpIn.new()
		add_child(_arrival)
	_arrival.visible = true
	_arrival.sample_at(view, p, hull_length, time)


# Move only the wavefront. The GLB is either at one endpoint or absent.
func blink(h: Hull, dest: Vector3, start: float, stop: float, tint: Color, echo: Color,
		ghost_count: int, lock_start: float, jump_drive := false) -> void:
	var a := h.origin
	var axis := a.direction_to(dest)
	var span := a.distance_to(dest)
	var side := axis.cross(view.basis.z).normalized()
	var facing := Basis(axis,side,axis.cross(side))
	var transverse := Basis(Vector3.UP.cross(axis),Vector3.UP,axis)
	var lock := window(t,lock_start,start-.05,stop,stop+.52)
	var phase := clampf((t-start)/(stop-start),0.,1.)
	var trail := window(t,start,start+.039,stop+.04,stop+(.42 if h != hulls[0] else .86))
	var lift := window(t,start-.142,start,start+.035,start+.28)
	var land := window(t,stop-.072,stop,stop+.039,stop+.352)
	h.pose(dest if t >= stop else a,t < start or t >= stop)
	for p: Vector3 in [a,dest]:
		sigil(ground(p),h.bounds.size.x*.58,tint,lock*.49,4,-t*.43)
	if lock+trail > .001:
		var mat := layer(WAKE,a.lerp(dest,.5),facing,Vector3(span*.5,1.22,1.),trail*1.41)
		mat.set_shader_parameter("tint",_linear(tint))
		mat.set_shader_parameter("charge",lock*.63)
		mat.set_shader_parameter("span",span)
		mat.set_shader_parameter("head",phase)
		segment(a,dest,.034,tint,lock*.47,.84)
	var head := a.lerp(dest,phase)
	if phase > 0. and phase < 1.:
		flare(head,3.42,tint,2.26,1.)
		sigil(head,1.56,tint,.65,4,t,transverse)
		segment(head-axis*span*.16,head,.27,WHITE,2.05)
	var after := window(t,start-.012,start+.02,stop+.06,stop+1.07)
	var collapse := 1.-smoothstep(.02,1.,phase) if h != hulls[0] else 1.
	overlay(h,a,echo,after*.83,phase,true,collapse)
	for i in ghost_count:
		var f := (i+1.)/(ghost_count+1.)
		var age := t-lerpf(start,stop,f)
		var power := window(age,-.02,.014,.105,.53)
		var anchor := a.lerp(dest,f)+Vector3.UP*(.87+.37*sin(PI*f))
		overlay(h,anchor,echo,power*.75,clampf(age*3.,0.,1.),true,.72)
	for k in 23:
		var v := radial(k+77)*Vector3(.74,1.03,1.06)
		var f := rand01(k)*.82
		var u := minf(1.,phase+rand01(k+8)*.12)
		var p0 := a.lerp(dest,f*u)+v
		var p1 := a.lerp(dest,minf(u,(f+.08+rand01(67+k)*.33)*u))+v
		segment(p0,p1,.037+rand01(k+57)*.046,tint,trail*(.31+rand01(k+15)))
	for j in 2:
		if j == 1 and jump_drive:
			jump_in(dest,t-stop,h.bounds.get_longest_axis_size())
			continue
		var p := dest if j else a
		var power := land if j else lift
		var age := t-(stop if j else start)
		flare(p+Vector3.UP*.89,4.52,tint,1.95*power)
		flash(p+Vector3.UP*1.66,tint,power*6.,5.)
		if age >= 0. and age < .54:
			var wave := age/.54
			ring(p,.6+3.42*sqrt(wave),tint,1.87*(1.-wave),1,0.,transverse)
			ring(ground(p),.6+4.16*sqrt(wave),tint,1.43*(1.-wave),1)
			burst(p,wave,tint,39,3.2,51+j,axis*.36)
	var settle := window(t,stop-.01,stop+.06,stop+.55,stop+2.45)
	overlay(h,dest,tint,settle*(.72+.14*sin(t*11.)),1.05-fposmod((t-stop)*1.15,1.)*1.1,false)
	var dust := window(t,start,stop,stop+.67,stop+2.34)
	if dust > .01:
		for k in 126:
			var u := fposmod(rand01(k)+t*(.52+.27*rand01(k+13)),1.)
			var p := a.lerp(head,rand01(k+175))+radial(k+235)*(.72+1.64*u)+axis*u*1.26
			segment(p-axis*(.062+rand01(k+90)*.32),p,.054,tint,sin(PI*u)*dust*1.38)
			if k%7 == 0:
				flare(p,.37,tint,sin(PI*u)*dust*.74,.1)


func emp_missile(i: int, a: Vector3, d: Vector3, launch: float, impact: float, frame := Basis.IDENTITY) -> void:
	var u := (t-launch)/(impact-launch)
	if u >= 1.17:
		return
	var fan := i-2.
	var b := a+frame*Vector3(-.96+.74*maxf(0.,fan)*fan,5.07+.31*fan,fan*3.93)
	var c := d+frame*Vector3(-2.72,6.35 if i == 0 else 4.31+.43*fan,fan*1.37)
	var head := minf(1.,u)
	var power := 1.-smoothstep(.97,1.17,u)
	var p := a.bezier_interpolate(b,c,d,head)
	curve(a,b,c,d,maxf(.0,u-.44),head,.257,COBALT,power*.92)
	curve(a,b,c,d,maxf(.0,u-.32),head,.119,SKY,power*1.18)
	curve(a,b,c,d,maxf(.0,u-.21),head,.044,FROST,power*1.35)
	if u < 1.:
		var axis := a.bezier_derivative(b,c,d,head).normalized()
		var right := axis.cross(Vector3.UP).normalized()
		var axes := Basis(right,axis,right.cross(axis))
		layer(MISSILE,p+axis*.31,axes,Vector3(.094,.397,.094),1.)
		segment(p-axis*.71,p,.143,FROST,1.93)
		flare(p,1.17,SKY,1.27)
		flare(a,1.83,FROST,1.38*(1.-smoothstep(.0,.23,u)))
		burst(a,u*3.32,SKY,19,1.74,30+i,Vector3.UP*.6)


func _tether(a: Vector3,b: Vector3,c: Vector3,d: Vector3,tail: float,head: float,
		power: float,index: int) -> void:
	var beam := power*(.91+.12*sin(t*16.+index))
	curve(a,b,c,d,tail,head,.31,JADE,beam*.52,.89)
	curve(a,b,c,d,tail,head,.075,TEAL,beam*1.16,.93)
	for j in 2:
		var braid := PackedVector3Array()
		for k in 55:
			var u := lerpf(tail,head,k/54.)
			var angle := 19.*u-7.*t+j*PI
			var v := Vector3(0,cos(angle),sin(angle))*.074*sin(u*PI)
			braid.append(a.bezier_interpolate(b,c,d,u)+v)
		ribbon(braid,.046,JADE,beam*.8,.52,.82)
	if head < 1.:
		flare(a.bezier_interpolate(b,c,d,head),1.45,TEAL,power)
	for j in 4:
		var u := fposmod(t*.694+j*.25+index*.083,1.)
		if u < tail or u > head:
			continue
		var p := a.bezier_interpolate(b,c,d,u)
		var size := .19+.077*sin(u*PI)
		var hex := PackedVector3Array()
		for k in 7:
			var ang := k*TAU/6.+t*2.23
			hex.append(p+view.basis*Vector3(cos(ang),sin(ang),0)*size)
		ribbon(hex,.068,JADE,1.43*power)
		curve(a,b,c,d,maxf(tail,u-.14),u,.136,JADE,power)
		flare(p,.61,TEAL,power*.65,.1)


func _capacitor(a: Vector3, target: Vector3, id: int, life: float) -> void:
	var d := target+Vector3.UP*.53
	var dir := a.direction_to(d)
	var side := dir.cross(Vector3.UP).normalized()
	var u := fposmod((t-1.15)*2.13+.093*id,1.)
	var power := life*(.71+.36*sin(PI*u))
	var b := a+Vector3.UP*1.42+side*1.7
	var c := d+Vector3.UP*1.03+side*.82
	curve(a,b,c,d,0.,1.,.32,SKY,power*.61,.76)
	curve(a,b,c,d,0.,1.,.062,FROST,power,.61)
	flare(a,.91,SKY,power)
	flare(d,1.67,SKY,power)
	flash(d+Vector3.UP*.44,SKY,power*1.83,2.31)
	var drift := PackedVector3Array()
	for k in 37:
		var s := k/36.
		var ripple := sin(PI*s)*(.19*sin(21.*s-t*17.)+.055*cos(s*92.+t*23.))
		drift.append(a.bezier_interpolate(b,c,d,s)+side*ripple)
	ribbon(drift,.062,SKY,power*.84,.79,.92)
	for j in 2:
		var f := fposmod(u+j*.5,1.)
		var path_dir := a.bezier_derivative(b,c,d,f).normalized()
		var at := a.bezier_interpolate(b,c,d,f)
		curve(a,b,c,d,maxf(0.,f-.19),f,.123,SKY,power)
		segment(at-path_dir*.33,at,.068,FROST,1.14*power)
		var theta := t*3.81+id+j*PI
		var radial_dir := Vector3.RIGHT.rotated(Vector3.UP,theta)
		var spark := target+radial_dir*1.64+Vector3.UP*.41
		segment(spark-Vector3.UP.cross(radial_dir)*.31,spark,.047,SKY,power*.8)
	ring(target,.93+u*.91,SKY,life*(1.-u)*1.34,1)
