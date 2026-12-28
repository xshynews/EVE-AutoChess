extends RefCounted

const Field := preload("../field.gd")
const SHOCK := preload("condor.gdshader")
const LENS := preload("condor_refraction.gdshader")
var target := Vector3(6.19, 0., -.54)
var hit := target + Vector3(-.91, .37, .44)
const BLUE := Color("3677ff")
const ICE := Color("95dcff")
const FIRE := .38
const STRIKE := .91
enum { SHELL, CHIP, FOG, FOOT, FLASH }


func arrange(f: Field) -> void:
	f.frame_camera(Vector3(-.56, .08, 0), 16.92, -8., 32.)
	f.ship("condor", Vector3(-6.37, 0, .68), 3.34, Vector3.RIGHT, true)
	f.ship("brutix", target, 3.54, Vector3.LEFT)


func _element(f: Field, kind: int, p: Vector3, axes: Basis, w: float, h: float, gain: float, phase := 0.) -> void:
	if gain < .002:
		return
	var m := f.layer(SHOCK, p, axes, Vector3(w, h, 1), gain)
	m.set_shader_parameter("kind", kind)
	m.set_shader_parameter("phase", phase)


func draw(f: Field, t: float) -> void:
	if f.live:
		target = f.combat.target()
		hit = f.combat.contact(0)
	var eye := f.view.basis
	var launch := f.muzzle
	var charge := Field.window(t, .08, FIRE, FIRE, .73)
	var vent := Field.window(t, FIRE, .61, .76, 1.44)
	var flight := clampf((t-FIRE)/(STRIKE-FIRE), 0., 1.)
	var age := t-STRIKE
	var axis := launch.direction_to(hit)
	var up := eye.z.cross(axis).normalized()
	var track := Basis(axis, up, axis.cross(up))
	var head := launch.lerp(hit, pow(flight, 1.32))
	_element(f, FLASH, launch, eye, 1.92, 1.22, charge)
	_element(f, FLASH, launch, eye, 1.38, .79, .34*vent)
	_element(f, FOOT, Field.ground(launch), Field.HORIZONTAL, 1.75, 1.1, .44*charge)
	f.flash(launch+Vector3.UP*.3, BLUE, 3.*charge+1.21*vent, 3.)
	if t >= FIRE:
		var trail := 1.-smoothstep(.016, .51, age)
		var tail := launch.lerp(head, smoothstep(.22, .55, age))
		f.segment(tail, head, .18, BLUE, trail*1.39, .16)
		for j in [-1., 1.]:
			f.segment(tail+up*j*.029, head+up*j*.106, .044, ICE, trail*.78)
		if age < 0.:
			_element(f, SHELL, head, track, .85, .38, 1.)
			_element(f, FOOT, Field.ground(head), Field.HORIZONTAL, 1.27, .58, .61)
			f.flash(head, BLUE, 3.6, 2.7)
	if age < 0.:
		return
	var front := clampf(age/.62, 0., 1.)
	var radius := .19+3.18*(1.-pow(1.-front, 2.36))
	if front < 1.:
		# Sample the opaque scene only in the moving pressure discontinuity.
		f.layer(LENS, hit+eye.z*.86, eye, Vector3.ONE*radius, 1.-smoothstep(.37, 1., front))
		_element(f, FOOT, Field.ground(hit), Field.HORIZONTAL, radius, radius, .65*(1.-front), 1.)
	var light := exp(-age*5.2)
	_element(f, FLASH, hit+eye.z*.32, eye, 4.1, 3., 1.22*light)
	f.flash(hit+Vector3.UP*.64, BLUE, 6.35*light, 4.5)
	var sustain := Field.window(age, 0., .12, 4.61, 5.)
	var scatter := 1.-exp(-age*6.)
	var center := hit.lerp(target, scatter)
	var pulse := .5+.5*cos(age*6.3)
	_element(f, FOG, center, eye, 2.95, 1.92, sustain*(.41+.25*pulse+.44*light), age)
	_element(f, FOOT, Field.ground(center), Field.HORIZONTAL, 2.62, 1.93, sustain*(.23+.15*pulse))
	# Broken facets tumble out of the pressure front, then orbit the weapon banks.
	for i in 49:
		var speed := Field.rand01(11+i)
		var spin := i*2.4+age*(.42+speed)+scatter*1.21
		var d := Vector3(cos(spin)*2.06, sin(spin*2.+i)*.89, sin(spin)*1.37)
		var p := center+d*scatter*(.69+speed*.57+.19*light)
		var size := .067+.163*Field.rand01(i+98)
		var tilt := absf(cos(i*13.+age*2.8))
		var grain := .33+.67*pow(.5+.5*cos(age*5.+i), 2.)
		_element(f, CHIP, p, eye.rotated(eye.z, spin*.82), size, size*(.24+.76*tilt),
				sustain*grain*(.56+light*2.7), i)
		if age < .42:
			f.segment(p, p+d*light*.68, .036, ICE, light*1.6)
	for j in 4:
		var seed_id := floori(t*16.)+j*139
		var start := target+Vector3(-1.51+j*.62, .46, .66)
		var path := PackedVector3Array([start])
		for n in range(1, 16):
			var v := n/15.
			path.append(start+Vector3(.68*v, sin(v*PI)*.21, .14*v)+Field.radial(n+seed_id)*.08)
		f.ribbon(path, .059, Color("9474ff"), sustain*(.38+.73*Field.rand01(seed_id)), .12, .76, .14)
		f.ribbon(path, .137, Color("5433ff"), sustain*.31, .02, .67)
		_element(f, FLASH, start, eye, .56, .35, sustain*.19*Field.rand01(seed_id), 1.)
