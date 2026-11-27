extends Node2D
signal destroyed
const Definition = preload("res://battlefields/battlefield_object_data.gd")
const DemoArt = preload("res://presentation/demo_art.gd")
var demo_art := false
@export var data: Definition = preload("res://battlefields/data/crate.tres")
var hex_coordinate: Vector2i
var hp: int = 4
var max_hp: int:
	get: return data.max_hp
var display_name: String:
	get: return data.display_name
var object_type: String:
	get: return data.object_id
var blocks_movement: bool:
	get: return data.blocks_movement
var blocks_los: bool:
	get: return data.blocks_los

func _ready() -> void:
	hp = data.max_hp

func is_alive() -> bool:
	return hp > 0

func take_damage(amount: int) -> void:
	if not is_alive() or not data.destructible:
		return
	hp = maxi(0, hp - maxi(0, amount))
	queue_redraw()
	if hp == 0:
		hide()
		destroyed.emit()

func _draw() -> void:
	if demo_art:
		DemoArt.object(self, object_type, float(hp) / max_hp)
		return
	var box := Rect2(-14, -14, 28, 28)
	draw_rect(box, Color("956137"))
	draw_rect(box, Color("f4ce89"), false, 2)
	draw_line(Vector2(-12,-12), Vector2(12,12), Color("f4ce89"), 2)
	draw_line(Vector2(-12,12), Vector2(12,-12), Color("f4ce89"), 2)
	draw_line(Vector2(-14,19), Vector2(-14 + 28.0 * hp / max_hp,19), Color("89dd8d"), 3)
