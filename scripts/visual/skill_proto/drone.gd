extends MeshInstance3D

# Local +X is the nose. Fit the drone catalogue hulls with twin drive pods,
# a split dorsal sensor and independent weapon sockets in the same coordinates.
const Field := preload("field.gd")
const PLATING := preload("drone.gdshader")
const CATALOG := "res://assets/vfx/combat/drones/drone_models.gd"
const KEEL := Color(.08, 0, 0)
const PLATE := Color(.92, 0, 0)
const LENS := Color(.16, .91, 0)
const JET := Color(.37, 1, 1)
const BELL := Vector3(-.315, .021, .146)
const GUN := Vector3(.099, .102, .103)
const UP := Vector3.UP
static var _fittings: ArrayMesh
static var _catalog: GDScript
static var _requested := false
static var _models: Dictionary[String, Dictionary] = {}
var _left := PackedVector3Array()
var _right := PackedVector3Array()
var _path: Callable
var _size: float
var _tint: Color
var _launch: float
var _stop: float
var _ramp: float


static func preload_catalogue() -> void:
	if _catalog or DisplayServer.get_name() == "headless":
		return
	if not _fittings:
		_fittings = _build_fittings()
	# Plain load during staging avoids Godot 4.7.2's load_threaded_request
	# leaking 15-16 internal RefCounted tokens on scripts with nested preloads.
	_resolve_catalogue()


# The first preview or an unusually early launch can claim the same request.
# Keep the script (and its preloaded meshes and textures) between flights.
static func _resolve_catalogue() -> void:
	if _requested:
		_catalog = ResourceLoader.load_threaded_get(CATALOG) as GDScript
		_requested = false
	else:
		_catalog = load(CATALOG) as GDScript
	if not _catalog:
		return
	for entry: Dictionary in _catalog.MODELS:
		_models[entry.key] = entry


func _init(model: String, size: float, paint: Color, tint: Color) -> void:
	if not _catalog:
		_resolve_catalogue()
	var source: Dictionary = _models.get(model, {})
	assert(not source.is_empty(), "Unknown drone hull " + model)
	_left.resize(15)
	_right.resize(15)
	_size = size
	_tint = tint
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not _fittings:
		_fittings = _build_fittings()
	mesh = _fittings
	var kit := ShaderMaterial.new()
	kit.shader = PLATING
	kit.set_shader_parameter("paint", paint)
	kit.set_shader_parameter("ion", tint)
	material_override = kit

	var hull := MeshInstance3D.new()
	hull.mesh = source.mesh
	hull.cast_shadow = cast_shadow
	# Undo the OBJ export rotation, then map the native +Z bow onto +X.
	var align := Basis(UP, PI*.5)
	var scale_factor: float = source.scale * 1.15
	hull.basis = (align * Basis(Vector3.RIGHT, PI*.5)).scaled(Vector3.ONE * scale_factor)
	hull.position = -(align * source.center) * scale_factor
	var skin := kit.duplicate() as ShaderMaterial
	skin.set_shader_parameter("textured", true)
	skin.set_shader_parameter("native_ar", source.native_ar)
	skin.set_shader_parameter("albedo_tex", source.textures.d)
	skin.set_shader_parameter("normal_tex", source.textures.n)
	skin.set_shader_parameter("glow_tex", source.textures.e)
	if not source.native_ar:
		skin.set_shader_parameter("spec_tex", source.textures.s)
	hull.material_override = skin
	add_child(hull)


# Loft closed octagonal sections. Each station gives x, height, width and
# spanwise offset. The exhaust core is narrower than the surrounding lip.
static func _loft(st: SurfaceTool, center: Vector3, stations: Array, finish: Color) -> void:
	var last := PackedVector3Array()
	st.set_color(finish)
	for row: Vector4 in stations:
		var ring := PackedVector3Array()
		for k in 8:
			var angle := TAU*(k+.5)/8.
			ring.append(center + Vector3(row.x, row.y*cos(angle), row.w + row.z*sin(angle)))
		if not last.is_empty():
			for k in 8:
				for p in [last[k-1], ring[k-1], last[k], last[k], ring[k-1], ring[k]]:
					st.add_vertex(p)
		else:
			for k in range(2, 8):
				for p in [ring[0], ring[k-1], ring[k]]:
					st.add_vertex(p)
		last = ring
	for k in range(2, 8):
		for p in [last[0], last[k], last[k-1]]:
			st.add_vertex(p)


static func _build_fittings() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	_loft(st, UP*.058, [Vector4(-.148,.051,.041,0), Vector4(-.024,.064,.081,0),
			Vector4(.093,.044,.064,0), Vector4(.194,.012,.029,0)], KEEL)
	_loft(st, UP*.108, [Vector4(-.109,.021,.022,0), Vector4(-.021,.039,.051,0),
			Vector4(.083,.015,.033,0), Vector4(.122,.005,.009,0)], PLATE)
	_loft(st, UP*.129, [Vector4(-.053,.011,.017,0), Vector4(-.006,.024,.032,0),
			Vector4(.078,.006,.016,0)], LENS)
	for s: float in [-1., 1.]:
		var pod := Vector3(0, BELL.y, BELL.z*s)
		_loft(st, UP*.028, [Vector4(-.224,.009,.021,.178*s), Vector4(-.123,.026,.081,.129*s),
				Vector4(.027,.036,.077,.069*s), Vector4(.141,.009,.026,.026*s)], PLATE)
		_loft(st, pod, [Vector4(-.309,.036,.036,0), Vector4(-.226,.047,.045,0),
				Vector4(-.084,.054,.049,0), Vector4(.051,.016,.013,-.018*s)], KEEL)
		_loft(st, pod+UP*.028, [Vector4(-.249,.016,.03,0), Vector4(-.179,.038,.049,0),
				Vector4(-.056,.033,.039,0), Vector4(.081,.008,.007,-.027*s)], PLATE)
		_loft(st, pod+UP*.06, [Vector4(-.21,.006,.009,0), Vector4(-.137,.01,.011,0),
				Vector4(-.033,.002,.004,-.008*s)], LENS)
		_loft(st, pod, [Vector4(-.317,.044,.044,0), Vector4(-.297,.042,.042,0),
				Vector4(-.272,.032,.032,0)], PLATE)
		_loft(st, pod, [Vector4(-.319,.032,.032,0), Vector4(-.311,.032,.032,0)], JET)
		var rail := Vector3(0, .076, GUN.z*s)
		_loft(st, rail, [Vector4(-.062,.013,.026,0), Vector4(.031,.039,.036,0),
				Vector4(.104,.026,.022,0), Vector4(.169,.011,.012,0)], KEEL)
		_loft(st, rail+UP*.024, [Vector4(.04,.007,.013,0), Vector4(.091,.016,.02,0),
				Vector4(.124,.007,.009,0)], LENS)
	st.generate_normals()
	st.index()
	return st.commit()


# Time-reverse this transfer (including the tangent) for a smooth docking
# run. A slow start builds thrust. The derivative at u=1 equals velocity.
static func transfer(bay: Vector3, handle: Vector3, orbit: Callable, join: float,
		duration: float, u: float) -> Vector3:
	var end: Vector3 = orbit.call(join)
	var velocity: Vector3 = (orbit.call(join+.005)-orbit.call(join-.005))/.01
	var eased := u*(.22+u*(1.86-1.08*u))
	return bay.bezier_interpolate(handle, end-velocity*duration/2.1, end, eased)


func route(path: Callable, launch: float, stop: float, ramp := .2) -> void:
	_path = path
	_launch = launch
	_stop = stop
	_ramp = ramp


func _scale_at(t: float) -> float:
	return _size * Field.window(t, _launch, _launch+_ramp, _stop-_ramp*1.7, _stop)


# Sampling absolute time also works when the preview seeks or replays. The
# short chord tracks velocity and the wider chord measures signed curvature.
func pose_at(t: float) -> Transform3D:
	var p: Vector3 = _path.call(t)
	var a: Vector3 = _path.call(maxf(_launch, t-.023))
	var b: Vector3 = _path.call(minf(_stop, t+.023))
	var past: Vector3 = _path.call(maxf(_launch, t-.125))
	var future: Vector3 = _path.call(minf(_stop, t+.125))
	var nose := a.direction_to(b)
	if nose.is_zero_approx(): nose = past.direction_to(future)
	if nose.is_zero_approx(): nose = Vector3.RIGHT
	var up := UP if absf(nose.y) < .999 else Vector3.BACK
	var wing := nose.cross(up).normalized()
	var turn := (p.direction_to(future) - past.direction_to(p)).dot(wing)
	wing = wing.rotated(nose, .84*atan(turn*1.78))
	return Transform3D(Basis(nose, wing.cross(nose), wing).scaled(Vector3.ONE*_scale_at(t)), p)


func port(pose: Transform3D, side: float) -> Vector3:
	return pose * Vector3(GUN.x, GUN.y, GUN.z*side)


func fly(f: Field, t: float, history: float, power := 1.) -> void:
	var live := _scale_at(t)/_size
	visible = live > .005
	if not visible:
		return
	transform = pose_at(t)
	var span := minf(history, t-_launch)
	for k in 15:
		var frame := transform if k == 14 else pose_at(t-span*(1.-k/14.))
		_left[k] = frame * Vector3(BELL.x, BELL.y, -BELL.z)
		_right[k] = frame * BELL
	for i in 2:
		var stream := _left if i == 0 else _right
		var socket: Vector3 = stream[-1]
		f.ribbon(stream, .041*_size, _tint, .79*live, .0)
		f.ribbon(stream, .012*_size, _tint.lightened(.53), 1.33*live, .0)
		f.segment(socket-basis.x*.067*power, socket, .034*_size, _tint, live*power*1.62)
		f.flare(socket, .18*_size, _tint, 1.47*live*power, .19)
