extends RefCounted

# Deterministic ejected armor. Positions depend only on impact age, so
# replaying or sampling a single frame produces the same ballistic arcs.
const Field := preload("field.gd")
const METAL := preload("spall.gdshader")
var pieces: Array[MeshInstance3D] = []
var finishes: Array[Color] = []
var velocities: Array[Vector3] = []


func build(f: Field, count: int, spread: Vector3, hot: Color, cool: Color) -> void:
	for i in count:
		var prism := PrismMesh.new()
		prism.left_to_right = Field.rand01(i)
		prism.size = Vector3(.13+.27*Field.rand01(i+2),.037,.064+.12*Field.rand01(i+81))
		var piece := f._instance(prism,METAL)
		piece.reparent(f.fleet,false)
		piece.visible = false
		var tint := hot if i%3 else cool
		piece.material_override.set_shader_parameter("tint",tint)
		pieces.append(piece)
		finishes.append(tint)
		var v := Field.radial(i+64)
		v.y = .34+v.y*.77
		velocities.append(v*spread*(.47+.53*Field.rand01(i+12)))


func draw(f: Field, origin: Vector3, age: float, duration: float) -> void:
	for i in pieces.size():
		var piece := pieces[i]
		var u := (age/duration-.13*Field.rand01(i+44))/(.57+.43*Field.rand01(i+31))
		piece.visible = u >= 0. and u < 1.
		if not piece.visible:
			continue
		var v := velocities[i]
		var p := origin+v*(1.-exp(-u*4.5))+Vector3.DOWN*2.31*u*u
		var spin := Basis(Field.radial(i),i+u*(6.+Field.rand01(i+13)*12.))
		var life := 1.-smoothstep(.63,1.,u)
		piece.transform = Transform3D(spin.scaled(Vector3.ONE*life),p)
		var glint := pow(absf(spin.y.dot(f.view.basis.z)),12.)*life
		piece.material_override.set_shader_parameter("heat",exp(-u*4.)+glint)
		var tangent := v*4.5*exp(-u*4.5)+Vector3.DOWN*4.62*u
		f.segment(p-tangent*.052,p,.051,finishes[i],1.72*life)
		if glint > .25:
			f.flare(p,.51,Color("fff6dd"),glint*1.88,1.4)
