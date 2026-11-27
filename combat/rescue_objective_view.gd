extends Node2D

const Normal = preload("res://characters/normal_character_catalog.gd")
const Visual = preload("res://presentation/unit_visual.gd")


func configure(template_id: String) -> void:
	var definition: Resource = Normal.get_character(template_id)
	var visual := Visual.new()
	visual.apply_snapshot({"shape": "DOG", "marker": definition.marker, "selected": false, "acting": false})
	add_child(visual)
	var label := Label.new()
	label.text = "被困：" + definition.display_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.position = Vector2(-54, 22)
	label.add_theme_font_size_override("font_size", 12)
	add_child(label)
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(-25, -27, 50, 52), Color("dbb869"), false, 2.0)
	for x: int in [-14, 0, 14]: draw_line(Vector2(x, -27), Vector2(x, 25), Color("dbb869"), 1.5)
