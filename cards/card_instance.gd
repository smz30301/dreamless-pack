extends RefCounted

const CardData = preload("res://cards/card_data.gd")

var instance_id: int
var data: CardData


func _init(number: int, definition: CardData) -> void:
	instance_id = number
	data = definition
