extends RefCounted

const Field := preload("../field.gd")
const BOOST := preload("stabber.gdshader")
const COPPER := Color("ff7935")
const GOLD := Color("ffce6b")
var motors: Array[Vector3] = []
var guns: Array[Vector3] = []


func arrange(f: Field) -> void:
	f.ship(&"stabber", Vector3(1.12, 0, 0), 6.75, Vector3.RIGHT, true)
	for sign_z: float in [-1., 1.]:
		motors.append(f.hardpoint(Vector3(-1., .41, .82 * sign_z)))
	guns.append(f.hardpoint(Vector3(.06, .93, .27)))
	guns.append(f.hardpoint(Vector3(.49, .46, 1.)))
	motors.append(f.hardpoint(Vector3(-1., -.28, 0.)))
	f.frame_camera(Vector3(-.76, -.04, 0), 10.41, -19, 29)


func draw(f: Field, t: float) -> void:
	var spin := f.window(t, .08, .52, 5.14, 5.79)
	if spin < .001:
		return
	var speed := .69 + .31 * smoothstep(.13, 1.23, t)
	var port := motors[2]
	var imprint := f.layer(BOOST, f.ground(port), f.HORIZONTAL, Vector3(4.46, 1.17, 1), .25 * spin)
	imprint.set_shader_parameter("mode", 2)
	f.flash(port + Vector3.LEFT * .73, COPPER, spin * 2.31, 3.82)
	for i in 3:
		var nozzle := motors[i]
		var length := (3.83 + .24 * sin(19. * t + i) - .49 * i) * speed * spin
		var y := Vector3.RIGHT.cross(f.view.origin - nozzle).normalized()
		var axes := Basis(Vector3.RIGHT, y, Vector3.RIGHT.cross(y))
		var jet := f.layer(BOOST, nozzle + Vector3.LEFT * length * .5, axes,
				Vector3(length * .5, .48, 1.), spin * .77)
		jet.set_shader_parameter("mode", 0)
		jet.set_shader_parameter("seed", i * 11.4)
		f.flare(nozzle, 1.18, GOLD, 1.13 * spin)
		for k in 16:
			var u := fposmod(t * (1.6 + f.rand01(k + 1)) + f.rand01(k + i * 13), 1.)
			var p := nozzle - Vector3.RIGHT * u * length + f.radial(i * 16 + k) * (.13 + .49 * u)
			f.segment(p, p + Vector3.RIGHT * (.11 + u * .53), .022, COPPER, spin * (1. - u))
	for i in 8:
		var line := PackedVector3Array()
		var phase := i * PI * .25 + t * 6.5
		for j in 48:
			var u := j / 47.
			var a := phase + 4. * u + .31 * sin(16. * u + t * 12.)
			var r := (.29 + .54 * sin(PI * u)) * (1. + .19 * sin(u * 21. + phase))
			line.append(f.caster + Vector3(2.94 - 6.96 * u, cos(a) * r, sin(a) * r))
		f.ribbon(line, .092, GOLD if i < 4 else COPPER, .63 * spin, .1, .91)
		var hot := fposmod(t * 1.17 + i * .121, 1.)
		f.flare(line[int(hot * 47)], .37, GOLD, spin * sin(hot * PI))
	for i in 2:
		var p := guns[i]
		var cycle := t * 7. + i * .5
		var pulse := pow(1. - fposmod(cycle, 1.), 2.)
		var clamp_point := p + (Vector3.UP * .23 if i == 0 else Vector3.BACK * .16)
		var recoil := clamp_point + Vector3.RIGHT * (.24 - pulse * .08)
		f.segment(p, clamp_point, .082, COPPER, spin * .45, .88)
		f.segment(clamp_point, recoil, .091, GOLD, spin * (.32 + pulse), .94)
		f.flash(p + Vector3.UP * .39, COPPER, spin * (1.04 + pulse), 1.5)
		f.flare(recoil, 1.02, GOLD, spin * (1.12 + pulse * 2.2), .9)
		var normal := Vector3.RIGHT.cross(f.view.origin - recoil).normalized()
		var barrel := Basis(Vector3.RIGHT, normal, Vector3.RIGHT.cross(normal))
		var blast := f.layer(BOOST, recoil + Vector3.RIGHT * .56, barrel,
				Vector3(.74, .46, 1.), spin * (.21 + 1.17 * pulse))
		blast.set_shader_parameter("mode", 1)
		blast.set_shader_parameter("seed", i * 4.)
		for j in 9:
			var n := floori(cycle) - j
			if n < 0:
				continue
			var u := (cycle - n) / 9.
			var v := Vector3(-1.38, 1.34, (2. * i - 1.) * 1.13) + f.radial(n + i * 47) * .72
			var head := clamp_point + v * u + Vector3.DOWN * (2.39 * u * u)
			f.segment(head - (v + Vector3.DOWN * 4.78 * u) * .17, head, .039, COPPER, spin * (1. - u))
			var tumble := f.radial(n).rotated(Vector3.BACK, u * 26.)
			f.segment(head, head + tumble * .112, .096, GOLD, spin * (1. - u), .84)
			f.flare(head, .24, GOLD, spin * (1. - u), .22)
