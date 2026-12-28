extends "shot.gd"

const ARRAY := preload("drake_prism.gdshader")
const BEAM := preload("drake_carrier.gdshader")
const STATIC := preload("drake_dropout.gdshader")
const CYAN := Color("42eeff")
const MAGENTA := Color("ff41ca")
const VIOLET := Color("8553ff")
var victim := Vector3(4.33,0,0)
var dish: MeshInstance3D
var hub: Vector3
var hit: Vector3


# A parabolic reflector made of two courses of dichroic glass leaves.
func _dish() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 13:
		for row in 2:
			for corner: int in [0,1,3,0,3,2]:
				var u := float(corner&1)
				var v := float(corner>>1)
				var a := TAU*(i+.045+.91*u+.18*v)/13.
				var r := .18+row*.47+v*.45
				st.set_uv(Vector2(u,v))
				st.set_uv2(Vector2(i/13.,row))
				st.add_vertex(Vector3(.55*r*r,r*cos(a),r*sin(a)))
	st.generate_normals()
	return st.commit()


func arrange() -> void:
	place("drake",Vector3(-4.59,0,0),5.34)
	place("harbinger",victim,4.23,Vector3(-1,0,.31))
	f.frame_camera(Vector3(-.04,.12,0),13.56,24.,23.)
	hub = f.muzzle+X*.18
	hit = deck(1,Vector3(-.46,.8,.68))+Y*.08
	dish = attach(_dish(),ARRAY)


func draw(t: float) -> void:
	if f.live:
		hub = f.muzzle+X*.18
		hit = f.combat.contact(0,Vector3(-.46,.8,.68))+Y*.08
	if f.live:
		victim = f.combat.target()
	var power := f.window(t,.01,.54,3.66,4.13)
	var lock := f.window(t,.46,.63,3.6,3.79)
	var pulse := fposmod(t-.6,.2)/.2
	var kick := pow(1.-pulse,2.)
	var axis := hub.direction_to(hit)
	# Off-axis feed illuminates the rotating reflector even in broadside view.
	var normal := (axis+Y*.21+Z*.16).normalized()
	var across := normal.cross(Y).normalized()
	var body := Basis(normal,across.cross(normal),across).rotated(normal,t*2.67+kick*.037)
	dish.transform = Transform3D(body.scaled(Vector3.ONE*(.025+power*(1.+kick*.08))),hub)
	dish.material_override.set_shader_parameter("gain",power)
	dish.material_override.set_shader_parameter("clock",t)
	var focus := hub+axis*.79*power
	f.flash(hub+Y*.34,VIOLET,power*2.9,3.)
	f.flare(hub,1.97,VIOLET,power*(1.6+kick))
	f.flare(focus,1.4,CYAN,power*(.88+kick*1.8),.75)
	for i in 13:
		var a := (i+.28)*TAU/13.
		var p := dish.transform*Vector3(.67,1.08*cos(a),1.08*sin(a))
		f.segment(p,focus,.039,VIOLET,power*.98,.54)
		if i%3 == 0:
			f.flare(p,.42,MAGENTA,power*.84,.29)
	if lock > .001:
		var axes := along(focus,hit)
		var g := lock*(.64+.36*f.rand01(floor(t*39.)))
		f.layer(BEAM,(focus+hit)*.5,axes,Vector3(focus.distance_to(hit)*.5,.88,1.),g)
		var p := focus.lerp(hit,pulse)
		f.flare(p,.94,MAGENTA,g*1.38,.19)
	var jam := f.window(t,.57,.68,3.58,4.29)
	f.flash(hit+Y*.29,VIOLET,jam*(1.65+2.1*kick),3.38)
	f.flare(hit,1.32,MAGENTA,jam*(.92+kick),1.12)
	if jam > .001:
		for i in 3:
			var pos := victim+f.view.basis.z*(i-1)*.78
			var mat := f.layer(STATIC,pos,f.view.basis,Vector3(3.04,1.71,1.),jam)
			mat.set_shader_parameter("plane",float(i))
		for i in 94:
			var age := fposmod(t*(.87+f.rand01(i)*1.36)+f.rand01(i+15),1.)
			var p := victim+f.radial(i)*Vector3(2.46,1.13,1.46)+X*(age-.5)*.68
			var color := MAGENTA if i%3 == 0 else CYAN
			var length := .023+.28*pow(f.rand01(i+floor(t*13.)),5.)
			f.segment(p-f.view.basis.x*length,p,.024,color,jam*sin(age*PI)*1.76,.88)
	for i in 15:
		var age := t-.60-i*.2
		var origin := hit+X*(.83+sin(31.*i))+.32*f.radial(i)
		f.burst(origin,age*1.51,Color("ffa535"),22,1.39,i,-Y*.67)
