extends RefCounted

const Field := preload("../field.gd")
const WELD := preload("rupture.gdshader")
const BLUE := Color("74caff")
const SPARK := Color("ffa449")
const MINT := Color("60ffbe")
const SAMPLES := 82
var seams: Array[PackedVector3Array] = []
var lattice := ShaderMaterial.new()


func arrange(f: Field) -> void:
	f.ship(&"rupture", Vector3(0, .33, 0), 4.69, Vector3.RIGHT, true)
	f.frame_camera(Vector3(0, .26, 0), 6.91, -26, 19)
	lattice.shader = WELD
	lattice.set_shader_parameter("mode", 1)
	lattice.set_shader_parameter("half_length", f.extent.x)
	f.skin(f.fleet.get_child(-1), lattice)
	# Bin the armor once so each probe searches only its neighboring hull sections.
	var sections: Array[PackedVector3Array] = []
	for j in SAMPLES:
		sections.append(PackedVector3Array())
	for v in f.hull_points:
		var bin_id := roundi((v.x / f.extent.x + 1.) * .5 * (SAMPLES - 1))
		sections[clampi(bin_id, 0, SAMPLES - 1)].append(v)
	for i in 3:
		var route := PackedVector3Array()
		for j in SAMPLES:
			var u := float(j) / (SAMPLES - 1)
			var a := i * 1.74 + u * TAU * 1.44
			var probe := f.caster + f.extent * Vector3(2. * u - 1., .34 + .43 * sin(a), .49 + .51 * cos(a))
			var best := INF
			var weld := f.muzzle
			for k in range(maxi(0, j - 4), mini(SAMPLES, j + 5)):
				for p in sections[k]:
					var cost := p.distance_squared_to(probe)
					if j > 0:
						cost += .31 * p.distance_squared_to(route[-1])
					if cost < best:
						best = cost
						weld = p
			route.append(weld)
		seams.append(route)


func _sample(i: int, u: float) -> Vector3:
	var index := clampf(u, 0., 1.) * (SAMPLES - 1)
	var j := mini(SAMPLES - 2, floori(index))
	var a := seams[i][j]
	var b := seams[i][j+1]
	# Jump between separated plates instead of welding across empty space.
	if a.distance_squared_to(b) > .16:
		return a if index - j < .5 else b
	return a.lerp(b, index - j)


func draw(f: Field, t: float) -> void:
	var repair := f.window(t, .04, .24, 2.12, 2.54)
	var progress := clampf((t - .12) / 2., 0., 1.)
	var weld_time := t * 1.5
	lattice.set_shader_parameter("gain", repair)
	lattice.set_shader_parameter("clock", weld_time)
	lattice.set_shader_parameter("progress", progress)
	var ground := f.layer(WELD, f.ground(f.caster), f.HORIZONTAL, Vector3(3.21, 1.47, 1), repair * .23)
	ground.set_shader_parameter("mode", 0)
	ground.set_shader_parameter("progress", progress)
	for i in 3:
		var u := progress * 1.28 - .14 * i
		var intensity := repair * f.window(u, -.02, .037, .944, 1.03)
		if intensity <= 0.:
			continue
		var seam := _sample(i, u)
		var normal := (seam - Vector3(seam.x, .41, 0)).normalized()
		var arm := normal * (.29 + .04 * sin(t * 19.)) + Vector3(.05, .08, .16)
		var tip := seam + arm.rotated(Vector3.RIGHT, .49 * sin(t * 5. + i))
		var strobe := .79 + .21 * sin(t * 91. + i * 3.)
		f.flash(tip, BLUE, intensity * strobe * .72, 1.6)
		f.flare(tip, .38, BLUE, intensity * .73)
		f.flare(seam + arm * .18, 1.04, BLUE, intensity * strobe * 1.89, 1.04)
		for thread in 3:
			var arc := PackedVector3Array()
			for j in 12:
				var z := j / 11.
				var jitter := f.radial(floorf(t * 34.) * 43. + j + 12 * thread)
				arc.append(tip.lerp(seam, z) + jitter * (.058 * sin(PI * z)))
			f.ribbon(arc, .037, BLUE, intensity * 1.52, .38, 1.)
		var bead := PackedVector3Array()
		for j in 19:
			var point := _sample(i, u - .141 + j * .0078) + arm * .08
			if not bead.is_empty() and bead[-1].distance_squared_to(point) > .16:
				bead.clear()
			bead.append(point)
		f.ribbon(bead, .041, MINT, intensity * .89, .03, 1.)
		for j in 44:
			var k := j + 44 * i
			var a := fposmod(weld_time * (1.32 + f.rand01(k)) + f.rand01(k + 5), 1.)
			var launch := _sample(i, u - .19 * a)
			var v := f.radial(k) * (1.17 + .75 * f.rand01(k + 12)) + Vector3(.08, .24, .52)
			var head := launch + Vector3.BACK * .29 + v * a + Vector3.DOWN * 1.49 * a * a
			var tail := head - (v + Vector3.DOWN * 2.98 * a) * (.02 + .094 * f.rand01(k + 4))
			f.segment(tail, head, .031, BLUE if a < .09 else SPARK, intensity * 1.59 * (1. - a))
			if j % 6 == 0:
				f.flare(head, .17, SPARK, intensity * (1. - a), .2)
