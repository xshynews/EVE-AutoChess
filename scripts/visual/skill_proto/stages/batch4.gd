extends "res://scripts/visual/skill_proto/field.gd"

const SHIPS := ["omen", "maller", "thorax", "vexor", "moa", "caracal", "osprey", "stabber", "rupture"]
const LENGTHS := [5.65, 4.2, 5.95, 4.7, 12.35, 2.55, 5.15, 5.85, 2.6]
const SKILLS := [
	preload("res://scripts/visual/skill_proto/batch4/omen.gd"),
	preload("res://scripts/visual/skill_proto/batch4/maller.gd"),
	preload("res://scripts/visual/skill_proto/batch4/thorax.gd"),
	preload("res://scripts/visual/skill_proto/batch4/vexor.gd"),
	preload("res://scripts/visual/skill_proto/batch4/moa.gd"),
	preload("res://scripts/visual/skill_proto/batch4/caracal.gd"),
	preload("res://scripts/visual/skill_proto/batch4/osprey.gd"),
	preload("res://scripts/visual/skill_proto/batch4/stabber.gd"),
	preload("res://scripts/visual/skill_proto/batch4/rupture.gd"),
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
		# Each shot owns its solid geometry and hull overlays under fleet.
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
	if not event.is_pressed() or event.is_echo():
		return
	if event.keycode in [KEY_SPACE, KEY_R]:
		select_skill(skill)
		playing = event.keycode == KEY_SPACE
	elif KEY_1 <= event.keycode and event.keycode <= KEY_9:
		select_skill(event.keycode - KEY_1)
