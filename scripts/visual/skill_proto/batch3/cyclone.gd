extends "shot.gd"

const CASING := preload("cyclone_warhead.gdshader")
const CLOUD := preload("cyclone_fuel.gdshader")
const SHOCK := preload("cyclone_shock.gdshader")
const RED := Color("ff3810")
const FIRE := Color("ff841f")
const CORE := Color("ffe4a1")
var rounds: Array[MeshInstance3D] = []
var rack: Array[Vector3] = []
var hits: Array[Vector3] = []


# Turned steel, two reinforcing bands, a recessed bell and blunt penetrator.
func _heavy() -> ArrayMesh:
	var lathe := SurfaceTool.new()
	var profile := [Vector2(-.5,.02),Vector2(-.5,.128),Vector2(-.39,.111),
		Vector2(-.37,.156),Vector2(-.29,.156),Vector2(-.27,.13),Vector2(.14,.13),
		Vector2(.16,.15),Vector2(.22,.15),Vector2(.24,.133),Vector2(.43,.091),Vector2(.51,.02)]
	lathe.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in range(1,profile.size()):
		for k in 12:
			for corner: int in [0,2,1,1,2,3]:
				var a := (k+(corner&1))*TAU/12.
				var section: Vector2 = profile[j-1+(corner>>1)]
				lathe.set_uv(Vector2(section.x+.5,float(k)/12.))
				lathe.add_vertex(Vector3(section.x,section.y*cos(a),section.y*sin(a)))
	lathe.generate_normals()
	return lathe.commit()


func arrange() -> void:
	place("cyclone",Vector3(-7.05,0,.05),5.68)
	place("dominix",Vector3(6.85,0,-.22),4.14,Vector3(-1,0,.31))
	f.frame_camera(Vector3(-.28,.92,0),19.1,-16.,22.)
	var round_mesh := _heavy()
	for i in 6:
		rounds.append(attach(round_mesh,CASING))
		var side := 1. if i%2 else -1.
		rack.append(deck(0,Vector3(.41-.25*floor(i/2.),.67,.95*side)))
		hits.append(deck(1,Vector3(-.72+.26*floor(i/2.),.38+.16*i,.48*side)))


func _flight(i: int, u: float) -> Vector3:
	var side := 1. if i%2 else -1.
	var tier := floorf(i*.5)
	var shoulder := Z*side*(1.63+tier*.74)+Y*(.79+tier*.86)
	var a := rack[i]
	var d := hits[i]
	return a.bezier_interpolate(a+X*1.08+shoulder,d-X*3.69+shoulder*1.41,d,u)


func _smoke(p: Vector3, age: float, radius: float, seed_id: int, intensity: float) -> void:
	if age <= 0. or age >= 1.:
		return
	var r := radius*(.21+.91*(1.-pow(1.-age,3.2)))
	var m := f.layer(CLOUD,p+Y*age*radius*.43,f.view.basis,Vector3.ONE*r,intensity)
	m.set_shader_parameter("age",age)
	m.set_shader_parameter("seed_id",float(seed_id))


func draw(t: float) -> void:
	if f.live:
		for i in hits.size():
			hits[i] = f.combat.contact(0,Vector3(-.72+.26*floor(i/2.),.38+.16*i,.48 if i%2 else -.48))
	var jolt := 0.
	for i in 6:
		var age := t-.5-.083*i
		var flight := .91+.048*i
		var u := clampf(age/flight,0.,1.)
		var hot := f.window(age,-.42,-.014,.063,.33)
		jolt += f.window(age,-.016,.037,.06,.24)
		f.flare(rack[i],.97,RED,hot*1.31)
		f.flash(rack[i]+Y*.28,FIRE,hot*1.03,2.)
		f.burst(rack[i],age*2.21,FIRE,27,1.3,37+i,-X*.49)
		_smoke(rack[i]-X*.19,age*1.13,.94,i,.62)
		rounds[i].visible = age >= 0. and age < flight
		var p := _flight(i,u)
		var axis := _flight(i,u-.012).direction_to(_flight(i,u+.012))
		var side := axis.cross(Y).normalized()
		rounds[i].transform = Transform3D(Basis(axis,side.cross(axis),side),p)
		if rounds[i].visible:
			var nozzle := p-axis*.48
			f.flare(nozzle,1.19,FIRE,2.29,.47)
			f.segment(nozzle-axis*.88,nozzle,.239,CORE,3.63)
		var dt := age-flight
		if age > 0. and dt < .51:
			var trail := PackedVector3Array()
			for j in 36:
				var v := maxf(0.,u-(35-j)*.016)
				var tangent := _flight(i,v-.012).direction_to(_flight(i,v+.012))
				var tail := _flight(i,v)-tangent*.45
				trail.append(tail+f.radial(i*41+j)*.031*(1.-j/35.))
			var exhaust := 1.-smoothstep(0.,.46,dt)
			f.ribbon(trail,.423,RED,2.92*exhaust,.01,1.,.08)
			f.ribbon(trail,.133,FIRE,1.74*exhaust,0.,1.)
			for j in 22:
				var v := (j+.45*f.rand01(i*28+j))*.044
				var smoke_age := (age-flight*v)/.83
				var trail_axis := _flight(i,v-.012).direction_to(_flight(i,v+.012))
				_smoke(_flight(i,v)-trail_axis*.45,smoke_age,.59+.19*f.rand01(j),i*31+j,.31)
		var hit := hits[i]
		f.burst(hit,dt*1.11,FIRE,61,2.48,i,-X*.47)
		f.burst(hit,dt*1.63,CORE,29,2.36,i+9,Y*.38)
		var blast := f.window(dt,-.018,.036,.12,.5)
		f.flash(hit+Y*.45,FIRE,blast*4.1,3.25)
		f.flare(hit,1.94,CORE,blast*1.76,1.27)
		if dt > 0. and dt < .87:
			var size := .41+2.94*(1.-pow(1.-dt/.87,2.33))
			var axes := f.HORIZONTAL.rotated(X,.22*sin(i*4.)).rotated(Z,.32*cos(i))
			f.layer(SHOCK,hit,axes,Vector3.ONE*size,1.87*pow(1.-dt/.87,1.61))
		_smoke(hit,dt*.69,2.24,120+i,1.51)
		for j in 4:
			var dir := f.radial(i*7+j)
			var center := hit+dir*1.71*smoothstep(.0,.69,dt)
			_smoke(center,(dt-.067*j)*.84,1.27,21*i+j,.86)
	var heat := f.window(t,.44,.95,1.38,2.45)
	f.flash(rack[3]+Y*.68,FIRE,heat*1.93,3.66)
	f.flare(rack[3],1.45,RED,heat*.63,.32)
	hulls[0].position = rest[0]-X*.042*jolt
