extends "res://scripts/visual/skill_proto/field.gd"

const SHIPS := ["dragoon", "coercer", "algos", "catalyst", "cormorant", "corax", "talwar", "thrasher"]
const LENGTHS := [2.85, 2.9, 11.55, 4.15, 3.0, 3.35, 4.2, 4.05]
const SKILLS := [
	preload("res://scripts/visual/skill_proto/batch5/dragoon.gd"),
	preload("res://scripts/visual/skill_proto/batch5/coercer.gd"),
	preload("res://scripts/visual/skill_proto/batch5/algos.gd"),
	preload("res://scripts/visual/skill_proto/batch5/catalyst.gd"),
	preload("res://scripts/visual/skill_proto/batch5/cormorant.gd"),
	preload("res://scripts/visual/skill_proto/batch5/corax.gd"),
	preload("res://scripts/visual/skill_proto/batch5/talwar.gd"),
	preload("res://scripts/visual/skill_proto/batch5/thrasher.gd"),
]

var skill := -1
var playing := false
var effect: RefCounted


func _ready() -> void:
	if live: return
	build_field()
	select_skill(0)


func select_skill(index: int) -> void:
	if index != skill:
		for item in fleet.get_children():
			fleet.remove_child(item)
			item.queue_free()
		enemies.clear()
		skill = index
		effect = SKILLS[index].new()
		effect.arrange(self)
	t = 0.0
	advance(0.0)


func advance(delta: float) -> void:
	t = minf(t + delta, LENGTHS[skill])
	playing = t < LENGTHS[skill]
	begin_frame()
	effect.draw(self, t)
	end_frame()


func _process(delta: float) -> void:
	if playing:
		advance(delta)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_R, KEY_SPACE:
				select_skill(skill)
				playing = event.keycode == KEY_SPACE
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8:
				select_skill(event.keycode - KEY_1)
