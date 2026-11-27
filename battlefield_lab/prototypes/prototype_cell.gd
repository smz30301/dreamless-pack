extends "res://scripts/hex_cell.gd"

var projection_y_scale: float = 1.0

func _draw() -> void:
	if not (reachable or hovered or attackable or skill_target or pattern_preview or card_target >= 0 or move_threat or attack_threat):
		return
	var corners := PackedVector2Array()
	for index: int in 6:
		var angle: float = deg_to_rad(60.0 * index - 30.0)
		corners.append(Vector2(cos(angle),sin(angle) * projection_y_scale) * radius * 0.94)
	var color := Color("56c4ac")
	if attackable or card_target == 0: color = Color("ef8f88")
	if card_target > 0: color = Color("7abfe1")
	if skill_target or pattern_preview: color = Color("b9a1ec")
	if not walkable: color = Color("d5a474")
	if reachable or attackable or card_target >= 0 or skill_target or pattern_preview:
		draw_colored_polygon(corners,Color(color,0.22))
	var outline := corners.duplicate()
	outline.append(corners[0])
	if move_threat or attack_threat:
		draw_polyline(outline,Color("d9a65d") if not attack_threat else Color("ee897a"),maxf(1.5,outline_width),true)
	elif reachable or attackable or card_target >= 0 or skill_target:
		draw_polyline(outline,Color(color,0.72),maxf(1.2,outline_width),true)
	if hovered:
		draw_polyline(outline,Color("fff3cf"),maxf(2.2,outline_width),true)
