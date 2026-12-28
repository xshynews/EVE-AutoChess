extends RefCounted

const Field := preload("../field.gd")
const WALL := preload("talwar.gdshader")
const PULSE := preload("talwar_pulse.gdshader")
const ION := Color("43dfff")
const STEEL := Color("8acaff")
const TRACER := Color("ff9c4f")
const PERIOD := .36
const TRANSIT := .27
var reach := 6.6
const BOW := Vector3(-1.62,.1,0)
var foes := [Vector3(4.67,0,-1.56),Vector3(5.09,0,1.64)]
var wall := MeshInstance3D.new()
var material := ShaderMaterial.new()


func arrange(f: Field) -> void:
	f.frame_camera(Vector3(-.48,.13,0),15.23,-31,33)
	f.ship(&"talwar", Vector3(-4.62,0,0),4.35,Vector3.RIGHT,true)
	f.ship(&"coercer", foes[0],3.5,Vector3(-1,0,.26))
	f.ship(&"rupture", foes[1],3.45,Vector3(-1,0,-.18))
	var plate := QuadMesh.new()
	plate.size = Vector2(2.,2.)
	plate.subdivide_width = 88
	plate.subdivide_depth = 40
	material.shader = WALL
	wall.mesh = plate
	wall.material_override = material
	wall.extra_cull_margin = 4.
	wall.position = BOW
	f.fleet.add_child(wall)


func _face(u: float, v: float) -> Vector3:
	return BOW+Vector3(-1.24*u*u-.19*v*v,1.69*v,3.12*u)


func draw(f: Field, t: float) -> void:
	if f.live:
		foes = f.enemies
		reach = maxf(1.,BOW.distance_to(f.combat.target()))
	var guard := f.window(t,.06,.37,3.37,3.8)
	wall.visible = guard > .006
	wall.scale = Vector3(maxf(.01,guard),maxf(.01,sqrt(guard)),maxf(.01,guard))
	material.set_shader_parameter("clock",t)
	material.set_shader_parameter("gain",guard)
	f.flash(BOW,ION,2.53*guard,3.74)
	for s: int in [-1,1]:
		var anchor := BOW+Vector3(-1.24*guard,0,3.12*s*guard)
		f.segment(f.muzzle,anchor,.053,STEEL,.56*guard)
		f.flare(anchor,1.18,ION,2.1*guard)
		var base := PackedVector3Array()
		for j in 35:
			base.append(f.ground(_face(s*guard*j/34.,0.)))
		f.ribbon(base,.153,ION,.58*guard,1.,.12)
	for k in 18:
		var age := t-(.46+.16*k)
		if age < -.28 or age > .37:
			continue
		var uv := Vector2(.68*sin(k*12.9+1.),.61*cos(k*7.7))
		var mark := _face(uv.x,uv.y)
		var from: Vector3 = foes[k%foes.size()]+Vector3(-1.17,.17,0)
		if age < 0.:
			var u := 1.+age/.28
			var p := from.lerp(mark,u)
			f.segment(from.lerp(mark,maxf(.0,u-.23)),p,.063,TRACER,1.86)
			f.flare(from,.93,TRACER,2.72*exp(-u*4.))
		else:
			var flash := exp(-age*13.)
			f.flare(mark,1.48,Color("d6fdff"),flash*4.8)
			f.burst(mark,age/.37,TRACER,17,1.08,k+14,Vector3.RIGHT*.67)
			f.flash(mark,ION,flash*4.8,2.4)
	for i in 9:
		_sweep(f,t-.49-PERIOD*i)


func _sweep(f: Field, dt: float) -> void:
	if dt < -.1 or dt > .74:
		return
	var loadup := f.window(dt,-.1,0.,.025,.136)
	f.flare(BOW,1.95,ION,loadup*3.85)
	if dt < 0.:
		return
	var u := dt/TRANSIT
	var energy := 1.-smoothstep(.81,1.26,u)
	var front := BOW+Vector3.RIGHT*(reach*u)
	if energy > 0.:
		var w := 2.36+1.32*u
		var mat := f.layer(PULSE,front-Vector3.RIGHT*1.93,f.HORIZONTAL,Vector3(2.2,w,1),energy)
		mat.set_shader_parameter("phase",u)
		var blade := PackedVector3Array()
		for k in 53:
			var z := k/26.-1.
			blade.append(front+Vector3(-1.98*z*z, .0,z*w))
		f.ribbon(blade.slice(0,27),.139,ION,energy*1.64,.0,1.)
		f.ribbon(blade.slice(26),.139,ION,energy*1.64,1.,.0)
		for i in 37:
			var shard := blade[3+(i*17)%47]+f.radial(i+172)*.16
			f.segment(shard-Vector3.RIGHT*(.12+f.rand01(i)*.64),shard,.028,STEEL,energy*.83)
		f.flash(front,ION,3.5*energy,3.73)
	for center: Vector3 in foes:
		var target := center+Vector3(-1.21,.17,0)
		# Solve the curved crest's arrival at the target's lateral offset.
		if f.live and target.x <= BOW.x: continue
		var arrival := (target.x-BOW.x)/reach
		for j in 2:
			var lateral := target.z/(2.36+1.32*arrival)
			arrival = (target.x-BOW.x+1.98*lateral*lateral)/reach
		var hit := dt-TRANSIT*arrival
		if hit < 0.:
			continue
		f.flash(target,ION,4.9*exp(-hit*8.),3.1)
		f.flare(target,1.92,ION,3.9*exp(-hit*8.))
		f.burst(target,hit/.47,STEEL,24,1.57,23,Vector3.RIGHT*.52)
