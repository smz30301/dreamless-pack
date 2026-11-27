extends RefCounted
## 本轮快照；单位死亡时保留条目，推进时跳过，不改变下标。

var unit: Node2D
var speed: int
var hidden_roll: int
var initiative_score: int
var stable_order: int
var completed: bool = false


func _init(actor: Node2D, roll: int) -> void:
	unit = actor
	speed = actor.speed
	hidden_roll = roll
	initiative_score = speed + hidden_roll
	stable_order = actor.stable_order


static func acts_before(a: RefCounted, b: RefCounted) -> bool:
	if a.initiative_score != b.initiative_score:
		return a.initiative_score > b.initiative_score
	if a.speed != b.speed:
		return a.speed > b.speed
	return a.stable_order < b.stable_order
