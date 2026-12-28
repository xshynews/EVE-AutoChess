extends RefCounted

const Field := preload("../field.gd")
const WAKE := preload("thrasher.gdshader")
const NOVA := preload("thrasher_nova.gdshader")
const SABOT := preload("thrasher_sabot.gdshader")
const COPPER := Color("ff883a")
const FLINT := Color("ffe7bc")
const LASER := Color("ff532b")
var far := Vector3(8.13,0,0)
const FIRE := 2.26
const FLIGHT := .196
const FLARE_SCALE := .83
var gunship: Node3D
var rest: Vector3
var port: Vector3
var aim := far+Vector3(-2.39,.14,.14)
var slug := MeshInstance3D.new()


func arrange(f: Field) -> void:
	f.frame_camera(Vector3(-.74,0,0),21.25,-15,27)
	f.ship(&"thrasher", Vector3(-8.06,0,0),5.04,Vector3.RIGHT,true)
	gunship = f.fleet.get_child(-1)
	rest = gunship.position
	port = f.hardpoint(Vector3(.94,.41,.23))
	f.ship(&"maller", Vector3(3.58,0,-4.58),3.09,Vector3(-1.,0,.56))
	f.ship(&"kestrel", Vector3(4.28,0,4.43),2.67,Vector3(-1.,0,-.51))
	f.ship(&"abaddon", far,4.75,Vector3.LEFT)
	var shot := CylinderMesh.new()
	shot.height = 1.93
	shot.top_radius = .17
	shot.bottom_radius = .17
	shot.rings = 64
	shot.radial_segments = 16
	slug.mesh = shot
	var metal := ShaderMaterial.new()
	metal.shader = SABOT
	slug.material_override = metal
	f.fleet.add_child(slug)


func draw(f: Field,t: float) -> void:
	if f.live: aim = f.combat.contact(0)
	if f.live:
		far = f.combat.target()
	var dt := t-FIRE
	var lock := f.window(t,.08,.47,2.24,2.32)
	var axis := (aim-port).normalized()
	slug.visible = dt > .0 and dt < FLIGHT
	var recoil := smoothstep(.0,.084,dt)*(1.-smoothstep(.093,.71,dt))
	gunship.position = rest-axis*.52*recoil
	if lock > 0.:
		var focus := 1.-smoothstep(.18,2.09,t)
		var stop := aim+Vector3(0,cos(t*4.)*.43,sin(t*5.)*.87)*focus
		var dot := port.lerp(stop,smoothstep(.08,.52,t))
		f.segment(port,dot,.022,LASER,lock*1.42,.92)
		f.flare(dot,.83,LASER,lock*2.9)
		f.flare(port,1.1+1.3*(1.-focus),COPPER,lock*(.63+2.74*pow(1.-focus,6.)))
		var r := .34+focus*1.66
		for i in 4:
			var hair := PackedVector3Array()
			for j in 17:
				var a := TAU*(i*.25-.073+.146*j/16.+.125*focus)
				hair.append(stop+(f.view.basis.x*cos(a)+f.view.basis.y*sin(a))*r)
			f.ribbon(hair,.017,FLINT,lock*.96,.69,.69)
		f.ring(f.ground(far),2.62+focus*.69,LASER,.39*lock,6)
		for i in 36:
			var u := fposmod(t*(1.14+f.rand01(i))+f.rand01(438+i),1.)
			var v := (f.radial(i)+Vector3.LEFT*.74)*(1.-u)
			f.segment(port+v*1.93,port+v*1.71,.031,COPPER,sin(PI*u)*lock)
	if dt < 0.:
		return
	var u := clampf(dt/FLIGHT,0.,1.)
	var head := port.lerp(aim,u)
	var blast := exp(-dt*5.)
	f.flash(port,COPPER,9.*blast,5.2)
	f.flare(port,3.87*FLARE_SCALE,FLINT,5.85*blast,1.07)
	f.burst(port,dt/.91,COPPER,75,3.04,9,Vector3.LEFT*.61)
	var age := dt-FLIGHT
	# Camera-facing shear layer retains its longitudinal axis at both FOVs.
	var transverse := f.view.basis.z.cross(axis).normalized()
	var basis := Basis(axis,transverse,axis.cross(transverse))
	var trail := 1.-smoothstep(.01,1.18,age)
	if u > .002 and trail > 0.:
		var scale := Vector3(port.distance_to(head)*.5,1.45,1.)
		var mat := f.layer(WAKE,(port+head)*.5,basis,scale,trail)
		mat.set_shader_parameter("age",dt)
		f.segment(port,head,.133,FLINT,4.7*exp(-maxf(0.,age)*7.),.58)
		for i in 3:
			var fraction := .18+i*.301
			var wake_time := dt-fraction*FLIGHT
			if wake_time < 0.:
				break
			var origin := port.lerp(aim,fraction)
			f.ring(origin,.13+1.74*(1.-exp(-wake_time*5.)),COPPER,.73*exp(-wake_time*4.5),1,i*.21,f.TRANSVERSE)
		for i in 49:
			var pos := f.rand01(i+71)
			if pos > u:
				continue
			var debris := f.radial(i+90)*Vector3(.44,1.,.91)
			var tip := port.lerp(aim,pos)+debris*(dt-pos*FLIGHT)*2.1
			f.segment(tip-axis*(.12+f.rand01(i)*1.02),tip,.037,COPPER,trail*.76)
	if age < 0.:
		var nose := head-axis*minf(1.92,u*8.)
		var span := minf(port.distance_to(head)/1.93,1.)
		slug.transform = Transform3D(Basis(-transverse,axis*maxf(.001,span),axis.cross(transverse)),head-axis*span*.965)
		f.segment(nose,head,.71,COPPER,1.84,.11)
		f.flare(head,1.67,FLINT,4.31,.48)
		f.flash(head,COPPER,6.3,4.8)
		return
	_rupture(f,age)


func _rupture(f: Field,age: float) -> void:
	var energy := exp(-age*3.6)
	var r := 1.03+4.72*(1.-exp(-age*7.))
	f.flare(aim,5.82*FLARE_SCALE,FLINT,6.45*energy,1.3)
	f.flash(aim+Vector3.UP*.56,COPPER,12.4*energy,6.9)
	var mat := f.layer(NOVA,aim,f.view.basis,Vector3.ONE*r,1.-smoothstep(.06,.77,age))
	mat.set_shader_parameter("age",age)
	f.shield(far,Vector3(2.65,1.49,1.69),FLINT,2.36*exp(-age*6.),age*3.6,.97,0)
	f.ring(f.ground(aim),r*1.12*FLARE_SCALE,COPPER,.65*exp(-age*2.3),1)
	f.ring(aim,r*.92*FLARE_SCALE,FLINT,1.8*energy,1,0.,f.TRANSVERSE)
	f.burst(aim,age/1.14,COPPER,118,5.44,65,Vector3.RIGHT*.33)
	f.burst(aim,age/.71,FLINT,88,3.88,47)
	for i in 46:
		var v := f.radial(i+871)
		var tip := aim+v*r*(.39+f.rand01(i)*.55)+Vector3.RIGHT*age*1.94
		var chip := v.cross(f.radial(i+231)).normalized()
		f.segment(tip-chip*.21,tip,.14,FLINT,1.93*energy,.54)
