extends RefCounted

const Field := preload("../field.gd")
const MACH := preload("caracal.gdshader")
const COBALT := Color("337aff")
const FROST := Color("9adfff")
const STRIKE := .63
var skin := ShaderMaterial.new()
var launcher: Vector3
var target: Vector3


func arrange(f: Field) -> void:
	f.ship(&"caracal", Vector3(-3.04, 0, 0), 3.3, Vector3.RIGHT, true)
	launcher = f.hardpoint(Vector3(.64, .41, .34))
	skin.shader = MACH
	skin.set_shader_parameter("mode", 1)
	skin.set_shader_parameter("center", f.caster)
	f.skin(f.fleet.get_child(-1), skin)
	f.ship(&"rifter", Vector3(2.17, -.13, -2.6), 1.76, Vector3.LEFT)
	f.ship(&"kestrel", Vector3(2.52, -.11, 2.13), 1.7, Vector3.LEFT)
	f.ship(&"brutix", Vector3(4.44, 0, -.39), 2.69, Vector3.LEFT)
	var farthest := 0.
	for p in f.enemies:
		var distance := f.caster.distance_to(p)
		if distance <= f.CELL * 3. and distance > farthest:
			target = p + Vector3(-.59, .29, .21)
			farthest = distance
	f.frame_camera(Vector3(.46, -.03, -.13), 11.23, -10, 29)


func _path(u: float) -> Vector3:
	return launcher.lerp(target, u) + Vector3.UP * .22 * sin(PI * u)


func draw(f: Field, t: float) -> void:
	if f.live: target = f.combat.contact(0)
	var age := t - STRIKE
	var load := f.window(t, .03, .21, .25, .56)
	f.flare(launcher, 1.7, COBALT, load * 2.34)
	f.flash(launcher + Vector3.UP * .43, COBALT, load * 1.7, 2.7)
	var u := clampf((t - .22) / (STRIKE - .22), 0., 1.)
	var tip := _path(u)
	var trail := f.window(t, .2, .26, STRIKE, STRIKE + .28)
	if trail > .001:
		var axis := _path(u - .03).direction_to(tip)
		var side := axis.cross(f.view.origin - tip).normalized()
		var arrow := f.layer(MACH, tip - axis * 1.34, Basis(axis, side, axis.cross(side)),
				Vector3(1.76, .73, 1), trail)
		arrow.set_shader_parameter("mode", 0)
		arrow.set_shader_parameter("progress", u)
		for i in 23:
			var phase := f.rand01(i)
			var k := fposmod(phase + t * 1.31, 1.)
			var pt := _path(u * (1. - k)) + f.radial(12 + i) * sqrt(k) * .59
			f.segment(pt - axis * (.16 + .39 * phase), pt, .021, FROST, trail * (1. - k))
		f.flare(tip, .77, COBALT, 1.34 * trail, .84)
		for i in 11:
			var track := PackedVector3Array()
			var phase := TAU * f.rand01(i)
			for j in 31:
				var z := j / 30.
				var a := phase + z * 1.4
				var w := sin(z * PI) * (.088 + .32 * f.rand01(i + 2))
				track.append(_path(u * (1. - z)) + Vector3(0, cos(a), sin(a)) * w)
			f.ribbon(track, .051 + .035 * f.rand01(i), COBALT, trail * .46, 1., .01)
		var wake := f.layer(MACH, f.ground(launcher.lerp(tip, .5)), f.HORIZONTAL,
				Vector3(maxf(.01, launcher.distance_to(tip) * .5), .74, 1), .25 * trail)
		wake.set_shader_parameter("mode", 2)
	var pop := f.window(age, -.03, 0., .064, .43)
	f.flash(target + Vector3.UP * .77, COBALT, pop * 3.2, 3.)
	f.flare(target, 2.63, FROST, 3.47 * pop, 1.07)
	f.burst(target, age * 1.63, FROST, 118, 2.11, 79, Vector3.RIGHT * .48)
	if age > 0. and age < .58:
		var lens := f.layer(MACH, target, f.TRANSVERSE, Vector3.ONE * (.42 + 2.18 * sqrt(age)), 1. - age / .58)
		lens.set_shader_parameter("mode", 3)
	var regen := f.window(age, -.03, .14, 1.06, 1.77)
	skin.set_shader_parameter("gain", regen)
	skin.set_shader_parameter("clock", age)
	var x := 1.96 - 3.89 * smoothstep(-.03, 1.23, age)
	var front := f.caster + Vector3.RIGHT * x
	f.flash(front + Vector3.UP * .76, FROST, regen * 1.44, 2.22)
	for i in 9:
		var a := i * TAU / 9. - t * 2.
		var k := Vector3(0, cos(a) * .63, sin(a) * 1.14)
		var p := front + k * sqrt(maxf(.03, 1. - x*x / 4.))
		f.flare(p, .65, FROST, regen * .97, .4)
		f.segment(p, p + Vector3.RIGHT * .32, .035, FROST, regen)
