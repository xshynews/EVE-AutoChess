extends "shot.gd"

const AEGIS := preload("harbinger_glass.gdshader")
const CROWN := preload("harbinger_corona.gdshader")
const SUN := Color("ffb943")
const HONEY := Color("fff2a9")
const RADII := Vector3(1.91,1.1,1.33)
var glass: MeshInstance3D
var marks: Array[Vector3] = []


func arrange() -> void:
	place("harbinger",Vector3.ZERO,3.16)
	for i in 4:
		var angle := (i-1.5)*.82 if f.board_preview else PI*.25+i*PI*.5
		var dir := X.rotated(Y,angle)
		place(["caracal","rupture","omen","thorax"][i],dir*f.CELL,1.28 if f.board_preview else 1.57,-dir)
		marks.append(deck(i+1,-dir*.58+Y*.6))
	var hull := SphereMesh.new()
	hull.radius = 1.
	hull.height = 2.
	hull.radial_segments = 32
	hull.rings = 12
	glass = attach(hull,AEGIS)
	f.frame_camera(Y*.02,10.37,-18.,37.)


func draw(t: float) -> void:
	if f.live:
		marks.resize(f.combat.ids.size())
		for i in marks.size(): marks[i] = f.combat.contact(i)
	var life := f.window(t,.03,.53,6.,6.39)
	var stored := f.window(t,.28,1.97,2.,2.31)
	var release := f.window(t,1.96,2.04,2.27,2.84)
	var size := RADII*(.38+.62*life+.09*release)
	glass.scale = size
	var mat := glass.material_override as ShaderMaterial
	mat.set_shader_parameter("clock",t)
	mat.set_shader_parameter("gain",life*(.44+.68*stored+.14*release))
	var blows := PackedVector4Array()
	for j in 8:
		var i := (j*3)%marks.size()
		var age := t-.45-.19*j
		var axis := (marks[i]/RADII+Y*(.22+.15*sin(j))).normalized()
		var p := axis*RADII
		blows.append(Vector4(axis.x,axis.y,axis.z,age))
		if age > -.16 and age < 0.:
			var a := marks[i].lerp(p,1.+age/.16)
			f.segment(a.lerp(marks[i],.65),a,.081,Color("ffc09a"),2.7)
			f.flare(a,.45,HONEY,.92)
		f.flare(p,.83,HONEY,f.window(age,-.01,.016,.05,.37)*1.55)
		f.burst(p,age*2.6,SUN,15,.73,j,axis*.54)
	mat.set_shader_parameter("impacts",blows)
	for i in 90:
		var u := fposmod(f.rand01(i)+t*(.35+.46*f.rand01(i+21)),1.)
		var a := i*2.4+t*.26
		var p := Vector3(1.78*cos(a),0,1.27*sin(a))*(.77+.34*f.rand01(i+9))+Y*(2.55*u-1.)
		f.segment(p-Y*(.03+.094*f.rand01(i+12)),p,.019,SUN,life*sin(u*PI)*1.78)
	if release > 0.:
		var u := clampf((t-2.)/.86,0.,1.)
		var radius := .63+3.17*(1.-pow(1.-u,2.6))
		for k in 2:
			var axes := f.HORIZONTAL.rotated(Y,.6*k+t*(.1-.25*k))
			f.layer(CROWN,Y*(.12-.32*k),axes,Vector3.ONE*radius*(1.22-.16*k),release*(.88-.59*k))
		f.flash(Y*.85,SUN,release*1.36,4.6)
		f.flare(Y*.54,2.9,HONEY,release*.43,.73)
		for j in 28:
			var dir := X.rotated(Y,j*TAU/28.+.06)
			var p := dir*radius+Y*(.44*sin(j*5.)*u)
			f.segment(p-dir*(.61+.52*f.rand01(j)),p,.062,HONEY,release*.94)
	for i in marks.size():
		var age := t-2.21-.021*i
		var hit := f.window(age,-.03,.03,.106,.6)
		f.flare(marks[i],1.07,HONEY,hit*1.48)
		f.flash(marks[i]+Y*.18,SUN,hit*1.45,1.8)
		f.burst(marks[i],age*1.15,SUN,43,1.51,17+i,marks[i].normalized()*.64)
