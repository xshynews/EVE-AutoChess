extends "res://scripts/visual/skill_proto/field.gd"

const SHIPS := ["condor", "kestrel", "bantam", "burst", "rifter", "slasher"]
const SKILLS := [
	preload("res://scripts/visual/skill_proto/batch7/condor.gd"),
	preload("res://scripts/visual/skill_proto/batch7/kestrel.gd"),
	preload("res://scripts/visual/skill_proto/batch7/bantam.gd"),
	preload("res://scripts/visual/skill_proto/batch7/burst.gd"),
	preload("res://scripts/visual/skill_proto/batch7/rifter.gd"),
	preload("res://scripts/visual/skill_proto/batch7/slasher.gd"),
]
const LENGTHS := [6.25, 2.65, 4.55, 3.35, 2.35, 6.1]

var skill := -1
var effect: RefCounted
var playing := false


func _ready() -> void:
	if live: return
	build_field()
	select_skill(0)


func select_skill(index: int) -> void:
	if skill != index:
		# Per-ship meshes (including the jump graph) share the fleet's lifetime.
		for part in fleet.get_children():
			fleet.remove_child(part)
			part.queue_free()
		enemies.clear()
		skill = index
		effect = SKILLS[index].new()
		effect.arrange(self)
	t = 0.
	advance(0.)


func advance(delta: float) -> void:
	var duration: float = LENGTHS[skill]
	t += delta
	playing = t < duration - 1e-9
	if not playing:
		t = duration
	begin_frame()
	effect.draw(self, t)
	end_frame()


func _process(delta: float) -> void:
	if playing:
		advance(delta)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_1 and event.keycode <= KEY_6:
			select_skill(event.keycode - KEY_1)
		elif event.keycode == KEY_SPACE:
			select_skill(skill)
		elif event.keycode == KEY_R:
			select_skill(skill)
			playing = false
