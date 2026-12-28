extends RefCounted

enum Layer { JET, NOZZLE, RING, SPILL, IMPACT, BLINK }

const Field := preload("../field.gd")
const Arrival := preload("../jump_in/arrival.gd")
const CHARGE := preload("navitas.gdshader")
const AEGIS := preload("navitas_prow.gdshader")
const SHEEN := preload("navitas_armor.gdshader")
const START := Vector3(-4.65, 0., .68)
const FOE := Vector3(4.81, -.08, -.31)
const SIZE := 3.52
const FOE_SIZE := 3.21
const LEAVE := .83
const LAND := 1.035
const BLUE := Color("457aff")
const ICE := Color("c4ecff")
const GOLD := Color("ffbc54")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
# The reinforced nose reaches contact before either solid bounding box can.
var contact := FOE-X*FOE_SIZE*.5 + Vector3(0,.2,.41)
var stop := Vector3(contact.x-2.12,0.,contact.z+.15)
var arrival := Arrival.new()
var hull: Node3D
var home: Vector3
var foe: Node3D
var idle: Vector3
var ports: Array[Vector3] = []
var shield: MeshInstance3D
var armor := ShaderMaterial.new()


func arrange(f: Field) -> void:
	f.frame_camera(Vector3(-1.03,.08,0),16.58,-15.,34.)
	f.ship("navitas",START,SIZE,X,true)
	hull = f.fleet.get_child(0)
	home = hull.position
	armor.shader = SHEEN
	f.skin(hull, armor)
	for s in [-1.,1.]:
		ports.append(f.hardpoint(Vector3(-.94,.17,.71*s))+Z*.096*s)
	f.ship("brutix",FOE,FOE_SIZE,-X)
	foe = f.fleet.get_child(1)
	idle = foe.position
	f.fleet.add_child(arrival)
	var cap := QuadMesh.new()
	cap.subdivide_width = 80
	cap.subdivide_depth = 52
	shield = f._instance(cap,AEGIS)
	shield.extra_cull_margin = 4.
	shield.reparent(f.fleet,false)


func _optic(f: Field, mode: Layer, p: Vector3, axes: Basis, w: float, h: float, power: float) -> void:
	if power > .001:
		var m := f.layer(CHARGE,p,axes,Vector3(w,h,1.),power)
		m.set_shader_parameter("mode",mode)


func _drive(f: Field, t: float, pos: Vector3, u: float) -> void:
	var eye := f.view.basis
	var side := eye.z.cross(X).normalized()
	var thrust := Basis(X,side,X.cross(side))
	var burn := Field.window(t,.35,.51,.87,1.21)
	var kick := Field.window(t,.41,.49,.54,.71) + Field.window(t,.69,.79,.85,.92)
	for p in ports:
		var nozzle := p+pos-START
		var span := 1.02*burn+.47*kick
		_optic(f,Layer.JET,nozzle-X*span,thrust,span+.01,.62,burn*.77+kick*.49)
		_optic(f,Layer.NOZZLE,nozzle,eye,1.28,1.06,burn*.82+kick*.58)
		f.flash(nozzle+Y*.32,BLUE,2.37*burn+3.*kick,2.63)
		f.flare(nozzle,.98,ICE,kick*1.45,.32)
		f.burst(p,(t-.43)/.36,BLUE,24,1.22,42,-X*1.32)
	var trail := Field.window(t,LEAVE-.012,LEAVE+.062,LAND,LAND+.29)
	if trail < .001:
		return
	var axis := START.direction_to(stop)
	var across := eye.z.cross(axis).normalized()
	var along := Basis(axis,across,axis.cross(across))
	var tail := START-axis*1.78
	var head := pos+axis*.98
	_optic(f,Layer.BLINK,(tail+head)*.5,along,tail.distance_to(head)*.5,1.28,trail)
	for i in 31:
		var v := Field.radial(i+49)*Vector3(.14,.72,.94)
		var a := tail+v
		var b := head+v*.74
		f.segment(a.lerp(b,Field.rand01(i+57)*.63),b,.032+.041*Field.rand01(i),ICE if i%4==0 else BLUE,trail)
	f.flare(pos,2.28,ICE,sin(PI*u)*2.4)


func draw(f: Field, t: float) -> void:
	if f.live:
		contact = f.combat.contact(0)
		stop = f.combat.destination()
	var age := t-LAND
	var u := smoothstep(LEAVE,LAND,t)
	var recoil := Field.window(age,0.,.106,.13,.48)
	var settle := Field.window(age,.06,.31,3.56,4.)
	var center := f.combat.point(f.combat.first.source_id) if f.live else START.lerp(stop,u)-X*(.32*recoil+.16*settle)
	# The only solid poses are at the launch and arrival endpoints.
	hull.visible = t < LEAVE or age >= 0.
	hull.position = home+(center-START if age >= 0. else Vector3.ZERO)
	foe.position = idle+X*.47*Field.window(age,0.,.13,.21,.64)
	var lock := Field.window(t,.015,.34,LAND+.17,LAND+.56)
	var hit := exp(-age*6.) if age >= 0. else 0.
	shield.visible = lock > .001
	shield.position = center
	shield.material_override.set_shader_parameter("lock_amount",lock)
	shield.material_override.set_shader_parameter("clock",t)
	shield.material_override.set_shader_parameter("shock",hit)
	armor.set_shader_parameter("gain",settle)
	armor.set_shader_parameter("clock",age)
	armor.set_shader_parameter("center",center)
	f.flash(center+X*1.89+Y*.37,GOLD,2.7*lock+settle,2.66)
	_optic(f,Layer.SPILL,Field.ground(center),Field.HORIZONTAL,2.72,1.97,.46*lock+.25*settle)
	_drive(f,t,center,u)
	# Retain the native cyno_jump_in PLAY curves, with materialization at 1.8.
	var play := Arrival.IMPACT+age*(3. if age < 0. else 1.)
	arrival.visible = play >= 0. and play <= Arrival.END
	if arrival.visible:
		arrival.sample_at(f.view,stop,SIZE,play)
	if age < 0. or age >= 1.09:
		return
	var radius := .41+4.27*(1.-exp(-age*6.2))
	_optic(f,Layer.RING,contact,Field.HORIZONTAL,radius,radius,1.-smoothstep(.09,.73,age))
	_optic(f,Layer.IMPACT,contact,f.view.basis,2.13,1.94,hit*1.17)
	f.ring(contact,radius*.59,ICE,hit*1.71,7,0.,Field.TRANSVERSE)
	f.ring(Field.ground(contact),radius*.95,GOLD,1.-smoothstep(.06,.86,age),1)
	f.flash(contact+Y*.49,GOLD,hit*7.4,3.73)
	f.burst(contact,age/.71,ICE,37,2.66,28,X*.63)
	f.burst(contact,age/1.07,GOLD,74,3.31,47,Y*.32)
