extends RefCounted

const Field := preload("../field.gd")
const Spall := preload("../spall.gd")
const ALLOY := preload("moa_alloy.gdshader")
const FISSION := preload("moa.gdshader")
const BLUE := Color("246dff")
const SKY := Color("39baff")
const ICE := Color("c7faff")
var ally := Vector3(-4.28, -.1, 2.78)
const SHELL := Vector3(2.3, 1.03, 1.46)
const LAUNCH := .34
const CONTACT := 1.18
const SPLIT := 2.23
const LOFT := 1.42

var strike: Vector3
var missile: MeshInstance3D
var fragments := Spall.new()


func arrange(f: Field) -> void:
	f.ship(&"moa", Vector3(-6.76, .06, -1.35), 3.86, Vector3.RIGHT, true)
	f.ship(&"brutix", Vector3(6.15, 0, -.47), 3.95, Vector3.LEFT)
	strike = f.enemies[0] + Vector3(-1.26, .39, .18)
	f.ship(&"drake", ally, 3.89, Vector3.RIGHT)
	f.enemies.pop_back()
	f.frame_camera(Vector3(-.31, .21, 0), 17.1, -11., 34.)
	missile = f._instance(_interceptor(), ALLOY)
	missile.reparent(f.fleet, false)
	fragments.build(f, 56, Vector3(5.12, 3.77, 5.28), ICE, SKY)


# The origin is the penetrator tip. Flat facets break up the highlights as
# the motor rolls. Four swept vanes share the same mesh and material.
func _interceptor() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profile := [Vector2(0., .008), Vector2(-.42, .143), Vector2(-.51, .167),
			Vector2(-1.18, .167), Vector2(-1.27, .126), Vector2(-1.46, .148), Vector2(-1.48, 0.)]
	for i in profile.size()-1:
		for j in 10:
			for corner: int in [0, 1, 2, 2, 1, 3]:
				var row: Vector2 = profile[i + (corner & 1)]
				var axis := Vector3.UP.rotated(Vector3.RIGHT, (j + (corner >> 1))*TAU/10.)
				st.add_vertex(Vector3.RIGHT*row.x + axis*row.y)
	for i in 4:
		var fin := [Vector3(-.67,.13,0), Vector3(-1.45,.43,0),
				Vector3(-1.28,.13,-.048), Vector3(-1.28,.13,.048)]
		for k in [0,1,2, 0,3,1, 1,3,2]:
			st.add_vertex(fin[k].rotated(Vector3.RIGHT, i*PI*.5))
	st.generate_normals()
	return st.commit()


func _path(start: Vector3, u: float) -> Vector3:
	return start.lerp(strike,u)+Vector3.UP*(4.*LOFT*u*(1.-u))


func _launch(f: Field, t: float) -> void:
	var start := f.muzzle
	var u := (t-LAUNCH)/(CONTACT-LAUNCH)
	var burn := Field.window(t,.09,LAUNCH,.4,.67)
	f.flash(start+Vector3.UP*.44, SKY, 5.*burn, 3.7)
	f.flare(start,1.84,ICE,2.18*burn)
	missile.visible = u >= 0. and u < 1.
	if u < 0. or u > 1.34:
		return
	var head := minf(u,1.)
	var tip := _path(start,head)
	var velocity := strike-start+Vector3.UP*(4.*LOFT*(1.-2.*head))
	var axis := velocity.normalized()
	if missile.visible:
		var side := axis.cross(Vector3.UP).normalized().rotated(axis, u*4.5)
		missile.transform = Transform3D(Basis(axis,side.cross(axis),side),tip)
		var jet := tip-axis*1.46
		f.flare(jet,1.04,ICE,2.43,.33)
		f.segment(jet-axis*.92,jet,.16,ICE,3.26)
		f.ring(jet-axis*.22,.42,SKY,1.1,7,0.,Basis(side,axis.cross(side),axis))
	# Delay the wake until the motor clears the launcher. Sample the same
	# parabola as the nose, with a short tangent correction at the nozzle.
	var nozzle := head-1.46/velocity.length()*(1.-smoothstep(1.,1.1,u))
	if nozzle <= 0.:
		return
	var wake := PackedVector3Array()
	var tail := maxf(0.,u-.72)
	var correction := tip-velocity*(head-nozzle)-_path(start,nozzle)
	for j in 33:
		var q := j/32.
		wake.append(_path(start,lerpf(tail,nozzle,q))+correction*q*q)
	var fade := smoothstep(0.,.06,nozzle)*(1.-smoothstep(1.,1.34,u))
	f.ribbon(wake,.29,BLUE,1.34*fade,.01)
	f.ribbon(wake,.137,SKY,1.13*fade,.01)
	f.ribbon(wake,.057,ICE,1.92*fade,.01)


func draw(f: Field, t: float) -> void:
	if f.live: strike = f.combat.contact(0)
	if f.live:
		ally = f.combat.target(1)
	_launch(f,t)
	var age := t-CONTACT
	var split := t-SPLIT
	fragments.draw(f,strike,split,1.34)
	if age < 0.:
		return
	# Penetration, then a contained fissure that opens into the main burst.
	var fuse := Field.window(age,0.,.06,1.04,1.14)
	f.burst(strike,age/.56,ICE,48,2.18,78,Vector3.LEFT*.41)
	f.flare(strike,2.35,ICE,3.91*exp(-age*11.)+fuse*(.46+age))
	f.flash(strike+Vector3.UP*.38,SKY,5.1*fuse,3.1)
	if fuse > 0.:
		for i in 12:
			var dir := Field.radial(i+81)
			var r := .43+1.42*fposmod(1.-age*age*1.91+Field.rand01(i),1.)
			f.segment(strike+dir*r,strike+dir*r*.67,.047,SKY,fuse*1.23)
	if split < 0.:
		return
	var hot := exp(-split*7.)
	var radius := .37+3.89*(1.-exp(-split*7.))
	if split < .86:
		var front := f.layer(FISSION,strike,f.view.basis,Vector3.ONE*radius,1.-smoothstep(.08,.86,split))
		front.set_shader_parameter("age",split)
		f.ring(strike,radius*1.06,SKY,hot*2.17,7)
		f.flash(strike+Vector3.UP*.61,ICE,10.*hot,4.73)
		f.flare(strike,3.09,ICE,hot*4.7,1.28)
		f.burst(strike,split/.79,ICE,69,4.28,42,Vector3.UP*.4)
	# Only the receiving ship lights up. The fragments finish their ballistic
	# arcs at the breach, and a faint rim marks the remaining shield duration.
	f.restore_shield(ally,SHELL,split,SKY,1)
	var bloom := 1.-smoothstep(.07,.84,split)
	f.flare(ally+Vector3.UP*.65,1.88,SKY,bloom*1.43,.73)
	f.ring(ally,1.12+1.72*(1.-exp(-split*5.)),SKY,bloom,7)
	var reserve := Field.window(split,.0,.15,9.57,10.)
	f.shield(ally,SHELL,SKY,(.18+.76*bloom)*reserve,minf(1.,split*1.6),1.54,1)
