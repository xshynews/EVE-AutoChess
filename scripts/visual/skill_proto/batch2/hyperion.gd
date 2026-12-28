extends "geometry.gd"


const ARMOR := preload("hyperion_plates.gdshader")
const HEAT := preload("hyperion_heat.gdshader")
const REACTOR := preload("hyperion_reactor.gdshader")
const PRESSURE := preload("hyperion_pressure.gdshader")
const AMBER := Color(1.,.247,.029)
const COBALT := Color(.039,.24,1.)
const SHOULDERS := [1,2,4,5,6,7]
const HEX := [
	Vector2(-.98,0.),Vector2(-.62,.96),Vector2(.58,.96),Vector2(.99,0.),
	Vector2(.62,-.96),Vector2(-.61,-.96)
]
# Radius and extrusion along each plate's local normal, back to front.
const PROFILE := [
	Vector2(0.,-.084),Vector2(.94,-.084),Vector2(1.,-.046),
	Vector2(.925,-.019),Vector2(.985,.013),Vector2(.869,.063),
	Vector2(.77,.045),Vector2(.70,.079),Vector2(0.,.106)
]
var anchors: Array[Vector3] = []
var sockets: Array[Vector3] = []
var spine: Array[Vector3] = []
var vents: Array[Vector3] = []
var plates := MultiMesh.new()
var active_plates := 0


func arrange() -> void:
	place("hyperion",Vector3.ZERO,7.7)
	f.frame_camera(Vector3(.29,.37,0),10.42,26.,22.)
	# Sample the two skins separately so the armor follows the engine pods.
	for side: float in [-1.,1.]:
		for j in 9:
			var x := (j-4.)*.83
			var y := .13*sin(j*1.31+side)
			var best := -INF
			var anchor := Vector3.ZERO
			for point in f.hull_points:
				if absf(point.x-x) > .34:
					continue
				var score := point.z*side-absf(point.x-x)*.6-absf(point.y-y)*.51
				if score > best:
					best = score
					anchor = point
			anchors.append(anchor)
			sockets.append(f.hardpoint(Vector3(x/f.extent.x,.52,side*.39)))
	for j in 19:
		spine.append(f.hardpoint(Vector3(-.83+j*.09,.33,.21)))
	for x in [-.21,.33]:
		vents.append(f.hardpoint(Vector3(x,.61,.04)))
	# Share the indexed steel shell. Only pose and ignition change per plate.
	use(ARMOR)
	plates.transform_format = MultiMesh.TRANSFORM_3D
	plates.use_colors = true
	plates.use_custom_data = true
	plates.mesh = _plate_mesh()
	plates.instance_count = anchors.size()+2*SHOULDERS.size()
	var armor := MultiMeshInstance3D.new()
	armor.multimesh = plates
	armor.material_override = materials[ARMOR]
	armor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.fleet.add_child(armor)


func _plate_mesh() -> ArrayMesh:
	var shell := SurfaceTool.new()
	shell.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in PROFILE.size():
		var section: Vector2 = PROFILE[k]
		for i in HEX.size():
			var point: Vector2 = HEX[i]*section.x
			shell.set_uv(Vector2(.5,.5)+point*.5)
			# The profile coordinate identifies the facets in the plate shader.
			shell.set_color(Color(1.,1.,1.,float(k)/(PROFILE.size()-1)))
			shell.add_vertex(Vector3(point.x,point.y,section.y))
	for k in PROFILE.size()-1:
		for i in HEX.size():
			var a := k*HEX.size()+i
			var b := k*HEX.size()+(i+1)%HEX.size()
			if k > 0:
				shell.add_index(a)
				shell.add_index(b)
				shell.add_index(b+HEX.size())
			if k < PROFILE.size()-2:
				shell.add_index(b+HEX.size())
				shell.add_index(a+HEX.size())
				shell.add_index(a)
	return shell.commit()


func draw(t: float) -> void:
	var settle := -.13*smoothstep(.0,.66,t)-.076*gate(t,1.11,1.27,1.3,1.6)
	models[0].position.y += settle
	var hum := .5+.5*sin(t*7.1)
	var lock := smoothstep(.69,1.24,t)
	var boost := gate(t,.62,1.18,2.31,3.52)+lock*.26
	use(ARMOR)
	active_plates = 0
	var previous := Vector3.ZERO
	var brace := Vector3.ZERO
	for id in anchors.size():
		var j := id%9
		var s := -1. if id < 9 else 1.
		var skin := anchors[id]+Y*settle
		var slope := anchors[mini(id+1,id-j+8)]-anchors[maxi(id-1,id-j)]
		var yaw := clampf(-atan2(slope.z,slope.x),-.41,.41)
		var pitch := .44+.135*sin(j*1.52+s)+.035*sin(3.4*t+j)
		var tangent := X.rotated(Y,yaw)
		var up := Y.rotated(tangent,-pitch*s)
		var normal := tangent.cross(up)*s
		var height := anchors[id].y*.38+.066*cos(j*1.84)
		# Roll the plate up over the wide amidships engine fairing.
		height += .135*smoothstep(.81,1.32,absf(skin.z))
		var plate := Vector3((j-4.)*.83,height+settle,skin.z)
		plate += normal*(.14+.05*r(id))
		# Leave a seam on either side of the pod as the flank turns outwards.
		if j == 2 or j == 3:
			plate.x += -.093 if j == 2 else .179
		var size := .76+.24*sin(j*.39)+.07*r(id)
		var beat := .65+j*.047+.034*r(id)
		var socket := sockets[id]+Y*settle
		# Join adjacent carriers behind the tiles, including the step over the pod.
		var seat := plate-normal*.08
		var flange := up*.143*size
		var engaged := smoothstep(beat+.013,beat+.135,t)
		if j > 0 and engaged > 0.:
			quad(previous-brace,previous+brace,seat+flange,seat-flange,WHITE,engaged,-2.)
		previous = seat
		brace = flange
		_plate(socket,plate,normal,tangent*.418,up*.384*size,beat,id)
		if j in SHOULDERS:
			var tilt := up.rotated(tangent,-.61*s)
			var shoulder := plate+up*.396*size+tilt*.179-tangent*.158
			_plate(socket,shoulder,tangent.cross(tilt)*s,tangent*.323,tilt*.191,beat+.079,id+18)
	plates.visible_instance_count = active_plates
	use(PRESSURE,-2)
	panel(Field.ground(f.caster),X*4.7,Z*4.7,WHITE,.65*lock+.41*boost)
	use(HEAT,-1)
	for i in 2:
		var p := vents[i]+Y*settle
		strip(p,p+Y*2.77-X*.42,.54,.83,WHITE,boost,i*4.3)
	use(REACTOR,2)
	for i in spine.size():
		var p := spine[i]+Y*(settle+.05)
		var gain := .51*gate(t,.013*i,.13+.018*i,2.08,3.48)+lock*(.24+hum*.12)
		var pulse := (.5+.5*cos(t*11.-i*.92))
		var width := .24+.17*sin(i*.48)
		for s: float in [-1.,1.]:
			var tip := p+Z*width*s-X*.073
			strip(p,tip,.018,.013,AMBER,gain*(.61+pulse))
			strip(tip,tip-Y*.25,.017,.009,AMBER,gain)
		if i > 0:
			strip(spine[i-1]+Y*(settle+.05),p,.027,.021,AMBER,gain*1.06)
		if i%4 == 0:
			f.flash(p+Y*.18,Color("ff922d"),gain*(1.81+pulse),1.7)
	for i in 2:
		var p := vents[i]+Y*settle
		var pulse := .75+.19*sin(t*8.2+i*3.1)+.12*cos(t*16.7+i*2.1)
		var gain := boost*pulse*smoothstep(.62+i*.16,.96+i*.13,t)
		f.flash(p+Y*.42,Color("ffad50"),7.8*gain,2.91)
		if gain <= 0.:
			continue
		_exhaust(p,i,gain)
		for j in 79:
			var u := fposmod(t*(.39+.64*r(j))+r(81*i+j+30),1.)
			var drift := Field.radial(i*83+j)*(u+.27)-X*u*u*.69
			var pos := p+drift+Y*u*3.05
			var velocity := Y-X*u*.49+Z*.28*sin(6.*u+j)
			strip(pos,pos+velocity*(.024+.107*r(j+31)),.016,.002,AMBER,gain*3.1*(1.-u*u))
	for j in 7:
		var angle := TAU*j/7.+t*.46
		var pos := Vector3(4.21*cos(angle),.23*sin(3.*angle),2.03*sin(angle))
		panel(pos,eye.x*.18,eye.y*.086,Color(.28,.73,1.),lock*(.51+.34*cos(3.*t+j)),2.)


func _exhaust(p: Vector3, index: int, gain: float) -> void:
	# A broad boiling jet, split into hot strands and faster ionized curls.
	for j in 9:
		var id := index*13+j
		var phase := r(id+23)*TAU
		var ion := j >= 6
		var height := (1.69+r(id+8)*.92+.18*index)*(.68+.31*gain)
		var width := .4+.21*r(id+31)
		if ion:
			height *= 1.18
			width *= .69
		var offset := Z.rotated(Y,phase)
		var points := PackedVector3Array()
		for k in 26:
			var u := k/25.
			var swirl := phase+u*(3.9+r(id)*2.2)-time*(3.+r(id)*2.)
			var curl := Z.rotated(Y,swirl)*u*(.23+.19*u)
			var wind := X*u*u*(.55+.36*sin(time*4.+phase))
			points.append(p+offset*(.29 if ion else .18)+Y*u*height+curl-wind)
		var tint := COBALT if ion else AMBER
		path(points,width,width*.52,tint,gain*(.64+.3*r(id)),1.+id*.02)


func _plate(socket: Vector3, base: Vector3, normal: Vector3, dx: Vector3, dy: Vector3, beat: float, id: int) -> void:
	var d := time-beat
	var solid := smoothstep(-.02,.116,d)
	var seam := gate(d,.021,.12,.139,.32)
	var appear := smoothstep(.02+r(id)*.21,.46+r(id)*.15,time)
	if appear <= 0.:
		return
	var breathe := .5+.5*sin(time*4.61-id*.72+r(id)*1.4)
	var slide := (.13+appear*.29)*(1.-solid)-.053*seam+.038*breathe
	var center := base+normal*slide
	var scale := (.63+.37*appear)*(1.-.054*seam)
	var fill := appear*(.42+.58*solid)
	var warmth := 0.
	for i in 2:
		var dist := center.distance_squared_to(vents[i])
		warmth += exp(-dist*.78)*(.73+.21*sin(time*8.2+i*3.1))
	var data := Color(breathe,warmth,r(id))
	var depth := .76 if id >= 18 else 1.
	var pose := Basis(dx*scale,dy*scale,normal*depth)
	plates.set_instance_transform(active_plates,Transform3D(pose,center))
	plates.set_instance_color(active_plates,data)
	plates.set_instance_custom_data(active_plates,Color(fill,seam,0.))
	active_plates += 1
	var pin := center+dy*scale*.83+normal*.085*depth
	var elbow := pin+dy*.28-normal*(.056+slide*.42)
	strip(socket,elbow,.028,.042,data,appear,-1.)
	strip(elbow,pin,.042,.028,data,appear,-1.)
